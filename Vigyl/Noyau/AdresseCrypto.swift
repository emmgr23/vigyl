//  AdresseCrypto.swift
//  Vigyl
//
//  RECONNAÎTRE UNE ADRESSE DE CRYPTOMONNAIE DANS UN TEXTE COPIÉ, SANS JAMAIS L'ÉCRIRE AU LOG.
//
//  Point 2 de la feuille de route du 19 octobre 2026 : « presse papiers, adresse crypto remplacée
//  juste après la copie ». Le voleur de presse papiers (clipper) guette une adresse copiée et la
//  remplace par la sienne, de la même famille et de la même forme, pour que le collage paraisse
//  normal. Vigyl reconnaît la FAMILLE d'une adresse par sa forme ; il ne vérifie pas la somme de
//  contrôle (une fausse adresse du voleur est une vraie adresse, la somme ne dirait rien).
//
//  Le texte entier doit être UNE adresse : 120 caractères au plus, sans espace. Une adresse au
//  milieu d'une phrase n'est pas ce que copie quelqu'un qui va payer.

import Foundation

nonisolated enum AdresseCrypto {
    enum Famille: String, Sendable, Equatable {
        case evm, bitcoin, litecoin, tron, xrp, cardano, solana

        var nom: String {
            switch self {
            case .evm: String(localized: "Ethereum ou compatible", comment: "Famille d'adresse crypto")
            case .bitcoin: "Bitcoin"
            case .litecoin: "Litecoin"
            case .tron: "Tron"
            case .xrp: "XRP"
            case .cardano: "Cardano"
            case .solana: String(localized: "Solana, ou autre adresse en base 58", comment: "Famille d'adresse crypto")
            }
        }
    }

    /// 120 caractères : la plus longue forme reconnue (Cardano) en compte 103 à 114.
    static let longueurMaximale = 120

    /// Les formes, de la plus distinctive à la moins : la base 58 nue de Solana passe en dernier,
    /// sinon elle avalerait les adresses Bitcoin et Tron, qui sont aussi en base 58.
    /// Calculée à chaque appel plutôt que gardée : une expression régulière n'est pas garantie
    /// partageable entre fils, et neuf formes se construisent en quelques microsecondes, une fois
    /// par copie.
    private static var formes: [(Famille, Regex<Substring>)] { [
        (.evm, /0x[0-9a-fA-F]{40}/),
        (.bitcoin, /bc1[02-9ac-hj-np-z]{11,71}/),
        (.litecoin, /ltc1[02-9ac-hj-np-z]{11,71}/),
        (.cardano, /addr1[02-9ac-hj-np-z]{50,110}/),
        (.tron, /T[1-9A-HJ-NP-Za-km-z]{33}/),
        (.bitcoin, /[13][1-9A-HJ-NP-Za-km-z]{25,34}/),
        (.litecoin, /[LM][1-9A-HJ-NP-Za-km-z]{26,33}/),
        (.xrp, /r[1-9A-HJ-NP-Za-km-z]{24,34}/),
        (.solana, /[1-9A-HJ-NP-Za-km-z]{32,44}/),
    ] }

    static func famille(_ texte: String) -> Famille? {
        let t = texte.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty, t.count <= longueurMaximale, !t.contains(where: \.isWhitespace) else { return nil }
        return formes.first { (try? $0.1.wholeMatch(in: t)) != nil }?.0
    }

    /// Le début et la fin, pour l'écran SEULEMENT, jamais pour le log : « 0x52f1…63eb ». C'est ce
    /// qu'on compare d'un coup d'oeil, et ce que les voleurs imitent (ils choisissent des adresses
    /// au même début et à la même fin) : l'écran montre donc 6 et 6.
    static func masque(_ adresse: String) -> String {
        let a = adresse.trimmingCharacters(in: .whitespacesAndNewlines)
        guard a.count > 14 else { return a }
        return "\(a.prefix(6))…\(a.suffix(6))"
    }
}

/// Une adresse copiée puis remplacée par une autre de la même famille, très vite, sans que l'app
/// au premier plan change. Gardée en mémoire seulement ; le journal n'en garde que la forme.
nonisolated struct RemplacementDAdresse: Sendable, Identifiable, Equatable {
    let id: String
    let date: Date
    let famille: AdresseCrypto.Famille
    /// Masquées (6 et 6), pour l'écran.
    let avant: String
    let après: String
    let délaiMs: Int
    let premierPlan: String?
    /// Vrai quand l'adresse d'avant a été lue ; faux quand deux écritures sont tombées entre deux
    /// sondages et que seule la dernière, une adresse, a pu l'être.
    let vu: Bool
    /// Faux quand macOS a refusé de vider le presse-papiers : la fausse adresse y est encore.
    var vidé = true
}
