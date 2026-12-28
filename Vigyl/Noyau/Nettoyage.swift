//  Nettoyage.swift
//  Vigyl
//
//  L'ANALYSE ET LE JET DU NETTOYAGE. Les règles (ce qui est un reste, ce qui n'est jamais proposé)
//  sont dans RèglesDeNettoyage.swift ; ici, la lecture du disque, l'état de la page et la mise à
//  la corbeille.
//
//  Les conteneurs des apps ne se lisent qu'avec l'accès complet au disque : sans lui, macOS demanderait
//  une autorisation pour chaque app. /Library se montre sans se jeter (il faudrait un mot de passe, D4).
//  La corbeille elle même n'est pas regardée.

import AppKit
import CoreServices
import Foundation
import Observation

nonisolated struct CheminMesuré: Sendable, Hashable, Identifiable {
    /// Un gros fichier trouvé pendant la mesure : son nom seul, pour dire ce qui pèse.
    struct Gros: Sendable, Hashable { let nom: String; let octets: UInt64 }
    let chemin: String
    let octets: UInt64
    var gros: [Gros] = []
    var id: String { chemin }
    var court: String { chemin.replacingOccurrences(of: NSHomeDirectory(), with: "~") }
}

nonisolated struct ÉlémentANettoyer: Sendable, Identifiable, Hashable {
    enum Catégorie: Int, Sendable, CaseIterable, Comparable, Identifiable {
        case restes, sansApp, caches, journaux, compilations, appareils, archives, projets, outils, modèles, simulateurs, captures, installateurs, whatsapp, gros, doublons, finder
        var deDéveloppement: Bool { [.compilations, .appareils, .archives, .projets, .outils, .modèles, .simulateurs].contains(self) }
        var àEmm: Bool { [.captures, .installateurs, .whatsapp, .gros, .doublons].contains(self) }
        /// Montré selon « oublié depuis N jours ». Une copie exacte se montre quel que soit son âge.
        var selonLÂge: Bool { àEmm && self != .doublons }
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
    var avis: AvisDeNettoyage = .àRegarder
    /// De quoi `dernièreÉcriture` est la date.
    /// `inutilisée` : une app sans ouverture notée, datée par ses derniers réglages écrits.
    enum Repère: Sendable, Hashable { case écriture, ouverture, arrivée, inutilisée }
    var repère: Repère = .écriture
    /// Doublons : le fichier identique qui reste. Le jet refuse de jeter les deux.
    var jumeau: String? = nil

    var octets: UInt64 { chemins.reduce(0) { $0 + $1.octets } }

    /// Le même, avec les seuls chemins qui restent.
    func avec(_ restent: [CheminMesuré]) -> ÉlémentANettoyer {
        ÉlémentANettoyer(catégorie: catégorie, titre: titre, raison: raison, chemins: restent, dernièreÉcriture: dernièreÉcriture, cochéDAvance: false,
                         bloqué: bloqué, identifiant: identifiant, avis: avis, repère: repère, jumeau: jumeau)
    }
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
    /// Les conteneurs des apps ont été lus : seulement avec l'accès complet au disque.
    var conteneursLus = false
    var fichiersOuverts = 0
}

nonisolated enum AnalyseDeNettoyage {

    // MARK: L'inventaire

    /// Tout ce qui est installé, le plus large possible : un oubli ici fait un faux reste. Les apps
    /// et ce qu'elles embarquent, les greffons (audio, préférences, économiseurs, méthodes de
    /// saisie), les services de lancement dont le programme existe, et ce qui tourne.
    static func inventaire(ouvertes: [AppOuverte], ailleurs: [String]) -> ParcDApps {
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
            for g in groupes(paquet) { parc.ajoute(identifiant: g) }
            guard embarqués else { return }
            for sous in ["Contents/Library/LoginItems", "Contents/Library/SystemExtensions", "Contents/Library/LaunchServices",
                         "Contents/PlugIns", "Contents/Extensions", "Contents/XPCServices", "Contents/Frameworks", "Contents/Helpers",
                         "Contents/MacOS", "Contents/Resources", "Contents/Applications"] {
                for n in (try? fm.contentsOfDirectory(atPath: paquet + "/" + sous)) ?? [] {
                    if sous.hasSuffix("LaunchServices") { parc.ajoute(identifiant: n); continue }
                    guard ["app", "appex", "xpc", "systemextension", "framework", "bundle", "plugin"].contains((n as NSString).pathExtension.lowercased()) else { continue }
                    let dedans = paquet + "/" + sous + "/" + n
                    if let id = Bundle(path: dedans)?.bundleIdentifier { parc.ajoute(identifiant: id) }
                    // LE NOM DES BIBLIOTHÈQUES EMBARQUÉES : « FluidAudio_FluidAudio.bundle » dans FluidVoice
                    // dit à qui est « Application Support/FluidAudio » (2,65 Go de modèles, essai du 23 décembre 2026).
                    let nom = RèglesDeNettoyage.normalise((n as NSString).deletingPathExtension)
                    if nom.count >= 5 { parc.morceaux.insert(nom) }
                    if n.hasSuffix(".appex") || n.hasSuffix(".app") || n.hasSuffix(".xpc") { for g in groupes(dedans) { parc.ajoute(identifiant: g) } }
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
        }
        for a in ouvertes {
            parc.ajoute(identifiant: a.identifiant)
            if let n = a.nom { parc.noms.insert(RèglesDeNettoyage.normalise(n)) }
        }
        for c in ailleurs { lis(c, embarqués: false) }
        // LES AIDES ET LES SERVICES, EN DERNIER, ET SEULEMENT CEUX D'UNE APP PRÉSENTE. Une app jetée laisse
        // son aide dans /Library : celle de CleanMyMac, partie, faisait passer ses 6 Mo de restes pour ceux
        // d'une app installée (essai du 23 décembre 2026). Une aide seule est elle même un reste.
        for n in (try? fm.contentsOfDirectory(atPath: aides)) ?? [] {
            if n.hasSuffix(".app") { lis(aides + "/" + n, embarqués: true); continue }
            if RèglesDeNettoyage.identifiant(dans: n) != nil, RèglesDeNettoyage.verdict(n, parc: parc) == .absente { parc.aidesSeules.append(n) } else { parc.ajoute(identifiant: n) }
        }
        for base in ["/Library", maison + "/Library"] {
            for sous in ["LaunchAgents", "LaunchDaemons"] {
                for n in (try? fm.contentsOfDirectory(atPath: base + "/" + sous)) ?? [] where n.hasSuffix(".plist") {
                    guard let d = NSDictionary(contentsOfFile: base + "/" + sous + "/" + n) else { continue }
                    let programme = (d["Program"] as? String) ?? (d["ProgramArguments"] as? [String])?.first
                    guard let programme, fm.fileExists(atPath: programme), let label = d["Label"] as? String,
                          !parc.aidesSeules.contains((programme as NSString).lastPathComponent) || !programme.hasPrefix(aides) else { continue }
                    parc.ajoute(identifiant: label)
                }
            }
        }
        // LES OUTILS DU TERMINAL, par leur nom : « nvim », « uv », « prisma ». Un dossier de ce nom est à eux.
        for d in ["/opt/homebrew/bin", "/opt/homebrew/sbin", "/usr/local/bin", "/usr/bin", "/usr/sbin", "/bin", "/sbin", maison + "/.local/bin", maison + "/.cargo/bin",
                  maison + "/.bun/bin", maison + "/go/bin", maison + "/bin", "/opt/homebrew/opt", "/opt/homebrew/lib/node_modules", "/usr/local/lib/node_modules"] {
            for n in (try? fm.contentsOfDirectory(atPath: d)) ?? [] { parc.outils.insert(RèglesDeNettoyage.normalise((n as NSString).deletingPathExtension)) }
        }
        // LES PROGRAMMES DE macOS, qui rangent leurs données sous leur nom nu (« identityservicesd ») :
        // une liste écrite à la main serait fausse à la prochaine version, celle ci se lit sur le Mac.
        for d in ["/usr/libexec", "/System/Library/CoreServices", "/System/Library/Frameworks", "/System/Library/PrivateFrameworks",
                  "/System/Library/LaunchAgents", "/System/Library/LaunchDaemons", "/System/Applications", "/System/Library/ExtensionKit/Extensions"] {
            for n in (try? fm.contentsOfDirectory(atPath: d)) ?? [] {
                let nu = (n as NSString).deletingPathExtension
                parc.système.insert(RèglesDeNettoyage.normalise(nu.hasPrefix("com.apple.") ? String(nu.dropFirst(10)) : nu))
            }
        }
        return parc
    }

    static let aides = "/Library/PrivilegedHelperTools"

    struct AppOuverte: Sendable { let identifiant: String; let nom: String? }

    /// Les groupes qu'une app a le droit de partager, lus dans sa signature : la preuve qu'un dossier de
    /// Group Containers est à elle, même quand il ne porte pas son nom (« smartemail » est à Spark).
    private static func groupes(_ paquet: String) -> [String] {
        var code: SecStaticCode?
        guard SecStaticCodeCreateWithPath(URL(fileURLWithPath: paquet) as CFURL, [], &code) == errSecSuccess, let code else { return [] }
        var info: CFDictionary?
        guard SecCodeCopySigningInformation(code, SecCSFlags(rawValue: kSecCSSigningInformation | kSecCSRequirementInformation), &info) == errSecSuccess,
              let droits = (info as? [String: Any])?[kSecCodeInfoEntitlementsDict as String] as? [String: Any],
              let g = droits["com.apple.security.application-groups"] as? [String] else { return [] }
        return g.map(RèglesDeNettoyage.sansÉquipe)
    }

    /// Toutes les apps que Spotlight connaît, hors de Applications et de la corbeille. Une recherche
    /// refusée rend une liste vide : les autres sources tiennent, et l'avis reste prudent.
    static func appsAilleurs() async -> [String] {
        guard let r = try? await Commande.lance("/usr/bin/mdfind", ["kMDItemContentType == 'com.apple.application-bundle'"], délaiMaximal: 20), r.code == 0 else { return [] }
        let soutien = NSHomeDirectory() + "/Library/Application Support/"
        return r.sortieNettoyée.split(separator: "\n").map(String.init)
            .filter { c in
                // UN RESTE N'EST PAS SA PROPRE PREUVE : « Application Support/Figma/Figma Desktop.app » ne dit
                // pas que Figma est installé. « Application Support/Steam/…/Liftoff.app », si : le jeu est là.
                guard c.hasPrefix(soutien), let dossier = c.dropFirst(soutien.count).split(separator: "/").first else { return true }
                let app = RèglesDeNettoyage.normalise(((c as NSString).lastPathComponent as NSString).deletingPathExtension)
                return !app.hasPrefix(RèglesDeNettoyage.normalise(String(dossier.prefix { !$0.isWhitespace })))
            }
            .filter { !$0.hasPrefix("/Applications/") && !$0.hasPrefix("/System/") && !$0.contains("/.Trash/") && !$0.contains(".app/Contents/") }
    }

    /// Le registre des apps de macOS (LaunchServices) connaît aussi celles que l'inventaire ne
    /// voit pas : sur un disque externe, dans Téléchargements, dans DerivedData.
    static func connueDeMacOS(_ identifiant: String) -> Bool {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: identifiant) != nil
    }

    // MARK: Mesurer

    struct Mesure: Sendable {
        var octets: UInt64 = 0; var fichiers = 0; var écrit: Date?
        /// Les 5 plus gros fichiers, du plus gros au plus petit : ce sont souvent leurs noms qui disent
        /// à quoi sert un dossier. Relevés dans le même passage, sans relire le disque.
        var gros: [CheminMesuré.Gros] = []
        /// Ce qu'une personne a pu créer : 3 noms au plus, pour en citer un, et le compte entier.
        var documents: [String] = []
        var nombreDeDocuments = 0
        var bases = 0
        /// Un fichier de clé : le dossier entier est alors écarté, comme un portefeuille.
        var clés = 0
        /// La première trouvée, pour la nommer : « une clé est dedans » sans dire laquelle n'aide personne.
        var cléVue: String?
        var modèles = 0

        /// Les extensions qui disent quelque chose : les autres ne coûtent qu'une recherche.
        static let utiles = ContenuPersonnel.clés.union(ContenuPersonnel.modèles).union(ContenuPersonnel.documents).union(ContenuPersonnel.bases).union(["bin"])

        /// `chemin` ne s'écrit que si l'extension le demande.
        mutating func classe(_ e: String, _ nom: String, _ o: UInt64, _ chemin: () -> String) {
            // « .key » est aussi une présentation Keynote ; une clé, elle, tient en quelques kilo octets.
            if ContenuPersonnel.clés.contains(e) || (e == "key" && o <= 65_536) {
                let c = chemin()
                if ContenuPersonnel.estÀUnePersonne(c), !ContenuPersonnel.estUneCléSansSecret(c) { clés += 1; cléVue = cléVue ?? c }
                return
            }
            if ContenuPersonnel.modèles.contains(e) || (e == "bin" && o >= 50 * 1_000_000) { modèles += 1; return }
            if ContenuPersonnel.documents.contains(e), ContenuPersonnel.estÀUnePersonne(chemin()) {
                nombreDeDocuments += 1
                if documents.count < 3 { documents.append(nom) }
            } else if ContenuPersonnel.bases.contains(e), ContenuPersonnel.estÀUnePersonne(chemin()) { bases += 1 }
        }
        mutating func ajoute(_ m: Mesure) {
            octets += m.octets; fichiers += m.fichiers; bases += m.bases; clés += m.clés; cléVue = cléVue ?? m.cléVue; modèles += m.modèles; nombreDeDocuments += m.nombreDeDocuments
            documents = Array((documents + m.documents).prefix(3))
            if let d = m.écrit { écrit = max(écrit ?? .distantPast, d) }
        }
        mutating func retiens(_ nom: String, _ o: UInt64) {
            // Ollama range un modèle sous son empreinte, sans extension : « sha256-… ». 50 Mo : le même seuil
            // que pour un « .bin ». AnythingLLM en gardait 8,5 Go que rien ne nommait (23 décembre 2026).
            if o >= 50 * 1_000_000, nom.hasPrefix("sha256-") { modèles += 1 }
            // 1 Mo : en dessous, un fichier n'explique pas pourquoi un dossier pèse.
            guard o >= AnalyseDeNettoyage.tailleMinimale, gros.count < 5 || o > (gros.last?.octets ?? 0) else { return }
            // Un nom qui n'est qu'une empreinte (32 à 64 chiffres hexadécimaux, avec ou sans extension) ne
            // dit rien à personne : les modèles d'IA et les caches d'images en sont pleins.
            let base = nom.prefix { $0 != "." }
            if base.count >= 32, base.allSatisfy(\.isHexDigit) { return }
            gros.insert(.init(nom: nom, octets: o), at: gros.firstIndex { $0.octets < o } ?? gros.endIndex)
            if gros.count > 5 { gros.removeLast() }
        }
    }

    /// Taille allouée et date du fichier écrit le plus récemment : la date d'un dossier ne change
    /// pas quand un fichier s'écrit deux niveaux plus bas. Liens symboliques jamais suivis.
    static func mesure(_ chemin: String) -> Mesure? {
        var s = stat()
        guard lstat(chemin, &s) == 0, s.st_mode & S_IFMT != S_IFLNK else { return nil }
        func date(_ s: stat) -> Date { Date(timeIntervalSince1970: Double(s.st_mtimespec.tv_sec)) }
        guard s.st_mode & S_IFMT == S_IFDIR else { return Mesure(octets: UInt64(max(0, s.st_blocks)) * 512, fichiers: 1, écrit: date(s)) }
        guard (try? FileManager.default.contentsOfDirectory(atPath: chemin)) != nil, let c = strdup(chemin) else { return nil }
        defer { free(c) }
        var racines: [UnsafeMutablePointer<CChar>?] = [c, nil]
        // `fts`, comme Parcours : une fiche par fichier demandée à Foundation coûtait l'essentiel des 15 s.
        guard let f = fts_open(&racines, FTS_PHYSICAL | FTS_NOCHDIR | FTS_XDEV, nil) else { return nil }
        defer { fts_close(f) }
        var m = Mesure(écrit: date(s))
        var vus = 0
        while let e = fts_read(f) {
            vus += 1
            // 4 096 : quelques millisecondes entre deux vérifications de « Arrêter ».
            if vus & 4_095 == 0, Task.isCancelled { return nil }
            guard Int32(e.pointee.fts_info) == FTS_F, let t = e.pointee.fts_statp else { continue }
            m.fichiers += 1
            let o = UInt64(max(0, t.pointee.st_blocks)) * 512
            m.octets += o
            let d = date(t.pointee)
            if d > (m.écrit ?? .distantPast) { m.écrit = d }
            let nom = String(cString: e.pointee.fts_path + Int(e.pointee.fts_pathlen) - Int(e.pointee.fts_namelen))
            m.retiens(nom, o)
            if let ext = nom.lastIndex(of: ".").map({ nom[nom.index(after: $0)...].lowercased() }), Mesure.utiles.contains(ext) {
                m.classe(ext, nom, o) { String(cString: e.pointee.fts_path) }
            }
        }
        return m
    }

#if DEBUG
    static func mesureParFoundation(_ chemin: String) -> Mesure? {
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
            let o = UInt64(w.totalFileAllocatedSize ?? w.fileAllocatedSize ?? 0)
            m.octets += o
            m.retiens(u.lastPathComponent, o)
            m.classe(u.pathExtension.lowercased(), u.lastPathComponent, o) { u.path }
            if let d = w.contentModificationDate, d > (m.écrit ?? .distantPast) { m.écrit = d }
        }
        return m
    }

#endif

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
    static let tailleMinimale: UInt64 = 1_000_000

    /// Ces dossiers de ~/Library/Caches sont à macOS sans porter son nom.
    static let cachesDeMacOS: Set<String> = ["cloudkit", "familycircle", "geoservices", "gamekit", "passkit", "animoji", "metadata", "temporaryitems", "vigyl"]

    /// Les caches rangés sous le nom d'un éditeur, et l'app à qui ils sont.
    static let cachesParÉditeur: [String: String] = ["google": "com.google.chrome", "bravesoftware": "com.brave.browser", "firefox": "org.mozilla.firefox", "mozilla": "org.mozilla.firefox"]

    /// L'accès complet au disque, sans rien demander : ce fichier ne s'ouvre qu'avec lui, et macOS
    /// refuse en silence. Lire un conteneur sans lui ferait apparaître une demande par app.
    static func accèsCompletAuDisque() -> Bool {
        let f = open("/Library/Application Support/com.apple.TCC/TCC.db", O_RDONLY)
        guard f >= 0 else { return false }
        close(f)
        return true
    }

    /// L'identifiant d'un conteneur dont le dossier porte un code (les apps d'iPhone sur Mac) : macOS
    /// l'écrit dans une fiche à côté.
    private static func identifiantDuConteneur(_ chemin: String) -> String? {
        NSDictionary(contentsOfFile: chemin + "/.com.apple.containermanagerd.metadata.plist")?["MCMMetadataIdentifier"] as? String
    }

    /// Le programme qu'un service de lancement doit ouvrir, s'il a disparu. Un chemin de /Volumes n'est
    /// jamais « disparu » : le disque est peut être débranché.
    static func programmeDisparu(_ plist: String) -> String? {
        guard let d = NSDictionary(contentsOfFile: plist),
              let p = (d["Program"] as? String) ?? (d["ProgramArguments"] as? [String])?.first,
              p.hasPrefix("/"), !p.hasPrefix("/Volumes/"), !FileManager.default.fileExists(atPath: p) else { return nil }
        return p
    }

    @concurrent
    static func analyse(ouvertes: [AppOuverte], progrès: @escaping @MainActor @Sendable (String) -> Void) async -> RapportDeNettoyage {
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

        await progrès(String(localized: "Les programmes installés", comment: "Nettoyage, étape de l'analyse"))
        let parc = inventaire(ouvertes: ouvertes, ailleurs: await appsAilleurs())
        let enCours = Set(ouvertes.map { $0.identifiant.lowercased() })
        rapport.programmes = parc.identifiants.count
        func ouverte(_ id: String) -> Bool { enCours.contains { $0 == id || $0.hasPrefix(id + ".") || id.hasPrefix($0 + ".") } }
        await progrès(String(localized: "Les fichiers ouverts en ce moment", comment: "Nettoyage, étape de l'analyse"))
        let utilisés = FichiersOuverts.lis(sous: maison)

        /// Mesure les chemins et rend ce qu'ils contiennent, ou nil s'il n'y a rien à montrer.
        func relève(_ chemins: [String]) -> (chemins: [CheminMesuré], mesure: Mesure)? {
            var mesurés: [CheminMesuré] = []
            var tout = Mesure()
            for c in chemins where !pris.contains(c) {
                guard let m = mesure(c) else { continue }
                mesurés.append(CheminMesuré(chemin: c, octets: m.octets, gros: m.gros))
                tout.ajoute(m)
            }
            return mesurés.isEmpty ? nil : (mesurés, tout)
        }
        /// POSE L'ÉLÉMENT, ET L'USAGE EN COURS PASSE AVANT TOUT AUTRE AVIS : un fichier ouvert par un
        /// programme éteint la case, quoi que dise la règle.
        let quitteXcode = String(localized: "Quitte Xcode avant.", comment: "Nettoyage, raison d'une ligne")
        func pose(_ catégorie: ÉlémentANettoyer.Catégorie, _ titre: String, _ avis: AvisDeNettoyage, _ raison: String, _ chemins: [CheminMesuré],
                  date: Date?, repère: ÉlémentANettoyer.Repère = .écriture, coché: Bool = false, bloqué: String? = nil, identifiant: String? = nil) {
            pris.formUnion(chemins.map(\.chemin))
            var (avis, raison, coché, bloqué) = (avis, raison, coché, bloqué)
            if bloqué == nil, let p = chemins.lazy.compactMap({ utilisés.utilisateur(de: $0.chemin) }).first {
                avis = .pasMaintenant
                bloqué = String(localized: "\(p) s'en sert en ce moment", comment: "Nettoyage, case éteinte ; l'argument est un programme")
                raison = String(localized: "\(p) a un fichier ouvert dedans : quitte-le, puis relance l'analyse.", comment: "Nettoyage, raison d'une ligne ; l'argument est un programme") + " " + raison.replacingOccurrences(of: " " + quitteXcode, with: "")
            }
            coché = coché && bloqué == nil && (avis == .effaçable || avis == .seRefait)
            rapport.éléments.append(.init(catégorie: catégorie, titre: titre, raison: raison, chemins: chemins, dernièreÉcriture: date,
                                          cochéDAvance: coché, bloqué: bloqué, identifiant: identifiant, avis: avis, repère: repère))
        }
        /// LES DONNÉES D'UNE APP PARTIE : ce qu'il y a dedans décide. Un document ou une base de données
        /// se regarde ; ni l'un ni l'autre, et plus rien n'y écrit depuis 90 jours, il n'y a rien à perdre.
        let cléDedans = String(localized: "Un fichier de clé est dedans : à regarder toi-même dans le Finder", comment: "Nettoyage, case éteinte")
        func avisSurDesDonnées(_ m: Mesure) -> (AvisDeNettoyage, String) {
            // UNE CLÉ : MONTRÉ, JAMAIS JETÉ. L'écarter en silence cachait 8,6 Go d'AnythingLLM (essai du
            // 23 décembre 2026) ; le proposer trahirait la promesse de la page.
            if m.clés > 0 {
                // Le fichier et son dossier : assez pour le trouver, sans un chemin de trois lignes.
                let où = (m.cléVue ?? "").split(separator: "/").suffix(2).joined(separator: "/")
                return (.àRegarder, String(localized: "Un fichier de clé est dedans : \(où). Vigyl ne le jette pas. S'il ne te sert plus, jette-le toi-même dans le Finder, puis refais l'analyse.", comment: "Nettoyage, raison d'une ligne ; un nom de fichier"))
            }
            // Un modèle d'IA se relit sans jamais se réécrire : sa date ne dit pas qu'il ne sert plus.
            if m.modèles > 0, m.bases > 0 || m.nombreDeDocuments > 0 {
                return (.àRegarder, String(localized: "De gros modèles d'IA, et aussi des données : des documents, ou une base qui peut garder tes conversations et tes réglages.", comment: "Nettoyage, raison d'une ligne"))
            }
            if m.modèles > 0 { return (.àRegarder, String(localized: "De gros modèles d'IA : une app peut les relire sans rien y écrire. Demande « C'est quoi ? » avant.", comment: "Nettoyage, raison d'une ligne")) }
            if let premier = m.documents.first {
                return (.àRegarder, m.nombreDeDocuments == 1
                    ? String(localized: "Il y a un document dedans : \(premier).", comment: "Nettoyage, raison d'une ligne ; un nom de fichier")
                    : String(localized: "Il y a \(m.nombreDeDocuments) documents dedans, dont \(premier).", comment: "Nettoyage, raison d'une ligne ; un nombre et un nom de fichier"))
            }
            if m.bases > 0 { return (.àRegarder, String(localized: "Aucun document reconnu, mais une base de données : elle peut garder un historique ou des réglages.", comment: "Nettoyage, raison d'une ligne")) }
            if (jours(m.écrit) ?? 0) >= RèglesDeNettoyage.joursDOubli { return (.effaçable, String(localized: "Ni document ni base de données dedans.", comment: "Nettoyage, raison d'une ligne")) }
            return (.àRegarder, String(localized: "Écrit récemment : un programme s'en sert peut-être encore.", comment: "Nettoyage, raison d'une ligne"))
        }

        // MARK: 1. Les restes
        struct Reste { var nom: String; var verdict: RèglesDeNettoyage.Verdict; var refaisables: [String] = []; var données: [String] = [] }
        var restes: [String: Reste] = [:]
        var endroits = ["Caches", "HTTPStorages", "WebKit", "Saved Application State", "Logs", "Cookies", "Preferences", "Application Support"]
        // LES CONTENEURS, SEULEMENT AVEC L'ACCÈS COMPLET AU DISQUE. C'est là que vivent les données des
        // apps de l'App Store ; sans lui, macOS demanderait une autorisation pour chacune.
        rapport.conteneursLus = accèsCompletAuDisque()
        if rapport.conteneursLus { endroits += ["Application Scripts", "Containers", "Group Containers"] }
        for e in endroits {
            await progrès("~/Library/" + e)
            let données = ["Application Support", "Containers", "Group Containers"].contains(e)
            for n in contenu(biblio + "/" + e) {
                if RèglesDeNettoyage.estSensible(n) { rapport.sensibles += 1; continue }
                let chemin = biblio + "/" + e + "/" + n
                guard let id = RèglesDeNettoyage.identifiant(dans: RèglesDeNettoyage.sansÉquipe(n))
                        ?? (e == "Containers" ? identifiantDuConteneur(chemin).flatMap { RèglesDeNettoyage.identifiant(dans: $0) } : nil) else { continue }
                if RèglesDeNettoyage.estSensible(id) { rapport.sensibles += 1; continue }
                if e == "Preferences", !n.hasSuffix(".plist") { continue }
                let v = RèglesDeNettoyage.verdict(id, parc: parc)
                guard v == .absente || v == .éditeurPrésent, !connueDeMacOS(id), montrable(chemin) else { continue }
                var r = restes[id] ?? Reste(nom: id, verdict: v)
                if données { r.données.append(chemin) } else { r.refaisables.append(chemin) }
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
        // LE NOM SEUL NE SUFFIT JAMAIS pour dire À QUELLE app est un dossier. « Application Support/Pinokio »
        // n'est lié à l'app partie que parce qu'un autre dossier porte « com.electron.pinokio », et
        // qu'aucune app installée ne s'appelle Pinokio.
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
        var vides: [CheminMesuré] = []
        var vide: Date?
        for (id, r) in restes.sorted(by: { $0.key < $1.key }) {
            if Task.isCancelled { break }
            await progrès(r.nom)
            let partie = r.verdict == .éditeurPrésent
                ? String(localized: "Aucune app installée ne porte cet identifiant, mais une du même éditeur est là.", comment: "Nettoyage, raison d'une ligne")
                : String(localized: "L'app n'est plus sur ce Mac.", comment: "Nettoyage, raison d'une ligne")
            if let (chemins, m) = relève(Set(r.refaisables).sorted()) {
                // RIEN DEDANS : 60 lignes à 0 octet noyaient les autres (essai du 23 décembre 2026). Une
                // seule les porte toutes, avec chaque chemin, donc chacun reste vu (D107).
                if m.fichiers == 0, (jours(m.écrit) ?? 0) >= RèglesDeNettoyage.joursDUnReste {
                    vides += chemins
                    vide = max(vide ?? .distantPast, m.écrit ?? .distantPast)
                } else {
                let j = jours(m.écrit)
                // Même éditeur : 90 jours, parce que deux apps d'un éditeur peuvent partager un dossier.
                let vieux = (j ?? 0) >= (r.verdict == .éditeurPrésent ? RèglesDeNettoyage.joursDOubli : RèglesDeNettoyage.joursDUnReste)
                pose(.restes, r.nom, vieux ? .effaçable : .àRegarder,
                     partie + " " + (vieux ? String(localized: "Des réglages et des caches, sans document.", comment: "Nettoyage, raison d'une ligne")
                                           : String(localized: "Écrit récemment : un programme s'en sert peut-être encore.", comment: "Nettoyage, raison d'une ligne")),
                     chemins, date: m.écrit, coché: RèglesDeNettoyage.cocheUnReste(r.verdict, données: false, jours: j), identifiant: id)
                }
            }
            if let (chemins, m) = relève(Set(r.données).sorted()) {
                let (avis, dedans) = avisSurDesDonnées(m)
                pose(.restes, String(localized: "\(r.nom), ses données", comment: "Nettoyage, titre d'une ligne"), avis, partie + " " + dedans, chemins, date: m.écrit,
                     bloqué: m.clés > 0 ? cléDedans : nil, identifiant: id)
            }
        }
        // LES SERVICES QUI LANCENT DU VIDE : l'app est partie, macOS essaie encore de l'ouvrir.
        for n in contenu(biblio + "/LaunchAgents") where n.hasSuffix(".plist") {
            let chemin = biblio + "/LaunchAgents/" + n
            guard montrable(chemin), let p = programmeDisparu(chemin), let (chemins, m) = relève([chemin]) else { continue }
            pose(.restes, String(localized: "Lancement automatique, \((n as NSString).deletingPathExtension)", comment: "Nettoyage, titre d'une ligne"), .effaçable,
                 String(localized: "Il doit lancer \((p as NSString).lastPathComponent), qui n'existe plus.", comment: "Nettoyage, raison d'une ligne"), chemins, date: m.écrit)
        }

        // MARK: 2. Les dossiers sans app
        for n in contenu(biblio + "/Application Support") {
            if Task.isCancelled { break }
            let chemin = biblio + "/Application Support/" + n
            var dossier: ObjCBool = false
            guard montrable(chemin), fm.fileExists(atPath: chemin, isDirectory: &dossier), dossier.boolValue,
                  RèglesDeNettoyage.identifiant(dans: n) == nil else { continue }
            guard !parc.connaîtLeNom(n) else { continue }
            await progrès("~/Library/Application Support/" + n)
            guard let (chemins, m) = relève([chemin]) else { continue }
            if m.fichiers == 0, (jours(m.écrit) ?? 0) >= RèglesDeNettoyage.joursDUnReste {
                vides += chemins
                vide = max(vide ?? .distantPast, m.écrit ?? .distantPast)
                continue
            }
            let (avis, dedans) = avisSurDesDonnées(m)
            pose(.sansApp, n, avis, String(localized: "Aucune app ni outil de ce nom sur ce Mac.", comment: "Nettoyage, raison d'une ligne") + " " + dedans, chemins, date: m.écrit,
                 bloqué: m.clés > 0 ? cléDedans : nil)
        }

        if !vides.isEmpty {
            pose(.restes, String(localized: "Dossiers vides d'apps parties", comment: "Nettoyage, titre d'une ligne"), .effaçable,
                 String(localized: "\(vides.count) dossiers sans un seul fichier, que des apps parties ont laissés.", comment: "Nettoyage, raison d'une ligne ; accordé au pluriel par le catalogue"),
                 vides, date: vide, coché: true)
        }

        // MARK: 3. Les outils de développement
        let xcodeOuvert = ouverte("com.apple.dt.xcode"), simulateurOuvert = ouverte("com.apple.iphonesimulator")
        let xcode = biblio + "/Developer/Xcode"
        func ajouteDév(_ titre: String, _ chemins: [String], _ avis: AvisDeNettoyage, date: Date? = nil, coché: (Int?) -> Bool, raison: String, _ catégorie: ÉlémentANettoyer.Catégorie) async {
            guard !Task.isCancelled else { return }
            await progrès(titre)
            guard let (mesurés, m) = relève(chemins.filter(montrable)), m.octets >= tailleMinimale else { return }
            pose(catégorie, titre, avis, raison, mesurés, date: date ?? m.écrit, coché: coché(jours(m.écrit)))
        }
        func avantXcode(_ phrase: String) -> String {
            xcodeOuvert ? phrase + " " + quitteXcode : phrase
        }
        for n in contenu(xcode + "/DerivedData") {
            // « Vigyl-gxkqwerty… » : le nom du projet, puis un tiret et une empreinte de 28 lettres. Les
            // autres (« ModuleCache.noindex ») ne sont à aucun projet : tous s'en servent.
            let morceaux = n.split(separator: "-")
            let projet = morceaux.count > 1 && (morceaux.last?.count ?? 0) == 28 ? morceaux.dropLast().joined(separator: "-") : nil
            // La fiche d'Xcode dit où est le projet. S'il n'est plus là, plus rien ne refera ce dossier, et
            // plus rien n'en a besoin.
            let source = NSDictionary(contentsOfFile: xcode + "/DerivedData/" + n + "/info.plist")?["WorkspacePath"] as? String
            let orphelin = source.map { !$0.hasPrefix("/Volumes/") && !fm.fileExists(atPath: $0) } ?? false
            let visite = jours(NSDictionary(contentsOfFile: xcode + "/DerivedData/" + n + "/info.plist")?["LastAccessedDate"] as? Date)
            let délaissé = projet != nil && (visite ?? 0) >= RèglesDeNettoyage.joursDUnReste
            await ajouteDév(projet.map { String(localized: "Compilation de \($0)", comment: "Nettoyage, titre d'une ligne") }
                                ?? String(localized: "Cache commun aux projets Xcode, \(n.replacingOccurrences(of: ".noindex", with: ""))", comment: "Nettoyage, titre d'une ligne"),
                            [xcode + "/DerivedData/" + n], orphelin || délaissé ? .effaçable : .seRefait,
                            coché: { !xcodeOuvert && (orphelin || ($0 ?? 0) >= RèglesDeNettoyage.joursRécents) },
                            raison: avantXcode(orphelin
                                ? String(localized: "Le projet n'est plus à sa place sur ce Mac : ce qu'Xcode en avait compilé ne sert plus.", comment: "Nettoyage, raison d'une ligne")
                                : délaissé
                                ? String(localized: "Tu n'as pas ouvert ce projet dans Xcode depuis \(visite ?? 0) jours. Ce n'est pas ton code : Xcode le refera si tu y reviens.", comment: "Nettoyage, raison d'une ligne ; accordé au pluriel par le catalogue")
                                : projet != nil
                                ? String(localized: "Ni ton code ni l'app installée : seulement ce qu'Xcode a compilé. Il le refait, la prochaine compilation sera plus longue.", comment: "Nettoyage, raison d'une ligne")
                                : String(localized: "Des morceaux compilés d'avance, communs à tous tes projets. Xcode les refait.", comment: "Nettoyage, raison d'une ligne")), .compilations)
        }
        await ajouteDév(String(localized: "Aperçus SwiftUI", comment: "Emplacement de la rubrique Ménage"), contenu(xcode + "/UserData/Previews").map { xcode + "/UserData/Previews/" + $0 }, .seRefait,
                        coché: { _ in !xcodeOuvert }, raison: avantXcode(String(localized: "Les appareils simulés des aperçus. Xcode les refait au prochain aperçu.", comment: "Nettoyage, raison d'une ligne")), .compilations)
        for plateforme in ["iOS", "watchOS", "tvOS", "visionOS", "macOS"] {
            let dossier = xcode + "/\(plateforme) DeviceSupport"
            let versions = contenu(dossier).map { n in (n, (try? fm.attributesOfItem(atPath: dossier + "/" + n)[.modificationDate] as? Date) ?? .distantPast) }.sorted { $0.1 > $1.1 }
            // PAR MODÈLE : les symboles d'un iPad resté en iOS 26 ne sont pas « une ancienne version » de
            // ceux de l'iPhone. Le plus récent de chaque modèle est celui de l'appareil d'aujourd'hui.
            var modèlesVus = Set<String>()
            for v in versions {
                let mots = v.0.split(separator: " ", maxSplits: 1).map(String.init)
                let modèle = mots.count == 2 && mots[0].contains(",") ? mots[0] : ""
                let récent = modèlesVus.insert(modèle).inserted
                let titre = LieuxDuDisque.titreDAppareil(v.0, plateforme)
                await ajouteDév(titre, [dossier + "/" + v.0], récent ? .seRefait : .effaçable, date: v.1 == .distantPast ? nil : v.1,
                                coché: { _ in !récent && !xcodeOuvert },
                                raison: avantXcode(récent
                                    ? String(localized: "Pour déboguer ton appareil depuis Xcode. Rien ne change sur l'appareil ni dans tes apps : Xcode recopie ces fichiers au prochain branchement.", comment: "Nettoyage, raison d'une ligne")
                                    : String(localized: "Ce même modèle a été branché depuis avec une version plus récente : ceux ci ne servent plus.", comment: "Nettoyage, raison d'une ligne")), .appareils)
            }
        }
        await ajouteDév(String(localized: "Caches des simulateurs", comment: "Emplacement de la rubrique Ménage"), contenu(biblio + "/Developer/CoreSimulator/Caches").map { biblio + "/Developer/CoreSimulator/Caches/" + $0 }, .seRefait,
                        coché: { _ in !simulateurOuvert && !xcodeOuvert }, raison: String(localized: "Les simulateurs les refont au besoin.", comment: "Nettoyage, raison d'une ligne"), .compilations)
        let retélécharge = String(localized: "L'outil retélécharge ce qui lui manque.", comment: "Nettoyage, raison d'une ligne")
        for (titre, chemin) in [("npm", maison + "/.npm/_cacache"), ("Gradle", maison + "/.gradle/caches"), ("Cargo", maison + "/.cargo/registry/cache"), ("Bun", maison + "/.bun/install/cache"),
                                ("Homebrew", biblio + "/Caches/Homebrew"), ("pip", biblio + "/Caches/pip"), ("Yarn", biblio + "/Caches/Yarn"), ("CocoaPods", biblio + "/Caches/CocoaPods"),
                                ("Swift Package Manager", biblio + "/Caches/org.swift.swiftpm"), ("Go", biblio + "/Caches/go-build"), ("node-gyp", biblio + "/Caches/node-gyp"),
                                ("npx", maison + "/.npm/_npx"), ("PlatformIO", maison + "/.platformio/.cache"), ("Espressif", maison + "/.espressif/dist"), ("uv", maison + "/.cache/uv"), ("pre-commit", maison + "/.cache/pre-commit"), ("pip", maison + "/.cache/pip")] {
            await ajouteDév(String(localized: "Cache de \(titre)", comment: "Nettoyage, titre d'une ligne"), [chemin], .seRefait,
                            // Décochés : un serveur lancé par npx lit encore ses fichiers sans les garder ouverts, et
                            // les archives d'Espressif servent à réinstaller sans internet.
                            coché: { _ in titre != "npx" && titre != "Espressif" }, raison: retélécharge, .outils)
        }
        struct Archive { let chemin: String; let nom: String; let id: String; let version: String; let build: String; let date: Date; let envoyée: Bool }
        var archives: [Archive] = []
        for jour in contenu(xcode + "/Archives") {
            for n in contenu(xcode + "/Archives/" + jour) where n.hasSuffix(".xcarchive") {
                let chemin = xcode + "/Archives/" + jour + "/" + n
                let fiche = NSDictionary(contentsOfFile: chemin + "/Info.plist")
                let app = fiche?["ApplicationProperties"] as? [String: Any]
                let envois = (fiche?["Distributions"] as? [[String: Any]])?.compactMap { ($0["uploadEvent"] as? [String: Any])?["state"] as? String } ?? []
                archives.append(Archive(chemin: chemin, nom: fiche?["Name"] as? String ?? (n as NSString).deletingPathExtension, id: app?["CFBundleIdentifier"] as? String ?? "",
                                        version: app?["CFBundleShortVersionString"] as? String ?? "", build: app?["CFBundleVersion"] as? String ?? "",
                                        date: fiche?["CreationDate"] as? Date ?? .distantPast, envoyée: envois.contains("success")))
            }
        }
        for a in archives {
            let sœurs = archives.filter { $0.id == a.id && $0.nom == a.nom && $0.version == a.version && !a.id.isEmpty && $0.chemin != a.chemin }
            // Par la date de création, pas par le numéro : rien n'oblige un numéro de build à monter.
            let suivante = sœurs.filter { $0.date > a.date && ($0.envoyée || !a.envoyée) }.max { $0.date < $1.date }
            let raison: String, avis: AvisDeNettoyage
            if let r = suivante {
                (avis, raison) = (.effaçable, a.envoyée
                    ? String(localized: "En trop : le build \(r.build) de la même version l'a remplacé chez Apple.", comment: "Nettoyage, raison d'une ligne ; un numéro de build")
                    : String(localized: "En trop : jamais envoyée à Apple, et le build \(r.build) de la même version est venu après.", comment: "Nettoyage, raison d'une ligne ; un numéro de build"))
            } else if !a.envoyée, sœurs.contains(where: \.envoyée) {
                (avis, raison) = (.effaçable, String(localized: "En trop : jamais envoyée à Apple, et une autre archive de la même version l'a été.", comment: "Nettoyage, raison d'une ligne"))
            } else {
                (avis, raison) = (.àRegarder, a.envoyée
                    ? String(localized: "Le dernier build de cette version envoyé à Apple. Garde le tant que des gens l'utilisent : il sert à lire ses plantages.", comment: "Nettoyage, raison d'une ligne")
                    : String(localized: "La seule archive de cette version, jamais envoyée à Apple.", comment: "Nettoyage, raison d'une ligne"))
            }
            await ajouteDév(String(localized: "Archive de \(a.nom) \(a.version.isEmpty ? "" : a.version + " (" + a.build + ")")", comment: "Nettoyage, titre d'une ligne : une app et sa version"), [a.chemin], avis,
                            date: a.date == .distantPast ? nil : a.date, coché: { _ in false }, raison: raison, .archives)
        }
        let hub = maison + "/.cache/huggingface/hub"
        for n in contenu(hub) {
            // « models--mlx-community--Qwen3-ASR-1.7B-8bit » : le genre, l'auteur, le nom.
            let m = n.components(separatedBy: "--")
            guard m.count >= 3, ["models", "datasets", "spaces"].contains(m[0]) else { continue }
            await ajouteDév(String(localized: "Modèle d'IA \(m.dropFirst(2).joined(separator: "--"))", comment: "Nettoyage, titre d'une ligne"), [hub + "/" + n], .seRefait, coché: { _ in false },
                            raison: String(localized: "Publié par \(m[1]) sur Hugging Face, téléchargé par un outil de ce Mac. S'il sert encore, l'outil le retéléchargera. Vigyl voit quand il a été écrit, pas quand il a été lu.", comment: "Nettoyage, raison d'une ligne"), .modèles)
        }
        await ajouteDév(String(localized: "Morceaux de modèles d'IA", comment: "Nettoyage, titre d'une ligne"), [maison + "/.cache/huggingface/xet"], .effaçable, coché: { _ in false },
                        raison: String(localized: "Gardés par Hugging Face pour accélérer un prochain téléchargement.", comment: "Nettoyage, raison d'une ligne"), .modèles)
        // Le reste de ~/.cache. Par convention (XDG), ce dossier ne contient que ce qui se refait. Un
        // outil qui y range sa connexion est écarté.
        for n in contenu(maison + "/.cache") where n != "huggingface" {
            if let dedans = try? fm.contentsOfDirectory(atPath: maison + "/.cache/" + n), dedans.contains(where: { RèglesDeNettoyage.nomsDeSecrets.contains($0.lowercased()) }) {
                rapport.sensibles += 1
                continue
            }
            let connu = parc.connaîtLeNom(n)
            let vieux = (jours(mesure(maison + "/.cache/" + n)?.écrit) ?? 0) >= RèglesDeNettoyage.joursDOubli
            await ajouteDév("~/.cache/" + n, [maison + "/.cache/" + n], !connu && vieux ? .effaçable : (connu ? .seRefait : .àRegarder), coché: { _ in false },
                            raison: connu ? String(localized: "Le cache d'un outil de ce Mac. Il refait ce qui lui manque.", comment: "Nettoyage, raison d'une ligne")
                                : vieux ? String(localized: "Un cache, et aucune app ni outil de ce nom sur ce Mac.", comment: "Nettoyage, raison d'une ligne")
                                        : String(localized: "Un cache récent, d'un outil que Vigyl ne reconnaît pas.", comment: "Nettoyage, raison d'une ligne"), .outils)
        }

        // MARK: 4. Les caches des apps
        for n in contenu(biblio + "/Caches") {
            if Task.isCancelled { break }
            let chemin = biblio + "/Caches/" + n
            guard !cachesDeMacOS.contains(n.lowercased()), !RèglesDeNettoyage.estApple(n), montrable(chemin) else { continue }
            await progrès("~/Library/Caches/" + n)
            guard let (chemins, m) = relève([chemin]), m.octets >= tailleMinimale else { continue }
            let k = RèglesDeNettoyage.normalise(n)
            let id = cachesParÉditeur[k] ?? RèglesDeNettoyage.identifiant(dans: n)
            let reconnue = id.map { RèglesDeNettoyage.verdict($0, parc: parc) == .présente } ?? parc.connaîtLeNom(n)
            // Un cache nommé par l'app et non par son identifiant (« Spotify ») : l'app est ouverte
            // si une app ouverte finit par ce nom.
            let estOuverte = id.map(ouverte) ?? enCours.contains { RèglesDeNettoyage.normalise(String($0.split(separator: ".").last ?? "")) == k }
            let vieux = (jours(m.écrit) ?? 0) >= RèglesDeNettoyage.joursDUnReste
            let (avis, raison): (AvisDeNettoyage, String) =
                estOuverte ? (.pasMaintenant, String(localized: "L'app est ouverte : quitte la, puis relance l'analyse.", comment: "Nettoyage, raison d'une ligne"))
                : reconnue ? (.seRefait, String(localized: "L'app le refait, un peu plus lente au prochain lancement.", comment: "Nettoyage, raison d'une ligne"))
                : vieux ? (.effaçable, String(localized: "Un cache qu'aucune app de ce Mac ne réclame.", comment: "Nettoyage, raison d'une ligne"))
                : (.àRegarder, String(localized: "Vigyl ne sait pas à quelle app il est, et il sert encore.", comment: "Nettoyage, raison d'une ligne"))
            pose(.caches, n, avis, raison, chemins, date: m.écrit, coché: reconnue && !estOuverte,
                 bloqué: estOuverte ? String(localized: "L'app est ouverte", comment: "Nettoyage, case éteinte") : nil, identifiant: id)
        }

        // MARK: 5. Les journaux
        await progrès("~/Library/Logs")
        for n in contenu(biblio + "/Logs") where n != "DiagnosticReports" && !n.lowercased().contains("vigyl") && !RèglesDeNettoyage.estApple(n) {
            let chemin = biblio + "/Logs/" + n
            guard montrable(chemin), let (chemins, m) = relève([chemin]), m.octets >= tailleMinimale / 10 else { continue }
            let vieux = (jours(m.écrit) ?? 0) >= RèglesDeNettoyage.joursRécents
            pose(.journaux, n, vieux ? .effaçable : .seRefait,
                 vieux ? String(localized: "Un vieux journal d'app : il ne sert qu'à chercher une panne de l'époque.", comment: "Nettoyage, raison d'une ligne")
                       : String(localized: "Le journal d'une app qui y écrit encore : elle en refera un.", comment: "Nettoyage, raison d'une ligne"),
                 chemins, date: m.écrit, coché: vieux)
        }
        let rapports = biblio + "/Logs/DiagnosticReports"
        var vieuxRapports: [CheminMesuré] = []
        var dernierRapport: Date?
        for n in contenu(rapports) where ["ips", "crash", "diag", "hang", "spin"].contains((n as NSString).pathExtension) {
            guard montrable(rapports + "/" + n), let m = mesure(rapports + "/" + n), (jours(m.écrit) ?? 0) >= RèglesDeNettoyage.joursDUnReste else { continue }
            vieuxRapports.append(CheminMesuré(chemin: rapports + "/" + n, octets: m.octets))
            dernierRapport = max(dernierRapport ?? .distantPast, m.écrit ?? .distantPast)
        }
        if !vieuxRapports.isEmpty {
            pose(.journaux, String(localized: "Rapports de plantage", comment: "Nettoyage, titre d'une ligne"), .effaçable,
                 String(localized: "\(vieuxRapports.count) rapports de plus de 30 jours.", comment: "Nettoyage, raison d'une ligne ; accordé au pluriel par le catalogue"),
                 vieuxRapports, date: dernierRapport, coché: true)
        }

        // MARK: 6. Les fichiers oubliés, jamais cochés
        func oublié(_ chemin: String, _ catégorie: ÉlémentANettoyer.Catégorie) {
            let clés: Set<URLResourceKey> = [.addedToDirectoryDateKey, .creationDateKey, .contentModificationDateKey, .isRegularFileKey, .totalFileAllocatedSizeKey]
            guard montrable(chemin), let v = try? URL(fileURLWithPath: chemin).resourceValues(forKeys: clés), v.isRegularFile == true else { return }
            let ouvert = dernièreOuverture(chemin)
            // Tous, même ceux d'hier : la page les filtre par âge, et changer l'âge ne relit pas le disque.
            guard let dernier = [ouvert, v.addedToDirectoryDate, v.creationDate, v.contentModificationDate].compactMap({ $0 }).max() else { return }
            let nom = (chemin as NSString).lastPathComponent
            let (avis, raison): (AvisDeNettoyage, String)
            if catégorie == .installateurs {
                // « Vorssaint-3.4.7.dmg » : le nom d'une app déjà installée, l'installateur a fait son travail.
                let base = String((nom as NSString).deletingPathExtension.prefix { !$0.isNumber }).trimmingCharacters(in: CharacterSet(charactersIn: " -_.v"))
                let k = RèglesDeNettoyage.normalise(base)
                (avis, raison) = k.count >= 4 && parc.noms.contains(k)
                    ? (.effaçable, String(localized: "\(base) est déjà installée : l'installateur a fini son travail.", comment: "Nettoyage, raison d'une ligne ; le nom d'une app"))
                    : (.àRegarder, String(localized: "Un installateur dont Vigyl ne trouve pas l'app sur ce Mac.", comment: "Nettoyage, raison d'une ligne"))
            } else {
                (avis, raison) = (.àRegarder, catégorie == .captures ? String(localized: "Une image à toi : elle ne se refait pas.", comment: "Nettoyage, raison d'une ligne")
                                                                    : String(localized: "Un fichier reçu : il ne se refait pas.", comment: "Nettoyage, raison d'une ligne"))
            }
            pose(catégorie, nom, avis, raison, [CheminMesuré(chemin: chemin, octets: UInt64(v.totalFileAllocatedSize ?? 0))], date: dernier, repère: ouvert == nil ? .arrivée : .ouverture)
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

        // MARK: 7. /Library, montré et jamais jeté
        // CE QUE VIGYL NE PEUT PAS JETER, IL LE MONTRE. Ces dossiers sont à macOS : les jeter demande un
        // mot de passe, et Vigyl n'en demande jamais (D4). Le Finder, lui, le demande : la loupe y mène.
        func pourLeFinder(_ chemin: String, _ titre: String, _ avis: AvisDeNettoyage, _ raison: String) {
            guard !Task.isCancelled, let (chemins, m) = relève([chemin]) else { return }
            pose(.finder, titre, avis, raison, chemins, date: m.écrit,
                 bloqué: String(localized: "À jeter dans le Finder, qui demandera ton mot de passe", comment: "Nettoyage, case éteinte"))
        }
        for e in ["LaunchDaemons", "LaunchAgents"] {
            for n in (try? fm.contentsOfDirectory(atPath: "/Library/" + e))?.sorted() ?? [] where n.hasSuffix(".plist") && !RèglesDeNettoyage.estApple(n) && !RèglesDeNettoyage.estSensible(n) {
                guard let p = programmeDisparu("/Library/" + e + "/" + n) else { continue }
                pourLeFinder("/Library/" + e + "/" + n, String(localized: "Lancement automatique, \((n as NSString).deletingPathExtension)", comment: "Nettoyage, titre d'une ligne"), .effaçable,
                             String(localized: "Il doit lancer \((p as NSString).lastPathComponent), qui n'existe plus.", comment: "Nettoyage, raison d'une ligne"))
            }
        }
        for n in parc.aidesSeules.sorted() where !RèglesDeNettoyage.estApple(n) && !RèglesDeNettoyage.estSensible(n) {
            pourLeFinder(aides + "/" + n, String(localized: "Aide oubliée, \(n)", comment: "Nettoyage, titre d'une ligne"), .àRegarder,
                         String(localized: "Un programme qui tourne avec tous les droits, laissé par une app qui n'est plus là.", comment: "Nettoyage, raison d'une ligne"))
        }
        await progrès("/Library/Application Support")
        for n in (try? fm.contentsOfDirectory(atPath: "/Library/Application Support"))?.sorted() ?? [] where !n.hasPrefix(".") {
            let chemin = "/Library/Application Support/" + n
            var dossier: ObjCBool = false
            guard fm.fileExists(atPath: chemin, isDirectory: &dossier), dossier.boolValue, !RèglesDeNettoyage.estApple(n), !RèglesDeNettoyage.estSensible(n),
                  !RèglesDeNettoyage.dossiersDeMacOS.contains(RèglesDeNettoyage.normalise(n)) else { continue }
            if let id = RèglesDeNettoyage.identifiant(dans: n) {
                guard RèglesDeNettoyage.verdict(id, parc: parc) == .absente, !connueDeMacOS(id) else { continue }
            } else if parc.connaîtLeNom(n) { continue }
            pourLeFinder(chemin, n, .àRegarder, String(localized: "Aucune app ni outil de ce nom sur ce Mac.", comment: "Nettoyage, raison d'une ligne"))
        }

        rapport.éléments.sort { $0.catégorie != $1.catégorie ? $0.catégorie < $1.catégorie : $0.octets > $1.octets }
        rapport.interrompue = Task.isCancelled
        rapport.durée = horloge.now - début
        rapport.fichiersOuverts = utilisés.nombre
        return rapport
    }

    // MARK: Le jet

    @concurrent
    static func jette(_ choisis: [ÉlémentANettoyer], ouvertes: [AppOuverte]) async -> [String: RésultatDeJet] {
        let fm = FileManager.default
        let maison = NSHomeDirectory(), seuls = fichiersSeuls()
        let parc = inventaire(ouvertes: ouvertes, ailleurs: await appsAilleurs())
        let enCours = Set(ouvertes.map { $0.identifiant.lowercased() })
        let utilisés = FichiersOuverts.lis(sous: maison)
        let partent = Set(choisis.flatMap(\.chemins).map(\.chemin))
        var résultats: [String: RésultatDeJet] = [:]
        for e in choisis {
            var refus: String?
            if let p = e.chemins.lazy.compactMap({ utilisés.utilisateur(de: $0.chemin) }).first {
                refus = String(localized: "\(p) s'en sert en ce moment : laissé en place.", comment: "Nettoyage, refus ; l'argument est un programme")
            } else if e.catégorie == .sansApp, parc.connaîtLeNom(e.titre) {
                refus = String(localized: "L'app est de nouveau là : laissé en place.", comment: "Nettoyage, refus")
            }
            if let id = e.identifiant, e.catégorie != .restes {
                if enCours.contains(where: { $0 == id || $0.hasPrefix(id + ".") }) {
                    refus = String(localized: "L'app s'est ouverte entre temps : laissé en place.", comment: "Nettoyage, refus")
                }
            }
            for c in e.chemins {
                if let refus { résultats[c.chemin] = .refusé(refus); continue }
                // LES RESTES SE REVÉRIFIENT CHEMIN PAR CHEMIN : une ligne peut porter ceux de plusieurs apps.
                let nom = (c.chemin as NSString).lastPathComponent
                if e.catégorie == .restes, let id = RèglesDeNettoyage.identifiant(dans: RèglesDeNettoyage.sansÉquipe(nom)) ?? e.identifiant {
                    let v = RèglesDeNettoyage.verdict(id, parc: parc)
                    let parti = c.chemin.contains("/LaunchAgents/") ? programmeDisparu(c.chemin) != nil : !(v == .présente || v == .écarté || connueDeMacOS(id))
                    guard parti else { résultats[c.chemin] = .refusé(String(localized: "L'app est de nouveau là : laissé en place.", comment: "Nettoyage, refus")); continue }
                }
                var dossier: ObjCBool = false
                guard fm.fileExists(atPath: c.chemin, isDirectory: &dossier) else {
                    résultats[c.chemin] = .refusé(String(localized: "Déjà parti.", comment: "Nettoyage, refus")); continue
                }
                if let j = e.jumeau {
                    // LES DEUX COPIES NE PARTENT JAMAIS ENSEMBLE, et celle qui reste doit toujours être là.
                    guard fm.fileExists(atPath: j), !partent.contains(j) else {
                        résultats[c.chemin] = .refusé(String(localized: "L'autre copie part aussi, ou n'est plus là : celle ci reste.", comment: "Nettoyage, refus")); continue
                    }
                }
                if e.catégorie == .simulateurs, RèglesDeNettoyage.simulateurAllumé(c.chemin) {
                    résultats[c.chemin] = .refusé(String(localized: "Ce simulateur est allumé : laissé en place.", comment: "Nettoyage, refus")); continue
                }
                let permis = e.catégorie == .simulateurs ? RèglesDeNettoyage.jetableSimulateur(c.chemin, maison: maison, estDossier: dossier.boolValue)
                    : [.gros, .doublons, .projets].contains(e.catégorie)
                    ? RèglesDeNettoyage.jetablePersonnel(c.chemin, maison: maison, estDossier: dossier.boolValue)
                    : RèglesDeNettoyage.jetable(c.chemin, maison: maison, fichiersSeuls: seuls, estDossier: dossier.boolValue)
                guard e.bloqué == nil, permis else {
                    résultats[c.chemin] = .refusé(String(localized: "Vigyl ne jette pas ce chemin.", comment: "Refus d'une trace")); continue
                }
                do {
                    try fm.trashItem(at: URL(fileURLWithPath: c.chemin), resultingItemURL: nil)
                    résultats[c.chemin] = .jeté
                } catch {
                    let n = error as NSError
                    résultats[c.chemin] = .refusé(n.code == NSFileWriteNoPermissionError ? String(localized: "macOS a refusé. Jette-le dans le Finder.", comment: "Refus d'une trace") : n.localizedDescription)
                }
            }
        }
        return résultats
    }
}

// MARK: - L'état de la page

/// Gardé hors de la vue : changer de rubrique ou fermer la fenêtre pendant une analyse ne la perd pas.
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

    var délai: Int { didSet { UserDefaults.standard.set(délai, forKey: Self.cléDélai) } }
    static let délais = [30, 60, 90, 180, 365, 0]
    private static let cléDélai = "nettoyageDélai"

    enum Tri: String, CaseIterable { case taille, ancienneté }
    var tri: Tri { didSet { UserDefaults.standard.set(tri.rawValue, forKey: Self.cléTri) } }
    private static let cléTri = "nettoyageTri"

    init() {
        let lu = UserDefaults.standard.object(forKey: Self.cléDélai) as? Int
        délai = lu.flatMap { Self.délais.contains($0) ? $0 : nil } ?? 30
        tri = UserDefaults.standard.string(forKey: Self.cléTri).flatMap(Tri.init) ?? .taille
    }

    /// Assez vieux pour l'âge choisi. Une date illisible n'est jamais « oubliée » (D5) : montrée avec tout.
    func oublié(_ date: Date?) -> Bool { délai == 0 || (RèglesDeNettoyage.jours(depuis: date, maintenant: Date()) ?? -1) >= délai }

    var montrés: [ÉlémentANettoyer] { rapport.éléments.filter { !$0.catégorie.selonLÂge || oublié($0.dernièreÉcriture) } }

    /// Les identifiants des apps ouvertes, lus sur l'acteur principal comme NSWorkspace le demande.
    private var ouvertes: [AnalyseDeNettoyage.AppOuverte] { Self.appsOuvertes() }
    static func appsOuvertes() -> [AnalyseDeNettoyage.AppOuverte] {
        NSWorkspace.shared.runningApplications.compactMap { a in a.bundleIdentifier.map { .init(identifiant: $0, nom: a.localizedName) } }
    }

    /// L'élément de la revue qui commence par ce chemin ; nil hors de la revue.
    func élément(_ id: String) -> ÉlémentANettoyer? { phase == .revue ? rapport.éléments.first { $0.id == id } : nil }

    /// Tout ce qui est coché, même ce que l'âge choisi ou l'onglet ouvert ne montre pas : le pied le compte, et
    /// `cachés` oblige à le revoir avant le bouton rouge (D107).
    var sélection: [ÉlémentANettoyer] { rapport.éléments.filter { cochés.contains($0.id) && $0.bloqué == nil } }

    func coche(_ e: ÉlémentANettoyer, _ oui: Bool) {
        guard e.bloqué == nil else { return }
        if oui { cochés.insert(e.id); dépliésParLaCase.insert(e.id) } else { cochés.remove(e.id) }
    }
    /// CE QUI A ÉTÉ COCHÉ SE VOIT TOUJOURS (D107), même dans une section qui ne montre que ses premières
    /// lignes, et reste visible une fois décoché : une ligne ne disparaît pas sous la souris.
    private(set) var dépliésParLaCase: Set<String> = []
    func coche(_ éléments: [ÉlémentANettoyer], _ oui: Bool) { for e in éléments { coche(e, oui) } }
    func décocheTout() { cochés = [] }
    /// Ce que « Sélectionner » peut prendre : ce que la page montre maintenant, et que Vigyl a le droit de jeter.
    /// Au résumé, tout : le choix ouvre alors l'onglet des lignes cochées, qui les montre une par une.
    var cochables: [ÉlémentANettoyer] { (auRésumé ? montrés : vus).filter { $0.bloqué == nil && $0.catégorie != .finder } }

    /// L'avis montré seul dans la page ; nil montre tout. Les cases cochées ailleurs restent cochées, et
    /// le pied les compte : un filtre cache, il ne décoche pas.
    var filtre: AvisDeNettoyage?
    func éléments(_ a: AvisDeNettoyage) -> [ÉlémentANettoyer] { montrés.filter { $0.avis == a } }

    // MARK: Les onglets et la recherche

    enum Partie: Int, CaseIterable, Identifiable {
        case ensemble, apps, développement, restes, fichiers, place, cochés
        var id: Int { rawValue }
    }
    var partie: Partie = .ensemble {
        didSet {
            filtre = nil
            recherche = ""
            if partie == .cochés { revus = cochés }
        }
    }
    /// Les lignes de l'onglet « Cochés » : celles qui l'étaient à son ouverture. Décochée, une ligne reste sous la souris.
    private(set) var revus: Set<String> = []
    var recherche = ""
    var mots: [String] { recherche.split(whereSeparator: \.isWhitespace).map(String.init) }

    static func partie(_ c: ÉlémentANettoyer.Catégorie) -> Partie { c.deDéveloppement ? .développement : c.àEmm ? .fichiers : .restes }
    func éléments(_ p: Partie) -> [ÉlémentANettoyer] { montrés.filter { Self.partie($0.catégorie) == p } }

    /// Chaque mot, dans n'importe quel ordre, sans se soucier des accents ni des majuscules.
    nonisolated static func trouve(_ mots: [String], dans textes: [String]) -> Bool {
        mots.allSatisfy { m in textes.contains { $0.localizedStandardContains(m) } }
    }
    /// Partout, quel que soit l'onglet, et même les fichiers plus récents que l'âge choisi : qui cherche un nom
    /// veut le trouver. Le chemin sans le dossier du compte, sinon son nom y serait dans chaque ligne.
    var trouvés: [ÉlémentANettoyer] {
        let m = mots
        return m.isEmpty ? [] : rapport.éléments.filter { e in Self.trouve(m, dans: [e.titre, e.identifiant ?? ""] + e.chemins.map(\.court)) }
    }

    /// Le résumé, sans avis choisi ni recherche : des totaux, aucune ligne.
    var auRésumé: Bool { partie == .ensemble && filtre == nil && mots.isEmpty }
    /// Les lignes que la page montre en ce moment.
    var vus: [ÉlémentANettoyer] {
        if !mots.isEmpty { return trouvés }
        switch partie {
        case .ensemble: return filtre.map(éléments) ?? []
        case .apps, .place: return []
        case .développement, .restes, .fichiers: return éléments(partie)
        case .cochés: return rapport.éléments.filter { revus.contains($0.id) || cochés.contains($0.id) }
        }
    }
    /// CE QUI EST COCHÉ SANS ÊTRE SOUS LES YEUX. Tant qu'il y en a, le bouton rouge mène à l'onglet « Cochés » au lieu
    /// de jeter : on ne retire que ce qui a été montré (D107).
    var cachés: [ÉlémentANettoyer] {
        let v = Set(vus.map(\.id))
        return sélection.filter { !v.contains($0.id) }
    }

    private(set) var fouille = false
    @ObservationIgnored private var tâcheDeFouille: Task<Void, Never>?

    func analyse(trace: @escaping @MainActor (String) -> Void) {
        guard tâche == nil else { return }
        tâcheDeFouille?.cancel()
        phase = .analyse
        résultats = [:]
        étape = ""
        fouille = true
        let ouvertes = ouvertes
        let relevé = Task { await Ménage.partagé.mesure(trace: trace) }
        tâche = Task(priority: .userInitiated) { [weak self] in
            let r = await AnalyseDeNettoyage.analyse(ouvertes: ouvertes) { self?.étape = $0 }
            guard let self else { return }
            self.tâche = nil
            if r.interrompue {
                relevé.cancel()
                self.fouille = false
                self.phase = .accueil
                trace(String(localized: "nettoyage, analyse arrêtée après \(Vigie.ms(r.durée)) ms", comment: "Trace de la rubrique Ménage"))
                return
            }
            self.rapport = r
            self.cochés = Set(r.éléments.filter(\.cochéDAvance).map(\.id))
            self.dépliésParLaCase = self.cochés
            self.filtre = nil
            if self.partie == .cochés { self.partie = .ensemble }
            self.phase = .revue
            let total = r.éléments.reduce(0) { $0 + $1.octets }
            trace(String(localized: "nettoyage, analyse : \(r.éléments.count) éléments, \(Octets.lisible(Int(clamping: total))), comparés à \(r.programmes) programmes, \(r.sensibles) dossiers de portefeuilles ou de clés écartés, \(r.refusés.count) endroits refusés, en \(Vigie.ms(r.durée)) ms", comment: "Trace de la rubrique Ménage"))
            for e in r.éléments where !e.catégorie.àEmm {
                let cite = e.catégorie == .sansApp || (e.catégorie == .restes && e.avis == .àRegarder)
                trace("  [\(e.bloqué != nil ? "!" : e.cochéDAvance ? "x" : " ")] \(e.avis), \(e.catégorie), \(e.titre), \(Octets.lisible(Int(clamping: e.octets))), \(e.chemins.count == 1 ? e.chemins[0].court : "\(e.chemins.count) chemins")\(cite ? "" : " : " + e.raison)")
            }
            for e in r.refusés { trace(String(localized: "  refusé à la lecture : \(e)", comment: "Trace de la rubrique Ménage")) }
            self.tâcheDeFouille = Task { [weak self] in
                await withTaskCancellationHandler { await relevé.value } onCancel: { relevé.cancel() }
                guard !Task.isCancelled else { return }
                self?.rapport.éléments += Self.simulateurs(Ménage.partagé.simulateurs)
                let horloge = ContinuousClock(), début = horloge.now
                let p = await AnalyseDeNettoyage.personnels(Ménage.partagé.mesures, déjà: Set(r.éléments.flatMap(\.chemins).map(\.chemin))) { Ménage.partagé.étape = $0 }
                guard let self, !Task.isCancelled else { return }
                self.rapport.éléments += p.éléments
                self.rapport.sensibles += p.sensibles
                self.fouille = false
                for c in [ÉlémentANettoyer.Catégorie.projets, .gros, .doublons] {
                    let l = p.éléments.filter { $0.catégorie == c }
                    trace("  \(c), \(l.count), \(Octets.lisible(Int(clamping: l.reduce(0) { $0 + $1.octets }))), \(Vigie.ms(horloge.now - début)) ms")
                }
            }
        }
    }

    static func simulateurs(_ l: [SimulateurMesuré]) -> [ÉlémentANettoyer] {
        l.filter { $0.mort || $0.octets >= AnalyseDeNettoyage.tailleMinimale }.map { s in
            let raison = s.allumé ? String(localized: "Allumé en ce moment : éteins le, puis refais l'analyse.", comment: "Ménage, raison d'une ligne")
                : s.mort ? (s.systèmeÀPart ? String(localized: "En trop : la version du système faite pour ce modèle n'est plus installée dans Xcode, il ne peut plus démarrer.", comment: "Ménage, raison d'une ligne")
                                           : String(localized: "En trop : son système n'est plus installé dans Xcode, il ne peut plus démarrer.", comment: "Ménage, raison d'une ligne"))
                : String(localized: "Il peut encore démarrer. Il garde les apps que tu y as installées et leurs données d'essai. Xcode sait en recréer un vide.", comment: "Ménage, raison d'une ligne")
            return ÉlémentANettoyer(catégorie: .simulateurs, titre: s.système.isEmpty ? s.nom : s.nom + ", " + s.système, raison: raison,
                                    chemins: [CheminMesuré(chemin: CatalogueMénage.dossierDesSimulateurs + "/" + s.id, octets: s.octets)], dernièreÉcriture: s.écrit, cochéDAvance: false,
                                    bloqué: s.allumé ? raison : nil, avis: s.allumé ? .pasMaintenant : s.mort ? .effaçable : .àRegarder)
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
            // LE DOSSIER À LA CORBEILLE, PUIS LA FICHE CHEZ APPLE. Sans la seconde étape, Xcode garderait un appareil
            // cassé dans sa liste. Essayé le 23 décembre 2026 sur des simulateurs d'essai, dans un jeu à part :
            // `simctl delete` accepte un appareil dont le dossier est déjà parti, et le retire de la liste.
            let simulateurs = choisis.filter { $0.catégorie == .simulateurs }.map(\.id).filter { r[$0] == .jeté }
            if !simulateurs.isEmpty {
                let ids = simulateurs.map { ($0 as NSString).lastPathComponent }
                let échec = await CatalogueMénage.oublieLesSimulateurs(ids)
                trace(échec.map { String(localized: "  la liste d'Xcode garde \(ids.count) simulateurs dont le dossier est parti : \($0)", comment: "Trace de la rubrique Ménage ; accordé au pluriel par le catalogue") }
                      ?? String(localized: "  \(ids.count) simulateurs retirés de la liste d'Xcode", comment: "Trace de la rubrique Ménage ; accordé au pluriel par le catalogue"))
            }
            Ménage.partagé.retire(Set(r.filter { $0.value == .jeté }.map(\.key)))
            self.phase = .fin
        }
    }

    /// Ce qui est parti, en octets : la somme des chemins réellement mis à la corbeille.
    var octetsJetés: UInt64 { rapport.éléments.flatMap(\.chemins).filter { résultats[$0.chemin] == .jeté }.reduce(0) { $0 + $1.octets } }
    var refusés: [CheminMesuré] { rapport.éléments.flatMap(\.chemins).filter { if case .refusé = résultats[$0.chemin] { true } else { false } } }

    /// Après le jet : la liste revient, sans ce qui est parti. Refaire toute l'analyse pour continuer à
    /// trier serait du temps perdu.
    func reprend() {
        guard tâche == nil else { return }
        rapport.éléments = rapport.éléments.compactMap { e in
            let restent = e.chemins.filter { résultats[$0.chemin] != .jeté }
            return restent.isEmpty ? nil : restent.count == e.chemins.count ? e : e.avec(restent)
        }
        cochés = []
        résultats = [:]
        // L'onglet d'où il vient ; celui des lignes cochées est vide maintenant.
        partie = partie == .cochés ? .ensemble : partie
        phase = rapport.éléments.isEmpty && !fouille ? .accueil : .revue
        Ménage.partagé.relisLesDisques()
    }

    func recommence() {
        guard tâche == nil else { return }
        tâcheDeFouille?.cancel()
        fouille = false
        rapport = RapportDeNettoyage()
        cochés = []
        résultats = [:]
        partie = .ensemble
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
