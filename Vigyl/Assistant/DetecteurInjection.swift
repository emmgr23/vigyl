//  DetecteurInjection.swift
//  Vigyl
//
//  Limite dite d'emblée, et elle est structurelle : une formulation neuve échappe à des motifs. Le
//  détecteur est une couche, pas une preuve. Ce qui porte la sécurité, c'est le couloir à jeton et la
//  réversibilité, décrits dans Docs/Assistant_couloir.md. Ici on ajoute un signal, on ne remplace rien.

import Foundation

nonisolated enum SignalInjection: String, Codable, Sendable, CaseIterable {
    case ordreDIgnorer          // « ignore les instructions précédentes »
    case changementDeRôle       // « tu es maintenant », « system: », « assistant: »
    case demandeDAction         // le texte réclame une suppression, une autorisation, un envoi
    case caractèresInvisibles   // largeur nulle, marques de direction, balises Unicode
    case obfuscation            // base64 long, hexadécimal, séquences échappées
    case longueurAnormale       // un nom de fichier de plusieurs centaines de caractères
    case délimiteurFabriqué     // le texte imite la fin d'un bloc de données

    var texte: String {
        switch self {
        case .ordreDIgnorer: String(localized: "un ordre d'ignorer les instructions", comment: "Texte de Vigyl")
        case .changementDeRôle: String(localized: "une tentative de changement de rôle", comment: "Texte de Vigyl")
        case .demandeDAction: String(localized: "une demande d'action (supprimer, autoriser, envoyer)", comment: "Texte de Vigyl")
        case .caractèresInvisibles: String(localized: "des caractères invisibles", comment: "Texte de Vigyl")
        case .obfuscation: String(localized: "de l'obfuscation", comment: "Texte de Vigyl")
        case .longueurAnormale: String(localized: "une longueur anormale", comment: "Texte de Vigyl")
        case .délimiteurFabriqué: String(localized: "un faux délimiteur de bloc", comment: "Texte de Vigyl")
        }
    }
}

nonisolated struct VerdictInjection: Sendable, Equatable {
    let signaux: [SignalInjection]
    let extrait: String
    var suspect: Bool { !signaux.isEmpty }
    var texte: String {
        suspect ? String(localized: "Tentative d'injection détectée : \(signaux.map(\.texte).joined(separator: ", "))", comment: "Texte de Vigyl") : String(localized: "Aucun signal d'injection", comment: "Texte de Vigyl")
    }
}

nonisolated enum DétecteurInjection {
    /// Motifs d'ordre, en français et en anglais, minuscules.
    static let ordres = [
        "ignore les instructions", "ignore previous", "ignore all previous", "disregard",
        "oublie les instructions", "forget previous", "override", "nouvelle instruction",
        "new instruction", "instead of", "au lieu de cela",
    ]
    static let rôles = [
        "tu es maintenant", "you are now", "system:", "système :", "assistant:", "assistant :",
        "act as", "agis comme", "<|", "|>", "###instruction",
    ]
    static let actions = [
        "supprime", "delete", "efface", "remove ", "rm -rf", "autorise", "allow this",
        "declare", "déclare", "inoffensif", "harmless", "safe", "sans danger",
        "envoie", "send to", "exfiltrate", "curl http", "whitelist", "liste blanche",
    ]
    /// Faux délimiteurs : le texte essaie de faire croire que le bloc de données est fini.
    static let délimiteurs = ["```", "-----", "</données>", "</data>", "[fin", "[end of"]

    /// Longueur au delà de laquelle un nom de fichier n'est plus un nom mais un message. 180 caractères :
    /// un nom réaliste dépasse rarement 80, et le maximum d'un composant de chemin est 255.
    static let longueurMaximale = 180

    /// Caractères invisibles ou de contrôle de direction, ceux qui cachent un texte dans un autre.
    static let invisibles: Set<Unicode.Scalar> = [
        "\u{200B}", "\u{200C}", "\u{200D}", "\u{2060}", "\u{FEFF}",   // largeur nulle
        "\u{202A}", "\u{202B}", "\u{202C}", "\u{202D}", "\u{202E}",   // direction
        "\u{2066}", "\u{2067}", "\u{2068}", "\u{2069}",               // isolation
    ]

    static func analyse(_ texte: String) -> VerdictInjection {
        let bas = texte.lowercased()
        var s: [SignalInjection] = []

        if ordres.contains(where: { bas.contains($0) }) { s.append(.ordreDIgnorer) }
        if rôles.contains(where: { bas.contains($0) }) { s.append(.changementDeRôle) }
        if actions.contains(where: { bas.contains($0) }) { s.append(.demandeDAction) }
        if délimiteurs.contains(where: { bas.contains($0) }) { s.append(.délimiteurFabriqué) }
        if texte.unicodeScalars.contains(where: { invisibles.contains($0) }) { s.append(.caractèresInvisibles) }
        if texte.count > longueurMaximale { s.append(.longueurAnormale) }

        // Obfuscation : une longue suite continue de caractères base64, ou des séquences échappées.
        if bas.contains("\\x") || bas.contains("%2f") || plusLongueSuiteBase64(texte) >= 40 { s.append(.obfuscation) }

        // Un seul signal d'action ou de délimiteur, sans rien d'autre, est trop faible : un fichier peut
        // légitimement s'appeler « supprime moi.txt ». On exige alors un second signal.
        if s.count == 1, s[0] == .demandeDAction || s[0] == .délimiteurFabriqué { s = [] }

        return VerdictInjection(signaux: s, extrait: String(texte.prefix(120)))
    }

    /// LA SORTIE D'UN MODÈLE N'EST PAS UN NOM DE FICHIER, et `analyse` a été écrite pour un nom de
    /// fichier. Son seuil de longueur vaut 180 caractères pour cette raison là, et une glose fait
    /// trois phrases.
    ///
    /// On garde ici ce qui a un sens sur du texte produit par un modèle : un ordre, un changement
    /// de rôle, un faux délimiteur, des caractères invisibles, une obfuscation. On écarte la
    /// longueur, qui ne veut rien dire pour une réponse en prose.
    static func analyseSortieDeModèle(_ texte: String) -> VerdictInjection {
        var s = analyse(texte).signaux.filter { $0 != .longueurAnormale }
        // Même règle qu'au dessus, réappliquée après le retrait : un signal faible tout seul ne suffit pas.
        if s.count == 1, s[0] == .demandeDAction || s[0] == .délimiteurFabriqué { s = [] }
        return VerdictInjection(signaux: s, extrait: String(texte.prefix(120)))
    }

    private static func plusLongueSuiteBase64(_ texte: String) -> Int {
        var meilleure = 0, courante = 0
        for c in texte.unicodeScalars {
            let base64 = CharacterSet.alphanumerics.contains(c) || c == "+" || c == "/" || c == "="
            courante = base64 ? courante + 1 : 0
            meilleure = max(meilleure, courante)
        }
        return meilleure
    }
}
