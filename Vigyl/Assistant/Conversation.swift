//  Conversation.swift
//  Vigyl
//
//  LA CONVERSATION (D76). Elle est PERSISTÉE, et c'est ce qui la distingue de tout le reste du
//  panneau.
//
//  CE FICHIER CONTIENT DU TEXTE ÉCRIT PAR UN MODÈLE. Il est relu comme n'importe quel fichier de
//  travail : illisible, il jette, et rien n'est écrasé (règle 1 du projet).

import Foundation

/// Un message. Trois auteurs possibles, et l'auteur n'est JAMAIS deviné à la lecture : il est
/// écrit dans le fichier, parce que c'est la seule chose qui empêche une phrase de modèle de
/// passer pour une mesure six mois plus tard.
nonisolated struct MessageConversation: Codable, Sendable, Identifiable, Equatable {
    nonisolated enum Auteur: String, Codable, Sendable {
        case emm
        case vigyl      // un fait mesuré, posé par Vigyl
        case modèle     // du texte produit par un modèle, jamais une mesure
    }

    var id: UUID = UUID()
    var auteur: Auteur
    var texte: String
    var date: Date

    /// Le sujet au moment du message, quand il y en avait un. Sert au bouton qui ramène la colonne
    /// des faits dessus. Optionnel : une question libre n'a pas forcément de sujet.
    var sujet: SujetExplicable?
    var sujetTitre: String?

    // Ce qu'un message de modèle a coûté. Nil pour les deux autres auteurs.
    var modèle: String?
    var jetonsEntrée: Int?
    var jetonsSortie: Int?
    var jetonsRapportés: Bool?
    /// Vrai quand `DétecteurInjection` a trouvé un signal dans CE texte. Gardé dans le fichier :
    /// un avertissement qui disparaît au redémarrage ne protège de rien.
    var injectionSuspecte: Bool = false
    var injectionTexte: String?
    /// Le NOM du fichier joint à cette question, jamais son contenu (31 octobre 2026).
    var pièceJointe: String?
    var contexte: String?
    /// Un bilan posé par Vigyl sous la question, avant la réponse du modèle.
    var bilan: Bool?

    /// Un champ ajouté demain ne doit pas rendre le fichier illisible. Même piège que `Réglages`,
    /// payé le 18 septembre : une valeur par défaut sert à l'initialiseur mémberwise et à lui seul.
    init(auteur: Auteur, texte: String, date: Date, sujet: SujetExplicable? = nil,
         sujetTitre: String? = nil, modèle: String? = nil, jetonsEntrée: Int? = nil,
         jetonsSortie: Int? = nil, jetonsRapportés: Bool? = nil,
         injectionSuspecte: Bool = false, injectionTexte: String? = nil) {
        self.auteur = auteur; self.texte = texte; self.date = date
        self.sujet = sujet; self.sujetTitre = sujetTitre; self.modèle = modèle
        self.jetonsEntrée = jetonsEntrée; self.jetonsSortie = jetonsSortie
        self.jetonsRapportés = jetonsRapportés
        self.injectionSuspecte = injectionSuspecte; self.injectionTexte = injectionTexte
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        auteur = try c.decode(Auteur.self, forKey: .auteur)
        texte = try c.decode(String.self, forKey: .texte)
        date = try c.decode(Date.self, forKey: .date)
        sujet = try c.decodeIfPresent(SujetExplicable.self, forKey: .sujet)
        sujetTitre = try c.decodeIfPresent(String.self, forKey: .sujetTitre)
        modèle = try c.decodeIfPresent(String.self, forKey: .modèle)
        jetonsEntrée = try c.decodeIfPresent(Int.self, forKey: .jetonsEntrée)
        jetonsSortie = try c.decodeIfPresent(Int.self, forKey: .jetonsSortie)
        jetonsRapportés = try c.decodeIfPresent(Bool.self, forKey: .jetonsRapportés)
        injectionSuspecte = try c.decodeIfPresent(Bool.self, forKey: .injectionSuspecte) ?? false
        injectionTexte = try c.decodeIfPresent(String.self, forKey: .injectionTexte)
        pièceJointe = try c.decodeIfPresent(String.self, forKey: .pièceJointe)
        contexte = try c.decodeIfPresent(String.self, forKey: .contexte)
        bilan = try c.decodeIfPresent(Bool.self, forKey: .bilan)
    }
}

/// Le fichier de la conversation.
nonisolated struct FichierConversation: Codable, Sendable {
    var messages: [MessageConversation] = []

    /// 300 messages. À une centaine de mots par message, c'est moins d'un demi mégaoctet, et c'est
    /// bien au delà d'une semaine d'usage réel. Au delà, les plus anciens sortent.
    static let messagesMaximum = 300

    static func lis(depuis url: URL) throws -> FichierConversation {
        guard FileManager.default.fileExists(atPath: url.path) else { return FichierConversation() }
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        do { return try d.decode(FichierConversation.self, from: Data(contentsOf: url)) }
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
