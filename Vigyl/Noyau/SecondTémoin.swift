//  SecondTémoin.swift
//  Vigyl
//
//  Décidé à l'architecture, rendu possible par le banc M6 du 14 octobre 2026 (relecture sans mot de passe, 877 ms pour
//  10 minutes), construit le 27 décembre 2026. Jusque là l'accueil disait à tout le monde qu'il n'existait pas.

import Foundation
import OSLog

nonisolated struct SecondTémoin: Sendable, Equatable {
    /// Les battements que macOS a gardés de la dernière heure, et ceux d'entre eux qui manquent dans le journal de Vigyl.
    let relus: Int
    let absents: Int
    let premierAbsent: Date?

    /// 3 : une coupure de courant peut perdre la dernière ligne écrite, pas trois.
    static let absentsNotables = 3
    /// 6 : une minute de battements.
    static let relusMinimum = 6
    var confirme: Bool { absents < Self.absentsNotables }

    /// Une heure : 360 battements, quelques secondes de lecture. Plus loin, macOS a parfois déjà fait de la place.
    static let fenêtre: TimeInterval = 3_600
    /// 5 s, la moitié d'un battement : les deux lignes d'un même battement s'écrivent à quelques millisecondes.
    static let tolérance: TimeInterval = 5

    /// La marque du journal concerné, dans le message : une copie d'essai de Vigyl, avec un autre dossier, bat aussi.
    static func marque(_ dossier: URL) -> String {
        var h: UInt64 = 0xcbf2_9ce4_8422_2325                                        // FNV-1a, stable d'un lancement à l'autre
        for o in dossier.standardizedFileURL.path.utf8 { h = (h ^ UInt64(o)) &* 0x100_0000_01b3 }
        return String(h, radix: 16)
    }
    static func message(_ d: Date, _ dossier: URL) -> String { "battement \(d.timeIntervalSince1970) \(marque(dossier))" }

    /// Nil : ce compte n'a pas le droit de relire le journal de macOS, ou il est vide. Ce n'est pas une confirmation.
    static func relis(_ dossier: URL, maintenant: Date) -> SecondTémoin? {
        guard let magasin = try? OSLogStore.local() else { return nil }
        let filtre = NSPredicate(format: "subsystem == %@ AND category == %@", "com.emm.Vigyl", "battement")
        guard let lignes = try? magasin.getEntries(at: magasin.position(date: maintenant.addingTimeInterval(-fenêtre)), matching: filtre) else { return nil }
        let fin = " " + marque(dossier)
        let vus = lignes.compactMap { e -> Double? in
            let m = e.composedMessage
            guard m.hasPrefix("battement "), m.hasSuffix(fin) else { return nil }
            return Double(m.dropFirst(10).dropLast(fin.count))
        }
        guard !vus.isEmpty else { return nil }
        return compare(vus, àceux: battements(dossier, depuis: maintenant.addingTimeInterval(-fenêtre - 60)), maintenant: maintenant)
    }

    static func compare(_ macOS: [Double], àceux vigyl: [Double], maintenant: Date) -> SecondTémoin {
        let v = vigyl.sorted()
        // Le battement en cours d'écriture n'est pas encore un manque.
        let relus = macOS.filter { $0 < maintenant.timeIntervalSince1970 - tolérance }.sorted()
        let absents = relus.filter { t in
            var a = 0, z = v.count
            while a < z { let m = (a + z) / 2; if v[m] < t - tolérance { a = m + 1 } else { z = m } }
            return a == v.count || v[a] > t + tolérance
        }
        return SecondTémoin(relus: relus.count, absents: absents.count, premierAbsent: absents.first.map(Date.init(timeIntervalSince1970:)))
    }

    /// Les dates des battements du journal de Vigyl. Les deux derniers fichiers : ils portent un jour chacun, en temps universel.
    static func battements(_ dossier: URL, depuis: Date) -> [Double] {
        let fichiers = ((try? FileManager.default.contentsOfDirectory(at: dossier, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.pathExtension == "jsonl" }.sorted { $0.lastPathComponent < $1.lastPathComponent }.suffix(2)
        let marque = Data(#""trace":"battement""#.utf8), clé = Data(#""date":"#.utf8), seuil = depuis.timeIntervalSince1970
        var r: [Double] = []
        for f in fichiers {
            guard let d = try? Data(contentsOf: f) else { continue }
            for l in d.split(separator: 0x0A) where l.range(of: marque) != nil {
                guard let p = l.range(of: clé) else { continue }
                let nombre = l[p.upperBound...].prefix { ($0 >= 0x30 && $0 <= 0x39) || $0 == 0x2E }
                if let ms = Double(String(decoding: nombre, as: UTF8.self)), ms / 1000 >= seuil { r.append(ms / 1000) }
            }
        }
        return r
    }
}
