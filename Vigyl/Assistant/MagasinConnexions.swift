//  MagasinConnexions.swift
//  Vigyl
//
//  Il ne parle à AUCUN réseau. Ce fichier enregistre, relit, compte. Les appels aux modèles
//  viendront ailleurs, et ils passeront par ici pour être comptés.

import Foundation
import Observation

@MainActor
@Observable
final class MagasinConnexions {
    private(set) var connexions: [ConnexionIA] = []
    private(set) var usages: [UUID: UsageConnexion] = [:]
    private(set) var erreur: String?

    private let fichierConnexions: URL
    private let fichierUsage: URL
    private let horloge: any Horloge
    var journalise: ((String, String) -> Void)?

    init(racine: URL? = nil, horloge: any Horloge = HorlogeSystème()) {
        let base = racine ?? FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Vigyl", isDirectory: true)
        fichierConnexions = base.appendingPathComponent("Connexions/connexions.json")
        fichierUsage = base.appendingPathComponent("Connexions/usage.json")
        self.horloge = horloge
        relis()
    }

    // MARK: Lecture et écriture

    func relis() {
        do {
            connexions = try FichierConnexions.lis(depuis: fichierConnexions).connexions
            erreur = nil
        } catch {
            erreur = metsDeCôté(fichierConnexions, error)
        }
        do {
            // La dernière gagne : deux lignes pour une même connexion faisaient planter l'app au lancement.
            usages = Dictionary(try FichierUsage.lis(depuis: fichierUsage).usages.map { ($0.connexion, $0) }, uniquingKeysWith: { _, b in b })
        } catch {
            erreur = metsDeCôté(fichierUsage, error)
        }
    }

    /// UN FICHIER ILLISIBLE EST MIS DE CÔTÉ, sous un autre nom, dans le même dossier. L'écran disait « rien n'a été écrit par
    /// dessus », et le premier geste suivant écrivait par dessus (audit du 27 décembre 2026).
    private func metsDeCôté(_ f: URL, _ e: Error) -> String {
        let nom = f.deletingPathExtension().lastPathComponent + "-illisible-\(Int(horloge.maintenant().timeIntervalSince1970)).json"
        do {
            try FileManager.default.moveItem(at: f, to: f.deletingLastPathComponent().appendingPathComponent(nom))
            return e.localizedDescription + " " + String(localized: "Le fichier est gardé sous le nom \(nom).", comment: "Connexions, fichier illisible mis de côté")
        } catch { return e.localizedDescription }
    }

    private func écrisConnexions() {
        do { try FichierConnexions(connexions: connexions).écris(dans: fichierConnexions); erreur = nil }
        catch { erreur = String(describing: error) }
    }

    private func écrisUsage() {
        do { try FichierUsage(usages: Array(usages.values)).écris(dans: fichierUsage); erreur = nil }
        catch { erreur = String(describing: error) }
    }

    // MARK: Le catalogue

    /// Enregistre une connexion neuve, avec sa clé s'il y en a une. La clé ne passe que par le
    /// trousseau : elle n'est ni gardée en mémoire ici, ni écrite dans le JSON.
    func ajoute(_ c: ConnexionIA, clé: String) throws {
        // Le trousseau d'abord : s'il refuse, aucune connexion sans clé ne reste dans la liste.
        if c.besoinDeClé { try TrousseauIA.enregistre(clé, pour: c.id) }
        connexions.append(c)
        usages[c.id] = UsageConnexion(connexion: c.id, depuis: horloge.maintenant())
        écrisConnexions()
        écrisUsage()
        note(String(localized: "créée : \(c.nom), \(c.fournisseur.nom), \(hôte(c)), modèle \(c.modèle.isEmpty ? String(localized: "non choisi") : c.modèle)", comment: "Texte de Vigyl")
             + (c.besoinDeClé ? (clé.isEmpty ? String(localized: ", AUCUNE clé", comment: "Texte de Vigyl") : String(localized: ", clé enregistrée dans le trousseau", comment: "Texte de Vigyl")) : String(localized: ", sans clé (local)", comment: "Texte de Vigyl")))
    }

    func modifie(_ c: ConnexionIA, clé: String?) throws {
        guard let i = connexions.firstIndex(where: { $0.id == c.id }) else { return }
        if let clé, c.besoinDeClé { try TrousseauIA.enregistre(clé, pour: c.id) }
        connexions[i] = c
        écrisConnexions()
        note(String(localized: "modifiée : \(c.nom), \(hôte(c)), modèle \(c.modèle.isEmpty ? String(localized: "non choisi") : c.modèle)", comment: "Texte de Vigyl")
             + (clé == nil ? String(localized: ", clé inchangée", comment: "Texte de Vigyl") : String(localized: ", clé remplacée", comment: "Texte de Vigyl")))
    }

    /// Supprime la connexion ET sa clé. Rien ne reste derrière.
    func supprime(_ c: ConnexionIA) throws {
        try TrousseauIA.supprime(c.id)
        connexions.removeAll { $0.id == c.id }
        usages[c.id] = nil
        écrisConnexions()
        écrisUsage()
        note(String(localized: "supprimée : \(c.nom). Sa clé a été retirée du trousseau.", comment: "Texte de Vigyl"))
    }

    /// Une seule connexion active par fournisseur n'est PAS imposée ; ce qui est imposé, c'est que
    /// deux modèles au plus répondent, et qu'ils répondent en aveugle, sans jamais se lire.
    static let connexionsActivesMaximum = 2

    var connexionsActives: [ConnexionIA] { connexions.filter(\.active) }

    /// Bascule l'état actif. Refuse au delà de deux, et rend la raison à afficher.
    @discardableResult
    func bascule(_ c: ConnexionIA) -> String? {
        guard let i = connexions.firstIndex(where: { $0.id == c.id }) else { return nil }
        if connexions[i].active {
            connexions[i].active = false
            écrisConnexions()
            note(String(localized: "désactivée : \(c.nom). Plus aucun appel ne partira vers elle.", comment: "Texte de Vigyl"))
            return nil
        }
        guard connexionsActives.count < Self.connexionsActivesMaximum else {
            note(String(localized: "activation refusée : \(c.nom), deux connexions actives au maximum", comment: "Texte de Vigyl"))
            return String(localized: "Deux connexions actives au maximum. Deux témoins ne valent deux que s'ils répondent séparément ; au-delà, c'est du bruit et de la dépense.", comment: "Texte de Vigyl")
        }
        if connexions[i].besoinDeClé && !TrousseauIA.clePresente(pour: connexions[i].id) {
            note(String(localized: "activation refusée : \(c.nom), aucune clé dans le trousseau", comment: "Texte de Vigyl"))
            return String(localized: "Cette connexion n'a pas de clé enregistrée. Modifie la et saisis ta clé.", comment: "Texte de Vigyl")
        }
        connexions[i].active = true
        écrisConnexions()
        note(String(localized: "ACTIVE : \(c.nom), \(hôte(c)), modèle \(c.modèle.isEmpty ? String(localized: "non choisi") : c.modèle). Rien ne part sans ton clic : le mode manuel est le seul branché.", comment: "Texte de Vigyl"))
        return nil
    }

    // MARK: L'usage

    func usage(de c: ConnexionIA) -> UsageConnexion {
        usages[c.id] ?? UsageConnexion(connexion: c.id, depuis: c.crééeLe)
    }

    /// Compte un appel. Appelé par le module d'appel, jamais par l'interface.
    func compte(_ c: ConnexionIA, entrée: Int, sortie: Int, enCache: Int,
                erreur estErreur: Bool, jetonsRapportés: Bool) {
        var u = usage(de: c)
        u.ajoute(entrée: entrée, sortie: sortie, enCache: enCache, erreur: estErreur,
                 jetonsRapportés: jetonsRapportés, maintenant: horloge.maintenant())
        usages[c.id] = u
        écrisUsage()
        note(String(localized: "appel : \(c.nom), \(entrée) jetons entrée dont \(enCache) en cache, \(sortie) en sortie", comment: "Texte de Vigyl")
             + (estErreur ? String(localized: ", EN ERREUR", comment: "Texte de Vigyl") : "") + (jetonsRapportés ? "" : String(localized: ", jetons estimés localement", comment: "Texte de Vigyl")))
    }

    func remetÀZéro(_ c: ConnexionIA) {
        usages[c.id] = UsageConnexion(connexion: c.id, depuis: horloge.maintenant())
        écrisUsage()
        note(String(localized: "compteur remis à zéro : \(c.nom)", comment: "Texte de Vigyl"))
    }

    func note(_ message: String) { journalise?("connexions", message) }

    /// L'hôte seul, jamais l'URL complète : un chemin d'API peut contenir un identifiant.
    private func hôte(_ c: ConnexionIA) -> String {
        URL(string: c.urlAPI)?.host ?? String(localized: "hôte illisible", comment: "Texte de Vigyl")
    }

    /// Vrai si le plafond du jour est atteint. Une garde de dépense, pas une garde de sécurité.
    func plafondAtteint(_ c: ConnexionIA) -> Bool {
        guard let plafond = c.plafondJournalier else { return false }
        return usage(de: c).requêtesDuJour(maintenant: horloge.maintenant()) >= plafond
    }
}
