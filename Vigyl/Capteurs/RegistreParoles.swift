//  RegistreParoles.swift
//  Vigyl, capteur 5 : la liste des applications que Narc a déjà entendues parler.
//
//  Le registre est sur disque, pas dans l'agrégat. L'agrégat ne connaît que le fichier du jour :
//  une application qui parle tous les matins à 9 h serait une nouveauté chaque matin.

import Foundation

/// Une application déjà entendue, et quand.
nonisolated struct ApplicationEntendue: Codable, Sendable {
    let identifiant: String
    var premièreParole: Date
    var dernièreParole: Date
}

/// Le registre persisté. Un échec de lecture n'est jamais un registre vide (règle 1) : sans
/// registre, Narc se tait au lieu d'annoncer 156 premières paroles.
nonisolated struct RegistrePersisté: Codable, Sendable {
    /// Version du schéma. 1 : première écriture, 18 septembre 2026.
    static let versionCourante = 1
    var version: Int?
    var crééLe: Date
    var applications: [ApplicationEntendue]
}

/// Ce qu'un passage a trouvé.
nonisolated struct PassageParoles: Sendable {
    /// Les applications jamais entendues jusqu'ici, inscrites par ce passage.
    var premières: [String] = []
    /// Vrai quand ce passage a posé la ligne de base : alors rien n'est une première parole.
    var ligneDeBase = false
}

actor RegistreParoles {
    static let banc = Banc(
        geste: String(localized: "Lancer une application qui n'a jamais eu accès au réseau sur ce Mac, et la laisser se connecter", comment: "Texte de Vigyl"),
        traceAttendue: String(localized: "Une notification unique « <nom> parle pour la première fois », une ligne de niveau 3 au journal chaîné, et la pastille « 1re fois » sur sa ligne dans Réseau", comment: "Texte de Vigyl")
    )

    static let applicationsMaximum = 5000

    let dossier: URL
    private let horloge: any Horloge
    private let fichier: URL
    private(set) var registre: RegistrePersisté?
    /// Pourquoi le registre n'a pas pu être lu, quand c'est le cas. D5 : un capteur aveugle le dit.
    private(set) var aveugle: String?

    init(dossier: URL, horloge: any Horloge) {
        self.dossier = dossier
        self.horloge = horloge
        fichier = dossier.appendingPathComponent("entendues.json")
    }

    /// Charge le registre. Fichier absent : le prochain passage posera la ligne de base.
    /// Fichier présent mais illisible : on n'écrase RIEN et on se déclare aveugle, sinon un
    /// fichier abîmé ferait sonner toutes les applications du Mac d'un coup.
    func charge() throws {
        try FileManager.default.createDirectory(at: dossier, withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        guard FileManager.default.fileExists(atPath: fichier.path) else {
            registre = nil
            return
        }
        let d = JSONDecoder(); d.dateDecodingStrategy = .millisecondsSince1970
        do { registre = try d.decode(RegistrePersisté.self, from: Data(contentsOf: fichier)) }
        catch {
            aveugle = String(describing: error)
            throw ErreurJournal.lecture(chemin: fichier.lastPathComponent, détail: String(describing: error))
        }
    }

    /// Vrai quand le registre n'existe pas encore : le premier passage est une ligne de base.
    var sansLigneDeBase: Bool { registre == nil && aveugle == nil }

    /// Les identifiants que le registre ne connaît pas. Lecture seule, rien n'est inscrit : le
    /// sursis d'un relevé se décide au dessus, dans Vigie.
    func inconnues(parmi identifiants: Set<String>) -> Set<String> {
        guard let registre else { return [] }   // aveugle ou sans ligne de base : on n'accuse personne
        let connues = Set(registre.applications.map(\.identifiant))
        return identifiants.subtracting(connues)
    }

    /// Inscrit ce qui a été entendu. Les identifiants déjà connus voient seulement leur dernière
    /// parole avancer. Rend ce qui était nouveau, dans l'ordre alphabétique pour que deux passages
    /// identiques donnent deux journaux identiques.
    @discardableResult
    func inscris(_ identifiants: Set<String>, maintenant: Date) throws -> PassageParoles {
        guard aveugle == nil else { return PassageParoles() }
        var passage = PassageParoles()
        guard var courant = registre else {
            // Ligne de base : ce qui parle aujourd'hui est connu, daté d'aujourd'hui, et ne sonne pas.
            let base = RegistrePersisté(
                version: RegistrePersisté.versionCourante, crééLe: maintenant,
                applications: identifiants.sorted().map {
                    ApplicationEntendue(identifiant: $0, premièreParole: maintenant, dernièreParole: maintenant)
                })
            try persiste(base)
            passage.ligneDeBase = true
            return passage
        }

        var par = Dictionary(courant.applications.map { ($0.identifiant, $0) }, uniquingKeysWith: { a, _ in a })
        for identifiant in identifiants.sorted() {
            if var connue = par[identifiant] {
                connue.dernièreParole = maintenant
                par[identifiant] = connue
            } else {
                par[identifiant] = ApplicationEntendue(identifiant: identifiant, premièreParole: maintenant,
                                                       dernièreParole: maintenant)
                passage.premières.append(identifiant)
            }
        }
        var liste = par.values.sorted { $0.identifiant < $1.identifiant }
        if liste.count > Self.applicationsMaximum {
            let àSortir = liste.count - Self.applicationsMaximum
            let plusAnciennes = Set(liste.sorted { $0.dernièreParole < $1.dernièreParole }
                .prefix(àSortir).map(\.identifiant))
            liste.removeAll { plusAnciennes.contains($0.identifiant) }
        }
        courant.applications = liste
        try persiste(courant)
        return passage
    }

    /// Avance la dernière parole des applications DÉJÀ connues. N'en inscrit aucune : c'est le
    /// sursis, au dessus, qui décide d'une inscription. Sert à l'oubli du plus ancien : sans elle,
    /// une application entendue tous les jours garderait la date de sa première parole et sortirait
    /// du registre avant une application entendue une fois il y a un an.
    func rafraîchis(_ identifiants: Set<String>, maintenant: Date) throws {
        guard aveugle == nil, var courant = registre else { return }
        var touché = false
        for i in courant.applications.indices where identifiants.contains(courant.applications[i].identifiant) {
            courant.applications[i].dernièreParole = maintenant
            touché = true
        }
        guard touché else { return }
        try persiste(courant)
    }

    /// La première parole d'une application, si le registre la connaît. C'est ce qui permet à
    /// l'interface de dire « 1re fois » aujourd'hui sans le redire demain.
    func premièreParole(de identifiant: String) -> Date? {
        registre?.applications.first { $0.identifiant == identifiant }?.premièreParole
    }

    /// Toutes les premières paroles connues, pour l'interface. Une copie, pas la table.
    func premièresParoles() -> [String: Date] {
        guard let registre else { return [:] }
        return Dictionary(registre.applications.map { ($0.identifiant, $0.premièreParole) }, uniquingKeysWith: { a, _ in a })
    }

    var compte: Int { registre?.applications.count ?? 0 }

    private func persiste(_ r: RegistrePersisté) throws {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        e.dateEncodingStrategy = .millisecondsSince1970
        try Coffre.remplacer(try e.encode(r), à: fichier)
        registre = r
    }
}
