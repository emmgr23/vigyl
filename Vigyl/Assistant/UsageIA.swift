//  UsageIA.swift
//  Vigyl
//
//  Ce que chaque connexion a réellement consommé, jour par jour. C'est un COMPTEUR de faits, pas une
//  estimation : les jetons viennent de ce que le fournisseur a répondu quand il le dit, et la ligne
//  le précise sinon. Le coût, lui, est toujours une estimation, et il est affiché comme telle.
//
//  Règle du projet appliquée ici : un chiffre s'affiche avec sa couverture. Un jour sans appel n'est
//  pas un jour à zéro dépense, c'est un jour sans appel, et les deux se distinguent.

import Foundation

/// Une journée d'usage pour une connexion.
nonisolated struct JournéeUsage: Codable, Sendable, Identifiable, Equatable {
    /// La date à minuit, heure locale. Sert de clé.
    var jour: Date
    var requêtes: Int = 0
    var jetonsEntrée: Int = 0
    var jetonsSortie: Int = 0
    /// Sous ensemble de `jetonsEntrée` facturé au tarif du cache.
    var jetonsEntréeEnCache: Int = 0
    var erreurs: Int = 0
    /// Vrai si au moins un appel du jour a rendu ses compteurs de jetons. Sinon les jetons sont
    /// une estimation locale, et l'interface doit le dire.
    var jetonsRapportésParLeFournisseur: Bool = false

    var id: Date { jour }
    var jetonsTotaux: Int { jetonsEntrée + jetonsSortie }
}

/// L'usage d'une connexion sur la fenêtre gardée.
nonisolated struct UsageConnexion: Codable, Sendable, Equatable {
    var connexion: UUID
    var journées: [JournéeUsage] = []
    var depuis: Date = Date()

    /// 120 jours. C'était 30, et 30 jours ne permettent pas une vue « par mois » : le sélecteur
    /// aurait affiché une barre et demie en prétendant montrer des mois. Une journée d'usage pèse
    /// quelques dizaines d'octets, donc quatre mois d'historique ne coûtent rien.
    /// Les journées déjà écrites ne sont pas perdues : l'élagage ne fait que garder plus longtemps.
    static let joursGardés = 120

    func journéesRécentes(maintenant: Date, calendrier: Calendar = .current) -> [JournéeUsage] {
        guard let début = calendrier.date(byAdding: .day, value: -(Self.joursGardés - 1),
                                          to: calendrier.startOfDay(for: maintenant)) else { return journées }
        return journées.filter { $0.jour >= début }.sorted { $0.jour < $1.jour }
    }

    var requêtesTotales: Int { journées.reduce(0) { $0 + $1.requêtes } }
    var jetonsEntréeTotaux: Int { journées.reduce(0) { $0 + $1.jetonsEntrée } }
    var jetonsSortieTotaux: Int { journées.reduce(0) { $0 + $1.jetonsSortie } }
    var jetonsEnCacheTotaux: Int { journées.reduce(0) { $0 + $1.jetonsEntréeEnCache } }
    var jetonsTotaux: Int { jetonsEntréeTotaux + jetonsSortieTotaux }

    /// Coût estimé, ou nil si la connexion n'a pas de tarif renseigné. On ne devine pas un prix :
    /// sans tarif, il n'y a pas de coût affiché, et l'interface dit pourquoi.
    func coûtEstimé(_ c: ConnexionIA) -> Double? {
        guard let entrée = c.prixEntrée, let sortie = c.prixSortie else { return nil }
        let cache = c.prixEntréeEnCacheEffectif ?? entrée
        let pleinTarif = max(0, jetonsEntréeTotaux - jetonsEnCacheTotaux)
        // Les tarifs sont au million de jetons.
        let million = 1_000_000.0
        return Double(pleinTarif) / million * entrée
            + Double(jetonsEnCacheTotaux) / million * cache
            + Double(jetonsSortieTotaux) / million * sortie
    }

    /// Ajoute un appel. `jetonsRapportés` distingue un compteur venu du fournisseur d'une estimation.
    mutating func ajoute(entrée: Int, sortie: Int, enCache: Int, erreur: Bool,
                         jetonsRapportés: Bool, maintenant: Date, calendrier: Calendar = .current) {
        let jour = calendrier.startOfDay(for: maintenant)
        if let i = journées.firstIndex(where: { $0.jour == jour }) {
            journées[i].requêtes += 1
            journées[i].jetonsEntrée += entrée
            journées[i].jetonsSortie += sortie
            journées[i].jetonsEntréeEnCache += enCache
            if erreur { journées[i].erreurs += 1 }
            if jetonsRapportés { journées[i].jetonsRapportésParLeFournisseur = true }
        } else {
            journées.append(JournéeUsage(jour: jour, requêtes: 1, jetonsEntrée: entrée,
                                         jetonsSortie: sortie, jetonsEntréeEnCache: enCache,
                                         erreurs: erreur ? 1 : 0,
                                         jetonsRapportésParLeFournisseur: jetonsRapportés))
        }
        élague(maintenant: maintenant, calendrier: calendrier)
    }

    /// Jette ce qui sort de la fenêtre. Le compteur d'usage n'est pas une archive.
    private mutating func élague(maintenant: Date, calendrier: Calendar) {
        guard let limite = calendrier.date(byAdding: .day, value: -(Self.joursGardés - 1),
                                           to: calendrier.startOfDay(for: maintenant)) else { return }
        journées.removeAll { $0.jour < limite }
    }

    /// Combien de requêtes aujourd'hui, pour le plafond journalier.
    func requêtesDuJour(maintenant: Date, calendrier: Calendar = .current) -> Int {
        let jour = calendrier.startOfDay(for: maintenant)
        return journées.first { $0.jour == jour }?.requêtes ?? 0
    }
}

/// Le fichier d'usage, une entrée par connexion.
nonisolated struct FichierUsage: Codable, Sendable {
    var usages: [UsageConnexion] = []

    static func lis(depuis url: URL) throws -> FichierUsage {
        guard FileManager.default.fileExists(atPath: url.path) else { return FichierUsage() }
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        do { return try d.decode(FichierUsage.self, from: Data(contentsOf: url)) }
        catch { throw ErreurJournal.lecture(chemin: url.lastPathComponent, détail: String(describing: error)) }
    }

    func écris(dans url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                                                withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        e.dateEncodingStrategy = .iso8601
        try Coffre.remplacer(try e.encode(self), à: url)
    }
}
