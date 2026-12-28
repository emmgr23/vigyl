//  Crypto.swift
//  Vigyl

import Foundation

/// Une application de portefeuille, et ce que sa signature dit d'elle aujourd'hui.
nonisolated struct AppPortefeuille: Sendable, Identifiable, Equatable {
    enum État: Sendable, Equatable {
        case connue(depuis: Date)               // même équipe qu'à la première vue
        case nouvelle                           // vue pour la première fois aujourd'hui
        case équipeChangée(avant: String)       // le signataire n'est plus le même
        case adHoc                              // signée sans équipe : le procédé d'AMOS
        case pasLÉquipeOfficielle(attendue: String) // porte le nom d'une app connue, pas son équipe
        case nonSignée
        case illisible(String)
        var estÉquipeChangée: Bool { if case .équipeChangée = self { true } else { false } }
    }
    var id: String { chemin }
    let nom: String
    let chemin: String
    let identifiant: String
    let version: String
    let équipe: String?
    let état: État
    var gardéeDepuis: Date?
    /// L'identifiant de signature (`Identifier=` de codesign) : c'est sous ce nom que le filtre
    /// réseau voit ses flux, donc le nom que D106 coupe. Mesuré par M21 le 13 novembre 2026 : un
    /// binaire ad hoc « banc-envoi » est écrit et coupé sous son identifiant de signature.
    var identitéDeSignature: String?
    var navigateur = false
    /// Clé d'alerte : change quand l'état change, pour qu'une alerte vue ne cache pas la suivante.
    var cléDAlerte: String { "crypto.\(chemin).\(équipe ?? "aucune").\(alerte ? "alerte" : "ok")" }
    var alerte: Bool {
        switch état {
        case .équipeChangée, .adHoc, .nonSignée, .pasLÉquipeOfficielle: true
        default: false
        }
    }
    /// Ce que dit la signature, en mots simples. Écrit par Vigyl (D13).
    var résumé: String {
        switch état {
        case .connue(let d):
            String(localized: "Signée par l'équipe \(équipe ?? "?"), la même que le \(d.formatted(date: .abbreviated, time: .omitted)).", comment: "Crypto, état d'une application de portefeuille")
        case .nouvelle:
            String(localized: "Signée par l'équipe \(équipe ?? "?"). Vue pour la première fois : Vigyl s'en souviendra et dira si elle change.", comment: "Crypto, état d'une application de portefeuille")
        case .équipeChangée(let avant):
            String(localized: "L'ÉQUIPE A CHANGÉ : \(avant) avant, \(équipe ?? "aucune") maintenant. Une copie remplacée est le procédé des voleurs de portefeuilles. N'ouvre pas cette application et ne tape aucune phrase de récupération.", comment: "Crypto, état d'une application de portefeuille")
        case .pasLÉquipeOfficielle(let attendue):
            String(localized: "PAS L'ÉQUIPE DE L'ÉDITEUR : signée par \(équipe ?? "aucune équipe"), alors que la vraie est signée par \(attendue). Une fausse copie qui porte le nom d'une vraie application est le procédé des voleurs de portefeuilles. N'ouvre pas cette application et ne tape aucune phrase de récupération.", comment: "Crypto, état d'une application de portefeuille")
        case .adHoc:
            String(localized: "SIGNÉE SANS ÉQUIPE (ad hoc). Une vraie application de portefeuille est signée par son éditeur. N'ouvre pas cette application et ne tape aucune phrase de récupération.", comment: "Crypto, état d'une application de portefeuille")
        case .nonSignée:
            String(localized: "PAS SIGNÉE. Une vraie application de portefeuille est signée par son éditeur. N'ouvre pas cette application.", comment: "Crypto, état d'une application de portefeuille")
        case .illisible(let e):
            String(localized: "Signature illisible : \(e)", comment: "Crypto, état d'une application de portefeuille")
        }
    }
}

/// Ce que macOS laisse lire, navigateur par navigateur.
nonisolated struct AccèsNavigateur: Sendable, Identifiable, Equatable {
    enum Lecture: Error, Sendable, Equatable { case lu, absent, refusé(String) }
    var id: String { navigateur }
    let navigateur: String
    let lecture: Lecture
    /// Les extensions de portefeuille trouvées, vérifiées une à une. Vide si rien n'est lisible.
    var extensions: [ExtensionDePortefeuille] = []
    var portefeuilles: [String] { extensions.map { "\($0.nom) (\($0.profil))" } }
}

/// Trois faits, lus dans le profil du navigateur, jamais dans le coffre :
/// 1. son IDENTIFIANT : celui de la boutique, le même pour tout le monde. Une extension qui porte le
///    nom d'un portefeuille connu avec un autre identifiant en est une imitation ;
/// 2. son EMPLACEMENT d'installation (`extensions.settings.<id>.location` de Chromium, enum
///    ManifestLocation : 1 boutique, 2 et 6 préférence externe, 4 chargée à la main, 8 ligne de
///    commande, 7 et 9 politique de l'administrateur) ;
/// 3. son EMPREINTE DE BOUTIQUE : `_metadata/verified_contents.json`, signé par la boutique, posé à
///    l'installation depuis la boutique, et que Chrome utilise pour détecter un fichier modifié.
nonisolated struct ExtensionDePortefeuille: Sendable, Identifiable, Equatable {
    enum Verdict: Sendable, Equatable {
        /// Identifiant officiel, installée depuis la boutique, empreinte présente.
        case officielle
        /// Le nom d'un portefeuille connu, un autre identifiant que l'officiel.
        case imitation(officiel: String)
        /// Chargée hors de la boutique (à la main, ligne de commande) : la méthode des voleurs.
        case horsBoutique(emplacement: Int)
        /// Identifiant officiel mais sans l'empreinte de la boutique.
        case sansEmpreinte
        case reconnue
        /// Firefox : pas signée par Mozilla. `signedState` de extensions.json, valeurs de Mozilla
        /// (WebExtension.SignedStateFlags) : -1 inconnue, 0 absente, 1 examen préliminaire, 2 signée,
        /// 3 système, 4 privilégiée. Firefox normal refuse une extension non signée : la trouver
        /// installée veut dire qu'on a contourné cette règle.
        case nonSignéeParMozilla(état: Int)
        case nonVérifiée
        var alarme: Bool {
            switch self { case .imitation, .horsBoutique, .nonSignéeParMozilla: true; default: false }
        }
    }
    var id: String { "\(navigateur).\(profil).\(identifiant)" }
    let navigateur: String
    let profil: String
    let identifiant: String
    let nom: String
    let version: String
    let emplacement: Int?
    let empreinte: Bool
    let verdict: Verdict
    /// Firefox seulement, lus dans extensions.json pour MESURER avant d'en faire un verdict :
    /// `signedState` (la signature de Mozilla) et l'adresse d'où l'extension a été téléchargée.
    var signatureFirefox: Int? = nil
    var sourceFirefox: String? = nil
    /// Chromium (Brave, Chrome, Edge…) partage les identifiants de la boutique Chrome ; Firefox a
    /// les siens. Les deux familles ne se comparent jamais entre elles.
    var famille: String { navigateur == "Firefox" ? "firefox" : "chromium" }
    /// La clé que garde « Je la reconnais » : la famille, le nom et l'identifiant.
    var cléDeReconnaissance: String { "extension.\(famille).\(nom.lowercased())|\(identifiant)" }
    /// Change avec le verdict : une alerte vue ne cache pas la suivante.
    var cléDAlerte: String { "extension.\(id).\(version).\(verdict.alarme ? "alarme" : "ok")" }
}

/// LES IDENTIFIANTS OFFICIELS, VÉRIFIÉS UN À UN SUR LA BOUTIQUE CHROME le 13 novembre 2026 (pages
/// chromewebstore.google.com de chaque extension ; Trust Wallet par chromeboard.com). Un nom absent
/// d'ici n'est jamais déclaré imitation : il est montré « pas vérifié par Vigyl ». La clé est cherchée
/// dans le nom affiché, en minuscules.
nonisolated enum ExtensionsOfficielles {
    static let chromium: [(clé: String, identifiant: String)] = [
        ("metamask", "nkbihfbeogaeaoehlefnkodbefgpgknn"),
        ("metamask", "ejbalbakoplchlghecdalmeeeajnimhm"),
        ("metamask", "ljfoeinjpaedjfecbmggjgodbgkmjkjk"),
        ("phantom", "bfnaelmomeimhlpmgjnjophhpkkoljpa"),
        ("coinbase wallet", "hnfanknocfeofbddgcijnmhnfnkdnaad"),
        ("rabby", "acmacodkjbdgmoleebolmdjonilkdbch"),
        ("trust wallet", "egjidjbpglichdcondbcbdnbeeppgdph"),
        ("casper wallet", "abkahkcbhngaebpcgfmhkoioedceoigp"),
        ("petra", "ejjladinnckdgjemekebdpeokbikhfci"),
        ("martian", "efbglgofoippbgcjepnhiblaibcnclgk"),
        ("pontem", "phkbamefinggmakgklpkljjmgibohnba"),
        ("clv wallet", "nhnkbkgjikgcigadomkphalanndcapjk"),
    ]

    /// LES IDENTIFIANTS OFFICIELS DE FIREFOX, vérifiés un à un le 13 novembre 2026 par l'interface
    /// publique de la boutique de Mozilla (addons.mozilla.org/api/v5/addons/addon/<identifiant>/) :
    /// MetaMask par MetaMask (323 897 utilisateurs par jour), Phantom par Phantom (84 184), Ronin
    /// Wallet par Sky Mavis (12 654), Casper Wallet par MAKE Technology LLC (190). Sur la boutique de
    /// Mozilla un identifiant n'appartient qu'à une extension, et Firefox ne charge que des
    /// extensions signées par Mozilla : identifiant ET signature suffisent.
    /// Pas ajouté : BNB Chain Wallet {0a395005-…}, que la boutique de Mozilla ne sert plus ce jour là.
    static let firefox: [(clé: String, identifiant: String)] = [
        ("metamask", "webextension@metamask.io"),
        ("metamask", "webextension-flask@metamask.io"),   // Flask, lu le 27 décembre 2026 sur la même interface
        ("phantom", "{7c42eea1-b3e4-4be4-a56f-82a5852b12dc}"),
        ("ronin", "ronin-wallet@axieinfinity.com"),
        ("casper wallet", "{572bed9e-4473-4f4f-b45e-7f7fe94c321f}"),
    ]

    /// Les noms qui sont aussi des mots : « PhantomBuster » n'est pas une imitation de Phantom.
    private static let nomsEntiers: Set<String> = ["phantom", "petra", "martian", "ronin"]

    /// Les identifiants officiels du portefeuille dont `nom` porte le nom. Vide : un nom que Vigyl ne connaît pas.
    private static func officiels(_ nom: String, _ liste: [(clé: String, identifiant: String)]) -> [String] {
        for t in [nom.lowercased(), LettresTrompeuses.redresse(nom)] {
            let mots = t.split { !$0.isLetter && !$0.isNumber }.map(String.init)
            let l = liste.filter { o in
                nomsEntiers.contains(o.clé) ? mots.contains(o.clé) || t.replacing(" ", with: "").contains(o.clé + "wallet") : t.contains(o.clé)
            }
            if !l.isEmpty { return l.map(\.identifiant) }
            if LettresTrompeuses.imiteMetaMask(t) { return liste.filter { $0.clé == "metamask" }.map(\.identifiant) }
        }
        return []
    }

    /// Firefox. `signature` : signedState lu dans extensions.json (nil s'il manque).
    static func verdictFirefox(nom: String, identifiant: String, signature: Int?,
                               reconnues: [String: String] = [:]) -> ExtensionDePortefeuille.Verdict {
        let n = nom.lowercased()
        // 0 absente, -1 inconnue, -2 cassée : pas signée par Mozilla, quel que soit l'identifiant.
        if let s = signature, s <= 0 { return .nonSignéeParMozilla(état: s) }
        let signée = signature != nil
        let vrais = officiels(nom, firefox)
        if let premier = vrais.first {
            if !vrais.contains(identifiant) { return .imitation(officiel: premier) }
            return signée ? .officielle : .sansEmpreinte
        }
        if firefox.contains(where: { $0.identifiant == identifiant }) { return signée ? .officielle : .sansEmpreinte }
        if let référence = reconnues["firefox.\(n)"] { return référence == identifiant ? .reconnue : .imitation(officiel: référence) }
        return .nonVérifiée
    }

    static func verdict(nom: String, identifiant: String, emplacement: Int?, empreinte: Bool,
                        reconnues: [String: String] = [:]) -> ExtensionDePortefeuille.Verdict {
        let n = nom.lowercased()
        // 4 chargée à la main, 8 ligne de commande : hors boutique, quel que soit l'identifiant
        // (le champ « key » d'un manifest permet de copier l'identifiant officiel).
        if let e = emplacement, e == 4 || e == 8 { return .horsBoutique(emplacement: e) }
        let vrais = officiels(nom, chromium)
        if let premier = vrais.first {
            if !vrais.contains(identifiant) { return .imitation(officiel: premier) }
            return empreinte ? .officielle : .sansEmpreinte
        }
        if chromium.contains(where: { $0.identifiant == identifiant }) { return empreinte ? .officielle : .sansEmpreinte }
        if let référence = reconnues["chromium.\(n)"] { return référence == identifiant ? .reconnue : .imitation(officiel: référence) }
        return .nonVérifiée
    }
}

/// LES LETTRES QUI SE RESSEMBLENT. Vu le 27 décembre 2026 sur la boutique de Mozilla : « MetaMesk WaIIet by Web3 », avec
/// deux i majuscules à la place des l. Aucun mot de la liste ne le reconnaissait, donc la rubrique ne le montrait pas.
nonisolated enum LettresTrompeuses {
    private static let table: [Character: Character] = ["I": "l", "1": "l", "|": "l", "0": "o", "а": "a", "е": "e", "о": "o", "р": "p",
                                                        "с": "c", "х": "x", "і": "i", "у": "y", "к": "k", "т": "t", "м": "m",
                                                        "А": "a", "Е": "e", "О": "o", "Р": "p", "С": "c", "Х": "x", "К": "k", "Т": "t", "М": "m"]
    static func redresse(_ s: String) -> String { String(s.map { table[$0] ?? $0 }).lowercased() }

    /// Un mot de huit lettres à UNE lettre de « metamask ». Seulement celui là : c'est le plus imité, et aucun mot courant
    /// n'en est si proche.
    static func imiteMetaMask(_ t: String) -> Bool {
        let vrai = Array("metamask")
        return t.split { !$0.isLetter && !$0.isNumber }.contains { m in
            m.count == vrai.count && zip(m, vrai).filter { $0 != $1 }.count == 1
        }
    }
}

nonisolated struct ÉtatDuCoffre: Sendable, Equatable {
    let apps: [AppPortefeuille]
    let navigateurs: [AccèsNavigateur]
    let date: Date
    let duréeMs: Int
    /// Ce qui n'a pas pu être lu ou écrit dans les fichiers de Vigyl : dit à l'écran, jamais tu.
    let échecs: [String]
    /// LE FIL DE CHAQUE ÉLÉMENT GARDÉ : ce qui lui est arrivé, du plus récent au plus ancien.
    let événements: [String: [ÉvénementDuCoffre]]
}

nonisolated struct ÉvénementDuCoffre: Codable, Sendable, Identifiable, Equatable {
    enum Genre: String, Codable, Sendable { case gardé, libéré, miseÀJour, équipeChangée, signatureDouteuse, disparue }
    var id: UUID = UUID()
    let date: Date
    let genre: Genre
    let texte: String
    var inhabituel: Bool { genre == .équipeChangée || genre == .signatureDouteuse || genre == .disparue }
}

actor GardeCrypto {
    /// Mots qui désignent un portefeuille dans le nom ou l'identifiant d'une application ou d'une
    /// extension. Liste de départ, reprise du banc M20 : un portefeuille absent ici n'est pas vu.
    ///
    /// DEUX LISTES (audit du 27 décembre 2026). Une app dont le nom contient un de ces mots et qui n'est pas signée
    /// perd son réseau (D106) : « argent », « atomic » et « okx » étaient cherchés n'importe où dans le nom, donc une
    /// app française « Mon argent » faite par un ami aurait été coupée. Un nom de marque inventé se cherche partout ;
    /// un mot du dictionnaire doit être un mot entier ; « argent » et « atomic » n'y sont plus, leurs vraies apps
    /// s'appellent « Argent X » et « Atomic Wallet », vues par « argent x » et par « wallet ».
    static let mots = ["wallet", "metamask", "rabby", "ledger live", "trezor", "keplr", "coinbase", "solflare",
                       "zerion", "tronlink", "electrum", "bitbox", "tangem", "argent x", "argentx", "braavos",
                       "xverse", "unisat"]
    static let motsEntiers: Set<String> = ["phantom", "ledger", "exodus", "backpack", "rainbow", "petra", "keystone",
                                           "sparrow", "wasabi", "okx"]

    static let identifiantsDeNavigateurs: Set<String> = [
        "com.brave.Browser", "com.google.Chrome", "org.mozilla.firefox", "company.thebrowser.Browser",
        "com.microsoft.edgemac", "com.operasoftware.Opera", "com.vivaldi.Vivaldi",
    ]

    static let équipesOfficielles: [(noms: Set<String>, identifiants: Set<String>, équipe: String)] = [
        (["ledger wallet", "ledger live"], [], "X6LFS5BQKN"),
        ([], ["com.brave.Browser"], "KL8N8XSYF4"),
        ([], ["com.google.Chrome"], "EQHXZ8M8AV"),
        ([], ["org.mozilla.firefox"], "43AQ936H96"),
    ]

    static func équipeOfficielle(nom: String, identifiant: String) -> String? {
        let n = nom.lowercased().replacingOccurrences(of: ".app", with: "")
        return équipesOfficielles.first { $0.noms.contains(n) || $0.identifiants.contains(identifiant) }?.équipe
    }

    /// Des portefeuilles qui n'existent que dans un navigateur, et des mots de tous les jours : une app qui s'appelle
    /// « Rainbow Six » n'en est pas un. Cherchés dans les extensions seulement.
    static let motsDExtension: Set<String> = ["rainbow", "petra", "backpack", "keystone"]

    static func estUnPortefeuille(_ texte: String, application: Bool = false) -> Bool {
        // Lu deux fois : tel quel, puis avec ses lettres trompeuses redressées.
        [texte.lowercased(), LettresTrompeuses.redresse(texte)].contains { t in
            mots.contains { t.contains($0) }
                || !(application ? motsEntiers.subtracting(motsDExtension) : motsEntiers).isDisjoint(with: t.split { !$0.isLetter && !$0.isNumber }.map(String.init))
                || LettresTrompeuses.imiteMetaMask(t)
        }
    }

    private let fichier: URL
    /// La première équipe vue pour chaque application, par chemin. Écrite sur le disque : une
    /// équipe qui change pendant que Vigyl est éteint doit se voir au lancement suivant.
    private var premières: [String: Première] = [:]
    nonisolated struct Première: Codable, Sendable { let équipe: String; let date: Date }
    /// Un fichier illisible n'est JAMAIS réécrit : on perdrait les premières vues qu'il porte.
    private var lectureÉchouée: String?
    private var échecÉcriture: String?

    nonisolated struct Gardé: Codable, Sendable {
        var depuis: Date
        var version: String?
        var équipe: String?
        var événements: [ÉvénementDuCoffre]
    }
    private var gardés: [String: Gardé] = [:]
    private let fichierCoffre: URL
    private var lectureCoffreÉchouée: String?
    /// 100 événements par élément : des années de mises à jour, sans que le fichier gonfle.
    static let événementsGardés = 100

    init(dossier: URL) {
        fichier = dossier.appendingPathComponent("premieres-signatures.json")
        fichierCoffre = dossier.appendingPathComponent("coffre.json")
        if FileManager.default.fileExists(atPath: fichierCoffre.path) {
            do {
                let déc = JSONDecoder(); déc.dateDecodingStrategy = .iso8601
                gardés = try déc.decode([String: Gardé].self, from: Data(contentsOf: fichierCoffre))
            } catch {
                lectureCoffreÉchouée = String(localized: "coffre illisible, le fichier n'est pas réécrit : \(error.localizedDescription)", comment: "Échec de la section Crypto")
            }
        }
        guard FileManager.default.fileExists(atPath: fichier.path) else { return }
        do {
            let déc = JSONDecoder(); déc.dateDecodingStrategy = .iso8601
            premières = try déc.decode([String: Première].self, from: Data(contentsOf: fichier))
        } catch {
            lectureÉchouée = String(localized: "premières signatures illisibles, le fichier n'est pas réécrit : \(error.localizedDescription)", comment: "Échec de la section Crypto")
        }
    }

    func relis(applications: [ApplicationVue], maintenant: Date, reconnues: [String: String] = [:]) async -> ÉtatDuCoffre {
        let début = ContinuousClock.now
        var apps: [AppPortefeuille] = []
        var changé = false
        var coffreChangé = false
        for a in applications where Self.estUnPortefeuille(a.nom, application: true) || Self.estUnPortefeuille(a.identifiant, application: true)
            || Self.identifiantsDeNavigateurs.contains(a.identifiant) {
            guard !a.dansLaCorbeille else { continue }
            let (équipe, adHoc, erreur, identité) = await Self.signature(a.chemin)
            let état: AppPortefeuille.État
            if let erreur { état = .illisible(erreur) }
            else if adHoc { état = .adHoc }
            else if let équipe, let attendue = Self.équipeOfficielle(nom: a.nom, identifiant: a.identifiant), équipe != attendue {
                // Jamais retenue comme première équipe : elle reste signalée à chaque lecture.
                état = .pasLÉquipeOfficielle(attendue: attendue)
            }
            else if let équipe {
                if let p = premières[a.chemin] {
                    état = p.équipe == équipe ? .connue(depuis: p.date) : .équipeChangée(avant: p.équipe)
                } else {
                    premières[a.chemin] = Première(équipe: équipe, date: maintenant); changé = true
                    état = .nouvelle
                }
            } else { état = .nonSignée }
            var app = AppPortefeuille(nom: a.nom, chemin: a.chemin, identifiant: a.identifiant,
                                      version: a.version, équipe: équipe, état: état)
            app.identitéDeSignature = identité
            app.navigateur = Self.identifiantsDeNavigateurs.contains(a.identifiant)
            if var g = gardés[a.chemin] {
                app.gardéeDepuis = g.depuis
                if let v = g.version, v != a.version {
                    note(&g, .miseÀJour, maintenant, String(localized: "Mise à jour \(v) → \(a.version), signée par \(équipe ?? "aucune équipe").", comment: "Crypto, événement"))
                }
                // Une alerte est notée une fois par état : à l'équipe qui change, ou si le dernier
                // événement n'est pas déjà cette alerte.
                let dernier = g.événements.first?.genre
                if app.alerte, g.équipe != équipe || (dernier != .signatureDouteuse && dernier != .équipeChangée) {
                    note(&g, app.état.estÉquipeChangée ? .équipeChangée : .signatureDouteuse, maintenant, app.résumé)
                }
                g.version = a.version; g.équipe = équipe
                if gardés[a.chemin]?.version != g.version || gardés[a.chemin]?.événements.count != g.événements.count {
                    gardés[a.chemin] = g; coffreChangé = true
                }
            }
            apps.append(app)
        }
        // Un élément gardé qui n'est plus sur le disque : marqué, une seule fois.
        for (chemin, g) in gardés where !apps.contains(where: { $0.chemin == chemin }) && g.événements.first?.genre != .disparue {
            var g2 = g
            note(&g2, .disparue, maintenant, String(localized: "N'est plus à son emplacement : supprimée, déplacée ou remplacée.", comment: "Crypto, événement"))
            gardés[chemin] = g2; coffreChangé = true
        }
        if coffreChangé { écrisLeCoffre() }
        if changé, lectureÉchouée == nil { écrisLesPremières() }
        let navigateurs = Self.navigateurs(reconnues: reconnues)
        let ms = Int((ContinuousClock.now - début) / .milliseconds(1))
        return ÉtatDuCoffre(apps: apps.sorted { $0.nom.localizedCaseInsensitiveCompare($1.nom) == .orderedAscending },
                            navigateurs: navigateurs, date: maintenant, duréeMs: ms,
                            échecs: [lectureÉchouée, échecÉcriture, lectureCoffreÉchouée].compactMap { $0 },
                            événements: gardés.mapValues(\.événements))
    }

    // MARK: Garder, ne plus garder

    func garde(_ app: AppPortefeuille, maintenant: Date) {
        var g = Gardé(depuis: maintenant, version: app.version, équipe: app.équipe, événements: [])
        note(&g, .gardé, maintenant, String(localized: "Mise sous garde par toi. Version \(app.version), équipe \(app.équipe ?? "aucune").", comment: "Crypto, événement"))
        gardés[app.chemin] = g
        écrisLeCoffre()
    }

    func libère(_ chemin: String) {
        gardés[chemin] = nil
        écrisLeCoffre()
    }

    private func note(_ g: inout Gardé, _ genre: ÉvénementDuCoffre.Genre, _ date: Date, _ texte: String) {
        g.événements.insert(ÉvénementDuCoffre(date: date, genre: genre, texte: texte), at: 0)
        if g.événements.count > Self.événementsGardés { g.événements.removeLast(g.événements.count - Self.événementsGardés) }
    }

    private func écrisLeCoffre() {
        guard lectureCoffreÉchouée == nil else { return }
        let enc = JSONEncoder(); enc.dateEncodingStrategy = .iso8601; enc.outputFormatting = [.sortedKeys, .prettyPrinted]
        do {
            try FileManager.default.createDirectory(at: fichierCoffre.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Coffre.remplacer(try enc.encode(gardés), à: fichierCoffre)
            échecÉcriture = nil
        } catch {
            échecÉcriture = String(localized: "coffre non écrit : \(error.localizedDescription)", comment: "Échec de la section Crypto")
        }
    }

    private func écrisLesPremières() {
        let enc = JSONEncoder(); enc.dateEncodingStrategy = .iso8601; enc.outputFormatting = [.sortedKeys]
        do {
            try FileManager.default.createDirectory(at: fichier.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Coffre.remplacer(try enc.encode(premières), à: fichier)
            échecÉcriture = nil
        } catch {
            échecÉcriture = String(localized: "premières signatures non écrites : \(error.localizedDescription)", comment: "Échec de la section Crypto")
        }
    }

    /// L'équipe signataire, par codesign. 15 s au plus : une application ordinaire répond en
    /// quelques dizaines de millisecondes (mesuré par le capteur 8, 3 signatures en 589 ms).
    static func signature(_ chemin: String) async -> (équipe: String?, adHoc: Bool, erreur: String?, identité: String?) {
        do {
            let r = try await Commande.lance("/usr/bin/codesign", ["-dv", "--verbose=2", chemin], délaiMaximal: 15)
            let lignes = r.sortie.split(separator: "\n").map(String.init)
            if r.code != 0 {
                return lignes.contains { $0.contains("not signed") } ? (nil, false, nil, nil) : (nil, false, r.sortieNettoyée, nil)
            }
            let identité = lignes.first { $0.hasPrefix("Identifier=") }.map { String($0.dropFirst("Identifier=".count)) }
            let adHoc = lignes.contains { $0.contains("Signature=adhoc") || $0.contains("flags=0x2(adhoc)") }
            let équipe = lignes.first { $0.hasPrefix("TeamIdentifier=") }
                .map { String($0.dropFirst("TeamIdentifier=".count)) }
                .flatMap { $0 == "not set" ? nil : $0 }
            return (équipe, adHoc, nil, identité)
        } catch {
            return (nil, false, String(describing: error), nil)
        }
    }

    // MARK: Les navigateurs

    static let chromium: [(String, String)] = [("Brave", "BraveSoftware/Brave-Browser"), ("Chrome", "Google/Chrome"),
                                               ("Arc", "Arc/User Data"), ("Edge", "Microsoft Edge"),
                                               ("Opera", "com.operasoftware.Opera"), ("Vivaldi", "Vivaldi")]

    static func navigateurs(reconnues: [String: String] = [:]) -> [AccèsNavigateur] {
        let base = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support")
        var r: [AccèsNavigateur] = []
        for (nom, chemin) in chromium {
            let racine = base.appendingPathComponent(chemin)
            switch liste(racine) {
            case .failure(let e): r.append(AccèsNavigateur(navigateur: nom, lecture: e))
            case .success(let profils):
                var trouvées: [ExtensionDePortefeuille] = []
                for p in profils where p == "Default" || p.hasPrefix("Profile ") {
                    trouvées += extensionsChromium(profil: racine.appendingPathComponent(p), navigateur: nom, nomDuProfil: p, reconnues: reconnues)
                }
                r.append(AccèsNavigateur(navigateur: nom, lecture: .lu, extensions: trouvées))
            }
        }
        let ff = base.appendingPathComponent("Firefox/Profiles")
        switch liste(ff) {
        case .failure(let e): r.append(AccèsNavigateur(navigateur: "Firefox", lecture: e))
        case .success(let profils):
            var trouvées: [ExtensionDePortefeuille] = []
            for p in profils {
                guard let d = try? Data(contentsOf: ff.appendingPathComponent(p).appendingPathComponent("extensions.json")),
                      let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
                      let modules = o["addons"] as? [[String: Any]] else { continue }
                for m in modules where (m["type"] as? String) == "extension" && (m["location"] as? String) == "app-profile" {
                    let n = ((m["defaultLocale"] as? [String: Any])?["name"] as? String) ?? ""
                    // Firefox : verdict par l'identifiant de la boutique de Mozilla et sa signature.
                    if estUnPortefeuille(n) {
                        let id = (m["id"] as? String) ?? "?"
                        let signature = m["signedState"] as? Int
                        var e = ExtensionDePortefeuille(navigateur: "Firefox", profil: p, identifiant: id,
                                                        nom: n, version: (m["version"] as? String) ?? "?",
                                                        emplacement: nil, empreinte: signature.map { $0 > 0 } ?? false,
                                                        verdict: ExtensionsOfficielles.verdictFirefox(nom: n, identifiant: id, signature: signature, reconnues: reconnues))
                        e.signatureFirefox = signature
                        e.sourceFirefox = (m["sourceURI"] as? String).flatMap { URL(string: $0)?.host() }
                        trouvées.append(e)
                    }
                }
            }
            r.append(AccèsNavigateur(navigateur: "Firefox", lecture: .lu, extensions: trouvées))
        }
        // Un navigateur absent n'a rien à dire : on ne garde que ceux qui existent ou qui refusent.
        return r.filter { $0.lecture != .absent }
    }

    /// Un refus n'est jamais un dossier vide (doctrine).
    static func liste(_ u: URL) -> Result<[String], AccèsNavigateur.Lecture> {
        do { return .success(try FileManager.default.contentsOfDirectory(atPath: u.path).sorted()) }
        catch let e as NSError {
            if e.domain == NSCocoaErrorDomain && e.code == NSFileReadNoSuchFileError { return .failure(.absent) }
            let posix = (e.userInfo[NSUnderlyingErrorKey] as? NSError)?.code
            if e.code == NSFileReadNoSuchFileError || posix == Int(ENOENT) { return .failure(.absent) }
            return .failure(.refusé(e.localizedDescription))
        }
    }

    /// Les réglages des extensions d'un profil : « Secure Preferences » (protégé par une empreinte
    /// HMAC depuis 2014) puis « Preferences », fusionnés, par identifiant.
    static func réglagesDesExtensions(_ profil: URL) -> [String: [String: Any]] {
        var r: [String: [String: Any]] = [:]
        for fichier in ["Preferences", "Secure Preferences"] {
            guard let d = try? Data(contentsOf: profil.appendingPathComponent(fichier)),
                  let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
                  let ext = o["extensions"] as? [String: Any],
                  let réglages = ext["settings"] as? [String: Any] else { continue }
            for (id, v) in réglages { if let v = v as? [String: Any] { r[id] = v } }
        }
        return r
    }

    /// Le nom affiché d'un manifest, « __MSG_appName__ » résolu dans _locales.
    static func nomAffiché(_ m: [String: Any], dossier: URL?) -> String {
        var nom = (m["name"] as? String) ?? ""
        if nom.hasPrefix("__MSG_"), nom.hasSuffix("__"), let dossier {
            let clé = String(nom.dropFirst(6).dropLast(2)).lowercased()
            let langue = (m["default_locale"] as? String) ?? "en"
            if let dm = try? Data(contentsOf: dossier.appendingPathComponent("_locales/\(langue)/messages.json")),
               let msgs = try? JSONSerialization.jsonObject(with: dm) as? [String: Any],
               let entrée = msgs.first(where: { $0.key.lowercased() == clé })?.value as? [String: Any],
               let texte = entrée["message"] as? String {
                nom = texte
            }
        }
        return nom
    }

    /// LES EXTENSIONS DE PORTEFEUILLE D'UN PROFIL CHROMIUM, vérifiées. Elles se trouvent par le
    /// dossier « Extensions » (celles de la boutique) ET par les réglages (une extension chargée à
    /// la main vit ailleurs sur le disque : son chemin absolu est dans `path`).
    static func extensionsChromium(profil: URL, navigateur: String, nomDuProfil: String,
                                   reconnues: [String: String] = [:]) -> [ExtensionDePortefeuille] {
        let dossier = profil.appendingPathComponent("Extensions")
        let réglages = réglagesDesExtensions(profil)
        var idents = Set(réglages.keys)
        if case .success(let l) = liste(dossier) { idents.formUnion(l) }
        var r: [ExtensionDePortefeuille] = []
        for id in idents.sorted() {
            let réglage = réglages[id] ?? [:]
            let emplacement = réglage["location"] as? Int
            // Le dossier de la version installée : sous Extensions/<id>/ pour la boutique, ou le
            // chemin absolu des réglages pour une extension chargée à la main.
            var rép: URL?
            if case .success(let versions) = liste(dossier.appendingPathComponent(id)), let v = versions.last {
                rép = dossier.appendingPathComponent(id).appendingPathComponent(v)
            } else if let chemin = réglage["path"] as? String, chemin.hasPrefix("/") {
                rép = URL(fileURLWithPath: chemin)
            }
            var manifest: [String: Any] = (réglage["manifest"] as? [String: Any]) ?? [:]
            if let rép, let d = try? Data(contentsOf: rép.appendingPathComponent("manifest.json")),
               let m = try? JSONSerialization.jsonObject(with: d) as? [String: Any] { manifest = m }
            let nom = nomAffiché(manifest, dossier: rép)
            let officiel = ExtensionsOfficielles.chromium.contains { $0.identifiant == id }
            guard officiel || estUnPortefeuille(nom) || estUnPortefeuille(id) else { continue }
            let empreinte = rép.map { FileManager.default.fileExists(atPath: $0.appendingPathComponent("_metadata/verified_contents.json").path) } ?? false
            r.append(ExtensionDePortefeuille(navigateur: navigateur, profil: nomDuProfil, identifiant: id,
                                             nom: nom.isEmpty ? id : nom, version: (manifest["version"] as? String) ?? "?",
                                             emplacement: emplacement, empreinte: empreinte,
                                             verdict: ExtensionsOfficielles.verdict(nom: nom, identifiant: id,
                                                                                   emplacement: emplacement, empreinte: empreinte,
                                                                                   reconnues: reconnues)))
        }
        return r
    }
}
