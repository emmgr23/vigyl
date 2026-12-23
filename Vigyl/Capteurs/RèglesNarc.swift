//  Version 1 : une règle est une application bloquée, identifiée comme l'extension la voit
//  (préfixe d'équipe, point, identifiant de paquet). Pas de règle par domaine tant que les
//  domaines n'existent pas (étape 3). Persisté dans le dossier de Vigyl, à côté des réglages,
//  écrit à côté puis remplacé (Coffre.remplacer), relu au démarrage.

import Foundation

nonisolated struct RèglesNarc: Codable, Sendable, Equatable {
    /// Les identifiants d'application bloqués, tels que l'extension les écrit.
    var applicationsBloquées: Set<String> = []

    static let vide = RèglesNarc()

    static func lis(depuis url: URL) throws -> RèglesNarc {
        guard FileManager.default.fileExists(atPath: url.path) else { return .vide }
        do {
            let lues = try JSONDecoder().decode(RèglesNarc.self, from: Data(contentsOf: url))
            return RèglesNarc(applicationsBloquées: Set(lues.applicationsBloquées.map(ÉmetteurVu.paquet(de:))))
        }
        catch { throw ErreurJournal.lecture(chemin: url.lastPathComponent, détail: String(describing: error)) }
    }

    func écris(dans url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        let e = JSONEncoder(); e.outputFormatting = [.prettyPrinted, .sortedKeys]
        try Coffre.remplacer(try e.encode(self), à: url)
    }
}
