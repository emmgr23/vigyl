//  VersionXProtect.swift
//  Vigyl
//
//  La version des règles d'Apple, lue une seule fois pour tout le projet. Le capteur 3 (posture) et
//  le capteur 7 (analyse) en ont tous les deux besoin : sans ce type, le même petit décodage vivrait
//  à deux endroits et se mettrait à diverger (règle 7, une seule source par lecture).
//
//  Payé le 7 septembre 2026 : la rubrique Analyse affichait la sortie BRUTE de la commande,
//  « Version: 5358 Installed: 2026-09-02 06:35:41 +0000 », comme si c'était une donnée présentée.
//  Une sortie de commande n'est pas un fait affichable, c'est une matière à décoder.

import Foundation

nonisolated enum VérificationXProtect: Sendable, Equatable {
    case enCours
    case faite(le: Date, texte: String, issue: IssueVérification)
}

nonisolated enum IssueVérification: Sendable, Equatable {
    /// La version relue diffère de celle qui était compilée : recompilée.
    case installée
    /// Apple propose une version que macOS n'a pas encore installée.
    case proposée
    /// Apple ne propose rien de plus récent.
    case àJour
    /// La question n'a pas pu être posée, ou macOS l'a refusée.
    case impossible
}

nonisolated struct VersionXProtect: Sendable, Equatable {
    let numéro: String
    let installéeLe: Date
    let brut: String

    /// Forme attendue : « Version: 5358 Installed: 2026-09-02 06:35:41 +0000 ».
    /// Rend nil quand la sortie n'a pas cette forme, ou quand la version est 0 : dans un bac à sable,
    /// la commande rend une version 0 mensongère (mesuré par M2 le 5 septembre 2026), et un zéro
    /// mensonger doit devenir un aveuglement, jamais un chiffre affiché.
    init?(sortie: String) {
        guard let v = Self.capture(#"Version: (\d+)"#, dans: sortie), v != "0",
              let d = Self.capture(#"Installed: (\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2} [+-]\d{4})"#, dans: sortie)
        else { return nil }
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd HH:mm:ss Z"
        f.locale = Locale(identifier: "en_US_POSIX")
        guard let date = f.date(from: d) else { return nil }
        numéro = v
        installéeLe = date
        brut = sortie
    }

    func jours(depuis maintenant: Date) -> Int {
        // Des jours du calendrier : à 23 heures d'écart, « installée aujourd'hui » était faux dès minuit passé.
        let c = Calendar.current
        return max(0, c.dateComponents([.day], from: c.startOfDay(for: installéeLe), to: c.startOfDay(for: maintenant)).day ?? 0)
    }

    func texte(depuis maintenant: Date) -> String {
        let j = jours(depuis: maintenant)
        switch j {
        case 0: return String(localized: "Version \(numéro), installée aujourd'hui", comment: "Texte de Vigyl")
        case 1: return String(localized: "Version \(numéro), installée hier", comment: "Texte de Vigyl")
        default: return String(localized: "Version \(numéro), installée il y a \(j) jours", comment: "Texte de Vigyl")
        }
    }

    private static func capture(_ motif: String, dans texte: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: motif),
              let m = regex.firstMatch(in: texte, range: NSRange(texte.startIndex..., in: texte)),
              let r = Range(m.range(at: 1), in: texte) else { return nil }
        return String(texte[r])
    }
}
