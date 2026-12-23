//  Empreinte.swift
//  Vigyl
//
//  Cette empreinte sert à interroger une base de réputation SANS envoyer le fichier. C'est la règle
//  qui tient tout le module : une empreinte sort, jamais un octet du contenu.

import CryptoKit
import Foundation

nonisolated enum Empreinte {
    /// Taille d'un morceau de lecture. 1 Mo : assez grand pour que le coût des appels système
    /// disparaisse, assez petit pour que la mémoire utilisée ne dépende pas de la taille du fichier.
    static let morceau = 1 << 20

    /// SHA-256 d'un fichier, en hexadécimal minuscule, la forme qu'attendent VirusTotal et
    /// MalwareBazaar. Jette si le fichier n'est pas lisible.
    static func sha256(fichier chemin: String) throws -> String {
        let poignée = try FileHandle(forReadingFrom: URL(fileURLWithPath: chemin))
        defer { try? poignée.close() }
        var contexte = SHA256()
        while true {
            let bloc = try poignée.read(upToCount: morceau) ?? Data()
            if bloc.isEmpty { break }
            contexte.update(data: bloc)
        }
        return contexte.finalize().map { String(format: "%02x", $0) }.joined()
    }
}
