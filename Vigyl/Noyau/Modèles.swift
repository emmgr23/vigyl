//  Modèles.swift
//  Vigyl
//
//  Les types valeur du projet. Tous `nonisolated` parce que le projet compile en
//  SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor : sans cela la conformance Codable
//  ne voyage pas vers JSONEncoder, vers les tests, ni vers l'extension par XPC.

import Foundation

/// Les cinq capteurs, plus Vigyl elle même pour ses battements et transitions.
/// La numérotation est celle du document d'architecture, unique et définitive.
nonisolated enum CapteurID: String, Codable, Sendable, CaseIterable, Identifiable {
    case intention = "1"            // presse-papiers, inactivité, lignée, fenêtres
    case surfaceExécution = "2"     // fichiers exécutés automatiquement par un outil
    case posture = "3"              // SIP, FileVault, Gatekeeper, pare feu, XProtect
    case persistance = "4"          // Shield
    case réseau = "5"               // Narc
    case arrivées = "6"             // ce qui entre : téléchargements, images disque, paquets
    case analyse = "7"              // les règles d'Apple passées sur ce qui peut s'exécuter
    case applications = "8"         // les identités de paquet partagées entre applications
    case intrusion = "9"            // sessions, portes à distance, comptes et administrateurs (M18)
    case vigyl = "0"                // battement, transitions d'état, intégrité

    var id: String { rawValue }

    /// LES MÊMES NOMS QUE LA BARRE DES RUBRIQUES (D92). Avant le 20 septembre 2026, l'accueil
    /// affichait une carte « Shield » à côté d'un carreau « Ce qui démarre tout seul », et une
    /// carte « Narc » à côté de « Ce qui parle à internet ». Deux noms pour une même chose, dans
    /// la même fenêtre, sur le même écran. Les noms de code restent dans le code, où ils servent.
    var nom: String {
        switch self {
        case .intention: String(localized: "Presse-papiers", comment: "Nom d'un capteur, sur sa carte d'accueil")
        case .surfaceExécution: String(localized: "Exécution auto", comment: "Nom d'un capteur, sur sa carte d'accueil")
        case .posture: String(localized: "Défenses", comment: "Nom d'un capteur, sur sa carte d'accueil")
        case .persistance: String(localized: "Démarrage", comment: "Nom d'un capteur, sur sa carte d'accueil")
        case .réseau: String(localized: "Réseau", comment: "Nom d'un capteur, sur sa carte d'accueil")
        case .arrivées: String(localized: "Fichiers entrés", comment: "Nom d'un capteur, sur sa carte d'accueil")
        case .analyse: String(localized: "Règles d'Apple", comment: "Nom d'un capteur, sur sa carte d'accueil")
        case .applications: String(localized: "Applications", comment: "Nom d'un capteur, sur sa carte d'accueil")
        case .intrusion: String(localized: "Accès à distance", comment: "Nom d'un capteur, sur sa carte d'accueil")
        case .vigyl: String(localized: "Vigyl", comment: "Nom d'un capteur, sur sa carte d'accueil")
        }
    }

    var sousTitre: String {
        switch self {
        case .intention: String(localized: "Ce que tu copies, inactivité, lignée", comment: "Ce qu'un capteur regarde, en une ligne sous son nom")
        case .surfaceExécution: String(localized: "Ce qu'un outil exécute sans te demander", comment: "Ce qu'un capteur regarde, en une ligne sous son nom")
        case .posture: String(localized: "L'état de tes défenses", comment: "Ce qu'un capteur regarde, en une ligne sous son nom")
        case .persistance: String(localized: "Ce qui se relance sans toi", comment: "Ce qu'un capteur regarde, en une ligne sous son nom")
        case .réseau: String(localized: "Ce qui sort de ton Mac", comment: "Ce qu'un capteur regarde, en une ligne sous son nom")
        case .arrivées: String(localized: "Ce qui entre dans ton Mac", comment: "Ce qu'un capteur regarde, en une ligne sous son nom")
        case .analyse: String(localized: "Les règles d'Apple sur ce qui peut s'exécuter", comment: "Ce qu'un capteur regarde, en une ligne sous son nom")
        case .applications: String(localized: "Qui porte quelle identité sur ton Mac", comment: "Ce qu'un capteur regarde, en une ligne sous son nom")
        case .intrusion: String(localized: "Qui est entré dans ton Mac, et par où", comment: "Ce qu'un capteur regarde, en une ligne sous son nom")
        case .vigyl: String(localized: "Battement et intégrité", comment: "Ce qu'un capteur regarde, en une ligne sous son nom")
        }
    }

    var symbole: String {
        switch self {
        case .intention: "hand.raised"
        case .surfaceExécution: "terminal"
        case .posture: "checkmark.shield"
        case .persistance: "power"
        case .réseau: "globe"
        case .arrivées: "arrow.down.circle"
        case .analyse: "doc.viewfinder"
        case .applications: "square.stack"
        case .intrusion: "person.badge.key"
        case .vigyl: "waveform.path.ecg"
        }
    }
}

/// Pourquoi un capteur ne voit pas. Chaque raison est nommée, aucune n'est « autre ».
nonisolated enum RaisonAveugle: Codable, Sendable, Equatable {
    case pasConstruit                       // le capteur n'existe pas encore dans cette version
    case privilègeInsuffisant(String)       // ce qu'il aurait fallu lire
    case commandeÉchouée(String, Int32)     // commande, code de retour
    case extensionAbsente                   // capteur 5 sans extension chargée
    case moteurAbsent(String)               // capteur 7 : le moteur de règles n'est pas là
    case réglageManquant(String)
    case erreur(String)

    var texte: String {
        switch self {
        case .pasConstruit: String(localized: "Pas encore construit", comment: "Texte affiché")
        case .privilègeInsuffisant(let quoi): String(localized: "Privilège insuffisant pour lire \(quoi)", comment: "Texte affiché")
        case .commandeÉchouée(let commande, let code): String(localized: "\(commande) a rendu le code \(code)", comment: "Texte affiché")
        case .extensionAbsente: String(localized: "Extension réseau absente", comment: "Texte affiché")
        case .moteurAbsent(let détail): String(localized: "Moteur de règles absent : \(détail)", comment: "Texte affiché")
        case .réglageManquant(let quoi): String(localized: "Réglage à accorder : \(quoi)", comment: "Texte affiché")
        case .erreur(let détail): détail
        }
    }
}

/// L'état d'un capteur. Trois cas, jamais deux.
/// `aveugle` existe pour qu'une absence de mesure ne puisse pas se peindre en vert (D5).
nonisolated enum ÉtatCapteur: Codable, Sendable, Equatable {
    case actif(dernierPassage: Date)
    case aveugle(raison: RaisonAveugle)
    case arrêté(depuis: Date)

}

/// Les trois niveaux de signalement. Un seul interrompt (D6, D17).
nonisolated enum Niveau: Int, Codable, Sendable, Comparable {
    case journal = 1        // écrit, consultable, n'interrompt jamais
    case indicateur = 2     // l'icône de la barre de menus change d'état
    case interruption = 3   // une notification, une fois, avec ses boutons

    static func < (a: Niveau, b: Niveau) -> Bool { a.rawValue < b.rawValue }

    var nom: String {
        switch self {
        case .journal: String(localized: "Journal", comment: "Texte affiché")
        case .indicateur: String(localized: "Indicateur", comment: "Texte affiché")
        case .interruption: String(localized: "Interruption", comment: "Texte affiché")
        }
    }
}

/// La chose observée, typée. Jamais du texte libre interprété.
nonisolated enum Sujet: Codable, Sendable, Equatable {
    case vigyl                              // battement, transition, intégrité
    case contrôle(nom: String)              // un contrôle de posture
    case fichier(chemin: String)
    case processus(pid: Int32, chemin: String)
    case application(identifiant: String)
    /// Un fichier passé aux bases antivirus (19 octobre 2026), par son empreinte : c'est elle que
    /// l'historique garde, et le chemin sert au Finder tant que le fichier existe.
    case vérificationAntivirus(empreinte: String, chemin: String)

    var clé: String {
        switch self {
        case .vigyl: "vigyl"
        case .contrôle(let n): "contrôle(nom: \(n.debugDescription))"
        case .fichier(let c): "fichier(chemin: \(c.debugDescription))"
        case .processus(let p, let c): "processus(pid: \(p), chemin: \(c.debugDescription))"
        case .application(let i): "application(identifiant: \(i.debugDescription))"
        case .vérificationAntivirus(let e, let c): "vérificationAntivirus(empreinte: \(e.debugDescription), chemin: \(c.debugDescription))"
        }
    }

    var texte: String {
        switch self {
        case .vigyl: String(localized: "Vigyl", comment: "Texte affiché")
        case .contrôle(let nom): nom
        case .fichier(let chemin): chemin
        case .processus(let pid, let chemin): String(localized: "\(chemin) (\(pid))", comment: "Texte affiché")
        case .application(let identifiant): identifiant
        case .vérificationAntivirus(_, let chemin): chemin
        }
    }
}

/// Le contexte humain au moment du fait. Mesuré, jamais déduit.
nonisolated struct Intention: Codable, Sendable, Equatable {
    /// Secondes depuis la dernière frappe ou le dernier clic matériel.
    /// nil tant que M1 n'a pas tranché quelle source est insensible aux événements synthétiques.
    let secondesDepuisDernièreEntrée: TimeInterval?
    let appAuPremierPlan: String?
    let pressePapiersChangéIlYA: TimeInterval?

    static let inconnue = Intention(secondesDepuisDernièreEntrée: nil, appAuPremierPlan: nil, pressePapiersChangéIlYA: nil)
}

/// Ce qu'un capteur produit. Le journal en fait un Relevé en y posant la date,
/// l'identifiant et l'empreinte de la ligne précédente. Un capteur ne touche jamais à la chaîne.
nonisolated struct Constat: Sendable, Equatable {
    let capteur: CapteurID
    let sujet: Sujet
    let trace: String           // la preuve brute, affichée, jamais interprétée
    let intention: Intention
    let niveau: Niveau
}

/// Une ligne du journal. Type valeur, immuable une fois écrit.
nonisolated struct Relevé: Codable, Sendable, Identifiable, Equatable {
    let id: UUID
    let date: Date
    let capteur: CapteurID
    let sujet: Sujet
    let trace: String
    let intention: Intention
    let niveau: Niveau
    let empreintePrécédente: String   // SHA-256 hexadécimal de la ligne précédente, « genèse » pour la toute première
}

/// Le geste reproductible qui doit déclencher un capteur, et la trace attendue.
/// Un capteur qui ne sait pas énoncer son banc ne compile pas.
nonisolated struct Banc: Sendable {
    let geste: String
    let traceAttendue: String
}

/// Le contrat d'un capteur.
nonisolated protocol Capteur: Sendable {
    static var id: CapteurID { get }

    /// Renvoie les observations, ou jette. Ne renvoie JAMAIS [] pour dire « je n'ai pas pu ».
    func passe() async throws -> [Constat]

    static var banc: Banc { get }
}
