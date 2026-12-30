//  ConnexionIA.swift
//  Vigyl
//
//  Une connexion vers un modèle. Vigyl n'en a AUCUNE par défaut, et c'est une décision :
//  une app de sécurité qui exigerait un service tiers aurait un capteur aveugle dès l'installation.
//  Le modèle EXPLIQUE, PROPOSE, TRADUIT. Il ne DÉCIDE jamais, et sa sortie n'est que du texte affiché.

import Foundation

nonisolated enum FournisseurIA: String, Codable, Sendable, CaseIterable, Identifiable {
    case gemini, groq, mistral, claude, chatgpt, grok, lmStudio, ollama, personnalisé

    var id: String { rawValue }

    var nom: String {
        switch self {
        case .gemini: String(localized: "Gemini (Google)", comment: "Texte de Vigyl")
        case .groq: String(localized: "Groq (Llama)", comment: "Texte de Vigyl")
        case .mistral: "Mistral"
        case .claude: String(localized: "Claude (Anthropic)", comment: "Texte de Vigyl")
        case .chatgpt: String(localized: "ChatGPT (OpenAI)", comment: "Texte de Vigyl")
        case .grok: String(localized: "Grok (xAI)", comment: "Texte de Vigyl")
        case .lmStudio: String(localized: "LM Studio", comment: "Texte de Vigyl")
        case .ollama: "Ollama"
        case .personnalisé: String(localized: "API personnalisée", comment: "Texte de Vigyl")
        }
    }

    var sousTitre: String {
        switch self {
        case .gemini: String(localized: "Palier gratuit. Google se sert de ce que tu envoies pour améliorer ses produits.", comment: "Texte de Vigyl")
        case .groq: String(localized: "Palier gratuit, très rapide.", comment: "Texte de Vigyl")
        // Son mode gratuit ne donne plus de clé d'API (documentation de Mistral, lue le 29 décembre 2026).
        case .mistral: String(localized: "Clé payante requise. Solide en français.", comment: "Texte de Vigyl")
        case .claude: String(localized: "Clé payante requise.", comment: "Texte de Vigyl")
        case .chatgpt: String(localized: "Clé payante requise.", comment: "Texte de Vigyl")
        case .grok: String(localized: "Clé payante requise.", comment: "Texte de Vigyl")
        case .lmStudio: String(localized: "Tes modèles locaux par LM Studio. Aucune clé, rien ne sort de ton Mac.", comment: "Texte de Vigyl")
        case .ollama: String(localized: "Tes modèles locaux par Ollama. Aucune clé.", comment: "Texte de Vigyl")
        case .personnalisé: String(localized: "N'importe quelle API compatible OpenAI, y compris la tienne.", comment: "Texte de Vigyl")
        }
    }

    /// Étiquette de la pastille, comme dans le catalogue.
    var étiquette: String {
        switch self {
        case .gemini, .groq: String(localized: "Palier gratuit", comment: "Texte de Vigyl")
        case .mistral, .claude, .chatgpt, .grok: String(localized: "Payant", comment: "Pastille d'un fournisseur")
        case .lmStudio, .ollama: String(localized: "Local", comment: "Pastille d'un fournisseur")
        case .personnalisé: String(localized: "Au choix", comment: "Texte de Vigyl")
        }
    }

    var symbole: String {
        switch self {
        case .gemini: "sparkle"
        case .groq: "bolt"
        case .mistral: "wind"
        case .claude: "sparkles"
        case .chatgpt: "bubble.left.and.bubble.right"
        case .grok: "waveform"
        case .lmStudio: "desktopcomputer"
        case .ollama: "cube"
        case .personnalisé: "slider.horizontal.3"
        }
    }

    /// Un modèle local ne sort pas de la machine : pas de clé, et rien à facturer.
    var estLocal: Bool { self == .lmStudio || self == .ollama }

    /// Où créer sa clé : la page que donne la documentation de chaque service, lue le 29 décembre 2026. Vigyl l'ouvre dans le
    /// navigateur, il n'y entre pas.
    var pageDesClés: URL? {
        switch self {
        case .gemini: URL(string: "https://aistudio.google.com/apikey")
        case .groq: URL(string: "https://console.groq.com/keys")
        case .mistral: URL(string: "https://console.mistral.ai/api-keys")
        case .claude: URL(string: "https://platform.claude.com/keys/api-keys")
        case .chatgpt: URL(string: "https://platform.openai.com/api-keys")
        case .grok: URL(string: "https://console.x.ai/team/default/api-keys")
        case .lmStudio, .ollama, .personnalisé: nil
        }
    }

    /// Adresse par défaut. Elle est PRÉ REMPLIE, jamais imposée : le champ reste éditable, parce
    /// qu'une adresse d'API change plus vite qu'une version de Vigyl.
    var urlParDéfaut: String {
        switch self {
        case .gemini: "https://generativelanguage.googleapis.com/v1beta/openai"
        case .groq: "https://api.groq.com/openai/v1"
        case .mistral: "https://api.mistral.ai/v1"
        case .claude: "https://api.anthropic.com/v1"
        case .chatgpt: "https://api.openai.com/v1"
        case .grok: "https://api.x.ai/v1"
        case .lmStudio: "http://localhost:1234/v1"   // port par défaut du serveur LM Studio
        case .ollama: "http://localhost:11434/v1"    // port par défaut d'Ollama
        case .personnalisé: ""
        }
    }
}

nonisolated struct ConnexionIA: Codable, Sendable, Identifiable, Equatable {
    var id: UUID = UUID()
    var fournisseur: FournisseurIA
    var nom: String
    var urlAPI: String
    var modèle: String = ""
    /// Le modèle des passes de service : décider s'il faut afficher quelque chose, trier, distiller.
    /// Vide = le même que le principal. Ces passes tournent à température zéro et n'ont jamais eu
    /// besoin du gros modèle.
    var modèleRapide: String = ""
    /// Pour les modèles qui n'appellent pas d'outil nativement, ou qui le font mal.
    var outilsEnTexteClair: Bool = false
    /// Plafond de requêtes par jour. `nil` = aucun. C'est une garde de dépense, pas une garde de sécurité.
    var plafondJournalier: Int?
    /// Tarifs au million de jetons. Laissés vides volontairement : un prix inventé serait un fait
    /// inventé. Vide = prix inconnu, et le coût n'est pas estimé pour cette connexion.
    var prixEntrée: Double?
    var prixSortie: Double?
    var prixEntréeEnCache: Double?
    var crééeLe: Date = Date()
    /// Une connexion enregistrée n'est pas une connexion active : il faut la brancher explicitement, sauf la toute première, qui
    /// s'allume à sa création (`FeuilleConnexion`, 29 décembre 2026).
    var active: Bool = false

    /// Une connexion locale n'a pas de clé ; une connexion distante sans clé ne peut pas répondre.
    var besoinDeClé: Bool { !fournisseur.estLocal }

    /// Si le prix de l'entrée en cache est vide, il vaut le dixième du prix d'entrée, ce qui est le
    /// taux habituel chez les fournisseurs qui facturent le cache. Marqué comme estimation partout.
    var prixEntréeEnCacheEffectif: Double? {
        prixEntréeEnCache ?? prixEntrée.map { $0 / 10 }
    }

    static func nouvelle(_ f: FournisseurIA) -> ConnexionIA {
        ConnexionIA(fournisseur: f, nom: f.nom, urlAPI: f.urlParDéfaut)
    }
}

/// Le fichier des connexions. Écrit à côté puis remplacé, comme les réglages. Aucun secret dedans.
nonisolated struct FichierConnexions: Codable, Sendable {
    var connexions: [ConnexionIA] = []

    static func lis(depuis url: URL) throws -> FichierConnexions {
        guard FileManager.default.fileExists(atPath: url.path) else { return FichierConnexions() }
        let d = JSONDecoder()
        // Même stratégie que l'encodeur, sinon la date relue est un nombre et le décodage échoue.
        d.dateDecodingStrategy = .iso8601
        do { return try d.decode(FichierConnexions.self, from: Data(contentsOf: url)) }
        catch { throw ErreurJournal.lecture(chemin: url.lastPathComponent, détail: String(describing: error)) }
    }

    func écris(dans url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                                                withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        e.dateEncodingStrategy = .iso8601
        try Coffre.remplacer(try e.encode(self), à: url)
    }
}
