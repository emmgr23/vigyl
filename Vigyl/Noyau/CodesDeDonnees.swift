//  CodesDeDonnees.swift
//  Vigyl
//
//  LES MOTS QUE VIGYL ÉCRIT DANS SES PROPRES DONNÉES, PUIS RELIT POUR DÉCIDER.
//
//  Trouvé le 23 septembre 2026, en relisant la traduction D96 : le balayage avait traduit des
//  valeurs que Vigyl COMPARE ensuite. En anglais, `signataire` valait « unsigned », et
//  `signataire.contains("non signé")` ne le reconnaissait plus. Trois pertes silencieuses :
//    1. Défenses perdait la raison « Aucune signature » sur un programme de démarrage non signé ;
//    2. le dossier d'incident perdait la liste des exécutables venus du réseau sans signature ;
//    3. le dossier d'incident perdait la liste des entrées de démarrage sans programme déclaré.
//  Rien ne cassait à l'écran, et c'est ce qui rendait le défaut grave : un détecteur qui se tait
//  ressemble exactement à un détecteur qui n'a rien trouvé.
//
//  RÈGLE (même famille que D96 sur `rawValue`) : un mot qui est COMPARÉ est un code. Il s'écrit
//  dans une seule langue, sur le disque comme en mémoire, et il ne se traduit qu'à l'affichage.

import Foundation

nonisolated enum CodeDonnée {
    // Détail d'une entrée de démarrage (Shield, `décrit(plist:)`).
    static let sansProgramme = "sans programme déclaré"
    static let plistIndécodable = "plist non décodable"
    // Signataire d'un programme de démarrage, lu par `codesign`.
    static let signatureAdHoc = "signature ad hoc, aucun développeur"
    static let aucuneAutorité = "aucune autorité déclarée"
    static let nonSigné = "non signé"
    static let sansÉquipe = "sans équipe déclarée"
    // Signature d'un fichier entré (CapteurArrivées).
    static let signaturePrésente = "signature présente"
    static let signatureIllisible = "non signé ou signature illisible"

    private static let anglaisDu22Septembre: [String: String] = [
        "no program declared": sansProgramme,
        "plist not decodable": plistIndécodable,
        "no authority declared": aucuneAutorité,
        "unsigned": nonSigné,
        "no team declared": sansÉquipe,
        "signature present": signaturePrésente,
        "unsigned or signature unreadable": signatureIllisible,
    ]

    /// Ramène une valeur lue, d'hier ou d'aujourd'hui, à son code.
    static func code(_ valeur: String) -> String {
        anglaisDu22Septembre[valeur] ?? valeur
    }

    static func affiché(_ valeur: String) -> String {
        switch code(valeur) {
        case sansProgramme: String(localized: "sans programme déclaré", comment: "Détail d'une entrée de démarrage")
        case plistIndécodable: String(localized: "plist non décodable", comment: "Détail d'une entrée de démarrage")
        case signatureAdHoc: String(localized: "signature ad hoc, aucun développeur", comment: "Signataire d'un programme")
        case aucuneAutorité: String(localized: "aucune autorité déclarée", comment: "Signataire d'un programme")
        case nonSigné: String(localized: "non signé", comment: "Signataire d'un programme")
        case sansÉquipe: String(localized: "sans équipe déclarée", comment: "Signataire d'un programme")
        case signaturePrésente: String(localized: "signature présente", comment: "Signature d'un fichier entré")
        case signatureIllisible: String(localized: "non signé ou signature illisible", comment: "Signature d'un fichier entré")
        default: valeur
        }
    }
}
