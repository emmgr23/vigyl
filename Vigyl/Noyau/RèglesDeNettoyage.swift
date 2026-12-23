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

    mutating func ajoute(identifiant: String) {
        let k = identifiant.lowercased()
        if !k.isEmpty { identifiants.insert(k) }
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

    // MARK: Ce qui n'est jamais proposé

    static let motsSensibles = [
        "wallet", "ledger", "trezor", "exodus", "electrum", "metamask", "phantom", "coinbase", "bitcoin", "ethereum",
        "monero", "litecoin", "solana", "keplr", "rabby", "casper", "ronin", "atomicdex", "keystore", "keychain",
        "1password", "onepassword", "agilebits", "bitwarden", "keepass", "lastpass", "dashlane", "protonpass", "authy",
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
    static let outilsSansApp: Set<String> = ["org.swift", "org.llvm", "org.python", "org.nodejs", "org.rust-lang", "org.carthage", "org.cocoapods", "org.gnu", "sh.brew"]

    static func éditeur(_ identifiant: String) -> String {
        let m = identifiant.split(separator: ".")
        let deux = m.prefix(2).joined(separator: ".")
        return éditeursPartagés.contains(deux) ? m.prefix(3).joined(separator: ".") : deux
    }

    static func verdict(_ identifiant: String, parc: ParcDApps) -> Verdict {
        let k = identifiant.lowercased()
        if estApple(k) || estSensible(k) || k.hasPrefix("com.emm.vigyl") || outilsSansApp.contains(éditeur(k)) { return .écarté }
        for i in parc.identifiants where k == i || k.hasPrefix(i + ".") || i.hasPrefix(k + ".") { return .présente }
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

    // MARK: Le dernier barrage

    /// Les dossiers sous lesquels Vigyl peut jeter, et eux seuls. Vérifié au moment du jet, pas
    /// seulement à l'analyse. Un dossier de la liste n'est jamais jetable lui même.
    static func racines(maison: String) -> [String] {
        let b = maison + "/Library"
        return [b + "/Caches", b + "/Logs", b + "/Preferences", b + "/Saved Application State", b + "/HTTPStorages", b + "/WebKit",
                b + "/Cookies", b + "/Application Support",
                b + "/Developer/Xcode/DerivedData", b + "/Developer/Xcode/UserData/Previews",
                b + "/Developer/Xcode/iOS DeviceSupport", b + "/Developer/Xcode/watchOS DeviceSupport", b + "/Developer/Xcode/tvOS DeviceSupport",
                b + "/Developer/Xcode/visionOS DeviceSupport", b + "/Developer/Xcode/macOS DeviceSupport",
                b + "/Developer/CoreSimulator/Caches",
                maison + "/.cache"]
    }

    /// Les dossiers jetables en entier : des caches de gestionnaires de paquets, qui se refont.
    static func entiers(maison: String) -> Set<String> {
        [maison + "/.npm/_cacache", maison + "/.gradle/caches", maison + "/.cargo/registry/cache", maison + "/.bun/install/cache"]
    }

    /// `fichiersSeuls` : les dossiers où seul un FICHIER posé directement dedans est jetable
    /// (Téléchargements, le dossier des captures), jamais un sous dossier.
    static func jetable(_ chemin: String, maison: String, fichiersSeuls: [String], estDossier: Bool) -> Bool {
        guard chemin.hasPrefix(maison + "/"), !chemin.contains("/../"), !chemin.contains("/./"), !chemin.contains("//"),
              !chemin.hasSuffix("/"), !chemin.hasSuffix("/..") else { return false }
        let nom = (chemin as NSString).lastPathComponent
        guard !estSensible(nom) else { return false }
        if entiers(maison: maison).contains(chemin) { return true }
        for r in racines(maison: maison) where chemin.hasPrefix(r + "/") {
            // DANS CES DOSSIERS, UN SEUL NIVEAU : ce que Vigyl y propose est toujours un enfant
            // direct (un dossier d'app, un fichier de réglages). Les journaux ont un niveau de plus,
            // les rapports de plantage.
            let reste = chemin.dropFirst(r.count + 1)
            let niveaux = reste.split(separator: "/").count
            guard niveaux == 1 || (r.hasSuffix("/Logs") && niveaux == 2 && reste.hasPrefix("DiagnosticReports/")) else { return false }
            return !estApple(nom)
        }
        let parent = (chemin as NSString).deletingLastPathComponent
        return !estDossier && fichiersSeuls.contains(parent)
    }
}
