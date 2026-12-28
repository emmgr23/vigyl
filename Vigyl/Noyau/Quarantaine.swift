//  Quarantaine.swift
//  Vigyl
//
//  Neutraliser ne veut jamais dire supprimer. Un élément neutralisé est déplacé ici avec un
//  manifeste : chemin d'origine, date, motif, relevé qui l'a motivé. « Restaurer » le remet
//  exactement où il était. L'opération de suppression n'existe pas dans Vigyl.

import Foundation

nonisolated struct ÉlémentQuarantaine: Codable, Sendable, Identifiable, Equatable {
    var id: String { nom }
    let nom: String              // nom du fichier dans la quarantaine
    let origine: String          // chemin d'origine, restauré à l'identique
    let label: String?           // label launchd, pour bootstrap au retour
    let date: String
    let motif: String
    let relevé: UUID?
}

actor Quarantaine {
    let dossier: URL
    private let horloge: any Horloge

    init(dossier: URL, horloge: any Horloge) {
        self.dossier = dossier
        self.horloge = horloge
    }

    enum Erreur: Error, Sendable {
        case déjàPrésent(String)
        case manifesteIllisible(String, String)
        case bootout(Int32, String)
        case bootstrap(Int32, String)
    }

    /// Les éléments en quarantaine, lus depuis leurs manifestes. Un manifeste illisible jette :
    /// on ne montre pas une quarantaine partielle comme si elle était complète.
    func liste() throws -> [ÉlémentQuarantaine] {
        guard FileManager.default.fileExists(atPath: dossier.path) else { return [] }
        let fichiers = try FileManager.default.contentsOfDirectory(at: dossier, includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.hasSuffix(".manifeste.json") }
        let décodeur = JSONDecoder()
        return try fichiers.map { url in
            do {
                // Les manifestes du banc M8 n'ont que origine, date et motif : on les lit aussi.
                let brut = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any] ?? [:]
                let nom = url.lastPathComponent.replacingOccurrences(of: ".manifeste.json", with: "") + ".plist"
                if let complet = try? décodeur.decode(ÉlémentQuarantaine.self, from: Data(contentsOf: url)) { return complet }
                return ÉlémentQuarantaine(nom: nom, origine: brut["origine"] as? String ?? "?", label: brut["label"] as? String,
                                          date: brut["date"] as? String ?? "?", motif: brut["motif"] as? String ?? "?", relevé: nil)
            } catch {
                throw Erreur.manifesteIllisible(url.lastPathComponent, String(describing: error))
            }
        }.sorted { $0.date > $1.date }
    }

    /// Décharge l'agent (si c'est un agent de ta session) puis déplace le plist ici. Réversible par restaure.
    func neutralise(chemin: String, label: String?, motif: String, relevé: UUID?) async throws -> ÉlémentQuarantaine {
        try FileManager.default.createDirectory(at: dossier, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let origine = URL(fileURLWithPath: chemin)
        let destination = dossier.appendingPathComponent(origine.lastPathComponent)
        guard !FileManager.default.fileExists(atPath: destination.path) else { throw Erreur.déjàPrésent(destination.lastPathComponent) }

        if let label {
            // M8 : bootout gui/$UID/<label> décharge sans sudo. Code 113 = pas chargé, ce n'est pas un échec.
            let r = try await Commande.lance("/bin/launchctl", ["bootout", "gui/\(getuid())/\(label)"])
            guard r.code == 0 || r.code == 113 else { throw Erreur.bootout(r.code, r.sortieNettoyée) }
        }
        let élément = ÉlémentQuarantaine(nom: destination.lastPathComponent, origine: chemin, label: label,
                                         date: ISO8601DateFormatter().string(from: horloge.maintenant()), motif: motif, relevé: relevé)
        let enc = JSONEncoder(); enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        // Le manifeste D'ABORD : un fichier déplacé sans manifeste (disque plein, arrêt entre les
        // deux) était en quarantaine sans que Vigyl le montre, donc sans bouton « Restaurer ».
        try Coffre.remplacer(try enc.encode(élément), à: manifeste(pour: élément))
        do { try FileManager.default.moveItem(at: origine, to: destination) } catch {
            try? FileManager.default.removeItem(at: manifeste(pour: élément))
            throw error
        }
        return élément
    }

    /// Remet le fichier à son origine exacte et recharge l'agent s'il en était un.
    func restaure(_ élément: ÉlémentQuarantaine) async throws {
        let source = dossier.appendingPathComponent(élément.nom)
        let origine = URL(fileURLWithPath: élément.origine)
        try FileManager.default.createDirectory(at: origine.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.moveItem(at: source, to: origine)
        // Le fichier est rendu : le manifeste part tout de suite. Gardé jusqu'après launchctl, un
        // refus de launchctl laissait dans la liste un élément qui n'était plus en quarantaine.
        try FileManager.default.removeItem(at: manifeste(pour: élément))
        if élément.label != nil, élément.origine.hasPrefix(NSHomeDirectory() + "/Library/LaunchAgents/") {
            let r = try await Commande.lance("/bin/launchctl", ["bootstrap", "gui/\(getuid())", élément.origine])
            guard r.code == 0 else { throw Erreur.bootstrap(r.code, r.sortieNettoyée) }
        }
    }

    private func manifeste(pour élément: ÉlémentQuarantaine) -> URL {
        dossier.appendingPathComponent(élément.nom.replacingOccurrences(of: ".plist", with: "") + ".manifeste.json")
    }
}
