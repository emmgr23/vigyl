//  Ménage.swift
//  Vigyl
//
//  Demandé le 30 septembre 2026 dans la liste de ce qui reste : « tout me faire maintenant ». Les
//  dossiers mesurés sont ceux qu'un développeur sur Mac remplit sans le voir : les produits de
//  compilation d'Xcode, les simulateurs, les caches des gestionnaires de paquets, les caches des
//  apps, la corbeille, les téléchargements.
//
//  RIEN NE TOURNE TOUT SEUL. Parcourir DerivedData peut toucher des centaines de milliers de
//  fichiers ; la mesure part d'un clic, hors de l'acteur principal, un dossier à la fois, et
//  s'arrête au clic suivant.

import Foundation
import Observation

nonisolated struct EmplacementMénage: Sendable, Identifiable, Hashable {
    enum Genre: Sendable, Hashable { case xcode, simulateur, paquets, cache, corbeille, téléchargements, personnel }

    /// Le chemin absolu : deux emplacements ne partagent jamais un dossier.
    let id: String
    let nom: String
    let explication: String
    /// La commande de l'outil qui a rempli le dossier, quand il en a une pour le vider. Copiée, jamais lancée.
    let commande: String?
    let genre: Genre

    var cheminCourt: String { id.replacingOccurrences(of: NSHomeDirectory(), with: "~") }
}

nonisolated struct MesureMénage: Sendable, Identifiable {
    let emplacement: EmplacementMénage
    var id: String { emplacement.id }
    let octets: UInt64
    let fichiers: Int
    /// Sous dossiers que macOS a refusé de lire. Leur taille manque au total.
    let illisibles: Int
    /// L'emplacement entier refusé : sa taille est inconnue, pas nulle (D5).
    let refus: String?
    let durée: Duration
    let interrompue: Bool
    /// Les plus gros fichiers de l'emplacement, du plus gros au plus petit.
    var gros: [GrosFichier] = []
    /// Les paquets que Vigyl n'a pas parcourus parce que macOS les protège (la photothèque).
    var nonParcourus: [String] = []
    /// L'app installée à qui ce dossier appartient, par son identifiant ou son nom exact :
    /// `~/pinokio` et `/Applications/Pinokio.app`. Ouvre le bouton « Désinstaller ».
    var app: String?
}

/// Une app installée, hors Apple et hors Vigyl, avec la taille de son paquet.
nonisolated struct AppInstallée: Sendable, Identifiable, Hashable {
    let id: String
    let nom: String
    let identifiant: String?
    /// nil tant que la mesure n'est pas passée, ou quand macOS la refuse.
    var octets: UInt64?
}

/// Les apps installées par identifiant et par nom normalisé, pour relier une ligne de Ménage à
/// son app sans relire /Applications à chaque dessin.
nonisolated struct IndexDesApps: Sendable {
    var apps: [AppInstallée] = []
    var parNom: [String: String] = [:]
    var parIdentifiant: [String: String] = [:]

    /// /Applications et ~/Applications, plus un niveau de sous dossier (« /Applications/Adobe
    /// Photoshop 2026/Adobe Photoshop 2026.app »). Les apps d'Apple et Vigyl sont écartées.
    static func lis() -> IndexDesApps {
        let fm = FileManager.default
        var index = IndexDesApps()
        var chemins: [String] = []
        for racine in ["/Applications", NSHomeDirectory() + "/Applications"] {
            for n in (try? fm.contentsOfDirectory(atPath: racine)) ?? [] {
                let chemin = racine + "/" + n
                if n.hasSuffix(".app") { chemins.append(chemin); continue }
                var dossier: ObjCBool = false
                guard !n.hasPrefix("."), fm.fileExists(atPath: chemin, isDirectory: &dossier), dossier.boolValue else { continue }
                for m in (try? fm.contentsOfDirectory(atPath: chemin)) ?? [] where m.hasSuffix(".app") { chemins.append(chemin + "/" + m) }
            }
        }
        for chemin in chemins where Désinstallation.refus(pour: chemin) == nil {
            let paquet = Bundle(path: chemin)
            let nom = (paquet?.infoDictionary?["CFBundleDisplayName"] as? String)
                ?? (paquet?.infoDictionary?["CFBundleName"] as? String)
                ?? ((chemin as NSString).lastPathComponent as NSString).deletingPathExtension
            index.apps.append(AppInstallée(id: chemin, nom: nom, identifiant: paquet?.bundleIdentifier, octets: nil))
            if let id = paquet?.bundleIdentifier?.lowercased(), !Désinstallation.identifiantsCommuns.contains(id) {
                index.parIdentifiant[id] = chemin
            }
            for n in [nom, ((chemin as NSString).lastPathComponent as NSString).deletingPathExtension] {
                let k = Désinstallation.normalise(n)
                if k.count >= Désinstallation.longueurMinimale, !Désinstallation.nomsCommuns.contains(k) { index.parNom[k] = chemin }
            }
        }
        return index
    }

    /// Seuls les dossiers personnels et les caches se relient à une app : un dossier d'Xcode ou
    /// la corbeille n'appartiennent à aucune app qu'on désinstalle.
    func app(pour e: EmplacementMénage) -> String? {
        guard e.genre == .personnel || e.genre == .cache else { return nil }
        let k = e.nom.lowercased()
        if let (_, chemin) = parIdentifiant.first(where: { k == $0.key || k.hasPrefix($0.key + ".") }) { return chemin }
        let n = Désinstallation.normalise(e.nom)
        guard n.count >= Désinstallation.longueurMinimale, !Désinstallation.nomsCommuns.contains(n) else { return nil }
        return parNom[n]
    }
}

nonisolated struct DemandeDeDésinstallation: Sendable, Identifiable, Hashable {
    let id: String
}

nonisolated struct GrosFichier: Sendable, Identifiable, Hashable {
    let chemin: String
    let octets: UInt64
    var id: String { chemin }
    var nom: String { (chemin as NSString).lastPathComponent }
    var dossierCourt: String { (chemin as NSString).deletingLastPathComponent.replacingOccurrences(of: NSHomeDirectory(), with: "~") }
}

/// Un disque monté, lu par `statfs` à travers les clés de volume de Foundation : sa capacité et sa
/// place libre, sans ouvrir un seul de ses fichiers.
nonisolated struct DisqueMénage: Sendable, Identifiable {
    let chemin: String
    let nom: String
    let interne: Bool
    let total: Int64
    let libre: Int64
    var id: String { chemin }
}

nonisolated enum CatalogueMénage {
    /// Les emplacements qui existent sur CE Mac, et ceux qui n'y sont pas. Les sous dossiers de
    /// ~/Library/Caches sont listés un par un : une ligne « Caches, 14 Go » ne dit pas qui les remplit.
    static func emplacements() -> (présents: [EmplacementMénage], absents: [EmplacementMénage]) {
        let maison = NSHomeDirectory()
        let biblio = maison + "/Library"
        let xcode = biblio + "/Developer/Xcode"
        let fm = FileManager.default

        var tous: [EmplacementMénage] = [
            .init(id: xcode + "/DerivedData", nom: String(localized: "Compilations d'Xcode", comment: "Emplacement de la rubrique Ménage"),
                  explication: String(localized: "Les produits de compilation de chaque projet ouvert un jour dans Xcode. Xcode les refait : la prochaine compilation de chaque projet sera seulement plus longue.", comment: "Emplacement de la rubrique Ménage"),
                  commande: nil, genre: .xcode),
            .init(id: xcode + "/Archives", nom: String(localized: "Archives d'Xcode", comment: "Emplacement de la rubrique Ménage"),
                  explication: String(localized: "Une archive par version exportée. Garde celles des versions distribuées : elles servent à lire leurs rapports de plantage.", comment: "Emplacement de la rubrique Ménage"),
                  commande: nil, genre: .xcode),
            .init(id: xcode + "/UserData/Previews", nom: String(localized: "Aperçus SwiftUI", comment: "Emplacement de la rubrique Ménage"),
                  explication: String(localized: "Ce qu'Xcode compile pour les aperçus du canevas. Refait au prochain aperçu.", comment: "Emplacement de la rubrique Ménage"),
                  commande: nil, genre: .xcode),
            .init(id: biblio + "/Developer/CoreSimulator/Devices", nom: String(localized: "Simulateurs", comment: "Emplacement de la rubrique Ménage"),
                  explication: String(localized: "Un dossier par simulateur, avec ses apps et ses données. La commande retire ceux dont le système n'est plus installé, et eux seuls.", comment: "Emplacement de la rubrique Ménage"),
                  commande: "xcrun simctl delete unavailable", genre: .simulateur),
            .init(id: biblio + "/Developer/CoreSimulator/Caches", nom: String(localized: "Caches des simulateurs", comment: "Emplacement de la rubrique Ménage"),
                  explication: String(localized: "Des caches que les simulateurs refont au besoin.", comment: "Emplacement de la rubrique Ménage"),
                  commande: nil, genre: .simulateur),
            .init(id: maison + "/.npm/_cacache", nom: String(localized: "Cache de npm", comment: "Emplacement de la rubrique Ménage"),
                  explication: String(localized: "Chaque paquet npm téléchargé un jour. npm le retélécharge au besoin.", comment: "Emplacement de la rubrique Ménage"),
                  commande: "npm cache clean --force", genre: .paquets),
            .init(id: biblio + "/Caches/Homebrew", nom: String(localized: "Cache de Homebrew", comment: "Emplacement de la rubrique Ménage"),
                  explication: String(localized: "Les archives des formules installées et de leurs anciennes versions.", comment: "Emplacement de la rubrique Ménage"),
                  commande: "brew cleanup --prune=all", genre: .paquets),
            .init(id: biblio + "/Caches/pip", nom: String(localized: "Cache de pip", comment: "Emplacement de la rubrique Ménage"),
                  explication: String(localized: "Les paquets Python téléchargés. pip les retélécharge au besoin.", comment: "Emplacement de la rubrique Ménage"),
                  commande: "python3 -m pip cache purge", genre: .paquets),
            .init(id: maison + "/.Trash", nom: String(localized: "Corbeille", comment: "Emplacement de la rubrique Ménage"),
                  explication: String(localized: "Ce que tu as déjà jeté. La place ne revient qu'une fois la corbeille vidée, depuis le Finder.", comment: "Emplacement de la rubrique Ménage"),
                  commande: nil, genre: .corbeille),
            .init(id: maison + "/Downloads", nom: String(localized: "Téléchargements", comment: "Emplacement de la rubrique Ménage"),
                  explication: String(localized: "Rien ne s'y refait tout seul : ne jette que ce que tu reconnais.", comment: "Emplacement de la rubrique Ménage"),
                  commande: nil, genre: .téléchargements),
        ]
        // Les « … DeviceSupport » : un par système d'appareil branché un jour (iOS, watchOS, macOS).
        if let noms = try? fm.contentsOfDirectory(atPath: xcode) {
            for nom in noms.sorted() where nom.hasSuffix("DeviceSupport") {
                tous.append(.init(id: xcode + "/" + nom, nom: nom,
                                  explication: String(localized: "Les symboles copiés depuis un appareil branché. Xcode les recopie au prochain branchement, ce qui prend quelques minutes.", comment: "Emplacement de la rubrique Ménage"),
                                  commande: nil, genre: .xcode))
            }
        }
        let exclus: Set<String> = ["Library", "Downloads", ".Trash", ".npm"]
        if let noms = try? fm.contentsOfDirectory(atPath: maison) {
            for nom in noms.sorted() where !exclus.contains(nom) {
                let chemin = maison + "/" + nom
                var dossier: ObjCBool = false
                guard fm.fileExists(atPath: chemin, isDirectory: &dossier), dossier.boolValue,
                      (try? URL(fileURLWithPath: chemin).resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) != true else { continue }
                tous.append(.init(id: chemin, nom: nom,
                                  explication: nom.hasPrefix(".")
                                    ? String(localized: "Un dossier caché de ton compte, le plus souvent rempli par un outil en ligne de commande.", comment: "Emplacement de la rubrique Ménage")
                                    : String(localized: "Un dossier de ton compte. Ce qui s'y trouve est à toi : rien ne s'y refait tout seul.", comment: "Emplacement de la rubrique Ménage"),
                                  commande: nil, genre: .personnel))
            }
        }
        let dédiés = Set(tous.map(\.id))
        if let noms = try? fm.contentsOfDirectory(atPath: biblio + "/Caches") {
            for nom in noms.sorted() {
                let chemin = biblio + "/Caches/" + nom
                var dossier: ObjCBool = false
                guard !dédiés.contains(chemin), fm.fileExists(atPath: chemin, isDirectory: &dossier), dossier.boolValue else { continue }
                tous.append(.init(id: chemin, nom: nom,
                                  explication: String(localized: "Le cache d'une app. Elle le refait, parfois plus lente au lancement suivant.", comment: "Emplacement de la rubrique Ménage"),
                                  commande: nil, genre: .cache))
            }
        }
        let présents = tous.filter { fm.fileExists(atPath: $0.id) }
        let absents = tous.filter { !fm.fileExists(atPath: $0.id) }
        return (présents, absents)
    }

    static func disques() -> [DisqueMénage] {
        let clés: Set<URLResourceKey> = [.volumeLocalizedNameKey, .volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey,
                                         .volumeAvailableCapacityKey, .volumeIsReadOnlyKey, .volumeIsBrowsableKey]
        func lis(_ url: URL, interne: Bool) -> DisqueMénage? {
            guard let v = try? url.resourceValues(forKeys: clés), let total = v.volumeTotalCapacity else { return nil }
            // La place « pour un usage important » compte ce que macOS peut purger ; c'est le chiffre
            // du Finder. Sur un disque externe elle est souvent absente : la place libre brute la remplace.
            let libre = v.volumeAvailableCapacityForImportantUsage ?? Int64(v.volumeAvailableCapacity ?? 0)
            return DisqueMénage(chemin: url.path, nom: v.volumeLocalizedName ?? url.lastPathComponent, interne: interne,
                                total: Int64(total), libre: libre)
        }
        var liste: [DisqueMénage] = []
        if let d = lis(URL(fileURLWithPath: NSHomeDirectory()), interne: true) { liste.append(d) }
        let montés = FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: Array(clés), options: [.skipHiddenVolumes]) ?? []
        for url in montés where url.path.hasPrefix("/Volumes/") {
            guard let v = try? url.resourceValues(forKeys: clés), v.volumeIsReadOnly != true, v.volumeIsBrowsable != false,
                  let d = lis(url, interne: false) else { continue }
            liste.append(d)
        }
        return liste
    }

    /// 12 gros fichiers gardés par emplacement : la liste générale en montre 15, et un seul
    /// dossier de films peut les fournir presque tous.
    static let grosGardés = 12
    /// 100 Mo : en dessous, un fichier ne se voit pas dans une liste de gigaoctets.
    static let seuilGros: UInt64 = 100 * 1_048_576

    /// Une boîte pour le compteur de l'énumérateur : sa fermeture d'erreur s'échappe, un `var`
    /// capturé y serait signalé par Swift 6.
    private final class Compteur: @unchecked Sendable { var illisibles = 0 }

    /// Parcourt un dossier entier, liens symboliques non suivis. Vérifie l'annulation toutes les
    /// 4 096 entrées : sur un disque interne, un tour de quelques millisecondes, assez pour que
    /// « Arrêter » réponde sans que la vérification coûte.
    @concurrent
    static func mesure(_ e: EmplacementMénage) async -> MesureMénage {
        let horloge = ContinuousClock()
        let début = horloge.now
        let fm = FileManager.default
        do { _ = try fm.contentsOfDirectory(atPath: e.id) } catch {
            let texte = (error as NSError).code != NSFileReadNoPermissionError ? error.localizedDescription
                : e.genre == .corbeille
                    ? String(localized: "macOS ne montre la corbeille qu'aux apps qui ont l'accès complet au disque, et Vigyl ne le demande pas. Sa taille se lit dans le Finder, Lire les informations sur la Corbeille.", comment: "Refus d'une mesure de la rubrique Ménage")
                    : String(localized: "macOS refuse la lecture de ce dossier à Vigyl.", comment: "Refus d'une mesure de la rubrique Ménage")
            return MesureMénage(emplacement: e, octets: 0, fichiers: 0, illisibles: 0, refus: texte, durée: horloge.now - début, interrompue: false)
        }
        let compteur = Compteur()
        let clés: [URLResourceKey] = [.isRegularFileKey, .totalFileAllocatedSizeKey, .fileAllocatedSizeKey]
        let énum = fm.enumerator(at: URL(fileURLWithPath: e.id), includingPropertiesForKeys: clés, options: []) { _, _ in
            compteur.illisibles += 1
            return true
        }
        var octets: UInt64 = 0
        var fichiers = 0
        var gros: [GrosFichier] = []
        var nonParcourus: [String] = []
        var vues = 0
        var interrompue = false
        while let url = énum?.nextObject() as? URL {
            vues += 1
            if vues % 4_096 == 0, Task.isCancelled { interrompue = true; break }
            // La photothèque est protégée par macOS : la parcourir ferait au mieux une pluie de refus,
            // au pire une demande d'autorisation. Elle est nommée, pas mesurée.
            if url.pathExtension == "photoslibrary" {
                énum?.skipDescendants()
                nonParcourus.append(url.path.replacingOccurrences(of: NSHomeDirectory(), with: "~"))
                continue
            }
            guard let v = try? url.resourceValues(forKeys: Set(clés)), v.isRegularFile == true else { continue }
            fichiers += 1
            let taille = UInt64(v.totalFileAllocatedSize ?? v.fileAllocatedSize ?? 0)
            octets += taille
            if taille >= seuilGros, gros.count < grosGardés || taille > (gros.last?.octets ?? 0) {
                gros.append(GrosFichier(chemin: url.path, octets: taille))
                gros.sort { $0.octets > $1.octets }
                if gros.count > grosGardés { gros.removeLast() }
            }
        }
        return MesureMénage(emplacement: e, octets: octets, fichiers: fichiers, illisibles: compteur.illisibles,
                            refus: nil, durée: horloge.now - début, interrompue: interrompue, gros: gros, nonParcourus: nonParcourus)
    }
}

@MainActor @Observable
final class Ménage {
    static let partagé = Ménage()

    private(set) var mesures: [MesureMénage] = []
    private(set) var absents: [EmplacementMénage] = []
    private(set) var disques: [DisqueMénage] = []
    private(set) var enCours: EmplacementMénage?
    private(set) var faits = 0
    private(set) var àFaire = 0
    private(set) var terminéeÀ: Date?
    private(set) var duréeTotale: Duration?
    @ObservationIgnored private var tâche: Task<Void, Never>?
    /// Observée, elle : `tâche` ne l'est pas, et le bouton Mesurer / Arrêter ne changeait que
    /// parce qu'une autre propriété changeait au même moment.
    private(set) var mesureEnCours = false
    /// Les apps installées, du plus gros paquet au plus petit, mesurées après les dossiers.
    private(set) var applications: [AppInstallée] = []
    /// La feuille de désinstallation ouverte, nil sinon.
    var demande: DemandeDeDésinstallation?

    func demandeDésinstallation(_ app: String) { demande = DemandeDeDésinstallation(id: app) }

    /// Après une désinstallation : les lignes et les apps jetées disparaissent sans nouvelle mesure.
    func retire(_ chemins: Set<String>) {
        mesures.removeAll { chemins.contains($0.id) }
        applications.removeAll { chemins.contains($0.id) }
        for i in mesures.indices where mesures[i].app.map(chemins.contains) == true { mesures[i].app = nil }
    }

    static let intervalleDePublication: Duration = .milliseconds(500)
    var total: UInt64 { mesures.reduce(0) { $0 + $1.octets } }
    /// Les 15 plus gros fichiers, tous emplacements confondus : ce qu'un seul geste libère le plus.
    var grosFichiers: [GrosFichier] {
        Array(mesures.flatMap(\.gros).sorted { $0.octets > $1.octets }.prefix(15))
    }

    func mesure(trace: @escaping @MainActor (String) -> Void) {
        guard tâche == nil else { return }
        mesures = []
        faits = 0
        terminéeÀ = nil
        duréeTotale = nil
        mesureEnCours = true
        tâche = Task(priority: .utility) { [weak self] in
            let horloge = ContinuousClock()
            let début = horloge.now
            let (liste, disques, index) = await Task.detached(priority: .utility) {
                (CatalogueMénage.emplacements(), CatalogueMénage.disques(), IndexDesApps.lis())
            }.value
            guard let self else { return }
            self.applications = index.apps
            self.absents = liste.absents
            self.disques = disques
            self.àFaire = liste.présents.count
            var interrompue = false
            var trouvées: [MesureMénage] = []
            var dernièrePublication = horloge.now
            for e in liste.présents {
                if Task.isCancelled { interrompue = true; break }
                self.enCours = e
                var m = await CatalogueMénage.mesure(e)
                m.app = index.app(pour: e)
                trouvées.append(m)
                self.faits += 1
                if horloge.now - dernièrePublication >= Self.intervalleDePublication {
                    self.mesures = trouvées.sorted { $0.octets > $1.octets }
                    dernièrePublication = horloge.now
                }
                if m.interrompue { interrompue = true; break }
            }
            self.mesures = trouvées.sorted { $0.octets > $1.octets }
            self.enCours = nil
            // LES APPS, APRÈS LES DOSSIERS : une par une, hors de l'acteur principal, publiées une
            // fois à la fin. Ce sont leurs paquets seuls ; leurs traces se cherchent à la demande.
            if !interrompue {
                var apps = index.apps
                for i in apps.indices {
                    if Task.isCancelled { interrompue = true; break }
                    let chemin = apps[i].id
                    apps[i].octets = await Task.detached(priority: .utility) { Désinstallation.taille(chemin).0 }.value
                }
                self.applications = apps.sorted { ($0.octets ?? 0) > ($1.octets ?? 0) }
            }
            let d = horloge.now - début
            self.duréeTotale = d
            self.terminéeÀ = Date()
            let refusés = self.mesures.filter { $0.refus != nil }.count
            let n = self.mesures.count, taille = Octets.lisible(Int(clamping: self.total)), ms = Vigie.ms(d)
            trace(interrompue
                  ? String(localized: "mesure arrêtée : \(n) emplacements, \(taille), \(refusés) refusés, en \(ms) ms", comment: "Trace de la rubrique Ménage")
                  : String(localized: "mesure terminée : \(n) emplacements, \(taille), \(refusés) refusés, en \(ms) ms", comment: "Trace de la rubrique Ménage"))
            let reliées = self.mesures.filter { $0.app != nil }.count
            trace(String(localized: "  \(self.applications.count) apps installées mesurées, \(reliées) dossiers reliés à une app", comment: "Trace de la rubrique Ménage"))
            for d in disques {
                trace(String(localized: "  disque \(d.nom) : \(Octets.lisible(Int(clamping: d.libre))) libres sur \(Octets.lisible(Int(clamping: d.total)))", comment: "Trace de la rubrique Ménage"))
            }
            for m in self.mesures where m.refus != nil {
                trace(String(localized: "  refusé : \(m.emplacement.cheminCourt), \(m.refus ?? "")", comment: "Trace de la rubrique Ménage"))
            }
            for f in self.grosFichiers.prefix(5) {
                trace(String(localized: "  gros fichier : \(Octets.lisible(Int(clamping: f.octets))) dans \(f.dossierCourt)", comment: "Trace de la rubrique Ménage"))
            }
            for m in self.mesures.prefix(5) {
                trace(String(localized: "  \(m.emplacement.cheminCourt) : \(Octets.lisible(Int(clamping: m.octets))), \(m.fichiers) fichiers, \(m.illisibles) illisibles, lu en \(Vigie.ms(m.durée)) ms", comment: "Trace de la rubrique Ménage"))
            }
            self.tâche = nil
            self.mesureEnCours = false
        }
    }

    func arrête() { tâche?.cancel() }
}
