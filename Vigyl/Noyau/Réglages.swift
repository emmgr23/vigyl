//  Réglages.swift
//  Vigyl

import Foundation

nonisolated enum ModeLectureDétaillée: String, Codable, Sendable, CaseIterable, Identifiable {
    case désactivé      // launchctl seul, aucune boîte
    case auLancement    // une boîte par ouverture de Vigyl, puis la lecture reste affichée
    case àLaDemande     // une boîte par clic sur le bouton de Shield

    var id: String { rawValue }

    var titre: String {
        switch self {
        case .désactivé: String(localized: "Désactivée", comment: "Texte affiché")
        case .auLancement: String(localized: "Au lancement de Vigyl", comment: "Texte affiché")
        case .àLaDemande: String(localized: "À la demande", comment: "Texte affiché")
        }
    }

    var explication: String {
        switch self {
        case .désactivé: String(localized: "Le capteur Démarrage lit les services de ta session par launchctl. Aucune boîte, jamais. Il ne voit pas la disposition « autorisé / désactivé » des éléments d'ouverture ni les éléments pas encore chargés.", comment: "Texte affiché")
        case .auLancement: String(localized: "Une autorisation d'administrateur à chaque ouverture de Vigyl, demandée par macOS pour l'outil sfltool. La lecture détaillée reste affichée jusqu'au prochain lancement.", comment: "Texte affiché")
        case .àLaDemande: String(localized: "Un bouton dans Sécurité, Démarrage. Une autorisation d'administrateur par clic.", comment: "Texte affiché")
        }
    }
}

/// LES SEPT NOTIFICATIONS QUE VIGYL SAIT ENVOYER, NOMMÉES UNE PAR UNE.
///
/// UNE NOTIFICATION ÉTEINTE NE FAIT PERDRE AUCUN FAIT, et c'est la règle qui tient tout le reste.
/// Le journal chaîné reçoit sa ligne, la rubrique affiche l'élément, le compteur compte. Seule
/// l'INTERRUPTION est supprimée, c'est à dire le passage du niveau 3 au niveau 1 de D17 pour ce
/// genre là. Sans cette règle, un réglage d'affichage deviendrait un trou dans la mesure.
nonisolated enum GenreNotification: String, Codable, Sendable, CaseIterable, Identifiable {
    case pressePapiers = "presse-papiers"
    case arrivée
    case surfaceDExécution = "surface"
    case persistance
    case premièreParole = "première-parole"
    case règleDApple = "règle-apple"
    case identitéPartagée = "identité-partagée"
    case intrusion
    case baseAntivirus = "base-antivirus"
    case crypto
    case placeDuDisque = "place-du-disque"
    case retour

    var id: String { rawValue }

    /// LE SON EST POUR LE DANGER. Audit du 29 décembre 2026 : 11 genres sur 12 sonnaient au départ, même un simple téléchargement.
    /// Un choix déjà fait dans Réglages n'est pas touché.
    var niveauDeDépart: NiveauNotification {
        switch self {
        case .pressePapiers, .règleDApple, .baseAntivirus, .crypto, .intrusion: .avecSon
        case .arrivée, .surfaceDExécution, .persistance, .premièreParole, .identitéPartagée, .placeDuDisque, .retour: .silencieuse
        }
    }

    var titre: String {
        switch self {
        case .pressePapiers: String(localized: "Commande copiée", comment: "Texte affiché")
        case .arrivée: String(localized: "Quelque chose est entré", comment: "Texte affiché")
        case .surfaceDExécution: String(localized: "Un fichier qui se lance tout seul a changé", comment: "Texte affiché")
        case .persistance: String(localized: "Quelque chose démarre tout seul", comment: "Texte affiché")
        case .premièreParole: String(localized: "Une app parle à internet pour la première fois", comment: "Texte affiché")
        case .règleDApple: String(localized: "Les règles d'Apple reconnaissent un fichier", comment: "Texte affiché")
        case .identitéPartagée: String(localized: "Deux apps portent la même identité", comment: "Texte affiché")
        case .intrusion: String(localized: "Accès à distance ou compte nouveau", comment: "Texte affiché")
        case .baseAntivirus: String(localized: "Une base antivirus reconnaît un téléchargement", comment: "Texte affiché")
        case .crypto: String(localized: "Un portefeuille n'a plus la signature attendue", comment: "Texte affiché")
        case .placeDuDisque: String(localized: "Beaucoup de place perdue en un jour", comment: "Texte affiché")
        case .retour: String(localized: "Une réponse à ce que tu as écrit", comment: "Genre de notification")
        }
    }

    var explication: String {
        switch self {
        case .pressePapiers: String(localized: "Tu as copié un texte qui ressemble à une commande de terminal. Vigyl y cherche des motifs, en mémoire, et n'écrit jamais ce que tu copies.", comment: "Texte affiché")
        case .arrivée: String(localized: "Un fichier est arrivé sur ton Mac par le réseau : téléchargement, image disque, paquet d'installation.", comment: "Texte affiché")
        case .surfaceDExécution: String(localized: "Un fichier que ton Mac exécute tout seul a changé, sans que tu l'aies touché.", comment: "Texte affiché")
        case .persistance: String(localized: "Quelque chose s'est inscrit pour se relancer sans toi, ou a changé. C'est dans Sécurité, Démarrage.", comment: "Texte affiché")
        case .premièreParole: String(localized: "Une application qui n'avait jamais parlé sur ce Mac vient de parler. C'est le capteur Réseau.", comment: "Texte affiché")
        case .règleDApple: String(localized: "Une des règles d'Apple installées sur ta machine a reconnu un fichier.", comment: "Texte affiché")
        case .identitéPartagée: String(localized: "Deux paquets portent le même identifiant, et macOS accroche tes autorisations à cet identifiant.", comment: "Texte affiché")
        case .intrusion: String(localized: "Quelqu'un a ouvert une session depuis une autre machine, s'est connecté à une porte à distance, ou un compte ou un administrateur est apparu.", comment: "Texte affiché")
        case .baseAntivirus: String(localized: "Un des antivirus branchés dans Analyse virus reconnaît un fichier que tu viens de télécharger. Avec le son, une alarme sonne en plus.", comment: "Texte affiché")
        case .crypto: String(localized: "Une application de portefeuille a changé d'équipe signataire, ou n'est plus signée par un éditeur : c'est la trace d'une copie remplacée. C'est la rubrique Garde crypto.", comment: "Texte affiché")
        case .placeDuDisque: String(localized: "Ton disque a perdu plus de place en 24 heures que la limite choisie dans Ménage, sous « Historique du disque ». Une fois par jour au plus.", comment: "Texte affiché")
        case .retour: String(localized: "Le développeur de Vigyl a répondu à ton signalement, ou ton idée a avancé.", comment: "Explication d'un genre de notification")
        }
    }

    /// Le capteur d'où elle vient, pour la ranger à l'écran comme dans le journal.
    var capteur: CapteurID {
        switch self {
        case .pressePapiers: .intention
        case .arrivée: .arrivées
        case .surfaceDExécution: .surfaceExécution
        case .persistance: .persistance
        case .premièreParole: .réseau
        case .règleDApple: .analyse
        case .identitéPartagée: .applications
        case .intrusion: .intrusion
        case .baseAntivirus: .arrivées
        case .crypto: .applications
        case .placeDuDisque, .retour: .arrivées
        }
    }
}

nonisolated enum NiveauNotification: String, Codable, Sendable, CaseIterable, Identifiable {
    case éteinte        // rien à l'écran ; le journal et la rubrique gardent tout
    case silencieuse    // la notification apparaît, sans un bruit
    case avecSon        // la notification apparaît et sonne

    var id: String { rawValue }

    var titre: String {
        switch self {
        case .éteinte: String(localized: "Éteinte", comment: "Texte affiché")
        case .silencieuse: String(localized: "Silencieuse", comment: "Texte affiché")
        case .avecSon: String(localized: "Avec son", comment: "Texte affiché")
        }
    }

    var symbole: String {
        switch self {
        case .éteinte: "bell.slash"
        case .silencieuse: "bell"
        case .avecSon: "bell.badge"
        }
    }
}

/// LES QUATRE MODES DE L'ASSISTANT (D72).
///
/// UN MODE N'EST PAS UN ADJECTIF, C'EST QUATRE NOMBRES. « Économie » ne veut rien dire tant qu'on
/// n'a pas écrit qui déclenche, sur quoi, à quel rythme, et sous quel plafond. Les quatre nombres
/// sont ci dessous, chacun avec sa raison.
nonisolated enum ModeAssistant: String, Codable, Sendable, CaseIterable, Identifiable {
    case manuel, économe, attentif, surveillance

    var id: String { rawValue }

    var titre: String {
        switch self {
        case .manuel: String(localized: "Manuel", comment: "Texte affiché")
        case .économe: String(localized: "Économe", comment: "Texte affiché")
        case .attentif: String(localized: "Attentif", comment: "Texte affiché")
        case .surveillance: String(localized: "Surveillance", comment: "Texte affiché")
        }
    }

    /// La phrase qui remplace l'adjectif. C'est elle qui s'affiche sous le nom, parce qu'un réglage
    /// se lit comme une phrase, jamais comme un mot dont il faut deviner le sens.
    var phrase: String {
        switch self {
        case .manuel: String(localized: "Ne regarde que si je le demande.", comment: "Texte affiché")
        case .économe: String(localized: "Préviens-moi pour ce qui n'a jamais été vu et qui a des droits.", comment: "Texte affiché")
        case .attentif: String(localized: "Préviens-moi pour tout ce qui est nouveau.", comment: "Texte affiché")
        case .surveillance: String(localized: "Regarde tout, tout le temps.", comment: "Texte affiché")
        }
    }

    /// Secondes entre deux passes automatiques, `nil` quand il n'y en a aucune. Une passe est
    /// GROUPÉE : un seul appel porte tous les faits nouveaux depuis la précédente, donc douze
    /// nouveautés coûtent une requête et non douze. Une passe sans rien de neuf ne part pas.
    /// 7200 = 2 h, 1800 = 30 min, 300 = 5 min.
    var intervalleDePasse: TimeInterval? {
        switch self {
        case .manuel: nil
        case .économe: 7200
        case .attentif: 1800
        case .surveillance: 300
        }
    }

    var appelsAutomatiquesMaximum: Int {
        guard let i = intervalleDePasse else { return 0 }
        return Int(86400 / i)
    }

    var glosesParHeure: Int {
        switch self {
        case .manuel: 0
        case .économe: 1
        case .attentif: 2
        case .surveillance: 3
        }
    }

    /// « Pas reconnu » n'est PAS compté ici : c'est un veto absolu, dans tous les modes, y compris
    /// Surveillance. Un élément marqué « C'est moi » ne repasse plus jamais la porte.
    ///
    /// 3 en Économe, 2 en Attentif, 1 en Surveillance : le mode ne change pas la nature de la
    /// porte, il en change la hauteur. Manuel rend un seuil inatteignable plutôt qu'un cas
    /// particulier : aucun fait ne franchit jamais la porte tout seul dans ce mode.
    var critèresExigés: Int {
        switch self {
        case .manuel: 99
        case .économe: 3
        case .attentif: 2
        case .surveillance: 1
        }
    }

    var symbole: String {
        switch self {
        case .manuel: "hand.raised"
        case .économe: "leaf"
        case .attentif: "eye"
        case .surveillance: "eye.trianglebadge.exclamationmark"
        }
    }
}

nonisolated struct Réglages: Codable, Sendable, Equatable {
    var lectureDétaillée: ModeLectureDétaillée = .désactivé

    /// Le niveau de chaque genre de notification, par identifiant de genre. Une table et non sept
    /// champs : un genre ajouté demain n'oblige pas à migrer le fichier, il prend le défaut.
    var notifications: [String: NiveauNotification] = [:]

    /// LES BINAIRES D'APPLE SONNENT ILS À LEUR PREMIÈRE PAROLE. Non par défaut, et le défaut vient
    /// d'une mesure, pas d'un goût.
    ///
    ///     12:40:48  airportd                    13:47:28  ciphermld
    ///     12:54:13  homed                       13:47:28  cloudphotod
    ///     13:47:24  TestFlight                  13:47:32  CrashReporterSupportHelper
    ///     13:47:24  appstored                   13:48:59  WeatherAppIntents
    ///     13:47:26  keyboardservicesd
    ///
    /// LE FAIT RESTE MESURÉ dans les deux positions : ligne au journal chaîné, pastille « 1re fois »
    /// dans la rubrique, inscription au registre. C'est l'interruption seule qui se règle ici.
    var premièreParoleInclutApple: Bool = false

    /// LE MODE DE L'ASSISTANT (D72). `manuel` par défaut, et le défaut n'est pas un goût : tant
    /// qu'une journée réelle n'a pas mesuré ce que coûte une explication, dimensionner un mode
    /// automatique serait une hypothèse présentée comme un fait. Les trois autres modes s'ouvrent
    /// quand le compteur d'UsageIA aura rendu un chiffre.
    var modeAssistant: ModeAssistant = .manuel

    var gardeCrypto: Bool = true

    func niveau(de genre: GenreNotification) -> NiveauNotification {
        notifications[genre.rawValue] ?? genre.niveauDeDépart
    }

    // MARK: Une clé absente est un défaut, pas une erreur

    /// UN CHAMP AJOUTÉ NE DOIT PAS RENDRE ILLISIBLE UN FICHIER DÉJÀ ÉCRIT.
    ///
    ///     [réglages] ÉCHEC de lecture, défauts en mémoire, fichier laissé intact :
    ///     DecodingError.keyNotFound: Key 'notifications' not found in keyed decoding container.
    ///
    /// LE PIÈGE EST DANS SWIFT, ET IL EST CONTRE INTUITIF. Une valeur par défaut écrite dans la
    /// déclaration, `var notifications: [String: NiveauNotification] = [:]`, sert à l'initialiseur
    /// mémberwise et À LUI SEUL. Le décodeur synthétisé, lui, EXIGE la clé : un champ non optionnel
    /// absent du fichier fait jeter, valeur par défaut ou pas. Tout fichier de réglages écrit avant
    /// ce jour devenait donc illisible, et chaque champ ajouté à l'avenir aurait fait la même chose.
    ///
    /// ON DÉCODE DONC CHAMP PAR CHAMP, avec `decodeIfPresent`. Une clé absente prend son défaut et
    /// le fichier reste lisible ; un fichier vraiment abîmé jette toujours, et la règle 1 continue
    /// de s'appliquer. L'encodage reste synthétisé : il écrit tout, toujours.
    ///
    /// À TENIR À JOUR À CHAQUE CHAMP AJOUTÉ. C'est le prix de cette tolérance, et il est assumé :
    /// une ligne ici contre un fichier de réglages perdu à chaque version.
    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        lectureDétaillée = try c.decodeIfPresent(ModeLectureDétaillée.self, forKey: .lectureDétaillée) ?? .désactivé
        notifications = try c.decodeIfPresent([String: NiveauNotification].self, forKey: .notifications) ?? [:]
        premièreParoleInclutApple = try c.decodeIfPresent(Bool.self, forKey: .premièreParoleInclutApple) ?? false
        modeAssistant = try c.decodeIfPresent(ModeAssistant.self, forKey: .modeAssistant) ?? .manuel
        gardeCrypto = try c.decodeIfPresent(Bool.self, forKey: .gardeCrypto) ?? true
    }

    static let défaut = Réglages()

    /// Lit les réglages. Absent : les défauts, et rien n'est écrit. Illisible : on jette.
    static func lis(depuis url: URL) throws -> Réglages {
        guard FileManager.default.fileExists(atPath: url.path) else { return .défaut }
        do { return try JSONDecoder().decode(Réglages.self, from: Data(contentsOf: url)) }
        catch { throw ErreurJournal.lecture(chemin: url.lastPathComponent, détail: String(describing: error)) }
    }

    func écris(dans url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let e = JSONEncoder(); e.outputFormatting = [.prettyPrinted, .sortedKeys]
        try Coffre.remplacer(try e.encode(self), à: url)
    }
}
