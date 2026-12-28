//  Débogage.swift
//  Vigyl

import Foundation

actor JournalDébogage {
    nonisolated let dossier: URL
    private let horloge: any Horloge
    private var descripteur: Int32 = -1
    private var jourOuvert = ""

    static let joursConservés = 5

    init(dossier: URL, horloge: any Horloge) {
        self.dossier = dossier
        self.horloge = horloge
    }

    static func nomDuJour(_ date: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        f.locale = Locale(identifier: "en_US_POSIX")
        return f.string(from: date)
    }

    static func horodatage(_ date: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss.SSS"
        f.locale = Locale(identifier: "en_US_POSIX")
        return f.string(from: date)
    }

    /// Écrit une ligne déjà formatée. Un échec est rendu à l'appelant, jamais avalé.
    func écris(_ ligne: String) throws {
        try ouvreFichierDuJour()
        var données = Data(ligne.utf8)
        données.append(0x0A)
        let écrit = données.withUnsafeBytes { write(descripteur, $0.baseAddress, $0.count) }
        guard écrit == données.count else { throw ErreurJournal.écriture(errno: errno) }
    }

    private func ouvreFichierDuJour() throws {
        try FileManager.default.createDirectory(at: dossier, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let jour = Self.nomDuJour(horloge.maintenant())
        guard jour != jourOuvert || descripteur < 0 else { return }
        if descripteur >= 0 { close(descripteur) }
        let chemin = dossier.appendingPathComponent("\(jour).log").path
        let fd = open(chemin, O_WRONLY | O_APPEND | O_CREAT, 0o600)
        guard fd >= 0 else { throw ErreurJournal.ouverture(chemin: chemin, errno: errno) }
        descripteur = fd
        jourOuvert = jour
        try élague()
    }

    /// Les jours disponibles sur le disque, du plus récent au plus ancien, aujourd'hui exclu.
    func joursPassés() throws -> [String] {
        let aujourdHui = Self.nomDuJour(horloge.maintenant())
        return try fichiers().map { $0.deletingPathExtension().lastPathComponent }
            .filter { $0 != aujourdHui }
            .sorted(by: >)
    }

    func contenu(duJour jour: String) throws -> String {
        let url = dossier.appendingPathComponent("\(jour).log")
        guard FileManager.default.fileExists(atPath: url.path) else { return "" }
        return try String(contentsOf: url, encoding: .utf8)
    }

    private func fichiers() throws -> [URL] {
        try FileManager.default.contentsOfDirectory(at: dossier, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "log" }
    }

    /// Supprime les fichiers au delà de la rétention. Le nom du fichier est sa date, le tri suffit.
    private func élague() throws {
        let noms = try fichiers().sorted { $0.lastPathComponent > $1.lastPathComponent }
        for fichier in noms.dropFirst(Self.joursConservés) {
            try FileManager.default.removeItem(at: fichier)
        }
    }
}
