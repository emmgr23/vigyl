//  AccesDeMacOS.swift
//  Vigyl
//
//  QUI A L'ACCÈS COMPLET AU DISQUE, SELON macOS (13 novembre 2026).
//
//  macOS range cette autorisation dans la base TCC du système,
//  /Library/Application Support/com.apple.TCC/TCC.db, table `access`, service
//  kTCCServiceSystemPolicyAllFiles : `client` est un identifiant de paquet (client_type 0) ou un
//  chemin (client_type 1), `auth_value` vaut 0 refusé, 2 accordé, 3 limité. Cette base n'est
//  lisible qu'avec l'accès complet au disque, que Vigyl a. Lecture seule : Vigyl n'y écrit
//  jamais, et ne pourrait pas (macOS la protège même de root).

import Foundation
import SQLite3

nonisolated enum AccèsDeMacOS {
    struct Entrée: Sendable {
        let client: String
        let parChemin: Bool
        /// auth_value : 0 refusé, 2 accordé, 3 limité.
        let valeur: Int
    }

    enum Lecture: Sendable {
        case lu([Entrée])
        case refusé(String)
    }

    static let baseDuSystème = "/Library/Application Support/com.apple.TCC/TCC.db"

    static func accèsCompletAuDisque() -> Lecture {
        var base: OpaquePointer?
        let ouverture = sqlite3_open_v2(baseDuSystème, &base, SQLITE_OPEN_READONLY, nil)
        defer { sqlite3_close(base) }
        guard ouverture == SQLITE_OK else { return .refusé(String(cString: sqlite3_errstr(ouverture))) }
        var requête: OpaquePointer?
        let texte = "SELECT client, client_type, auth_value FROM access WHERE service = 'kTCCServiceSystemPolicyAllFiles'"
        guard sqlite3_prepare_v2(base, texte, -1, &requête, nil) == SQLITE_OK else {
            return .refusé(String(cString: sqlite3_errmsg(base)))
        }
        defer { sqlite3_finalize(requête) }
        var entrées: [Entrée] = []
        while sqlite3_step(requête) == SQLITE_ROW {
            guard let c = sqlite3_column_text(requête, 0) else { continue }
            entrées.append(Entrée(client: String(cString: c),
                                  parChemin: sqlite3_column_int(requête, 1) == 1,
                                  valeur: Int(sqlite3_column_int(requête, 2))))
        }
        return .lu(entrées)
    }
}
