//  HistoriqueRègles.swift
//  Vigyl
//
//  LA CROISSANCE DES RÈGLES D'APPLE, MESURÉE PAR VIGYL ELLE MÊME.
//
//  UN GRAPHIQUE NE PEUT PAS ÊTRE INVENTÉ. Vigyl compte les règles à chaque compilation ; ce fichier
//  garde un relevé par VERSION de XProtect, et le graphique n'affiche jamais rien d'autre que des
//  relevés réellement pris. Il commence donc petit et grandit tout seul, au rythme d'Apple, qui
//  publie toutes les deux à trois semaines.

import Foundation

/// Un relevé : ce que Vigyl a compté, pour une version de XProtect, à une date.
nonisolated struct RelevéRègles: Codable, Sendable, Identifiable, Equatable {
    var id: String { version }
    let version: String          // le numéro rendu par `xprotect version`
    let installéeLe: Date        // la date d'installation rendue par la même commande
    let règles: Int              // comptées dans les fichiers d'Apple, jamais figées dans le code
    let relevéLe: Date           // quand Vigyl a compté
    let msCompilation: Int
    /// Non nil quand le relevé ne vient PAS d'un comptage de cette installation, mais d'une mesure
    /// consignée du projet. Il s'affiche alors avec sa source, et ne se confond jamais avec un
    /// relevé vivant : une mesure d'archive et une mesure d'aujourd'hui ne valent pas pareil.
    var mesureConsignée: String?
}

nonisolated struct HistoriqueRègles: Codable, Sendable {
    /// 40 relevés gardés. Apple publie environ deux versions par mois (5341, 5351, 5353, 5356,
    /// 5358, 5360 entre juillet et septembre 2026), donc 40 couvre un an et demi, et le fichier
    /// pèse moins de 5 Ko.
    static let relevésGardés = 40

    private(set) var relevés: [RelevéRègles] = []


    /// Ajoute un relevé pour une version qui n'en a pas encore. Une version déjà relevée est
    /// MISE À JOUR et non dupliquée : Vigyl compile à chaque lancement, et vingt lancements dans
    /// la même journée ne sont pas vingt points de croissance.
    /// Rend true quand la version n'avait jamais été vue, ce qui est le fait à journaliser.
    @discardableResult
    mutating func note(_ état: ÉtatRègles, maintenant: Date) -> Bool {
        guard let v = état.versionXProtect else { return false }   // D5 : pas de version, pas de point
        let neuf = RelevéRègles(version: v.numéro, installéeLe: v.installéeLe,
                                règles: état.règlesTotales, relevéLe: maintenant,
                                msCompilation: état.duréeCompilationMs, mesureConsignée: nil)
        if let i = relevés.firstIndex(where: { $0.version == v.numéro }) {
            let inédit = relevés[i].mesureConsignée != nil   // une archive remplacée par un comptage vivant
            relevés[i] = neuf
            trie()
            return inédit
        }
        relevés.append(neuf)
        trie()
        if relevés.count > Self.relevésGardés { relevés.removeFirst(relevés.count - Self.relevésGardés) }
        return true
    }

    private mutating func trie() {
        relevés.sort { $0.installéeLe < $1.installéeLe }
    }

    /// L'écart entre le premier relevé gardé et le dernier. Nil tant qu'il n'y a qu'un point :
    /// une croissance a besoin de deux mesures, et une seule n'en est pas une.
    var croissance: (règles: Int, depuis: Date)? {
        guard let premier = relevés.first, let dernier = relevés.last,
              premier.version != dernier.version else { return nil }
        return (dernier.règles - premier.règles, premier.relevéLe)
    }

    // MARK: Persistance

    static func lis(_ url: URL) -> HistoriqueRègles {
        guard let d = try? Data(contentsOf: url) else { return HistoriqueRègles() }
        let déc = JSONDecoder()
        déc.dateDecodingStrategy = .iso8601
        guard let h = try? déc.decode(HistoriqueRègles.self, from: d), !h.relevés.isEmpty else {
            return HistoriqueRègles()
        }
        return h
    }

    func écris(à url: URL) throws {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        try Coffre.remplacer(try e.encode(self), à: url)
    }
}
