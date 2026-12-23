//  Journal.swift
//  Vigyl
//
//  Le journal est en ajout seul, chaîné par empreinte (D9). Une ligne JSON par relevé,
//  un fichier par jour, un descripteur ouvert avec O_APPEND, ce qui est le seul vrai
//  ajout seul, une FileHandle(forWritingTo:) ne l'étant pas.
//  Chaque ligne porte l'empreinte SHA-256 de la précédente. On vise l'irréfutable,
//  pas l'inviolable : une ligne effacée ou modifiée casse la chaîne, et Vigyl dit laquelle.

import Foundation
import CryptoKit

nonisolated enum ErreurJournal: Error, Sendable {
    case ouverture(chemin: String, errno: Int32)
    case écriture(errno: Int32)
    case synchronisation(errno: Int32)
    case encodage(String)
    case lecture(chemin: String, détail: String)
    case autreÉcrivain(chemin: String)
}

/// Résultat d'une vérification de chaîne. Un défaut est nommé, jamais résumé en booléen seul.
nonisolated struct IntégritéChaîne: Sendable, Equatable {
    let vérifiéeLe: Date
    let fichiers: Int
    let lignes: Int
    let premièreCassée: Cassure?
    let tête: String

    var intacte: Bool { premièreCassée == nil }

    nonisolated struct Cassure: Sendable, Equatable {
        let fichier: String
        let numéroLigne: Int
        let attendue: String
        let trouvée: String
    }
}

/// Un acteur, parce que cinq capteurs et l'extension y écrivent, et qu'en
/// Swift 6 une classe partagée sans isolation ne compile pas.
/// Un échec jette. Il ne renvoie jamais un succès silencieux.
actor Journal {
    private let dossier: URL
    private let horloge: any Horloge
    private var descripteur: Int32 = -1
    private var verrou: Int32 = -1
    private var jourOuvert: String = ""
    /// Empreinte de la dernière ligne écrite. « genèse » avant la toute première.
    private(set) var tête: String = Journal.genèse

    /// Rétention du journal. 90 parce qu'au delà une compromission non détectée
    /// l'est devenue définitivement.
    static let rétentionJours = 90
    static let genèse = "genèse"

    private let encodeur: JSONEncoder = {
        let e = JSONEncoder()
        // Tri des clés : la même ligne doit produire la même empreinte sur toute machine.
        e.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        e.dateEncodingStrategy = .millisecondsSince1970
        return e
    }()

    private let décodeur: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .millisecondsSince1970
        return d
    }()

    init(dossier: URL, horloge: any Horloge) {
        self.dossier = dossier
        self.horloge = horloge
    }

    // MARK: Ouverture

    /// Ouvre le journal et retrouve la tête de chaîne depuis le disque.
    /// La tête est relue depuis la dernière ligne du dernier fichier, jamais depuis un compteur à part (D30).
    func ouvre() throws {
        try FileManager.default.createDirectory(at: dossier, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try prendsLeVerrou()
        tête = try têteDepuisLeDisque()
        try ouvreFichierDuJour()
    }

    /// Un seul écrivain par journal. Incident du 5 septembre 2026 : une deuxième instance lancée
    /// par un extrait de code Xcode a écrit dans le même fichier, chaque instance avec sa propre
    /// tête en mémoire, et la chaîne a cassé à la ligne 217. Le verrou est un flock exclusif,
    /// libéré par le noyau à la mort du processus : un plantage ne laisse jamais un verrou orphelin.
    private func prendsLeVerrou() throws {
        let chemin = dossier.appendingPathComponent(".verrou").path
        let fd = open(chemin, O_WRONLY | O_CREAT, 0o600)
        guard fd >= 0 else { throw ErreurJournal.ouverture(chemin: chemin, errno: errno) }
        guard flock(fd, LOCK_EX | LOCK_NB) == 0 else {
            close(fd)
            throw ErreurJournal.autreÉcrivain(chemin: chemin)
        }
        verrou = fd
    }

    private func nomDuJour(_ date: Date) -> String {
        // Le nom du fichier est la date UTC, pour que deux machines ne se disputent pas un fuseau.
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        f.timeZone = TimeZone(identifier: "UTC")
        f.locale = Locale(identifier: "en_US_POSIX")
        return f.string(from: date)
    }

    private func ouvreFichierDuJour() throws {
        let jour = nomDuJour(horloge.maintenant())
        guard jour != jourOuvert || descripteur < 0 else { return }
        if descripteur >= 0 { close(descripteur) }
        let chemin = dossier.appendingPathComponent("\(jour).jsonl").path
        // O_APPEND : chaque write est atomiquement en fin de fichier, quel que soit l'écrivain.
        // 0o600 : le journal est une carte de ta vie, lisible par toi seul.
        let fd = open(chemin, O_WRONLY | O_APPEND | O_CREAT, 0o600)
        guard fd >= 0 else { throw ErreurJournal.ouverture(chemin: chemin, errno: errno) }
        descripteur = fd
        jourOuvert = jour
    }

    private func fichiersTriés() throws -> [URL] {
        let contenu = try FileManager.default.contentsOfDirectory(at: dossier, includingPropertiesForKeys: nil)
        return contenu
            .filter { $0.pathExtension == "jsonl" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    private func têteDepuisLeDisque() throws -> String {
        guard let dernier = try fichiersTriés().last else { return Journal.genèse }
        let données = try Data(contentsOf: dernier)
        guard let dernièreLigne = données.split(separator: 0x0A).last(where: { !$0.isEmpty }) else {
            return Journal.genèse
        }
        return Journal.empreinte(dernièreLigne)
    }

    // MARK: Écriture

    /// Fabrique le relevé, l'écrit, le synchronise, avance la tête. Dans cet ordre.
    @discardableResult
    func ajoute(_ constat: Constat) throws -> Relevé {
        // Sans verrou, on n'écrit pas : écrire sans être seul casserait la chaîne (D9).
        guard verrou >= 0 else { throw ErreurJournal.autreÉcrivain(chemin: dossier.path) }
        try ouvreFichierDuJour()
        let relevé = Relevé(
            id: UUID(),
            date: horloge.maintenant(),
            capteur: constat.capteur,
            sujet: constat.sujet,
            trace: constat.trace,
            intention: constat.intention,
            niveau: constat.niveau,
            empreintePrécédente: tête
        )
        let ligne: Data
        do { ligne = try encodeur.encode(relevé) } catch { throw ErreurJournal.encodage(String(describing: error)) }

        var tampon = ligne
        tampon.append(0x0A)
        let écrit = tampon.withUnsafeBytes { write(descripteur, $0.baseAddress, $0.count) }
        guard écrit == tampon.count else { throw ErreurJournal.écriture(errno: errno) }
        // F_FULLFSYNC et non fsync : sur APFS, seul le premier attend le disque.
        guard fcntl(descripteur, F_FULLFSYNC) == 0 else { throw ErreurJournal.synchronisation(errno: errno) }

        tête = Journal.empreinte(ligne)
        return relevé
    }

    // MARK: Lecture

    /// Les derniers relevés, du plus récent au plus ancien. Lecture depuis le disque, jamais depuis un cache.
    func derniers(_ nombre: Int) throws -> [Relevé] {
        var résultat: [Relevé] = []
        for fichier in try fichiersTriés().reversed() {
            let données = try Data(contentsOf: fichier)
            for ligne in données.split(separator: 0x0A).reversed() where !ligne.isEmpty {
                do { résultat.append(try décodeur.decode(Relevé.self, from: ligne)) }
                catch { throw ErreurJournal.lecture(chemin: fichier.lastPathComponent, détail: String(describing: error)) }
                if résultat.count >= nombre { return résultat }
            }
        }
        return résultat
    }

    /// LES FAITS DU JOURNAL DE BORD, lus HORS de l'acteur. `derniers(500)` ne couvre qu'environ
    /// 80 minutes : un battement toutes les 10 secondes, soit 8 640 lignes par jour, remplit les 500
    /// places presque à lui seul. Le journal de bord veut revenir sur une alerte de la semaine
    /// dernière, donc il saute les battements AVANT de décoder, sur les octets bruts. Lu hors de
    /// l'acteur : `vérifie()` l'a montré, monopoliser l'acteur retarde la date des constats
    /// qui attendent derrière. Une ligne en cours d'écriture (sans saut de ligne final) est
    /// laissée : c'est la seule qui puisse être incomplète, l'écriture se fait par `O_APPEND`.
    nonisolated static func faits(dans dossier: URL, jours: Int, maximum: Int) throws -> [Relevé] {
        let décodeur = JSONDecoder()
        décodeur.dateDecodingStrategy = .millisecondsSince1970
        // Les clés sont triées et sans espace (`encodeur`), la forme est donc fixe.
        let battement = Data(#""trace":"battement""#.utf8)
        let fichiers = try FileManager.default.contentsOfDirectory(at: dossier, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "jsonl" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
        var résultat: [Relevé] = []
        for fichier in fichiers.suffix(jours).reversed() {
            var données = try Data(contentsOf: fichier)
            if let fin = données.lastIndex(of: 0x0A), fin < données.endIndex - 1 { données = données[...fin] }
            for ligne in données.split(separator: 0x0A).reversed() where !ligne.isEmpty {
                if ligne.range(of: battement) != nil { continue }
                do { résultat.append(try décodeur.decode(Relevé.self, from: ligne)) }
                catch { throw ErreurJournal.lecture(chemin: fichier.lastPathComponent, détail: String(describing: error)) }
                if résultat.count >= maximum { return résultat }
            }
        }
        return résultat
    }

    /// Recalcule toute la chaîne depuis le disque. Coût linéaire en nombre de lignes,
    /// lancé au démarrage et une fois par jour, hors de l'acteur principal.
    func vérifie() throws -> IntégritéChaîne {
        var attendue = Journal.genèse
        var lignes = 0
        var cassure: IntégritéChaîne.Cassure?
        let fichiers = try fichiersTriés()
        boucle: for fichier in fichiers {
            let données = try Data(contentsOf: fichier)
            var numéro = 0
            for ligne in données.split(separator: 0x0A) where !ligne.isEmpty {
                numéro += 1
                lignes += 1
                let relevé: Relevé
                do { relevé = try décodeur.decode(Relevé.self, from: ligne) }
                catch { throw ErreurJournal.lecture(chemin: fichier.lastPathComponent, détail: String(describing: error)) }
                if relevé.empreintePrécédente != attendue {
                    cassure = .init(fichier: fichier.lastPathComponent, numéroLigne: numéro, attendue: attendue, trouvée: relevé.empreintePrécédente)
                    break boucle
                }
                attendue = Journal.empreinte(ligne)
            }
        }
        return IntégritéChaîne(vérifiéeLe: horloge.maintenant(), fichiers: fichiers.count, lignes: lignes, premièreCassée: cassure, tête: attendue)
    }

    #if DEBUG
    /// Outil de développement : réécrit toute la chaîne dans l'ordre physique des lignes, en ne
    /// changeant que l'empreinte précédente de chacune. Le contenu des relevés est intact.
    /// Écrit à côté puis remplace, fichier par fichier, sous le verrou que cet acteur détient.
    /// N'existe pas en Release : en production, une chaîne cassée est un fait, pas un défaut à cacher.
    func rechaîne() throws -> IntégritéChaîne {
        var précédente = Journal.genèse
        for fichier in try fichiersTriés() {
            let données = try Data(contentsOf: fichier)
            var sortie = Data()
            for ligne in données.split(separator: 0x0A) where !ligne.isEmpty {
                let ancien: Relevé
                do { ancien = try décodeur.decode(Relevé.self, from: ligne) }
                catch { throw ErreurJournal.lecture(chemin: fichier.lastPathComponent, détail: String(describing: error)) }
                let neuf = Relevé(id: ancien.id, date: ancien.date, capteur: ancien.capteur, sujet: ancien.sujet,
                                  trace: ancien.trace, intention: ancien.intention, niveau: ancien.niveau,
                                  empreintePrécédente: précédente)
                let encodé: Data
                do { encodé = try encodeur.encode(neuf) } catch { throw ErreurJournal.encodage(String(describing: error)) }
                sortie.append(encodé)
                sortie.append(0x0A)
                précédente = Journal.empreinte(encodé)
            }
            try Coffre.remplacer(sortie, à: fichier)
        }
        // Le descripteur ouvert pointait sur l'ancien inode : on rouvre le fichier du jour.
        if descripteur >= 0 { close(descripteur); descripteur = -1 }
        jourOuvert = ""
        try ouvreFichierDuJour()
        tête = précédente
        return try vérifie()
    }
    #endif

    static func empreinte(_ données: Data) -> String {
        SHA256.hash(data: données).map { String(format: "%02x", $0) }.joined()
    }
}

/// Les réglages. Écrire à côté, synchroniser, remplacer. Jamais un fichier tronqué.
/// C'est la seule fonction de persistance de réglages du projet.
nonisolated enum Coffre {
    static func remplacer(_ données: Data, à destination: URL) throws {
        // Le dossier parent est créé ici, parce que c'est ici que tout le monde écrit (errno 2 payé le 5 septembre 2026).
        try FileManager.default.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let voisin = destination
            .deletingLastPathComponent()
            .appendingPathComponent(".\(destination.lastPathComponent).écriture")
        guard FileManager.default.createFile(atPath: voisin.path, contents: nil, attributes: [.posixPermissions: 0o600]) else {
            throw ErreurJournal.ouverture(chemin: voisin.path, errno: errno)
        }
        let poignée = try FileHandle(forWritingTo: voisin)
        defer { try? poignée.close() }   // fermeture seule : le seul try? admis du projet
        try poignée.write(contentsOf: données)
        try poignée.synchronize()
        _ = try FileManager.default.replaceItemAt(destination, withItemAt: voisin)
    }
}
