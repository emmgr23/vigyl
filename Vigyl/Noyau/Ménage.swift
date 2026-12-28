//  Ménage.swift
//  Vigyl
//
//  VIGYL NE JETTE RIEN SANS LE BOUTON ROUGE (D107), et aucune commande `rm` n'est proposée : une commande
//  de suppression collée dans le mauvais Terminal est un accident qui ne se rattrape pas.

import Foundation
import Observation

nonisolated struct EmplacementMénage: Sendable, Identifiable, Hashable {
    enum Genre: Sendable, Hashable { case xcode, simulateur, cache, corbeille, téléchargements, données, personnel }

    /// Le chemin absolu : deux emplacements ne partagent jamais un dossier.
    let id: String
    let nom: String
    let explication: String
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
    var gros: [FichierVu] = []
    /// Les dossiers que ses projets savent refaire.
    var projets: [DossierDeProjet] = []
    /// Ses sous dossiers, du plus gros au plus petit.
    var enfants: [EnfantMesuré] = []
    /// Les paquets que Vigyl n'a pas parcourus parce que macOS les protège (la photothèque).
    var nonParcourus: [String] = []
    /// L'app installée à qui ce dossier appartient, par son identifiant ou son nom exact :
    /// `~/pinokio` et `/Applications/Pinokio.app`. Ouvre le bouton « Désinstaller ».
    var app: String?
    /// La date du fichier écrit le plus récemment, à n'importe quelle profondeur.
    var écrit: Date?
}

/// Une app installée, hors Apple et hors Vigyl, avec la taille de son paquet.
nonisolated struct AppInstallée: Sendable, Identifiable, Hashable {
    let id: String
    let nom: String
    let identifiant: String?
    /// nil tant que la mesure n'est pas passée, ou quand macOS la refuse.
    var octets: UInt64?
    /// La dernière ouverture, d'après Spotlight ; nil s'il ne l'a jamais notée.
    var ouverte: Date?
    /// Sans ouverture notée (les jeux lancés par un autre programme) : la dernière fois que ses réglages
    /// ont été écrits. Une app qui sert écrit au moins ça.
    var réglages: Date?
    /// Ni ouverture ni réglages : le jour où elle est arrivée dans son dossier. Une app installée hier et
    /// jamais ouverte n'est pas une app oubliée, elle ne doit pas monter en tête de liste.
    var arrivée: Date?
    var dernierSigne: Date? { ouverte ?? réglages ?? arrivée }
    var repère: ÉlémentANettoyer.Repère { ouverte != nil ? .ouverture : réglages != nil ? .écriture : .arrivée }
}

/// Un appareil simulé, lu dans sa fiche. Il se jette en deux temps : son dossier à la corbeille, puis sa
/// fiche retirée de la liste d'Xcode (voir `Nettoyage.jette`).
nonisolated struct SimulateurMesuré: Sendable, Identifiable, Hashable {
    let id: String
    let nom: String
    let système: String
    let octets: UInt64
    /// Le fichier le plus récent de l'appareil : sa fiche ne porte pas la date du dernier démarrage
    /// (essai du 23 décembre 2026), mais un appareil qui démarre écrit toujours.
    let écrit: Date?
    let allumé: Bool
    var mort = false
    var systèmeÀPart = false
}

nonisolated struct SystèmeSimulé: Sendable, Identifiable, Hashable {
    let id: String
    let nom: String
    let octets: UInt64
    let utilisé: Date?
    /// Une version plus récente du même système est installée à côté.
    var dépassé = false
    var commande: String { "xcrun simctl runtime delete " + id }
}

/// Les apps installées par identifiant et par nom normalisé, pour relier une ligne de Ménage à
/// son app sans relire /Applications à chaque dessin.
nonisolated struct IndexDesApps: Sendable {
    var apps: [AppInstallée] = []
    var parNom: [String: String] = [:]
    var parIdentifiant: [String: String] = [:]

    static func nom(_ info: [String: Any]) -> String? {
        ["CFBundleDisplayName", "CFBundleName"].compactMap { (info[$0] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines.union(.controlCharacters).union(CharacterSet(charactersIn: "\u{200E}\u{200F}"))) }
            .first { !$0.isEmpty }
    }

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
            let nom = nom(paquet?.infoDictionary ?? [:]) ?? ((chemin as NSString).lastPathComponent as NSString).deletingPathExtension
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
    let apps: [String]
    var id: String { apps.joined(separator: "|") }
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
    /// OÙ EST LA PLACE : chaque dossier du compte, puis les quelques dossiers de Library qui pèsent. Ce
    /// qui se nettoie (caches, compilations) a déjà ses lignes dans l'analyse : ici, un seul total chacun.
    static func emplacements() -> [EmplacementMénage] {
        let maison = NSHomeDirectory(), biblio = maison + "/Library"
        let fm = FileManager.default
        var tous: [EmplacementMénage] = [
            .init(id: "/Applications", nom: String(localized: "Applications", comment: "Emplacement de la rubrique Ménage"),
                  explication: String(localized: "Une app se désinstalle avec ce qu'elle a laissé ailleurs, depuis la section des apps.", comment: "Emplacement de la rubrique Ménage"), genre: .données),
            .init(id: maison + "/Downloads", nom: String(localized: "Téléchargements", comment: "Emplacement de la rubrique Ménage"),
                  explication: String(localized: "Rien ne s'y refait tout seul : ne jette que ce que tu reconnais.", comment: "Emplacement de la rubrique Ménage"), genre: .téléchargements),
            .init(id: biblio + "/Developer/Xcode", nom: String(localized: "Fichiers d'Xcode", comment: "Emplacement de la rubrique Ménage"),
                  explication: String(localized: "Compilations, symboles d'appareils et archives. Les archives des versions distribuées se gardent : elles servent à lire leurs rapports de plantage.", comment: "Emplacement de la rubrique Ménage"), genre: .xcode),
            .init(id: biblio + "/Developer/CoreSimulator/Devices", nom: String(localized: "Simulateurs", comment: "Emplacement de la rubrique Ménage"),
                  explication: String(localized: "Un dossier par simulateur, avec ses apps et ses données.", comment: "Emplacement de la rubrique Ménage"), genre: .simulateur),
            .init(id: biblio + "/Caches", nom: String(localized: "Caches des apps", comment: "Nettoyage, catégorie"),
                  explication: String(localized: "Ce que les apps gardent pour aller plus vite. Elles le refont.", comment: "Emplacement de la rubrique Ménage"), genre: .cache),
        ]
        // SEULEMENT AVEC L'ACCÈS COMPLET AU DISQUE : sans lui, macOS demanderait une autorisation pour les
        // données de chaque app, et refuserait la corbeille.
        if AnalyseDeNettoyage.accèsCompletAuDisque() {
            tous += [
                .init(id: maison + "/.Trash", nom: String(localized: "Corbeille", comment: "Emplacement de la rubrique Ménage"),
                      explication: String(localized: "Ce que tu as déjà jeté. La place ne revient qu'une fois la corbeille vidée, depuis le Finder.", comment: "Emplacement de la rubrique Ménage"), genre: .corbeille),
                .init(id: biblio + "/Application Support", nom: String(localized: "Données des apps", comment: "Emplacement de la rubrique Ménage"),
                      explication: String(localized: "Ce que les apps rangent pour elles. Celui d'une app installée se retire en la désinstallant.", comment: "Emplacement de la rubrique Ménage"), genre: .données),
                .init(id: biblio + "/Containers", nom: String(localized: "Données des apps de l'App Store", comment: "Emplacement de la rubrique Ménage"),
                      explication: String(localized: "Ce que les apps rangent pour elles. Celui d'une app installée se retire en la désinstallant.", comment: "Emplacement de la rubrique Ménage"), genre: .données),
                .init(id: biblio + "/Group Containers", nom: String(localized: "Données partagées entre apps", comment: "Emplacement de la rubrique Ménage"),
                      explication: String(localized: "Ce que les apps rangent pour elles. Celui d'une app installée se retire en la désinstallant.", comment: "Emplacement de la rubrique Ménage"), genre: .données),
            ]
        }
        let exclus: Set<String> = ["Library", "Downloads", ".Trash"]
        for nom in ((try? fm.contentsOfDirectory(atPath: maison)) ?? []).sorted() where !exclus.contains(nom) {
            let chemin = maison + "/" + nom
            guard let v = try? URL(fileURLWithPath: chemin).resourceValues(forKeys: [.isSymbolicLinkKey, .isDirectoryKey]), v.isDirectory == true, v.isSymbolicLink != true else { continue }
            tous.append(.init(id: chemin, nom: nom,
                              explication: nom.hasPrefix(".")
                                ? String(localized: "Un dossier caché de ton compte, le plus souvent rempli par un outil en ligne de commande.", comment: "Emplacement de la rubrique Ménage")
                                : String(localized: "Un dossier de ton compte. Ce qui s'y trouve est à toi : rien ne s'y refait tout seul.", comment: "Emplacement de la rubrique Ménage"),
                              genre: .personnel))
        }
        return tous.filter { fm.fileExists(atPath: $0.id) }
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

    @concurrent
    static func mesure(_ e: EmplacementMénage) async -> MesureMénage {
        let horloge = ContinuousClock()
        let début = horloge.now
        do { _ = try FileManager.default.contentsOfDirectory(atPath: e.id) } catch {
            let texte = (error as NSError).code != NSFileReadNoPermissionError ? error.localizedDescription
                : String(localized: "macOS refuse la lecture de ce dossier à Vigyl.", comment: "Refus d'une mesure de la rubrique Ménage")
            return MesureMénage(emplacement: e, octets: 0, fichiers: 0, illisibles: 0, refus: texte, durée: horloge.now - début, interrompue: false)
        }
        let aEmm = (e.genre == .personnel || e.genre == .téléchargements) && !e.nom.hasPrefix(".")
        let p = Parcours.lis(e.id, retient: aEmm)
        var m = MesureMénage(emplacement: e, octets: p.octets, fichiers: p.fichiers, illisibles: p.illisibles, refus: nil,
                             durée: horloge.now - début, interrompue: p.interrompu, gros: p.gros, projets: p.projets, enfants: p.enfants, nonParcourus: p.nonParcourus)
        m.écrit = p.écrit
        return m
    }

    /// Les appareils simulés, d'après les sous dossiers déjà mesurés et la fiche de chacun.
    static func simulateurs(_ enfants: [EnfantMesuré]) -> [SimulateurMesuré] {
        enfants.compactMap { d in
            guard let f = NSDictionary(contentsOfFile: d.chemin + "/device.plist"), let nom = f["name"] as? String, UUID(uuidString: d.nom) != nil else { return nil }
            // « com.apple.CoreSimulator.SimRuntime.iOS-26-1 » : iOS 26.1.
            let morceaux = ((f["runtime"] as? String) ?? "").split(separator: ".").last?.split(separator: "-").map(String.init) ?? []
            // Les nombres qui suivent le nom, et eux seuls : « iOS-27-2-iPhone19-4 » est iOS 27.2 pour un modèle.
            let système = morceaux.isEmpty ? "" : morceaux[0] + " " + morceaux.dropFirst().prefix { Int($0) != nil }.joined(separator: ".")
            return SimulateurMesuré(id: d.nom, nom: nom, système: système, octets: d.octets, écrit: d.écrit, allumé: (f["state"] as? Int) == 3,
                                    systèmeÀPart: morceaux.dropFirst().contains { Int($0) == nil })
        }
        .sorted { $0.octets > $1.octets }
    }

    static let dossierDesSimulateurs = NSHomeDirectory() + "/Library/Developer/CoreSimulator/Devices"

    private static func outilDesSimulateurs() async -> String? {
        guard let c = try? await Commande.lance("/usr/bin/xcode-select", ["-p"], délaiMaximal: 5), c.code == 0 else { return nil }
        let outil = c.sortieNettoyée.trimmingCharacters(in: .whitespacesAndNewlines) + "/usr/bin/simctl"
        return FileManager.default.isExecutableFile(atPath: outil) ? outil : nil
    }

    /// Retire de la liste d'Xcode des appareils dont le dossier est déjà à la corbeille. Rend l'erreur, ou nil.
    static func oublieLesSimulateurs(_ ids: [String]) async -> String? {
        guard let outil = await outilDesSimulateurs() else { return String(localized: "l'outil d'Xcode est introuvable", comment: "Trace de la rubrique Ménage") }
        do {
            // 60 s : quarante appareils en un appel, et la première question réveille le service.
            let r = try await Commande.lance(outil, ["delete"] + ids, délaiMaximal: 60)
            return r.code == 0 ? nil : String(r.sortieNettoyée.prefix(300))
        } catch { return String(describing: error) }
    }

    /// CE QU'XCODE SAIT DE SES SIMULATEURS, par l'outil d'Apple, qui n'en démarre aucun. Appelé directement
    /// dans Xcode : `xcrun`, sans Xcode, ouvrirait la fenêtre d'installation des outils de développement.
    /// nil : pas d'Xcode, ou pas de réponse. Rien n'est alors dit « mort ».
    static func simctl() async -> (morts: Set<String>, systèmes: [SystèmeSimulé])? {
        guard let outil = await outilDesSimulateurs(),
              // 20 s : la première question réveille le service des simulateurs.
              let r = try? await Commande.lance(outil, ["list", "devices", "-j"], délaiMaximal: 20), r.code == 0,
              let j = try? JSONSerialization.jsonObject(with: Data(r.sortieNettoyée.utf8)) as? [String: Any], let d = j["devices"] as? [String: [[String: Any]]] else { return nil }
        let morts = Set(d.values.joined().filter { ($0["isAvailable"] as? Bool) == false }.compactMap { $0["udid"] as? String })
        var systèmes: [SystèmeSimulé] = []
        if let r = try? await Commande.lance(outil, ["runtime", "list", "-j"], délaiMaximal: 20), r.code == 0,
           let j = try? JSONSerialization.jsonObject(with: Data(r.sortieNettoyée.utf8)) as? [String: [String: Any]] {
            let dates = ISO8601DateFormatter()
            let tous = j.values.compactMap { x -> (SystèmeSimulé, String, String)? in
                guard let id = x["identifier"] as? String, let v = x["version"] as? String, (x["deletable"] as? Bool) == true else { return nil }
                let genre = (x["runtimeIdentifier"] as? String)?.split(separator: ".").last?.split(separator: "-").first.map(String.init) ?? "iOS"
                return (SystèmeSimulé(id: id, nom: genre + " " + v, octets: (x["sizeBytes"] as? NSNumber)?.uint64Value ?? 0, utilisé: (x["lastUsedAt"] as? String).flatMap(dates.date)), genre, v)
            }
            systèmes = tous.map { s, g, v in
                var s = s
                s.dépassé = tous.contains { $0.1 == g && $0.2.compare(v, options: .numeric) == .orderedDescending }
                return s
            }.sorted { $0.octets > $1.octets }
        }
        return (morts, systèmes)
    }

    static func sansDéménagement(_ l: [AppInstallée]) -> [AppInstallée] {
        func minute(_ d: Date) -> Int { Int(d.timeIntervalSince1970 / 60) }
        let parMinute = Dictionary(grouping: l.compactMap(\.arrivée), by: minute).mapValues(\.count)
        return l.map { a in
            var a = a
            if let d = a.arrivée, parMinute[minute(d), default: 0] >= 5,
               let m = (try? URL(fileURLWithPath: a.id).resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate { a.arrivée = min(d, m) }
            return a
        }
    }

    @concurrent
    static func mesureLApp(_ a: AppInstallée) async -> AppInstallée {
        var a = a
        let p = Parcours.lis(a.id)
        a.octets = p.fichiers == 0 ? nil : p.octets
        a.ouverte = AnalyseDeNettoyage.dernièreOuverture(a.id)
        a.arrivée = (try? URL(fileURLWithPath: a.id).resourceValues(forKeys: [.addedToDirectoryDateKey]))?.addedToDirectoryDate
        if a.ouverte == nil, let id = a.identifiant {
            let b = NSHomeDirectory() + "/Library"
            let traces = ["/Preferences/\(id).plist", "/Saved Application State/\(id).savedState", "/HTTPStorages/\(id)", "/Caches/\(id)", "/Application Support/\(id)", "/Application Support/\(a.nom)"]
                + (AnalyseDeNettoyage.accèsCompletAuDisque() ? ["/Containers/\(id)/Data/Library/Preferences/\(id).plist", "/Containers/\(id)/Data/Library/Saved Application State"] : [])
            a.réglages = traces.compactMap { (try? FileManager.default.attributesOfItem(atPath: b + $0))?[.modificationDate] as? Date }.max()
        }
        return a
    }
}

@MainActor @Observable
final class Ménage {
    static let partagé = Ménage()

    private(set) var mesures: [MesureMénage] = []
    private(set) var simulateurs: [SimulateurMesuré] = []
    private(set) var systèmesSimulés: [SystèmeSimulé] = []
    private(set) var disques: [DisqueMénage] = []
    /// Ce que la seconde moitié de l'analyse lit en ce moment.
    var étape = ""
    private(set) var faits = 0
    private(set) var àFaire = 0
    private(set) var terminéeÀ: Date?
    private(set) var duréeTotale: Duration?
    private(set) var mesureEnCours = false
    /// Les apps installées, du plus gros paquet au plus petit, mesurées après les dossiers.
    private(set) var applications: [AppInstallée] = []
    /// La feuille de désinstallation ouverte, nil sinon.
    var demande: DemandeDeDésinstallation?

    func demandeDésinstallation(_ app: String) { demande = DemandeDeDésinstallation(apps: [app]) }
    func demandeDésinstallation(_ apps: [String]) { if !apps.isEmpty { demande = DemandeDeDésinstallation(apps: apps) } }

    var appsCochées: Set<String> = []
    /// Dans l'ordre de la liste, et seulement celles qui y sont encore.
    var appsChoisies: [AppInstallée] { applications.filter { appsCochées.contains($0.id) } }

    /// Après une désinstallation : les lignes et les apps jetées disparaissent sans nouvelle mesure.
    func retire(_ chemins: Set<String>) {
        mesures.removeAll { chemins.contains($0.id) }
        applications.removeAll { chemins.contains($0.id) }
        appsCochées.subtract(chemins)
        simulateurs.removeAll { chemins.contains(CatalogueMénage.dossierDesSimulateurs + "/" + $0.id) }
        for i in mesures.indices where mesures[i].app.map(chemins.contains) == true { mesures[i].app = nil }
    }

    var total: UInt64 { mesures.reduce(0) { $0 + $1.octets } }
    /// La corbeille : de la place déjà jetée, pas encore rendue.
    var corbeille: UInt64 { mesures.first { $0.emplacement.genre == .corbeille }?.octets ?? 0 }

    func relisLesDisques() {
        Task { disques = await Task.detached(priority: .userInitiated) { CatalogueMénage.disques() }.value }
    }

    private func range(_ apps: [AppInstallée]) {
        applications = CatalogueMénage.sansDéménagement(apps).sorted { ($0.octets ?? 0) > ($1.octets ?? 0) }
    }
    private static func pèse(_ l: [AppInstallée], _ faite: (AppInstallée) -> Void) async -> [AppInstallée] {
        var apps: [AppInstallée] = []
        await withTaskGroup(of: AppInstallée.self) { groupe in
            var reste = l[...]
            for _ in 0..<ensemble { if let a = reste.popFirst() { groupe.addTask { await CatalogueMénage.mesureLApp(a) } } }
            while let a = await groupe.next() {
                apps.append(a)
                faite(a)
                if !Task.isCancelled, let a = reste.popFirst() { groupe.addTask { await CatalogueMénage.mesureLApp(a) } }
            }
        }
        return apps
    }

    /// LES APPS SEULES, SANS ANALYSER LE RESTE : ouvrir l'onglet « Désinstaller » suffit. Une app déjà pesée ne l'est pas
    /// deux fois ; une app arrivée ou partie depuis se voit au retour sur l'onglet.
    private(set) var appsEnLecture = false
    func lisLesApps(trace: @escaping @MainActor (String) -> Void) async {
        #if DEBUG
        guard !MacFictif.actif || applications.isEmpty else { return }
        #endif
        guard !appsEnLecture else { return }
        appsEnLecture = true
        defer { appsEnLecture = false }
        let horloge = ContinuousClock(), début = horloge.now
        let index = await Task.detached(priority: .userInitiated) { IndexDesApps.lis() }.value
        let là = Set(index.apps.map(\.id)), connues = Set(applications.map(\.id))
        let nouvelles = index.apps.filter { !connues.contains($0.id) }
        guard !nouvelles.isEmpty || !connues.isSubset(of: là) else { return }
        let pesées = await Self.pèse(nouvelles) { _ in }
        guard !Task.isCancelled else { return }
        // Relue ici : une analyse a pu finir pendant la pesée.
        let gardées = applications.filter { là.contains($0.id) }, déjà = Set(gardées.map(\.id))
        range(gardées + pesées.filter { !déjà.contains($0.id) })
        let n = applications.count, ms = Vigie.ms(horloge.now - début)
        trace(String(localized: "apps lues sans analyse : \(n), \(nouvelles.count) pesées, en \(ms) ms", comment: "Trace de la rubrique Ménage"))
    }

    /// 4 dossiers à la fois : `hypothèse`, le disque d'un Mac récent sert plusieurs lectures sans ralentir ;
    /// le journal dit la durée de chaque mesure.
    private static let ensemble = 4

    func mesure(trace: @escaping @MainActor (String) -> Void) async {
        mesureEnCours = true
        faits = 0
        terminéeÀ = nil
        defer { mesureEnCours = false }
        let horloge = ContinuousClock()
        let début = horloge.now
        let (liste, lus, index) = await Task.detached(priority: .userInitiated) {
            (CatalogueMénage.emplacements(), CatalogueMénage.disques(), IndexDesApps.lis())
        }.value
        disques = lus
        àFaire = liste.count + index.apps.count
        var trouvées: [MesureMénage] = []
        await withTaskGroup(of: MesureMénage.self) { groupe in
            var reste = liste[...]
            for _ in 0..<Self.ensemble { if let e = reste.popFirst() { groupe.addTask { await CatalogueMénage.mesure(e) } } }
            while var m = await groupe.next() {
                m.app = index.app(pour: m.emplacement)
                trouvées.append(m)
                faits += 1
                étape = m.emplacement.cheminCourt
                if !Task.isCancelled, let e = reste.popFirst() { groupe.addTask { await CatalogueMénage.mesure(e) } }
            }
        }
        guard !Task.isCancelled else { return }
        trouvées.sort { $0.octets > $1.octets }
        let devices = trouvées.first { $0.emplacement.genre == .simulateur }?.enfants ?? []
        let appareils = await Task.detached(priority: .userInitiated) { CatalogueMénage.simulateurs(devices) }.value
        let xcode = devices.isEmpty ? nil : await CatalogueMénage.simctl()
        simulateurs = appareils.map { s in var s = s; s.mort = xcode?.morts.contains(s.id) ?? false; return s }
        systèmesSimulés = xcode?.systèmes ?? []
        mesures = trouvées
        let apps = await Self.pèse(index.apps) { self.faits += 1; self.étape = $0.nom }
        guard !Task.isCancelled else { return }
        range(apps)
        terminéeÀ = Date()
        let d = horloge.now - début
        duréeTotale = d
        let refusés = mesures.filter { $0.refus != nil }.count, n = mesures.count, taille = Octets.lisible(Int(clamping: total)), ms = Vigie.ms(d)
        trace(String(localized: "mesure terminée : \(n) emplacements, \(taille), \(refusés) refusés, en \(ms) ms", comment: "Trace de la rubrique Ménage"))
        trace(String(localized: "  \(applications.count) apps installées mesurées, \(mesures.filter { $0.app != nil }.count) dossiers reliés à une app", comment: "Trace de la rubrique Ménage"))
        for d in disques {
            trace(String(localized: "  disque \(d.nom) : \(Octets.lisible(Int(clamping: d.libre))) libres sur \(Octets.lisible(Int(clamping: d.total)))", comment: "Trace de la rubrique Ménage"))
        }
        for m in mesures where m.refus != nil {
            trace(String(localized: "  refusé : \(m.emplacement.cheminCourt), \(m.refus ?? "")", comment: "Trace de la rubrique Ménage"))
        }
        for m in mesures.prefix(5) {
            trace(String(localized: "  \(m.emplacement.cheminCourt) : \(Octets.lisible(Int(clamping: m.octets))), \(m.fichiers) fichiers, \(m.illisibles) illisibles, lu en \(Vigie.ms(m.durée)) ms", comment: "Trace de la rubrique Ménage"))
        }
    }
}

#if DEBUG
extension Ménage {
    func montreLeMacFictif(disques d: [DisqueMénage], mesures m: [MesureMénage], applications a: [AppInstallée], simulateurs s: [SimulateurMesuré]) {
        (disques, mesures, applications, simulateurs, systèmesSimulés) = (d, m, a, s, [])
    }
}
#endif
