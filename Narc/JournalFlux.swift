//  JournalFlux.swift
//  Narc, le bout du canal qui vit DANS l'extension, donc en racine.
//
//  Décision du 9 septembre 2026, modification de D26 : le message « voici un flux » ne passe
//  pas par XPC mais par un fichier. La racine écrit, l'utilisateur lit, jamais l'inverse.
//  Le dossier et les fichiers appartiennent à root et sont lisibles par tous : ce que l'app
//  lit est donc ce que la racine a écrit, et rien d'autre ne peut y écrire sans la racine.
//
//  Ce fichier ne lit rien, ne décode rien, n'accepte rien. Il ajoute des lignes.

import Foundation
import os

nonisolated final class JournalFlux: @unchecked Sendable {

    private static let journal = Logger(subsystem: "com.emm.Vigyl", category: "Narc")

    static let dossier = "/Library/Application Support/Vigyl/Narc"

    /// Garde les fichiers de ce nombre de jours, puis les supprime. 3 : l'app les replie dans
    /// son journal chaîné à chaque battement, elle n'a jamais besoin de plus d'une journée en
    /// arrière ; deux de marge couvrent un Mac éteint un week end.
    static let joursConservés = 3

    /// Toutes les écritures passent ici, dans l'ordre. handleNewFlow est sur le chemin du
    /// réseau : il dépose et rend la main, l'écriture se fait derrière.
    private let file = DispatchQueue(label: "com.emm.Vigyl.Narc.flux", qos: .utility)
    private var descripteur: Int32 = -1
    private var jourOuvert = ""

    /// Un jour = un fichier. Le nom est la date, rien d'autre, pour que la purge se fasse par
    /// comparaison de chaînes sans lire le contenu.
    private static let formatJour: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = .current
        return f
    }()

    // MARK: Écriture

    func ajoute(horodatage: Double, sortant: Bool, application: String,
                adresse: String, port: Int, protocole: Int, bloqué: Bool) {
        écrisLigne(horodatage: horodatage, genre: sortant ? "S" : "E", application: application,
                   adresse: adresse, port: port, protocole: protocole, verdict: bloqué ? "B" : "A",
                   entrants: 0, sortants: 0)
    }

    func ajouteOctets(horodatage: Double, application: String, adresse: String, port: Int,
                      protocole: Int, entrants: Int, sortants: Int) {
        écrisLigne(horodatage: horodatage, genre: "O", application: application,
                   adresse: adresse, port: port, protocole: protocole, verdict: "A",
                   entrants: entrants, sortants: sortants)
    }

    func ajouteDiagnostic(genre: String, application: String, valeur1: Int, valeur2: Int) {
        écrisLigne(horodatage: Date().timeIntervalSince1970, genre: genre, application: application,
                   adresse: "", port: 0, protocole: 0, verdict: "A",
                   entrants: valeur1, sortants: valeur2)
    }

    /// Genre I, ajouté le 17 septembre 2026 : qui a RÉELLEMENT ouvert la connexion. Observation
    /// seule, aucune règle ne s'en sert. Le champ d'adresse porte le chemin du processus, suivi
    /// de « POUR » et du chemin de l'application quand les deux diffèrent, c'est à dire quand un
    /// service système travaille pour une application. Octets entrants : 1 si les deux diffèrent,
    /// 0 sinon, pour que l'app le lise sans découper la phrase.
    func ajouteIdentité(application: String, cheminProcessus: String,
                        cheminApplication: String, différent: Bool) {
        let texte: String
        if différent {
            texte = "\(cheminProcessus) POUR \(cheminApplication)"
        } else {
            texte = cheminProcessus.isEmpty ? cheminApplication : cheminProcessus
        }
        écrisLigne(horodatage: Date().timeIntervalSince1970, genre: "I", application: application,
                   adresse: texte, port: 0, protocole: 0, verdict: "A",
                   entrants: différent ? 1 : 0, sortants: 0)
    }

    /// Genre G, ajouté le 17 septembre 2026 : « cet émetteur appartient à cette application ».
    /// Une ligne par paire nouvelle, et seulement quand les deux diffèrent. Sans elle, l'app
    /// compte les flux d'un assistant sous l'assistant, alors que la règle porte sur
    /// l'application : mesuré le 17 septembre, « 0 flux coupé(s) » annoncé pendant que
    /// l'extension en coupait onze.
    /// Genre N, ajouté le 17 septembre 2026 : le nom d'hôte que le SYSTÈME a déjà attaché au
    /// flux, sans aucun proxy DNS. `NEFilterSocketFlow.remoteHostname`, macOS 11 et suivants,
    /// « only populated for flows originating from create-by-name APIs like URLSession or
    /// Network » (documentation d'Apple, lue le 17 septembre 2026). Un programme qui résout lui
    /// même puis se connecte à une adresse n'en a donc pas, et c'est justement la part qu'il faut
    /// mesurer avant de décider si un proxy DNS est nécessaire.
    func ajouteNom(application: String, nom: String, adresse: String, port: Int,
                   nommés: Int, vus: Int) {
        écrisLigne(horodatage: Date().timeIntervalSince1970, genre: "N", application: application,
                   adresse: "\(nom) POUR \(adresse)", port: port, protocole: 0, verdict: "A",
                   entrants: nommés, sortants: vus)
    }

    func ajouteCoupure(application: String, adresse: String, port: Int, protocole: Int) {
        écrisLigne(horodatage: Date().timeIntervalSince1970, genre: "C", application: application,
                   adresse: adresse, port: port, protocole: protocole, verdict: "B",
                   entrants: 0, sortants: 0)
    }

    func ajouteGroupe(application: String, englobante: String) {
        écrisLigne(horodatage: Date().timeIntervalSince1970, genre: "G", application: application,
                   adresse: englobante, port: 0, protocole: 0, verdict: "A",
                   entrants: 0, sortants: 0)
    }

    private func écrisLigne(horodatage: Double, genre: String, application: String, adresse: String,
                            port: Int, protocole: Int, verdict: String, entrants: Int, sortants: Int) {
        let ligne = [
            String(format: "%.3f", horodatage),
            genre,
            Self.propre(application),
            Self.propre(adresse),
            String(port),
            String(protocole),
            verdict,
            String(entrants),
            String(sortants)
        ].joined(separator: "\t") + "\n"
        file.async { [self] in écris(ligne, jour: Self.formatJour.string(from: Date(timeIntervalSince1970: horodatage))) }
    }

    private static func propre(_ s: String) -> String {
        s.replacingOccurrences(of: "\t", with: " ").replacingOccurrences(of: "\n", with: " ")
    }

    /// Sur la file, jamais ailleurs.
    private func écris(_ ligne: String, jour: String) {
        if jour != jourOuvert { ouvre(jour) }
        guard descripteur >= 0 else { return }
        ligne.utf8CString.withUnsafeBufferPointer { tampon in
            // -1 : on n'écrit pas le zéro terminal de la chaîne C.
            let n = write(descripteur, tampon.baseAddress, tampon.count - 1)
            if n < 0 {
                Self.journal.error("écriture du flux refusée, errno \(errno, privacy: .public)")
            }
        }
    }

    private func ouvre(_ jour: String) {
        if descripteur >= 0 { close(descripteur); descripteur = -1 }
        // 0o755 sur le dossier, 0o644 sur le fichier : la racine écrit, tout le monde lit,
        // personne d'autre n'écrit. C'est la propriété qui rend ce canal digne de confiance.
        do {
            try FileManager.default.createDirectory(atPath: Self.dossier, withIntermediateDirectories: true,
                                                    attributes: [.posixPermissions: 0o755])
        } catch {
            Self.journal.error("dossier des flux impossible à créer : \(error.localizedDescription, privacy: .public)")
            return
        }
        let chemin = "\(Self.dossier)/\(jour).tsv"
        descripteur = open(chemin, O_WRONLY | O_APPEND | O_CREAT, 0o644)
        if descripteur < 0 {
            Self.journal.error("fichier des flux impossible à ouvrir, errno \(errno, privacy: .public)")
            return
        }
        jourOuvert = jour
        Self.journal.notice("flux écrits dans \(chemin, privacy: .public)")
        purge(avant: jour)
    }

    /// Supprime les fichiers plus vieux que `joursConservés`. Comparaison de noms : un nom
    /// de la forme yyyy-MM-dd se trie comme une date.
    private func purge(avant jour: String) {
        guard let limiteDate = Calendar.current.date(byAdding: .day, value: -Self.joursConservés, to: Date()) else { return }
        let limite = Self.formatJour.string(from: limiteDate)
        guard let noms = try? FileManager.default.contentsOfDirectory(atPath: Self.dossier) else { return }
        for nom in noms where nom.hasSuffix(".tsv") && String(nom.dropLast(4)) < limite {
            // try? admis ici : une purge qui échoue laisse un fichier de plus, elle ne casse rien.
            try? FileManager.default.removeItem(atPath: "\(Self.dossier)/\(nom)")
        }
    }
}
