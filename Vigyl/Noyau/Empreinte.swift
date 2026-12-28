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
        let f = open(chemin, O_RDONLY)
        guard f >= 0 else { throw POSIXError(.init(rawValue: errno) ?? .EIO) }
        defer { close(f) }
        // Hors du cache de macOS : vérifier 10 Go ne doit pas en chasser les fichiers des autres apps.
        _ = fcntl(f, F_NOCACHE, 1)
        let m = UnsafeMutableRawPointer.allocate(byteCount: morceau, alignment: 16_384)
        defer { m.deallocate() }
        var contexte = SHA256()
        while true {
            let n = read(f, m, morceau)
            if n < 0 { if errno == EINTR { continue }; throw POSIXError(.init(rawValue: errno) ?? .EIO) }
            if n == 0 { break }
            contexte.update(bufferPointer: UnsafeRawBufferPointer(start: m, count: n))
        }
        return contexte.finalize().map { String(format: "%02x", $0) }.joined()
    }
}
