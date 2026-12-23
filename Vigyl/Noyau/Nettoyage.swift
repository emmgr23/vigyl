//  Nettoyage.swift
//  Vigyl
//
//  L'ANALYSE ET LE JET DU NETTOYAGE. Les règles (ce qui est un reste, ce qui n'est jamais proposé)
//  sont dans RèglesDeNettoyage.swift ; ici, la lecture du disque, l'état de la fenêtre et la mise à
//  la corbeille.
//
//  Ce que Vigyl ne regarde pas, et le dit : ~/Library/Containers et Group Containers (macOS
//  demanderait une autorisation pour chaque app), /Library (à macOS, il faudrait un mot de passe,
//  D4), la corbeille elle même (accès complet au disque).

import AppKit
import CoreServices
import Foundation
import Observation

nonisolated struct CheminMesuré: Sendable, Hashable, Identifiable {
    let chemin: String
    let octets: UInt64
    var id: String { chemin }
    var court: String { chemin.replacingOccurrences(of: NSHomeDirectory(), with: "~") }
}

nonisolated struct ÉlémentANettoyer: Sendable, Identifiable, Hashable {
    enum Catégorie: Int, Sendable, CaseIterable, Comparable, Identifiable {
        case restes, caches, journaux, développeur, captures, installateurs, whatsapp
        var id: Int { rawValue }
        static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
    }
    /// Le premier chemin : deux éléments ne partagent jamais un chemin.
    var id: String { chemins.first?.chemin ?? titre }
    let catégorie: Catégorie
    let titre: String
    /// Pourquoi il est proposé, et pourquoi il est coché ou non.
    let raison: String
    let chemins: [CheminMesuré]
    let dernièreÉcriture: Date?
    let cochéDAvance: Bool
    /// Non nil : la case est éteinte, et ceci dit pourquoi (« l'app est ouverte »).
    var bloqué: String? = nil
    /// Restes : l'identifiant de l'app partie, revérifié avant le jet. Caches : celui de l'app à
    /// qui est le cache, qui ne doit pas s'être ouverte entre temps.
    var identifiant: String? = nil

    var octets: UInt64 { chemins.reduce(0) { $0 + $1.octets } }
}

nonisolated struct RapportDeNettoyage: Sendable {
    var éléments: [ÉlémentANettoyer] = []
    /// Dossiers de portefeuilles, de clés ou de mots de passe : vus, comptés, jamais proposés.
    var sensibles = 0
    /// Programmes reconnus dans l'inventaire : ce à quoi les restes ont été comparés.
    var programmes = 0
    /// Dossiers que macOS a refusé de lire : un compte bas veut alors dire « pas le droit ».
    var refusés: [String] = []
    var durée: Duration = .zero
    var interrompue = false
}

nonisolated enum AnalyseDeNettoyage {

    // MARK: L'inventaire

    /// Tout ce qui est installé, le plus large possible : un oubli ici fait un faux reste. Les apps
    /// et ce qu'elles embarquent, les greffons (audio, préférences, économiseurs, méthodes de
    /// saisie), les services de lancement dont le programme existe, et ce qui tourne.
    static func inventaire(ouvertes: [String]) -> ParcDApps {
        let fm = FileManager.default
        let maison = NSHomeDirectory()
        var parc = ParcDApps()

        func lis(_ paquet: String, embarqués: Bool) {
            guard let b = Bundle(path: paquet) else { return }
            if let id = b.bundleIdentifier { parc.ajoute(identifiant: id) }
            for n in [((paquet as NSString).lastPathComponent as NSString).deletingPathExtension,
                      b.infoDictionary?["CFBundleName"] as? String, b.infoDictionary?["CFBundleDisplayName"] as? String].compactMap({ $0 }) {
                parc.noms.insert(RèglesDeNettoyage.normalise(n))
            }
            guard embarqués else { return }
            for sous in ["Contents/Library/LoginItems", "Contents/Library/SystemExtensions", "Contents/Library/LaunchServices",
                         "Contents/PlugIns", "Contents/Extensions", "Contents/XPCServices", "Contents/Frameworks", "Contents/Helpers",
                         "Contents/MacOS", "Contents/Resources", "Contents/Applications"] {
                for n in (try? fm.contentsOfDirectory(atPath: paquet + "/" + sous)) ?? [] {
                    if sous.hasSuffix("LaunchServices") { parc.ajoute(identifiant: n); continue }
                    guard ["app", "appex", "xpc", "systemextension", "framework", "bundle", "plugin"].contains((n as NSString).pathExtension.lowercased()) else { continue }
                    if let id = Bundle(path: paquet + "/" + sous + "/" + n)?.bundleIdentifier { parc.ajoute(identifiant: id) }
                }
            }
        }

        // 2 niveaux : « /Applications/Adobe Photoshop 2026/Adobe Photoshop 2026.app », « /Applications/Utilities ».
        for racine in ["/Applications", maison + "/Applications", "/System/Applications", "/System/Library/CoreServices", "/System/Library/CoreServices/Applications"] {
            for n in (try? fm.contentsOfDirectory(atPath: racine)) ?? [] where !n.hasPrefix(".") {
                let chemin = racine + "/" + n
                if n.hasSuffix(".app") { lis(chemin, embarqués: !racine.hasPrefix("/System")); continue }
                guard !racine.hasPrefix("/System/Library") else { continue }
                for m in (try? fm.contentsOfDirectory(atPath: chemin)) ?? [] where m.hasSuffix(".app") { lis(chemin + "/" + m, embarqués: true) }
            }
        }
        for base in ["/Library", maison + "/Library"] {
            for sous in ["Audio/Plug-Ins/Components", "Audio/Plug-Ins/VST", "Audio/Plug-Ins/VST3", "Audio/Plug-Ins/CLAP", "Audio/Plug-Ins/HAL",
                         "Application Support/Avid/Audio/Plug-Ins", "PreferencePanes", "Screen Savers", "Input Methods", "QuickLook", "Spotlight",
                         "Internet Plug-Ins", "Extensions", "SystemExtensions", "Services", "Fonts"] {
                for n in (try? fm.contentsOfDirectory(atPath: base + "/" + sous)) ?? [] where !n.hasPrefix(".") { lis(base + "/" + sous + "/" + n, embarqués: false) }
            }
            for sous in ["LaunchAgents", "LaunchDaemons"] {
                for n in (try? fm.contentsOfDirectory(atPath: base + "/" + sous)) ?? [] where n.hasSuffix(".plist") {
                    guard let d = NSDictionary(contentsOfFile: base + "/" + sous + "/" + n) else { continue }
                    let programme = (d["Program"] as? String) ?? (d["ProgramArguments"] as? [String])?.first
                    if let programme, fm.fileExists(atPath: programme), let label = d["Label"] as? String { parc.ajoute(identifiant: label) }
                }
            }
        }
        for n in (try? fm.contentsOfDirectory(atPath: "/Library/PrivilegedHelperTools")) ?? [] { parc.ajoute(identifiant: n) }
        for id in ouvertes { parc.ajoute(identifiant: id) }
        return parc
    }

    /// Le registre des apps de macOS (LaunchServices) connaît aussi celles que l'inventaire ne
    /// voit pas : sur un disque externe, dans Téléchargements, dans DerivedData.
    static func connueDeMacOS(_ identifiant: String) -> Bool {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: identifiant) != nil
    }

    // MARK: Mesurer

    struct Mesure: Sendable { var octets: UInt64 = 0; var fichiers = 0; var écrit: Date? }

    /// Taille allouée et date du fichier écrit le plus récemment : la date d'un dossier ne change
    /// pas quand un fichier s'écrit deux niveaux plus bas. Liens symboliques jamais suivis.
    static func mesure(_ chemin: String) -> Mesure? {
        let clés: Set<URLResourceKey> = [.isRegularFileKey, .isDirectoryKey, .isSymbolicLinkKey, .totalFileAllocatedSizeKey, .fileAllocatedSizeKey, .contentModificationDateKey]
        let url = URL(fileURLWithPath: chemin)
        guard let v = try? url.resourceValues(forKeys: clés), v.isSymbolicLink != true else { return nil }
        guard v.isDirectory == true else {
            return Mesure(octets: UInt64(v.totalFileAllocatedSize ?? v.fileAllocatedSize ?? 0), fichiers: 1, écrit: v.contentModificationDate)
        }
        guard (try? FileManager.default.contentsOfDirectory(atPath: chemin)) != nil else { return nil }
        var m = Mesure(écrit: v.contentModificationDate)
        var vus = 0
        let énum = FileManager.default.enumerator(at: url, includingPropertiesForKeys: Array(clés), options: [])
        while let u = énum?.nextObject() as? URL {
            vus += 1
            // 4 096 : le même pas que la mesure de Ménage, quelques millisecondes entre deux vérifications.
            if vus % 4_096 == 0, Task.isCancelled { return nil }
            guard let w = try? u.resourceValues(forKeys: clés), w.isRegularFile == true else { continue }
            m.fichiers += 1
            m.octets += UInt64(w.totalFileAllocatedSize ?? w.fileAllocatedSize ?? 0)
            if let d = w.contentModificationDate, d > (m.écrit ?? .distantPast) { m.écrit = d }
        }
        return m
    }

    static func dernièreOuverture(_ chemin: String) -> Date? {
        guard let item = MDItemCreate(kCFAllocatorDefault, chemin as CFString) else { return nil }
        return MDItemCopyAttribute(item, kMDItemLastUsedDate) as? Date
    }

    /// Le dossier où macOS range les captures : celui des Réglages, sinon le Bureau.
    static func dossierDesCaptures() -> String {
        let lu = CFPreferencesCopyAppValue("location" as CFString, "com.apple.screencapture" as CFString) as? String
        let chemin = ((lu ?? "~/Desktop") as NSString).expandingTildeInPath
        return (chemin as NSString).standardizingPath
    }

    static func fichiersSeuls() -> [String] { [NSHomeDirectory() + "/Downloads", dossierDesCaptures()] }

    // MARK: L'analyse

    /// 1 Mo : en dessous, un cache ne vaut pas une ligne à lire. Les restes, eux, sont montrés
    /// quelle que soit leur taille : ce qu'on nettoie là, c'est le désordre, pas la place.
    static let tailleMinimale: UInt64 = 1_048_576

    /// Ces dossiers de ~/Library/Caches sont à macOS sans porter son nom.
    static let cachesDeMacOS: Set<String> = ["cloudkit", "familycircle", "geoservices", "gamekit", "passkit", "animoji", "metadata", "temporaryitems", "vigyl"]

    /// Les caches rangés sous le nom d'un éditeur, et l'app à qui ils sont.
    static let cachesParÉditeur: [String: String] = ["google": "com.google.chrome", "bravesoftware": "com.brave.browser", "firefox": "org.mozilla.firefox", "mozilla": "org.mozilla.firefox"]

    @concurrent
    static func analyse(délai: Int, ouvertes: [String], progrès: @escaping @MainActor @Sendable (String) -> Void) async -> RapportDeNettoyage {
        let horloge = ContinuousClock()
        let début = horloge.now
        let maintenant = Date()
        let fm = FileManager.default
        let maison = NSHomeDirectory()
        let biblio = maison + "/Library"
        var rapport = RapportDeNettoyage()
        var pris = Set<String>()
        let seuls = fichiersSeuls()

        func jours(_ d: Date?) -> Int? { RèglesDeNettoyage.jours(depuis: d, maintenant: maintenant) }
        func contenu(_ dossier: String) -> [String] {
            do { return try fm.contentsOfDirectory(atPath: dossier).filter { !$0.hasPrefix(".") || dossier.hasSuffix("/.cache") }.sorted() } catch {
                if fm.fileExists(atPath: dossier) { rapport.refusés.append(dossier.replacingOccurrences(of: maison, with: "~")) }
                return []
            }
        }
        /// Le même barrage qu'au jet : rien n'est montré qui ne pourrait pas être jeté.
        func montrable(_ chemin: String) -> Bool {
            var dossier: ObjCBool = false
            guard !pris.contains(chemin), fm.fileExists(atPath: chemin, isDirectory: &dossier) else { return false }
            return RèglesDeNettoyage.jetable(chemin, maison: maison, fichiersSeuls: seuls, estDossier: dossier.boolValue)
        }
        func ilYA(_ j: Int?) -> String {
            guard let j else { return String(localized: "date d'écriture illisible", comment: "Nettoyage, raison d'une ligne") }
            return j == 0 ? String(localized: "écrit aujourd'hui", comment: "Nettoyage, raison d'une ligne")
                          : String(localized: "rien d'écrit depuis \(j) jours", comment: "Nettoyage, raison d'une ligne ; accordé au pluriel par le catalogue")
        }

        await progrès(String(localized: "Les programmes installés", comment: "Nettoyage, étape de l'analyse"))
        let parc = inventaire(ouvertes: ouvertes)
        let enCours = Set(ouvertes.map { $0.lowercased() })
        rapport.programmes = parc.identifiants.count
        func ouverte(_ id: String) -> Bool { enCours.contains { $0 == id || $0.hasPrefix(id + ".") || id.hasPrefix($0 + ".") } }

        // MARK: 1. Les restes
        struct Reste { var nom: String; var verdict: RèglesDeNettoyage.Verdict; var refaisables: [String] = []; var données: [String] = [] }
        var restes: [String: Reste] = [:]
        let endroits = ["Caches", "HTTPStorages", "WebKit", "Saved Application State", "Logs", "Cookies", "Preferences", "Application Support"]
        for e in endroits {
            await progrès("~/Library/" + e)
            for n in contenu(biblio + "/" + e) {
                if RèglesDeNettoyage.estSensible(n) { rapport.sensibles += 1; continue }
                guard let id = RèglesDeNettoyage.identifiant(dans: n) else { continue }
                if e == "Preferences", !n.hasSuffix(".plist") { continue }
                let v = RèglesDeNettoyage.verdict(id, parc: parc)
                guard v == .absente || v == .éditeurPrésent, !connueDeMacOS(id) else { continue }
                let chemin = biblio + "/" + e + "/" + n
                guard montrable(chemin) else { continue }
                var r = restes[id] ?? Reste(nom: id, verdict: v)
                if e == "Application Support" { r.données.append(chemin) } else { r.refaisables.append(chemin) }
                restes[id] = r
            }
        }
        // Une aide se range avec son app : « com.electron.pinokio.helper » sous « com.electron.pinokio ».
        for id in restes.keys.sorted(by: { $0.count > $1.count }) {
            guard let parent = restes.keys.filter({ id.hasPrefix($0 + ".") }).min(by: { $0.count < $1.count }), let r = restes[id] else { continue }
            restes[parent]?.refaisables += r.refaisables
            restes[parent]?.données += r.données
            restes[id] = nil
        }
        // LE NOM SEUL NE SUFFIT JAMAIS. « Application Support/Pinokio » n'est lié à l'app partie que
        // parce qu'un autre dossier porte « com.electron.pinokio », et qu'aucune app installée ne
        // s'appelle Pinokio.
        for (id, r) in restes where r.verdict == .absente {
            guard let dernier = id.split(separator: ".").last.map(String.init) else { continue }
            let k = RèglesDeNettoyage.normalise(dernier)
            guard k.count >= Désinstallation.longueurMinimale, !Désinstallation.nomsCommuns.contains(k), !parc.noms.contains(k) else { continue }
            for e in ["Application Support", "Caches", "Logs"] {
                for n in (try? fm.contentsOfDirectory(atPath: biblio + "/" + e)) ?? [] where RèglesDeNettoyage.normalise(n) == k {
                    let chemin = biblio + "/" + e + "/" + n
                    guard montrable(chemin) else { continue }
                    if e == "Application Support" { restes[id]?.données.append(chemin) } else { restes[id]?.refaisables.append(chemin) }
                    restes[id]?.nom = n
                }
            }
        }
        for (id, r) in restes.sorted(by: { $0.key < $1.key }) {
            if Task.isCancelled { break }
            await progrès(r.nom)
            for (chemins, données) in [(r.refaisables, false), (r.données, true)] where !chemins.isEmpty {
                var mesurés: [CheminMesuré] = []
                var écrit: Date?
                for c in Set(chemins).sorted() where !pris.contains(c) {
                    guard let m = mesure(c) else { continue }
                    mesurés.append(CheminMesuré(chemin: c, octets: m.octets))
                    if let d = m.écrit, d > (écrit ?? .distantPast) { écrit = d }
                    pris.insert(c)
                }
                guard !mesurés.isEmpty else { continue }
                let j = jours(écrit)
                let coché = RèglesDeNettoyage.cocheUnReste(r.verdict, données: données, jours: j)
                let raison: String = if données {
                    String(localized: "Ses données : elles peuvent contenir ce que tu as créé avec. Regarde avant de cocher (\(ilYA(j))).", comment: "Nettoyage, raison d'une ligne")
                } else if r.verdict == .éditeurPrésent {
                    String(localized: "L'app n'est plus là, mais une autre app du même éditeur l'est : elles peuvent partager ceci (\(ilYA(j))).", comment: "Nettoyage, raison d'une ligne")
                } else if coché {
                    String(localized: "L'app n'est plus sur ce Mac, \(ilYA(j)).", comment: "Nettoyage, raison d'une ligne")
                } else {
                    String(localized: "Aucune app trouvée, mais écrit récemment : un programme s'en sert peut être encore (\(ilYA(j))).", comment: "Nettoyage, raison d'une ligne")
                }
                rapport.éléments.append(.init(catégorie: .restes,
                                              titre: données ? String(localized: "\(r.nom), ses données", comment: "Nettoyage, titre d'une ligne") : r.nom,
                                              raison: raison, chemins: mesurés, dernièreÉcriture: écrit, cochéDAvance: coché, identifiant: id))
            }
        }

        // MARK: 2. Les outils de développement
        let xcodeOuvert = ouverte("com.apple.dt.xcode"), simulateurOuvert = ouverte("com.apple.iphonesimulator")
        let xcode = biblio + "/Developer/Xcode"
        func ajouteDév(_ titre: String, _ chemins: [String], coché: (Int?) -> Bool, raison: (Int?) -> String) async {
            guard !Task.isCancelled else { return }
            await progrès(titre)
            var mesurés: [CheminMesuré] = []
            var écrit: Date?
            for c in chemins where montrable(c) {
                guard let m = mesure(c) else { continue }
                mesurés.append(CheminMesuré(chemin: c, octets: m.octets))
                if let d = m.écrit, d > (écrit ?? .distantPast) { écrit = d }
            }
            guard !mesurés.isEmpty, mesurés.reduce(0, { $0 + $1.octets }) >= tailleMinimale else { return }
            pris.formUnion(mesurés.map(\.chemin))
            let j = jours(écrit)
            rapport.éléments.append(.init(catégorie: .développeur, titre: titre, raison: raison(j), chemins: mesurés, dernièreÉcriture: écrit, cochéDAvance: coché(j)))
        }
        let ouvertDansXcode = String(localized: "Xcode est ouvert : le jeter maintenant casserait la compilation en cours.", comment: "Nettoyage, raison d'une ligne")
        for n in contenu(xcode + "/DerivedData") {
            // « Vigyl-gxkqwerty… » : le nom du projet, puis un tiret et une empreinte de 28 lettres.
            let morceaux = n.split(separator: "-")
            let projet = morceaux.count > 1 && (morceaux.last?.count ?? 0) == 28 ? morceaux.dropLast().joined(separator: "-") : n
            await ajouteDév(String(localized: "Compilation de \(projet)", comment: "Nettoyage, titre d'une ligne"), [xcode + "/DerivedData/" + n],
                            coché: { !xcodeOuvert && ($0 ?? 0) >= RèglesDeNettoyage.joursRécents },
                            raison: { j in xcodeOuvert ? ouvertDansXcode : String(localized: "Xcode la refait à la prochaine compilation (\(ilYA(j))).", comment: "Nettoyage, raison d'une ligne") })
        }
        await ajouteDév(String(localized: "Aperçus SwiftUI", comment: "Emplacement de la rubrique Ménage"), contenu(xcode + "/UserData/Previews").map { xcode + "/UserData/Previews/" + $0 },
                        coché: { _ in !xcodeOuvert }, raison: { _ in xcodeOuvert ? ouvertDansXcode : String(localized: "Xcode les refait au prochain aperçu.", comment: "Nettoyage, raison d'une ligne") })
        for plateforme in ["iOS", "watchOS", "tvOS", "visionOS", "macOS"] {
            let dossier = xcode + "/\(plateforme) DeviceSupport"
            let versions = contenu(dossier).map { n in (n, (try? fm.attributesOfItem(atPath: dossier + "/" + n)[.modificationDate] as? Date) ?? .distantPast) }.sorted { $0.1 > $1.1 }
            for (i, v) in versions.enumerated() {
                await ajouteDév(String(localized: "Symboles d'appareil \(v.0)", comment: "Nettoyage, titre d'une ligne"), [dossier + "/" + v.0],
                                coché: { _ in i > 0 && !xcodeOuvert },
                                raison: { _ in i == 0 ? String(localized: "Les plus récents : ceux de ton appareil, sans doute. Xcode les recopie au prochain branchement.", comment: "Nettoyage, raison d'une ligne")
                                                      : String(localized: "Une version plus ancienne. Xcode la recopie si l'appareil revient.", comment: "Nettoyage, raison d'une ligne") })
            }
        }
        await ajouteDév(String(localized: "Caches des simulateurs", comment: "Emplacement de la rubrique Ménage"), contenu(biblio + "/Developer/CoreSimulator/Caches").map { biblio + "/Developer/CoreSimulator/Caches/" + $0 },
                        coché: { _ in !simulateurOuvert && !xcodeOuvert }, raison: { _ in String(localized: "Les simulateurs les refont au besoin.", comment: "Nettoyage, raison d'une ligne") })
        let retélécharge = String(localized: "L'outil retélécharge ce qui lui manque.", comment: "Nettoyage, raison d'une ligne")
        for (titre, chemin) in [("npm", maison + "/.npm/_cacache"), ("Gradle", maison + "/.gradle/caches"), ("Cargo", maison + "/.cargo/registry/cache"), ("Bun", maison + "/.bun/install/cache"),
                                ("Homebrew", biblio + "/Caches/Homebrew"), ("pip", biblio + "/Caches/pip"), ("Yarn", biblio + "/Caches/Yarn"), ("CocoaPods", biblio + "/Caches/CocoaPods"),
                                ("Swift Package Manager", biblio + "/Caches/org.swift.swiftpm"), ("Go", biblio + "/Caches/go-build"), ("node-gyp", biblio + "/Caches/node-gyp"),
                                ("uv", maison + "/.cache/uv"), ("pre-commit", maison + "/.cache/pre-commit"), ("pip", maison + "/.cache/pip")] {
            await ajouteDév(String(localized: "Cache de \(titre)", comment: "Nettoyage, titre d'une ligne"), [chemin], coché: { _ in true }, raison: { _ in retélécharge })
        }
        // Le reste de ~/.cache : montré, jamais coché. Des modèles d'IA de plusieurs gigaoctets y
        // vivent (huggingface), longs à retélécharger.
        for n in contenu(maison + "/.cache") {
            await ajouteDév("~/.cache/" + n, [maison + "/.cache/" + n], coché: { _ in false },
                            raison: { j in String(localized: "Le cache d'un outil que Vigyl ne reconnaît pas, ou de gros modèles longs à retélécharger (\(ilYA(j))).", comment: "Nettoyage, raison d'une ligne") })
        }

        // MARK: 3. Les caches des apps
        for n in contenu(biblio + "/Caches") {
            if Task.isCancelled { break }
            let chemin = biblio + "/Caches/" + n
            guard !cachesDeMacOS.contains(n.lowercased()), !RèglesDeNettoyage.estApple(n), montrable(chemin) else { continue }
            await progrès("~/Library/Caches/" + n)
            guard let m = mesure(chemin), m.octets >= tailleMinimale else { continue }
            pris.insert(chemin)
            let k = RèglesDeNettoyage.normalise(n)
            let id = cachesParÉditeur[k] ?? RèglesDeNettoyage.identifiant(dans: n)
            let reconnue = id.map { RèglesDeNettoyage.verdict($0, parc: parc) == .présente } ?? parc.noms.contains(k)
            // Un cache nommé par l'app et non par son identifiant (« Spotify ») : l'app est ouverte
            // si une app ouverte finit par ce nom.
            let estOuverte = id.map(ouverte) ?? enCours.contains { RèglesDeNettoyage.normalise(String($0.split(separator: ".").last ?? "")) == k }
            rapport.éléments.append(.init(
                catégorie: .caches, titre: n,
                raison: estOuverte ? String(localized: "L'app est ouverte : quitte la, puis relance l'analyse.", comment: "Nettoyage, raison d'une ligne")
                    : reconnue ? String(localized: "L'app le refait, un peu plus lente au prochain lancement.", comment: "Nettoyage, raison d'une ligne")
                               : String(localized: "Vigyl ne sait pas à quelle app il est (\(ilYA(jours(m.écrit)))).", comment: "Nettoyage, raison d'une ligne"),
                chemins: [CheminMesuré(chemin: chemin, octets: m.octets)], dernièreÉcriture: m.écrit, cochéDAvance: reconnue && !estOuverte,
                bloqué: estOuverte ? String(localized: "L'app est ouverte", comment: "Nettoyage, case éteinte") : nil, identifiant: id))
        }

        // MARK: 4. Les journaux
        await progrès("~/Library/Logs")
        for n in contenu(biblio + "/Logs") where n != "DiagnosticReports" && !n.lowercased().contains("vigyl") && !RèglesDeNettoyage.estApple(n) {
            let chemin = biblio + "/Logs/" + n
            guard montrable(chemin), let m = mesure(chemin), m.octets >= tailleMinimale / 10 else { continue }
            pris.insert(chemin)
            let j = jours(m.écrit)
            rapport.éléments.append(.init(catégorie: .journaux, titre: n, raison: String(localized: "Un journal d'app, \(ilYA(j)).", comment: "Nettoyage, raison d'une ligne"),
                                          chemins: [CheminMesuré(chemin: chemin, octets: m.octets)], dernièreÉcriture: m.écrit, cochéDAvance: (j ?? 0) >= RèglesDeNettoyage.joursRécents))
        }
        let rapports = biblio + "/Logs/DiagnosticReports"
        var vieux: [CheminMesuré] = []
        for n in contenu(rapports) where ["ips", "crash", "diag", "hang", "spin"].contains((n as NSString).pathExtension) {
            guard montrable(rapports + "/" + n), let m = mesure(rapports + "/" + n), (jours(m.écrit) ?? 0) >= RèglesDeNettoyage.joursDUnReste else { continue }
            vieux.append(CheminMesuré(chemin: rapports + "/" + n, octets: m.octets))
        }
        if !vieux.isEmpty {
            rapport.éléments.append(.init(catégorie: .journaux, titre: String(localized: "Rapports de plantage", comment: "Nettoyage, titre d'une ligne"),
                                          raison: String(localized: "\(vieux.count) rapports de plus de 30 jours.", comment: "Nettoyage, raison d'une ligne ; accordé au pluriel par le catalogue"),
                                          chemins: vieux, dernièreÉcriture: nil, cochéDAvance: true))
        }

        // MARK: 5. Les fichiers oubliés, jamais cochés
        func oublié(_ chemin: String, _ catégorie: ÉlémentANettoyer.Catégorie) {
            let clés: Set<URLResourceKey> = [.addedToDirectoryDateKey, .creationDateKey, .contentModificationDateKey, .isRegularFileKey, .totalFileAllocatedSizeKey]
            guard montrable(chemin), let v = try? URL(fileURLWithPath: chemin).resourceValues(forKeys: clés), v.isRegularFile == true else { return }
            let ouvert = dernièreOuverture(chemin)
            guard let dernier = [ouvert, v.addedToDirectoryDate, v.creationDate, v.contentModificationDate].compactMap({ $0 }).max(),
                  let j = jours(dernier), j >= délai else { return }
            pris.insert(chemin)
            rapport.éléments.append(.init(catégorie: catégorie, titre: (chemin as NSString).lastPathComponent,
                                          raison: String(localized: "Pas ouvert depuis \(j) jours.", comment: "Nettoyage, raison d'une ligne ; accordé au pluriel par le catalogue"),
                                          chemins: [CheminMesuré(chemin: chemin, octets: UInt64(v.totalFileAllocatedSize ?? 0))], dernièreÉcriture: dernier, cochéDAvance: false))
        }
        if !Task.isCancelled {
            await progrès(String(localized: "Les captures d'écran", comment: "Nettoyage, étape de l'analyse"))
            let captures = dossierDesCaptures()
            let débuts = ["Screenshot", "Screen Shot", "Screen Recording", "Capture d’écran", "Capture d'écran", "Enregistrement de l’écran", "Enregistrement de l'écran"]
            for n in contenu(captures) where débuts.contains(where: n.hasPrefix) {
                guard getxattr(captures + "/" + n, "com.apple.metadata:kMDItemIsScreenCapture", nil, 0, 0, 0) > 0 else { continue }
                oublié(captures + "/" + n, .captures)
            }
            await progrès(String(localized: "Téléchargements", comment: "Emplacement de la rubrique Ménage"))
            for n in contenu(maison + "/Downloads") {
                if n.hasPrefix("WhatsApp ") { oublié(maison + "/Downloads/" + n, .whatsapp) }
                else if ["dmg", "pkg", "mpkg", "xip"].contains((n as NSString).pathExtension.lowercased()) { oublié(maison + "/Downloads/" + n, .installateurs) }
            }
        }

        rapport.éléments.sort { $0.catégorie != $1.catégorie ? $0.catégorie < $1.catégorie : $0.octets > $1.octets }
        rapport.interrompue = Task.isCancelled
        rapport.durée = horloge.now - début
        return rapport
    }

    // MARK: Le jet

    @concurrent
    static func jette(_ choisis: [ÉlémentANettoyer], ouvertes: [String]) async -> [String: RésultatDeJet] {
        let fm = FileManager.default
        let maison = NSHomeDirectory(), seuls = fichiersSeuls()
        let parc = inventaire(ouvertes: ouvertes)
        let enCours = Set(ouvertes.map { $0.lowercased() })
        var résultats: [String: RésultatDeJet] = [:]
        for e in choisis {
            var refus: String?
            if let id = e.identifiant {
                if e.catégorie == .restes {
                    let v = RèglesDeNettoyage.verdict(id, parc: parc)
                    if v == .présente || v == .écarté || connueDeMacOS(id) { refus = String(localized: "L'app est de nouveau là : laissé en place.", comment: "Nettoyage, refus") }
                } else if enCours.contains(where: { $0 == id || $0.hasPrefix(id + ".") }) {
                    refus = String(localized: "L'app s'est ouverte entre temps : laissé en place.", comment: "Nettoyage, refus")
                }
            }
            for c in e.chemins {
                if let refus { résultats[c.chemin] = .refusé(refus); continue }
                var dossier: ObjCBool = false
                guard fm.fileExists(atPath: c.chemin, isDirectory: &dossier) else {
                    résultats[c.chemin] = .refusé(String(localized: "Déjà parti.", comment: "Nettoyage, refus")); continue
                }
                guard e.bloqué == nil, RèglesDeNettoyage.jetable(c.chemin, maison: maison, fichiersSeuls: seuls, estDossier: dossier.boolValue) else {
                    résultats[c.chemin] = .refusé(String(localized: "Vigyl ne jette pas ce chemin.", comment: "Refus d'une trace")); continue
                }
                do {
                    try fm.trashItem(at: URL(fileURLWithPath: c.chemin), resultingItemURL: nil)
                    résultats[c.chemin] = .jeté
                } catch {
                    let n = error as NSError
                    résultats[c.chemin] = .refusé(n.code == NSFileWriteNoPermissionError ? String(localized: "macOS a refusé. Jette le dans le Finder.", comment: "Refus d'une trace") : n.localizedDescription)
                }
            }
        }
        return résultats
    }
}

// MARK: - L'état de la fenêtre

/// Gardé hors de la vue : fermer la fenêtre pendant une analyse ne la perd pas.
@MainActor @Observable
final class Nettoyage {
    static let partagé = Nettoyage()

    enum Phase { case accueil, analyse, revue, jet, fin }
    private(set) var phase: Phase = .accueil
    private(set) var étape = ""
    private(set) var rapport = RapportDeNettoyage()
    private(set) var cochés: Set<String> = []
    private(set) var résultats: [String: RésultatDeJet] = [:]
    @ObservationIgnored private var tâche: Task<Void, Never>?

    /// Au bout de combien de jours sans être ouvert un fichier est « oublié ». 30 par défaut.
    var délai: Int { didSet { UserDefaults.standard.set(délai, forKey: Self.cléDélai) } }
    static let délais = [30, 60, 90, 180]
    private static let cléDélai = "nettoyageDélai"

    init() {
        let lu = UserDefaults.standard.integer(forKey: Self.cléDélai)
        délai = Self.délais.contains(lu) ? lu : 30
    }

    /// Les identifiants des apps ouvertes, lus sur l'acteur principal comme NSWorkspace le demande.
    private var ouvertes: [String] { NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier) }

    var sélection: [ÉlémentANettoyer] { rapport.éléments.filter { cochés.contains($0.id) && $0.bloqué == nil } }

    func coche(_ e: ÉlémentANettoyer, _ oui: Bool) {
        guard e.bloqué == nil else { return }
        if oui { cochés.insert(e.id) } else { cochés.remove(e.id) }
    }
    func coche(_ éléments: [ÉlémentANettoyer], _ oui: Bool) { for e in éléments { coche(e, oui) } }

    func analyse(trace: @escaping @MainActor (String) -> Void) {
        guard tâche == nil else { return }
        phase = .analyse
        résultats = [:]
        étape = ""
        let délai = délai, ouvertes = ouvertes
        tâche = Task(priority: .userInitiated) { [weak self] in
            let r = await AnalyseDeNettoyage.analyse(délai: délai, ouvertes: ouvertes) { self?.étape = $0 }
            guard let self else { return }
            self.tâche = nil
            if r.interrompue {
                self.phase = .accueil
                trace(String(localized: "nettoyage, analyse arrêtée après \(Vigie.ms(r.durée)) ms", comment: "Trace de la rubrique Ménage"))
                return
            }
            self.rapport = r
            self.cochés = Set(r.éléments.filter(\.cochéDAvance).map(\.id))
            self.phase = .revue
            let total = r.éléments.reduce(0) { $0 + $1.octets }
            trace(String(localized: "nettoyage, analyse : \(r.éléments.count) éléments, \(Octets.lisible(Int(clamping: total))), comparés à \(r.programmes) programmes, \(r.sensibles) dossiers de portefeuilles ou de clés écartés, \(r.refusés.count) endroits refusés, en \(Vigie.ms(r.durée)) ms", comment: "Trace de la rubrique Ménage"))
            for e in r.éléments where e.catégorie < .captures {
                trace("  [\(e.cochéDAvance ? "x" : " ")] \(e.catégorie), \(e.titre), \(Octets.lisible(Int(clamping: e.octets))), \(e.chemins.count == 1 ? e.chemins[0].court : "\(e.chemins.count) chemins") : \(e.raison)")
            }
            for e in r.refusés { trace(String(localized: "  refusé à la lecture : \(e)", comment: "Trace de la rubrique Ménage")) }
        }
    }

    func arrête() { tâche?.cancel() }

    func jette(trace: @escaping @MainActor (String) -> Void) {
        let choisis = sélection
        guard tâche == nil, phase == .revue, !choisis.isEmpty else { return }
        phase = .jet
        let ouvertes = ouvertes
        trace(String(localized: "nettoyage : \(choisis.count) éléments vers la corbeille, à ton geste", comment: "Trace de la rubrique Ménage"))
        tâche = Task(priority: .userInitiated) { [weak self] in
            let r = await AnalyseDeNettoyage.jette(choisis, ouvertes: ouvertes)
            guard let self else { return }
            self.tâche = nil
            self.résultats = r
            for c in choisis.flatMap(\.chemins) {
                switch r[c.chemin] {
                case .jeté: trace(String(localized: "  à la corbeille : \(c.court)", comment: "Trace de la rubrique Ménage"))
                case .refusé(let pourquoi): trace(String(localized: "  refusé : \(c.court), \(pourquoi)", comment: "Trace de la rubrique Ménage"))
                case nil: break
                }
            }
            Ménage.partagé.retire(Set(r.filter { $0.value == .jeté }.map(\.key)))
            self.phase = .fin
        }
    }

    /// Ce qui est parti, en octets : la somme des chemins réellement mis à la corbeille.
    var octetsJetés: UInt64 { rapport.éléments.flatMap(\.chemins).filter { résultats[$0.chemin] == .jeté }.reduce(0) { $0 + $1.octets } }
    var refusés: [CheminMesuré] { rapport.éléments.flatMap(\.chemins).filter { if case .refusé = résultats[$0.chemin] { true } else { false } } }

    func recommence() {
        guard tâche == nil else { return }
        rapport = RapportDeNettoyage()
        cochés = []
        résultats = [:]
        phase = .accueil
    }
}

#if DEBUG
extension Nettoyage {
    /// La revue des captures (voir `Interface/Vitrine.swift`) : aucun dossier n'est lu.
    func montreLeMacFictif(_ éléments: [ÉlémentANettoyer], sensibles: Int, programmes: Int) {
        rapport = RapportDeNettoyage(éléments: éléments, sensibles: sensibles, programmes: programmes, durée: .seconds(4))
        cochés = Set(éléments.filter(\.cochéDAvance).map(\.id))
        phase = .revue
    }
}
#endif
