//  JournalFlux.swift
//  Narc, le bout du canal qui vit DANS l'extension, donc en racine.
//
//  Décision du 9 septembre 2026, modification de D26 : le message « voici un flux » ne passe
//  pas par XPC mais par un fichier. La racine écrit, l'utilisateur lit, jamais l'inverse.
//  Le dossier et les fichiers appartiennent à root : ce que l'app lit est donc ce que la racine a
//  écrit, et rien d'autre ne peut y écrire sans la racine. Lisibles par le compte assis devant le
//  Mac, et par lui seul, depuis la version 24 : voir `réserve`.
//
//  Ce fichier ne lit rien, ne décode rien, n'accepte rien. Il ajoute des lignes.

import Foundation
import os

/// L'identité d'un compte telle qu'une ACL la veut. Dans membership.h, que le module Darwin de Swift n'expose pas ; elle est dans
/// libSystem, déjà chargée.
@_silgen_name("mbr_uid_to_uuid") nonisolated private func mbr_uid_to_uuid(_ uid: uid_t, _ uuid: UnsafeMutablePointer<UInt8>) -> Int32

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
        file.async { [self] in écris(ligne, jour: jour(horodatage)) }
    }

    /// Le jour d'une ligne. Mettre une date en forme coûte plus que d'écrire la ligne, et il y en a cinquante par seconde un
    /// jour de torrent : le nom du jour est gardé 60 s, ou jusqu'à minuit. 60 s et pas la journée : un fuseau qui change.
    private var jourConnu = "", jourValable: ClosedRange<Double> = 0...0
    private func jour(_ t: Double) -> String {
        if jourValable.contains(t) { return jourConnu }
        let d = Date(timeIntervalSince1970: t)
        let matin = Calendar.current.startOfDay(for: d)
        let minuit = Calendar.current.date(byAdding: .day, value: 1, to: matin)?.timeIntervalSince1970 ?? t
        jourConnu = Self.formatJour.string(from: d)
        // 5 s en arrière : deux lignes déposées presque ensemble n'arrivent pas toujours dans l'ordre.
        jourValable = max(matin.timeIntervalSince1970, t - 5)...max(t, min(t + 60, minuit - 0.001))
        réserve()
        return jourConnu
    }

    /// QUI PEUT LIRE À QUI CE MAC PARLE : le compte assis devant, personne d'autre. Jusqu'à la version 23 ces fichiers étaient
    /// lisibles par tous les comptes du Mac, et ils disent chaque machine contactée, donc chaque site. Le compte ouvert se lit
    /// au propriétaire de /dev/console (0 à l'écran de connexion). Il reçoit une autorisation de lecture à son nom (ACL), PUIS
    /// seulement les autres la perdent : si l'autorisation échoue, le fichier reste comme avant plutôt que de rendre Vigyl aveugle.
    /// Rejoué toutes les 60 s au plus : une session peut changer de compte, et chacun garde la lecture de ce qu'il a vu.
    private var comptesAutorisés: [String: Set<uid_t>] = [:]
    private func réserve() {
        var s = stat()
        guard stat("/dev/console", &s) == 0, s.st_uid >= 500 else { return }   // 500 : le premier compte d'une personne sur macOS
        let noms = ((try? FileManager.default.contentsOfDirectory(atPath: Self.dossier)) ?? []).filter { $0.hasSuffix(".tsv") }
        comptesAutorisés = comptesAutorisés.filter { noms.contains($0.key) }
        for nom in noms where comptesAutorisés[nom]?.contains(s.st_uid) != true {
            let chemin = "\(Self.dossier)/\(nom)"
            guard Self.autorise(s.st_uid, chemin) else {
                Self.journal.error("lecture de \(nom, privacy: .public) non réservée, errno \(errno, privacy: .public)")
                continue
            }
            chmod(chemin, 0o600)
            comptesAutorisés[nom, default: []].insert(s.st_uid)
        }
    }

    /// Ajoute la lecture pour un compte, sans retirer celles qui y sont. Vrai seulement si le système l'a acceptée.
    static func autorise(_ uid: uid_t, _ chemin: String) -> Bool {
        var qui = uuid_t(0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)
        guard withUnsafeMutablePointer(to: &qui, { p in p.withMemoryRebound(to: UInt8.self, capacity: 16) { mbr_uid_to_uuid(uid, $0) } }) == 0 else { return false }
        var acl: acl_t? = acl_get_file(chemin, ACL_TYPE_EXTENDED) ?? acl_init(1)
        defer { if let acl { acl_free(UnsafeMutableRawPointer(acl)) } }
        var entrée: acl_entry_t?, droits: acl_permset_t?
        guard acl != nil, acl_create_entry(&acl, &entrée) == 0, let entrée,
              acl_set_tag_type(entrée, ACL_EXTENDED_ALLOW) == 0,
              withUnsafePointer(to: &qui, { acl_set_qualifier(entrée, $0) }) == 0,
              acl_get_permset(entrée, &droits) == 0, let droits,
              acl_add_perm(droits, ACL_READ_DATA) == 0, acl_set_permset(entrée, droits) == 0, let acl else { return false }
        return acl_set_file(chemin, ACL_TYPE_EXTENDED, acl) == 0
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
        // 0o755 sur le dossier, 0o644 sur un fichier qui naît : la racine écrit, personne d'autre n'écrit. C'est la
        // propriété qui rend ce canal digne de confiance. La lecture est réservée juste après, voir `réserve`.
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
        réserve()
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
