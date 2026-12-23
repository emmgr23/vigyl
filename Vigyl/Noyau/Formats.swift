//  Formats.swift
//  Vigyl
//
//  UN SEUL FORMATEUR D'OCTETS POUR TOUTE L'APPLICATION (D94).
//
//  Cinq copies d'un réglage sont cinq occasions de diverger, et elles avaient déjà divergé.

import Foundation

nonisolated enum Octets {
    private static let complet: ByteCountFormatter = {
        let f = ByteCountFormatter()
        f.countStyle = .binary
        return f
    }()

    /// Pour un débit : ni octet ni demi-octet, la plus petite unité est le kilo-octet. Sous les
    /// 1024 octets par seconde, un débit ne se lit pas, il clignote.
    private static let large: ByteCountFormatter = {
        let f = ByteCountFormatter()
        f.countStyle = .binary
        f.allowedUnits = [.useKB, .useMB, .useGB]
        // « 0 KB » et pas « Zero KB » : une colonne de chiffres ne prend pas de mot.
        f.allowsNonnumericFormatting = false
        return f
    }()

    /// ZÉRO S'ÉCRIT « 0 ». `ByteCountFormatter` rend « Zero KB », ou « Zéro Ko » une fois l'app
    /// déclarée en français, et les deux sont pires que le chiffre : dans une colonne de nombres
    /// alignés, un mot casse l'alignement ET la lecture. Le cas est traité ici, une fois, plutôt
    /// que dans chacune des cinq vues qui affichaient des octets.
    static func lisible(_ n: Int) -> String {
        n == 0 ? "0" : complet.string(fromByteCount: Int64(n))
    }

    static func débit(_ octetsParSeconde: Double) -> String {
        large.string(fromByteCount: Int64(max(0, octetsParSeconde)))
    }
}

/// LES NOMBRES, AVEC LEUR SÉPARATEUR DE MILLIERS. « 61957 » demande de compter les chiffres,
/// « 61 957 » se lit. Un seul endroit, comme pour les octets : c'est la règle R6.
nonisolated enum Nombre {
    static func lisible(_ n: Int) -> String {
        n.formatted(.number.locale(Langue.locale))
    }

    /// Compact au delà de 10 000, avec le séparateur décimal de la région. `String(format:)`
    /// écrivait un point décimal quelle que soit la région, faux en France.
    static func compact(_ n: Int) -> String {
        n < 10_000 ? lisible(n) : n.formatted(.number.notation(.compactName).precision(.fractionLength(1)).locale(Langue.locale))
    }
}
