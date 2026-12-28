//  RèglesDeNettoyage.swift
//  Vigyl
//
//  CE QUI DÉCIDE QU'UN ÉLÉMENT EST UN RESTE, ET CE QUI NE SERA JAMAIS PROPOSÉ. Rien ici ne lit ni
//  n'écrit le disque : chaque règle reçoit un nom, une date ou un parc d'apps, et rend un verdict.
//  C'est voulu : ces règles se vérifient seules, avec des noms inventés, avant de toucher un Mac.

import Foundation

/// Les programmes présents sur ce Mac, tels que le nettoyage les compare.
nonisolated struct ParcDApps: Sendable {
    /// Identifiants de paquet en minuscules : apps, aides, extensions, greffons, services.
    var identifiants: Set<String> = []
    /// Noms normalisés (`Désinstallation.normalise` : minuscules, sans accents ni ponctuation).
    var noms: Set<String> = []
    /// Les outils du Terminal présents, les programmes et bibliothèques de macOS, et les morceaux des
    /// identifiants (« com.bjango.istatmenus » donne « bjango » et « istatmenus ») : normalisés aussi.
    var outils: Set<String> = []
    var système: Set<String> = []
    var morceaux: Set<String> = []
    /// Les aides de /Library/PrivilegedHelperTools dont aucune app n'est là.
    var aidesSeules: [String] = []

    /// QUELQUE CHOSE SUR CE MAC PORTE T IL CE NOM ? Large exprès : un dossier « Google » appartient à
    /// Chrome, « Code » à Visual Studio Code. Une correspondance de trop cache un reste ; une de moins
    /// proposerait le dossier d'une app installée. Moins de 4 lettres : trop court pour conclure.
    func connaîtLeNom(_ nom: String) -> Bool {
        let k = RèglesDeNettoyage.normalise(nom)
        guard k.count >= 4, !Désinstallation.nomsCommuns.contains(k) else { return true }
        // « org.pqrs » : un début d'identifiant.
        let bas = nom.lowercased()
        if bas.contains("."), identifiants.contains(where: { $0 == bas || $0.hasPrefix(bas + ".") }) { return true }
        if noms.contains(k) || outils.contains(k) || système.contains(k) || morceaux.contains(k) { return true }
        // Le début suffit, dans les deux sens : « Topaz Labs » et « topazgigapixelai » ne se touchent
        // pas, mais leur premier mot, oui.
        if noms.contains(where: { $0.count >= 4 && (k.hasPrefix($0) || $0.hasPrefix(k)) }) { return true }
        if morceaux.contains(where: { $0.count >= 5 && (k.hasPrefix($0) || $0.hasPrefix(k)) }) { return true }
        let premier = RèglesDeNettoyage.normalise(String(nom.split(whereSeparator: { " -_.".contains($0) }).first ?? ""))
        guard premier.count >= 4, premier != k else { return false }
        return noms.contains { $0.hasPrefix(premier) } || morceaux.contains(premier) || outils.contains(premier)
    }

    mutating func ajoute(identifiant: String) {
        let k = identifiant.lowercased()
        guard !k.isEmpty else { return }
        identifiants.insert(k)
        for m in k.split(separator: ".").dropFirst() {
            let n = RèglesDeNettoyage.normalise(String(m))
            if n.count >= 4 { morceaux.insert(n) }
        }
    }
}

nonisolated enum RèglesDeNettoyage {

    // MARK: Les noms

    static func normalise(_ s: String) -> String {
        s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil).filter { $0.isLetter || $0.isNumber }
    }

    /// Les premiers morceaux d'un identifiant de paquet. La liste est fermée : « notes.v2.final » a
    /// trois morceaux aussi, et ce n'est pas un identifiant.
    static let premiersMorceaux: Set<String> = [
        "com", "org", "net", "io", "dev", "app", "co", "me", "ai", "info", "edu", "gov", "tech", "cloud", "tv", "xyz",
        "pro", "so", "sh", "gg", "to", "is", "fm", "im", "us", "uk", "fr", "de", "ch", "at", "be", "it", "es", "pt",
        "br", "nl", "se", "no", "fi", "dk", "pl", "cz", "ru", "ua", "jp", "cn", "kr", "tw", "in", "ca", "au", "nz", "eu",
    ]

    /// Ce qui suit l'identifiant dans un nom de fichier de ~/Library.
    static let suffixes = [".plist", ".savedstate", ".binarycookies", ".shipit"]

    /// L'identifiant de paquet que porte un nom de ~/Library, en minuscules, ou nil si le nom n'en
    /// est pas un. « com.electron.pinokio.plist » et « com.electron.pinokio.savedState » rendent
    /// tous les deux « com.electron.pinokio ». Trois morceaux au moins : « com.google » est un
    /// éditeur, pas une app.
    static func identifiant(dans nom: String) -> String? {
        var k = nom.lowercased()
        for s in suffixes where k.hasSuffix(s) { k = String(k.dropLast(s.count)); break }
        let morceaux = k.split(separator: ".", omittingEmptySubsequences: false)
        guard morceaux.count >= 3, let premier = morceaux.first, premiersMorceaux.contains(String(premier)) else { return nil }
        for m in morceaux {
            guard !m.isEmpty, m.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") }) else { return nil }
        }
        return k
    }

    /// « ABCDE12345.group.com.exemple.app » rend « com.exemple.app » : les dossiers partagés entre les apps
    /// d'un éditeur portent son équipe (10 caractères) ou « group. » devant l'identifiant.
    static func sansÉquipe(_ nom: String) -> String {
        var s = Substring(nom)
        if let point = s.firstIndex(of: "."), s.distance(from: s.startIndex, to: point) == 10,
           s[..<point].allSatisfy({ $0.isASCII && ($0.isUppercase || $0.isNumber) }) { s = s[s.index(after: point)...] }
        if s.lowercased().hasPrefix("group.") { s = s.dropFirst(6) }
        return String(s)
    }

    // MARK: Ce qui n'est jamais proposé

    static let motsSensibles = [
        "wallet", "ledger", "trezor", "exodus", "electrum", "metamask", "phantom", "coinbase", "bitcoin", "ethereum",
        "monero", "litecoin", "solana", "keplr", "rabby", "casper", "ronin", "atomicdex", "keystore", "keychain",
        "1password", "onepassword", "enpass", "strongbox", "nordpass", "roboform", "agilebits", "bitwarden", "keepass", "lastpass", "dashlane", "protonpass", "authy",
        "yubico", "gnupg", "gpgtools", "openssh", "veracrypt", "cryptomator",
    ]

    static func estSensible(_ nom: String) -> Bool {
        let k = normalise(nom)
        return motsSensibles.contains { k.contains($0) }
    }

    /// Ce qui appartient à macOS : jamais proposé, quelle que soit la catégorie.
    static func estApple(_ nom: String) -> Bool {
        let k = nom.lowercased()
        return k.hasPrefix("com.apple.") || k.hasPrefix("group.com.apple.") || k.hasPrefix("systemgroup.")
            || k == "com.apple" || k.hasPrefix("apple")
    }

    // MARK: Le verdict sur un identifiant

    enum Verdict: Sendable, Equatable {
        /// À macOS, à Vigyl, ou un secret : jamais proposé.
        case écarté
        /// L'app est là, ou un programme qui porte cet identifiant.
        case présente
        /// L'app n'est pas là, mais une autre app du même éditeur l'est : les deux peuvent
        /// partager ce dossier. Proposé, jamais coché.
        case éditeurPrésent
        /// Ni l'app, ni aucune autre de son éditeur.
        case absente
    }

    /// Des débuts d'identifiant que des éditeurs sans rapport partagent : pour eux, « le même
    /// éditeur » demande un morceau de plus (`com.github.wez` et non `com.github`).
    static let éditeursPartagés: Set<String> = ["com.github", "io.github", "com.gitlab", "io.gitlab", "com.electron", "org.sourceforge", "net.sourceforge", "com.googlecode"]

    /// Des outils de développement qui portent un identifiant sans être des apps : leurs dossiers ne
    /// sont pas les restes de quelque chose qui est parti.
    static let outilsSansApp: Set<String> = ["org.swift", "org.llvm", "org.python", "org.nodejs", "org.rust-lang", "org.carthage", "org.cocoapods", "org.gnu", "sh.brew",
                                             // Pas des apps non plus : l'impression de macOS (cochée à tort, essai du
                                             // 23 décembre 2026) et un composant de statistiques que des apps embarquent.
                                             "org.cups", "com.segment",
                                             // Raccourcis, d'Apple, garde le nom de l'app qu'il était avant son rachat.
                                             "is.workflow"]

    static func éditeur(_ identifiant: String) -> String {
        let m = identifiant.split(separator: ".")
        let deux = m.prefix(2).joined(separator: ".")
        return éditeursPartagés.contains(deux) ? m.prefix(3).joined(separator: ".") : deux
    }

    static func verdict(_ identifiant: String, parc: ParcDApps) -> Verdict {
        let k = identifiant.lowercased()
        if estApple(k) || estSensible(k) || k.hasPrefix("com.emm.vigyl") || outilsSansApp.contains(éditeur(k)) { return .écarté }
        // Le tiret aussi : « com.wondershare.pdfelement-custom » est à PDFelement, installé (essai du
        // 23 décembre 2026 : il passait pour une app partie, comme les réglages d'Alfred).
        for i in parc.identifiants where k == i || k.hasPrefix(i + ".") || k.hasPrefix(i + "-") || i.hasPrefix(k + ".") { return .présente }
        // Une app présente sous un autre identifiant (renommée par son éditeur) garde son nom : le
        // dernier morceau, comparé aux noms des apps.
        if let dernier = k.split(separator: ".").last {
            let n = normalise(String(dernier))
            if n.count >= 4, parc.noms.contains(n) { return .présente }
        }
        let é = éditeur(k)
        if parc.identifiants.contains(where: { éditeur($0) == é }) { return .éditeurPrésent }
        return .absente
    }

    // MARK: Les cases cochées d'avance

    /// 30 jours sans une écriture : un reste écrit hier a encore un programme derrière lui, que
    /// Vigyl n'a pas su trouver. C'est la garde contre tout ce que l'inventaire ne voit pas (un
    /// outil en ligne de commande, une app sur un disque débranché).
    static let joursDUnReste = 30
    /// 7 jours : un journal de la semaine sert encore à comprendre un plantage ; un projet compilé
    /// cette semaine sera recompilé demain, et le jeter ne ferait que rallonger la compilation.
    static let joursRécents = 7

    static func jours(depuis date: Date?, maintenant: Date) -> Int? {
        date.map { max(0, Int(maintenant.timeIntervalSince($0) / 86_400)) }
    }

    /// Un reste se coche d'avance s'il est sans données, d'une app dont l'éditeur n'a plus rien
    /// ici, et que rien n'a écrit depuis 30 jours. Une date illisible n'est jamais « vieille » (D5).
    static func cocheUnReste(_ v: Verdict, données: Bool, jours: Int?) -> Bool {
        v == .absente && !données && (jours ?? 0) >= joursDUnReste
    }

    /// 90 jours sans une écriture : une saison. Une app qu'on ouvre écrit au moins ses réglages ; au delà,
    /// le dossier d'une app partie ne sert plus à personne.
    static let joursDOubli = 90

    // MARK: Le dernier barrage

    /// Les dossiers sous lesquels Vigyl peut jeter, et eux seuls. Vérifié au moment du jet, pas
    /// seulement à l'analyse. Un dossier de la liste n'est jamais jetable lui même.
    static func racines(maison: String) -> [String] {
        let b = maison + "/Library"
        return [b + "/Caches", b + "/Logs", b + "/Preferences", b + "/Saved Application State", b + "/HTTPStorages", b + "/WebKit",
                b + "/Cookies", b + "/Application Support", b + "/Containers", b + "/Group Containers", b + "/Application Scripts",
                b + "/LaunchAgents",
                b + "/Developer/Xcode/DerivedData", b + "/Developer/Xcode/UserData/Previews",
                b + "/Developer/Xcode/iOS DeviceSupport", b + "/Developer/Xcode/watchOS DeviceSupport", b + "/Developer/Xcode/tvOS DeviceSupport",
                b + "/Developer/Xcode/visionOS DeviceSupport", b + "/Developer/Xcode/macOS DeviceSupport",
                b + "/Developer/CoreSimulator/Caches",
                // Avant « .cache », qui le contient : la première racine qui convient décide.
                maison + "/.cache/huggingface/hub",
                maison + "/.cache"]
    }

    /// Les dossiers de macOS dans ~/Library/Application Support qui ne portent pas son nom. `MobileSync`
    /// contient les sauvegardes d'iPhone : jamais proposé, jamais jetable. La liste ne suffit pas seule,
    /// `ParcDApps.système` la complète avec les noms des programmes de macOS.
    static let dossiersDeMacOS: Set<String> = [
        "mobilesync", "addressbook", "appstore", "callhistorydb", "callhistorytransactions", "clouddocs", "crashreporter", "controlcenter",
        "differentialprivacy", "diskimages", "dock", "facetime", "fileprovider", "gamekit", "icloud", "ilifemediabrowser", "knowledge",
        "music", "notificationcenter", "passkit", "photos", "proapps", "quicklook", "safari", "syncservices", "sesstorage", "siri", "spotlight",
        "icdd", "animoji", "stickers", "translation", "tips", "calendars", "contacts", "messages", "mail", "notes", "reminders", "podcasts",
        "books", "home", "maps", "news", "stocks", "weather", "screentime", "shortcuts", "sharedfilelist", "networkserviceproxy", "vigyl",
        "homeenergy", "personalizationportrait", "responsekit", "locationaccessstore", "garageband", "logic", "imovie", "finalcutpro", "xcode", "btserver", "livefsd",
    ]

    /// JAMAIS EN ENTIER. « ~/.cache/huggingface » porte les modèles, et aussi le jeton de connexion
    /// (`token`, documentation de huggingface_hub, `HF_TOKEN_PATH`). Vigyl promet de ne jamais
    /// proposer une clé : ses modèles se proposent un par un, le dossier jamais (23 décembre 2026).
    static func jamaisEntiers(maison: String) -> Set<String> { [maison + "/.cache/huggingface", maison + "/.cache/huggingface/hub"] }

    /// Les noms sous lesquels un outil range une connexion dans son dossier de cache.
    static let nomsDeSecrets: Set<String> = ["token", "tokens", "stored_tokens", "credentials", "credentials.json", "auth.json", "cookies", ".netrc"]

    /// Les dossiers jetables en entier : des caches de gestionnaires de paquets, qui se refont.
    static func entiers(maison: String) -> Set<String> {
        [maison + "/.npm/_cacache", maison + "/.npm/_npx", maison + "/.platformio/.cache", maison + "/.espressif/dist", maison + "/.gradle/caches", maison + "/.cargo/registry/cache", maison + "/.bun/install/cache",
         maison + "/.cache/huggingface/xet"]
    }

    /// `fichiersSeuls` : les dossiers où seul un FICHIER posé directement dedans est jetable
    /// (Téléchargements, le dossier des captures), jamais un sous dossier.
    static func jetable(_ chemin: String, maison: String, fichiersSeuls: [String], estDossier: Bool) -> Bool {
        guard chemin.hasPrefix(maison + "/"), !chemin.contains("/../"), !chemin.contains("/./"), !chemin.contains("//"),
              !chemin.hasSuffix("/"), !chemin.hasSuffix("/..") else { return false }
        let nom = (chemin as NSString).lastPathComponent
        guard !estSensible(nom), !jamaisEntiers(maison: maison).contains(chemin) else { return false }
        if entiers(maison: maison).contains(chemin) { return true }
        let archives = maison + "/Library/Developer/Xcode/Archives/"
        if chemin.hasPrefix(archives) { return estDossier && nom.hasSuffix(".xcarchive") && chemin.dropFirst(archives.count).split(separator: "/").count == 2 }
        for r in racines(maison: maison) where chemin.hasPrefix(r + "/") {
            // DANS CES DOSSIERS, UN SEUL NIVEAU : ce que Vigyl y propose est toujours un enfant
            // direct (un dossier d'app, un fichier de réglages). Les journaux ont un niveau de plus,
            // les rapports de plantage.
            let reste = chemin.dropFirst(r.count + 1)
            let niveaux = reste.split(separator: "/").count
            guard niveaux == 1 || (r.hasSuffix("/Logs") && niveaux == 2 && reste.hasPrefix("DiagnosticReports/")) else { return false }
            // Un groupe commence par l'équipe : « ABCDE12345.com.exemple.app ». Le nom d'Apple se cherche après.
            guard !estApple(sansÉquipe(nom)) else { return false }
            return !(r.hasSuffix("/Application Support") && dossiersDeMacOS.contains(normalise(nom)))
        }
        let parent = (chemin as NSString).deletingLastPathComponent
        return !estDossier && fichiersSeuls.contains(parent)
    }

    /// Un simulateur entier, et rien d'autre : « …/CoreSimulator/Devices/<identifiant> ».
    static func jetableSimulateur(_ chemin: String, maison: String, estDossier: Bool) -> Bool {
        let racine = maison + "/Library/Developer/CoreSimulator/Devices/"
        return estDossier && chemin.hasPrefix(racine) && UUID(uuidString: String(chemin.dropFirst(racine.count))) != nil
    }

    /// Relu juste avant le jet, dans la fiche de l'appareil : 3 est « allumé » (la même lecture que le Ménage).
    /// Une fiche illisible ne prouve pas qu'il est éteint : il reste.
    static func simulateurAllumé(_ chemin: String) -> Bool {
        guard let état = NSDictionary(contentsOfFile: chemin + "/device.plist")?["state"] as? Int else { return true }
        return état != 1
    }

    // MARK: Les fichiers d'emm

    /// Une vidéo ou un son : leur TITRE peut porter le nom d'un portefeuille (« The Phantom Menace »).
    static let médias: Set<String> = ["mkv", "mp4", "mov", "m4v", "avi", "webm", "ts", "mp3", "flac", "wav", "m4a", "aif", "aiff"]

    /// Un morceau du chemin porte le nom d'un portefeuille, d'un coffre ou d'une clé.
    static func cheminSensible(_ chemin: String, maison: String) -> Bool {
        guard !médias.contains((chemin as NSString).pathExtension.lowercased()) else { return false }
        return chemin.dropFirst(maison.count).split(separator: "/").contains { estSensible(String($0)) }
    }

    static func jetablePersonnel(_ chemin: String, maison: String, estDossier: Bool) -> Bool {
        guard chemin.hasPrefix(maison + "/"), !chemin.contains("/../"), !chemin.contains("/./"), !chemin.contains("//"), !chemin.hasSuffix("/") else { return false }
        let morceaux = chemin.dropFirst(maison.count + 1).split(separator: "/").map(String.init)
        guard let nom = morceaux.last, morceaux.count >= 2, morceaux[0] != "Library", !cheminSensible(chemin, maison: maison) else { return false }
        guard !morceaux.dropLast().contains(where: { $0.hasPrefix(".") }) else { return false }
        if estDossier {
            return DossierDeProjet.Genre(rawValue: nom) != nil ? seRefait(chemin) : Parcours.paquets.contains((nom as NSString).pathExtension.lowercased())
        }
        // Un fichier à l'intérieur d'un document fait d'un dossier : le document entier, ou rien.
        return !nom.hasPrefix(".") && !morceaux.dropLast().contains { m in
            let e = (m as NSString).pathExtension.lowercased()
            return Parcours.paquets.contains(e) || Parcours.protégés.contains(e)
        }
    }

    /// Le dossier porte le bon nom ET la recette est à côté : « target » seul ne veut rien dire.
    static func seRefait(_ chemin: String) -> Bool {
        let fm = FileManager.default
        let projet = (chemin as NSString).deletingLastPathComponent
        func à(_ n: String) -> Bool { fm.fileExists(atPath: projet + "/" + n) }
        switch DossierDeProjet.Genre(rawValue: (chemin as NSString).lastPathComponent) {
        case .node, .next: return à("package.json")
        case .swift: return à("Package.swift")
        case .cargo: return à("Cargo.toml")
        case .pods: return à("Podfile")
        case .venv, .venvNu: return fm.fileExists(atPath: chemin + "/pyvenv.cfg")
        case nil: return false
        }
    }

    static func raisonDuProjet(_ d: DossierDeProjet) -> (AvisDeNettoyage, String) {
        switch d.genre {
        case .node: return (.seRefait, String(localized: "Des paquets téléchargés, pas ton code. « npm install » les remet, avec internet.", comment: "Nettoyage, raison d'une ligne"))
        case .pods: return (.seRefait, String(localized: "Des paquets téléchargés, pas ton code. « pod install » les remet, avec internet.", comment: "Nettoyage, raison d'une ligne"))
        case .swift, .cargo, .next: return (.seRefait, String(localized: "Ce que l'outil a compilé, pas ton code. La prochaine compilation le refait, plus longue.", comment: "Nettoyage, raison d'une ligne"))
        case .venv, .venvNu:
            // Sans liste des paquets, personne ne sait refaire cet environnement à l'identique.
            let liste = ["requirements.txt", "pyproject.toml", "setup.py", "Pipfile", "uv.lock", "environment.yml"].contains { FileManager.default.fileExists(atPath: d.projet + "/" + $0) }
            return liste ? (.seRefait, String(localized: "Des paquets Python, pas ton code. La liste est à côté : l'environnement se réinstalle, avec internet.", comment: "Nettoyage, raison d'une ligne"))
                         : (.àRegarder, String(localized: "Des paquets Python, sans la liste à côté : tu devrais retrouver lesquels installer.", comment: "Nettoyage, raison d'une ligne"))
        }
    }
}
