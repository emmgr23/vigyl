//  Vigie.swift
//  Vigyl
//
//  Le cœur de l'application : il tient l'état des cinq capteurs, fait battre le journal,
//  lance les passages et expose à l'interface ce qu'elle affiche. Sur l'acteur principal
//  parce que c'est un état d'interface ; tout ce qui coûte part dans une tâche détachée.

import AppKit
import ApplicationServices
import Foundation
import Observation
import UserNotifications
import os
import QuartzCore

@MainActor
@Observable
final class Vigie {
    /// Cadence du battement. 10 secondes : assez fin pour dater un arrêt à la dizaine
    /// de secondes, assez lent pour ne rien coûter.
    static let cadenceBattement: TimeInterval = 10
    /// Silence au delà duquel l'interface passe en aveugle : trois fois la cadence,
    /// donc insensible à une microcoupure.
    static let silenceAveugle: TimeInterval = 30
    /// Passage de posture. 600 secondes : la posture change à l'échelle de la journée,
    /// dix minutes datent un changement sans réveiller neuf commandes en permanence.
    static let cadencePosture: TimeInterval = 600

    private(set) var états: [CapteurID: ÉtatCapteur]
    private(set) var contrôles: [Contrôle] = []
    private(set) var derniersRelevés: [Relevé] = []
    private(set) var intégrité: IntégritéChaîne?
    /// Ce que le journal de macOS confirme de celui de Vigyl. Nil : pas encore lu, ou ce compte n'a pas le droit de le relire.
    private(set) var secondTémoin: SecondTémoin?
    @ObservationIgnored private var secondTémoinRedemandé = false
    private(set) var dernièreErreur: String?
    /// Où en est l'activation de l'extension réseau. Aucune étape n'est supposée : chacune
    /// vient soit d'une lecture, soit d'un rappel du système.
    private(set) var étapeNarc: ÉtapeNarc = .pasDemandé
    /// La dernière réponse du système à une demande de rechargement de l'extension, quand le
    /// filtre est déjà configuré. Séparée de `étapeNarc` : un rechargement ne doit pas faire
    /// croire à l'interface que le filtre n'est plus configuré.
    private(set) var dernièreÉtapeActivation: ÉtapeNarc?
    /// La version de l'extension qui tourne et celle que cette copie embarque. Relue au
    /// démarrage et après chaque rechargement.
    private(set) var versionsNarc: Narc.Versions = .init(installée: nil, embarquée: nil)
    private(set) var démarréeLe: Date?
    private(set) var dernierBattement: Date?
    private(set) var dossierJournal: URL
    private(set) var logLive: [LigneLive] = []
    @ObservationIgnored private var prochaineLigneLive = 0
    static let lignesLiveMaximum = 200_000

    // Réglages
    /// État de l'autorisation de notifier, mesuré au démarrage. Le niveau 3 sans notification n'est pas
    /// une panne de détection : le panneau et la barre de menus restent, mais il faut le dire (D5 appliqué à l'alerte).
    /// Les droits larges que Vigyl DÉTIENT, mesurés à chaque démarrage. Une app de sécurité qui garde un
    /// droit dont elle n'a pas l'usage se contredit, et c'est ce droit qui permettrait de la faire mentir :
    /// M1 du 7 septembre 2026 a montré qu'avec l'autorisation Accessibilité, un événement clavier posté par
    /// logiciel remet le signal d'inactivité à zéro.
    private(set) var accessibilitéDétenue = false

    private(set) var notificationsAutorisées: Bool?
    private(set) var raisonNotifications: String?

    private(set) var réglages: Réglages = .défaut
    private(set) var réglagesIllisibles: String?
    private let fichierRéglages: URL

    // Capteur 6, les arrivées
    private(set) var arrivées: [Arrivée] = []
    private(set) var nouvellesArrivées: [Arrivée] = []
    /// L'historique des vérifications par les bases antivirus, les plus récentes d'abord, relu du
    /// disque au lancement.
    private(set) var vérificationsFaites: [VérificationFaite] = []
    /// 500 vérifications gardées : l'inventaire du 19 octobre 2026 comptait 320 fichiers venus du
    /// réseau en 30 jours, tous genres confondus, dont seuls les programmes et archives sont
    /// vérifiés. 500 couvrent donc plusieurs mois, pour environ 1,5 Mo sur le disque.
    static let vérificationsGardées = 500
    let vérificationEnLigne = VérificationEnLigne()

    // Capteur 1
    private(set) var dernièresCopies: [Relevé] = []
    @ObservationIgnored private var textesDesCopies: [UUID: String] = [:]
    /// 2 000 caractères : une commande d'arnaque tient en une ou deux lignes (celles mesurées en
    /// septembre font moins de 400 caractères) ; au delà, c'est un texte qui PARLE de commandes.
    static let extraitMaximal = 2_000

    /// Le texte d'une copie gardée en mémoire, s'il l'est encore.
    func texteDeLaCopie(_ id: UUID) -> String? { textesDesCopies[id] }
    private(set) var copiesVues = 0


    private(set) var alertesVues: Set<String> = []

    func marqueVue(_ id: String) {
        // Une app coupée par D106 ne se « marque pas vue » : seul « Débloquer » la libère, sinon un
        // « C'est OK » de l'accueil laisserait la règle en place sans plus rien montrer.
        guard blocagesD106[id] == nil else { return }
        alertesVues.insert(id)
        // La ligne de la page Alertes suit : ce qui est vu sur l'accueil ne doit plus y attendre.
        if id.hasPrefix("analyse.") { noteTraitée(.analyse, .fichier(chemin: String(id.dropFirst(8)))) }
        else if id.hasPrefix("copie.") { alertesTraitées["relevé|" + id.dropFirst(6)] = horloge.maintenant() }
        else if accèsApparus.contains(where: { $0.id == id }) { noteTraitée(.intrusion, .contrôle(nom: id)) }
        trace("vigyl", String(localized: "alerte marquée vue par toi : \(id)", comment: "Texte de Vigyl : trace, constat ou notification"))
        écrisLesReconnus()
    }

    // MARK: Ce que emm a reconnu sur l'accueil, gardé d'un lancement à l'autre

    /// UNE CLÉ PORTE L'ÉTAT RECONNU, PAS SEULEMENT LA CHOSE. « surface|chemin|empreinte » : le même
    /// fichier qui change encore n'a plus la même empreinte, et revient. « posture|pare feu|off » : le
    /// pare feu rallumé puis réeteint revient. Reconnaître n'efface donc jamais un changement futur.
    private(set) var reconnusParEmm: Set<String> = []

    private var fichierReconnus: URL {
        dossierJournal.deletingLastPathComponent().appendingPathComponent("Accueil/reconnus.json")
    }

    /// `nonisolated` : sans lui, sa conformance Codable reste sur l'acteur principal et ne voyage
    /// pas vers le décodage hors de lui (piège de la doctrine, revu le 19 octobre 2026).
    nonisolated private struct ReconnusSurDisque: Codable, Sendable {
        var reconnus: [String]
        var vues: [String]
        /// Ajouté le 23 décembre 2026 ; absent d'un fichier plus ancien, il se lit vide.
        var traités: [String: Date]? = nil
    }

    // MARK: Les alertes auxquelles emm a répondu

    private(set) var alertesTraitées: [String: Date] = [:]

    func estTraitée(_ r: Relevé) -> Bool {
        if alertesTraitées["relevé|\(r.id.uuidString)"] != nil { return true }
        return alertesTraitées[Self.cléDIndex(r.capteur, r.sujet)].map { r.date <= $0 } ?? false
    }

    private func noteTraitée(_ capteur: CapteurID, _ sujet: Sujet) {
        alertesTraitées[Self.cléDIndex(capteur, sujet)] = horloge.maintenant()
        écrisLesReconnus()
    }

    /// Le bouton d'une alerte, ou « Tout confirmer » : le geste de la page concernée quand la chose y attend
    /// encore, puis la réponse gardée. Rien n'est effacé, l'alerte reste dans la liste.
    func confirme(_ alertes: [Relevé]) {
        guard !alertes.isEmpty else { return }
        for r in alertes {
            switch (r.capteur, r.sujet) {
            case (.surfaceExécution, .fichier(let c)): if let n = nouveautésSurface.first(where: { $0.fichier.chemin == c }) { reconnaîtSurface(n) }
            case (.persistance, .fichier(let c)): if let n = nouveautésShield.first(where: { $0.élément.id == c }) { reconnaît(n) }
            case (.arrivées, .fichier(let c)): if let n = nouvellesArrivées.first(where: { $0.chemin == c }) { reconnaîtArrivée(n) }
            case (.applications, .contrôle(let nom)): if let n = identitésÀRegarder.first(where: { $0.identifiant == nom }) { Task { await reconnaîtIdentité(n) } }
            case (.analyse, .fichier(let c)): if !alertesVues.contains("analyse.\(c)") { marqueVue("analyse.\(c)") }
            case (.intention, _): if !alertesVues.contains("copie.\(r.id.uuidString)") { marqueVue("copie.\(r.id.uuidString)") }
            case (.intrusion, .contrôle(let nom)): if !alertesVues.contains(nom) { marqueVue(nom) }
            default: break
            }
            alertesTraitées["relevé|\(r.id.uuidString)"] = horloge.maintenant()
        }
        trace("vigyl", String(localized: "\(alertes.count) alertes confirmées par toi", comment: "Trace de la page Alertes ; accordé au pluriel par le catalogue"))
        écrisLesReconnus()
    }

    /// « Revenir dessus » : l'alerte attend de nouveau une réponse.
    func rouvre(_ alertes: [Relevé]) {
        for r in alertes {
            alertesTraitées["relevé|\(r.id.uuidString)"] = nil
            alertesTraitées[Self.cléDIndex(r.capteur, r.sujet)] = nil
        }
        trace("vigyl", String(localized: "\(alertes.count) alertes rouvertes par toi", comment: "Trace de la page Alertes ; accordé au pluriel par le catalogue"))
        écrisLesReconnus()
    }

    /// LES RÉPONSES D'AVANT CETTE VERSION, qui vivaient sans date. Une chose dont l'état ACTUEL a été reconnu
    /// a eu sa réponse : ses alertes passées aussi. Une seule fois par sujet, à l'ouverture de la page.
    func ancreLesReconnaissances() {
        var sujets = Set<String>()
        let surface = Dictionary(fichiersSurface.map { ($0.chemin, "surface|\($0.chemin)|\($0.empreinte)") }, uniquingKeysWith: { a, _ in a })
        let démarrage = Dictionary(élémentsShield.map { ($0.id, "shield|\($0.id)|\($0.empreinte)") }, uniquingKeysWith: { a, _ in a })
        let entrées = Dictionary(arrivées.map { ($0.chemin, Self.clé($0)) }, uniquingKeysWith: { a, _ in a })
        let identités = Dictionary(identitésPartagées.map { ($0.identifiant, Self.clé($0)) }, uniquingKeysWith: { a, _ in a })
        let réglages = Dictionary(contrôles.map { ($0.id, Self.clé($0)) }, uniquingKeysWith: { a, _ in a })
        for r in journalDeBord where r.niveau >= .indicateur && !estTraitée(r) {
            let clé: String? = switch (r.capteur, r.sujet) {
            case (.surfaceExécution, .fichier(let c)): surface[c]
            case (.persistance, .fichier(let c)): démarrage[c]
            case (.arrivées, .fichier(let c)): entrées[c]
            case (.applications, .contrôle(let nom)): identités[nom]
            case (.posture, .contrôle(let nom)): réglages[nom]
            default: nil
            }
            let vue: String? = switch (r.capteur, r.sujet) {
            case (.analyse, .fichier(let c)): "analyse.\(c)"
            case (.intention, _): "copie.\(r.id.uuidString)"
            case (.intrusion, .contrôle(let nom)): nom
            default: nil
            }
            guard clé.map(reconnusParEmm.contains) == true || vue.map(alertesVues.contains) == true else { continue }
            if r.capteur == .intention { alertesTraitées["relevé|\(r.id.uuidString)"] = horloge.maintenant() }
            else { alertesTraitées[Self.cléDIndex(r.capteur, r.sujet)] = horloge.maintenant() }
            sujets.insert(clé ?? vue ?? "")
        }
        guard !sujets.isEmpty else { return }
        trace("vigyl", String(localized: "\(sujets.count) sujets déjà reconnus par toi : leurs alertes passées ne demandent plus rien", comment: "Trace de la page Alertes ; accordé au pluriel par le catalogue"))
        écrisLesReconnus()
    }

    nonisolated static func clé(_ c: ChangementExécution) -> String { "surface|\(c.fichier.chemin)|\(c.fichier.empreinte)" }
    nonisolated static func clé(_ c: ChangementPersistance) -> String { "shield|\(c.élément.id)|\(c.élément.empreinte)" }
    nonisolated static func clé(_ a: Arrivée) -> String { "arrivée|\(a.chemin)|\(CapteurArrivées.événement(de: a.quarantaine))" }
    nonisolated static func clé(_ p: IdentitéPartagée) -> String {
        "identité|\(p.identifiant)|" + p.copies.map { "\($0.chemin)=\($0.teamID ?? "")" }.sorted().joined(separator: ",")
    }
    nonisolated static func clé(_ c: Contrôle) -> String { "posture|\(c.id)|\(c.verdict.texte)" }

    func estReconnu(_ clé: String) -> Bool { reconnusParEmm.contains(clé) }

    /// Relu au lancement. Illisible : mis de côté sous un autre nom, et l'accueil repart sans
    /// reconnaissance en le disant (un échec de lecture n'est pas une liste vide qu'on écraserait).
    func relisLesReconnus() async {
        let fichier = fichierReconnus
        guard FileManager.default.fileExists(atPath: fichier.path) else { return }
        do {
            let lu = try await Task.detached(priority: .utility) {
                try JSONDecoder().decode(ReconnusSurDisque.self, from: Data(contentsOf: fichier))
            }.value
            reconnusParEmm = Set(lu.reconnus)
            alertesVues.formUnion(lu.vues)
            alertesTraitées = lu.traités ?? [:]
            trace("vigyl", String(localized: "reconnaissances de l'accueil relues : \(lu.reconnus.count) reconnues, \(lu.vues.count) vues", comment: "Texte de Vigyl : trace, constat ou notification"))
        } catch {
            let côté = fichier.deletingPathExtension().appendingPathExtension("illisible-\(Int(horloge.maintenant().timeIntervalSince1970)).json")
            do {
                try FileManager.default.moveItem(at: fichier, to: côté)
                trace("vigyl", String(localized: "reconnaissances illisibles, mises de côté sous \(côté.lastPathComponent) : \(String(describing: error))", comment: "Texte de Vigyl : trace, constat ou notification"))
            } catch let e {
                trace("vigyl", String(localized: "reconnaissances illisibles et impossibles à mettre de côté : \(String(describing: e))", comment: "Texte de Vigyl : trace, constat ou notification"))
            }
        }
    }

    /// La dernière écriture en cours. Chacune attend la précédente : deux clics rapprochés lançaient deux
    /// écritures sans ordre, et la plus ancienne pouvait finir en dernier.
    @ObservationIgnored private var écritureDesReconnus: Task<Void, Never>?

    private func écrisLesReconnus() {
        // Une réponse plus vieille que ce que la page montre ne couvre plus aucune ligne.
        let limite = horloge.maintenant().addingTimeInterval(-Double(Self.joursDuJournalDeBord + 1) * 86_400)
        if alertesTraitées.values.contains(where: { $0 < limite }) { alertesTraitées = alertesTraitées.filter { $0.value >= limite } }
        let contenu = ReconnusSurDisque(reconnus: reconnusParEmm.sorted(), vues: alertesVues.sorted(), traités: alertesTraitées)
        let fichier = fichierReconnus
        let avant = écritureDesReconnus
        écritureDesReconnus = Task.detached(priority: .utility) {
            await avant?.value
            do {
                try FileManager.default.createDirectory(at: fichier.deletingLastPathComponent(), withIntermediateDirectories: true)
                try JSONEncoder().encode(contenu).write(to: fichier, options: .atomic)
            } catch {
                await MainActor.run { self.trace("vigyl", String(localized: "ÉCHEC d'écriture des reconnaissances : \(String(describing: error))", comment: "Texte de Vigyl : trace, constat ou notification")) }
            }
        }
    }

    /// Le geste de l'accueil. `quoi` dit au journal ce qui a été reconnu, en mots.
    func reconnaîtSurLAccueil(_ clé: String, quoi: String) {
        reconnusParEmm.insert(clé)
        // « Je le garde ainsi » sur un réglage de macOS : « posture|id|état ».
        let parts = clé.split(separator: "|", omittingEmptySubsequences: false)
        if parts.count > 1, parts[0] == "posture" { noteTraitée(.posture, .contrôle(nom: String(parts[1]))) }
        trace("vigyl", String(localized: "reconnu par toi depuis l'accueil : \(quoi)", comment: "Texte de Vigyl : trace, constat ou notification"))
        écrisLesReconnus()
    }

    /// Revenir sur un « Je le garde ainsi », depuis Défenses.
    func oublieLaReconnaissance(_ clé: String, quoi: String) {
        reconnusParEmm.remove(clé)
        trace("vigyl", String(localized: "tu reviens sur ta décision : \(quoi)", comment: "Texte de Vigyl : trace, constat ou notification"))
        écrisLesReconnus()
    }

    var réglagesÀRevoir: [Contrôle] { contrôlesÀRegarder.filter { !reconnusParEmm.contains(Self.clé($0)) } }
    var réglagesGardésAinsi: [Contrôle] { contrôlesÀRegarder.filter { reconnusParEmm.contains(Self.clé($0)) } }

    /// Les fichiers sur lesquels une règle d'Apple a réagi, pas encore marqués vus.
    var analysesÀRegarder: [Analyse] {
        analyses.filter { $0.aRéagi && !alertesVues.contains("analyse.\($0.chemin)") }
    }

    /// Les commandes suspectes copiées dans les dernières 24 heures, pas encore marquées vues.
    /// `>= .indicateur` et pas `== .interruption` : D68, un réglage de notification abaisse un
    /// fait au niveau 2 sans avoir le droit de le faire disparaître de l'écran.
    var copiesÀRegarder: [Relevé] {
        let maintenant = horloge.maintenant()
        return dernièresCopies.filter {
            $0.niveau >= .indicateur && maintenant.timeIntervalSince($0.date) < 86_400
                && !alertesVues.contains("copie.\($0.id.uuidString)")
        }
    }

    /// Vrai quand la vérification du journal a trouvé une ligne qui ne suit pas la précédente.
    var chaîneCassée: Bool { intégrité.map { !$0.intacte } ?? false }

    private(set) var alerteDEssai = false

    func essaieLAlerte() {
        guard !alerteDEssai else { return }
        alerteDEssai = true
        trace("notifications", String(localized: "essai de l'alerte demandé depuis Réglages : œil rouge jusqu'à « C'est OK », notification, alarme", comment: "Texte de Vigyl : trace, constat ou notification"))
        notifie(.crypto, titre: String(localized: "Essai de l'alerte de Vigyl", comment: "Notification d'essai"),
                corps: String(localized: "Ceci est un essai demandé par toi. L'œil de la barre de menus clignote en rouge pendant 10 secondes.", comment: "Notification d'essai"))
        if réglages.niveau(de: .crypto) == .avecSon {
            if let alarme = NSSound(named: NSSound.Name("Sosumi")) { alarme.play() }
            else { trace("notifications", String(localized: "son d'alarme Sosumi introuvable, seule la notification a sonné", comment: "Texte de Vigyl : trace, constat ou notification")) }
        }
    }

    /// UNE ALERTE GRAVE, telle que le panneau de la barre la montre : l'œil rouge clignote tant
    /// qu'il en reste une. `acquittable` est faux pour la chaîne cassée : c'est un état du journal,
    /// pas un événement, et « C'est OK » ne le répare pas.
    nonisolated struct AlerteGrave: Identifiable, Sendable, Equatable {
        let id: String
        let titre: String
        let détail: String
        var acquittable = true
        /// Le texte en cause, montré à chasse fixe (une commande copiée), jamais écrit nulle part.
        var extrait: String? = nil
        /// La rubrique où cette alerte se lit (valeur brute de `Rubrique`) : « Voir » y mène.
        var rubrique = "ensemble"
    }

    var rubriqueDemandée: String?

    var alertesGraves: [AlerteGrave] {
        var l: [AlerteGrave] = []
        if alerteDEssai {
            l.append(AlerteGrave(id: "essai", titre: String(localized: "Essai de l'alerte", comment: "Alerte grave du panneau"),
                                 détail: String(localized: "Demandé depuis Réglages. Rien ne s'est passé sur ton Mac.", comment: "Alerte grave du panneau"),
                                 rubrique: "réglages"))
        }
        if chaîneCassée {
            l.append(AlerteGrave(id: "chaîne", titre: String(localized: "Le journal de Vigyl a été modifié", comment: "Alerte de l'accueil, chaîne cassée"),
                                 détail: String(localized: "Ouvre Vigyl pour voir quelle ligne.", comment: "Alerte grave du panneau"), acquittable: false,
                                 rubrique: "intégrité"))
        }
        for a in coffre?.apps ?? [] where a.alerte && !alertesVues.contains(a.cléDAlerte) {
            if blocagesD106[a.cléDAlerte] != nil {
                l.append(AlerteGrave(id: a.cléDAlerte, titre: String(localized: "\(a.nom) : réseau coupé par Vigyl", comment: "Alerte grave du panneau"),
                                     détail: String(localized: "Signature inattendue. Ouvre Crypto avant de faire quoi que ce soit.", comment: "Alerte grave du panneau"), acquittable: false,
                                     rubrique: "crypto"))
            } else {
                l.append(AlerteGrave(id: a.cléDAlerte, titre: a.nom, détail: a.résumé, rubrique: "crypto"))
            }
        }
        for a in analysesÀRegarder {
            l.append(AlerteGrave(id: "analyse.\(a.chemin)", titre: a.nom, détail: TexteDAlerte.règlePourquoi, rubrique: "analyse"))
        }
        for c in copiesÀRegarder {
            // L'heure puis ce que le capteur a mesuré : d'où vient la copie, les motifs, les
            // discriminants (caché, enchaîné, droits demandés), l'app au premier plan.
            l.append(AlerteGrave(id: "copie.\(c.id.uuidString)", titre: TexteDAlerte.copieTitre,
                                 détail: c.date.formatted(date: .omitted, time: .shortened) + " · " + c.trace,
                                 extrait: texteDeLaCopie(c.id)))
        }
        for a in accèsÀRegarder {
            l.append(AlerteGrave(id: a.id, titre: a.titre, détail: a.détail))
        }
        for e in (coffre?.navigateurs ?? []).flatMap(\.extensions) where e.verdict.alarme && !alertesVues.contains(e.cléDAlerte) {
            l.append(AlerteGrave(id: e.cléDAlerte, titre: String(localized: "\(e.nom) : extension à regarder", comment: "Alerte grave du panneau"),
                                 détail: String(localized: "\(e.navigateur), identifiant \(e.identifiant). Ouvre Crypto.", comment: "Alerte grave du panneau"),
                                 rubrique: "crypto"))
        }
        for r in remplacementsÀRegarder {
            l.append(AlerteGrave(id: r.id, titre: String(localized: "Adresse remplacée dans le presse-papiers", comment: "Alerte grave du panneau"),
                                 détail: r.vu
                                    ? String(localized: "\(r.avant) devenue \(r.après), \(r.délaiMs) ms après ta copie. Ne colle pas.", comment: "Alerte grave du panneau")
                                    : String(localized: "\(r.après) écrite par dessus ta copie en moins de \(r.délaiMs) ms. Ne colle pas.", comment: "Alerte grave du panneau"),
                                 rubrique: "crypto"))
        }
        return l
    }

    /// « C'est OK » sur une alerte : elle ne clignote plus, elle reste au journal de bord.
    func acquitte(_ a: AlerteGrave) {
        guard a.acquittable else { return }
        if a.id == "essai" {
            alerteDEssai = false
            trace("notifications", String(localized: "essai de l'alerte arrêté par toi", comment: "Texte de Vigyl : trace, constat ou notification"))
        } else {
            marqueVue(a.id)
        }
    }

    var nombreDAlertesGraves: Int { alertesGraves.count }
    /// Ce qui attend un « C'était moi », hors alertes graves : le même tri que la carte « À traiter » de l'accueil.
    var nombreÀTrancher: Int {
        démarragesÀTrancher + surfaceÀTrancher + arrivéesÀTrancher + identitésÀTrancher
    }
    var démarragesÀTrancher: Int { nouveautésShield.count { !estReconnu(Self.clé($0)) } }
    var surfaceÀTrancher: Int { nouveautésSurface.count { !estReconnu(Self.clé($0)) } }
    var arrivéesÀTrancher: Int { nouvellesArrivées.count { !estReconnu(Self.clé($0)) } }
    var identitésÀTrancher: Int { identitésÀRegarder.count { !estReconnu(Self.clé($0)) } }

    // MARK: D106, couper d'abord un vol probable

    nonisolated struct BlocageD106: Sendable, Equatable {
        let clé: String
        let nom: String
        let chemin: String
        /// Les identités remises au filtre : l'identifiant de signature et celui du paquet.
        let identités: [String]
        let depuis: Date
        /// Faux quand le filtre réseau de Vigyl n'était pas actif : rien n'a pu être coupé.
        let filtreActif: Bool
    }
    private(set) var blocagesD106: [String: BlocageD106] = [:]

    private func bloqueParD106(_ a: AppPortefeuille) {
        guard a.alerte, !alertesVues.contains(a.cléDAlerte), blocagesD106[a.cléDAlerte] == nil else { return }
        var identités: [String] = []
        for id in [a.identitéDeSignature, a.identifiant].compactMap({ $0 }) where !id.isEmpty && !identités.contains(id) { identités.append(id) }
        let actif = étapeNarc == .filtreConfiguré
        if actif {
            for id in identités where !règlesNarc.applicationsBloquées.contains(id) { bloqueNarc(id, bloquer: true, parVigyl: true) }
        }
        blocagesD106[a.cléDAlerte] = BlocageD106(clé: a.cléDAlerte, nom: a.nom, chemin: a.chemin, identités: identités,
                                                  depuis: horloge.maintenant(), filtreActif: actif)
        trace("crypto", actif
              ? String(localized: "D106 : réseau de \(a.nom) coupé (\(identités.joined(separator: ", "))), en attente de ta décision", comment: "Texte de Vigyl : trace, constat ou notification")
              : String(localized: "D106 : \(a.nom) devrait être coupée, mais le filtre réseau de Vigyl n'est pas actif ; rien n'est coupé", comment: "Texte de Vigyl : trace, constat ou notification"))
    }

    /// Le filtre vient de s'allumer (ou d'être trouvé allumé au lancement) : les apps qui auraient dû
    /// être coupées pendant qu'il était éteint le sont maintenant. Sans ce rappel, un vol probable vu
    /// filtre éteint restait « devrait être coupée » pour toujours, filtre allumé ou non.
    private func réappliqueD106() {
        for b in blocagesD106.values.filter({ !$0.filtreActif }).sorted(by: { $0.clé < $1.clé }) {
            for id in b.identités where !règlesNarc.applicationsBloquées.contains(id) { bloqueNarc(id, bloquer: true, parVigyl: true) }
            blocagesD106[b.clé] = BlocageD106(clé: b.clé, nom: b.nom, chemin: b.chemin, identités: b.identités,
                                              depuis: horloge.maintenant(), filtreActif: true)
            trace("crypto", String(localized: "D106 : réseau de \(b.nom) coupé (\(b.identités.joined(separator: ", "))), en attente de ta décision", comment: "Texte de Vigyl : trace, constat ou notification"))
        }
    }

    func débloqueD106(_ clé: String) {
        guard let b = blocagesD106.removeValue(forKey: clé) else { return }
        for id in b.identités where règlesNarc.applicationsBloquées.contains(id) { bloqueNarc(id, bloquer: false) }
        marqueVue(clé)
        trace("crypto", String(localized: "D106 : \(b.nom) débloquée par toi, après \(Int(horloge.maintenant().timeIntervalSince(b.depuis).rounded())) s", comment: "Texte de Vigyl : trace, constat ou notification"))
    }

    /// Posé par la carte Mémoire de l'accueil, consommé par la rubrique Performance qui s'ouvre
    /// alors sur son onglet Mémoire.
    var ouvrirLOngletMémoire = false

    // « Que se passe-t-il sur mon Mac ? » Voir Diagnostic.swift.
    private(set) var dernierDiagnostic: Diagnostic?
    private(set) var diagnosticEnCours = false
    /// Ce que le dernier bouton du diagnostic a changé, mesuré à la relecture qui le suit.
    @ObservationIgnored private var effetDuDernierGeste: String?

    // Capteur 9, accès à distance (M18). Voir CapteurIntrusion.swift.
    private(set) var sessionsOuvertes: [SessionOuverte] = []
    private(set) var portesÀDistance: PortesÀDistance?
    private(set) var comptesDuMac: ComptesDuMac?
    /// Ce qui est apparu pendant que Vigyl tourne. En mémoire, comme les analyses et les copies :
    /// le fait lui même est au journal chaîné et au journal de bord.
    private(set) var accèsApparus: [AccèsNouveau] = []
    var accèsÀRegarder: [AccèsNouveau] { accèsApparus.filter { !alertesVues.contains($0.id) } }
    @ObservationIgnored private var sessionsVues: Set<String> = []
    @ObservationIgnored private var connexionsEnCours: Set<String> = []
    /// Les machines déjà annoncées sur une porte, pour ce lancement : une machine qui se reconnecte
    /// toutes les minutes ne sonne pas toutes les minutes.
    @ObservationIgnored private var machinesAnnoncées: Set<String> = []
    @ObservationIgnored private var ligneDeBaseComptes: ComptesDuMac?
    @ObservationIgnored private var passesIntrusion = 0

    // Capteur 2
    private(set) var fichiersSurface: [FichierExécutable] = []
    private(set) var nouveautésSurface: [ChangementExécution] = []
    private(set) var rapportsClone: [RapportClone] = []
    private var rapportsEnAttente: [String: Task<Void, Never>] = [:]

    /// Fenêtre de retombée de la rafale FSEvents après un clone. 2 s en hypothèse : git écrit des milliers
    /// de fichiers en quelques secondes, et le rapport doit sortir avant que tu n'ouvres le dépôt.
    static let retombéeClone: Duration = .seconds(2)

    // Shield
    private(set) var élémentsShield: [ÉlémentPersistance] = []
    private(set) var lectureDétailléeEnCours = false
    /// Les sources du démarrage que le dernier passage n'a pas su lire, et si la lecture détaillée a eu lieu.
    private(set) var démarragesAveugles: Set<EmplacementPersistance> = []
    private(set) var élémentsDétaillésLus = false
    private(set) var ligneDeBaseShield: Date?
    private(set) var quarantaine: [ÉlémentQuarantaine] = []
    private(set) var nouveautésShield: [ChangementPersistance] = []   // apparus ou modifiés depuis la ligne de base, pas encore traités

    let horloge: any Horloge
    private let journal: Journal
    private let capteurPosture: CapteurPosture
    private let journalUnifié = Logger(subsystem: "com.emm.Vigyl", category: "battement")
    private let capteurNarc = Narc()
    /// Le bout app du canal vers l'extension : un lecteur du fichier que la racine écrit
    /// (D26 modifiée le 9 septembre 2026). Il ne lit que si le filtre est configuré.
    private let lecteurFlux = LecteurFlux()
    private var litLesFlux = false
    /// Combien de lignes du fichier n'ont pas pu être lues. Un chiffre qui monte est un
    /// désaccord de format entre l'extension et l'app, et il doit se voir.
    private(set) var lignesFluxIllisibles = 0
    /// Combien de flux l'extension a annoncés dans le fichier du jour, rattrapage compris :
    /// le fichier est relu depuis minuit au lancement, ce compteur part donc de minuit.
    private(set) var fluxAnnoncés = 0
    @ObservationIgnored private var tripletsVus: Set<Int> = []
    /// MINUIT VIDE LES TRIPLETS. Jetsam du 19 octobre 2026 à 8:39 : Vigyl à 4,52 Go après 84 h de
    /// marche, et cette table ne se vidait JAMAIS, alors que Transmission parle à des milliers de
    /// machines nouvelles par jour (133 083 lignes le 19 avant 9 h). Le lancement ne relit que le
    /// fichier du jour : vider à minuit rend Vigyl qui tourne depuis trois jours pareil à Vigyl qui
    /// vient de démarrer. `hypothèse` sur sa part des 4,52 Go : la ligne des tables le dira.
    @ObservationIgnored private var finDuJourDesTriplets: Date = .distantFuture
    private(set) var rattrapageEnCours = false
    @ObservationIgnored private var rattrapageFait = false
    /// Les derniers flux, pour l'affichage. 200 : de quoi remplir un écran et voir une rafale,
    /// sans garder en mémoire une journée de trafic.
    private(set) var derniersFlux: [FluxVu] = []
    /// Tout ce que Narc a vu dans le fichier du jour, donc depuis minuit, par application puis
    /// par correspondant.
    private(set) var agrégatFlux = AgrégatFlux()
    private(set) var blocageDepuis: [String: Date] = [:]
    /// Flux coupés par l'extension depuis `blocageDepuis`, par application. Avant le
    /// 10 septembre 2026 la rubrique affichait le compte de TOUT le fichier du jour, relu depuis
    /// minuit à chaque lancement : « 910 coupé(s) » restait affiché après l'autorisation et se lisait
    /// comme un blocage toujours actif.
    private(set) var coupésDepuisBlocage: [String: Int] = [:]
    /// Ce qu'une application bloquée a encore fait pendant le relevé en cours. Sonde du
    /// 10 septembre 2026 : elle dit, relevé par relevé, si la règle arrête vraiment le trafic.
    private struct SondeBlocage {
        var passés = 0
        /// Connexions NOUVELLES refusées par la règle (lignes de flux marquées coupées).
        var coupés = 0
        var vivantesCoupées = 0
        var entrants = 0
        var sortants = 0
        var vide: Bool { passés == 0 && coupés == 0 && vivantesCoupées == 0 && entrants == 0 && sortants == 0 }
    }
    private var sondeRelevé: [String: SondeBlocage] = [:]

    /// LES NOMS RÉSOLUS SANS AUCUNE CONNEXION, COMPTÉS ET NON ÉCRITS (D98).
    private var résolutionsMuettesDuPassage: [String: Int] = [:]
    private var résolutionsMuettesDepuisLeLancement: [String: Int] = [:]

    /// Les adresses qui veulent dire « aucune machine ». `::` est celle mesurée le 20 septembre ;
    /// les deux autres sont ses équivalents en IPv4 et en IPv4 dans IPv6.
    /// « POUR » est le séparateur que l'EXTENSION écrit dans son fichier (`nom POUR adresse`) :
    /// une donnée, relue par `encaisseDiagnostic`, donc jamais traduite là bas. Journal du
    /// 23 septembre 2026 à 11:18 : il sortait tel quel, en majuscules et en français, au milieu
    /// d'une ligne anglaise. Il se traduit ici, au moment d'écrire la trace, et nulle part ailleurs.
    static func lisible(_ champDeLExtension: String) -> String {
        champDeLExtension.replacingOccurrences(of: " POUR ", with: String(localized: " pour ", comment: "Nom d'hôte ou programme, pour quelle adresse ou quelle application"))
    }

    private static let adressesNulles: Set<String> = ["::", "0.0.0.0", "::ffff:0.0.0.0", ""]
    /// Applications bloquées dont le relevé précédent montrait encore de l'activité, pour dire
    /// une seule fois le moment où tout s'arrête.
    private var bloquéesEncoreActives: Set<String> = []
    static let sondesPropresÉcrites = 3
    /// 3600 secondes : une ligne de bilan par heure, assez pour dater une reprise d'activité.
    static let intervalleBilanSonde: TimeInterval = 3600
    private var sondesPropres: [String: Int] = [:]
    private var dernierBilanSonde: [String: Date] = [:]
    /// Émetteur vers l'application qui l'englobe, rempli par les lignes G de l'extension
    /// (17 septembre 2026). L'assistant de Discord pointe vers Discord. Sans cette table, un flux
    /// d'assistant ne compte sous aucune règle, et la sonde annonce zéro alors que l'extension
    /// coupe : mesuré le 17 septembre, onze flux coupés annoncés « 0 flux coupé(s) ».
    private(set) var englobantePar: [String: String] = [:]
    /// Connexions vivantes coupées par une règle depuis minuit (lignes C du fichier du jour, relues
    /// au lancement comprises). Avec les flux marqués coupés de l'agrégat, c'est `coupésAujourdhui`.
    private(set) var coupuresVivantesDuJour = 0
    /// TOUT CE QUE TES RÈGLES ONT COUPÉ AUJOURD'HUI : les connexions nouvelles refusées et les
    /// connexions vivantes tuées. UNE seule définition pour la tuile, la carte Réseau et la carte
    /// d'attention : le 26 septembre 2026, deux sources différentes affichaient 5 et 0 côte à côte.
    var coupésAujourdhui: Int { comptéCoupé }
    /// Faux tant que le filtre réseau de Vigyl n'a rien pu voir aujourd'hui : un compte écrit alors « … », pas « 0 » (D5).
    var réseauMesuré: Bool { étapeNarc == .filtreConfiguré || !agrégatFlux.applications.isEmpty }
    private var comptéCoupé: Int {
        agrégatFlux.applications.values.reduce(0) { $0 + $1.bloqués } + coupuresVivantesDuJour
    }
    /// Les échecs d'écriture déjà dits, pour ne pas répéter la même ligne à chaque battement.
    private var échecsDÉcritureDits: Set<String> = []
    /// Adresse et port vers le nom d'hôte que macOS a lui même attaché à cette connexion, rempli
    /// par les lignes N de l'extension (18 septembre 2026). Aucun nom n'est deviné, aucun n'est
    /// corrélé par le temps : chaque entrée vient d'un flux où `NEFilterSocketFlow.remoteHostname`
    /// portait ce nom pour cette adresse.
    ///
    /// Quand deux noms se présentent pour une même adresse et un même port, le dernier gagne : un
    /// CDN sert plusieurs domaines derrière une adresse, et le plus récent est celui qui décrit le
    /// flux qu'on regarde.
    private(set) var nomsDHôte: [String: String] = [:]
    /// Entrées gardées dans la table des noms. 4000 : le 17 septembre, une journée entière a
    /// produit environ 900 paires émetteur et nom distinctes, et une entrée pèse deux chaînes
    /// courtes. Au delà, la plus ancienne inscrite sort.
    private static let nomsDHôteMaximum = 4000
    /// L'ordre d'inscription, pour savoir laquelle sortir. Une file suffit : on n'enlève qu'au bout.
    private var nomsDHôteOrdre: [String] = []

    /// Le nom d'hôte connu pour une adresse et un port, ou `nil`. C'est le seul accès depuis
    /// l'interface.
    func nomDHôte(adresse: String, port: Int) -> String? {
        nomsDHôte["\(adresse)|\(port)"]
    }

    /// Range un nom appris par une ligne N. Hors de la fermeture `trace` de `encaisseDiagnostic` :
    /// ce que la ligne APPREND est retenu même pendant le rattrapage, sinon la table serait vide
    /// au premier affichage après un lancement.
    private func apprendNom(adresse: String, port: Int, nom: String) {
        // Port 53 écarté plus haut, dans le cas N : ici on ne fait que ranger.
        guard !nom.isEmpty, !adresse.isEmpty else { return }
        let clé = "\(adresse)|\(port)"
        if nomsDHôte[clé] == nil { nomsDHôteOrdre.append(clé) }
        nomsDHôte[clé] = nom
        if nomsDHôteOrdre.count > Self.nomsDHôteMaximum {
            let sortie = nomsDHôteOrdre.removeFirst()
            nomsDHôte.removeValue(forKey: sortie)
        }
    }
    // MARK: Première parole (D63)

    /// Le registre des applications déjà entendues, sur disque. Construit dans `init`, chargé au
    /// démarrage du canal.
    let registreParoles: RegistreParoles
    /// Vrai quand le registre a été chargé sans erreur. Tant qu'il est faux, Narc se tait :
    /// accuser 156 applications d'être nouvelles parce qu'un fichier ne s'est pas lu serait le
    /// contraire de D5.
    private(set) var registreParolesPrêt = false
    /// Candidates au sursis : identifiant vers le moment où elles sont devenues candidates. Une
    /// application n'est annoncée qu'après `sursisParole` secondes sans que rien ne la range sous
    /// une application déjà connue. La ligne G qui range un assistant sous son application est
    /// écrite par l'extension sur une AUTRE file que la ligne du flux : les deux peuvent arriver
    /// dans deux lectures différentes, et sans sursis l'assistant de Discord sonnerait sous son
    /// propre nom avant que Discord ne le réclame.
    private var sursisParoles: [String: Date] = [:]
    /// Sursis avant d'annoncer une première parole. 10 secondes : la lecture des flux passe
    /// toutes les 2 secondes (`cadenceFlux`), donc cinq passages, et la file des identités de
    /// l'extension rend la ligne G dans la foulée du flux.
    static let sursisParole: TimeInterval = 10
    /// Les premières paroles connues du registre, recopiées pour l'affichage. C'est ce qui permet
    /// à la rubrique de dire « 1re fois » aujourd'hui, et de ne plus le dire demain.
    private(set) var premièresParoles: [String: Date] = [:]
    /// Les moments des notifications de première parole déjà envoyées, pour le plafond horaire.
    private var notificationsDeParole: [Date] = []
    /// Notifications de première parole par heure glissante. 5 : après la ligne de base, une
    /// journée ordinaire en produit une poignée ; une rafale de vingt vient d'une mise à jour ou
    /// d'une installation, et vingt notifications ne sont pas une information, c'est une punition.
    /// Au delà, la ligne va au journal et à la rubrique, jamais à l'écran.
    static let plafondParolesParHeure = 5
    /// Combien de premières paroles n'ont PAS été annoncées à l'écran depuis le lancement, plafond
    /// horaire ou jour de la ligne de base. Ce chiffre se voit : une notification qui n'est pas
    /// envoyée doit rester un fait mesuré.
    private(set) var parolesTues = 0
    /// Les dernières paroles ont elles été rafraîchies dans cette session. Une fois par lancement
    /// suffit : le rafraîchissement ne sert qu'à l'ordre d'oubli du registre, pas à une décision.
    private var paroleRafraîchie = false

    // MARK: Qui se cache derrière « Émetteur non nommé », D69

    /// LES PROGRAMMES QUE MACOS N'A PAS SU NOMMER, PAR LEUR CHEMIN.
    ///
    /// LE TROU, MESURÉ SUR SA CAPTURE DU 18 SEPTEMBRE 2026. La ligne « Émetteur non nommé »
    /// portait 2620 flux sortants, 2788 entrants et 65,2 Mo reçus, plus que Telegram et Claude
    /// réunis, et c'était la SEULE ligne dont l'interrupteur était gris. Du trafic que Vigyl ne
    /// savait ni nommer ni couper, sur son capteur le plus abouti.
    ///
    /// CE QUE LA MESURE A DONNÉ, sur le fichier du 18 septembre, dix lignes I sans identifiant :
    ///
    ///     3  /usr/sbin/mDNSResponder POUR .../Antigravity IDE.app/.../language_server_macos_arm
    ///     3  /usr/sbin/mDNSResponder
    ///     3  .../Antigravity IDE.app/.../language_server_macos_arm
    ///     1  /usr/libexec/tipsd
    ///
    /// QUATRE PROGRAMMES POUR 5408 FLUX, et ce ne sont pas des paquets, ce sont des EXÉCUTABLES.
    /// `mDNSResponder` et un serveur de langage n'ont pas d'identifiant de paquet parce qu'ils
    /// n'en ont pas du tout : macOS ne peut pas en fabriquer un. Narc ne pourra jamais les nommer
    /// autrement que par leur chemin, et c'est une limite du système, pas un défaut à corriger.
    ///
    /// ET C'EST POURQUOI L'INTERRUPTEUR RESTE GRIS. `mDNSResponder` est le résolveur DNS du
    /// système : un interrupteur unique sur cette ligne couperait la résolution de noms de tout le
    /// Mac en un clic. Les nommer d'abord, décider de les couper ensuite, jamais l'inverse.
    private(set) var programmesSansNom: [String] = []
    private static let programmesSansNomMaximum = 200
    private(set) var programmesSansNomOubliés = 0

    /// Range un chemin appris par une ligne I dont l'identifiant de paquet est vide. Appelé même
    /// pendant le rattrapage : la table doit être complète au premier affichage.
    private func apprendProgrammeSansNom(_ chemin: String) {
        let propre = chemin.trimmingCharacters(in: .whitespaces)
        guard !propre.isEmpty, !programmesSansNom.contains(propre) else { return }
        programmesSansNom.append(propre)
        if programmesSansNom.count > Self.programmesSansNomMaximum {
            programmesSansNom.removeFirst()
            programmesSansNomOubliés += 1
        }
    }

    private(set) var règlesNarc: RèglesNarc = .vide
    private(set) var règlesNarcIllisibles: String?
    private let fichierRèglesNarc: URL
    private let journalDébogageUnifié = Logger(subsystem: "com.emm.Vigyl", category: "débogage")
    let débogage: JournalDébogage
    let shield: Shield
    let quarantaineStore: Quarantaine
    let surface: SurfaceExécution
    let capteurArrivées: CapteurArrivées
    let capteurAnalyse: CapteurAnalyse
    let capteurApplications: CapteurApplications
    /// La section Crypto, étape 1 (« Ton coffre », 3 novembre 2026).
    let gardeCrypto: GardeCrypto
    private(set) var coffre: ÉtatDuCoffre?
    private(set) var lectureDuCoffre = false
    /// Les alertes de portefeuille déjà notifiées pendant cette session : une notification par état.
    private var alertesCryptoNotifiées: Set<String> = []
    @ObservationIgnored private var extensionsTracées: [String: String] = [:]

    static let intervalleDuCoffre: Duration = .seconds(15 * 60)

    fileprivate func boucleDuCoffre() async {
        try? await Task.sleep(for: .seconds(60))
        if coffre == nil { await relisLeCoffre() }
        while !Task.isCancelled {
            try? await Task.sleep(for: Self.intervalleDuCoffre)
            await relisLeCoffre()
        }
    }

    func gardeLeCoffre(_ app: AppPortefeuille) async {
        await gardeCrypto.garde(app, maintenant: horloge.maintenant())
        trace("crypto", String(localized: "mise sous garde par toi : \(app.nom), équipe \(app.équipe ?? "aucune")", comment: "Texte de Vigyl : trace, constat ou notification"))
        await relisLeCoffre()
    }

    func libèreDuCoffre(_ app: AppPortefeuille) async {
        await gardeCrypto.libère(app.chemin)
        trace("crypto", String(localized: "retirée de la garde par toi : \(app.nom)", comment: "Texte de Vigyl : trace, constat ou notification"))
        await relisLeCoffre()
    }
    private(set) var identitésPartagées: [IdentitéPartagée] = []
    private(set) var identitésÀRegarder: [IdentitéPartagée] = []
    private(set) var applicationsVues = 0
    private(set) var duréeApplicationsMs = 0
    private(set) var règles: ÉtatRègles?
    /// LA CROISSANCE DES RÈGLES D'APPLE, un relevé par version de XProtect. Lue du disque au
    /// démarrage par le capteur : l'accueil la dessine, il ne la calcule pas.
    private(set) var historiqueRègles: [RelevéRègles] = []
    private(set) var analyses: [Analyse] = []
    private var tâches: [Task<Void, Never>] = []
    private var derniersVerdicts: [String: VerdictContrôle] = [:]
    private var fichierVerdicts: URL { dossierJournal.deletingLastPathComponent().appendingPathComponent("Posture/verdicts.json") }

    // MARK: Performance, l'état (voir Performance.swift)

    /// La dernière heure de relevés, pour les courbes de la rubrique. Les 7 jours sont sur le disque.
    private(set) var relevésPerformance: [RelevéPerformance] = []
    private(set) var momentsMarqués: [MomentMarqué] = []
    func retireLeMoment(_ id: UUID) {
        momentsMarqués.removeAll { $0.id == id }
        écrisLesMomentsMarqués()
        trace("performance", String(localized: "moment marqué retiré par toi", comment: "Trace de la rubrique Performance"))
    }
    /// La dernière photo des programmes lourds, marquée ou non : c'est elle que l'assistant lit.
    private(set) var dernièrePhoto: MomentMarqué?
    var momentÀExpliquer: MomentMarqué?
    /// Vrai pendant la photo d'un moment : le bouton ne se déclenche pas deux fois.
    private(set) var photoEnCours = false
    /// Les 24 h avant le démarrage et les 2 h juste après, relues sur le disque. Voir
    /// `PériodesDuDémarrage` : c'est ce qui dira si le Mac dérive depuis qu'il est allumé.
    private(set) var périodesDuDémarrage: PériodesDuDémarrage?
    private var dossierPerformance: URL { dossierJournal.deletingLastPathComponent().appendingPathComponent("Performance", isDirectory: true) }

    init(horloge: any Horloge = HorlogeSystème(), dossier: URL? = nil) {
        self.horloge = horloge
        let base = dossier ?? FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Vigyl/Journal", isDirectory: true)
        dossierJournal = base
        finDuJourDesTriplets = Self.finDuJour(horloge.maintenant())
        journal = Journal(dossier: base, horloge: horloge)
        débogage = JournalDébogage(dossier: base.deletingLastPathComponent().appendingPathComponent("Débogage", isDirectory: true), horloge: horloge)
        capteurPosture = CapteurPosture(horloge: horloge)
        let racine = base.deletingLastPathComponent()
        fichierRéglages = racine.appendingPathComponent("Réglages/réglages.json")
        fichierRèglesNarc = racine.appendingPathComponent("Réglages/règles-narc.json")
        shield = Shield(dossier: racine.appendingPathComponent("Shield", isDirectory: true), horloge: horloge)
        registreParoles = RegistreParoles(dossier: racine.appendingPathComponent("Réseau", isDirectory: true), horloge: horloge)
        quarantaineStore = Quarantaine(dossier: racine.appendingPathComponent("Quarantaine", isDirectory: true), horloge: horloge)
        surface = SurfaceExécution(dossier: racine.appendingPathComponent("Surface", isDirectory: true), horloge: horloge)
        capteurArrivées = CapteurArrivées(dossier: racine.appendingPathComponent("Arrivées", isDirectory: true), horloge: horloge)
        capteurAnalyse = CapteurAnalyse(dossier: racine.appendingPathComponent("Règles", isDirectory: true), horloge: horloge)
        capteurApplications = CapteurApplications(dossier: racine.appendingPathComponent("Applications", isDirectory: true), horloge: horloge)
        gardeCrypto = GardeCrypto(dossier: racine.appendingPathComponent("Crypto", isDirectory: true))
        // Tout ce qui n'est pas construit est aveugle, jamais vert (D5).
        états = [
            .intention: .arrêté(depuis: horloge.maintenant()),
            .surfaceExécution: .arrêté(depuis: horloge.maintenant()),
            .posture: .arrêté(depuis: horloge.maintenant()),
            .persistance: .arrêté(depuis: horloge.maintenant()),
            .réseau: .aveugle(raison: .pasConstruit),
            .arrivées: .arrêté(depuis: horloge.maintenant()),
            .analyse: .arrêté(depuis: horloge.maintenant()),
            .applications: .arrêté(depuis: horloge.maintenant()),
            .intrusion: .arrêté(depuis: horloge.maintenant()),
        ]
    }

    // MARK: Cycle de vie

    func démarre() {
        guard démarréeLe == nil else { return }
        démarréeLe = horloge.maintenant()
        trace("vigie", String(localized: "démarrage, journal dans \(dossierJournal.path)", comment: "Texte de Vigyl : trace, constat ou notification"))
        if let binaire = Bundle.main.executableURL,
           let date = try? binaire.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate {
            trace("vigie", String(localized: "binaire construit le \(date.formatted(date: .abbreviated, time: .standard)), lancé depuis \(Bundle.main.bundlePath)", comment: "Texte de Vigyl : trace, constat ou notification"))
        }
        let fuseau = TimeZone.current
        let décalage = fuseau.secondsFromGMT() / 60
        trace("vigie", String(localized: "fuseau horaire \(fuseau.identifier), UTC\(décalage >= 0 ? "+" : "-")\(abs(décalage) / 60)\(abs(décalage) % 60 == 0 ? "" : String(format: ":%02d", abs(décalage) % 60))", comment: "Texte de Vigyl : trace, constat ou notification"))
        // AXIsProcessTrusted lit l'état, il ne le demande jamais : aucune invite ne peut en sortir.
        accessibilitéDétenue = AXIsProcessTrusted()
        trace("droits", String(localized: "Accessibilité détenue par ce processus : \(accessibilitéDétenue ? String(localized: "OUI", comment: "Mot d'une trace") : String(localized: "non", comment: "Mot d'une trace"))", comment: "Texte de Vigyl : trace, constat ou notification"))
        // L'ÉTAT « NE RÉPOND PAS » DE WINDOWSERVER, pour l'onglet Activité du panneau (voir
        // ReponseDesApps.swift) : la ligne dit si les fonctions privées ont été trouvées.
        trace("droits", RéponseDesApps.disponible
              ? String(localized: "état « ne répond pas » des applications : lisible (\(RéponseDesApps.description))", comment: "Texte de Vigyl : trace, constat ou notification")
              : String(localized: "état « ne répond pas » des applications : illisible sur ce macOS, la colonne ne s'affiche pas", comment: "Texte de Vigyl : trace, constat ou notification"))
        // QUI A L'ACCÈS COMPLET AU DISQUE, lu dans la base de macOS, hors de l'acteur principal
        // (voir AccesDeMacOS.swift). Une ligne par lancement : le nom exact derrière chaque entrée
        // de Réglages Système, que l'écran ne montre pas.
        Task {
            let lecture = await Task.detached(priority: .utility) { AccèsDeMacOS.accèsCompletAuDisque() }.value
            switch lecture {
            case .refusé(let raison):
                trace("droits", String(localized: "accès complet au disque : la liste de macOS n'a pas pu être lue (\(raison))", comment: "Texte de Vigyl : trace, constat ou notification"))
            case .lu(let entrées):
                let liste = entrées.map { e in
                    let état = switch e.valeur {
                    case 2: String(localized: "accordé", comment: "Mot d'une trace : accès complet au disque")
                    case 0: String(localized: "refusé", comment: "Mot d'une trace : accès complet au disque")
                    default: String(localized: "valeur \(e.valeur)", comment: "Mot d'une trace : accès complet au disque")
                    }
                    return "\(e.client) \(état)"
                }.joined(separator: " ; ")
                trace("droits", String(localized: "accès complet au disque selon macOS, \(entrées.count) entrées : \(liste)", comment: "Texte de Vigyl : trace, constat ou notification ; accordé au pluriel par le catalogue"))
            }
        }
        do {
            réglages = try Réglages.lis(depuis: fichierRéglages)
            PagesMontrées.partagé.crypto = réglages.gardeCrypto
            trace("réglages", String(localized: "lecture détaillée des éléments d'ouverture : \(réglages.lectureDétaillée.titre)", comment: "Texte de Vigyl : trace, constat ou notification"))
        } catch {
            // Illisible : on garde les défauts en mémoire et on n'écrit RIEN par dessus (règle 1).
            réglagesIllisibles = String(describing: error)
            trace("réglages", String(localized: "ÉCHEC de lecture, défauts en mémoire, fichier laissé intact : \(String(describing: error))", comment: "Texte de Vigyl : trace, constat ou notification"))
        }
        do {
            règlesNarc = try RèglesNarc.lis(depuis: fichierRèglesNarc)
            if !règlesNarc.applicationsBloquées.isEmpty {
                trace("narc", String(localized: "\(règlesNarc.applicationsBloquées.count) applications bloquées par tes règles", comment: "Accordé au pluriel par le catalogue"))
            }
        } catch {
            règlesNarcIllisibles = String(describing: error)
            trace("narc", String(localized: "ÉCHEC de lecture des règles, aucune règle en mémoire, fichier laissé intact : \(String(describing: error))", comment: "Texte de Vigyl : trace, constat ou notification"))
        }
        // LE JOURNAL D'ABORD, LES CAPTEURS ENSUITE. Mesuré le 20 septembre 2026 : les huit capteurs
        // démarraient en parallèle de l'ouverture du journal, et `Journal.ajoute` jette
        // `autreÉcrivain` tant que le verrou n'est pas pris. Au démarrage de 10 h 57 la fenêtre a
        // duré 1,79 s (30,414 → 32,234), pendant que huit capteurs écrivaient leurs lignes de base.
        // Un constat émis là dedans était perdu, avec un message qui accusait à tort une deuxième
        // instance de Vigyl. `ouvreEtBat` lance les capteurs dès que le verrou est pris, et garde la
        // vérification d'intégrité (1,4 s pour 36 712 lignes) pour après, parce qu'elle ne protège
        // rien : c'est le verrou qui protège.
        tâches.append(Task { await self.ouvreEtBat() })
        tâches.append(Task { await Bienvenue.partagé.attend(); self.démarreLeJournalDuDisque() })
        tâches.append(Task { [weak self] in
            let annonces = NotificationCenter.default.notifications(named: NSApplication.didBecomeActiveNotification)
            for await _ in annonces {
                guard let self else { return }
                await self.relitLesNotifications()
            }
        })
    }

    private func démarreLeJournalDuDisque() {
        // LE JOURNAL DU DISQUE, dans son propre dossier : ce n'est pas un capteur de sécurité, il ne touche
        // pas au journal chaîné.
        JournalDuDisque.partagé.démarre(dossier: dossierJournal.deletingLastPathComponent().appendingPathComponent("Disque", isDirectory: true),
                                        trace: { [weak self] in self?.trace("ménage", $0) },
                                        prévient: { [weak self] perdu, pris in
            let noms = pris.map { LieuxDuDisque.nom($0.lieu).titre + " (" + Octets.lisible(Int(clamping: $0.octets)) + ")" }.joined(separator: ", ")
            self?.notifie(.placeDuDisque, titre: String(localized: "\(Octets.lisible(Int(clamping: perdu))) de moins en 24 heures", comment: "Titre d'une notification, place du disque"),
                          corps: noms.isEmpty ? String(localized: "Clique pour voir ce qui a pris ta place.", comment: "Notification, place du disque") : String(localized: "Le plus gros : \(noms).", comment: "Notification, place du disque"),
                          infos: ["ménage": "1"])
        })
    }

    /// Le jour où Vigyl a commencé, s'il a moins de 30 jours : « aucune alerte en 30 jours » serait faux avant. La date est celle
    /// du dossier du journal, créé au premier lancement.
    var surveilleDepuisMoinsDe30Jours: String? {
        guard let d = try? dossierJournal.resourceValues(forKeys: [.creationDateKey]).creationDate,
              horloge.maintenant().timeIntervalSince(d) < 30 * 86_400 else { return nil }
        return d.formatted(.dateTime.day().month(.wide).locale(Langue.locale))
    }

    // MARK: Capteur 5, Narc

    /// Au démarrage on LIT, on ne demande rien. Charger les préférences de filtre n'ouvre
    /// aucune boîte ; c'est `saveToPreferences` qui en ouvre une, et il est sur un bouton.
    private func litNarc() async {
        versionsNarc = await capteurNarc.versions()
        if versionsNarc.rechargementNécessaire {
            trace("narc", String(localized: "extension en place : version \(versionsNarc.installée ?? String(localized: "aucune", comment: "Mot d'une trace")), embarquée : \(versionsNarc.embarquée ?? "?")", comment: "Texte de Vigyl : trace, constat ou notification"))
        } else if let v = versionsNarc.installée {
            trace("narc", String(localized: "extension en place : version \(v), la même que celle embarquée", comment: "Texte de Vigyl : trace, constat ou notification"))
        }
        await Narc.remplaceVeilleSiAncienne { [weak self] t in Task { @MainActor [weak self] in self?.trace("vigyl", t) } }
        guard Narc.dansApplications else {
            let chemin = Bundle.main.bundlePath
            étapeNarc = .horsApplications(chemin: chemin)
            états[.réseau] = .aveugle(raison: .réglageManquant(String(localized: "Vigyl doit être dans /Applications pour charger son extension réseau. Il tourne depuis \(chemin).", comment: "Texte de Vigyl : trace, constat ou notification")))
            trace("narc", String(localized: "hors /Applications, activation impossible : \(chemin)", comment: "Texte de Vigyl : trace, constat ou notification"))
            return
        }
        guard let lu = await capteurNarc.litLaConfiguration() else {
            états[.réseau] = .aveugle(raison: .extensionAbsente)
            trace("narc", String(localized: "préférences de filtre illisibles, capteur aveugle", comment: "Texte de Vigyl : trace, constat ou notification"))
            return
        }
        // On dit ce qu'on a LU, en entier : une configuration trouvée peut ne pas être la
        // nôtre, et « configuré » sans dire par qui ne veut rien dire.
        let parQui = lu.fournisseur.map { $0 == Narc.identifiant ? String(localized: "par l'extension de Vigyl", comment: "Texte de Vigyl : trace, constat ou notification") : String(localized: "par \($0), PAS par l'extension de Vigyl", comment: "Texte de Vigyl : trace, constat ou notification") } ?? String(localized: "sans fournisseur nommé", comment: "Texte de Vigyl : trace, constat ou notification")
        let nom = lu.description.map { String(localized: ", nommé « \($0) »", comment: "Texte de Vigyl : trace, constat ou notification") } ?? ""
        if lu.configuré && lu.actif && lu.estÀNous {
            étapeNarc = .filtreConfiguré
            états[.réseau] = .actif(dernierPassage: horloge.maintenant())
            trace("narc", String(localized: "filtre déjà configuré et actif, \(parQui)\(nom)", comment: "Texte de Vigyl : trace, constat ou notification"))
            ouvreLeCanalNarc()
            réappliqueD106()
            // UNE MISE À JOUR REMPLACE AUSSI SON EXTENSION. macOS n'a rien à redemander pour une version plus récente de la
            // même équipe (vu le 27 décembre 2026 à 19:05:26 : Veille passée de 1 à 2 en 0,4 s, sans fenêtre). Jusque là chaque
            // mise à jour laissait l'ancien filtre tourner jusqu'à un clic sur « Recharger l'extension », que personne ne
            // savait devoir faire. Seulement si le filtre est à Vigyl et allumé, et jamais pour revenir en arrière.
            if let i = versionsNarc.installée, let e = versionsNarc.embarquée, i.compare(e, options: .numeric) == .orderedAscending { activeNarc(parVigyl: true) }
        } else if lu.configuré && !lu.estÀNous {
            états[.réseau] = .aveugle(raison: .erreur(String(localized: "Une configuration de filtre existe déjà, \(parQui). Vigyl n'y touche pas.", comment: "Texte de Vigyl : trace, constat ou notification")))
            étapeNarc = .échec(String(localized: "Configuration de filtre existante \(parQui)\(nom)", comment: "Texte de Vigyl : trace, constat ou notification"))
            trace("narc", String(localized: "configuration existante \(parQui)\(nom) : Vigyl n'y touche pas", comment: "Texte de Vigyl : trace, constat ou notification"))
        } else {
            états[.réseau] = .aveugle(raison: .extensionAbsente)
            trace("narc", String(localized: "filtre \(lu.configuré ? String(localized: "configuré \(parQui)\(nom) mais éteint") : String(localized: "pas configuré")), en attente de ton geste", comment: "Texte de Vigyl : trace, constat ou notification"))
        }
    }

    func activeNarc(parVigyl: Bool = false) {
        trace("narc", parVigyl ? String(localized: "remplacement de l'extension par la version \(versionsNarc.embarquée ?? "?"), fait par Vigyl", comment: "Texte de Vigyl : trace, constat ou notification")
              : String(localized: "activation demandée par toi", comment: "Texte de Vigyl : trace, constat ou notification"))
        capteurNarc.active { [weak self] étape in
            // `[weak self]` est repris DANS la tâche : reprendre la variable capturée par la
            // fermeture extérieure est une erreur en mode Swift 6, et un avertissement ici.
            Task { @MainActor [weak self] in
                guard let self else { return }
                // Filtre déjà configuré : c'est un rechargement, l'état du filtre ne bouge pas, MÊME
                // sur un échec. L'ancienne extension tourne toujours : remplacer la page Réseau par
                // « échec » cachait des connexions qui continuaient d'arriver. L'échec se lit dans
                // l'étape affichée en bas de la page.
                if self.étapeNarc == .filtreConfiguré {
                    self.montreLÉtape(étape)
                } else {
                    self.étapeNarc = étape
                }
                self.trace("narc", étape.texte)
                if étape == .activée { self.versionsNarc = await self.capteurNarc.versions() }
                // On N'ENCHAÎNE PAS sur la configuration du filtre. Charger l'extension et
                // allumer le filtre sont deux gestes, deux boîtes système, et surtout deux
                // mesures : si on les enchaîne et que ça rate, on ne sait pas laquelle a raté.
            }
        }
    }

    private func montreLÉtape(_ étape: ÉtapeNarc) {
        effacementDeLÉtape?.cancel()
        dernièreÉtapeActivation = étape
        guard étape == .activée else { return }
        effacementDeLÉtape = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(6)) } catch { return }
            self?.dernièreÉtapeActivation = nil
        }
    }
    @ObservationIgnored private var effacementDeLÉtape: Task<Void, Never>?

    /// LE FILTRE PEUT S'ÉTEINDRE SANS VIGYL : un interrupteur dans Réglages Système, un autre outil.
    /// Jusqu'au 27 décembre 2026 la configuration n'était lue qu'au lancement, et la page Réseau
    /// restait « active » sur un filtre éteint. Relue toutes les 60 secondes, avec le battement.
    private func vérifieQueLeFiltreTourne() async {
        guard Narc.dansApplications, litLesFlux, let lu = await capteurNarc.litLaConfiguration() else { return }
        let tourne = lu.configuré && lu.actif && lu.estÀNous
        if !tourne, étapeNarc == .filtreConfiguré {
            étapeNarc = .pasDemandé
            états[.réseau] = .aveugle(raison: .extensionAbsente)
            // Rien n'est plus coupé : la page Crypto ne doit pas dire le contraire.
            for b in blocagesD106.values where b.filtreActif {
                blocagesD106[b.clé] = BlocageD106(clé: b.clé, nom: b.nom, chemin: b.chemin, identités: b.identités,
                                                  depuis: b.depuis, filtreActif: false)
            }
            trace("narc", String(localized: "le filtre réseau de Vigyl a été éteint hors de Vigyl : plus aucune connexion n'est vue ni coupée", comment: "Texte de Vigyl : trace, constat ou notification"))
        } else if tourne, étapeNarc != .filtreConfiguré {
            étapeNarc = .filtreConfiguré
            états[.réseau] = .actif(dernierPassage: horloge.maintenant())
            trace("narc", String(localized: "le filtre réseau de Vigyl est rallumé", comment: "Texte de Vigyl : trace, constat ou notification"))
            réappliqueD106()
        }
    }

    static let cadenceFlux: TimeInterval = 2

    /// Autorise la lecture des flux. Appelé au démarrage quand le filtre est déjà configuré,
    /// et après une configuration réussie. Lance la boucle de relecture.
    private func ouvreLeCanalNarc() {
        guard !litLesFlux else { return }
        litLesFlux = true
        trace("narc", String(localized: "lecture des flux activée, dossier \(LecteurFlux.dossier)", comment: "Texte de Vigyl : trace, constat ou notification"))
        Task {
            // Le registre des paroles AVANT la première lecture : sans lui, le rattrapage du jour
            // trouverait toutes les applications inconnues.
            await chargeLeRegistreDesParoles()
            // Les règles écrites sur disque font foi : on les remet à chaque démarrage, pour
            // qu'une remise ratée la veille ne laisse pas l'extension avec une liste périmée.
            if !règlesNarc.applicationsBloquées.isEmpty { await remetLesRèglesÀNarc() }
            while !Task.isCancelled && litLesFlux {
                SurveillantPrincipal.partagé.marque(String(localized: "relevé réseau", comment: "Étiquette d\'une pause de l\'acteur principal"))
                await relèveLesFlux()
                try? await Task.sleep(for: .seconds(Self.cadenceFlux))   // sommeil : try? admis, une annulation n'est pas un défaut
            }
        }
    }

    /// Lit ce que l'extension a écrit depuis le dernier passage. Hors de l'acteur principal
    /// pour la lecture, retour dessus pour l'état : à mille flux par minute, dix secondes de
    /// fichier font environ 170 lignes, ce qui ne doit pas bloquer l'interface.
    /// Une durée d'horloge continue en millisecondes entières, pour les traces.
    nonisolated static func ms(_ d: Duration) -> Int {
        Int(d.components.seconds * 1000 + d.components.attoseconds / 1_000_000_000_000_000)
    }

    private func relèveLesFlux() async {
        guard litLesFlux else { return }
        let lecteur = lecteurFlux
        if !rattrapageFait { rattrapageEnCours = true }
        defer {
            if rattrapageEnCours { rattrapageEnCours = false }
            rattrapageFait = true
        }
        // DEUX LECTURES D'HORLOGE, ET LA DIFFÉRENCE EST MESURÉE.
        //
        // La première sert à CHOISIR LE FICHIER, `<date>.tsv` : elle doit être prise avant la
        // lecture, sinon un relevé lancé à 23 h 59 min 59 s lirait le fichier du lendemain.
        let ouvertureDeLaLecture = horloge.maintenant()
        let chronoLecture = Chrono()
        let départ = ContinuousClock.now
        do {
            // Au rattrapage, chaque ligne lue va droit dans la préparation, sans être gardée :
            // voir `LecteurFlux.lis`. L'agrégat part en copie et revient rempli.
            let agrégatDeDépart = agrégatFlux
            let seuilSonde = blocageDepuis.values.min()
            let (lecture, entrée, sortie, préparéÀLaLecture) = try await Task.detached(priority: .utility) {
                let entrée = ContinuousClock.now
                if lecteur.prochaineEstUnRattrapage {
                    var p = RattrapagePréparé(agrégat: agrégatDeDépart)
                    let l = try lecteur.litLesNouveautés(maintenant: ouvertureDeLaLecture) { f in
                        Vigie.ajoute(f, à: &p, seuilSonde: seuilSonde)
                    }
                    p.derniers = Array(p.derniers.suffix(200))
                    return (l, entrée, ContinuousClock.now, Optional(p))
                }
                let l = try lecteur.litLesNouveautés(maintenant: ouvertureDeLaLecture)
                return (l, entrée, ContinuousClock.now, RattrapagePréparé?.none)
            }.value
            let maintenant = horloge.maintenant()
            // Un écart qui se voit se dit. 0,5 seconde : en dessous, aucune sonde ne change d'une
            // seconde entière, donc rien n'est visible et une ligne de plus ne serait que du bruit.
            let attente = maintenant.timeIntervalSince(ouvertureDeLaLecture)
            if attente >= 0.5 {
                trace("narc", String(localized: "lecture de \(Self.tailleLisible(lecture.octetsLus)) en ", comment: "Texte de Vigyl : trace, constat ou notification")
                      + String(localized: "\(attente.formatted(.number.precision(.fractionLength(2)).locale(Langue.locale))) s : les faits de ce relevé sont datés ", comment: "Texte de Vigyl : trace, constat ou notification")
                      + String(localized: "d'APRÈS la lecture, pas d'avant.", comment: "Texte de Vigyl : trace, constat ou notification")
                      + String(localized: " Attente avant de démarrer \(Self.ms(entrée - départ)) ms, lecture \(Self.ms(sortie - entrée)) ms (dont disque \(lecture.msDisque) ms, le reste au découpage des lignes), retour \(Self.ms(ContinuousClock.now - sortie)) ms.", comment: "Texte de Vigyl : trace, constat ou notification")
                      + { let v = chronoLecture.écoulé().veilleMs
                          return v >= Self.veilleDite ? String(localized: " Dont \(v) ms Mac en veille.", comment: "Texte de Vigyl : trace, constat ou notification") : "" }())
            }
            if let ancien = lecture.basculeDepuis {
                // Dit à chaque changement : l'heure de Vigyl à laquelle l'extension a changé de
                // jour, comparée au minuit de Vigyl, mesure le désaccord de fuseau entre les deux.
                trace("narc", String(localized: "l'extension a changé de fichier de jour : \(ancien) lu jusqu'au bout, suite dans \((lecture.fichier as NSString).lastPathComponent), à \(maintenant.formatted(date: .omitted, time: .standard)) heure de Vigyl, fuseau de Vigyl \(TimeZone.current.identifier)", comment: "Texte de Vigyl : trace, constat ou notification"))
            }
            // MINUIT : la page dit « depuis minuit », les compteurs repartent donc avec le fichier du
            // jour. Jusqu'au 27 décembre 2026 ils ne repartaient qu'au lancement de Vigyl : au
            // troisième jour allumé, « depuis minuit » voulait dire « depuis trois jours ».
            if lecture.basculeDepuis != nil {
                agrégatFlux = AgrégatFlux()
                coupuresVivantesDuJour = 0
            }
            // Une lecture qui réussit après une erreur : le réseau n'est plus aveugle.
            if case .aveugle(.erreur) = états[.réseau], étapeNarc == .filtreConfiguré {
                états[.réseau] = .actif(dernierPassage: maintenant)
            }
            agrégatFlux.débute(relevé: maintenant)
            sondeRelevé = [:]
            // L'ENCAISSEMENT EST SUR L'ACTEUR PRINCIPAL, ET IL SE CHRONOMÈTRE.
            //
            // On le mesure à chaque relevé plutôt que de l'estimer une fois : c'est le chiffre
            // qui dira quand la boucle devra quitter l'acteur principal, et à quel prix.
            let débutEncaissement = horloge.maintenant()
            // LA BOUCLE REND LA MAIN, ET C'EST TOUT CE QU'ON LUI DEMANDE.
            //
            // ON NE DÉPLACE DONC RIEN, ON DÉCOUPE. Sortir l'encaissement de l'acteur principal
            // aurait touché six états à la fois pour un défaut dont personne n'a encore montré
            // qu'il coûtait autre chose qu'un figement. Quinze lignes contre trois cents, et la
            // mesure ci dessous dira si ça suffit.
            //
            // 1800 LIGNES PAR TRANCHE, ET C'EST SA MESURE QUI A CORRIGÉ MON CALCUL.
            //
            // J'avais posé 3000 sur la moyenne : 1237 ms pour 251 966 lignes font 4,9 µs par ligne,
            // donc environ 3400 lignes dans une trame de 16,7 ms à 60 Hz. Son lancement de 13:54:44
            // a rendu 277 123 lignes en 1374 ms avec une plus longue pause de 27 ms, soit 9 µs par
            // ligne sur la tranche la PLUS DENSE, presque le double de la moyenne.
            //
            // LA MOYENNE NE DIT RIEN DU PIRE CAS, et c'est le pire cas qu'on voit. Les 222 575
            // relevés d'octets ne touchent que deux compteurs ; les 52 918 flux, eux, construisent
            // une chaîne de triplet, l'insèrent dans un ensemble et poussent dans la liste des
            // derniers flux. Une tranche qui tombe sur une rafale de flux coûte donc le double.
            //
            // À 9 µs par ligne, une trame tient 1850 lignes. 1800 passe dessous, et fait 154
            // tranches sur son fichier de 14 h au lieu de 92.
            let budgetTranche: Duration = .milliseconds(8)
            let lignesEntreDeuxRegards = 200
            let chronomètre = ContinuousClock()
            var msPlusLonguePause = 0
            var tranches = 0
            var index = 0
            let débutMédia = CACurrentMediaTime()
            // LE RATTRAPAGE SE PRÉPARE HORS DE L'ACTEUR PRINCIPAL, ET S'APPLIQUE D'UN COUP. Voir
            // `rattrapageEnCours`. L'agrégat est une structure `Sendable` : il est copié, rempli
            // ailleurs, puis remis en une affectation, donc UN seul recalcul des vues au lieu
            // d'un par tranche. Les lignes de diagnostic, peu nombreuses, restent encaissées ici :
            // elles nourrissent des tables de l'acteur principal.
            var préparé: RattrapagePréparé?
            if let p = préparéÀLaLecture {
                // Préparé PENDANT la lecture : la durée de la préparation est celle de la lecture.
                let msPréparation = Self.ms(entrée.duration(to: sortie))
                let chronoApplication = ContinuousClock.now
                agrégatFlux = p.agrégat
                tripletsVus.formUnion(p.triplets)
                fluxAnnoncés += p.fluxNouveaux
                derniersFlux = Array((derniersFlux + p.derniers).suffix(200))
                for d in p.diagnostics { encaisseDiagnostic(d, tracer: false) }
                for f in p.pourLaSonde { sondeBlocage(f) }
                trace("narc", String(localized: "rattrapage lu et préparé hors de l'acteur principal en \(msPréparation) ms, appliqué en \(Self.ms(chronoApplication.duration(to: .now))) ms", comment: "Texte de Vigyl : trace, constat ou notification"))
                préparé = p
                index = lecture.flux.count
            }
            while index < lecture.flux.count {
                SurveillantPrincipal.partagé.marque(String(localized: "encaissement réseau", comment: "Étiquette d\'une pause de l\'acteur principal"))
                let départ = chronomètre.now
                repeat {
                    let fin = min(index + lignesEntreDeuxRegards, lecture.flux.count)
                    for i in index..<fin { encaisse(lecture.flux[i], rattrapage: lecture.rattrapage) }
                    index = fin
                } while index < lecture.flux.count && départ.duration(to: chronomètre.now) < budgetTranche
                msPlusLonguePause = max(msPlusLonguePause, Int(départ.duration(to: chronomètre.now) / .milliseconds(1)))
                tranches += 1
                // UN SOMMEIL D'1 MS, PLUS `Task.yield`. Mesuré par `SurveillantPrincipal` au lancement
                // du 29 septembre à 21:13 : « acteur principal bloqué 12 fois, la plus longue 241 ms
                // pendant : encaissement réseau », alors que chaque tranche durait 12 ms au plus.
                // `Task.yield` remet la tâche dans la file principale, que la boucle vide d'un trait :
                // plusieurs tranches passaient dans la même itération, sans redessin entre elles.
                // Un sommeil, lui, sort la tâche de la file : la boucle se rendort, Core Animation
                // valide l'image, puis la tranche suivante reprend 1 ms plus tard. Coût : 1 ms par
                // tranche, soit environ 0,5 s sur les 505 tranches d'un rattrapage de 31 Mo.
                if index < lecture.flux.count { try? await Task.sleep(for: .milliseconds(1)) }
            }
            SurveillantPrincipal.partagé.marque(String(localized: "rendu réseau", comment: "Étiquette d\'une pause de l\'acteur principal"))
            rendsLesFluxDuRelevé()
            let msEncaissement = Int(horloge.maintenant().timeIntervalSince(débutEncaissement) * 1000)
            if msEncaissement >= 100, préparé == nil {
                let pirePause = SurveillantPrincipal.partagé.pauses(entre: débutMédia, et: CACurrentMediaTime()).max { $0.durée < $1.durée }
                let pire = pirePause?.durée
                trace("narc", String(localized: "\(lecture.flux.count) lignes encaissées", comment: "Accordé au pluriel par le catalogue") + String(localized: " en \(msEncaissement) ms sur ", comment: "Texte de Vigyl : trace, constat ou notification")
                      + String(localized: "l'acteur principal, en \(tranches) tranches, la plus longue de \(msPlusLonguePause) ms ; ", comment: "Texte de Vigyl : trace, constat ou notification")
                      + (pire.map { String(localized: "la plus longue pause sans redessin a duré \(Int(($0 * 1000).rounded())) ms.", comment: "Texte de Vigyl : trace, constat ou notification")
                                    + (pirePause.map { String(localized: " Pendant : \($0.récit).", comment: "Texte de Vigyl : trace, constat ou notification") } ?? "") }
                         ?? String(localized: "aucune pause sans redessin de plus de 33 ms.", comment: "Texte de Vigyl : trace, constat ou notification")))
            }
            rendsLaSondeDeBlocage(maintenant: maintenant)
            rendsLaSondeDUnicité()
            await rendsLesPremièresParoles(maintenant: maintenant)
            rendsLesRésolutionsMuettes()
            if lecture.rattrapage, let première = préparé?.première ?? lecture.flux.first?.horodatage {
                // UNE ligne pour tout le passé de la journée, au lieu des centaines d'avant.
                // Les trois genres sont comptés à part : un relevé d'octets n'est pas un flux,
                // et les confondre gonflerait le chiffre d'un facteur dix. Mesuré le 17 septembre
                // 2026 à 14:55 : 196437 lignes au total, dont une petite part de flux nouveaux.
                // Comptés pendant la préparation : deux passes de plus sur des millions de lignes
                // n'ont rien à faire sur l'acteur principal.
                let diagnostics = préparé?.diagnostics.count ?? lecture.flux.filter { $0.estDiagnostic }.count
                let relevés = préparé?.relevésOctets ?? lecture.flux.filter { $0.estRelevéOctets }.count
                let nouveaux = (préparé?.lignes ?? lecture.flux.count) - diagnostics - relevés
                trace("narc", String(localized: "rattrapage du fichier du jour : \(nouveaux) flux, ", comment: "Texte de Vigyl : trace, constat ou notification") + String(localized: "\(relevés) relevés d'octets", comment: "Accordé au pluriel par le catalogue")
                      + String(localized: " et ", comment: "Texte de Vigyl : trace, constat ou notification") + String(localized: "\(diagnostics) lignes de diagnostic", comment: "Accordé au pluriel par le catalogue") + String(localized: ", \(Self.tailleLisible(lecture.octetsLus)) lus, ", comment: "Texte de Vigyl : trace, constat ou notification")
                      + String(localized: "écrits entre \(première.formatted(Self.heureExtension)) et ", comment: "Texte de Vigyl : trace, constat ou notification")
                      + "\((préparé?.dernière ?? lecture.flux.last?.horodatage ?? première).formatted(Self.heureExtension)) ; "
                      + String(localized: "comptés mais pas retracés, leur heure d'écriture n'est pas celle de maintenant", comment: "Texte de Vigyl : trace, constat ou notification"))
                // QUI A ÉCRIT TOUT ÇA. Le 9 octobre 2026, 188,9 Mo à 8 h 32 contre 17,2 Mo à 12 h 24
                // le 7 : sans le nom des plus bavards, impossible de dire d'où vient un tel volume.
                if let p = préparé {
                    let bavards = p.lignesParApplication.sorted { $0.value > $1.value }.prefix(Self.bavardsDits)
                        .map { "\(NomApplication.nom(pour: $0.key)) \(Nombre.lisible($0.value))" }.joined(separator: ", ")
                    trace("narc", String(localized: "lignes du jour les plus nombreuses : \(bavards)", comment: "Texte de Vigyl : trace, constat ou notification"))
                }
            }
            if lecture.lignesIllisibles > 0 {
                lignesFluxIllisibles += lecture.lignesIllisibles
                trace("narc", String(localized: "\(lecture.lignesIllisibles) lignes illisibles", comment: "Accordé au pluriel par le catalogue") + String(localized: " dans \(lecture.fichier)", comment: "Texte de Vigyl : trace, constat ou notification"))
            }
        } catch {
            états[.réseau] = .aveugle(raison: .erreur(String(localized: "Le fichier des flux existe mais ne se lit pas : \(error.localizedDescription)", comment: "Texte de Vigyl : trace, constat ou notification")))
            trace("narc", String(localized: "ÉCHEC de lecture des flux : \(String(describing: error))", comment: "Texte de Vigyl : trace, constat ou notification"))
        }
    }

    /// Les 5 applications aux lignes les plus nombreuses, dites après un rattrapage.
    static let bavardsDits = 5

    /// Ce que `encaisse` ferait ligne par ligne au rattrapage, fait d'un trait hors de l'acteur
    /// principal. La sonde de blocage ne reçoit que les lignes postérieures au plus ancien blocage
    /// remis : elle ignore les autres de toute façon (`sondeBlocage`).
    nonisolated static func ajoute(_ f: FluxVu, à p: inout RattrapagePréparé, seuilSonde: Date?) {
        p.lignes += 1
        if p.première == nil { p.première = f.horodatage }
        p.dernière = f.horodatage
        p.lignesParApplication[f.application, default: 0] += 1
        if f.estDiagnostic { p.diagnostics.append(f); return }
        p.agrégat.encaisse(f)
        if let seuil = seuilSonde, f.horodatage >= seuil { p.pourLaSonde.append(f) }
        if f.estRelevéOctets { p.relevésOctets += 1; return }
        p.fluxNouveaux += 1
        p.triplets.insert((f.cléDeTrace + (f.bloqué ? "|B" : "")).hashValue)
        p.derniers.append(f)
        // 400 puis 200 : on ne garde que la fin, sans retirer une ligne à chaque flux.
        if p.derniers.count > 400 { p.derniers.removeFirst(200) }
    }

    /// Un flux annoncé par l'extension. Rien de lourd ici : cette méthode est sur le chemin
    /// de 24 flux en 4 secondes, mesurés par M7, et elle est sur l'acteur principal.
    /// `rattrapage` : la ligne vient du passé de la journée, relue au lancement. Elle nourrit
    /// les compteurs et les tables comme les autres, mais elle ne s'écrit pas dans le journal
    /// chaîné : une ligne de 11 h 33 horodatée 14 h 42 ne prouve rien et noie le reste.
    private func encaisse(_ flux: FluxVu, rattrapage: Bool) {
        // Une ligne de diagnostic de l'extension n'est ni un flux ni des octets : elle va au log,
        // avec l'heure où l'extension l'a écrite, qui peut précéder le lancement de l'app.
        if flux.estDiagnostic {
            encaisseDiagnostic(flux, tracer: !rattrapage)
            return
        }
        agrégatFlux.encaisse(flux)
        sondeBlocage(flux)
        // Un relevé d'octets nourrit les compteurs et rien d'autre : ni la liste des derniers
        // flux, ni le journal chaîné, qui n'a pas à recevoir une ligne toutes les 5 secondes.
        guard !flux.estRelevéOctets else { return }
        fluxAnnoncés += 1
        derniersFlux.append(flux)
        if derniersFlux.count > 200 { derniersFlux.removeFirst(derniersFlux.count - 200) }
        // Une seule ligne par correspondant ET par verdict : un correspondant d'abord laissé
        // passer puis coupé par la règle a ses deux lignes. Avant le 10 septembre 2026 le verdict
        // n'était pas écrit, et le log ne pouvait prouver aucune coupure. Le compteur voit tout.
        let maintenant = horloge.maintenant()
        if maintenant >= finDuJourDesTriplets {
            trace("narc", String(localized: "minuit : \(tripletsVus.count) correspondants de la veille oubliés, chacun sera redit une fois aujourd'hui", comment: "Texte de Vigyl : trace, constat ou notification"))
            tripletsVus.removeAll()
            finDuJourDesTriplets = Self.finDuJour(maintenant)
        }
        guard tripletsVus.insert((flux.cléDeTrace + (flux.bloqué ? "|B" : "")).hashValue).inserted else { return }
        // Le triplet est retenu même sans trace : un correspondant déjà vu ce matin ne redevient
        // pas une nouveauté parce que l'app vient de démarrer.
        guard !rattrapage else { return }
        // Mis de côté jusqu'à la fin du relevé, où `rendsLesFluxDuRelevé` décide : une ligne par
        // flux, ou une seule pour une rafale.
        fluxDuRelevé.append(flux)
    }

    /// LES FLUX NOUVEAUX D'UN RELEVÉ, ÉCRITS UN PAR UN, SAUF UNE RAFALE.
    ///
    /// 8 : le plus gros groupe ordinaire relevé dans ce même log est Brave, 6 flux dans un relevé
    /// (19:59:45) ; il garde ses lignes. La rafale de Discord en faisait 25.
    static let rafale = 8
    /// Extrémités nommées dans la ligne de rafale : de quoi voir de quel réseau il s'agit.
    static let extrémitésDansUneRafale = 3
    @ObservationIgnored private var fluxDuRelevé: [FluxVu] = []

    /// Une ligne N de l'extension, gardée jusqu'à la fin du relevé.
    private struct NomVu {
        let qui: String
        let heure: String
        let ligne: FluxVu
        let vers: String
        let part: Int
    }
    @ObservationIgnored private var nomsDuRelevé: [NomVu] = []
    static let rafaleDeNoms = 4
    /// Noms cités dans la ligne résumée : au delà, la ligne ne se lit plus d'un regard.
    static let nomsDansUneRafale = 8

    @ObservationIgnored private var déjàDits: [String: Date] = [:]
    @ObservationIgnored private var répétitionsTues = 0
    /// Une heure : assez pour qu'un nom qui revient toutes les minutes ne fasse qu'une ligne,
    /// assez court pour qu'une reprise le lendemain matin se voie.
    static let répétitionDite: TimeInterval = 3600

    /// Le prochain minuit local. Calendar et pas « + 86 400 » : un jour de changement d'heure dure
    /// 23 ou 25 heures.
    nonisolated static func finDuJour(_ d: Date) -> Date {
        let c = Calendar.current
        return c.date(byAdding: .day, value: 1, to: c.startOfDay(for: d)) ?? d.addingTimeInterval(86_400)
    }

    private func déjàDit(_ clé: String) -> Bool {
        let maintenant = horloge.maintenant()
        if let d = déjàDits[clé], maintenant.timeIntervalSince(d) < Self.répétitionDite {
            répétitionsTues += 1
            return true
        }
        déjàDits[clé] = maintenant
        // 5 000 clés : la table se vide de ce qui a expiré avant de grossir au delà.
        if déjàDits.count > 5_000 { déjàDits = déjàDits.filter { maintenant.timeIntervalSince($0.value) < Self.répétitionDite } }
        return false
    }

    private func rendsLesNomsDuRelevé() {
        guard !nomsDuRelevé.isEmpty else { return }
        let lus = nomsDuRelevé
        nomsDuRelevé.removeAll()
        var ordre: [String] = []
        var groupes: [String: [NomVu]] = [:]
        for n in lus {
            if groupes[n.qui] == nil { ordre.append(n.qui) }
            groupes[n.qui, default: []].append(n)
        }
        for qui in ordre {
            guard let g = groupes[qui], let premier = g.first, let dernier = g.last else { continue }
            if g.count <= Self.rafaleDeNoms {
                for n in g {
                    let nom = n.ligne.adresse.components(separatedBy: " POUR ").first ?? n.ligne.adresse
                    if déjàDit("N|\(n.qui)|\(nom)|\(n.ligne.port == 53)") { continue }
                    trace("narc", String(localized: "extension, écrit à \(n.heure) : nom d'hôte de \(n.qui) : \(Self.lisible(n.ligne.adresse))\(n.vers) ", comment: "Texte de Vigyl : trace, constat ou notification")
                          + String(localized: "(\(n.ligne.octetsEntrants) nommés sur \(n.ligne.octetsSortants) flux depuis le démarrage du filtre, \(n.part) %)", comment: "Texte de Vigyl : trace, constat ou notification"))
                }
                continue
            }
            // Le nom est la partie avant « POUR » : une requête DNS et la connexion qui suit portent
            // le même, et ne comptent qu'une fois.
            var noms: [String] = []
            for n in g {
                let nom = n.ligne.adresse.components(separatedBy: " POUR ").first ?? n.ligne.adresse
                if !noms.contains(nom) { noms.append(nom) }
            }
            let dns = g.filter { $0.ligne.port == 53 }.count
            let cités = noms.prefix(Self.nomsDansUneRafale).joined(separator: ", ")
                + (noms.count > Self.nomsDansUneRafale ? String(localized: " et \(noms.count - Self.nomsDansUneRafale) autres", comment: "Suite d'une liste coupée") : "")
            trace("narc", String(localized: "extension, écrit entre \(premier.heure) et \(dernier.heure) : \(noms.count) noms d'hôte de \(qui) : \(cités) ; \(dns) requêtes DNS et \(g.count - dns) connexions nommées ", comment: "Rafale de noms d'hôte d'une application, résumée en une ligne")
                  + String(localized: "(\(dernier.ligne.octetsEntrants) nommés sur \(dernier.ligne.octetsSortants) flux depuis le démarrage du filtre, \(dernier.part) %)", comment: "Texte de Vigyl : trace, constat ou notification"))
        }
    }

    private func rendsLesFluxDuRelevé() {
        // Les noms d'abord : ils précédaient les flux dans le log, comme dans le fichier.
        rendsLesNomsDuRelevé()
        guard !fluxDuRelevé.isEmpty else { return }
        let lus = fluxDuRelevé
        fluxDuRelevé.removeAll()
        // Groupés dans l'ordre de première apparition, pour que le log garde l'ordre d'arrivée.
        var ordre: [String] = []
        var groupes: [String: [FluxVu]] = [:]
        for f in lus {
            let clé = "\(f.application)|\(f.sortant)|\(f.bloqué)"
            if groupes[clé] == nil { ordre.append(clé) }
            groupes[clé, default: []].append(f)
        }
        for clé in ordre {
            guard let g = groupes[clé], let premier = g.first else { continue }
            let qui = premier.application.isEmpty ? String(localized: "émetteur non nommé", comment: "Texte de Vigyl : trace, constat ou notification") : premier.application
            let coupé = premier.bloqué ? String(localized: " COUPÉ", comment: "Flux coupé par une règle, collé à la trace") : ""
            // Pour un flux entrant, l'extrémité distante est l'origine, pas la destination.
            let phrase = premier.sortant ? String(localized: "flux sortant\(coupé) : \(qui) vers", comment: "Texte de Vigyl : trace, constat ou notification") : String(localized: "flux entrant\(coupé) : \(qui) depuis", comment: "Texte de Vigyl : trace, constat ou notification")
            if g.count <= Self.rafale {
                for f in g {
                    trace("narc", String(localized: "\(phrase) \(f.extrémité) en \(f.nomProtocole)", comment: "Trace d'un flux : qui, vers où, par quel protocole"))
                }
            } else {
                let protocoles = Array(Set(g.map(\.nomProtocole))).sorted().joined(separator: ", ")
                let premiers = g.prefix(Self.extrémitésDansUneRafale).map(\.extrémité).joined(separator: ", ")
                trace("narc", String(localized: "\(phrase) \(g.count) correspondants nouveaux dans ce relevé, en \(protocoles) : \(premiers) et \(g.count - Self.extrémitésDansUneRafale) autres", comment: "Rafale de flux d'un même émetteur, résumée en une ligne"))
            }
        }
    }

    /// Une ligne par application et par passage, au lieu d'une par nom. Une rafale de soixante
    /// résolutions devient donc une seule ligne, et les noms ne quittent pas le fichier de Narc.
    private func rendsLesRésolutionsMuettes() {
        guard !résolutionsMuettesDuPassage.isEmpty else { return }
        for (qui, n) in résolutionsMuettesDuPassage.sorted(by: { $0.key < $1.key }) {
            let total = résolutionsMuettesDepuisLeLancement[qui] ?? n
            trace("narc", n == 1
                  ? String(localized: "\(qui) : 1 nom résolu sans aucune connexion (\(total) depuis le lancement). Le nom reste dans le fichier de l'extension réseau, pas ici.", comment: "Resolution de nom sans connexion, singulier")
                  : String(localized: "\(qui) : \(n) noms résolus sans aucune connexion (\(total) depuis le lancement). Les noms restent dans le fichier de l'extension réseau, pas ici.", comment: "Resolutions de noms sans connexion, pluriel"))
        }
        résolutionsMuettesDuPassage.removeAll()
    }

    /// Taille lisible du fichier du jour. Formateur d'Apple, base binaire, comme partout ailleurs
    /// dans la rubrique.
    private static func tailleLisible(_ octets: Int) -> String {
        Octets.lisible(octets)
    }

    /// Heure lisible d'une ligne écrite par l'extension, à la milliseconde : les lignes du log
    /// sont horodatées à la lecture, jusqu'à 2 secondes plus tard, et parfois au lancement
    /// suivant. Sans l'heure d'écriture, on ne peut pas comparer une règle et ses effets.
    private static let heureExtension: Date.FormatStyle = .dateTime
        .hour(.twoDigits(amPM: .omitted)).minute(.twoDigits).second(.twoDigits)
        .secondFraction(.fractional(3))

    /// Range une ligne de diagnostic, et l'écrit au journal sauf pendant le rattrapage. Ce que
    /// la ligne APPREND, comme l'appartenance d'un assistant à son application, est retenu dans
    /// les deux cas : la table doit être complète dès le premier affichage.
    private func encaisseDiagnostic(_ ligne: FluxVu, tracer: Bool) {
        let heure = ligne.horodatage.formatted(Self.heureExtension)
        func trace(_ catégorie: String, _ texte: String) {
            guard tracer else { return }
            self.trace(catégorie, texte)
        }
        switch ligne.genre {
        case "D":
            trace("narc", String(localized: "extension, écrit à \(heure) : filtre démarré, ", comment: "Texte de Vigyl : trace, constat ou notification") + String(localized: "\(ligne.octetsEntrants) applications bloquées dans sa configuration", comment: "Accordé au pluriel par le catalogue"))
        case "F":
            trace("narc", String(localized: "extension, écrit à \(heure) : filtre arrêté, raison \(ligne.octetsEntrants)", comment: "Texte de Vigyl : trace, constat ou notification"))
        case "R":
            trace("narc", String(localized: "extension, écrit à \(heure) : règle nouvelle pour \(ligne.application), ", comment: "Texte de Vigyl : trace, constat ou notification") + String(localized: "\(ligne.octetsEntrants) flux vivants reçoivent le verdict drop", comment: "Accordé au pluriel par le catalogue") + String(localized: ", \(ligne.octetsSortants) flux suivis au total", comment: "Texte de Vigyl : trace, constat ou notification"))
        case "P":
            trace("narc", String(localized: "extension, écrit à \(heure) : \(ligne.octetsEntrants) flux de \(ligne.application) revenus après la règle reçoivent le verdict drop, \(ligne.octetsSortants) flux suivis au total", comment: "Texte de Vigyl : trace, constat ou notification"))
        case "G":
            // Un émetteur vide ne se range sous rien : la ligne « émetteur non nommé » est
            // commune à tous les programmes sans identifiant. L'extension n'en écrit plus depuis
            // la version 16, cette garde reste pour les lignes déjà écrites.
            guard !ligne.application.isEmpty else { return }
            englobantePar[ligne.application] = ligne.adresse
            trace("narc", String(localized: "extension, écrit à \(heure) : \(ligne.application) appartient à \(Self.lisible(ligne.adresse))", comment: "Texte de Vigyl : trace, constat ou notification"))
        case "N":
            // La part est calculée ici et pas dans l'extension : elle n'a pas à faire de division
            // sur le chemin du verdict, et le journal doit se lire sans calcul mental.
            let part = ligne.octetsSortants > 0 ? ligne.octetsEntrants * 100 / ligne.octetsSortants : 0
            let qui = ligne.application.isEmpty ? String(localized: "émetteur non nommé", comment: "Texte de Vigyl : trace, constat ou notification") : ligne.application
            // Le port distingue une connexion vers un serveur nommé d'une requête DNS, qui porte
            // le nom cherché et l'adresse de la box.
            let vers = ligne.port == 53 ? String(localized: " (port 53, donc une requête DNS)", comment: "Texte de Vigyl : trace, constat ou notification") : " port \(ligne.port)"
            // Seules les lignes hors port 53 nomment une vraie machine distante. Appris ici, donc
            // aussi pendant le rattrapage, où la ligne n'est pas tracée.
            // Le champ d'adresse d'une ligne N porte « nom POUR adresse », écrit d'un bloc par
            // `JournalFlux.ajouteNom`. On le rouvre ici, et seulement ici.
            if ligne.port != 53, let sépare = ligne.adresse.range(of: " POUR ") {
                let adresse = String(ligne.adresse[sépare.upperBound...]).trimmingCharacters(in: .whitespaces)
                if Self.adressesNulles.contains(adresse) {
                    // Compté, pas écrit : voir `résolutionsMuettesDuPassage`.
                    résolutionsMuettesDepuisLeLancement[qui, default: 0] += 1
                    if tracer { résolutionsMuettesDuPassage[qui, default: 0] += 1 }
                    return
                }
                apprendNom(adresse: adresse,
                           port: ligne.port,
                           nom: String(ligne.adresse[..<sépare.lowerBound]))
            }
            // « DEPUIS LE DÉMARRAGE DU FILTRE » EST DANS LE TEXTE, ET PAS SEULEMENT DANS LE CODE.
            // Mesuré le 20 septembre 2026 : ces deux compteurs ont traversé minuit sans repartir de
            // zéro, ce qui est leur comportement documenté (`CompteurNoms`, côté extension), mais le
            // journal écrivait « 47 900 flux nommés sur 224 700 vus, 21 % » et ça se lisait comme un
            // taux du jour. Un chiffre juste qui se lit de travers est un chiffre faux.
            // Mis de côté jusqu'à la fin du relevé (`rendsLesNomsDuRelevé`), comme les flux : une
            // application qui résout douze noms d'un coup fait une ligne, pas douze.
            if tracer { nomsDuRelevé.append(NomVu(qui: qui, heure: heure, ligne: ligne, vers: vers, part: part)) }
        case "C":
            let qui = ligne.application.isEmpty ? String(localized: "émetteur non nommé", comment: "Texte de Vigyl : trace, constat ou notification") : ligne.application
            // Rangée sous l'application DE LA RÈGLE, comme les flux (`applicationDeLaRègle`) : la
            // connexion vivante d'un assistant de Discord est coupée par la règle de Discord, et
            // sans ce détour la sonde de Discord l'ignorait.
            // Comptée AUJOURD'HUI dans tous les cas, rattrapage compris : c'est un fait de la journée.
            coupuresVivantesDuJour += 1
            if let règle = blocageDepuis[qui] != nil ? qui
                : englobantePar[qui].flatMap({ blocageDepuis[$0] != nil ? $0 : nil }),
               let début = blocageDepuis[règle], ligne.horodatage >= début {
                coupésDepuisBlocage[règle, default: 0] += 1
                sondeRelevé[règle, default: SondeBlocage()].vivantesCoupées += 1
            }
            trace("narc", String(localized: "extension, écrit à \(heure) : connexion vivante COUPÉE : \(qui) vers \(ligne.extrémité)", comment: "Texte de Vigyl : trace, constat ou notification"))
        case "T":
            trace("narc", String(localized: "extension, écrit à \(heure) : verdict rendu en \(ligne.octetsEntrants) µs en moyenne, ", comment: "Texte de Vigyl : trace, constat ou notification")
                  + String(localized: "\(ligne.octetsSortants) µs au maximum, sur les 500 derniers flux", comment: "Texte de Vigyl : trace, constat ou notification"))
        case "I":
            let qui = ligne.application.isEmpty ? String(localized: "émetteur non nommé", comment: "Texte de Vigyl : trace, constat ou notification") : ligne.application
            let délégué = ligne.octetsEntrants == 1
            // CE QUE LA LIGNE APPREND EST RETENU MÊME PENDANT LE RATTRAPAGE, comme les noms d'hôte
            // et l'appartenance : sans ça la table serait vide au premier affichage, alors que la
            // ligne « Émetteur non nommé » est déjà remplie par le fichier du jour.
            if ligne.application.isEmpty { apprendProgrammeSansNom(ligne.adresse) }
            else { apprendCheminDÉmetteur(ligne.application, adresse: ligne.adresse) }
            // Deux phrases entières : « identity DELEGATED TRAFFIC of » (journal du 23 septembre
            // 2026) venait d'un morceau inséré au milieu d'une autre phrase, qui ne se traduit pas.
            let quoi = Self.lisible(ligne.adresse)
            guard !tracer || !déjàDit("I|\(qui)|\(ligne.adresse)|\(délégué)") else { return }
            trace("narc", délégué
                  ? String(localized: "extension, écrit à \(heure) : identité de \(qui), trafic délégué : \(quoi)", comment: "Texte de Vigyl : trace, constat ou notification")
                  : String(localized: "extension, écrit à \(heure) : identité de \(qui) : \(quoi)", comment: "Texte de Vigyl : trace, constat ou notification"))
        default:
            // Inatteignable : FluxVu refuse tout genre hors de genresConnus. Écrit quand même
            // plutôt que perdu, si les deux listes divergent un jour.
            trace("narc", String(localized: "extension, écrit à \(heure) : diagnostic de genre inconnu \(ligne.genre)", comment: "Texte de Vigyl : trace, constat ou notification"))
        }
    }

    /// Range un flux dans la sonde s'il appartient à une application bloquée et qu'il a été écrit
    /// après la remise de la règle. Les lignes plus anciennes, relues depuis minuit au lancement,
    /// ne comptent pas : elles ne disent rien du blocage en cours.
    /// L'application sous laquelle ce flux doit être compté : la sienne si elle est bloquée,
    /// sinon celle qui l'englobe quand c'est elle qui est bloquée. Rien sinon.
    private func applicationDeLaRègle(pour flux: FluxVu) -> String? {
        if blocageDepuis[flux.application] != nil { return flux.application }
        if let englobante = englobantePar[flux.application], blocageDepuis[englobante] != nil {
            return englobante
        }
        return nil
    }

    private func sondeBlocage(_ flux: FluxVu) {
        guard let application = applicationDeLaRègle(pour: flux),
              let début = blocageDepuis[application], flux.horodatage >= début else { return }
        var s = sondeRelevé[application] ?? SondeBlocage()
        if flux.estRelevéOctets {
            s.entrants += flux.octetsEntrants
            s.sortants += flux.octetsSortants
        } else if flux.bloqué {
            s.coupés += 1
            coupésDepuisBlocage[application, default: 0] += 1
        } else {
            s.passés += 1
        }
        sondeRelevé[application] = s
    }

    // MARK: Sonde d'unicité, D62

    /// Ce que la sonde d'unicité a déjà signalé. Sans elle, un doublon écrirait une ligne toutes
    /// les dix secondes jusqu'à la fin du jour.
    private var doublonsSignalés: Set<String> = []
    /// LA SONDE D'UNICITÉ TOURNE UNE FOIS PAR MINUTE, PLUS À CHAQUE RELEVÉ. Mesuré par Time
    /// Profiler le 30 septembre 2026 à 21:33, fenêtre fermée : 61 des 100 échantillons du fil
    /// principal en 14,6 s étaient cette sonde, qui fusionne et trie les correspondants de chaque
    /// application toutes les 2 secondes pour vérifier qu'aucune ligne n'apparaît deux fois. Un
    /// doublon d'affichage ne disparaît pas tout seul : le voir dans la minute suffit, et la sonde
    /// coûte trente fois moins.
    private var dernièreSondeDUnicité: Date?
    static let intervalleSondeDUnicité: TimeInterval = 60

    /// Elle ne corrige RIEN, elle dit. Une correction automatique cacherait le défaut au lieu de
    /// le montrer, et c'est l'inverse de ce que fait Vigyl.
    ///
    /// La clé d'affichage est reconstruite ici telle que la vue la compose. Elle doit être revue
    /// en même temps que la ligne : c'est le prix de D62, et il est assumé.
    private func rendsLaSondeDUnicité() {
        let maintenant = horloge.maintenant()
        if let d = dernièreSondeDUnicité, maintenant.timeIntervalSince(d) < Self.intervalleSondeDUnicité { return }
        dernièreSondeDUnicité = maintenant
        let groupes = agrégatFlux.groupesTriés(appartenance: englobantePar)

        // Niveau 1, la liste des applications. Le libellé visible est le nom d'affichage suivi de
        // l'identifiant de paquet ; deux paquets distincts peuvent porter le même nom, mesuré le
        // 18 septembre 2026 avec IINA et IINA beta, tous deux « com.colliderli.iina ».
        var vusApplications: [String: String] = [:]
        for g in groupes {
            let libellé = "\(NomApplication.nom(pour: g.identifiantDePaquet))|\(g.identifiantDePaquet)"
            if let premier = vusApplications[libellé], premier != g.identifiant {
                signaleDoublon(String(localized: "liste des applications", comment: "Texte de Vigyl : trace, constat ou notification"), libellé: libellé,
                               détail: String(localized: "\(premier) et \(g.identifiant)", comment: "Deux identifiants en doublon"))
            } else {
                vusApplications[libellé] = g.identifiant
            }
        }

        // Niveau 2, les correspondants d'une application. Le libellé visible est le nom d'hôte
        // quand il existe, et l'adresse avec le port en dessous ; les deux ne dépendent que de
        // l'adresse et du port, donc c'est là dessus que porte l'unicité.
        for g in groupes {
            var vus: Set<String> = []
            for c in g.correspondantsTriés {
                let libellé = "\(c.adresse)|\(c.port)"
                guard !vus.insert(libellé).inserted else { continue }
                signaleDoublon(String(localized: "correspondants de \(g.identifiantDePaquet)", comment: "Texte de Vigyl : trace, constat ou notification"), libellé: libellé,
                               détail: String(localized: "protocoles \(c.protocolesVus.sorted().map(String.init).joined(separator: ", "))", comment: "Protocoles d'un correspondant en doublon"))
            }
        }
    }

    private func signaleDoublon(_ liste: String, libellé: String, détail: String) {
        guard doublonsSignalés.insert("\(liste)|\(libellé)").inserted else { return }
        trace("narc", String(localized: "SONDE D'UNICITÉ, D62 non respectée : dans la \(liste), deux lignes affichent ", comment: "Texte de Vigyl : trace, constat ou notification")
              + String(localized: "« \(libellé) » sans rien pour les distinguer (\(détail)). ", comment: "Texte de Vigyl : trace, constat ou notification")
              + String(localized: "La clé d'affichage est plus fine que ce que la ligne montre.", comment: "Texte de Vigyl : trace, constat ou notification"))
    }

    /// Une ligne de log par application bloquée qui a encore bougé pendant ce relevé, puis une
    /// seule ligne quand elle se tait. Les octets comptent TOUS les flux de l'application écrits
    /// après la remise, ouverts avant la règle ou passés malgré elle : le 10 septembre 2026 à 15:49,
    /// 60 octets reçus venaient d'un flux passé malgré la règle, pas d'une connexion ancienne.
    private func rendsLaSondeDeBlocage(maintenant: Date) {
        for (application, début) in blocageDepuis {
            let durée = Int(maintenant.timeIntervalSince(début).rounded())
            let s = sondeRelevé[application] ?? SondeBlocage()
            if s.vide {
                if bloquéesEncoreActives.remove(application) != nil {
                    trace("narc", String(localized: "sonde blocage : \(application), règle remise il y a \(durée) s, plus aucun flux ni octet dans ce relevé", comment: "Texte de Vigyl : trace, constat ou notification"))
                }
                continue
            }
            // Une tentative PROPRE : coupée, rien de passé, pas un octet. Après les premières,
            // elle se compte en silence (le cumul, lui, continue de monter).
            let propre = s.passés == 0 && s.entrants == 0 && s.sortants == 0
            // LA SONDE SE TAIT APRÈS SON BILAN, ET ELLE SE TAIT POUR DE BON.
            var seTait = false
            if propre {
                let n = (sondesPropres[application] ?? 0) + 1
                sondesPropres[application] = n
                if n > Self.sondesPropresÉcrites {
                    let dernier = dernierBilanSonde[application] ?? maintenant
                    if dernierBilanSonde[application] == nil { dernierBilanSonde[application] = maintenant }
                    if maintenant.timeIntervalSince(dernier) >= Self.intervalleBilanSonde {
                        dernierBilanSonde[application] = maintenant
                        let cumul = coupésDepuisBlocage[application] ?? 0
                        trace("narc", String(localized: "sonde blocage : \(application), la coupure tient depuis la remise de la règle, il y a \(durée) s, ", comment: "Texte de Vigyl : trace, constat ou notification")
                              + String(localized: "\(cumul) tentatives coupées au total, aucune passée", comment: "Accordé au pluriel par le catalogue"))
                    }
                    continue
                }
                seTait = n == Self.sondesPropresÉcrites
            } else {
                // Quelque chose a bougé : on repart de zéro, et les lignes reviennent.
                sondesPropres[application] = 0
                dernierBilanSonde[application] = nil
            }
            // Une application qui se tait ne compte plus parmi les actives : sa ligne « plus aucun
            // flux » serait la quatrième après l'annonce du silence.
            if seTait { bloquéesEncoreActives.remove(application) }
            else { bloquéesEncoreActives.insert(application) }
            let alerte = s.passés > 0 ? String(localized: " PASSÉS MALGRÉ LA RÈGLE", comment: "Texte de Vigyl : trace, constat ou notification") : ""
            // LE CUMUL, en plus du relevé. Constaté le 20 septembre 2026 : quatre sondes d'affilée
            // ont écrit « nouveaux flux coupés 1 » sans jamais dire combien ça faisait en tout depuis
            // le blocage. Une ligne qui se répète à l'identique toutes les 90 secondes pendant douze
            // heures n'apprend rien ; avec le total, chaque passage apprend quelque chose.
            let cumul = coupésDepuisBlocage[application] ?? 0
            trace("narc", (s.vivantesCoupées == 0
                  ? String(localized: "sonde blocage : \(application), règle remise il y a \(durée) s, nouveaux flux coupés \(s.coupés), passés \(s.passés)\(alerte) ; octets reçus \(s.entrants), envoyés \(s.sortants)", comment: "Texte de Vigyl : trace, constat ou notification")
                  : String(localized: "sonde blocage : \(application), règle remise il y a \(durée) s, connexions vivantes coupées \(s.vivantesCoupées), nouveaux flux coupés \(s.coupés), passés \(s.passés)\(alerte) ; octets reçus \(s.entrants), envoyés \(s.sortants)", comment: "Texte de Vigyl : trace, constat ou notification"))
                  + String(localized: " ; \(cumul) coupés au total depuis le blocage", comment: "Accordé au pluriel par le catalogue"))
            if seTait {
                trace("narc", String(localized: "sonde blocage : \(application), \(Self.sondesPropresÉcrites) tentatives de suite coupées proprement, la sonde se tait. Bilan chaque heure, ou tout de suite si un flux passe.", comment: "Texte de Vigyl : trace, constat ou notification"))
            }
        }
    }

    func bloqueNarc(_ identifiant: String, bloquer: Bool, parVigyl: Bool = false) {
        guard !identifiant.isEmpty else { return }
        var nouvelles = règlesNarc
        if bloquer { nouvelles.applicationsBloquées.insert(identifiant) }
        else { nouvelles.applicationsBloquées.remove(identifiant) }
        guard nouvelles != règlesNarc else { return }
        do {
            try nouvelles.écris(dans: fichierRèglesNarc)
        } catch {
            trace("narc", String(localized: "ÉCHEC d'écriture des règles, rien n'est changé : \(String(describing: error))", comment: "Texte de Vigyl : trace, constat ou notification"))
            return
        }
        règlesNarc = nouvelles
        trace("narc", parVigyl
              ? String(localized: "BLOQUÉE par Vigyl, vol probable : \(identifiant)", comment: "Texte de Vigyl : trace, constat ou notification")
              : String(localized: "\(bloquer ? String(localized: "BLOQUÉE", comment: "Mot d'une trace") : String(localized: "autorisée", comment: "Mot d'une trace")) par toi : \(identifiant)", comment: "Texte de Vigyl : trace, constat ou notification"))
        sondesPropres[identifiant] = nil
        dernierBilanSonde[identifiant] = nil
        if !bloquer, let début = blocageDepuis.removeValue(forKey: identifiant) {
            let coupés = coupésDepuisBlocage.removeValue(forKey: identifiant) ?? 0
            bloquéesEncoreActives.remove(identifiant)
            let durée = Int(horloge.maintenant().timeIntervalSince(début).rounded())
            trace("narc", String(localized: "fin du blocage de \(identifiant) : ", comment: "Texte de Vigyl : trace, constat ou notification") + String(localized: "\(coupés) flux coupés", comment: "Accordé au pluriel par le catalogue") + String(localized: " en \(durée) s depuis la remise de la règle", comment: "Texte de Vigyl : trace, constat ou notification"))
        }
        Task { await remetLesRèglesÀNarc() }
    }

    /// Une remise à la fois, dans l'ordre des clics : deux remises croisées pouvaient finir à
    /// l'envers et laisser l'extension avec l'AVANT-dernière liste. Chacune relit les règles du
    /// moment quand vient son tour, la dernière a donc toujours raison.
    private func remetLesRèglesÀNarc() async {
        let précédente = remiseDesRègles
        let celleCi = Task { await précédente?.value; await remetLesRèglesUneFois() }
        remiseDesRègles = celleCi
        await celleCi.value
    }
    @ObservationIgnored private var remiseDesRègles: Task<Void, Never>?

    private func remetLesRèglesUneFois() async {
        do {
            try await capteurNarc.écritLesRègles(bloquées: Array(règlesNarc.applicationsBloquées))
            trace("narc", String(localized: "règles remises à l'extension, ", comment: "Texte de Vigyl : trace, constat ou notification") + String(localized: "\(règlesNarc.applicationsBloquées.count) applications bloquées", comment: "Accordé au pluriel par le catalogue"))
            let maintenant = horloge.maintenant()
            for application in règlesNarc.applicationsBloquées where blocageDepuis[application] == nil {
                blocageDepuis[application] = maintenant
                coupésDepuisBlocage[application] = 0
            }
        } catch {
            let e = error as NSError
            trace("narc", String(localized: "ÉCHEC de remise des règles à l'extension : \(e.localizedDescription) [\(e.domain) \(e.code)]", comment: "Texte de Vigyl : trace, constat ou notification"))
        }
    }

    func configureNarc() async {
        do {
            try await capteurNarc.configureLeFiltre()
            étapeNarc = .filtreConfiguré
            états[.réseau] = .actif(dernierPassage: horloge.maintenant())
            trace("narc", String(localized: "filtre configuré, filterSockets actif", comment: "Texte de Vigyl : trace, constat ou notification"))
            ouvreLeCanalNarc()
            réappliqueD106()
        } catch {
            let e = error as NSError
            étapeNarc = .échec("\(e.localizedDescription) [\(e.domain) \(e.code)]")
            états[.réseau] = .aveugle(raison: .erreur(étapeNarc.texte))
            trace("narc", String(localized: "ÉCHEC de configuration : \(étapeNarc.texte)", comment: "Texte de Vigyl : trace, constat ou notification"))
        }
    }

    // MARK: Capteur 7, les règles d'Apple

    /// Compile les 527 règles d'Apple au lancement. Mesuré à 472 ms (M11), donc assez court pour être
    /// fait au démarrage, dans une tâche à part qui ne retarde rien.
    private func démarreAnalyse() async {
        do {
            let e = try await capteurAnalyse.prépare()
            règles = e
            historiqueRègles = await capteurAnalyse.historique.relevés
            états[.analyse] = .actif(dernierPassage: horloge.maintenant())
            // Un historique qui ne s'écrit pas se dit : c'est un graphique qui mentira demain.
            if let raison = await capteurAnalyse.erreurHistorique {
                trace("analyse", String(localized: "relevé de croissance NON écrit : \(raison)", comment: "Texte de Vigyl : trace, constat ou notification"))
            }
            // JournalDébogage.horodatage ne rend que l'HEURE : il date une ligne de log, il ne date pas
            // un fait vieux de cinq jours. « installée le 07:35:41 » ne voulait rien dire.
            let version = e.versionXProtect.map { $0.texte(depuis: horloge.maintenant()) } ?? String(localized: "version XProtect non reconnue", comment: "Texte de Vigyl : trace, constat ou notification")
            // D5 : quand un fichier n'a pas pu être relu, le total n'est PAS annoncé comme une
            // vérité. Il est dit minimum, et les fichiers manquants sont nommés.
            let incomplet = e.fichiersNonComptés.isEmpty ? "" : String(localized: " AU MOINS, ", comment: "Texte de Vigyl : trace, constat ou notification")
                + String(localized: "\(e.fichiersNonComptés.count) fichiers non relus pour le compte : ", comment: "Accordé au pluriel par le catalogue")
                + "\(e.fichiersNonComptés.joined(separator: ", "))"
            trace("analyse", String(localized: "\(e.règlesTotales) règles d'Apple compilées\(incomplet) en \(e.duréeCompilationMs) ms, \(Octets.lisible(e.octetsCompilés)). XProtect : \(version)", comment: "Texte de Vigyl : trace, constat ou notification"))
            // D'OÙ VIENT LE MOTEUR, écrit à chaque démarrage. Jusqu'au 23 septembre 2026 c'était un
            // binaire Homebrew ; depuis D100 c'est YARA-X lié dans Vigyl, et la ligne le prouve à
            // chaque lancement au lieu de le laisser supposer.
            trace("analyse", String(localized: "moteur utilisé : \(e.moteur)", comment: "Texte de Vigyl : trace, constat ou notification"))
            // L'AUTOTEST, à chaque lancement : la seule preuve que la branche « une règle a réagi »
            // fonctionne encore, puisque les fichiers ordinaires ne la montrent jamais. S'il échoue,
            // le capteur est AVEUGLE : un moteur qui ne sait plus dire oui ne dit plus rien de vrai
            // quand il dit non.
            let débutAutotest = Date()
            do {
                let réagi = try await capteurAnalyse.autotest()
                let ms = Int(Date().timeIntervalSince(débutAutotest) * 1000)
                if réagi == MoteurEmbarqué.attenduDEssai {
                    trace("analyse", String(localized: "autotest du moteur réussi en \(ms) ms : la règle d'essai a réagi, la règle témoin non", comment: "Texte de Vigyl : trace, constat ou notification"))
                } else {
                    let rendu = réagi.isEmpty ? String(localized: "aucune règle", comment: "Autotest du moteur") : réagi.joined(separator: ", ")
                    let attendu = MoteurEmbarqué.attenduDEssai.joined(separator: ", ")
                    états[.analyse] = .aveugle(raison: .erreur(String(localized: "autotest du moteur faux : attendu \(attendu), obtenu \(rendu)", comment: "Texte de Vigyl : trace, constat ou notification")))
                    trace("analyse", String(localized: "AUTOTEST ÉCHOUÉ, capteur aveugle : attendu \(attendu), obtenu \(rendu)", comment: "Texte de Vigyl : trace, constat ou notification"))
                }
            } catch {
                let raison = (error as? ErreurAnalyse)?.texte ?? String(describing: error)
                états[.analyse] = .aveugle(raison: .erreur(raison))
                trace("analyse", String(localized: "AUTOTEST ÉCHOUÉ, capteur aveugle : \(raison)", comment: "Texte de Vigyl : trace, constat ou notification"))
            }
            // Les familles lisibles sont une MESURE, et elle se lit dans le journal même quand la
            // carte n'affiche rien : sans cette ligne, « aucune puce » et « puces cachées par le
            // garde fou » auraient exactement la même tête.
            trace("analyse", e.familles.isEmpty
                  ? String(localized: "aucune famille affichable dans les noms de règles d'Apple (moins de trois familles d'au moins 5 règles)", comment: "Texte de Vigyl : trace, constat ou notification")
                  : String(localized: "familles les plus représentées : \(e.familles.filter { $0.règles > 0 }.map { "\($0.nom) \($0.règles)" }.joined(separator: ", "))", comment: "Texte de Vigyl : trace, constat ou notification"))
        } catch ErreurAnalyse.moteurIntrouvable(let cherché) {
            // Aucun binaire `yr` sur la machine. Le capteur le DIT plutôt que de se peindre en vert.
            états[.analyse] = .aveugle(raison: .moteurAbsent(String(localized: "YARA-X n'est pas encore embarqué dans Vigyl, et aucun binaire `yr` n'a été trouvé. Cherché dans \(cherché.joined(separator: ", ")).", comment: "Texte de Vigyl : trace, constat ou notification")))
            trace("analyse", String(localized: "moteur absent, capteur aveugle : \(cherché.joined(separator: ", "))", comment: "Texte de Vigyl : trace, constat ou notification"))
        } catch {
            let raison = (error as? ErreurAnalyse)?.texte ?? String(describing: error)
            let affichée: String
            if case .compilationÉchouée = error as? ErreurAnalyse {
                affichée = String(localized: "Vigyl n'a pas pu lire la dernière version des règles d'Apple. Tant que ce n'est pas réglé, les programmes téléchargés ne sont pas comparés aux logiciels malveillants connus. Le détail est dans Réglages, Traces.", comment: "Raison d'aveuglement du capteur des règles d'Apple")
            } else {
                affichée = raison
            }
            états[.analyse] = .aveugle(raison: .erreur(affichée))
            trace("analyse", String(localized: "ÉCHEC de préparation : \(raison)", comment: "Texte de Vigyl : trace, constat ou notification"))
        }
    }

    /// État du bouton « Vérifier » de la carte des règles. nil : pas encore demandé depuis le lancement.
    private(set) var vérificationXProtect: VérificationXProtect?

    /// 120 s : la liste des mises à jour interroge Apple par le réseau, là où le délai commun de
    /// 30 s est taillé pour des commandes locales. Un réseau lent n'est pas un défaut, une commande
    /// qui ne rend jamais la main, si.
    static let délaiVérificationXProtect: TimeInterval = 120

    func vérifieXProtect() async {
        guard vérificationXProtect != .enCours else { return }
        vérificationXProtect = .enCours
        let avant = règles?.versionXProtect?.numéro
        let chrono = Chrono()
        var réponse: String
        var issue: IssueVérification
        do {
            let r = try await Commande.lance("/usr/sbin/softwareupdate", ["--list", "--include-config-data"],
                                             délaiMaximal: Self.délaiVérificationXProtect)
            let (ms, _) = chrono.écoulé()
            let brut = r.sortieNettoyée.isEmpty ? String(localized: "(aucune sortie)", comment: "Sortie vide d'une commande") : r.sortieNettoyée
            trace("analyse", String(localized: "softwareupdate --list --include-config-data : code \(r.code) en \(ms) ms : \(brut)", comment: "Texte de Vigyl : trace, constat ou notification"))
            // Les lignes qui nomment XProtect, telles quelles. Aucune forme n'est supposée au delà
            // du nom : c'est la première sortie que Vigyl lira de cette commande.
            let offres = brut.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { $0.localizedCaseInsensitiveContains("XProtect") }
            if r.code != 0 {
                let première = brut.split(separator: "\n").first.map(String.init) ?? brut
                réponse = String(localized: "macOS a refusé la vérification (code \(r.code)) : « \(première) ».", comment: "Résultat de la vérification des règles d'Apple")
                issue = .impossible
            } else if let offre = offres.first {
                réponse = String(localized: "Apple propose « \(offre) ». macOS l'installe seul ; pour ne pas attendre, c'est dans Mise à jour de logiciels.", comment: "Résultat de la vérification des règles d'Apple")
                issue = .proposée
            } else {
                réponse = String(localized: "Apple ne propose aucune version plus récente.", comment: "Résultat de la vérification des règles d'Apple")
                issue = .àJour
            }
        } catch {
            réponse = String(localized: "Vérification impossible : \(String(describing: error)).", comment: "Résultat de la vérification des règles d'Apple")
            issue = .impossible
            trace("analyse", String(localized: "softwareupdate --list : ÉCHEC, \(String(describing: error))", comment: "Texte de Vigyl : trace, constat ou notification"))
        }
        let après: String?
        do { après = VersionXProtect(sortie: try await Commande.lance("/usr/bin/xprotect", ["version"]).sortieNettoyée)?.numéro }
        catch {
            après = nil
            trace("analyse", String(localized: "xprotect version, relecture impossible : \(String(describing: error))", comment: "Texte de Vigyl : trace, constat ou notification"))
        }
        let heure = horloge.maintenant().formatted(date: .omitted, time: .shortened)
        if let après, après != avant {
            // Une version nouvelle, installée entre temps par macOS : la même préparation qu'au
            // lancement, autotest compris.
            await démarreAnalyse()
            let total = règles.map { String(localized: "\($0.règlesTotales) règles", comment: "Accordé au pluriel par le catalogue") } ?? ""
            let texte = String(localized: "\(heure) : XProtect \(après) installée, règles recompilées, \(total).", comment: "Résultat de la vérification des règles d'Apple")
            trace("analyse", texte)
            vérificationXProtect = .faite(le: horloge.maintenant(), texte: texte, issue: .installée)
        } else {
            let version = après.map { String(localized: "toujours XProtect \($0)", comment: "Résultat de la vérification des règles d'Apple") }
                ?? String(localized: "version non relue", comment: "Résultat de la vérification des règles d'Apple")
            vérificationXProtect = .faite(le: horloge.maintenant(), texte: String(localized: "\(heure) : \(version). \(réponse)", comment: "Résultat de la vérification des règles d'Apple"), issue: issue)
        }
    }

    static let panneauMiseÀJour = URL(string: "x-apple.systempreferences:com.apple.Software-Update-Settings.extension")

    @discardableResult
    func analyse(_ chemin: String, nom: String, silencieuseSiRienNeRéagit: Bool = false) async -> Analyse? {
        guard let a = await capteurAnalyse.analyse(chemin, nom: nom) else {
            // Le moteur n'a pas pu lire ce fichier. Ce n'est PAS « aucune règle n'a réagi », et ce
            // n'est pas non plus une règle qui réagit : c'est un échec, il se dit au niveau 1 et il
            // ne notifie rien. Mesuré le 20 septembre 2026 : sans cette ligne, l'échec était muet.
            if let e = await capteurAnalyse.dernièreErreurAnalyse {
                let texte = String(localized: "Analyse impossible : \(nom), \(e)", comment: "Texte de Vigyl : trace, constat ou notification")
                trace("analyse", texte)
                // Un échec d'écriture se dit, comme partout ailleurs dans ce fichier : le `try?` d'ici
                // était le seul à l'avaler, relevé par l'avertissement du build du 26 septembre 2026.
                do {
                    try await journal.ajoute(Constat(capteur: .analyse, sujet: .fichier(chemin: chemin),
                                                     trace: texte, intention: MesureIntention.maintenant(),
                                                     niveau: .journal))
                } catch {
                    dernièreErreur = String(localized: "Capteur 7 : \(String(describing: error))", comment: "Texte de Vigyl : trace, constat ou notification")
                    trace("analyse", String(localized: "ÉCHEC d'écriture au journal : \(String(describing: error))", comment: "Texte de Vigyl : trace, constat ou notification"))
                }
            }
            return nil
        }
        analyses = await capteurAnalyse.dernières
        if silencieuseSiRienNeRéagit && !a.aRéagi {
            états[.analyse] = .actif(dernierPassage: horloge.maintenant())
            return a
        }
        let texte = a.aRéagi
            ? String(localized: "Analyse : \(a.nom), ", comment: "Texte de Vigyl : trace, constat ou notification") + String(localized: "\(a.règles.count) règles d'Apple ont réagi", comment: "Accordé au pluriel par le catalogue") + " : " + a.règles.joined(separator: ", ")
            : String(localized: "Analyse : \(a.nom), aucune règle d'Apple n'a réagi (ce n'est PAS « sain », c'est « pas reconnu »)", comment: "Texte de Vigyl : trace, constat ou notification")
        trace("analyse", texte + String(localized: ", en \(a.duréeMs) ms", comment: "Texte de Vigyl : trace, constat ou notification"))
        // Une règle qui réagit est de niveau 3 : c'est le seul cas où Apple a écrit une règle
        // pour exactement ça. Le silence, lui, reste au niveau 1, il ne prouve rien.
        let appliqué = niveauAppliqué(a.aRéagi ? .interruption : .journal, genre: .règleDApple)
        do {
            try await journal.ajoute(Constat(capteur: .analyse, sujet: .fichier(chemin: a.chemin),
                                             trace: texte + appliqué.mention,
                                             intention: MesureIntention.maintenant(),
                                             niveau: appliqué.niveau))
            états[.analyse] = .actif(dernierPassage: horloge.maintenant())
            if appliqué.niveau == .interruption {
                // Les mêmes mots que la carte de l'accueil : voir `TexteDAlerte`.
                notifie(.règleDApple, titre: TexteDAlerte.grave(String(localized: "fichier reconnu par une règle d'Apple", comment: "Titre d'une notification grave, règle d'Apple")),
                        sousTitre: a.nom,
                        corps: TexteDAlerte.règleConseil + " " + String(localized: "Règle : \(a.règles.joined(separator: ", ")).", comment: "Fin d'une notification, règle d'Apple"))
            }
            rafraîchitBientôt()
        } catch {
            dernièreErreur = String(localized: "Capteur 7 : \(String(describing: error))", comment: "Texte de Vigyl : trace, constat ou notification")
            trace("analyse", String(localized: "ÉCHEC d'écriture au journal : \(String(describing: error))", comment: "Texte de Vigyl : trace, constat ou notification"))
        }
        return a
    }

    // MARK: Capteur 8, qui porte quelle identité

    /// L'identifiant de paquet est ce par quoi macOS reconnaît une application : les autorisations,
    /// les notifications, les accès accordés s'y accrochent. Deux paquets qui le partagent avec des
    /// signataires DIFFÉRENTS, c'est une application qui porte l'identité d'une autre.
    func passeApplications() async {
        let début = horloge.maintenant()
        do {
            trace("applications", String(localized: "1 sur 3 : recherche des paquets par Spotlight…", comment: "Texte de Vigyl : trace, constat ou notification"))
            let chemins = try await capteurApplications.chercheLesChemins()
            trace("applications", String(localized: "1 sur 3 : ", comment: "Texte de Vigyl : trace, constat ou notification") + String(localized: "\(chemins.count) paquets retenus", comment: "Accordé au pluriel par le catalogue"))

            trace("applications", String(localized: "2 sur 3 : lecture des identifiants…", comment: "Texte de Vigyl : trace, constat ou notification"))
            let n = await capteurApplications.litLesIdentifiants(chemins)
            applicationsVues = n
            trace("applications", String(localized: "2 sur 3 : ", comment: "Texte de Vigyl : trace, constat ou notification") + String(localized: "\(n) paquets avec un identifiant lisible", comment: "Accordé au pluriel par le catalogue"))
            guard n > 0 else { throw ErreurApplications.aucuneApplicationTrouvée }

            trace("applications", String(localized: "3 sur 3 : signatures des identités partagées…", comment: "Texte de Vigyl : trace, constat ou notification"))
            // Le nom du paquet en cours est tracé AVANT sa signature : si l'un bloque, son nom est
            // déjà dans le log. Une trace qui n'existe qu'après ne sert à rien quand ça bloque.
            // La closure est isolée sur l'acteur principal, donc elle peut capturer `self` sans
            // danger et sans `weak` : c'est l'isolation qui rend la capture sûre, pas la faiblesse
            // de la référence.
            let partagées = await capteurApplications.litLesSignatures { chemin in
                self.trace("applications", String(localized: "   signature de \((chemin as NSString).lastPathComponent)…", comment: "Texte de Vigyl : trace, constat ou notification"))
            }
            await capteurApplications.noteLaDurée(depuis: début)

            identitésPartagées = partagées
            identitésÀRegarder = await capteurApplications.àRegarder
            duréeApplicationsMs = await capteurApplications.duréeMs
            états[.applications] = .actif(dernierPassage: horloge.maintenant())
            trace("applications", String(localized: "TERMINÉ : \(applicationsVues) applications en \(duréeApplicationsMs) ms, ", comment: "Texte de Vigyl : trace, constat ou notification") + String(localized: "\(partagées.count) identités partagées", comment: "Accordé au pluriel par le catalogue") + String(localized: ", \(identitésÀRegarder.count) à regarder", comment: "Texte de Vigyl : trace, constat ou notification"))

            let intention = MesureIntention.maintenant()
            for p in partagées {
                let diffère = p.signatairesDiffèrent
                let texte = String(localized: "Identité partagée : \(p.identifiant) portée par \(p.copies.count) paquets", comment: "Texte de Vigyl : trace, constat ou notification")
                    + (diffère ? String(localized: ", SIGNATAIRES DIFFÉRENTS : ", comment: "Texte de Vigyl : trace, constat ou notification") : String(localized: ", même signataire : ", comment: "Texte de Vigyl : trace, constat ou notification"))
                    + p.copies.map { "\(($0.chemin as NSString).lastPathComponent) [\(IdentitéPartagée.contexte($0))] \($0.teamID.flatMap { $0.isEmpty ? nil : $0 } ?? String(localized: "sans équipe déclarée"))" }.joined(separator: " | ")
                let jumelles = p.copies.map { c in
                    p.copies.filter { ($0.chemin as NSString).lastPathComponent == (c.chemin as NSString).lastPathComponent
                                      && IdentitéPartagée.contexte($0) == IdentitéPartagée.contexte(c) }.count > 1
                }
                var texteDuLog = jumelles.contains(true)
                    ? texte + " ; " + String(localized: "dossiers : ", comment: "Texte de Vigyl : trace, constat ou notification")
                        + p.copies.map { (($0.chemin as NSString).deletingLastPathComponent as NSString).abbreviatingWithTildeInPath }.joined(separator: " | ")
                    : texte
                let autorités = p.copies.filter { ($0.teamID ?? "").isEmpty }.compactMap { c in
                    c.signataire.map { "\((c.chemin as NSString).lastPathComponent) : \($0)" }
                }
                if !autorités.isEmpty {
                    texteDuLog += " ; " + String(localized: "autorité sans équipe : ", comment: "Texte de Vigyl : trace, constat ou notification") + autorités.joined(separator: " | ")
                }
                trace("applications", texteDuLog)
                let voulu: Niveau = (diffère && identitésÀRegarder.contains(p)) ? .interruption : .journal
                let appliqué = niveauAppliqué(voulu, genre: .identitéPartagée)
                try await journal.ajoute(Constat(capteur: .applications, sujet: .contrôle(nom: p.identifiant),
                                                 trace: texte + appliqué.mention, intention: intention,
                                                 niveau: appliqué.niveau))
                if appliqué.niveau == .interruption {
                    notifie(.identitéPartagée, titre: String(localized: "Deux applications portent la même identité", comment: "Texte de Vigyl : trace, constat ou notification"),
                            corps: String(localized: "\(p.identifiant) est porté par \(p.copies.count) paquets signés différemment. macOS accroche tes autorisations à cet identifiant. Regarde Sécurité, Identités des apps.", comment: "Texte de Vigyl : trace, constat ou notification"))
                }
            }
            await rafraîchitRelevés()
            // Le coffre dépend de cette liste : il se relit dès qu'elle est prête (voir boucleDuCoffre).
            await relisLeCoffre()
        } catch {
            // Un capteur qui échoue devient AVEUGLE et le dit. Il ne laisse pas l'interface sur
            // « Lecture… » pour l'éternité, ce qui s'était produit le 8 septembre 2026.
            états[.applications] = .aveugle(raison: .erreur(String(describing: error)))
            trace("applications", String(localized: "ÉCHEC : \(String(describing: error))", comment: "Texte de Vigyl : trace, constat ou notification"))
        }
    }

    /// « C'est moi » : l'identité partagée sort de la liste à regarder, elle reste dans l'inventaire.
    func reconnaîtIdentité(_ p: IdentitéPartagée) async {
        await capteurApplications.reconnaît(p.identifiant)
        reconnusParEmm.insert(Self.clé(p))
        noteTraitée(.applications, .contrôle(nom: p.identifiant))
        identitésÀRegarder = await capteurApplications.àRegarder
        trace("applications", String(localized: "reconnue par toi : \(p.identifiant)", comment: "Texte de Vigyl : trace, constat ou notification"))
    }

    // MARK: Capteur 6, ce qui entre

    private var fichierHistoriqueAntivirus: URL {
        dossierJournal.deletingLastPathComponent().appendingPathComponent("Antivirus/historique.json")
    }

    /// Relu au lancement. Illisible : le fichier est mis de côté sous un autre nom, jamais écrasé,
    /// et l'historique repart de zéro en le disant (un échec de lecture n'est pas un historique vide).
    private func relisLHistoriqueAntivirus() async {
        let fichier = fichierHistoriqueAntivirus
        guard FileManager.default.fileExists(atPath: fichier.path) else { return }
        do {
            let lu = try await Task.detached(priority: .utility) {
                try JSONDecoder().decode([VérificationFaite].self, from: Data(contentsOf: fichier))
            }.value
            vérificationsFaites = lu
            trace("antivirus", String(localized: "historique relu : \(lu.count) fichiers vérifiés", comment: "Texte de Vigyl : trace, constat ou notification"))
        } catch {
            let côté = fichier.deletingPathExtension().appendingPathExtension("illisible-\(Int(horloge.maintenant().timeIntervalSince1970)).json")
            do {
                try FileManager.default.moveItem(at: fichier, to: côté)
                trace("antivirus", String(localized: "historique illisible, mis de côté sous \(côté.lastPathComponent) : \(String(describing: error))", comment: "Texte de Vigyl : trace, constat ou notification"))
            } catch let e {
                trace("antivirus", String(localized: "historique illisible et impossible à mettre de côté : \(String(describing: e))", comment: "Texte de Vigyl : trace, constat ou notification"))
            }
        }
    }

    /// Écrit hors de l'acteur principal, par écriture atomique (fichier à côté puis remplacement).
    private func écrisLHistoriqueAntivirus() {
        let copie = vérificationsFaites
        let fichier = fichierHistoriqueAntivirus
        Task.detached(priority: .utility) {
            do {
                try FileManager.default.createDirectory(at: fichier.deletingLastPathComponent(), withIntermediateDirectories: true)
                try JSONEncoder().encode(copie).write(to: fichier, options: .atomic)
            } catch {
                await MainActor.run { self.trace("antivirus", String(localized: "ÉCHEC d'écriture de l'historique : \(String(describing: error))", comment: "Texte de Vigyl : trace, constat ou notification")) }
            }
        }
    }

    private func démarreArrivées() async {
        await relisLHistoriqueAntivirus()
        do {
            try await capteurArrivées.charge()
            let déjàConnues = Set(await capteurArrivées.connues.keys)
            let premierLancement = déjàConnues.isEmpty
            let inventaire = await capteurArrivées.inventaire()
            try await capteurArrivées.mémorise(inventaire)
            arrivées = await capteurArrivées.connues.values.sorted { $0.dateFichier > $1.dateFichier }
            let duRéseau = inventaire.filter(\.venuDuRéseau).count
            trace("arrivées", String(localized: "inventaire : ", comment: "Texte de Vigyl : trace, constat ou notification") + String(localized: "\(inventaire.count) fichiers", comment: "Accordé au pluriel par le catalogue") + String(localized: " des \(CapteurArrivées.inventaireJours) derniers jours, dont \(duRéseau) venus du réseau", comment: "Texte de Vigyl : trace, constat ou notification"))
            if premierLancement {
                // Ligne de base : ce qui est déjà là est connu, daté, et ne sonne pas.
                try await journal.ajoute(Constat(capteur: .arrivées, sujet: .contrôle(nom: "ligne de base"),
                                                 trace: String(localized: "Ligne de base des arrivées : \(inventaire.count) fichiers, dont \(duRéseau) venus du réseau", comment: "Texte de Vigyl : trace, constat ou notification"),
                                                 intention: MesureIntention.maintenant(), niveau: .journal))
            }
            try await capteurArrivées.surveille { chemins in
                Task { @MainActor in await self.examineLesArrivées(chemins) }
            }
            écrisLesArrivéesEnQuittant()
            états[.arrivées] = .actif(dernierPassage: horloge.maintenant())
            if !premierLancement { await rattrape(inventaire.filter { !déjàConnues.contains($0.chemin) }) }
        } catch {
            dernièreErreur = String(localized: "Capteur 6 : \(String(describing: error))", comment: "Texte de Vigyl : trace, constat ou notification")
            trace("arrivées", String(localized: "ÉCHEC : \(String(describing: error))", comment: "Texte de Vigyl : trace, constat ou notification"))
            états[.arrivées] = .aveugle(raison: .erreur(String(describing: error)))
        }
    }

    /// En quittant : ce qui attendait la prochaine écriture. 1 s au plus, l'inventaire s'écrit en quelques dizaines de millisecondes.
    private func écrisLesArrivéesEnQuittant() {
        let c = capteurArrivées
        NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: nil) { _ in
            let fini = DispatchSemaphore(value: 0)
            Task.detached(priority: .userInitiated) { await c.écrisMaintenant(); fini.signal() }
            _ = fini.wait(timeout: .now() + 1)
        }
    }

    /// 20 fichiers au plus : VirusTotal prend 15 secondes par demande, soit 5 minutes, et une absence d'une
    /// semaine ne doit pas vider son quota de 500 par jour.
    static let rattrapageMaximal = 20

    /// CE QUI EST ARRIVÉ PENDANT QUE VIGYL ÉTAIT FERMÉ. Trouvé le 23 décembre 2026 en réunissant les trois pages :
    /// une archive téléchargée à 12:31, pendant une mise à jour de Vigyl, n'avait aucune vérification. L'inventaire
    /// du lancement la notait « connue » sans rien en faire. Le programme passe maintenant partout, comme s'il
    /// venait d'arriver, et attend « C'était moi ». L'intention reste inconnue : personne ne l'a mesurée.
    private func rattrape(_ nouvelles: [Arrivée]) async {
        let programmes = nouvelles.filter { $0.venuDuRéseau && ($0.nature.exécutable || $0.nature == .archive) }.sorted { $0.dateFichier > $1.dateFichier }
        guard !programmes.isEmpty else { return }
        trace("arrivées", String(localized: "\(programmes.count) programmes ou archives arrivés pendant que Vigyl était fermé", comment: "Trace du lancement ; accordé au pluriel par le catalogue"))
        for a in programmes where a.nature.exécutable {
            let appliqué = niveauAppliqué(.interruption, genre: .arrivée)
            do {
                try await journal.ajoute(Constat(capteur: .arrivées, sujet: .fichier(chemin: a.chemin),
                                                 trace: String(localized: "Arrivé pendant que Vigyl était fermé : \(a.nom), \(a.nature.texte), \(Octets.lisible(a.taille))", comment: "Trace d'une arrivée trouvée au lancement") + appliqué.mention,
                                                 intention: .inconnue, niveau: appliqué.niveau))
            } catch {
                trace("arrivées", String(localized: "ÉCHEC d'écriture au journal : \(String(describing: error))", comment: "Texte de Vigyl : trace, constat ou notification"))
            }
            nouvellesArrivées.append(a)
        }
        await rafraîchitRelevés()
        Task {
            // Les règles se compilent en parallèle au lancement : 60 s au plus, elles en prennent moins d'une.
            for _ in 0..<60 where règles == nil { do { try await Task.sleep(for: .seconds(1)) } catch { return } }
            for a in programmes.prefix(Self.rattrapageMaximal) {
                if a.nature.exécutable { await analyse(a.chemin, nom: a.nom) }
                await vérifieEnLigne(chemin: a.chemin, nom: a.nom, àLaDemande: false)
            }
        }
    }

    /// À sa place dans la liste, sans la refaire : 12 000 fichiers triés à chaque script d'une compilation occupaient l'acteur principal.
    private func range(_ a: Arrivée) {
        if let i = arrivées.firstIndex(where: { $0.chemin == a.chemin }) { arrivées.remove(at: i) }
        arrivées.insert(a, at: arrivées.firstIndex { $0.dateFichier <= a.dateFichier } ?? arrivées.count)
    }

    private func examineLesArrivées(_ chemins: [String]) async {
        for chemin in Set(chemins) {
            guard let (a, nouvelle, réécrite) = await capteurArrivées.examine(chemin) else { continue }
            if let réécrite {
                trace("arrivées", String(localized: "\(a.nom) : même téléchargement, quarantaine réécrite par \(a.téléchargéPar ?? "?"), avant « \(réécrite) », après « \(a.quarantaine) »", comment: "Texte de Vigyl : trace, constat ou notification"))
            }
            // Un fichier déjà connu qui bouge n'est pas une arrivée : pas de ligne, pas de
            // notification, mais repassé sous les règles d'Apple s'il s'exécute. Une règle qui réagit
            // parle d'elle même, dans `analyse`.
            guard nouvelle else {
                range(a)
                if a.nature.exécutable { await analyse(a.chemin, nom: a.nom, silencieuseSiRienNeRéagit: true) }
                continue
            }
            // UNE COMPILATION N'ÉCRIT PLUS UNE LIGNE PAR FICHIER. Les règles d'Apple passent quand même sur chacun, et une règle
            // qui réagit écrit et prévient comme toujours. Ce qui vient du réseau n'entre jamais ici.
            if !a.venuDuRéseau, compteDansLaRafale(a) {
                range(a)
                états[.arrivées] = .actif(dernierPassage: horloge.maintenant())
                if a.nature.exécutable { await analyse(a.chemin, nom: a.nom, silencieuseSiRienNeRéagit: true) }
                continue
            }
            let intention = MesureIntention.maintenant()
            // Ce qui vient du réseau ET peut s'exécuter mérite ton regard. Le reste est daté, sans bruit.
            let appliqué = niveauAppliqué((a.venuDuRéseau && a.nature.exécutable) ? .interruption : .journal,
                                          genre: .arrivée)
            // `flatMap` et pas `map` : un Team ID vide ou « not set » doit laisser la place à
            // l'autorité de signature, qui est la seule information utile pour un binaire d'Apple.
            // Les arrivées déjà écrites sur le disque avant le 20 septembre 2026 portent encore
            // « not set », d'où le filtre ici en plus de celui du capteur.
            let équipe = a.teamID.map { $0.trimmingCharacters(in: .whitespaces) }
                .flatMap { $0.isEmpty || $0 == "not set" ? nil : $0 }
            let signature = équipe.map { String(localized: "Team ID \($0)", comment: "Texte de Vigyl : trace, constat ou notification") } ?? (a.signature.map(CodeDonnée.affiché) ?? String(localized: "signature non lue", comment: "Texte de Vigyl : trace, constat ou notification"))
            let texte = String(localized: "Arrivée : \(a.nom), \(a.nature.texte), \(Octets.lisible(a.taille))", comment: "Texte de Vigyl : trace, constat ou notification")
                + (a.téléchargéPar.map { String(localized: ", téléchargé par \($0)", comment: "Texte de Vigyl : trace, constat ou notification") } ?? (a.venuDuRéseau ? String(localized: ", venu du réseau", comment: "Texte de Vigyl : trace, constat ou notification") : String(localized: ", local", comment: "Texte de Vigyl : trace, constat ou notification")))
                + (a.nature.exécutable ? ", \(signature)" : "")
            let dossier = ((a.chemin as NSString).deletingLastPathComponent as NSString).abbreviatingWithTildeInPath
            trace("arrivées", texte + String(localized: ", dans \(dossier)", comment: "Dossier d'une arrivée, collé à la trace"))
            do {
                try await journal.ajoute(Constat(capteur: .arrivées, sujet: .fichier(chemin: a.chemin),
                                                 trace: texte + appliqué.mention, intention: intention,
                                                 niveau: appliqué.niveau))
                range(a)
                if appliqué.niveau >= .indicateur {
                    nouvellesArrivées.removeAll { $0.chemin == a.chemin }
                    nouvellesArrivées.insert(a, at: 0)
                    notifie(.arrivée, titre: String(localized: "Programme téléchargé : \(a.nom)", comment: "Titre d'une notification, arrivée"),
                            sousTitre: "\(a.nature.texte.capitalized)\(a.téléchargéPar.map { String(localized: ", téléchargé par \($0)") } ?? ""). \(signature).",
                            corps: TexteDAlerte.arrivéeConseil)
                }
                rafraîchitBientôt()
            } catch {
                dernièreErreur = String(localized: "Capteur 6 : \(String(describing: error))", comment: "Texte de Vigyl : trace, constat ou notification")
                trace("arrivées", String(localized: "ÉCHEC d'écriture au journal : \(String(describing: error))", comment: "Texte de Vigyl : trace, constat ou notification"))
            }
            états[.arrivées] = .actif(dernierPassage: horloge.maintenant())
            // Ce qui peut s'exécuter passe sous les règles d'Apple. Le reste, non : à 128 Mo/s mesurés,
            // analyser les vidéos et les captures d'écran coûterait des minutes pour rien.
            if a.nature.exécutable { await analyse(a.chemin, nom: a.nom) }
            // LES BASES ANTIVIRUS, en tâche à part : clamscan prend des dizaines de secondes, et
            // VirusTotal peut attendre 15 s son tour. L'arrivée suivante n'attend pas.
            // Les archives aussi : un .zip venu du réseau est exactement ce que VirusTotal connaît.
            if a.venuDuRéseau, a.nature.exécutable || a.nature == .archive {
                Task { await self.vérifieEnLigne(chemin: a.chemin, nom: a.nom, àLaDemande: false) }
            }
        }
    }

    /// 20 fichiers LOCAUX par minute ont leur ligne, les suivants sont comptés. Rapport de macOS du 30 décembre 2026 : 2,1 Go écrits
    /// en 2 h 35 et 69 % d'un cœur, une ligne d'arrivée et une ligne d'analyse par fichier produit sur ce Mac. 20 : à la main,
    /// personne ne crée autant de programmes en une minute.
    static let localesParMinute = 20
    private var rafale: (début: Date, lignes: Int, comptées: [String: Int]) = (.distantPast, 0, [:])

    /// Vrai si ce fichier est seulement compté. Le premier compté programme la ligne qui les résume, à la fin de la minute.
    private func compteDansLaRafale(_ a: Arrivée) -> Bool {
        let maintenant = horloge.maintenant()
        // Une minute dont le résumé n'est pas encore parti n'est jamais effacée.
        if rafale.comptées.isEmpty, maintenant.timeIntervalSince(rafale.début) >= 60 { rafale = (maintenant, 0, [:]) }
        guard rafale.lignes >= Self.localesParMinute else { rafale.lignes += 1; return false }
        if rafale.comptées.isEmpty {
            Task { @MainActor in
                do { try await Task.sleep(for: .seconds(60)) } catch { return }
                await self.résumeLaRafale()
            }
        }
        let dossier = ((a.chemin as NSString).deletingLastPathComponent as NSString).abbreviatingWithTildeInPath
        rafale.comptées[dossier, default: 0] += 1
        return true
    }

    private func résumeLaRafale() async {
        let comptées = rafale.comptées
        // La minute suivante repart avec ses lignes déjà prises : tant que la compilation dure, un résumé par minute et rien d'autre.
        rafale = (horloge.maintenant(), Self.localesParMinute, [:])
        guard let principal = comptées.max(by: { $0.value < $1.value })?.key else { return }
        let texte = String(localized: "Fichiers créés sur ce Mac en une minute, comptés sans une ligne chacun : \(comptées.values.reduce(0, +)). Le plus souvent dans \(principal)", comment: "Résumé d'une rafale de fichiers locaux, par exemple une compilation ; le dernier mot est un dossier")
        trace("arrivées", texte)
        do {
            try await journal.ajoute(Constat(capteur: .arrivées, sujet: .contrôle(nom: "rafale"), trace: texte,
                                             intention: MesureIntention.maintenant(), niveau: .journal))
            rafraîchitBientôt()
        } catch {
            trace("arrivées", String(localized: "ÉCHEC d'écriture au journal : \(String(describing: error))", comment: "Texte de Vigyl : trace, constat ou notification"))
        }
    }

    /// Ce qu'on hache : le fichier lui même, ou l'exécutable principal d'une app (un dossier n'a
    /// pas d'empreinte, et c'est l'exécutable que les bases connaissent).
    nonisolated static func cibleDEmpreinte(_ chemin: String) -> String? {
        var dossier: ObjCBool = false
        guard FileManager.default.fileExists(atPath: chemin, isDirectory: &dossier) else { return nil }
        if !dossier.boolValue { return chemin }
        return Bundle(path: chemin)?.executablePath
    }

    /// Les services à interroger : ceux que Vigyl propose (D104) dont la clé est rangée et n'a pas
    /// été refusée.
    private func servicesBranchés() -> [(ServiceAntivirus, String)] {
        #if DEBUG
        // Le Mac des captures ne lit aucune clé et n'interroge personne.
        if MacFictif.actif { return [] }
        #endif
        return servicesDuTrousseau()
    }

    private func servicesDuTrousseau() -> [(ServiceAntivirus, String)] {
        ServiceAntivirus.proposés.compactMap { s in
            if s == .clamAV { return InterrogationAntivirus.cheminClamscan == nil ? nil : (s, "") }
            if DernierTest.lis(s)?.refusée == true { return nil }
            return TrousseauIA.clé(pour: s.identifiantTrousseau).map { (s, $0) }
        }
    }

    /// Le bilan en une ligne : « VirusTotal 12 sur 70, MalwareBazaar inconnu ». Jamais « sain » (D5).
    nonisolated static func bilan(_ r: RéponseService) -> String {
        switch r.verdict {
        case .reconnu(let m, let sur, let nom):
            let combien = m.map { m in sur.map { String(localized: "reconnu par \(m) sur \($0)", comment: "Vérification en ligne") } ?? String(localized: "reconnu par \(m)", comment: "Vérification en ligne") } ?? String(localized: "reconnu", comment: "Vérification en ligne")
            return "\(r.service.nom) " + combien + (nom.map { " (\($0))" } ?? "")
        case .suspect(let nom): return "\(r.service.nom) " + String(localized: "suspect", comment: "Vérification en ligne") + (nom.map { " (\($0))" } ?? "")
        case .rienTrouvé(let sur):
            return "\(r.service.nom) " + (sur.map { String(localized: "aucun des \($0) ne le reconnaît", comment: "Vérification en ligne") } ?? String(localized: "ne le reconnaît pas", comment: "Vérification en ligne"))
        case .inconnu: return "\(r.service.nom) " + String(localized: "ne connaît pas ce fichier", comment: "Vérification en ligne")
        case .cléRefusée: return "\(r.service.nom) " + String(localized: "clé refusée", comment: "Vérification en ligne")
        case .quotaAtteint: return "\(r.service.nom) " + String(localized: "quota atteint", comment: "Vérification en ligne")
        case .erreur(let e): return "\(r.service.nom) " + String(localized: "erreur : \(e)", comment: "Vérification en ligne")
        }
    }

    /// UN FICHIER DÉPOSÉ OU CHOISI PASSE PARTOUT. Jusqu'au 23 décembre 2026 il n'allait que chez les services
    /// en ligne : les règles d'Apple, qui tournent sur ce Mac sans aucune clé, ne le voyaient pas. Une app est
    /// un dossier : c'est son exécutable principal qui est lu, le même que pour l'empreinte.
    func vérifieÀLaDemande(chemin: String, nom: String) async {
        if règles != nil, let cible = Self.cibleDEmpreinte(chemin) { await analyse(cible, nom: nom) }
        await vérifieEnLigne(chemin: chemin, nom: nom, àLaDemande: true)
    }

    /// UNE VÉRIFICATION : empreinte hors de l'acteur principal, services un par un, puis le journal,
    /// et la notification avec alarme si l'un d'eux reconnaît le fichier. `àLaDemande` : le bouton
    /// « Vérifier un fichier » de la rubrique, qui n'exige pas que le fichier vienne du réseau.
    func vérifieEnLigne(chemin: String, nom: String, àLaDemande: Bool) async {
        let services = servicesBranchés()
        guard !services.isEmpty else {
            if àLaDemande { trace("antivirus", String(localized: "\(nom) : aucune base branchée, rien vérifié", comment: "Texte de Vigyl : trace, constat ou notification")) }
            return
        }
        guard let cible = Self.cibleDEmpreinte(chemin) else {
            trace("antivirus", String(localized: "\(nom) : pas d'empreinte possible (dossier sans exécutable, ou fichier disparu)", comment: "Texte de Vigyl : trace, constat ou notification"))
            return
        }
        let chrono = ContinuousClock.now
        let empreinte: String
        do {
            empreinte = try await Task.detached(priority: .utility) { try Empreinte.sha256(fichier: cible) }.value
        } catch {
            trace("antivirus", String(localized: "\(nom) : empreinte illisible, \(error.localizedDescription)", comment: "Texte de Vigyl : trace, constat ou notification"))
            return
        }
        let msEmpreinte = Int(chrono.duration(to: .now) / .milliseconds(1))
        let (réponses, sautés, déjàVue) = await vérificationEnLigne.vérifie(chemin: chemin, empreinte: empreinte, services: services, maintenant: horloge.maintenant())
        let arrivée = arrivées.first { $0.chemin == chemin }
        // `try?` admis : une taille illisible laisse le champ vide dans le détail, rien d'autre.
        let taille = arrivée?.taille ?? ((try? FileManager.default.attributesOfItem(atPath: chemin))?[.size] as? Int)
        let fait = VérificationFaite(id: UUID(), nom: nom, chemin: chemin, empreinte: empreinte,
                                     date: horloge.maintenant(), réponses: réponses, sautés: sautés,
                                     taille: taille, nature: arrivée?.nature.texte,
                                     téléchargéPar: arrivée?.téléchargéPar, signature: arrivée?.signature.map(CodeDonnée.affiché),
                                     teamID: arrivée?.teamID, venuDuRéseau: arrivée?.venuDuRéseau ?? false, àLaDemande: àLaDemande,
                                     règles: analyses.first { $0.chemin == chemin || $0.chemin == cible }?.règles)
        vérificationsFaites.insert(fait, at: 0)
        if vérificationsFaites.count > Self.vérificationsGardées { vérificationsFaites.removeLast(vérificationsFaites.count - Self.vérificationsGardées) }
        écrisLHistoriqueAntivirus()

        let bilan = (réponses.map(Self.bilan) + sautés).joined(separator: " ; ")
        let ms = Int(chrono.duration(to: .now) / .milliseconds(1))
        trace("antivirus", String(localized: "\(nom), sha256 \(empreinte.prefix(12)) en \(msEmpreinte) ms, \(déjàVue ? String(localized: "déjà demandée aujourd'hui, réponses gardées", comment: "Vérification en ligne") : String(localized: "demandée", comment: "Vérification en ligne")) : \(bilan) (\(ms) ms en tout)", comment: "Texte de Vigyl : trace, constat ou notification"))

        let appliqué = niveauAppliqué(fait.reconnu ? .interruption : .journal, genre: .baseAntivirus)
        let texte = String(localized: "Bases antivirus, \(nom) : \(bilan)", comment: "Texte de Vigyl : trace, constat ou notification")
        do {
            try await journal.ajoute(Constat(capteur: .arrivées, sujet: .vérificationAntivirus(empreinte: empreinte, chemin: chemin),
                                             trace: texte + " (sha256 \(empreinte))" + appliqué.mention,
                                             intention: MesureIntention.maintenant(), niveau: appliqué.niveau))
        } catch {
            trace("antivirus", String(localized: "ÉCHEC d'écriture au journal : \(String(describing: error))", comment: "Texte de Vigyl : trace, constat ou notification"))
        }
        guard fait.reconnu, !déjàVue || àLaDemande else { return }
        let qui = réponses.filter { if case .reconnu = $0.verdict { true } else if case .suspect = $0.verdict { true } else { false } }
            .map(Self.bilan).joined(separator: " ; ")
        notifie(.baseAntivirus, titre: String(localized: "Reconnu dangereux : \(nom)", comment: "Titre d'une notification, base antivirus"),
                sousTitre: qui,
                corps: String(localized: "Ne l'ouvre pas. Clique pour voir le détail dans Vigyl.", comment: "Corps d'une notification, base antivirus"),
                infos: ["vérification": fait.id.uuidString])
        if réglages.niveau(de: .baseAntivirus) == .avecSon {
            if let alarme = NSSound(named: NSSound.Name("Sosumi")) {
                alarme.play()
            } else {
                trace("antivirus", String(localized: "son d'alarme Sosumi introuvable, seule la notification a sonné", comment: "Texte de Vigyl : trace, constat ou notification"))
            }
        }
    }

    func reconnaîtArrivée(_ a: Arrivée) {
        nouvellesArrivées.removeAll { $0.chemin == a.chemin }
        reconnusParEmm.insert(Self.clé(a))
        noteTraitée(.arrivées, .fichier(chemin: a.chemin))
        trace("arrivées", String(localized: "reconnu par toi : \(a.nom)", comment: "Texte de Vigyl : trace, constat ou notification"))
    }

    // MARK: Capteur 1, intention

    /// Cadence du sondage du presse-papiers. 10 Hz : au pire 100 ms entre ton copier et l'alerte, pour un
    /// coût nul, mesuré à M4. C'est la seule fenêtre où prévenir sert encore à quelque chose.
    static let cadencePressePapiers: Duration = .milliseconds(100)
    /// Au delà de ce délai, la lecture du contenu a été bloquée par une boîte système : le capteur se
    /// déclare aveugle plutôt que de geler. 300 ms, cent fois le coût mesuré à M4, qui était de 0 ms.
    static let délaiLectureMaximal: TimeInterval = 0.3

    private func démarreIntention() async {
        let presse = NSPasteboard.general
        var dernier = presse.changeCount
        états[.intention] = .actif(dernierPassage: horloge.maintenant())
        trace("intention", String(localized: "sondage du presse-papiers à 10 Hz, changeCount initial \(dernier)", comment: "Texte de Vigyl : trace, constat ou notification"))
        while !Task.isCancelled {
            try? await Task.sleep(for: Self.cadencePressePapiers)
            let courant = presse.changeCount
            guard courant != dernier else { continue }
            // Le saut : combien d'écritures depuis le dernier sondage, 100 ms plus tôt. Une copie
            // ordinaire en fait une ; un remplacement plus rapide que le sondage en fait deux, et
            // Vigyl ne voit que la seconde. Écrit au log quand il dépasse 1, pour le mesurer.
            let base = max(dernier, PressePapiersDeVigyl.dernièreÉcriture ?? dernier)
            let saut = courant - base
            dernier = courant
            if courant == PressePapiersDeVigyl.dernièreÉcriture {
                trace("intention", String(localized: "copie faite par Vigyl lui-même, pas analysée", comment: "Texte de Vigyl : trace, constat ou notification"))
                continue
            }
            SurveillantPrincipal.partagé.marque(String(localized: "presse-papiers", comment: "Étiquette d\'une pause de l\'acteur principal"))
            await examineLePressePapiers(presse, saut: saut)
        }
    }

    private func examineLePressePapiers(_ presse: NSPasteboard, saut: Int = 1) async {
        copiesVues += 1
        // Les types se lisent sans lire le contenu et portent la source (M4). C'est la première chose vue.
        let types = presse.types?.map(\.rawValue) ?? []
        // Un type dissimulé ou transitoire est posé par les gestionnaires de mots de passe : jamais lu.
        if types.contains(where: { $0.contains("ConcealedType") || $0.contains("TransientType") }) {
            trace("intention", String(localized: "copie ignorée : type dissimulé ou transitoire, le contenu n'est pas lu", comment: "Texte de Vigyl : trace, constat ou notification"))
            return
        }

        let (contenu, durée) = await Task.detached(priority: .userInitiated) { () -> (String?, TimeInterval) in
            let début = Date()
            let c = NSPasteboard.general.string(forType: .string)
            return (c, Date().timeIntervalSince(début))
        }.value
        // AVEUGLE SEULEMENT SI RIEN N'EST REVENU. Le même log : trois lectures lentes (1 088, 318 et
        // 430 ms) déclaraient le capteur aveugle alors que le contenu arrivait, en même temps qu'un
        // échange de sharingd avec un appareil voisin. Une lecture lente qui rend son texte n'est pas
        // une boîte système qui bloque : elle est dite, puis analysée comme les autres.
        if durée >= Self.délaiLectureMaximal {
            guard let contenu, !contenu.isEmpty else {
                états[.intention] = .aveugle(raison: .réglageManquant(String(localized: "l'accès au presse-papiers, à régler dans les Réglages Système", comment: "Texte de Vigyl : trace, constat ou notification")))
                trace("intention", String(localized: "lecture bloquée \(Int(durée * 1000)) ms : capteur aveugle, aucune demande faite", comment: "Texte de Vigyl : trace, constat ou notification"))
                return
            }
            // `hypothèse` : ce type marque une copie faite sur un autre appareil (presse-papiers
            // universel). Il n'est écrit que s'il est présent, jamais supposé.
            let distant = types.contains("com.apple.is-remote-clipboard")
            trace("intention", String(localized: "lecture lente, \(Int(durée * 1000)) ms, contenu reçu", comment: "Texte de Vigyl : trace, constat ou notification")
                  + (distant ? String(localized: " ; type « com.apple.is-remote-clipboard » présent, copie venue d'un autre appareil", comment: "Texte de Vigyl : trace, constat ou notification") : ""))
        }
        guard let contenu, !contenu.isEmpty else { return }

        let intention = MesureIntention.maintenant()
        let premierPlan = intention.appAuPremierPlan
        let (analyse, longueur, famille) = await Task.detached(priority: .userInitiated) {
            (RèglePressePapiers.analyse(contenu: contenu, types: types, appAuPremierPlan: premierPlan), contenu.count,
             AdresseCrypto.famille(contenu))
        }.value
        let texte = RèglePressePapiers.résumé(analyse, longueur: longueur)
            + ((analyse.motifs.isEmpty ? nil : premierPlan).map { String(localized: " ; au premier plan : \(NomApplication.nom(pour: $0))", comment: "Texte de Vigyl : trace, constat ou notification") } ?? "")
        trace("intention", "\(texte)\(analyse.suspect ? String(localized: " · SUSPECT") : "")"
              + (saut > 1 ? String(localized: " ; \(saut) écritures depuis le sondage précédent", comment: "Texte de Vigyl : trace, constat ou notification") : ""))
        await guetteLeRemplacement(contenu: contenu, famille: famille, premierPlan: premierPlan, saut: saut)

        // Une copie sans motif n'entre pas au journal : il y en a des dizaines par jour et elles ne
        // disent rien. Seule une copie qui porte un motif d'interpréteur est un fait à garder.
        guard !analyse.motifs.isEmpty else {
            états[.intention] = .actif(dernierPassage: horloge.maintenant())
            return
        }
        let appliqué = niveauAppliqué(analyse.niveau, genre: .pressePapiers)
        do {
            let relevé = try await journal.ajoute(Constat(capteur: .intention, sujet: .contrôle(nom: "presse-papiers"),
                                                          trace: texte + appliqué.mention, intention: intention,
                                                          niveau: appliqué.niveau))
            dernièresCopies.insert(relevé, at: 0)
            if dernièresCopies.count > 20 { dernièresCopies.removeLast() }   // 20 : de quoi relire une journée
            textesDesCopies[relevé.id] = String(contenu.prefix(Self.extraitMaximal))
            let gardées = Set(dernièresCopies.map(\.id))
            textesDesCopies = textesDesCopies.filter { gardées.contains($0.key) }
            états[.intention] = .actif(dernierPassage: horloge.maintenant())
            if analyse.suspect {
                // Les mêmes mots que la carte rouge de l'accueil : voir `TexteDAlerte`.
                notifie(.pressePapiers, titre: TexteDAlerte.grave(TexteDAlerte.copieÉtiquette),
                        sousTitre: TexteDAlerte.copieTitre,
                        corps: TexteDAlerte.copieConseil)
            }
            await rafraîchitRelevés()
        } catch {
            dernièreErreur = String(localized: "Capteur 1 : \(String(describing: error))", comment: "Texte de Vigyl : trace, constat ou notification")
            trace("intention", String(localized: "ÉCHEC d'écriture au journal : \(String(describing: error))", comment: "Texte de Vigyl : trace, constat ou notification"))
        }
    }

    // MARK: Capteur 1, l'adresse remplacée (feuille de route du 19 octobre, point 2)

    /// 2 secondes entre la copie d'une adresse et son remplacement. `hypothèse` à mesurer par
    /// `Outils/banc-presse-papiers.sh` : un voleur de presse papiers remplace en quelques
    /// millisecondes à quelques centaines (il guette le changeCount) ; quelqu'un qui copie deux
    /// adresses différentes de la même famille dans la même app en moins de 2 s est rare.
    static let fenêtreDeRemplacement: TimeInterval = 2

    /// La dernière adresse copiée, EN MÉMOIRE SEULEMENT : sa valeur ne va jamais au log ni au
    /// disque (règle dure : le log ne contient jamais le contenu du presse papiers).
    @ObservationIgnored private var dernièreAdresse: (famille: AdresseCrypto.Famille, valeur: String, date: Date, premierPlan: String?)?
    private(set) var remplacementsDAdresse: [RemplacementDAdresse] = []
    var remplacementsÀRegarder: [RemplacementDAdresse] { remplacementsDAdresse.filter { !alertesVues.contains($0.id) } }

    private func guetteLeRemplacement(contenu: String, famille: AdresseCrypto.Famille?, premierPlan: String?, saut: Int) async {
        guard let famille, réglages.gardeCrypto else { dernièreAdresse = nil; return }
        let valeur = contenu.trimmingCharacters(in: .whitespacesAndNewlines)
        let maintenant = horloge.maintenant()
        trace("intention", String(localized: "adresse \(famille.nom) copiée (forme seule, jamais le contenu)", comment: "Texte de Vigyl : trace, constat ou notification"))
        defer { dernièreAdresse = (famille, valeur, maintenant, premierPlan) }
        // DEUX CAS. Vu : l'adresse d'avant est connue, de la même famille, remplacée en 2 s au plus
        // dans la même app. Caché : deux écritures entre deux sondages (moins de 100 ms) et la
        // dernière est une adresse ; la première n'a jamais été lue. Mesuré par le banc du
        // 13 novembre 2026 à 10:10 : 526, 254 et 111 ms vus ; « aussitôt » (pbcopy enchaînés)
        // n'a laissé que « 2 écritures » et l'adresse finale, sans alerte. Sur les copies
        // ordinaires des logs du 12 et du 13 novembre, le saut vaut toujours 1 (hors vidage de
        // Vigyl). `hypothèse` : une app qui écrit deux fois en copiant une adresse donnerait une
        // fausse alerte ; elle ne coûte qu'une copie à refaire.
        let vu: Bool
        let avant: String
        let délai: Int
        if let d = dernièreAdresse, d.famille == famille, d.valeur != valeur,
           maintenant.timeIntervalSince(d.date) <= Self.fenêtreDeRemplacement, d.premierPlan == premierPlan {
            vu = true
            avant = AdresseCrypto.masque(d.valeur)
            délai = Int((maintenant.timeIntervalSince(d.date) * 1000).rounded())
        } else if saut >= 2 {
            vu = false
            avant = String(localized: "une copie jamais vue", comment: "Adresse remplacée, première écriture invisible")
            délai = Int(Self.cadencePressePapiers.components.attoseconds / 1_000_000_000_000_000)
        } else { return }
        // D106 pour le presse-papiers, voir plus bas : vidé tout de suite, avant la moindre écriture.
        let vidé = PressePapiersDeVigyl.vide()
        let r = RemplacementDAdresse(id: "adresse.\(UUID().uuidString)", date: maintenant, famille: famille,
                                     avant: avant, après: AdresseCrypto.masque(valeur),
                                     délaiMs: délai, premierPlan: premierPlan.map { NomApplication.nom(pour: $0) }, vu: vu, vidé: vidé)
        remplacementsDAdresse.insert(r, at: 0)
        if remplacementsDAdresse.count > 20 { remplacementsDAdresse.removeLast() }   // 20 : bien plus qu'un jour normal n'en verra
        let texte = (vu
            ? String(localized: "ADRESSE REMPLACÉE dans le presse-papiers : \(famille.nom), \(délai) ms après la copie, au premier plan \(r.premierPlan ?? "?")", comment: "Texte de Vigyl : trace, constat ou notification")
            : String(localized: "ADRESSE PROBABLEMENT REMPLACÉE dans le presse-papiers : \(famille.nom), écrite par dessus une autre copie en moins de \(délai) ms, au premier plan \(r.premierPlan ?? "?")", comment: "Texte de Vigyl : trace, constat ou notification"))
            + (vidé ? String(localized: " ; presse-papiers vidé par Vigyl", comment: "Texte de Vigyl : trace, constat ou notification")
                    : String(localized: " ; macOS a refusé de vider le presse-papiers", comment: "Texte de Vigyl : trace, constat ou notification"))
            + (saut > 1 ? String(localized: " ; \(saut) écritures depuis le sondage précédent", comment: "Texte de Vigyl : trace, constat ou notification") : "")
        trace("intention", texte)
        notifie(.crypto, titre: String(localized: "L'adresse que tu as copiée a été remplacée", comment: "Notification, adresse remplacée"),
                corps: vidé ? String(localized: "Vigyl a vidé le presse-papiers. Ne colle rien : un programme de ton Mac remplace les adresses. Ouvre Vigyl.", comment: "Notification, adresse remplacée")
                            : String(localized: "Ne colle pas : un programme de ton Mac remplace les adresses. Ouvre Vigyl.", comment: "Notification, adresse remplacée"))
        if réglages.niveau(de: .crypto) == .avecSon, let alarme = NSSound(named: NSSound.Name("Sosumi")) { alarme.play() }
        do {
            _ = try await journal.ajoute(Constat(capteur: .intention, sujet: .contrôle(nom: "presse-papiers"),
                                                 trace: texte, intention: MesureIntention.maintenant(), niveau: .interruption))
            await rafraîchitRelevés()
        } catch {
            trace("intention", String(localized: "ÉCHEC d'écriture au journal : \(String(describing: error))", comment: "Texte de Vigyl : trace, constat ou notification"))
        }
    }

    // MARK: Capteur 2, surface d'exécution automatique

    /// Inactivité au delà de laquelle une modification n'a pas d'intention derrière elle. 1 200 s, vingt minutes :
    /// le seuil du document pour « relevés pendant l'inactivité ». Une règle sans ligne de base, active dès le premier jour (D18).
    static let inactivitéSansIntention: TimeInterval = 1_200

    private func démarreSurface() async {
        do {
            try await surface.charge()
            let globaux = try await surface.relèveLesGlobaux()
            fichiersSurface = await surface.inventaire.values.sorted { $0.chemin < $1.chemin }
            rapportsClone = await surface.rapports
            trace("surface", String(localized: "inventaire : \(fichiersSurface.count) fichiers, ", comment: "Texte de Vigyl : trace, constat ou notification") + String(localized: "\(globaux.count) changements globaux depuis l'arrêt", comment: "Accordé au pluriel par le catalogue") + ", " + String(localized: "\(rapportsClone.count) rapports après clone", comment: "Accordé au pluriel par le catalogue") + String(localized: ", \(await surface.dépôtsConnus.count) dépôts connus", comment: "Texte de Vigyl : trace, constat ou notification"))
            for c in globaux { await journaliseSurface(c) }
            try await surface.surveille { chemins in
                // Filtre ici, hors de l'acteur principal : la construction d'un projet produit des milliers d'événements.
                let retenus = chemins.filter { self.surface.famille(de: $0) != nil || SurfaceExécution.racineDépôt(de: $0) != nil }
                guard !retenus.isEmpty else { return }
                Task { @MainActor in await self.examineSurface(retenus) }
            }
            états[.surfaceExécution] = .actif(dernierPassage: horloge.maintenant())
        } catch {
            dernièreErreur = String(localized: "Capteur 2 : \(String(describing: error))", comment: "Texte de Vigyl : trace, constat ou notification")
            trace("surface", String(localized: "ÉCHEC : \(String(describing: error))", comment: "Texte de Vigyl : trace, constat ou notification"))
            états[.surfaceExécution] = .aveugle(raison: .erreur(String(describing: error)))
        }
    }

    private func examineSurface(_ chemins: [String]) async {
        // Les .git d'abord : un clone neuf doit être connu avant qu'on regarde les fichiers du même lot,
        // pour que ceux ci aillent dans le rapport et non dans cinq relevés séparés.
        let ordonnés = Set(chemins).sorted { (SurfaceExécution.racineDépôt(de: $0) != nil) && (SurfaceExécution.racineDépôt(de: $1) == nil) }
        var refusés: [String] = []
        for chemin in ordonnés {
            do {
                if SurfaceExécution.racineDépôt(de: chemin) != nil {
                    if let dépôt = try await surface.signaleGit(chemin) { planifieRapport(dépôt: dépôt) }
                    // Un fichier sous .git n'est pas de la liste, sauf .git/config, qui passe par examine ci dessous.
                    if !chemin.hasSuffix("/.git/config") { continue }
                }
                // Sous un dépôt dont le rapport est en attente : le rapport portera ce fichier, pas un relevé à part.
                if rapportsEnAttente.keys.contains(where: { chemin.hasPrefix($0 + "/") }) {
                    if let dépôt = rapportsEnAttente.keys.first(where: { chemin.hasPrefix($0 + "/") }) { planifieRapport(dépôt: dépôt, silencieux: true) }
                    continue
                }
                if let c = try await surface.examine(chemin) { await journaliseSurface(c) }
            } catch let e as NSError where e.domain == NSCocoaErrorDomain && e.code == NSFileReadNoPermissionError {
                refusés.append(chemin)
            } catch {
                dernièreErreur = String(localized: "Capteur 2 : \(String(describing: error))", comment: "Texte de Vigyl : trace, constat ou notification")
                trace("surface", String(localized: "ÉCHEC sur \(chemin) : \(String(describing: error))", comment: "Texte de Vigyl : trace, constat ou notification"))
            }
        }
        if !refusés.isEmpty {
            let dossier = Self.dossierCommun(refusés).replacingOccurrences(of: NSHomeDirectory(), with: "~")
            trace("surface", String(localized: "\(refusés.count) fichiers illisibles : macOS refuse la lecture (données protégées d'une application), dans \(dossier)", comment: "Texte de Vigyl : trace, constat ou notification"))
        }
        fichiersSurface = await surface.inventaire.values.sorted { $0.chemin < $1.chemin }
        états[.surfaceExécution] = .actif(dernierPassage: horloge.maintenant())
    }

    /// Le plus long dossier commun à une liste de chemins, pour dire un lot en une ligne.
    static func dossierCommun(_ chemins: [String]) -> String {
        guard var commun = chemins.first.map({ ($0 as NSString).deletingLastPathComponent.split(separator: "/").map(String.init) }) else { return "" }
        for c in chemins.dropFirst() {
            let morceaux = (c as NSString).deletingLastPathComponent.split(separator: "/").map(String.init)
            commun = Array(zip(commun, morceaux).prefix { $0 == $1 }.map(\.0))
        }
        return "/" + commun.joined(separator: "/")
    }

    private func journaliseSurface(_ c: ChangementExécution) async {
        let intention = MesureIntention.maintenant()
        let sansGeste = (intention.secondesDepuisDernièreEntrée ?? 0) > Self.inactivitéSansIntention
        let voulu: Niveau
        switch c.genre {
        case .disparu: voulu = .journal
        case .apparu, .modifié: voulu = (c.fichier.famille == .agentGlobal || sansGeste) ? .interruption : .journal
        }
        let appliqué = niveauAppliqué(voulu, genre: .surfaceDExécution)
        let cheminCourt = c.fichier.chemin.replacingOccurrences(of: NSHomeDirectory(), with: "~")
        let première = String(c.fichier.description.split(separator: "\n").first ?? "")
        // « Changed : » en anglais, relevé le 23 septembre 2026 : l'espace avant les deux points
        // est une règle française, il se traduit avec la phrase.
        let texte = String(localized: "\(c.genre.texte) : \(cheminCourt) [\(c.fichier.famille.nom)] \(première)", comment: "Trace d'un changement d'exécution automatique")
        trace("surface", "\(texte)\(sansGeste ? String(localized: " · SANS GESTE") : "")")
        do {
            try await journal.ajoute(Constat(capteur: .surfaceExécution, sujet: .fichier(chemin: c.fichier.chemin),
                                             trace: texte + appliqué.mention, intention: intention,
                                             niveau: appliqué.niveau))
        } catch {
            dernièreErreur = String(localized: "Journal : \(String(describing: error))", comment: "Texte de Vigyl : trace, constat ou notification")
            trace("surface", String(localized: "ÉCHEC d'écriture au journal : \(String(describing: error))", comment: "Texte de Vigyl : trace, constat ou notification"))
        }
        // LE `>= .indicateur` EST LE COEUR DE D68. Un fait abaissé à 2 reste dans sa liste « à
        // regarder » et dans la rubrique ; seule la notification ne part pas. Avec un test
        // d'égalité à 3, éteindre un genre aurait fait DISPARAÎTRE le fait de l'écran, et un
        // réglage de confort n'a pas le droit de rendre Vigyl aveugle.
        if appliqué.niveau >= .indicateur {
            nouveautésSurface.removeAll { $0.fichier.chemin == c.fichier.chemin }
            nouveautésSurface.append(c)
            notifie(.surfaceDExécution, titre: c.fichier.famille == .agentGlobal ? String(localized: "Configuration d'agent modifiée", comment: "Texte de Vigyl : trace, constat ou notification") : String(localized: "Fichier exécuté automatiquement, sans geste", comment: "Texte de Vigyl : trace, constat ou notification"),
                    corps: c.fichier.chemin.replacingOccurrences(of: NSHomeDirectory(), with: "~"))
        }
        await rafraîchitRelevés()
    }

    /// Un .git neuf : on attend que la rafale retombe, chaque nouvel événement sous le dépôt repousse l'échéance.
    private func planifieRapport(dépôt: String, silencieux: Bool = false) {
        rapportsEnAttente[dépôt]?.cancel()
        rapportsEnAttente[dépôt] = Task {
            try? await Task.sleep(for: Self.retombéeClone)
            // 150 tours de 2 s : cinq minutes. Au delà, un clone interrompu a laissé son verrou.
            var tours = 0
            while !Task.isCancelled, tours < 150, SurfaceExécution.cloneEnCours(dépôt) {
                tours += 1
                try? await Task.sleep(for: Self.retombéeClone)
            }
            guard !Task.isCancelled else { return }
            await rapporteClone(dépôt: dépôt)
        }
        if !silencieux { trace("surface", String(localized: "clone détecté : \(dépôt.replacingOccurrences(of: NSHomeDirectory(), with: "~")), rapport dans \(String(describing: Self.retombéeClone))", comment: "Texte de Vigyl : trace, constat ou notification")) }
    }

    private func rapporteClone(dépôt: String) async {
        rapportsEnAttente[dépôt] = nil
        do {
            let rapport = try await surface.rapporte(dépôt: dépôt)
            rapportsClone = await surface.rapports
            fichiersSurface = await surface.inventaire.values.sorted { $0.chemin < $1.chemin }
            let court = dépôt.replacingOccurrences(of: NSHomeDirectory(), with: "~")
            let texte = String(localized: "Rapport après clone : \(court) contient ", comment: "Texte de Vigyl : trace, constat ou notification") + String(localized: "\(rapport.fichiers.count) fichiers exécutés automatiquement", comment: "Accordé au pluriel par le catalogue") +
                (rapport.fichiers.isEmpty ? "" : " : " + rapport.fichiers.map { ($0.chemin as NSString).lastPathComponent }.joined(separator: ", "))
            trace("surface", texte)
            try await journal.ajoute(Constat(capteur: .surfaceExécution, sujet: .fichier(chemin: dépôt), trace: texte, intention: MesureIntention.maintenant(), niveau: .indicateur))
            await rafraîchitRelevés()
        } catch {
            dernièreErreur = String(localized: "Rapport après clone : \(String(describing: error))", comment: "Texte de Vigyl : trace, constat ou notification")
            trace("surface", String(localized: "ÉCHEC du rapport après clone : \(String(describing: error))", comment: "Texte de Vigyl : trace, constat ou notification"))
        }
    }

    func reconnaîtSurface(_ c: ChangementExécution) {
        nouveautésSurface.removeAll { $0.fichier.chemin == c.fichier.chemin }
        reconnusParEmm.insert(Self.clé(c))
        noteTraitée(.surfaceExécution, .fichier(chemin: c.fichier.chemin))
        trace("surface", String(localized: "reconnu par toi : \(c.fichier.chemin)", comment: "Texte de Vigyl : trace, constat ou notification"))
    }

    // MARK: Première parole, D63

    /// Fenêtre du plafond des notifications de première parole. 3600 secondes : une heure
    /// glissante, la durée au bout de laquelle une rafale d'installation est finie.
    static let fenêtreParoles: TimeInterval = 3600

    /// Moment de la ligne de base du registre, quand il y en a une. Les applications inscrites à
    /// cet instant précis ne sont pas des premières paroles : elles parlaient déjà avant que
    /// Vigyl ne tienne la liste, et la rubrique ne doit pas les marquer.
    private(set) var ligneDeBaseParoles: Date?

    private func chargeLeRegistreDesParoles() async {
        do {
            try await registreParoles.charge()
            premièresParoles = await registreParoles.premièresParoles()
            ligneDeBaseParoles = await registreParoles.registre?.crééLe
            registreParolesPrêt = true
            if await registreParoles.sansLigneDeBase {
                trace("narc", String(localized: "registre des paroles absent : le premier relevé posera la ligne de base, ", comment: "Texte de Vigyl : trace, constat ou notification")
                      + String(localized: "aucune application ne sonnera.", comment: "Texte de Vigyl : trace, constat ou notification"))
            } else {
                let compte = await registreParoles.compte
                let depuis = ligneDeBaseParoles.map { JournalDébogage.nomDuJour($0) } ?? "?"
                trace("narc", String(localized: "registre des paroles : ", comment: "Texte de Vigyl : trace, constat ou notification") + String(localized: "\(compte) applications déjà entendues, ", comment: "Accordé au pluriel par le catalogue")
                      + String(localized: "ligne de base du \(depuis)", comment: "Texte de Vigyl : trace, constat ou notification"))
            }
        } catch {
            registreParolesPrêt = false
            trace("narc", String(localized: "AVEUGLE sur les premières paroles : \(String(describing: error)). Vigyl se tait plutôt que d'annoncer ", comment: "Texte de Vigyl : trace, constat ou notification")
                  + String(localized: "comme neuves des applications qu'il connaît, et le fichier n'est PAS écrasé.", comment: "Texte de Vigyl : trace, constat ou notification"))
        }
    }

    /// Le passage des premières paroles, à chaque lecture de flux. Il ne fait rien tant que le
    /// registre n'est pas chargé, et rien non plus pendant les dix premières secondes de vie
    /// d'une candidate : c'est le sursis qui laisse à la ligne d'appartenance le temps d'arriver.
    private func rendsLesPremièresParoles(maintenant: Date) async {
        guard registreParolesPrêt else { return }
        // Le sujet est l'application qui PORTE LA RÈGLE, pas l'émetteur : l'assistant de Discord
        // ne sonne pas sous son propre nom. Un émetteur sans identifiant est écarté : « quelque
        // chose de non nommé a parlé » n'aide à décider de rien (D60), et tous les flux sans
        // identité partagent la même ligne vide.
        var présentes: Set<String> = []
        for émetteur in agrégatFlux.applications.values {
            let chef = ÉmetteurVu.paquet(de: AgrégatFlux.chef(de: émetteur.identifiant, appartenance: englobantePar))
            if !chef.isEmpty { présentes.insert(chef) }
        }
        guard !présentes.isEmpty else { return }

        // Premier lancement de l'histoire : ce qui parle aujourd'hui est la ligne de base, et rien
        // ne sonne. Exactement le geste de Shield, pour la même raison : sans elle, 156 notifications.
        if await registreParoles.sansLigneDeBase {
            do {
                let passage = try await registreParoles.inscris(présentes, maintenant: maintenant)
                premièresParoles = await registreParoles.premièresParoles()
                ligneDeBaseParoles = await registreParoles.registre?.crééLe
                if passage.ligneDeBase {
                    trace("narc", String(localized: "ligne de base des paroles : ", comment: "Texte de Vigyl : trace, constat ou notification") + String(localized: "\(présentes.count) applications inscrites, ", comment: "Accordé au pluriel par le catalogue")
                          + String(localized: "aucune notification. À partir de maintenant, une application absente de cette ", comment: "Texte de Vigyl : trace, constat ou notification")
                          + String(localized: "liste qui parle est une première parole.", comment: "Texte de Vigyl : trace, constat ou notification"))
                }
            } catch {
                trace("narc", String(localized: "ÉCHEC d'écriture de la ligne de base des paroles : \(String(describing: error)). Rien n'est ", comment: "Texte de Vigyl : trace, constat ou notification")
                      + String(localized: "annoncé, elle sera retentée au passage suivant.", comment: "Texte de Vigyl : trace, constat ou notification"))
            }
            return
        }

        // Une fois par lancement : les applications déjà connues voient leur dernière parole
        // avancer, pour que l'oubli du registre sorte bien la moins récemment entendue.
        if !paroleRafraîchie {
            paroleRafraîchie = true
            do { try await registreParoles.rafraîchis(présentes, maintenant: maintenant) }
            catch { trace("narc", String(localized: "registre des paroles, rafraîchissement refusé : \(String(describing: error))", comment: "Texte de Vigyl : trace, constat ou notification")) }
        }

        let candidates = await registreParoles.inconnues(parmi: présentes)
        // Sursis. Une candidate qui disparaît de l'agrégat perd son sursis : elle ne peut pas
        // disparaître du fichier du jour, mais elle peut être rangée sous une application connue
        // par une ligne G arrivée entre temps, et c'est exactement le cas qu'on attend.
        var sursis = sursisParoles.filter { candidates.contains($0.key) }
        for c in candidates where sursis[c] == nil { sursis[c] = maintenant }
        let mûres = sursis.filter { maintenant.timeIntervalSince($0.value) >= Self.sursisParole }
            .map(\.key).sorted()
        for m in mûres { sursis.removeValue(forKey: m) }
        sursisParoles = sursis
        guard !mûres.isEmpty else { return }

        let passage: PassageParoles
        do { passage = try await registreParoles.inscris(Set(mûres), maintenant: maintenant) }
        catch {
            trace("narc", String(localized: "ÉCHEC d'écriture du registre des paroles : \(String(describing: error)). Rien n'est annoncé, ", comment: "Texte de Vigyl : trace, constat ou notification")
                  + String(localized: "ces applications seront revues comme neuves au passage suivant.", comment: "Texte de Vigyl : trace, constat ou notification"))
            return
        }
        premièresParoles = await registreParoles.premièresParoles()
        let intention = MesureIntention.maintenant()
        for identifiant in passage.premières {
            let nom = NomApplication.nom(pour: identifiant)
            let (où, entrant) = oùParle(identifiant)
            // Le jour de la ligne de base, Narc n'interrompt JAMAIS. La ligne de base est posée au
            // premier relevé, avec ce qui a parlé depuis minuit : lancée à 00 h 01, elle ne contient
            // que trois applications, et les cent cinquante autres sonneraient au fil de la journée
            // alors qu'elles étaient là depuis toujours. Le fait est écrit, il n'est pas crié.
            // Trois raisons de se taire, et chacune dit laquelle dans le log.
            let dApple = !réglages.premièreParoleInclutApple && estUnBinaireDApple(identifiant)
            let place = !jourDeLaLigneDeBase && !dApple && placePourUneParole(maintenant: maintenant)
            let raison: String
            if jourDeLaLigneDeBase { raison = String(localized: " [jour de la ligne de base, rien n'interrompt]", comment: "Texte de Vigyl : trace, constat ou notification") }
            else if dApple { raison = String(localized: " [binaire d'Apple, ton réglage ne les fait pas sonner]", comment: "Texte de Vigyl : trace, constat ou notification") }
            else { raison = String(localized: " [notification tue par le plafond de \(Self.plafondParolesParHeure) par heure]", comment: "Texte de Vigyl : trace, constat ou notification") }
            let texte = String(localized: "Première parole : \(nom) (\(identifiant))", comment: "Texte de Vigyl : trace, constat ou notification") + (où.map { entrant ? String(localized: ", depuis \($0)", comment: "Texte de Vigyl : trace, constat ou notification") : String(localized: ", vers \($0)", comment: "Texte de Vigyl : trace, constat ou notification") } ?? "")
            trace("narc", texte + (place ? "" : raison))
            do {
                // D68 : le niveau écrit est celui qui a eu lieu. `place` a déjà écarté le jour de
                // la ligne de base, les binaires d'Apple et le plafond horaire ; `niveauAppliqué`
                // ajoute le réglage de genre. Une première parole tue reste au niveau 2 et non 1 :
                // sa pastille « 1re fois » est bien VISIBLE dans la rubrique, donc le fait est vu.
                let appliqué = niveauAppliqué(place ? .interruption : .indicateur, genre: .premièreParole)
                try await journal.ajoute(Constat(capteur: .réseau, sujet: .application(identifiant: identifiant),
                                                 trace: texte + appliqué.mention, intention: intention,
                                                 niveau: appliqué.niveau))
            } catch {
                trace("narc", String(localized: "ÉCHEC d'écriture au journal de la première parole de \(identifiant) : \(String(describing: error))", comment: "Texte de Vigyl : trace, constat ou notification"))
            }
            if place {
                notificationsDeParole.append(maintenant)
                notifie(.premièreParole, titre: String(localized: "\(nom) parle pour la première fois", comment: "Texte de Vigyl : trace, constat ou notification"),
                        corps: (où.map { entrant ? String(localized: "Depuis \($0). ", comment: "Texte de Vigyl : trace, constat ou notification") : String(localized: "Vers \($0). ", comment: "Texte de Vigyl : trace, constat ou notification") } ?? "") + String(localized: "Vigyl ne l'avait jamais entendue sur ce Mac.", comment: "Texte de Vigyl : trace, constat ou notification"))
            } else {
                parolesTues += 1
            }
        }
    }

    /// Où cette application vient de parler, tel que la rubrique l'affiche : le nom d'hôte que
    /// macOS a donné, sinon l'adresse et le port. Le correspondant le plus actif du groupe, celui
    /// qui décrit le mieux ce qui vient de se passer.
    ///
    /// Le tri des groupes coûte un balayage de toutes les applications, mais il n'a lieu QUE
    /// quand une première parole est confirmée, donc une poignée de fois par jour.
    private func oùParle(_ identifiantDePaquet: String) -> (texte: String?, entrant: Bool) {
        guard let groupe = agrégatFlux.groupesTriés(appartenance: englobantePar)
            .first(where: { $0.identifiantDePaquet == identifiantDePaquet }) else { return (nil, false) }
        let tous = groupe.correspondantsTriés
        // LA RÉSOLUTION DE NOMS N'EST PAS UNE DESTINATION, MESURÉ SUR LE JOURNAL DU 18 SEPTEMBRE.
        //
        // Ce sont exactement les deux familles que la rubrique replie depuis D60, 53 pour le DNS
        // et 5353 pour la découverte du réseau local : ni l'une ni l'autre n'aide à décider si on
        // coupe une application. On prend donc le premier correspondant qui n'en est pas, et on
        // ne retombe sur elles que s'il n'y a rien d'autre, en le DISANT plutôt qu'en donnant
        // l'adresse de la box.
        if let vrai = tous.first(where: { $0.port != 53 && $0.port != 5353 }) {
            return (nomDHôte(adresse: vrai.adresse, port: vrai.port) ?? vrai.extrémité,
                    vrai.entrants > 0 && vrai.sortants == 0)
        }
        guard let repli = tous.first else { return (nil, false) }
        return (repli.port == 53 ? String(localized: "une résolution de nom, rien d'autre pour l'instant", comment: "Texte de Vigyl : trace, constat ou notification")
                                 : String(localized: "la découverte du réseau local, rien d'autre pour l'instant", comment: "Texte de Vigyl : trace, constat ou notification"),
                false)
    }

    /// EST CE UN BINAIRE D'APPLE, AUTANT QUE VIGYL PUISSE LE SAVOIR. Deux conditions, et la
    /// seconde est celle qui compte.
    ///
    /// 1. L'identifiant de paquet commence par `com.apple.`. Seul, ce test ne vaut RIEN : un
    ///    identifiant est une chaîne que n'importe qui écrit dans son Info.plist, et se nommer
    ///    `com.apple.quelquechose` suffirait à ne plus jamais sonner. Un capteur qui se laisse
    ///    faire taire par un nom choisi par celui qu'il surveille ne surveille rien.
    ///
    /// 2. AUCUN émetteur de ce paquet ne porte de préfixe d'équipe. C'est la vraie condition, et
    ///    elle vient de la signature, pas du nom : les binaires d'Apple sont signés par l'autorité
    ///    d'Apple et n'ont pas d'équipe déclarée, alors qu'un binaire tiers signé pour être
    ///    distribué en a forcément une, sur dix caractères, que l'extension colle devant
    ///    l'identifiant. Mesuré le 18 septembre 2026 : `KL8N8XSYF4.com.brave.Browser` porte la
    ///    sienne, `com.apple.airport.airportd` arrive nu.
    ///
    /// CE QUE ÇA NE COUVRE PAS, ET IL FAUT LE DIRE. Un binaire signé pour le développement local,
    /// sans équipe, et nommé `com.apple.…` passerait ce test. Le journal chaîné garde sa ligne et
    /// la rubrique sa pastille dans tous les cas : ce réglage ne peut faire perdre qu'une
    /// notification, jamais un fait.
    ///
    /// Le balayage coûte un passage sur les émetteurs, 165 le 18 septembre. Il n'a lieu qu'à une
    /// première parole confirmée, donc une poignée de fois par jour.
    /// Les dossiers que SIP interdit d'écrire, même à la racine : ce qui s'y exécute a été posé
    /// par Apple. Plus étroit que `OrigineProcessus.préfixesSystème` exprès : /usr/local,
    /// /private/var/db et /Library/Developer y sont, et la racine peut y écrire.
    static let préfixesScellés = ["/System/", "/Library/Apple/", "/usr/bin/", "/usr/sbin/", "/usr/libexec/", "/bin/", "/sbin/"]

    /// Paquet → tous ses chemins vus sont scellés. Appris des lignes I de l'extension, qui portent
    /// le chemin du processus. Un seul chemin hors des dossiers scellés suffit à passer à faux, et
    /// on n'en revient pas : un identifiant « com.apple. » porté par un binaire du dossier personnel
    /// ne doit JAMAIS se taire au motif qu'Apple en a un autre du même nom.
    private var paquetsScellés: [String: Bool] = [:]

    private func apprendCheminDÉmetteur(_ application: String, adresse: String) {
        // Les DEUX chemins d'une ligne déléguée doivent être scellés : « mDNSResponder POUR x »
        // porte l'identité de x, et un mDNSResponder scellé ne dit rien de x.
        let chemins = adresse.components(separatedBy: " POUR ")
        guard chemins.allSatisfy({ $0.hasPrefix("/") }) else { return }
        let paquet = ÉmetteurVu.paquet(de: application)
        let scellé = chemins.allSatisfy { c in
            Self.préfixesScellés.contains { c.hasPrefix($0) } || estDansUnCryptexScellé(c)
        }
        paquetsScellés[paquet] = (paquetsScellés[paquet] ?? true) && scellé
    }

    /// LES CRYPTEX D'APPLE SONT SCELLÉS PAR LEUR MONTAGE, PAS PAR LEUR DOSSIER.
    ///
    /// Mesuré le même jour, `mount | grep cryptexd`, deux volumes :
    ///     /dev/disk13s1 on …/mnt/com.apple.iPhoneOS.SimulatorRuntime-v24.1.434.0.y2nEuD
    ///                   (apfs, sealed, local, read-only, journaled, nobrowse)
    ///     /dev/disk15s1 on …/mnt/com.apple.MobileAsset.MetalToolchain-v27.1.266.1.eyDIJu
    ///                   (apfs, sealed, local, read-only, journaled, nobrowse)
    ///
    /// Le dossier `mnt/` lui même est sur le volume de données, où la racine écrit : un préfixe ne
    /// suffirait pas. Un chemin ne compte donc que s'il est DANS un volume monté exactement à
    /// `mnt/<nom>`, en APFS et en lecture seule, vérifié par `statfs` au premier chemin vu.
    ///
    /// CE QUE ÇA NE COUVRE PAS : `statfs` ne rend pas le drapeau « sealed » que `mount` affiche.
    /// La racine pourrait monter là une image APFS à elle, en lecture seule. Il lui faudrait déjà
    /// les droits de root, et la conséquence reste une notification de première parole manquée,
    /// jamais un fait effacé du journal.
    static let dossierCryptex = "/private/var/run/com.apple.security.cryptexd/mnt/"
    /// Point de montage vers son verdict, pour ne pas refaire `statfs` à chaque ligne I.
    private var cryptexVérifiés: [String: Bool] = [:]

    private func estDansUnCryptexScellé(_ chemin: String) -> Bool {
        let complet = chemin.hasPrefix("/var/run/") ? "/private" + chemin : chemin
        guard complet.hasPrefix(Self.dossierCryptex),
              let nom = complet.dropFirst(Self.dossierCryptex.count).split(separator: "/").first
        else { return false }
        let montage = Self.dossierCryptex + nom
        if let connu = cryptexVérifiés[montage] { return connu }
        var fs = statfs()
        let code = statfs(montage, &fs) == 0 ? 0 : errno
        let point = code == 0 ? withUnsafeBytes(of: fs.f_mntonname) { octets in String(decoding: octets.prefix(while: { $0 != 0 }), as: UTF8.self) } : ""
        let type = code == 0 ? withUnsafeBytes(of: fs.f_fstypename) { octets in String(decoding: octets.prefix(while: { $0 != 0 }), as: UTF8.self) } : ""
        let lectureSeule = code == 0 && (fs.f_flags & UInt32(MNT_RDONLY)) != 0
        let scellé = code == 0 && point == montage && type == "apfs" && lectureSeule
        cryptexVérifiés[montage] = scellé
        trace("narc", scellé
              ? String(localized: "cryptex \(String(nom)) : volume \(type) monté en lecture seule, ses programmes comptent comme binaires d'Apple", comment: "Texte de Vigyl : trace, constat ou notification")
              : code == ENOENT
              ? String(localized: "cryptex \(String(nom)) : plus monté, sans doute depuis un redémarrage ; impossible de le vérifier, ses programmes ne comptent pas comme binaires d'Apple", comment: "Texte de Vigyl : trace, constat ou notification")
              : String(localized: "cryptex \(String(nom)) : statfs \(code), type « \(type) », monté sur « \(point) », lecture seule \(lectureSeule ? "1" : "0") ; ses programmes ne comptent pas comme binaires d'Apple", comment: "Texte de Vigyl : trace, constat ou notification"))
        return scellé
    }

    /// Journal du 24 septembre 2026 : « Première parole : XProtect (com.apple.XProtectFramework.XProtect) »
    /// sans la mention « binaire d'Apple », alors que son chemin est /Library/Apple/System/…, que
    /// SIP scelle. Le critère de la signature seule (aucune équipe) l'a manqué. Le chemin scellé
    /// suffit désormais ; l'équipe reste le critère quand aucun chemin n'a été vu.
    private func estUnBinaireDApple(_ identifiantDePaquet: String) -> Bool {
        guard identifiantDePaquet.hasPrefix("com.apple.") else { return false }
        if let scellé = paquetsScellés[identifiantDePaquet] { return scellé }
        let siens = agrégatFlux.applications.values.filter {
            ÉmetteurVu.paquet(de: $0.identifiant) == identifiantDePaquet
        }
        guard !siens.isEmpty else { return false }   // rien à examiner : on ne se tait pas par défaut
        return siens.allSatisfy { $0.équipe == nil }
    }

    /// Reste t il de la place sous le plafond horaire. Purge la fenêtre au passage.
    private func placePourUneParole(maintenant: Date) -> Bool {
        notificationsDeParole.removeAll { maintenant.timeIntervalSince($0) > Self.fenêtreParoles }
        return notificationsDeParole.count < Self.plafondParolesParHeure
    }

    /// Vrai quand la ligne de base du registre a été posée aujourd'hui. Ce jour là, Narc écrit
    /// tout et n'interrompt rien : la ligne de base ne contient que ce qui avait déjà parlé depuis
    /// minuit, et le reste de la journée n'est pas une nouveauté, c'est un rattrapage.
    var jourDeLaLigneDeBase: Bool {
        guard let base = ligneDeBaseParoles else { return false }
        return aujourdhui().contains(base)
    }

    /// LE JOUR EN COURS, CALCULÉ UNE FOIS PAR JOUR ET NON UNE FOIS PAR APPLICATION. Time Profiler
    /// du 2 octobre 2026 à 9 h 02, fenêtre ouverte sur l'accueil : 23 des 1 204 échantillons du fil
    /// principal dans `aParléPourLaPremièreFoisAujourdHui`, appelée pour chacune des 308
    /// applications à chaque dessin de l'accueil, avec deux `Calendar.current.isDate` par appel.
    /// L'intervalle du jour est gardé et refait seulement quand l'heure en sort (minuit).
    @ObservationIgnored private var intervalleDuJour: DateInterval?

    private func aujourdhui() -> DateInterval {
        let maintenant = horloge.maintenant()
        if let j = intervalleDuJour, j.start <= maintenant, maintenant < j.end { return j }
        let j = Calendar.current.dateInterval(of: .day, for: maintenant) ?? DateInterval(start: maintenant, duration: 1)
        intervalleDuJour = j
        return j
    }

    /// Combien d'applications ont parlé pour la première fois aujourd'hui, en une passe.
    var nombreDePremièresParolesAujourdhui: Int {
        guard !jourDeLaLigneDeBase else { return 0 }
        let jour = aujourdhui()
        let base = ligneDeBaseParoles
        return premièresParoles.values.reduce(0) { n, quand in
            if let base, abs(quand.timeIntervalSince(base)) < 1 { return n }
            return jour.contains(quand) && quand < jour.end ? n + 1 : n
        }
    }

    /// Vrai quand cette application a parlé pour la première fois aujourd'hui. Les inscriptions de
    /// la ligne de base sont écartées : elles portent toutes l'instant exact de la ligne de base,
    /// et marquer 156 applications « 1re fois » le jour de l'installation ne dirait rien de vrai.
    /// Une seconde de tolérance, parce que la date est persistée à la milliseconde.
    func aParléPourLaPremièreFoisAujourdHui(_ identifiantDePaquet: String) -> Bool {
        guard !jourDeLaLigneDeBase, let quand = premièresParoles[identifiantDePaquet] else { return false }
        if let base = ligneDeBaseParoles, abs(quand.timeIntervalSince(base)) < 1 { return false }
        let jour = aujourdhui()
        return jour.contains(quand) && quand < jour.end
    }

    // MARK: Shield

    /// Délai entre un événement FSEvents et le scan : 300 ms, le temps qu'un installeur finisse
    /// d'écrire ses deux ou trois plists, pour un seul relevé par geste et pas un par fichier.
    static let délaiScanShield: Duration = .milliseconds(300)
    private var scanShieldEnAttente: Task<Void, Never>?

    private func démarreShield() async {
        do {
            try await shield.charge()
            if await shield.inventaireRefait {
                // La raison est celle de la version COURANTE du schéma, pas celle de la version 2 :
                // « sfltool → launchctl » datait du 5 septembre et s'est affiché le 19 pour un
                // changement qui n'avait rien à voir (la forme des identifiants d'extension système).
                trace("shield", String(localized: "inventaire d'une version antérieure du schéma : refait en ligne de base. \(InventairePersistance.raisonDeLaVersionCourante)", comment: "Texte de Vigyl : trace, constat ou notification"))
            }
            await rafraîchitQuarantaine()
            if réglages.lectureDétaillée == .auLancement { await litLesÉlémentsDétaillés() }
            // Premier lancement : ligne de base, aucun changement. Sinon : ce qui a bougé pendant l'arrêt
            // passe par le même chemin que le reste, journal et notification compris. Rien n'est avalé.
            await scanneShield(déclencheur: String(localized: "démarrage", comment: "Ce qui a déclenché une relecture de Défenses, écrit dans la trace"))
            ligneDeBaseShield = await shield.inventaire?.crééLe
            trace("shield", String(localized: "inventaire : \(élémentsShield.count) éléments, ligne de base du \(ligneDeBaseShield.map { JournalDébogage.nomDuJour($0) } ?? "?")", comment: "Texte de Vigyl : trace, constat ou notification"))
            let parEmplacement = EmplacementPersistance.allCases.map { e in "\(e.nom) \(élémentsShield.filter { $0.emplacement == e }.count)" }
            trace("shield", String(localized: "par emplacement : \(parEmplacement.joined(separator: ", ")) ; quarantaine : \(quarantaine.count)", comment: "Texte de Vigyl : trace, constat ou notification"))
            // D5 : une source qu'on n'a pas pu lire se dit, et ne se confond jamais avec un zéro.
            // Une écriture de fichier de travail qui a échoué se dit, une fois par raison nouvelle.
            for raison in await capteurArrivées.échecsDÉcriture + capteurApplications.échecsDÉcriture
            where échecsDÉcritureDits.insert(raison).inserted {
                trace("capteurs", String(localized: "ÉCRITURE REFUSÉE : \(raison). Ce qui vient d'être mesuré n'est PAS ", comment: "Texte de Vigyl : trace, constat ou notification")
                      + String(localized: "enregistré, et sera revu comme neuf au prochain lancement.", comment: "Texte de Vigyl : trace, constat ou notification"))
            }
            démarragesAveugles = await shield.emplacementsNonLus
            élémentsDétaillésLus = await shield.détaillésLus
            for raison in await shield.aveugles {
                trace("shield", String(localized: "AVEUGLE : \(raison). Les éléments déjà connus de cette source sont conservés, ", comment: "Texte de Vigyl : trace, constat ou notification")
                      + String(localized: "ni comparés ni annoncés disparus. Le compte ci-dessus est donc incomplet.", comment: "Texte de Vigyl : trace, constat ou notification"))
            }
            // `self` capturé en fort : Vigie vit aussi longtemps que l'app, et une fermeture Sendable
            // ne peut pas capturer une variable faible (avertissement Swift 6).
            try await shield.surveille { chemins in
                Task { @MainActor in self.planifieScanShield(déclencheur: chemins) }
            }
            états[.persistance] = .actif(dernierPassage: horloge.maintenant())
            await demandeAutorisationNotifications()
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(Shield.cadenceScan))
                SurveillantPrincipal.partagé.marque(String(localized: "persistance", comment: "Étiquette d\'une pause de l\'acteur principal"))
                await scanneShield(déclencheur: String(localized: "cadence", comment: "Ce qui a déclenché une relecture de Défenses, écrit dans la trace"))
            }
        } catch {
            dernièreErreur = String(localized: "Shield : \(String(describing: error))", comment: "Texte de Vigyl : trace, constat ou notification")
            trace("shield", String(localized: "ÉCHEC : \(String(describing: error))", comment: "Texte de Vigyl : trace, constat ou notification"))
            états[.persistance] = .aveugle(raison: .erreur(String(describing: error)))
        }
    }

    private func planifieScanShield(déclencheur: [String]) {
        scanShieldEnAttente?.cancel()
        scanShieldEnAttente = Task {
            try? await Task.sleep(for: Self.délaiScanShield)
            guard !Task.isCancelled else { return }
            await scanneShield(déclencheur: déclencheur.map { ($0 as NSString).lastPathComponent }.joined(separator: ", "))
        }
    }

    private var gestesRécents: [String: Date] = [:]
    static let fenêtreGesteDeEmm: TimeInterval = 60

    private func noteLeGeste(_ nom: String) {
        let maintenant = horloge.maintenant()
        gestesRécents[nom] = maintenant
        gestesRécents = gestesRécents.filter { maintenant.timeIntervalSince($0.value) < Self.fenêtreGesteDeEmm }
    }

    private func vientDuGesteDeEmm(_ nom: String) -> Bool {
        guard let quand = gestesRécents[nom] else { return false }
        return horloge.maintenant().timeIntervalSince(quand) < Self.fenêtreGesteDeEmm
    }

    func scanneShield(déclencheur: String) async {
        do {
            let changements = try await shield.scanne()
            élémentsShield = await shield.inventaire?.éléments ?? []
            états[.persistance] = .actif(dernierPassage: horloge.maintenant())
            guard !changements.isEmpty else { return }
            let intention = MesureIntention.maintenant()
            trace("shield", String(localized: "\(changements.count) changements", comment: "Accordé au pluriel par le catalogue") + String(localized: ", déclencheur \(déclencheur)", comment: "Texte de Vigyl : trace, constat ou notification"))
            for c in changements {
                let genre = c.revenu ? String(localized: "Revenu (déjà vu sur ce Mac, puis parti), sans alerte", comment: "Un service de session déjà vu qui revient") : c.genre.texte
                let texte = String(localized: "\(genre) : \(c.élément.nom) dans \(c.élément.emplacement.nom), \(c.élément.détail)", comment: "Texte de Vigyl : trace, constat ou notification")
                trace("shield", texte)
                let appliqué = niveauAppliqué(c.niveau, genre: .persistance)
                try await journal.ajoute(Constat(capteur: .persistance, sujet: .fichier(chemin: c.élément.id),
                                                 trace: texte + appliqué.mention, intention: intention,
                                                 niveau: appliqué.niveau))
                if appliqué.niveau >= .indicateur, !vientDuGesteDeEmm(c.élément.nom) {
                    nouveautésShield.removeAll { $0.élément.id == c.élément.id }
                    nouveautésShield.append(c)
                    notifie(.persistance, titre: c.genre == .apparu ? String(localized: "Nouveau programme au démarrage", comment: "Titre d'une notification, démarrage") : String(localized: "Programme de démarrage modifié", comment: "Titre d'une notification, démarrage"),
                            sousTitre: String(localized: "\(c.élément.nom) dans \(c.élément.emplacement.nom). \(intention.secondesDepuisDernièreEntrée.map { String(localized: "Dernière frappe il y a \(Int($0)) s.") } ?? "")", comment: "Texte de Vigyl : trace, constat ou notification"),
                            corps: c.genre == .apparu ? TexteDAlerte.démarrageNouveauConseil : TexteDAlerte.démarrageModifiéConseil)
                }
            }
            await rafraîchitRelevés()
        } catch {
            dernièreErreur = String(localized: "Shield : \(String(describing: error))", comment: "Texte de Vigyl : trace, constat ou notification")
            trace("shield", String(localized: "ÉCHEC du scan : \(String(describing: error))", comment: "Texte de Vigyl : trace, constat ou notification"))
            états[.persistance] = .aveugle(raison: .erreur(String(describing: error)))
        }
    }

    // MARK: La revue de la ligne de base, D70

    private(set) var revueShield: [ÉlémentRevu] = []
    private(set) var revueShieldEnCours = false
    /// Vrai une fois la revue jouée : sert à distinguer « pas encore regardé » de « tout reconnu ».
    private(set) var revueShieldJouée = false

    /// À LA DEMANDE, JAMAIS AU BATTEMENT. Elle lance `codesign` sur chaque programme, une dizaine
    /// de millisecondes chacun, et une revue qui se rejoue toute seule toutes les deux minutes
    /// coûterait pour rien : ce qu'elle montre ne change pas d'une minute à l'autre, par définition,
    /// puisque ce sont des choses qui étaient déjà là.
    func faisLaRevueDeShield() async {
        guard !revueShieldEnCours else { return }
        revueShieldEnCours = true
        defer { revueShieldEnCours = false }
        revueShield = await shield.revue()
        revueShieldJouée = true
        let inconnus = revueShield.filter { !$0.estDApple }.count
        trace("shield", String(localized: "revue de la ligne de base : ", comment: "Texte de Vigyl : trace, constat ou notification") + String(localized: "\(revueShield.count) éléments à hauts droits pas encore reconnus", comment: "Accordé au pluriel par le catalogue")
              + String(localized: ", dont \(inconnus) hors Apple. ", comment: "Texte de Vigyl")
              + String(localized: "Elle ne rend aucun verdict : elle montre ce que la ligne de base a rangé en silence.", comment: "Texte de Vigyl : trace, constat ou notification"))
        for raison in await shield.échecsDeRevue where échecsDÉcritureDits.insert(raison).inserted {
            trace("shield", String(localized: "ÉCRITURE REFUSÉE : \(raison)", comment: "Texte de Vigyl : trace, constat ou notification"))
        }
    }

    /// « C'est moi » sur un élément de la revue. Il sort de la liste, il RESTE dans l'inventaire et
    /// dans le journal, et un changement futur le fera sonner comme n'importe quel autre.
    func reconnaîtPersistance(_ r: ÉlémentRevu) async {
        await shield.reconnaît(r.élément.id)
        revueShield.removeAll { $0.id == r.id }
        trace("shield", String(localized: "reconnu par toi : \(r.élément.nom) (\(r.élément.id))", comment: "Texte de Vigyl : trace, constat ou notification"))
        do {
            try await journal.ajoute(Constat(capteur: .persistance, sujet: .fichier(chemin: r.élément.id),
                                             trace: String(localized: "Reconnu par toi à la revue de la ligne de base : \(r.élément.nom), \(r.programme)", comment: "Texte de Vigyl : trace, constat ou notification"),
                                             intention: MesureIntention.maintenant(), niveau: .journal))
        } catch {
            trace("shield", String(localized: "ÉCHEC d'écriture au journal de la reconnaissance : \(String(describing: error))", comment: "Texte de Vigyl : trace, constat ou notification"))
        }
    }

    /// Le bouton « désactiver » : réversible, jamais automatique, sous ta main seule (D23).
    func neutralise(_ élément: ÉlémentPersistance) async {
        guard élément.emplacement.peutNeutraliser else { return }
        do {
            let label = élément.nom.hasSuffix(".plist") ? nil : élément.nom
            let q = try await quarantaineStore.neutralise(chemin: élément.id, label: label, motif: String(localized: "désactivé par toi dans Shield", comment: "Texte de Vigyl : trace, constat ou notification"), relevé: nil)
            noteLeGeste(élément.nom)
            trace("shield", String(localized: "neutralisé : \(élément.id) → quarantaine/\(q.nom)", comment: "Texte de Vigyl : trace, constat ou notification"))
            try await journal.ajoute(Constat(capteur: .persistance, sujet: .fichier(chemin: élément.id), trace: String(localized: "Désactivé par toi, mis en quarantaine : \(élément.nom)", comment: "Constat du journal"), intention: MesureIntention.maintenant(), niveau: .journal))
            nouveautésShield.removeAll { $0.élément.id == élément.id }
            noteTraitée(.persistance, .fichier(chemin: élément.id))
            await rafraîchitQuarantaine()
            await scanneShield(déclencheur: String(localized: "neutralisation", comment: "Ce qui a déclenché une relecture de Défenses, écrit dans la trace"))
        } catch {
            dernièreErreur = String(localized: "Neutralisation : \(String(describing: error))", comment: "Texte de Vigyl : trace, constat ou notification")
            trace("shield", String(localized: "ÉCHEC de neutralisation : \(String(describing: error))", comment: "Texte de Vigyl : trace, constat ou notification"))
        }
    }

    func restaure(_ élément: ÉlémentQuarantaine) async {
        do {
            try await quarantaineStore.restaure(élément)
            // Le nom en quarantaine porte l'extension .plist, celui de l'inventaire non : on note les deux.
            noteLeGeste(élément.nom)
            noteLeGeste((élément.nom as NSString).deletingPathExtension)
            trace("shield", String(localized: "restauré : \(élément.origine)", comment: "Texte de Vigyl : trace, constat ou notification"))
            try await journal.ajoute(Constat(capteur: .persistance, sujet: .fichier(chemin: élément.origine), trace: String(localized: "Restauré par toi depuis la quarantaine : \(élément.nom)", comment: "Texte de Vigyl : trace, constat ou notification"), intention: MesureIntention.maintenant(), niveau: .journal))
            await rafraîchitQuarantaine()
            await scanneShield(déclencheur: String(localized: "restauration", comment: "Ce qui a déclenché une relecture de Défenses, écrit dans la trace"))
            // Ce qu'on restaure, on l'a voulu : ça sort des nouveautés à regarder.
            nouveautésShield.removeAll { $0.élément.id == élément.origine }
        } catch {
            dernièreErreur = String(localized: "Restauration : \(String(describing: error))", comment: "Texte de Vigyl : trace, constat ou notification")
            trace("shield", String(localized: "ÉCHEC de restauration : \(String(describing: error))", comment: "Texte de Vigyl : trace, constat ou notification"))
        }
    }

    func litLesÉlémentsDétaillés() async {
        guard réglages.lectureDétaillée != .désactivé else { return }
        lectureDétailléeEnCours = true
        defer { lectureDétailléeEnCours = false }
        do {
            let n = try await shield.litLesÉlémentsDétaillés()
            trace("shield", String(localized: "lecture détaillée (sfltool) : \(n) éléments d'ouverture", comment: "Texte de Vigyl : trace, constat ou notification"))
            await scanneShield(déclencheur: String(localized: "lecture détaillée", comment: "Texte de Vigyl : trace, constat ou notification"))
        } catch {
            dernièreErreur = String(localized: "Lecture détaillée : \(String(describing: error))", comment: "Texte de Vigyl : trace, constat ou notification")
            trace("shield", String(localized: "ÉCHEC de la lecture détaillée (autorisation refusée ?) : \(String(describing: error))", comment: "Texte de Vigyl : trace, constat ou notification"))
        }
    }

    // MARK: Réglages

    /// Combien de notifications chaque genre a tues depuis le lancement, par identifiant de genre.
    /// Un réglage qui fait taire doit pouvoir dire COMBIEN il a tu, sinon le silence se lit comme
    /// une absence de fait.
    private(set) var notificationsTues: [String: Int] = [:]

    /// MET DE CÔTÉ UN FICHIER DE RÉGLAGES QU'ON N'A PAS SU LIRE, AVANT DE L'ÉCRASER.
    ///
    /// Une copie datée à côté, et le fait est dit. Coûte un fichier de quelques centaines d'octets
    /// dans les cas rares où la lecture échoue, et rend un réglage perdu retrouvable à la main.
    private func metDeCôtéLesRéglagesIllisibles() {
        guard réglagesIllisibles != nil,
              FileManager.default.fileExists(atPath: fichierRéglages.path) else { return }
        let nom = String(localized: "réglages-illisible-\(Int(horloge.maintenant().timeIntervalSince1970)).json", comment: "Texte de Vigyl : trace, constat ou notification")
        let voisin = fichierRéglages.deletingLastPathComponent().appendingPathComponent(nom)
        do {
            try FileManager.default.copyItem(at: fichierRéglages, to: voisin)
            trace("réglages", String(localized: "le fichier illisible est mis de côté dans \(nom) AVANT d'écrire par ", comment: "Texte de Vigyl : trace, constat ou notification")
                  + String(localized: "dessus : ce que Vigyl n'a pas su lire n'est pas perdu, et ce qui va être écrit ", comment: "Texte de Vigyl : trace, constat ou notification")
                  + String(localized: "sont les défauts en mémoire, pas tes anciens réglages.", comment: "Texte de Vigyl : trace, constat ou notification"))
        } catch {
            trace("réglages", String(localized: "ÉCHEC de la mise de côté du fichier illisible, rien n'est écrit : \(String(describing: error))", comment: "Texte de Vigyl : trace, constat ou notification"))
        }
    }

    func règle(notification genre: GenreNotification, niveau: NiveauNotification) {
        metDeCôtéLesRéglagesIllisibles()
        var nouveaux = réglages
        nouveaux.notifications[genre.rawValue] = niveau
        guard nouveaux != réglages else { return }
        do {
            try nouveaux.écris(dans: fichierRéglages)
            réglages = nouveaux
            réglagesIllisibles = nil
            trace("réglages", String(localized: "notification « \(genre.titre) » → \(niveau.titre)", comment: "Texte de Vigyl : trace, constat ou notification"))
        } catch {
            dernièreErreur = String(localized: "Réglages : \(String(describing: error))", comment: "Texte de Vigyl : trace, constat ou notification")
            trace("réglages", String(localized: "ÉCHEC d'écriture, le réglage n'est PAS appliqué : \(String(describing: error))", comment: "Texte de Vigyl : trace, constat ou notification"))
        }
    }

    func règle(premièreParoleInclutApple inclut: Bool) {
        metDeCôtéLesRéglagesIllisibles()
        var nouveaux = réglages
        nouveaux.premièreParoleInclutApple = inclut
        guard nouveaux != réglages else { return }
        do {
            try nouveaux.écris(dans: fichierRéglages)
            réglages = nouveaux
            réglagesIllisibles = nil
            trace("réglages", String(localized: "première parole, binaires d'Apple : \(inclut ? String(localized: "ils sonnent") : String(localized: "ils ne sonnent pas"))", comment: "Texte de Vigyl : trace, constat ou notification"))
        } catch {
            dernièreErreur = String(localized: "Réglages : \(String(describing: error))", comment: "Texte de Vigyl : trace, constat ou notification")
            trace("réglages", String(localized: "ÉCHEC d'écriture, le réglage n'est PAS appliqué : \(String(describing: error))", comment: "Texte de Vigyl : trace, constat ou notification"))
        }
    }

    func règle(gardeCrypto allumée: Bool) {
        guard allumée || blocagesD106.isEmpty else { return }
        metDeCôtéLesRéglagesIllisibles()
        var nouveaux = réglages
        nouveaux.gardeCrypto = allumée
        guard nouveaux != réglages else { return }
        do {
            try nouveaux.écris(dans: fichierRéglages)
            réglages = nouveaux
            réglagesIllisibles = nil
            PagesMontrées.partagé.crypto = allumée
            trace("réglages", allumée
                  ? String(localized: "Garde crypto allumée", comment: "Texte de Vigyl : trace, constat ou notification")
                  : String(localized: "Garde crypto éteinte : page cachée, portefeuilles, extensions et adresses copiées plus surveillés", comment: "Texte de Vigyl : trace, constat ou notification"))
            if allumée { Task { await relisLeCoffre() } } else {
                coffre = nil
                dernièreAdresse = nil
                remplacementsDAdresse = []
            }
        } catch {
            dernièreErreur = String(localized: "Réglages : \(String(describing: error))", comment: "Texte de Vigyl : trace, constat ou notification")
            trace("réglages", String(localized: "ÉCHEC d'écriture, le réglage n'est PAS appliqué : \(String(describing: error))", comment: "Texte de Vigyl : trace, constat ou notification"))
        }
    }

    func règle(lectureDétaillée mode: ModeLectureDétaillée) {
        metDeCôtéLesRéglagesIllisibles()
        var nouveaux = réglages
        nouveaux.lectureDétaillée = mode
        do {
            try nouveaux.écris(dans: fichierRéglages)
            réglages = nouveaux
            réglagesIllisibles = nil
            trace("réglages", String(localized: "lecture détaillée → \(mode.titre)", comment: "Texte de Vigyl : trace, constat ou notification"))
        } catch {
            dernièreErreur = String(localized: "Réglages : \(String(describing: error))", comment: "Texte de Vigyl : trace, constat ou notification")
            trace("réglages", String(localized: "ÉCHEC d'écriture : \(String(describing: error))", comment: "Texte de Vigyl : trace, constat ou notification"))
        }
    }

    /// La dernière crontab sauvegardée avant un retrait, pour la remettre d'un clic.
    private(set) var dernièreSauvegardeCron: URL?

    func retireLigneCron(_ élément: ÉlémentPersistance) async {
        guard élément.emplacement == .cron else { return }
        do {
            let sauvegarde = try await shield.retireLigneCron(élément.détail)
            dernièreSauvegardeCron = sauvegarde
            noteLeGeste(élément.nom)
            trace("shield", String(localized: "ligne cron retirée par toi : \(élément.détail) ; crontab d'avant gardée dans \(sauvegarde.path.replacingOccurrences(of: NSHomeDirectory(), with: "~"))", comment: "Texte de Vigyl : trace, constat ou notification"))
            try await journal.ajoute(Constat(capteur: .persistance, sujet: .contrôle(nom: "cron"), trace: String(localized: "Ligne cron retirée par toi : \(élément.détail)", comment: "Constat du journal"), intention: MesureIntention.maintenant(), niveau: .journal))
            nouveautésShield.removeAll { $0.élément.id == élément.id }
            noteTraitée(.persistance, .fichier(chemin: élément.id))
            await scanneShield(déclencheur: String(localized: "retrait d'une ligne cron", comment: "Ce qui a déclenché une relecture de Défenses, écrit dans la trace"))
        } catch {
            dernièreErreur = String(localized: "Retrait cron : \(error.localizedDescription)", comment: "Texte de Vigyl : trace, constat ou notification")
            trace("shield", String(localized: "ÉCHEC du retrait de la ligne cron : \(error.localizedDescription)", comment: "Texte de Vigyl : trace, constat ou notification"))
        }
    }

    /// Remet la dernière crontab sauvegardée, telle quelle.
    func remetLaCrontab() async {
        guard let s = dernièreSauvegardeCron else { return }
        do {
            try await shield.remetLaCrontab(s)
            dernièreSauvegardeCron = nil
            trace("shield", String(localized: "crontab remise par toi depuis \(s.lastPathComponent)", comment: "Texte de Vigyl : trace, constat ou notification"))
            try await journal.ajoute(Constat(capteur: .persistance, sujet: .contrôle(nom: "cron"), trace: String(localized: "Crontab remise par toi depuis la sauvegarde", comment: "Constat du journal"), intention: MesureIntention.maintenant(), niveau: .journal))
            await scanneShield(déclencheur: String(localized: "crontab remise", comment: "Ce qui a déclenché une relecture de Défenses, écrit dans la trace"))
        } catch {
            trace("shield", String(localized: "ÉCHEC de la remise de la crontab : \(error.localizedDescription)", comment: "Texte de Vigyl : trace, constat ou notification"))
        }
    }

    /// Ce qui a changé dans un profil de shell au dernier changement vu.
    func différenceDuProfil(_ chemin: String) async -> String? {
        await shield.différence(duProfil: chemin)
    }

    /// « C'est moi » : la nouveauté sort de la liste à regarder, elle reste dans le journal et l'inventaire.
    func reconnaît(_ changement: ChangementPersistance) {
        nouveautésShield.removeAll { $0.élément.id == changement.élément.id }
        reconnusParEmm.insert(Self.clé(changement))
        noteTraitée(.persistance, .fichier(chemin: changement.élément.id))
        trace("shield", String(localized: "reconnu par toi : \(changement.élément.id)", comment: "Texte de Vigyl : trace, constat ou notification"))
    }

    private func rafraîchitQuarantaine() async {
        do { quarantaine = try await quarantaineStore.liste() }
        catch { dernièreErreur = String(localized: "Quarantaine : \(String(describing: error))", comment: "Texte de Vigyl : trace, constat ou notification"); trace("shield", String(localized: "ÉCHEC de lecture de la quarantaine : \(String(describing: error))", comment: "Texte de Vigyl : trace, constat ou notification")) }
    }

    // MARK: Notifications (niveau 3, jamais modales, D6)

    /// `parTonClic` : la fenêtre de macOS ne s'ouvre que depuis un bouton (Mise en route), jamais au lancement, où personne ne sait
    /// encore pourquoi (audit du 29 décembre 2026). Sans clic, on lit l'état et on le dit.
    func demandeAutorisationNotifications(parTonClic: Bool = false) async {
        let centre = UNUserNotificationCenter.current()
        // L'état réel D'ABORD. Redemander une autorisation déjà refusée ne la rétablit pas et produit
        // une ligne d'échec à chaque lancement : c'est du bruit, pas un diagnostic (constaté le 7 septembre 2026).
        let état = await centre.notificationSettings().authorizationStatus
        switch état {
        case .authorized, .provisional:
            notificationsAutorisées = true
            raisonNotifications = nil
            trace("notifications", String(localized: "autorisées", comment: "Notifications permises par macOS"))
        case .denied:
            notificationsAutorisées = false
            raisonNotifications = Self.refusEnregistré
            trace("notifications", String(localized: "refusées par un réglage du système (statut denied), aucune nouvelle demande ne sera faite : macOS ne rouvre pas une demande déjà tranchée", comment: "Texte de Vigyl : trace, constat ou notification"))
        case .notDetermined:
            guard parTonClic else {
                notificationsAutorisées = false
                raisonNotifications = String(localized: "Pas encore demandées : le bouton est dans Réglages, Autorisations.", comment: "Texte de Vigyl : trace, constat ou notification")
                trace("notifications", String(localized: "pas encore demandées à macOS", comment: "Texte de Vigyl : trace, constat ou notification"))
                return
            }
            do {
                let accordé = try await centre.requestAuthorization(options: [.alert, .sound])
                notificationsAutorisées = accordé
                raisonNotifications = accordé ? nil : String(localized: "Refusées à la demande", comment: "Texte de Vigyl : trace, constat ou notification")
                trace("notifications", accordé ? String(localized: "autorisées", comment: "Notifications permises par macOS") : String(localized: "refusées à la demande", comment: "Texte de Vigyl : trace, constat ou notification"))
            } catch {
                notificationsAutorisées = false
                raisonNotifications = String(localized: "macOS a refusé la demande : \(error.localizedDescription)", comment: "Texte de Vigyl : trace, constat ou notification")
                trace("notifications", String(localized: "demande impossible : \(error.localizedDescription)", comment: "Texte de Vigyl : trace, constat ou notification"))
            }
        @unknown default:
            notificationsAutorisées = false
            raisonNotifications = String(localized: "État d'autorisation inconnu de ce SDK", comment: "Texte de Vigyl : trace, constat ou notification")
            trace("notifications", String(localized: "état inconnu : \(état.rawValue)", comment: "Texte de Vigyl : trace, constat ou notification"))
        }
    }

    nonisolated var lienNotifications: URL? {
        URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension")
    }

    /// Le refus lu dans les réglages de macOS, au lancement comme en cours de route.
    private static var refusEnregistré: String {
        String(localized: "macOS a enregistré un refus pour Vigyl. Le niveau 3 continue d'apparaître dans le panneau, la barre de menus et le journal : la détection n'est pas dégradée, seule l'alerte sonore et visuelle manque. Toi seul peux le lever, dans Réglages Système, Notifications, Vigyl.", comment: "Texte de Vigyl : trace, constat ou notification")
    }

    /// Relit l'autorisation sans jamais la DEMANDER. Deux appels différents qu'il ne faut pas
    /// confondre : demander ouvre une boîte et macOS refuse de la rouvrir une fois tranchée ;
    /// relire ne coûte rien et peut se faire cent fois.
    func relitLesNotifications() async {
        let état = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        let autorisées = (état == .authorized || état == .provisional)
        // Ne parler QUE si l'état a changé : relu à chaque battement, une trace par passage serait
        // six lignes de bruit par minute.
        guard autorisées != notificationsAutorisées else { return }
        // PREMIER RELEVÉ, PAS UN CHANGEMENT. `notificationsAutorisées` part à nil : au démarrage,
        // la garde ci dessus passe forcément, et la ligne annonçait « changement vu sans
        // redémarrage » alors que rien n'avait changé. Relevé le 20 septembre 2026 : deux lignes
        // « autorisées » à 741 ms d'écart, dont une qui mentait. Le premier relevé se tait, c'est
        // `demandeAutorisationNotifications` qui écrit la ligne d'état initiale.
        let premierRelevé = notificationsAutorisées == nil
        notificationsAutorisées = autorisées
        raisonNotifications = autorisées ? nil : (raisonNotifications ?? Self.refusEnregistré)
        guard !premierRelevé else { return }
        trace("notifications", autorisées
              ? String(localized: "autorisées, changement vu sans redémarrage", comment: "Texte de Vigyl : trace, constat ou notification")
              : String(localized: "plus autorisées, changement vu sans redémarrage", comment: "Texte de Vigyl : trace, constat ou notification"))
    }

    // MARK: Le niveau écrit est celui qui a eu lieu, D68

    /// LE JOURNAL NE DIT JAMAIS QU'IL A INTERROMPU QUAND IL S'EST TU.
    ///
    /// LA RÈGLE : le niveau ÉCRIT est celui qui a été APPLIQUÉ, jamais celui qui était voulu.
    ///
    ///     avec son      niveau 3, il a interrompu et il a sonné
    ///     silencieuse   niveau 3, il a interrompu sans bruit ; l'interruption a bien eu lieu
    ///     éteinte       niveau 2, indicateur : visible dans sa rubrique, ne l'interrompt pas
    ///
    /// Et la raison de l'abaissement est écrite dans la trace : on ne perd pas l'information que le
    /// capteur, lui, jugeait que ça valait une interruption.
    func niveauAppliqué(_ voulu: Niveau, genre: GenreNotification) -> (niveau: Niveau, mention: String) {
        guard voulu == .interruption else { return (voulu, "") }
        switch réglages.niveau(de: genre) {
        case .avecSon, .silencieuse: return (.interruption, "")
        case .éteinte: return (.indicateur, String(localized: " [niveau abaissé à indicateur : tu as éteint les notifications de ce genre]", comment: "Texte de Vigyl : trace, constat ou notification"))
        }
    }

    /// ENVOIE, OU NE FAIT QUE TAIRE. Voir `GenreNotification` : ce réglage ne touche QUE
    /// l'interruption. La ligne du journal chaîné a déjà été écrite par l'appelant, la rubrique
    /// affiche déjà l'élément, et le compteur a déjà compté. Éteindre un genre ne fait donc
    /// perdre aucun fait, et c'est la seule raison pour laquelle ce réglage peut exister.
    private func notifie(_ genre: GenreNotification, titre: String, sousTitre: String? = nil, corps: String, infos: [String: String] = [:]) {
        let niveau = réglages.niveau(de: genre)
        guard niveau != .éteinte else {
            notificationsTues[genre.rawValue, default: 0] += 1
            trace("notifications", String(localized: "TUE par ton réglage, genre « \(genre.titre) » : \(titre). ", comment: "Texte de Vigyl : trace, constat ou notification")
                  + String(localized: "Le fait est au journal et dans sa rubrique, seule la notification n'est pas partie.", comment: "Texte de Vigyl : trace, constat ou notification"))
            return
        }
        let contenu = UNMutableNotificationContent()
        contenu.title = titre
        if let sousTitre { contenu.subtitle = sousTitre }
        contenu.body = corps
        if !infos.isEmpty { contenu.userInfo = infos }
        // Silencieuse : AUCUN son, et pas un son discret. C'est ce qu'il demande, « une
        // notification silencieuse ou une notification qui sort avec un petit bip ».
        contenu.sound = niveau == .avecSon ? .default : nil
        let requête = UNNotificationRequest(identifier: UUID().uuidString, content: contenu, trigger: nil)
        UNUserNotificationCenter.current().add(requête) { erreur in
            if let erreur { Task { @MainActor in self.trace("notifications", String(localized: "ÉCHEC d'envoi : \(String(describing: erreur))", comment: "Texte de Vigyl : trace, constat ou notification")) } }
        }
    }

    func brancheLesRetours() {
        guard Nuage.disponible else { return trace("retours", String(localized: "cette copie n'est pas signée pour iCloud : la page mène à GitHub", comment: "Texte de Vigyl : trace, constat ou notification")) }
        let dis: (String) -> Void = { [weak self] in self?.trace("retours", $0) }
        CompteDesRetours.partagé.trace = dis; Signalements.partagé.trace = dis; Demandes.partagé.trace = dis
        let annonce: (String, String, CheminDesRetours.Cible) -> Void = { [weak self] t, c, ou in
            self?.notifie(.retour, titre: t, corps: c, infos: ["retours": ou.texte])
            self?.trace("retours", String(localized: "notification envoyée : \(t)", comment: "Texte de Vigyl : trace, constat ou notification"))
        }
        Signalements.partagé.notifie = annonce; Demandes.partagé.notifie = annonce
        Task {
            try? await Task.sleep(for: .seconds(5))
            while true {
                await vérifieLesRetours()
                try? await Task.sleep(for: .seconds(CompteDesRetours.partagé.admin ? 300 : 1_800))
            }
        }
    }

    func vérifieLesRetours() async {
        await Signalements.partagé.vérifieEnSilence()
        await Demandes.partagé.vérifieEnSilence()
    }

    /// Les neuf capteurs. Appelé par `ouvreEtBat` UNE FOIS le verrou du journal pris, jamais avant.
    /// UN SYMBOLE QUI N'EXISTE PAS NE SE VOIT PAS : SwiftUI dessine une case vide, sans erreur ni
    /// avertissement. Payé le 19 octobre 2026, l'icône Fichiers de la barre était vide. Chaque
    /// symbole de la barre, d'Avancé et des services est donc vérifié au lancement, et un absent
    /// se dit au log.
    private func vérifieLesSymboles() {
        let noms = Set(Rubrique.allCases.map(\.symbole) + ServiceAntivirus.allCases.map(\.symbole))
        let absents = noms.filter { NSImage(systemSymbolName: $0, accessibilityDescription: nil) == nil }.sorted()
        if absents.isEmpty {
            trace("vigyl", String(localized: "symboles des rubriques et des services : \(noms.count) vérifiés, aucun absent", comment: "Texte de Vigyl : trace, constat ou notification"))
        } else {
            trace("vigyl", String(localized: "SYMBOLES ABSENTS, dessinés vides : \(absents.joined(separator: ", "))", comment: "Texte de Vigyl : trace, constat ou notification"))
        }
    }

    private func lanceLesCapteurs() {
        vérifieLesSymboles()
        tâches.append(Task { await self.relisLesReconnus() })
        tâches.append(Task { await self.boucleDePosture() })
        tâches.append(Task { await self.boucleDIntrusion() })
        tâches.append(Task { await self.démarreShield() })
        tâches.append(Task { await self.démarreSurface() })
        tâches.append(Task { await self.démarreIntention() })
        tâches.append(Task { await self.démarreArrivées() })
        tâches.append(Task { await self.démarreAnalyse() })
        tâches.append(Task { await self.passeApplications() })
        tâches.append(Task { await self.boucleDuCoffre() })
        tâches.append(Task { await self.litNarc() })
        tâches.append(Task { await self.mesureSonPropreCoût() })
        tâches.append(Task { await self.enregistreLaPerformance() })
        // Le journal de bord est chargé au lancement, pas à l'ouverture de sa rubrique : les cartes
        // de l'accueil y renvoient. 5 secondes : après le démarrage des capteurs (2,95 s mesurées
        // le 20 septembre 2026) et la vérification de la chaîne qui part à 3 s.
        tâches.append(Task {
            do { try await Task.sleep(for: .seconds(5)) } catch { return }
            await self.chargeLeJournalDeBord()
        })
        let débogageDuGuet = self.débogage
        let unifiéDuGuet = Logger(subsystem: "com.emm.Vigyl", category: "débogage")
        let catégorieDuGuet = Bundle.main.localizedString(forKey: "vigyl", value: "vigyl", table: nil)
        SurveillantPrincipal.partagé.surFigement = { texte in
            unifiéDuGuet.error("[vigyl] \(texte, privacy: .public)")
            let ligne = "\(JournalDébogage.horodatage(Date()))  [\(catégorieDuGuet)] \(texte)"
            Task.detached {
                do { try await débogageDuGuet.écris(ligne) }
                catch { unifiéDuGuet.error("[vigyl] écriture du figement refusée : \(String(describing: error), privacy: .public)") }
            }
        }
        SurveillantPrincipal.partagé.surPauseLongue = { [weak self] p in
            guard let self else { return }
            let mac = self.relevésPerformance.last.map { r in
                let âge = Int(self.horloge.maintenant().timeIntervalSince(r.date))
                let vieux = âge <= 30 ? "" : âge < 120
                    ? String(localized: " ; ATTENTION, relevé vieux de \(âge) s", comment: "Texte de Vigyl : trace, constat ou notification")
                    : String(localized: " ; ATTENTION, relevé vieux de \(âge / 60) min", comment: "Texte de Vigyl : trace, constat ou notification")
                return String(localized: " ; Mac au dernier relevé : processeur \(r.cpuOccupé.map { "\(Int($0.rounded())) %" } ?? "?"), charge \(r.charge.map { $0.formatted(.number.precision(.fractionLength(1)).locale(Langue.locale)) } ?? "?"), WindowServer \(r.windowServerCPU.map { "\(Int($0.rounded())) %" } ?? "?"), pression \(r.pression.map { "\($0)" } ?? "?")", comment: "Texte de Vigyl : trace, constat ou notification") + vieux
            } ?? ""
            self.trace("vigyl", String(localized: "acteur principal bloqué \(Int((p.durée * 1000).rounded())) ms, dont \(Int((p.calcul * 1000).rounded())) ms de calcul de Vigyl, pendant : \(p.récit)", comment: "Texte de Vigyl : trace, constat ou notification") + mac)
        }
        SurveillantPrincipal.partagé.installe()
    }

    /// Délai avant la vérification d'intégrité. 3 secondes : le démarrage complet est `mesuré` à
    /// 2,95 s le 20 septembre 2026 (13,967 → 16,922), dont 1,0 s pour le capteur 3, le plus long.
    /// `vérifie()` relit 36 827 lignes et MONOPOLISE l'acteur du journal pendant 1,5 s : lancée tout
    /// de suite, elle fait attendre derrière elle tous les constats de démarrage, et comme
    /// `Journal.ajoute` date le relevé une fois entré dans l'acteur, ces constats seraient datés de
    /// la fin de la vérification au lieu de leur propre instant. Mesuré : deux identités partagées
    /// calculées à 15,316 sont sorties à 15,809 et 15,819. La vérification contrôle le PASSÉ, elle
    /// n'a aucune raison d'être prioritaire sur des faits qui ont lieu maintenant.
    static let délaiAvantVérificationDeLaChaîne: Duration = .seconds(3)

    private func ouvreEtBat() async {
        let avantOuverture = Date()
        do {
            let faits = try await journal.ouvre()
            if faits.octetsInachevés > 0 {
                trace("journal", String(localized: "dernière ligne inachevée retirée, \(faits.octetsInachevés) octets : le Mac ou Vigyl s'est arrêté pendant l'écriture", comment: "Texte de Vigyl : trace, constat ou notification"))
            }
            if faits.joursÀLaCorbeille > 0 {
                trace("journal", String(localized: "plus de \(Journal.rétentionJours) jours : \(faits.joursÀLaCorbeille) fichiers du journal mis à la Corbeille", comment: "Texte de Vigyl : trace, constat ou notification"))
            }
        } catch ErreurJournal.autreÉcrivain(let chemin) {
            // Une autre instance de Vigyl tient le journal : celle-ci se tait au lieu de casser la
            // chaîne. Aucun capteur n'est lancé, cette instance n'a rien à faire ici.
            trace("journal", String(localized: "REFUS : une autre instance tient le verrou \(chemin), cette instance se termine", comment: "Texte de Vigyl : trace, constat ou notification"))
            try? await Task.sleep(for: .milliseconds(200))   // 200 ms : le temps que la ligne de log touche le disque
            NSApplication.shared.terminate(nil)
            return
        } catch {
            // Journal illisible, mais Vigyl VOIT toujours. Les capteurs démarrent quand même : perdre
            // la mémoire chaînée n'est pas une raison de perdre aussi la vue. L'échec est daté, visible
            // dans l'interface, et aucune ligne ne prétendra avoir été écrite.
            dernièreErreur = String(localized: "Journal : \(String(describing: error))", comment: "Texte de Vigyl : trace, constat ou notification")
            trace("journal", String(localized: "ÉCHEC d'ouverture, les capteurs démarrent SANS journal chaîné : \(String(describing: error))", comment: "Texte de Vigyl : trace, constat ou notification"))
            lanceLesCapteurs()
            return
        }
        // LA LIGNE D'OUVERTURE EST ÉCRITE ICI, pas après la vérification. Défaut introduit par moi
        // ce matin et vu dans le journal de 11 h 15 : la seule ligne « [journal] ouvert » sortait à
        // 15,791, c'est à dire à la fin de la VÉRIFICATION, alors que le verrou était pris depuis
        // 14,29. Le texte disait « ouvert » pour un autre événement, et le moment de la prise du
        // verrou, qui est justement ce que la correction de ce matin devait rendre vérifiable,
        // n'était plus mesurable nulle part.
        let msOuverture = Int(Date().timeIntervalSince(avantOuverture) * 1000)
        trace("journal", String(localized: "ouvert et verrou pris en \(msOuverture) ms, les capteurs démarrent maintenant", comment: "Texte de Vigyl : trace, constat ou notification"))
        // AU PREMIER LANCEMENT, APRÈS L'ÉCRAN DES AUTORISATIONS (voir Bienvenue.swift). Ensuite, cette attente rend la main tout de suite.
        await Bienvenue.partagé.attend()
        lanceLesCapteurs()
        do {
            try? await Task.sleep(for: Self.délaiAvantVérificationDeLaChaîne)
            var intégritéInitiale = try await journal.vérifie()
            trace("journal", String(localized: "chaîne \(intégritéInitiale.intacte ? String(localized: "intacte", comment: "Mot d'une trace") : String(localized: "CASSÉE", comment: "Mot d'une trace")), \(intégritéInitiale.lignes) lignes dans \(intégritéInitiale.fichiers) fichiers, tête \(intégritéInitiale.tête.prefix(12))", comment: "Texte de Vigyl : trace, constat ou notification"))
            #if DEBUG
            // En développement, une chaîne cassée par un banc est réparée au démarrage, et le log le dit.
            // En Release cette branche n'existe pas : la cassure reste un fait daté.
            if !intégritéInitiale.intacte {
                let cassure = intégritéInitiale.premièreCassée.map { String(localized: "\($0.fichier) ligne \($0.numéroLigne)", comment: "Où la chaîne du journal casse") } ?? "?"
                intégritéInitiale = try await journal.rechaîne()
                trace("journal", String(localized: "RECHAÎNAGE (Debug) : cassure à \(cassure), résultat \(intégritéInitiale.intacte ? String(localized: "intacte", comment: "Mot d'une trace") : String(localized: "CASSÉE", comment: "Mot d'une trace")), \(intégritéInitiale.lignes) lignes", comment: "Texte de Vigyl : trace, constat ou notification"))
            }
            #endif
            intégrité = intégritéInitiale
            Task { await interrogeLeSecondTémoin() }
            try await journal.ajoute(Constat(
                capteur: .vigyl, sujet: .vigyl,
                trace: String(localized: "Démarrage. Chaîne : \(intégritéInitiale.lignes) lignes, \(intégritéInitiale.intacte ? String(localized: "intacte", comment: "Mot d'une trace") : String(localized: "CASSÉE", comment: "Mot d'une trace"))", comment: "Texte de Vigyl : trace, constat ou notification"),
                intention: MesureIntention.maintenant(), niveau: intégritéInitiale.intacte ? .journal : .interruption))
            await rafraîchitRelevés()
        } catch {
            // Le verrou est pris et les capteurs tournent : seule la VÉRIFICATION a échoué. Vigyl
            // continue d'écrire, et le dit, au lieu de s'arrêter sur un contrôle d'intégrité.
            dernièreErreur = String(localized: "Journal : \(String(describing: error))", comment: "Texte de Vigyl : trace, constat ou notification")
            trace("journal", String(localized: "ÉCHEC de vérification de la chaîne, l'écriture continue : \(String(describing: error))", comment: "Texte de Vigyl : trace, constat ou notification"))
        }
        while !Task.isCancelled {
            SurveillantPrincipal.partagé.marque(String(localized: "battement", comment: "Étiquette d\'une pause de l\'acteur principal"))
            await bat()
            try? await Task.sleep(for: .seconds(Self.cadenceBattement))   // sommeil : le seul try? admis ici, une annulation n'est pas un défaut
        }
    }

    @ObservationIgnored private var battementsPourLeFiltre = 0
    private func bat() async {
        let maintenant = horloge.maintenant()
        do {
            try await journal.ajoute(Constat(capteur: .vigyl, sujet: .vigyl, trace: "battement", intention: .inconnue, niveau: .journal))
            // Deuxième témoin : le journal unifié, que le système écrit et qu'un attaquant
            // sans la racine ne peut pas éditer rétroactivement (mécanisme 2, conditionné par M6).
            journalUnifié.notice("\(SecondTémoin.message(maintenant, self.dossierJournal), privacy: .public)")
            dernierBattement = maintenant
            dernièreErreur = nil
            await relitLesNotifications()
            // Un battement sur 6, soit chaque minute.
            battementsPourLeFiltre += 1
            if battementsPourLeFiltre % 6 == 0 { await vérifieQueLeFiltreTourne() }
        } catch {
            dernièreErreur = String(localized: "Battement : \(String(describing: error))", comment: "Texte de Vigyl : trace, constat ou notification")
            trace("battement", String(localized: "ÉCHEC : \(String(describing: error))", comment: "Texte de Vigyl : trace, constat ou notification"))
        }
    }

    // MARK: Ce que Vigyl coûte

    var rubriqueAffichée = "" {
        didSet { if !rubriqueAffichée.isEmpty { rubriquesDeLaMinute.insert(rubriqueAffichée) } }
    }
    /// Toutes les rubriques ouvertes pendant la minute mesurée, pas seulement la dernière : une minute
    /// passée sur Programmes puis close sur l'Accueil ne doit pas être imputée à l'Accueil.
    @ObservationIgnored private var rubriquesDeLaMinute: Set<String> = []
    var ongletProcessus = "" {
        didSet { if !ongletProcessus.isEmpty { ongletsDeLaMinute.insert(ongletProcessus) } }
    }
    @ObservationIgnored private var ongletsDeLaMinute: Set<String> = []
    /// Combien de fois le corps de la vue Processus a été évalué pendant la minute, et le temps passé
    /// à trier ses tableaux. Un compte de quelques dizaines est normal (une lecture toutes les 2 à
    /// 5 s) ; des milliers diraient qu'un état se réécrit en boucle. Mesure, pas correction.
    @ObservationIgnored private var redessinsProcessus = 0
    @ObservationIgnored private var µsTriProcessus = 0
    func compteRedessinProcessus() { redessinsProcessus += 1; SurveillantPrincipal.partagé.marque(String(localized: "dessin Processus", comment: "Étiquette d\'une pause de l\'acteur principal")) }
    func ajouteTriProcessus(µs: Int) { µsTriProcessus += µs }
    /// Les lectures de la minute (processus, consommation, calcul de la vue), hors acteur principal
    /// pour l'essentiel : leur nombre et leur durée totale. Avec le nombre d'évaluations du corps,
    /// elles disent si le coût est dans la LECTURE ou dans le DESSIN.
    @ObservationIgnored private var lecturesProcessus = 0
    @ObservationIgnored private var msLecturesProcessus = 0
    func ajouteLectureProcessus(ms: Int) { lecturesProcessus += 1; msLecturesProcessus += ms }
    /// Les tuiles de Performance : combien de fois elles ont été calculées dans la minute, et en
    /// combien de temps. À comparer aux pauses « dessin Performance » de la même ligne.
    @ObservationIgnored private var calculsTuilesPerformance = 0
    @ObservationIgnored private var µsTuilesPerformance = 0
    func compteTuilesPerformance(µs: Int) { calculsTuilesPerformance += 1; µsTuilesPerformance += µs }
    @ObservationIgnored var étapePerformance = String(localized: "démarrage", comment: "Étape de la boucle de Performance, citée si elle s'arrête")
    @ObservationIgnored var instantDuDernierRelevé: ContinuousClock.Instant?
    @ObservationIgnored private var relevésArrêtésDitsLe: ContinuousClock.Instant?
    /// 60 secondes, six relevés manqués : au delà de la cadence de 10 s et d'un ps lent (délai
    /// de 5 s), sans attendre qu'une heure de courbe soit perdue.
    static let silencePerformance: Duration = .seconds(60)

    static let cadenceCoût: Duration = .seconds(60)

    @ObservationIgnored private var minutesDeCoût = 0
    /// 1 Go : dix fois les 116 Mo mesurés le 14 octobre après deux minutes de marche.
    static let mémoireQuiSeDit: UInt64 = 1 << 30

    /// Ce que Vigyl garde en mémoire et qui peut grossir avec le temps, compté.
    private var tablesEnMémoire: String {
        let correspondants = agrégatFlux.applications.values.reduce(0) { $0 + $1.correspondants.count }
        // Les noms passent par le catalogue : le log anglais du 13 novembre écrivait « noms d'hôte »,
        // « déjà dits », « journal de bord » au milieu de l'anglais.
        return [
            String(localized: "triplets \(tripletsVus.count)", comment: "Nom d'une table en mémoire, ligne de coût du log"),
            String(localized: "log live \(logLive.count)", comment: "Nom d'une table en mémoire, ligne de coût du log"),
            String(localized: "noms d'hôte \(nomsDHôte.count)", comment: "Nom d'une table en mémoire, ligne de coût du log"),
            String(localized: "déjà dits \(déjàDits.count)", comment: "Nom d'une table en mémoire, ligne de coût du log"),
            String(localized: "applications réseau \(agrégatFlux.applications.count)", comment: "Nom d'une table en mémoire, ligne de coût du log"),
            String(localized: "correspondants \(correspondants)", comment: "Nom d'une table en mémoire, ligne de coût du log"),
            String(localized: "journal de bord \(journalDeBord.count)", comment: "Nom d'une table en mémoire, ligne de coût du log"),
            String(localized: "derniers relevés \(derniersRelevés.count)", comment: "Nom d'une table en mémoire, ligne de coût du log"),
            String(localized: "relevés de performance \(relevésPerformance.count)", comment: "Nom d'une table en mémoire, ligne de coût du log"),
            String(localized: "flux du relevé \(fluxDuRelevé.count)", comment: "Nom d'une table en mémoire, ligne de coût du log"),
            String(localized: "noms du relevé \(nomsDuRelevé.count)", comment: "Nom d'une table en mémoire, ligne de coût du log"),
            String(localized: "sondes \(sondeRelevé.count)", comment: "Nom d'une table en mémoire, ligne de coût du log"),
            String(localized: "résolutions muettes \(résolutionsMuettesDepuisLeLancement.count)", comment: "Nom d'une table en mémoire, ligne de coût du log"),
            String(localized: "paquets scellés \(paquetsScellés.count)", comment: "Nom d'une table en mémoire, ligne de coût du log"),
            String(localized: "accès apparus \(accèsApparus.count)", comment: "Nom d'une table en mémoire, ligne de coût du log"),
        ].joined(separator: ", ")
    }

    private func mesureSonPropreCoût() async {
        let moi = getpid()
        var avant: ÉchantillonConso?
        while !Task.isCancelled {
            let é = Consommation.passeDirecte([moi], avant: avant)
            if avant != nil, let c = é.valeurs[moi], let cpu = c.cpu {
                let mémoire = c.mémoire.map { Octets.mémoire(Int(clamping: $0)) } ?? "?"
                let pourcent = cpu.formatted(.number.precision(.fractionLength(1)).locale(Langue.locale))
                let ouvertes = rubriquesDeLaMinute.union([rubriqueAffichée]).filter { !$0.isEmpty }.sorted().joined(separator: ", ")
                let rubriques = ouvertes.isEmpty ? String(localized: "aucune, fenêtre fermée", comment: "Ligne de coût : aucune rubrique affichée") : ouvertes
                let onglets = ongletsDeLaMinute.union([ongletProcessus]).filter { !$0.isEmpty }.sorted().joined(separator: ", ")
                let détailProcessus = onglets.isEmpty && redessinsProcessus == 0 ? ""
                    : String(localized: " ; Processus : onglets \(onglets), corps évalué \(redessinsProcessus) fois, tri des tableaux \(µsTriProcessus / 1000) ms", comment: "Ligne de coût, détail de la rubrique Processus")
                      + String(localized: ", \(lecturesProcessus) lectures en \(msLecturesProcessus) ms au total", comment: "Ligne de coût, lectures de la rubrique Processus")
                // Les pauses de l'acteur principal, voir `SurveillantPrincipal`. Dites seulement
                // quand il y en a : une ligne sur 1 440 par jour n'a pas à porter un zéro.
                let minute = SurveillantPrincipal.partagé.videLaMinute()
                let détailPauses = minute.nombre == 0 ? "" : {
                    let pire = minute.pire.map { p in
                        String(localized: ", la plus longue \(Int((p.durée * 1000).rounded())) ms dont \(Int((p.calcul * 1000).rounded())) ms de calcul", comment: "Ligne de coût, pire pause")
                        + String(localized: " pendant : \(p.jalons.isEmpty ? String(localized: "rien de marqué, sans doute le dessin", comment: "Pause sans étiquette") : p.récit)", comment: "Ligne de coût, ce qui tournait pendant la pire pause")
                    } ?? ""
                    return String(localized: " ; acteur principal bloqué plus de 33 ms : \(minute.nombre) fois", comment: "Ligne de coût, pauses de l'acteur principal") + pire
                }()
                let détailPerformance = calculsTuilesPerformance == 0 ? ""
                    : String(localized: " ; Performance : tuiles calculées \(calculsTuilesPerformance) fois en \((Double(µsTuilesPerformance) / 1000).formatted(.number.precision(.fractionLength(1)).locale(Langue.locale))) ms au total", comment: "Ligne de coût, détail de la rubrique Performance")
                let détailRépétitions = répétitionsTues == 0 ? ""
                    : String(localized: " ; réseau : \(répétitionsTues) noms d'hôte ou identités déjà dits dans l'heure, non répétés", comment: "Ligne de coût, lignes réseau non répétées")
                répétitionsTues = 0
                trace("vigyl", String(localized: "coût de Vigyl sur la dernière minute : \(pourcent) % CPU, \(mémoire), rubriques ouvertes : \(rubriques)", comment: "Texte de Vigyl : trace, constat ou notification") + détailProcessus + détailPerformance + détailPauses + détailRépétitions)
                // LA TAILLE DES TABLES, toutes les 10 minutes, et chaque minute au delà de 1 Go.
                // Jetsam du 19 octobre 2026 : 4,52 Go sans que le log dise ce qui grossissait.
                minutesDeCoût += 1
                if minutesDeCoût % 10 == 0 || (c.mémoire ?? 0) >= Self.mémoireQuiSeDit {
                    trace("vigyl", String(localized: "tables en mémoire : \(tablesEnMémoire)", comment: "Texte de Vigyl : trace, constat ou notification"))
                }
            }
            vérifieLesRelevésDePerformance()
            rubriquesDeLaMinute = rubriqueAffichée.isEmpty ? [] : [rubriqueAffichée]
            ongletsDeLaMinute = ongletProcessus.isEmpty ? [] : [ongletProcessus]
            redessinsProcessus = 0
            µsTriProcessus = 0
            calculsTuilesPerformance = 0
            µsTuilesPerformance = 0
            lecturesProcessus = 0
            msLecturesProcessus = 0
            avant = é
            do { try await Task.sleep(for: Self.cadenceCoût) } catch { return }
        }
    }

    /// Dit quand la boucle de Performance se tait, une fois au début du silence, et quand elle
    /// reprend, avec la durée du trou. Rien tant qu'elle tourne.
    private func vérifieLesRelevésDePerformance() {
        guard let dernier = instantDuDernierRelevé else { return }
        let silence = dernier.duration(to: .now)
        if silence >= Self.silencePerformance {
            guard relevésArrêtésDitsLe == nil else { return }
            relevésArrêtésDitsLe = .now
            trace("performance", String(localized: "ÉCHEC : plus aucun relevé depuis \(Int(silence.components.seconds)) s, la boucle attend à l'étape « \(étapePerformance) »", comment: "Texte de Vigyl : trace, constat ou notification"))
        } else if let dit = relevésArrêtésDitsLe {
            relevésArrêtésDitsLe = nil
            trace("performance", String(localized: "les relevés ont repris après environ \(Int(dit.duration(to: .now).components.seconds) / 60 + 1) min de silence", comment: "Texte de Vigyl : trace, constat ou notification"))
        }
    }

    private func boucleDePosture() async {
        // Les derniers verdicts journalisés, relus du disque : un lancement n'écrit que ce qui a changé.
        // Illisible : on repart de rien et on le dit, les neuf lignes s'écrivent une fois.
        if FileManager.default.fileExists(atPath: fichierVerdicts.path) {
            do {
                let texte = try JSONDecoder().decode([String: String].self, from: Data(contentsOf: fichierVerdicts))
                derniersVerdicts = texte.compactMapValues { VerdictContrôle(texteSérialisé: $0) }
            } catch {
                trace("posture", String(localized: "verdicts précédents illisibles, tout sera réécrit une fois : \(String(describing: error))", comment: "Texte de Vigyl : trace, constat ou notification"))
            }
        }
        while !Task.isCancelled {
            SurveillantPrincipal.partagé.marque(String(localized: "défenses", comment: "Étiquette d\'une pause de l\'acteur principal"))
            await passePosture()
            try? await Task.sleep(for: .seconds(Self.cadencePosture))
        }
    }

    /// Part de veille qui se dit dans une ligne de durée. 500 ms : en dessous, une mise en veille
    /// n'a pas pu avoir lieu (macOS met plusieurs secondes à s'endormir), c'est du bruit d'horloge.
    static let veilleDite = 500
    /// Passage de défenses qui se dit lent, Mac éveillé. Voir `passePosture`.
    static let passageLentMs = 5_000

    /// Un passage du capteur 3. Écrit au journal la première fois, puis seulement ce qui change.
    func passePosture() async {
        let chrono = Chrono()
        let résultats = await capteurPosture.mesure()
        contrôles = résultats
        let (durée, veille) = chrono.écoulé()
        trace("posture", String(localized: "passage en \(durée) ms, \(résultats.count) contrôles, \(contrôlesÀRegarder.count) à regarder, \(contrôlesAveugles.count) aveugles", comment: "Texte de Vigyl : trace, constat ou notification")
              + (veille >= Self.veilleDite ? String(localized: ", dont \(veille) ms Mac en veille", comment: "Texte de Vigyl : trace, constat ou notification") : ""))
        // Éveillé au delà de 5 s, on nomme le contrôle le plus lent. 5 s : les neuf commandes
        // tournent en parallèle et le passage ordinaire tient en quelques centaines de ms, donc
        // dix fois plus est un fait, et un fait qui doit dire QUI a pris ce temps.
        if durée - veille >= Self.passageLentMs, let lent = résultats.max(by: { $0.duréeÉveilléeMs < $1.duréeÉveilléeMs }) {
            trace("posture", String(localized: "passage LENT, Mac éveillé : \(durée - veille) ms, le plus long est \(lent.id) (\(lent.commande)) en \(lent.duréeÉveilléeMs) ms", comment: "Texte de Vigyl : trace, constat ou notification"))
        }
        for c in résultats where derniersVerdicts[c.id] != c.verdict {
            trace("posture", String(localized: "\(c.id) : \(c.verdict.texte)", comment: "Texte de Vigyl : trace, constat ou notification"))
        }
        let intention = MesureIntention.maintenant()
        let changés = résultats.filter { derniersVerdicts[$0.id] != $0.verdict }
        do {
            for c in changés {
                let niveau: Niveau = switch c.verdict {
                case .bon, .cléAbsente: .journal
                case .àRegarder, .aveugle: .indicateur
                }
                try await journal.ajoute(Constat(capteur: .posture, sujet: .contrôle(nom: c.id),
                                                     trace: String(localized: "\(c.nom) : \(c.verdict.texte)", comment: "Texte de Vigyl : trace, constat ou notification"), intention: intention, niveau: niveau))
            }
            for c in résultats { derniersVerdicts[c.id] = c.verdict }
            if !changés.isEmpty {
                let e = JSONEncoder(); e.outputFormatting = [.prettyPrinted, .sortedKeys]
                try Coffre.remplacer(try e.encode(derniersVerdicts.mapValues { $0.texteSérialisé }), à: fichierVerdicts)
            }
            états[.posture] = .actif(dernierPassage: horloge.maintenant())
            await rafraîchitRelevés()
        } catch {
            dernièreErreur = String(localized: "Posture : \(String(describing: error))", comment: "Texte de Vigyl : trace, constat ou notification")
            trace("posture", String(localized: "ÉCHEC d'écriture au journal : \(String(describing: error))", comment: "Texte de Vigyl : trace, constat ou notification"))
            états[.posture] = .aveugle(raison: .erreur(String(describing: error)))
        }
    }

    func vérifieLaChaîne() async {
        do {
            intégrité = try await journal.vérifie()
            await interrogeLeSecondTémoin()
            trace("journal", String(localized: "vérification : \(intégrité?.intacte == true ? String(localized: "intacte", comment: "Mot d'une trace") : String(localized: "CASSÉE", comment: "Mot d'une trace")), \(intégrité?.lignes ?? 0) lignes", comment: "Texte de Vigyl : trace, constat ou notification"))
        } catch {
            dernièreErreur = String(localized: "Vérification : \(String(describing: error))", comment: "Texte de Vigyl : trace, constat ou notification")
            trace("journal", String(localized: "ÉCHEC de vérification : \(String(describing: error))", comment: "Texte de Vigyl : trace, constat ou notification"))
        }
    }

    /// Voir `SecondTémoin`. Au lancement, puis à chaque « Vérifier la chaîne ». Un désaccord s'écrit au journal en niveau 2 : il se
    /// voit et ne sonne pas, tant que ce contrôle n'a pas prouvé son silence sur des semaines (la règle de D68).
    private func interrogeLeSecondTémoin() async {
        let dossier = dossierJournal, maintenant = horloge.maintenant(), début = ContinuousClock.now
        let t = await Task.detached(priority: .utility) { SecondTémoin.relis(dossier, maintenant: maintenant) }.value
        // Moins d'une minute de battements ne confirme rien : c'est le cas au premier lancement de cette version, et après des
        // jours Vigyl fermé. On redemande une fois, dix minutes plus tard.
        secondTémoin = t.flatMap { $0.relus >= SecondTémoin.relusMinimum || !$0.confirme ? $0 : nil }
        if secondTémoin == nil, !secondTémoinRedemandé {
            secondTémoinRedemandé = true
            Task { do { try await Task.sleep(for: .seconds(600)) } catch { return }; await interrogeLeSecondTémoin() }
        }
        let ms = Self.ms(ContinuousClock.now - début)
        guard let t, t.relus > 0 else {
            trace("journal", String(localized: "second témoin : aucun battement relu dans le journal de macOS, en \(ms) ms", comment: "Texte de Vigyl : trace, constat ou notification"))
            return
        }
        let texte = String(localized: "second témoin : \(t.relus) battements relus dans le journal de macOS, \(t.absents) absents de celui de Vigyl", comment: "Texte de Vigyl : trace, constat ou notification")
        trace("journal", texte + String(localized: ", en \(ms) ms", comment: "Durée, collée à une trace"))
        guard !t.confirme else { return }
        do {
            _ = try await journal.ajoute(Constat(capteur: .vigyl, sujet: .vigyl, trace: texte, intention: .inconnue, niveau: .indicateur))
            await rafraîchitRelevés()
        } catch { trace("journal", String(localized: "ÉCHEC d'écriture au journal : \(String(describing: error))", comment: "Texte de Vigyl : trace, constat ou notification")) }
    }

    // MARK: Log de débogage

    /// Une ligne de log : horodatée, ajoutée à Live, écrite sur le disque, doublée dans le journal unifié.
    /// Relit le coffre : signatures des applications de portefeuille, accès aux navigateurs.
    /// Appelé à l'ouverture de la rubrique Crypto. Le journal ne reçoit que des noms et des
    /// équipes, jamais un contenu.
    /// Les paquets de /Applications et ~/Applications, premier niveau, lus par leur Info.plist.
    nonisolated static func applicationsDesDossiers() -> [ApplicationVue] {
        var r: [ApplicationVue] = []
        for racine in ["/Applications", NSHomeDirectory() + "/Applications"] {
            for n in (try? FileManager.default.contentsOfDirectory(atPath: racine)) ?? [] where n.hasSuffix(".app") {
                let chemin = racine + "/" + n
                guard let info = Bundle(path: chemin)?.infoDictionary, let id = info["CFBundleIdentifier"] as? String else { continue }
                let nom = (info["CFBundleDisplayName"] as? String) ?? (info["CFBundleName"] as? String) ?? (n as NSString).deletingPathExtension
                r.append(ApplicationVue(chemin: chemin, identifiant: id, nom: nom,
                                        version: (info["CFBundleShortVersionString"] as? String) ?? "?"))
            }
        }
        return r
    }

    var extensionsReconnues: [String: String] {
        var r: [String: String] = [:]
        for famille in ["chromium", "firefox"] {
            let préfixe = "extension.\(famille)."
            for c in reconnusParEmm where c.hasPrefix(préfixe) {
                let reste = c.dropFirst(préfixe.count)
                guard let barre = reste.lastIndex(of: "|") else { continue }
                r["\(famille).\(reste[..<barre])"] = String(reste[reste.index(after: barre)...])
            }
        }
        return r
    }

    func reconnaîtExtension(_ e: ExtensionDePortefeuille) async {
        reconnaîtSurLAccueil(e.cléDeReconnaissance, quoi: "\(e.nom), \(e.identifiant)")
        await relisLeCoffre()
    }

    func relisLeCoffre() async {
        guard réglages.gardeCrypto, !lectureDuCoffre else { return }
        lectureDuCoffre = true
        defer { lectureDuCoffre = false }
        // LA LISTE DU CAPTEUR 8 PLUS UNE LECTURE DIRECTE DE /Applications ET ~/Applications. Le
        // capteur 8 ne passe qu'au lancement : une fausse app de portefeuille déposée pendant que
        // Vigyl tourne n'y serait jamais. Lire deux dossiers et quelques dizaines d'Info.plist
        // coûte quelques millisecondes, toutes les 15 minutes.
        var apps = await capteurApplications.applications
        let connus = Set(apps.map(\.chemin))
        let directes = await Task.detached(priority: .utility) { Self.applicationsDesDossiers() }.value
        apps += directes.filter { !connus.contains($0.chemin) }
        let état = await gardeCrypto.relis(applications: apps, maintenant: horloge.maintenant(), reconnues: extensionsReconnues)
        // Éteinte pendant la lecture : ce qui vient d'être lu ne sert plus.
        guard réglages.gardeCrypto else { return }
        coffre = état
        let refusés = état.navigateurs.filter { if case .refusé = $0.lecture { true } else { false } }.map(\.navigateur)
        trace("crypto", String(localized: "coffre relu en \(état.duréeMs) ms : \(état.apps.count) applications de portefeuille, \(état.apps.filter(\.alerte).count) à regarder ; navigateurs refusés par macOS : \(refusés.isEmpty ? String(localized: "aucun") : refusés.joined(separator: ", "))", comment: "Texte de Vigyl : trace, constat ou notification"))
        for a in état.apps where a.alerte {
            trace("crypto", String(localized: "À REGARDER : \(a.nom) (\(a.chemin)), \(a.résumé)", comment: "Texte de Vigyl : trace, constat ou notification"))
            bloqueParD106(a)
            guard !alertesCryptoNotifiées.contains(a.cléDAlerte), !alertesVues.contains(a.cléDAlerte) else { continue }
            alertesCryptoNotifiées.insert(a.cléDAlerte)
            notifie(.crypto, titre: String(localized: "\(a.nom) n'a plus la signature attendue", comment: "Notification de la section Crypto"),
                    corps: blocagesD106[a.cléDAlerte]?.filtreActif == true
                        ? String(localized: "Vigyl a coupé son réseau. Ne l'ouvre pas et ne tape aucune phrase de récupération. Ouvre la rubrique Garde crypto de Vigyl.", comment: "Notification de la section Crypto")
                        : String(localized: "Ne l'ouvre pas et ne tape aucune phrase de récupération. Ouvre la rubrique Garde crypto de Vigyl.", comment: "Notification de la section Crypto"))
            if réglages.niveau(de: .crypto) == .avecSon {
                if let alarme = NSSound(named: NSSound.Name("Sosumi")) { alarme.play() }
                else { trace("crypto", String(localized: "son d'alarme Sosumi introuvable, seule la notification a sonné", comment: "Texte de Vigyl : trace, constat ou notification")) }
            }
        }
        // LES EXTENSIONS DE PORTEFEUILLE DES NAVIGATEURS (13 novembre 2026). Chaque verdict au log,
        // pour mesurer ce que Vigyl lit vraiment une fois l'accès complet au disque donné.
        for e in état.navigateurs.flatMap(\.extensions) {
            // Les mots du verdict passent par le catalogue : le log anglais disait « empreinte oui ».
            let statut = e.verdict.alarme ? String(localized: "À REGARDER", comment: "Log, verdict d'extension")
                : e.verdict == .nonVérifiée ? String(localized: "À VÉRIFIER", comment: "Log, verdict d'extension")
                : String(localized: "ok", comment: "Log, verdict d'extension")
            // Firefox n'a ni emplacement ni empreinte de boutique : sa preuve est la signature de Mozilla.
            let ligne = e.navigateur == "Firefox"
                ? String(localized: "extension \(e.nom) \(e.version) dans Firefox (\(e.profil)) : \(e.identifiant), signedState \(e.signatureFirefox.map(String.init) ?? "?"), source \(e.sourceFirefox ?? "?"), \(statut)", comment: "Texte de Vigyl : trace, constat ou notification")
                : String(localized: "extension \(e.nom) \(e.version) dans \(e.navigateur) (\(e.profil)) : \(e.identifiant), emplacement \(e.emplacement.map(String.init) ?? "?"), empreinte de la boutique \(e.empreinte ? String(localized: "présente", comment: "Log, empreinte d'extension") : String(localized: "absente", comment: "Log, empreinte d'extension")), \(statut)", comment: "Texte de Vigyl : trace, constat ou notification")
            if extensionsTracées[e.id] != ligne {
                extensionsTracées[e.id] = ligne
                trace("crypto", ligne)
            }
            guard e.verdict.alarme, !alertesCryptoNotifiées.contains(e.cléDAlerte), !alertesVues.contains(e.cléDAlerte) else { continue }
            alertesCryptoNotifiées.insert(e.cléDAlerte)
            notifie(.crypto, titre: String(localized: "\(e.nom) n'est pas l'extension officielle", comment: "Notification de la section Crypto"),
                    corps: String(localized: "Dans \(e.navigateur). Ne tape aucune phrase de récupération dedans. Ouvre la rubrique Garde crypto de Vigyl.", comment: "Notification de la section Crypto"))
            if réglages.niveau(de: .crypto) == .avecSon, let alarme = NSSound(named: NSSound.Name("Sosumi")) { alarme.play() }
        }
        for e in état.échecs { trace("crypto", e) }
    }

    func trace(_ source: String, _ message: String) {
        // Le nom de la catégorie est un nom de code, « narc », « shield ». Il est traduit ICI,
        // une fois, par une recherche dans le catalogue, et les entrées sont posées à la main
        // dans Localizable.xcstrings (Xcode ne peut pas extraire une clé qui est une variable).
        let catégorie = Bundle.main.localizedString(forKey: source, value: source, table: nil)
        let message = message.contains(where: \.isNewline)
            ? message.split(whereSeparator: \.isNewline)
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
                .joined(separator: " | ")
            : message
        let ligne = "\(JournalDébogage.horodatage(horloge.maintenant()))  [\(catégorie)] \(message)"
        logLive.append(LigneLive(id: prochaineLigneLive, texte: ligne))
        prochaineLigneLive += 1
        if logLive.count > Self.lignesLiveMaximum + 10_000 { logLive.removeFirst(logLive.count - Self.lignesLiveMaximum) }
        journalDébogageUnifié.debug("[\(source, privacy: .public)] \(message, privacy: .public)")
        let débogage = self.débogage
        Task.detached {
            do { try await débogage.écris(ligne) }
            catch { await MainActor.run { self.dernièreErreur = String(localized: "Log : \(String(describing: error))", comment: "Texte de Vigyl : trace, constat ou notification") } }
        }
    }

    /// Efface Live seulement. Le disque garde tout : c'est ce qui permet de ne pas redonner
    /// deux fois la même chose sans rien perdre.
    func effaceLogLive() {
        logLive.removeAll()
    }

    /// Nombre de relevés gardés en mémoire pour l'historique. 500 : deux jours de battements,
    /// au delà on lit le disque.
    static let relevésEnMémoire = 500

    /// Au plus une relecture par seconde, pour ce qui arrive en rafale. Une relecture par fichier occupait 23 échantillons sur 24.
    private func rafraîchitBientôt() {
        guard !relectureDemandée else { return }
        relectureDemandée = true
        Task { @MainActor in
            do { try await Task.sleep(for: .seconds(1)) } catch {}
            self.relectureDemandée = false
            await self.rafraîchitRelevés()
        }
    }
    private var relectureDemandée = false

    func rafraîchitRelevés() async {
        do { derniersRelevés = try await journal.derniers(Self.relevésEnMémoire) }
        catch { dernièreErreur = String(localized: "Lecture : \(String(describing: error))", comment: "Texte de Vigyl : trace, constat ou notification") }
        // Le journal de bord ne se relit pas en entier à chaque constat : il reçoit les faits plus
        // récents que son premier, pris dans la lecture qu'on vient de faire.
        guard journalDeBordChargé else { return }
        let connus = Set(journalDeBord.prefix(200).map(\.id))
        let depuis = journalDeBord.first?.date ?? .distantPast
        let nouveaux = derniersRelevés.filter { $0.trace != "battement" && $0.date >= depuis && !connus.contains($0.id) }
        if !nouveaux.isEmpty {
            journalDeBord.insert(contentsOf: nouveaux, at: 0)
            for r in nouveaux.reversed() { indexDuJournalDeBord[Self.cléDIndex(r.capteur, r.sujet)] = r.id }
        }
    }

    // MARK: Le journal de bord

    private(set) var journalDeBord: [Relevé] = []
    private(set) var journalDeBordChargé = false
    /// Le fait qu'une carte de l'accueil demande d'ouvrir dans le journal de bord.
    var relevéÀMontrer: Relevé.ID?
    /// La vérification antivirus à ouvrir, posée par le clic sur sa notification.
    var vérificationÀMontrer: UUID?
    @ObservationIgnored private var indexDuJournalDeBord: [String: Relevé.ID] = [:]

    private static func cléDIndex(_ capteur: CapteurID, _ sujet: Sujet) -> String { "\(capteur.rawValue)|\(sujet.clé)" }

    /// Le fait le plus récent de ce capteur et de ce sujet, s'il est dans les 30 jours chargés.
    func dernierFait(_ capteur: CapteurID, _ sujet: Sujet) -> Relevé.ID? {
        indexDuJournalDeBord[Self.cléDIndex(capteur, sujet)]
    }
    static let joursDuJournalDeBord = 30
    /// 5 000 faits au plus : environ 220 par jour mesurés sans battements le 7 octobre 2026
    /// (95 745 lignes en 22 fichiers, dont 8 640 battements par jour pleins), soit plus de
    /// trois semaines même un jour chargé. La lecture dit son coût dans le log.
    static let faitsDuJournalDeBord = 5_000

    func chargeLeJournalDeBord() async {
        let dossier = dossierJournal
        let chrono = ContinuousClock.now
        let jours = Self.joursDuJournalDeBord, maximum = Self.faitsDuJournalDeBord
        do {
            let faits = try await Task.detached(priority: .utility) {
                try Journal.faits(dans: dossier, jours: jours, maximum: maximum)
            }.value
            journalDeBord = faits
            // Du plus ancien au plus récent : le dernier écrit gagne.
            var index: [String: Relevé.ID] = [:]
            for r in faits.reversed() { index[Self.cléDIndex(r.capteur, r.sujet)] = r.id }
            indexDuJournalDeBord = index
            journalDeBordChargé = true
            trace("journal", String(localized: "journal de bord : \(faits.count) faits lus sur \(Self.joursDuJournalDeBord) jours au plus, en \(Self.ms(chrono.duration(to: .now))) ms, hors de l'acteur principal", comment: "Texte de Vigyl : trace, constat ou notification"))
        } catch {
            dernièreErreur = String(localized: "Journal de bord : \(String(describing: error))", comment: "Texte de Vigyl : trace, constat ou notification")
            trace("journal", String(localized: "ÉCHEC de lecture du journal de bord : \(String(describing: error))", comment: "Texte de Vigyl : trace, constat ou notification"))
        }
    }

    // MARK: Le dossier d'incident

    /// Vrai pendant que la scène est gelée : l'interface grise le bouton, un geste ne peut pas partir deux fois.
    private(set) var incidentEnCours = false
    /// Le dernier dossier écrit, pour que l'interface propose de le rouvrir.
    private(set) var dernierIncident: RésultatIncident?

    var dossierIncidents: URL {
        dossierJournal.deletingLastPathComponent().appendingPathComponent("Incidents", isDirectory: true)
    }

    /// Le geste du jour du doute. L'ordre n'est pas décoratif : d'abord ce qui disparaît le plus vite.
    /// L'arbre des processus se lit en 1 ms (M9) et un processus meurt en une seconde, il passe donc
    /// avant l'instantané du disque, qui coûte 388 ms mais fige des fichiers qui, eux, ne s'envolent pas.
    func déclencheIncident() async {
        guard !incidentEnCours else { return }
        incidentEnCours = true
        defer { incidentEnCours = false }
        let début = horloge.maintenant()
        var avertissements: [String] = []
        trace("incident", String(localized: "geste de gel demandé", comment: "Texte de Vigyl : trace, constat ou notification"))

        // 1. Le plus volatil d'abord : l'arbre des processus, arguments compris.
        //    Les deux durées sont tracées séparément : M9 a mesuré la structure seule à 1 ms, et la
        //    rubrique Processus a besoin des arguments, dont le coût n'a jamais été mesuré. Un gel
        //    donne les deux chiffres gratuitement, autant les prendre ici plutôt que d'écrire un banc.
        let mesure = await Task.detached(priority: .userInitiated) { () -> (structure: [ProcessusVu], msStructure: Int, complet: [ProcessusVu], msComplet: Int) in
            let t0 = Date()
            let sansArgs = Processus.tous(avecArguments: false)
            let t1 = Date()
            let avecArgs = Processus.tous(avecArguments: true)
            let t2 = Date()
            return (sansArgs, Int(t1.timeIntervalSince(t0) * 1000), avecArgs, Int(t2.timeIntervalSince(t1) * 1000))
        }.value
        let processus = mesure.complet
        let lisibles = processus.filter { $0.arguments != nil }.count
        trace("incident", String(localized: "COÛT arbre : \(mesure.structure.count) processus sans arguments en \(mesure.msStructure) ms, \(mesure.complet.count) AVEC arguments en \(mesure.msComplet) ms, arguments lisibles pour \(lisibles)", comment: "Texte de Vigyl : trace, constat ou notification"))

        // 2. Le disque. tmutil localsnapshot : mesuré à 388 ms, sans privilège et sans boîte (M9).
        var instantané: String?
        do {
            let r = try await Commande.lance("/usr/bin/tmutil", ["localsnapshot"])
            if r.code == 0 {
                // tmutil met une note d'avertissement AVANT la ligne utile. On garde la dernière ligne
                // non vide : le résumé est en markdown, une puce sur deux lignes n'est plus une puce.
                instantané = r.sortieNettoyée.split(separator: "\n").last.map(String.init) ?? r.sortieNettoyée
            } else {
                avertissements.append(String(localized: "Instantané APFS refusé (code \(r.code)) : \(r.sortieNettoyée)", comment: "Texte de Vigyl : trace, constat ou notification"))
            }
        } catch {
            avertissements.append(String(localized: "Instantané APFS impossible : \(String(describing: error))", comment: "Texte de Vigyl : trace, constat ou notification"))
        }
        trace("incident", String(localized: "instantané : \(instantané ?? String(localized: "ÉCHEC", comment: "Mot d'une trace"))", comment: "Texte de Vigyl : trace, constat ou notification"))

        // 3. Le scellement : un relevé de niveau 3 marque la coupure dans la chaîne. Tout ce qui suit
        //    cette ligne dans le journal est postérieur au gel, et la chaîne le prouve.
        do {
            let relevé = try await journal.ajoute(Constat(capteur: .vigyl, sujet: .vigyl,
                trace: String(localized: "Gel de la scène demandé par toi. \(processus.count) processus capturés. Instantané : \(instantané ?? String(localized: "échec", comment: "Mot d'une trace")).", comment: "Texte de Vigyl : trace, constat ou notification"),
                intention: MesureIntention.maintenant(), niveau: .interruption))
            trace("incident", String(localized: "journal scellé, relevé \(String(describing: relevé.id))", comment: "Texte de Vigyl : trace, constat ou notification"))
        } catch {
            avertissements.append(String(localized: "Scellement du journal impossible : \(String(describing: error))", comment: "Texte de Vigyl : trace, constat ou notification"))
        }
        await vérifieLaChaîne()
        await rafraîchitRelevés()

        // 4. Les inventaires, tels qu'ils sont à cet instant. On ne relance aucun scan : un scan
        //    prendrait des secondes et écrirait par dessus ce qu'on veut justement figer.
        let surfaceVue = await surface.inventaire.values.sorted { $0.chemin < $1.chemin }
        // L'inventaire des arrivées ne signe pas, il serait interminable. On paye les signatures ici,
        // une fois, et seulement pour ce qui peut s'exécuter : un dossier sans signature ne sert à rien.
        let signées = await capteurArrivées.signeCeQuiPeutSExécuter()
        if signées > 0 { trace("incident", String(localized: "\(signées) signatures lues avant l'écriture", comment: "Accordé au pluriel par le catalogue")) }
        let arrivéesVues = await capteurArrivées.connues.values.sorted { $0.dateFichier > $1.dateFichier }

        do {
            let résultat = try DossierIncident.écris(dans: dossierIncidents,
                                                     maintenant: début,
                                                     instantané: instantané,
                                                     avertissementsAmont: avertissements,
                                                     processus: processus,
                                                     arrivées: arrivéesVues,
                                                     persistance: élémentsShield,
                                                     surface: surfaceVue,
                                                     contrôles: contrôles,
                                                     intégrité: intégrité,
                                                     relevés: derniersRelevés,
                                                     accessibilité: accessibilitéDétenue)
            dernierIncident = résultat
            trace("incident", String(localized: "dossier écrit dans \(résultat.dossier.path) en \(Int(résultat.durée * 1000)) ms, ", comment: "Texte de Vigyl : trace, constat ou notification") + String(localized: "\(résultat.avertissements.count) avertissements", comment: "Accordé au pluriel par le catalogue"))
            NSWorkspace.shared.activateFileViewerSelecting([résultat.dossier])
        } catch {
            dernièreErreur = String(localized: "Dossier d'incident : \(String(describing: error))", comment: "Texte de Vigyl : trace, constat ou notification")
            trace("incident", String(localized: "ÉCHEC d'écriture du dossier : \(String(describing: error))", comment: "Texte de Vigyl : trace, constat ou notification"))
        }
    }

    // MARK: Ce que la console résume

    var contrôlesÀRegarder: [Contrôle] {
        contrôles.filter { if case .àRegarder = $0.verdict { true } else { false } }
    }

    var contrôlesAveugles: [Contrôle] {
        contrôles.filter { if case .aveugle = $0.verdict { true } else { false } }
    }

    var capteursAveugles: Int {
        états.values.filter { if case .aveugle = $0 { true } else { false } }.count
    }

    /// Le battement est il récent ? Tenu depuis l'horloge injectée, pas depuis un minuteur d'interface.
    var battementRécent: Bool {
        guard let d = dernierBattement else { return false }
        return horloge.maintenant().timeIntervalSince(d) < Self.silenceAveugle
    }
}

// MARK: Performance, l'enregistreur

extension Vigie {
    /// Relève les signaux toutes les 10 secondes, les garde une heure en mémoire et 7 jours sur le
    /// disque. Aucun seuil, aucune notification : voir l'en tête de Performance.swift.
    func enregistreLaPerformance() async {
        chargeLesMomentsMarqués()
        nettoieLesVieuxRelevés()
        // Refait chaque jour : Vigyl reste allumée des semaines, un nettoyage au seul lancement
        // laissait les relevés s'empiler.
        var prochainNettoyage = horloge.maintenant().addingTimeInterval(86_400)
        await relisLesRelevésRécents()
        await calculeLesPériodesDuDémarrage()
        var compteursAvant = Consommation.compteursGlobaux()
        var relevésDepuisLeCalcul = 0
        var vmAvant = SignauxPerformance.mémoire()
        var pidWS = await Task.detached { SignauxPerformance.pidWindowServer() }.value
        var wsAvant: (instant: ContinuousClock.Instant, temps: Double)?
        if let pid = pidWS, let t = await SignauxPerformance.tempsEtMémoire(pid) { wsAvant = (.now, t.temps) }
        let page = SignauxPerformance.taillePage
        var wsIllisibleDitLe: ContinuousClock.Instant?
        while !Task.isCancelled {
            étapePerformance = String(localized: "attente", comment: "Étape de la boucle de Performance, citée si elle s'arrête")
            do { try await Task.sleep(for: SignauxPerformance.cadence) } catch { return }
            SurveillantPrincipal.partagé.marque(String(localized: "relevé performance", comment: "Étiquette d\'une pause de l\'acteur principal"))
            let compteurs = Consommation.compteursGlobaux()
            let cpu: Double? = {
                guard let a = compteursAvant, let b = compteurs, let c = Consommation.charge(avant: a, après: b) else { return nil }
                return max(0, 100 - c.repos)
            }()
            compteursAvant = compteurs
            let vm = SignauxPerformance.mémoire()
            let swapouts: UInt64? = {
                guard let a = vmAvant, let b = vm else { return nil }
                return b.swapouts &- a.swapouts
            }()
            vmAvant = vm
            // WindowServer redémarre à chaque ouverture de session : un pid perdu se recherche.
            var ws: (temps: Double, mémoire: Int)?
            étapePerformance = String(localized: "ps WindowServer", comment: "Étape de la boucle de Performance, citée si elle s'arrête")
            if let pid = pidWS { ws = await SignauxPerformance.tempsEtMémoire(pid) }
            if ws == nil {
                étapePerformance = String(localized: "recherche de WindowServer", comment: "Étape de la boucle de Performance, citée si elle s'arrête")
                pidWS = await Task.detached { SignauxPerformance.pidWindowServer() }.value
                étapePerformance = String(localized: "ps WindowServer, second essai", comment: "Étape de la boucle de Performance, citée si elle s'arrête")
                if let pid = pidWS { ws = await SignauxPerformance.tempsEtMémoire(pid) }
                wsAvant = nil
                // Dit, une fois par heure au plus : un relevé sans WindowServer n'arrête pas la
                // boucle, mais une courbe vide sans raison écrite ne se diagnostique pas.
                if ws == nil, wsIllisibleDitLe.map({ $0.duration(to: .now) > .seconds(3600) }) ?? true {
                    wsIllisibleDitLe = .now
                    trace("performance", String(localized: "WindowServer illisible par ps (pid \(pidWS.map { "\($0)" } ?? "?")) : relevé écrit sans lui", comment: "Texte de Vigyl : trace, constat ou notification"))
                }
            }
            étapePerformance = String(localized: "écriture du relevé", comment: "Étape de la boucle de Performance, citée si elle s'arrête")
            let instant = ContinuousClock.now
            var wsCPU: Double?
            if let ws, let avant = wsAvant {
                let secondes = Double(avant.instant.duration(to: instant) / .milliseconds(1)) / 1000
                if secondes > 0 { wsCPU = max(0, (ws.temps - avant.temps) / secondes * 100) }
            }
            if let ws { wsAvant = (instant, ws.temps) }
            let relevé = RelevéPerformance(
                date: horloge.maintenant(),
                cpuOccupé: cpu,
                charge: SignauxPerformance.charge(),
                pression: SignauxPerformance.pression(),
                swapUtilisé: SignauxPerformance.swapUtilisé(),
                compressé: vm.map { UInt64($0.compressor_page_count) * page },
                libre: vm.map { UInt64($0.free_count) * page },
                swapouts: swapouts,
                thermique: ProcessInfo.processInfo.thermalState.rawValue,
                windowServerCPU: wsCPU,
                windowServerMémoire: ws?.mémoire)
            relevésPerformance.append(relevé)
            if relevésPerformance.count > SignauxPerformance.relevésEnMémoire {
                relevésPerformance.removeFirst(relevésPerformance.count - SignauxPerformance.relevésEnMémoire)
            }
            écrisLeRelevé(relevé)
            instantDuDernierRelevé = .now
            if horloge.maintenant() >= prochainNettoyage {
                nettoieLesVieuxRelevés()
                prochainNettoyage = horloge.maintenant().addingTimeInterval(86_400)
            }
            // 180 relevés, soit 30 minutes : la période « 2 h après » se complète tant qu'elle
            // n'est pas close, puis ne bouge plus et n'est plus relue.
            relevésDepuisLeCalcul += 1
            if relevésDepuisLeCalcul >= 180, let p = périodesDuDémarrage,
               horloge.maintenant() < p.démarrage.addingTimeInterval(SignauxPerformance.fenêtreAprèsDémarrage + 1800) {
                relevésDepuisLeCalcul = 0
                étapePerformance = String(localized: "relecture des périodes du démarrage", comment: "Étape de la boucle de Performance, citée si elle s'arrête")
                await calculeLesPériodesDuDémarrage()
            }
        }
    }

    fileprivate func calculeLesPériodesDuDémarrage() async {
        guard let démarrage = SignauxPerformance.démarrage() else {
            trace("performance", String(localized: "heure de démarrage illisible (kern.boottime) : pas de comparaison avant et après", comment: "Texte de Vigyl : trace, constat ou notification"))
            return
        }
        let dossier = dossierPerformance
        let chrono = ContinuousClock.now
        let (nombreAvant, nombreAprès, nouvelles) = await Task.detached(priority: .utility) { () -> (Int, Int, PériodesDuDémarrage) in
            let avant = SignauxPerformance.relevés(dans: dossier, de: démarrage.addingTimeInterval(-SignauxPerformance.fenêtreAvantDémarrage), à: démarrage)
            let après = SignauxPerformance.relevés(dans: dossier, de: démarrage, à: démarrage.addingTimeInterval(SignauxPerformance.fenêtreAprèsDémarrage))
            return (avant.count, après.count,
                    PériodesDuDémarrage(démarrage: démarrage, avant: RésuméDePériode.de(avant), aprèsDémarrage: RésuméDePériode.de(après)))
        }.value
        let changé = nouvelles != périodesDuDémarrage
        périodesDuDémarrage = nouvelles
        guard changé else { return }
        guard nombreAvant > 0 || nombreAprès > 0 else {
            trace("performance", String(localized: "démarrage du Mac le \(démarrage.formatted(date: .abbreviated, time: .shortened)) : aucun relevé de Vigyl autour de ce démarrage (ils se gardent 7 jours), pas de comparaison avant et après", comment: "Texte de Vigyl : trace, constat ou notification"))
            return
        }
        func ws(_ r: RésuméDePériode?) -> String {
            r.flatMap(\.windowServer).map { "\(Int($0.rounded())) %" } ?? String(localized: "sans relevé", comment: "Médiane absente dans une trace de performance")
        }
        trace("performance", String(localized: "démarrage du Mac le \(démarrage.formatted(date: .abbreviated, time: .shortened)) : \(nombreAvant) relevés dans les 24 h avant, \(nombreAprès) dans les 2 h après, lus en \(Self.ms(chrono.duration(to: .now))) ms ; WindowServer médian \(ws(nouvelles.avant)) avant, \(ws(nouvelles.aprèsDémarrage)) après", comment: "Texte de Vigyl : trace, constat ou notification"))
    }

    fileprivate func relisLesRelevésRécents() async {
        let dossier = dossierPerformance
        let maintenant = horloge.maintenant()
        let lus = await Task.detached(priority: .utility) { () -> [RelevéPerformance] in
            let décodeur = JSONDecoder(); décodeur.dateDecodingStrategy = .millisecondsSince1970
            var r: [RelevéPerformance] = []
            // La veille d'abord : une heure peut enjamber minuit.
            for jour in [maintenant.addingTimeInterval(-86_400), maintenant] {
                let fichier = dossier.appendingPathComponent("\(jour.formatted(.iso8601.year().month().day())).jsonl")
                guard let données = try? Data(contentsOf: fichier) else { continue }
                // 400 lignes : une heure fait 360 relevés, la marge couvre un démarrage lent.
                for ligne in données.split(separator: 0x0A).suffix(400) {
                    if let relevé = try? décodeur.decode(RelevéPerformance.self, from: Data(ligne)) { r.append(relevé) }
                }
            }
            let depuis = maintenant.addingTimeInterval(-3600)
            return r.filter { $0.date >= depuis && $0.date <= maintenant }.sorted { $0.date < $1.date }
        }.value
        guard !lus.isEmpty else { return }
        relevésPerformance = Array((lus + relevésPerformance).suffix(SignauxPerformance.relevésEnMémoire))
        trace("performance", String(localized: "\(lus.count) relevés de la dernière heure relus sur le disque", comment: "Trace de la rubrique Performance"))
    }

    func photographieLInstant() async -> MomentMarqué {
        let maintenant = horloge.maintenant()
        let depuis = maintenant.addingTimeInterval(-SignauxPerformance.fenêtreRapports)
        let (parCPU, parMémoire) = await SignauxPerformance.lourds()
        let rapports = await Task.detached { SignauxPerformance.rapports(depuis: depuis) }.value
        let photo = MomentMarqué(id: UUID(), date: maintenant, relevé: relevésPerformance.last,
                                 parProcesseur: parCPU, parMémoire: parMémoire, rapports: rapports)
        dernièrePhoto = photo
        return photo
    }

    /// « Mon Mac rame maintenant » : la photo de l'instant, gardée et tracée.
    func marqueUnRalentissement() async {
        guard !photoEnCours else { return }
        photoEnCours = true
        defer { photoEnCours = false }
        let maintenant = horloge.maintenant()
        let depuis = maintenant.addingTimeInterval(-SignauxPerformance.fenêtreRapports)
        let (parCPU, parMémoire) = await SignauxPerformance.lourds()
        let rapports = await Task.detached { SignauxPerformance.rapports(depuis: depuis) }.value
        let m = MomentMarqué(id: UUID(), date: maintenant, relevé: relevésPerformance.last,
                             parProcesseur: parCPU, parMémoire: parMémoire, rapports: rapports)
        momentsMarqués.insert(m, at: 0)
        dernièrePhoto = m
        // 100 moments : des semaines de clics, et le fichier reste sous 200 Ko.
        if momentsMarqués.count > 100 { momentsMarqués.removeLast(momentsMarqués.count - 100) }
        écrisLesMomentsMarqués()
        let r = m.relevé
        let ws = r?.windowServerCPU.map { "\(Int($0.rounded())) %" } ?? "?"
        let cpu = r?.cpuOccupé.map { "\(Int($0.rounded())) %" } ?? "?"
        let tête = parCPU.prefix(3).map { "\($0.nom) \(Int($0.cpu.rounded())) %" }.joined(separator: ", ")
        let lourde = parMémoire.prefix(3).map { "\($0.nom) \(Octets.mémoire($0.mémoire))" }.joined(separator: ", ")
        trace("performance", String(localized: "ralentissement signalé par toi : WindowServer \(ws), processeur \(cpu), pression mémoire \(r?.pression.map(String.init) ?? "?"), \(rapports.count) rapports de macOS en 10 min ; processeur : \(tête) ; mémoire : \(lourde)", comment: "Trace d'un ralentissement signalé"))
    }

    private var fichierMoments: URL { dossierPerformance.appendingPathComponent("moments.json") }

    private func chargeLesMomentsMarqués() {
        guard let d = try? Data(contentsOf: fichierMoments) else { return }
        let décodeur = JSONDecoder(); décodeur.dateDecodingStrategy = .millisecondsSince1970
        do { momentsMarqués = try décodeur.decode([MomentMarqué].self, from: d) }
        catch { trace("performance", String(localized: "ÉCHEC de lecture des moments marqués : \(String(describing: error))", comment: "Texte de Vigyl : trace, constat ou notification")) }
    }

    fileprivate func écrisLesMomentsMarqués() {
        let encodeur = JSONEncoder(); encodeur.dateEncodingStrategy = .millisecondsSince1970
        do {
            try FileManager.default.createDirectory(at: dossierPerformance, withIntermediateDirectories: true)
            try encodeur.encode(momentsMarqués).write(to: fichierMoments, options: .atomic)
        } catch {
            trace("performance", String(localized: "ÉCHEC d'écriture des moments marqués : \(String(describing: error))", comment: "Texte de Vigyl : trace, constat ou notification"))
        }
    }

    /// Un fichier par jour, une ligne JSON par relevé : ajouter coûte une écriture de 250 octets.
    private func écrisLeRelevé(_ r: RelevéPerformance) {
        let encodeur = JSONEncoder(); encodeur.dateEncodingStrategy = .millisecondsSince1970
        let jour = r.date.formatted(.iso8601.year().month().day())
        let fichier = dossierPerformance.appendingPathComponent("\(jour).jsonl")
        do {
            try FileManager.default.createDirectory(at: dossierPerformance, withIntermediateDirectories: true)
            var ligne = try encodeur.encode(r)
            ligne.append(0x0A)
            if let h = try? FileHandle(forWritingTo: fichier) {
                defer { try? h.close() }
                try h.seekToEnd()
                try h.write(contentsOf: ligne)
            } else {
                try ligne.write(to: fichier)
            }
        } catch where échecsDÉcritureDits.insert("performance").inserted {
            trace("performance", String(localized: "ÉCHEC d'écriture des relevés : \(String(describing: error))", comment: "Texte de Vigyl : trace, constat ou notification"))
        } catch {}
    }

    /// Les fichiers de plus de 7 jours partent : ce sont les relevés de Vigyl, dans son propre dossier.
    private func nettoieLesVieuxRelevés() {
        let limite = horloge.maintenant().addingTimeInterval(-Double(SignauxPerformance.joursConservés) * 86_400)
        guard let noms = try? FileManager.default.contentsOfDirectory(atPath: dossierPerformance.path) else { return }
        for n in noms where n.hasSuffix(".jsonl") {
            let u = dossierPerformance.appendingPathComponent(n)
            if let d = (try? FileManager.default.attributesOfItem(atPath: u.path))?[.modificationDate] as? Date, d < limite {
                try? FileManager.default.removeItem(at: u)   // un fichier expiré qui résiste sera repris au prochain lancement
            }
        }
    }
}

/// Une ligne du log Live, avec un numéro stable pour la vue.
nonisolated struct LigneLive: Identifiable, Sendable, Equatable {
    let id: Int
    let texte: String
}

/// Le rattrapage du fichier du jour, préparé hors de l'acteur principal. Voir `Vigie.rattrapageEnCours`.
nonisolated struct RattrapagePréparé: Sendable {
    var agrégat: AgrégatFlux
    var triplets: Set<Int> = []
    var fluxNouveaux = 0
    var relevésOctets = 0
    var derniers: [FluxVu] = []
    var diagnostics: [FluxVu] = []
    var pourLaSonde: [FluxVu] = []
    var lignesParApplication: [String: Int] = [:]
    var lignes = 0
    var première: Date?
    var dernière: Date?
}

// MARK: Capteur 9, accès à distance

extension Vigie {
    /// 15 secondes entre deux passes : netstat coûte 71 ms (M18), moins de 0,5 % d'un cœur.
    /// `hypothèse` : une session ouverte et refermée en moins de 15 s passe entre deux passes,
    /// utmpx ne garde que les sessions encore ouvertes.
    static let cadenceIntrusion: Duration = .seconds(15)
    /// Les comptes changent rarement et dscl coûte 92 + 19 ms (M18) : relus une passe sur 20, soit
    /// toutes les 5 minutes, et à la première.
    static let passesEntreComptes = 20

    private var fichierComptes: URL {
        dossierJournal.deletingLastPathComponent().appendingPathComponent("Intrusion/comptes.json")
    }

    fileprivate func boucleDIntrusion() async {
        // LA LIGNE DE BASE DES COMPTES, relue du disque : un compte créé pendant que Vigyl était
        // arrêté se voit au lancement suivant. Illisible : refaite sur ce passage, et dit.
        if FileManager.default.fileExists(atPath: fichierComptes.path) {
            do {
                let base = try JSONDecoder().decode(ComptesDuMac.self, from: Data(contentsOf: fichierComptes))
                ligneDeBaseComptes = base
                trace("intrusion", String(localized: "ligne de base des comptes relue du disque : \(base.personnes.keys.sorted().joined(separator: ", ")) ; administrateurs : \(base.administrateurs.joined(separator: ", "))", comment: "Texte de Vigyl : trace, constat ou notification"))
            } catch {
                trace("intrusion", String(localized: "ligne de base des comptes illisible, refaite sur ce passage : \(String(describing: error))", comment: "Texte de Vigyl : trace, constat ou notification"))
            }
        }
        while !Task.isCancelled {
            SurveillantPrincipal.partagé.marque(String(localized: "accès à distance", comment: "Étiquette d'une pause de l'acteur principal"))
            await passeIntrusion()
            do { try await Task.sleep(for: Self.cadenceIntrusion) } catch { return }
        }
    }

    /// Une passe du capteur 9. Écrit au journal ce qui apparaît, jamais ce qui ne change pas.
    func passeIntrusion() async {
        let chrono = ContinuousClock.now
        let première = passesIntrusion == 0
        // Et tant que les comptes n'ont jamais été lus : une première lecture refusée ne doit pas
        // laisser la carte sans administrateurs pendant 5 minutes.
        let lireComptes = passesIntrusion % Self.passesEntreComptes == 0 || comptesDuMac == nil
        passesIntrusion += 1
        let sessions = await Task.detached(priority: .utility) { CapteurIntrusion.sessions() }.value
        let portes: PortesÀDistance
        var comptes = comptesDuMac
        do {
            do {
                portes = try await CapteurIntrusion.portes()
            } catch Commande.Erreur.délaiDépassé {
                // Un seul dépassement ne rend pas aveugle : un second essai, plus long, et sa durée
                // au journal, pour savoir enfin ce que netstat met dans ce cas.
                let chrono = ContinuousClock.now
                trace("intrusion", String(localized: "netstat a dépassé \(Int(CapteurIntrusion.délaiNetstat)) s, second essai à \(Int(CapteurIntrusion.délaiNetstatSecondEssai)) s", comment: "Texte de Vigyl : trace, constat ou notification"))
                portes = try await CapteurIntrusion.portes(délai: CapteurIntrusion.délaiNetstatSecondEssai)
                trace("intrusion", String(localized: "netstat, second essai réussi en \(Int(chrono.duration(to: .now) / .milliseconds(1))) ms", comment: "Texte de Vigyl : trace, constat ou notification"))
            }
            if lireComptes { comptes = try await CapteurIntrusion.comptes() }
        } catch {
            // D5 : une lecture qui échoue rend le capteur aveugle, jamais vide.
            if états[.intrusion] != .aveugle(raison: .erreur(String(describing: error))) {
                trace("intrusion", String(localized: "AVEUGLE : \(String(describing: error))", comment: "Texte de Vigyl : trace, constat ou notification"))
            }
            états[.intrusion] = .aveugle(raison: .erreur(String(describing: error)))
            return
        }
        let maintenant = horloge.maintenant()
        var faits: [(AccèsNouveau, Niveau)] = []
        let moi = NSUserName()

        for s in sessions where !sessionsVues.contains(s.id) {
            let quand = s.depuis.formatted(date: .abbreviated, time: .shortened)
            if s.àDistance {
                faits.append((AccèsNouveau(id: "accès.session.\(s.id)", date: maintenant,
                                           titre: TexteDAlerte.sessionÀDistanceTitre(s.utilisateur, s.hôte),
                                           détail: String(localized: "\(s.ligne), ouverte le \(quand)", comment: "Détail d'une alerte d'accès à distance")), .interruption))
            } else if s.utilisateur != moi {
                faits.append((AccèsNouveau(id: "accès.session.\(s.id)", date: maintenant,
                                           titre: String(localized: "Session ouverte sur ce Mac par le compte \(s.utilisateur)", comment: "Titre d'un fait d'accès"),
                                           détail: String(localized: "\(s.ligne), ouverte le \(quand)", comment: "Détail d'une alerte d'accès à distance")), .indicateur))
            }
        }
        sessionsVues = Set(sessions.map(\.id))

        // 2. LES CONNEXIONS SUR UNE PORTE À DISTANCE, annoncées une fois par machine et par porte.
        for c in portes.connexions where !connexionsEnCours.contains(c.id) {
            let machine = CapteurIntrusion.machine(c.distante)
            let clé = "\(c.port)|\(machine)"
            if machinesAnnoncées.insert(clé).inserted {
                faits.append((AccèsNouveau(id: "accès.connexion.\(clé).\(Int(maintenant.timeIntervalSince1970))", date: maintenant,
                                           titre: TexteDAlerte.connexionTitre(CapteurIntrusion.nom(du: c.port), machine),
                                           détail: String(localized: "port \(c.port), en face \(c.distante)", comment: "Détail d'une alerte d'accès à distance")), .interruption))
            } else {
                trace("intrusion", String(localized: "reconnexion de \(machine) sur \(CapteurIntrusion.nom(du: c.port)), déjà annoncée", comment: "Texte de Vigyl : trace, constat ou notification"))
            }
        }
        for id in connexionsEnCours.subtracting(portes.connexions.map(\.id)).sorted() {
            trace("intrusion", String(localized: "connexion terminée : \(id)", comment: "Texte de Vigyl : trace, constat ou notification"))
        }
        connexionsEnCours = Set(portes.connexions.map(\.id))

        // 3. LES PORTES QUI S'OUVRENT OU SE FERMENT. Le capteur 3 dit si c'est voulu ; ici on note
        // seulement le changement, au niveau journal.
        if let avant = portesÀDistance, avant.àLÉcoute != portes.àLÉcoute {
            let ouvertes = portes.àLÉcoute.filter { !avant.àLÉcoute.contains($0) }.map { CapteurIntrusion.nom(du: $0) }
            let fermées = avant.àLÉcoute.filter { !portes.àLÉcoute.contains($0) }.map { CapteurIntrusion.nom(du: $0) }
            if !ouvertes.isEmpty {
                faits.append((AccèsNouveau(id: "accès.porte.\(Int(maintenant.timeIntervalSince1970))", date: maintenant,
                                           titre: String(localized: "Porte à distance ouverte : \(ouvertes.joined(separator: ", "))", comment: "Titre d'un fait d'accès"),
                                           détail: String(localized: "à l'écoute sur ce Mac depuis ce passage", comment: "Détail d'un fait d'accès")), .indicateur))
            }
            if !fermées.isEmpty {
                faits.append((AccèsNouveau(id: "accès.porte.fermée.\(Int(maintenant.timeIntervalSince1970))", date: maintenant,
                                           titre: String(localized: "Porte à distance fermée : \(fermées.joined(separator: ", "))", comment: "Titre d'un fait d'accès"),
                                           détail: String(localized: "plus à l'écoute sur ce Mac", comment: "Détail d'un fait d'accès")), .journal))
            }
        }

        // 4. LES COMPTES ET LES ADMINISTRATEURS, contre la ligne de base gardée sur le disque.
        if lireComptes, let comptes {
            if let base = ligneDeBaseComptes {
                for (nom, uid) in comptes.personnes.sorted(by: { $0.key < $1.key }) where base.personnes[nom] == nil {
                    faits.append((AccèsNouveau(id: "accès.compte.\(nom)", date: maintenant, titre: TexteDAlerte.compteAjoutéTitre(nom),
                                               détail: "UID \(uid)"), .interruption))
                }
                for nom in base.personnes.keys.sorted() where comptes.personnes[nom] == nil {
                    faits.append((AccèsNouveau(id: "accès.compte.parti.\(nom)", date: maintenant,
                                               titre: String(localized: "Le compte \(nom) n'existe plus sur ce Mac", comment: "Titre d'un fait d'accès"),
                                               détail: "UID \(base.personnes[nom] ?? 0)"), .indicateur))
                }
                for nom in comptes.administrateurs where !base.administrateurs.contains(nom) {
                    faits.append((AccèsNouveau(id: "accès.admin.\(nom)", date: maintenant, titre: TexteDAlerte.administrateurAjoutéTitre(nom),
                                               détail: String(localized: "groupe admin : \(comptes.administrateurs.joined(separator: ", "))", comment: "Détail d'un fait d'accès")), .interruption))
                }
                for nom in base.administrateurs where !comptes.administrateurs.contains(nom) {
                    faits.append((AccèsNouveau(id: "accès.admin.parti.\(nom)", date: maintenant,
                                               titre: String(localized: "\(nom) n'est plus administrateur de ce Mac", comment: "Titre d'un fait d'accès"),
                                               détail: String(localized: "groupe admin : \(comptes.administrateurs.joined(separator: ", "))", comment: "Détail d'un fait d'accès")), .journal))
                }
            } else {
                faits.append((AccèsNouveau(id: "accès.base", date: maintenant,
                                           titre: String(localized: "Ligne de base des comptes : \(comptes.personnes.keys.sorted().joined(separator: ", ")) ; administrateurs : \(comptes.administrateurs.joined(separator: ", "))", comment: "Titre d'un fait d'accès"),
                                           détail: String(localized: "tout compte ou administrateur nouveau sera comparé à elle", comment: "Détail d'un fait d'accès")), .journal))
            }
            if ligneDeBaseComptes != comptes {
                do {
                    let e = JSONEncoder(); e.outputFormatting = [.prettyPrinted, .sortedKeys]
                    try Coffre.remplacer(try e.encode(comptes), à: fichierComptes)
                    ligneDeBaseComptes = comptes
                } catch {
                    // Sans ligne de base écrite, le prochain lancement reverra ces comptes comme neufs.
                    trace("intrusion", String(localized: "ÉCRITURE REFUSÉE de la ligne de base des comptes : \(String(describing: error))", comment: "Texte de Vigyl : trace, constat ou notification"))
                    ligneDeBaseComptes = comptes
                }
            }
            comptesDuMac = comptes
        }
        sessionsOuvertes = sessions
        portesÀDistance = portes

        if première {
            let àDistance = sessions.filter(\.àDistance).count
            trace("intrusion", String(localized: "première passe en \(Self.ms(chrono.duration(to: .now))) ms ; sessions : \(sessions.count), dont à distance : \(àDistance) ; à l'écoute : \(portes.àLÉcoute.isEmpty ? String(localized: "aucune porte", comment: "Mot d'une trace") : portes.àLÉcoute.map { CapteurIntrusion.nom(du: $0) }.joined(separator: ", ")) ; connectés : \(portes.connexions.count) ; comptes de personnes : \(comptes?.personnes.keys.sorted().joined(separator: ", ") ?? "?") ; administrateurs : \(comptes?.administrateurs.joined(separator: ", ") ?? "?")", comment: "Texte de Vigyl : trace, constat ou notification"))
        }

        // 5. AU JOURNAL CHAÎNÉ, puis à l'écran et en notification.
        let intention = MesureIntention.maintenant()
        do {
            for (a, voulu) in faits {
                let appliqué = niveauAppliqué(voulu, genre: .intrusion)
                let texte = "\(a.titre). \(a.détail)"
                trace("intrusion", texte + appliqué.mention)
                try await journal.ajoute(Constat(capteur: .intrusion, sujet: .contrôle(nom: a.id), trace: texte + appliqué.mention,
                                                 intention: intention, niveau: appliqué.niveau))
                guard voulu == .interruption else { continue }
                accèsApparus.append(a)
                if appliqué.niveau == .interruption {
                    notifie(.intrusion, titre: a.titre, sousTitre: a.détail, corps: TexteDAlerte.intrusionConseil)
                }
            }
            états[.intrusion] = .actif(dernierPassage: maintenant)
            if !faits.isEmpty { await rafraîchitRelevés() }
        } catch {
            dernièreErreur = String(localized: "Accès à distance : \(String(describing: error))", comment: "Texte de Vigyl : trace, constat ou notification")
            trace("intrusion", String(localized: "ÉCHEC d'écriture au journal : \(String(describing: error))", comment: "Texte de Vigyl : trace, constat ou notification"))
            états[.intrusion] = .aveugle(raison: .erreur(String(describing: error)))
        }
    }
}

// MARK: Le diagnostic de l'accueil

extension Vigie {
    /// RASSEMBLE CE QUI EST DÉJÀ MESURÉ, une photo de l'instant comprise. Les alertes et le compte
    /// des changements viennent de l'accueil lui même : deux comptes calculés à deux endroits
    /// finiraient par se contredire à l'écran (défaut vu le 20 septembre 2026).
    func diagnostique(alertes: [String], àDécider: Int) async {
        guard !diagnosticEnCours else { return }
        diagnosticEnCours = true
        defer { diagnosticEnCours = false }
        let chrono = ContinuousClock.now
        let photo = await photographieLInstant()
        let mémoire = LectureMémoire()
        await mémoire.relis()
        let ws = relevésPerformance.compactMap(\.windowServerCPU).sorted()
        let d = Diagnostic(date: horloge.maintenant(), alertes: alertes, àDécider: àDécider,
                           composition: mémoire.composition, pressionNiveau: mémoire.pression,
                           pressionPourCent: mémoire.pressionPourCent, swap: mémoire.swap,
                           groupes: mémoire.groupes, relevé: relevésPerformance.last,
                           médianeWindowServer: ws.isEmpty ? nil : ws[ws.count / 2],
                           parProcesseur: photo.parProcesseur, effetDuDernierGeste: effetDuDernierGeste)
        dernierDiagnostic = d
        trace("diagnostic", String(localized: "fait en \(Self.ms(chrono.duration(to: .now))) ms : \(alertes.count) alertes, mémoire \(d.mémoireManque ? String(localized: "qui manque", comment: "Mot d'une trace") : String(localized: "suffisante", comment: "Mot d'une trace")), processeur pris par \(d.programmeQuiPrendLeProcesseur?.nom ?? String(localized: "personne", comment: "Mot d'une trace")), affichage \(d.affichageSature ? String(localized: "saturé", comment: "Mot d'une trace") : String(localized: "normal", comment: "Mot d'une trace")), boutons proposés : \(d.gestes.count)", comment: "Texte de Vigyl : trace, constat ou notification"))
    }

    /// UN BOUTON DU DIAGNOSTIC, puis la relecture qui MESURE ce qu'il a changé. Quitter est le
    /// geste de ⌘Q (l'app demande d'enregistrer si besoin), jamais un arrêt forcé.
    func exécute(_ geste: GesteDiagnostic) async {
        let avant = dernierDiagnostic?.disponible
        let quoi: String
        switch geste {
        case .quitter(let pid, let nom, _):
            let accepté = NSRunningApplication(processIdentifier: pid)?.terminate() ?? false
            quoi = String(localized: "\(nom) quitté", comment: "Effet d'un bouton du diagnostic")
            trace("diagnostic", String(localized: "Quitter \(nom) demandé par toi depuis le diagnostic : \(accepté ? String(localized: "demande transmise", comment: "Mot d'une trace") : String(localized: "REFUSÉE par macOS", comment: "Mot d'une trace"))", comment: "Texte de Vigyl : trace, constat ou notification"))
        case .éteindreSimulateurs:
            quoi = String(localized: "simulateurs éteints", comment: "Effet d'un bouton du diagnostic")
            for ligne in await Simulateurs.éteins() { trace("diagnostic", ligne) }
        }
        // 3 secondes : une app qui enregistre et se ferme le fait en moins d'une seconde
        // d'ordinaire, et macOS rend sa mémoire juste après. Au delà, la relecture suivante le dira.
        do { try await Task.sleep(for: .seconds(3)) } catch { return }
        await diagnostique(alertes: dernierDiagnostic?.alertes ?? [], àDécider: dernierDiagnostic?.àDécider ?? 0)
        guard let a = avant, let d = dernierDiagnostic, let b = d.disponible else { return }
        let gagné = b >= a
        let écart = Octets.mémoire(Int(clamping: gagné ? b - a : a - b))
        effetDuDernierGeste = gagné
            ? String(localized: "\(quoi) : mémoire disponible \(Octets.mémoire(Int(clamping: a))) avant, \(Octets.mémoire(Int(clamping: b))) après, \(écart) rendus", comment: "Effet mesuré d'un bouton du diagnostic")
            : String(localized: "\(quoi) : mémoire disponible \(Octets.mémoire(Int(clamping: a))) avant, \(Octets.mémoire(Int(clamping: b))) après, rien de rendu pour l'instant", comment: "Effet mesuré d'un bouton du diagnostic")
        trace("diagnostic", effetDuDernierGeste ?? "")
        dernierDiagnostic = d.avecEffet(effetDuDernierGeste)
    }
}

#if DEBUG
// MARK: - Le Mac fictif des captures

extension Vigie {
    func montreLeMacFictif(journée: [FluxVu], instant: [FluxVu], noms: [String: String], bloquées: Set<String>, nouvelles: Set<String>,
                           coffre c: ÉtatDuCoffre?, blocages: [BlocageD106], relevés: [RelevéPerformance],
                           copie: (relevé: Relevé, texte: String)?) {
        let maintenant = horloge.maintenant()
        for c in CapteurID.allCases { états[c] = .actif(dernierPassage: maintenant) }
        démarréeLe = maintenant.addingTimeInterval(-9_400)
        étapeNarc = .filtreConfiguré
        agrégatFlux.débute(relevé: maintenant.addingTimeInterval(-20))
        for f in journée { agrégatFlux.encaisse(f) }
        agrégatFlux.débute(relevé: maintenant.addingTimeInterval(-10))   // la fenêtre du débit repart
        for f in instant { agrégatFlux.encaisse(f) }
        nomsDHôte = noms
        registreParolesPrêt = true
        règlesNarc = RèglesNarc(applicationsBloquées: bloquées)
        for b in bloquées { blocageDepuis[b] = maintenant.addingTimeInterval(-5_100); coupésDepuisBlocage[b] = 74 }
        ligneDeBaseParoles = maintenant.addingTimeInterval(-40 * 86_400)
        for n in nouvelles { premièresParoles[n] = maintenant.addingTimeInterval(-60) }
        coffre = c
        lectureDuCoffre = true          // `relisLeCoffre` rend la main : le vrai coffre n'est pas lu
        for b in blocages { blocagesD106[b.clé] = b }
        relevésPerformance = relevés
        if let copie { dernièresCopies = [copie.relevé]; textesDesCopies[copie.relevé.id] = copie.texte }
        copiesVues = 27
        règles = ÉtatRègles(versionXProtect: VersionXProtect(sortie: "Version: 5371 Installed: 2026-12-16 06:35:41 +0000"),
                            fichiers: ["XProtect.yara"], octetsCompilés: 2_400_000,
                            règlesParFichier: [("XProtect.yara", 531), ("XPScripts.yr", 57)],
                            compiléLe: maintenant, duréeCompilationMs: 212, moteur: "YARA-X 1.20.0")
        // Des noms d'éditeurs inventés : « agent0, agent1 » sur la page GitHub ne montrait rien de ce que la page sait dire.
        let éditeurs = ["backupmate", "clouddrive", "freeconverter", "musicbox", "notesync", "passkeeper", "photoeditor", "printerkit", "screenshotpro", "videocall", "vpnclient", "weathermenu"]
        let genres = ["agent", "helper", "launcher", "updater"]
        élémentsShield = (0..<46).map { i in
            ÉlémentPersistance(id: "exemple.\(i)", emplacement: .agentsUtilisateur, nom: "com.example.\(éditeurs[i / 4]).\(genres[i % 4])", détail: "", empreinte: "",
                               premièreVue: maintenant, dernièreModification: maintenant)
        }
        // Des projets inventés, avec les fichiers que Vigyl suit vraiment : « /exemple/0 » ne montrait rien.
        let projets = ["Weather", "Website", "Game", "Notes", "Shop", "Scripts"]
        let suivis: [(FamilleExécution, String, String)] = [
            (.mcpProjet, ".mcp.json", "command: npx weather-server"), (.agentProjet, ".claude/settings.json", "hook: npm run lint"),
            (.tâchesÉditeur, ".vscode/tasks.json", "runOn: folderOpen, npm start"), (.environnement, "package.json", "postinstall: node setup.js"),
            (.git, ".git/config", "core.hooksPath = .hooks"),
        ]
        fichiersSurface = projets.flatMap { p in suivis.map { s in (p, s) } }.enumerated().map { i, x in
            FichierExécutable(chemin: NSHomeDirectory() + "/Projects/\(x.0)/\(x.1.1)", famille: x.1.0, description: x.1.2, empreinte: "", premièreVue: maintenant,
                              dernièreModification: maintenant.addingTimeInterval(-Double(i) * 41_000))
        }
        montreLesFichiersEtLesAlertesFictifs(maintenant)
        // Les neuf vrais contrôles, avec les réponses d'un Mac bien réglé. Les textes sont ceux de CapteurPosture, déjà au catalogue.
        func t(_ clé: String) -> String { Bundle.main.localizedString(forKey: clé, value: clé, table: nil) }
        contrôles = [("sip", "Intégrité du système (SIP)", "Activée"), ("filevault", "Chiffrement du disque (FileVault)", "Activé"), ("gatekeeper", "Gatekeeper", "Évaluations activées"),
                     ("xprotect", "Règles XProtect", "5371"), ("parefeu", "Pare-feu Apple", "Activé"), ("ssh", "Session à distance (port 22)", "Aucune écoute"),
                     ("admin", "Compte quotidien administrateur", "Utilisateur standard"), ("isolement", "Mode Isolement", "Jamais activé"),
                     ("maj", "Recherche automatique des mises à jour", "Activée")].map { id, nom, v in
            Contrôle(id: id, nom: t(nom), pourquoi: "", commande: "", verdict: id == "isolement" ? .cléAbsente(t(v)) : .bon(t(v)), trace: "", lienRéglages: nil)
        }
        applicationsVues = 187
        sessionsOuvertes = [SessionOuverte(utilisateur: "alex", ligne: "console", hôte: "", depuis: maintenant)]
        portesÀDistance = PortesÀDistance(àLÉcoute: [], connexions: [])
        comptesDuMac = ComptesDuMac(personnes: ["alex": 501], administrateurs: ["alex"])
    }

    /// Des fichiers et des alertes inventés, pour les captures d'Analyse virus et d'Alertes.
    private func montreLesFichiersEtLesAlertesFictifs(_ m: Date) {
        func téléchargé(_ nom: String, _ n: NatureArrivée, _ mo: Int, _ heures: Double, _ équipe: String?) -> Arrivée {
            Arrivée(chemin: "/exemple/Downloads/" + nom, nom: nom, nature: n, taille: mo * 1_048_576, dateFichier: m.addingTimeInterval(-heures * 3600),
                    quarantaine: "0083", téléchargéPar: "Safari", signature: équipe == nil ? "code object is not signed at all" : nil, teamID: équipe, vueLe: m.addingTimeInterval(-heures * 3600))
        }
        let nouvelle = téléchargé("NoteSync-2.4.dmg", .image, 48, 0.3, "H7K2M9P4QX")
        let programmes = [nouvelle, téléchargé("Photo Editor 9.dmg", .image, 212, 26, "Q3W8E5R1TY"), téléchargé("field-kit-arm64.zip", .archive, 14, 31, nil),
                          téléchargé("Free Converter.pkg", .paquet, 9, 50, nil), téléchargé("setup.command", .script, 1, 75, nil), téléchargé("Weather Fonts.zip", .archive, 3, 98, nil)]
        arrivées = programmes + (0..<208).map { i in
            Arrivée(chemin: "/exemple/\(i).pdf", nom: "Document \(i).pdf", nature: .autre, taille: 400_000 + i * 9_000, dateFichier: m.addingTimeInterval(-400_000 - Double(i) * 9_000),
                    quarantaine: i < 90 ? "0083" : "", téléchargéPar: "Safari", signature: nil, teamID: nil, vueLe: m)
        }
        nouvellesArrivées = [nouvelle]
        func service(_ s: ServiceAntivirus, _ v: VerdictService) -> RéponseService { RéponseService(service: s, verdict: v, codeHTTP: 200, ms: 180, brut: "") }
        vérificationsFaites = programmes.enumerated().map { i, a in
            let mauvais = i == 3
            return VérificationFaite(id: UUID(), nom: a.nom, chemin: a.chemin, empreinte: String(repeating: "\(i)a", count: 32), date: a.dateFichier.addingTimeInterval(4),
                                     réponses: [service(.virusTotal, mauvais ? .reconnu(moteurs: 23, sur: 64, nom: "Adload") : (i == 2 ? .inconnu : .rienTrouvé(sur: 61))),
                                                service(.malwareBazaar, .inconnu)], sautés: [], taille: a.taille, nature: a.nature.texte, téléchargéPar: "Safari",
                                     signature: a.signature, teamID: a.teamID, venuDuRéseau: true, àLaDemande: i == 4, règles: a.nature.exécutable ? [] : nil)
        }
        func fait(_ c: CapteurID, _ s: Sujet, _ trace: String, _ n: Niveau, _ heures: Double) -> Relevé {
            Relevé(id: UUID(), date: m.addingTimeInterval(-heures * 3600), capteur: c, sujet: s, trace: trace,
                   intention: Intention(secondesDepuisDernièreEntrée: 4, appAuPremierPlan: "com.apple.dt.Xcode", pressePapiersChangéIlYA: nil), niveau: n, empreintePrécédente: "")
        }
        let projet = "/exemple/Code/Weather/"
        journalDeBord = [
            fait(.arrivées, .fichier(chemin: nouvelle.chemin), "NoteSync-2.4.dmg", .interruption, 0.3),
            fait(.surfaceExécution, .fichier(chemin: projet + ".mcp.json"), ".mcp.json", .interruption, 0.9),
            fait(.surfaceExécution, .fichier(chemin: "/exemple/Code/Field Kit/.mcp.json"), ".mcp.json", .interruption, 1.0),
            fait(.surfaceExécution, .fichier(chemin: projet + ".mcp.json"), ".mcp.json", .interruption, 1.1),
            fait(.réseau, .application(identifiant: "com.example.notesync"), "NoteSync", .indicateur, 1.4),
            fait(.arrivées, .vérificationAntivirus(empreinte: vérificationsFaites[3].empreinte, chemin: programmes[3].chemin), "Free Converter.pkg", .interruption, 50),
            fait(.persistance, .fichier(chemin: "exemple.1"), "com.example.photoeditor.helper", .interruption, 26),
            fait(.surfaceExécution, .fichier(chemin: projet + "Weather.xcodeproj/project.pbxproj"), "project.pbxproj", .interruption, 27),
            fait(.réseau, .application(identifiant: "com.apple.Maps"), "Maps", .indicateur, 28),
        ].sorted { $0.date > $1.date }
        for r in journalDeBord where r.capteur == .persistance || r.date < m.addingTimeInterval(-27.5 * 3600) && r.capteur == .réseau { alertesTraitées["relevé|\(r.id.uuidString)"] = m }
        journalDeBordChargé = true
    }
}
#endif
