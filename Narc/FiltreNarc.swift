//  FiltreNarc.swift
//  Narc, capteur 5 de Vigyl : le réseau sortant

import Network
import NetworkExtension
import os

nonisolated final class FiltreNarc: NEFilterDataProvider {

    private static let journal = Logger(subsystem: "com.emm.Vigyl", category: "Narc")

    private let fluxÉcrits = JournalFlux()
    /// Les octets par flux, écrits toutes les 5 secondes dans le même fichier.
    private lazy var compteur = CompteurFlux { [fluxÉcrits] identité, entrants, sortants, horodatage in
        fluxÉcrits.ajouteOctets(horodatage: horodatage, application: identité.application,
                                adresse: identité.adresse, port: identité.port,
                                protocole: identité.protocole, entrants: entrants, sortants: sortants)
    }

    // MARK: Cycle de vie

    override func startFilter(completionHandler: @escaping (Error?) -> Void) {
        let bloquées = Self.applicationsBloquées(dans: filterConfiguration)
        fileDesRègles.sync { dernièresBloquées = [] }
        // Une seule reprise de la minuterie par vie du processus : reprendre une source déjà
        // reprise fait planter libdispatch, et startFilter peut être appelé plus d'une fois.
        if !veilleLancée {
            veilleLancée = true
            veilleDesRègles.resume()
        }
        fluxÉcrits.ajouteDiagnostic(genre: "D", application: "", valeur1: bloquées.count, valeur2: 0)
        Self.journal.notice("Narc démarre, \(bloquées.count, privacy: .public) application(s) bloquée(s) par emm, tout le reste passe")
        completionHandler(nil)
    }

    // MARK: Les règles de emm, D58

    /// La clé sous laquelle l'app range la liste des applications bloquées dans
    /// `vendorConfiguration`. Recopiée dans l'app ; une clé qui diffère d'un côté rend la
    /// liste invisible, et le journal unifié dira « 0 application(s) bloquée(s) ».
    static let cléBloquées = "bloquées"

    /// Lit la liste dans la configuration que le système a remise. Une valeur d'un autre type
    /// que `[String]` est une liste vide : on ne devine pas ce qu'elle voulait dire.
    private static func applicationsBloquées(dans configuration: NEFilterProviderConfiguration) -> Set<String> {
        guard let liste = configuration.vendorConfiguration?[cléBloquées] as? [String] else { return [] }
        return Set(liste)
    }

    override func stopFilter(with reason: NEProviderStopReason,
                             completionHandler: @escaping () -> Void) {
        // La raison est un code d'Apple : on l'écrit brut, sans l'interpréter.
        fluxÉcrits.ajouteDiagnostic(genre: "F", application: "", valeur1: reason.rawValue, valeur2: 0)
        Self.journal.notice("Narc s'arrête, raison \(reason.rawValue, privacy: .public)")
        completionHandler()
    }

    // MARK: Les flux

    override func handleNewFlow(_ flow: NEFilterFlow) -> NEFilterNewFlowVerdict {
        let début = DispatchTime.now().uptimeNanoseconds
        let verdict = verdictPour(flow)
        if let mesure = chrono.ajoute(DispatchTime.now().uptimeNanoseconds - début) {
            fluxÉcrits.ajouteDiagnostic(genre: "T", application: "",
                                        valeur1: mesure.moyenne, valeur2: mesure.maximum)
        }
        return verdict
    }

    private func verdictPour(_ flow: NEFilterFlow) -> NEFilterNewFlowVerdict {
        let socket = flow as? NEFilterSocketFlow
        let (adresse, port) = Self.extrémité(socket)
        let émetteur = Self.émetteur(flow)

        // La configuration est relue à chaque flux plutôt que gardée au démarrage : on ne sait
        // pas encore, c'est à mesurer, si le système redémarre le filtre quand l'app enregistre
        // une nouvelle liste. Relire coûte un accès de dictionnaire, ce qui est admis à mille
        // flux par minute (1 300 mesurés le 9 septembre 2026).
        let bloquées = Self.applicationsBloquées(dans: filterConfiguration)
        // L'application englobante n'est LUE que dans le cache, jamais résolue ici : la résolution
        // passe par Security et n'a rien à faire sur le chemin du verdict. Pour le tout premier
        // flux d'un programme jamais vu, le cache est vide et seul l'émetteur compte ; la veille
        // des règles rattrape ce flux au passage suivant, 2 secondes plus tard.
        let jetons = IdentitéFlux.jetons(flow)
        let englobante = identités.englobantConnu(pour: jetons)
        let bloqué = (!émetteur.isEmpty && bloquées.contains(émetteur))
            || (!englobante.isEmpty && bloquées.contains(englobante))

        fluxÉcrits.ajoute(horodatage: Date().timeIntervalSince1970,
                          sortant: flow.direction == .outbound,
                          application: émetteur,
                          adresse: adresse,
                          port: port,
                          protocole: Int(socket?.socketProtocol ?? 0),
                          bloqué: bloqué)

        noteIdentité(jetons, flux: flow.identifier, émetteur: émetteur)
        // Deux accès de propriété et un incrément sous verrou : admis sur le chemin du verdict.
        // L'écriture, elle, part sur la file des identités.
        let nom = socket?.remoteHostname ?? ""
        noteNom(nom, adresse: adresse, port: port, émetteur: émetteur)

        if bloqué { return .drop() }

        compteur.suit(flow.identifier, .init(application: émetteur, adresse: adresse, port: port,
                                             protocole: Int(socket?.socketProtocol ?? 0),
                                             englobante: englobante), flux: socket)
        let verdict = NEFilterNewFlowVerdict.allow()
        // .medium : un rapport par seconde environ, le rythme auquel Transmission affiche son
        // débit. Mesuré le 10 septembre 2026 avec .low : un décalage visible à l'écran.
        verdict.statisticsReportFrequency = .medium
        return verdict
    }

    // MARK: Qui a réellement ouvert la connexion, observation seule

    /// La file des identités, séparée de celle des règles : un appel de Security ne doit retarder
    /// ni un verdict, ni la veille qui coupe les flux vivants toutes les 2 secondes.
    private let fileDesIdentités = DispatchQueue(label: "com.emm.Vigyl.Narc.identités", qos: .utility)
    private let identités = RésolveurIdentité()

    /// Étape 2 du 17 septembre 2026 : OBSERVER, ne rien changer. Les deux jetons se lisent ici,
    /// sur le chemin du verdict, parce que ce sont deux accès de propriété. Leur traduction en
    /// chemins se fait derrière, et n'écrit qu'une ligne par paire nouvelle : à 1 300 flux par
    /// minute, une ligne par flux noierait le fichier.
    /// `sourceProcessAuditToken` diffère de `sourceAppAuditToken` quand un service système ouvre
    /// la connexion pour une application (documentation Apple). C'est cette différence qu'on veut
    /// voir, sur Brave et sur Messages.
    private func noteIdentité(_ jetons: (application: Data?, processus: Data?),
                              flux: UUID, émetteur: String) {
        guard jetons.application != nil || jetons.processus != nil else { return }
        // Rien de `self` ne part sur la file : seulement trois objets faits pour être partagés.
        let résolveur = identités
        let journal = fluxÉcrits
        let compteur = compteur
        fileDesIdentités.async {
            // D'abord l'application englobante : c'est elle qui sert aux règles. Le flux vient
            // d'être suivi, on la lui pose ; la veille la verra au passage suivant.
            let englobante = résolveur.englobant(pour: jetons)
            compteur.noteEnglobante(flux, englobante)

            // La ligne G dit à l'app que cet émetteur appartient à cette application. Elle n'a de
            // sens que si les deux diffèrent : une application est déjà sa propre englobante.
            // `émetteur` non vide : tous les flux sans identifiant partagent la même ligne dans
            // l'app (« émetteur non nommé »), les ranger sous une application serait un mensonge.
            // Mesuré le 17 septembre 2026 : «  appartient à …antigravity-ide ». La RÈGLE, elle,
            // continue de couper ces flux, puisqu'elle lit l'englobante du flux lui même.
            if !émetteur.isEmpty, !englobante.isEmpty, englobante != émetteur,
               résolveur.estNouvelle("G|\(émetteur)|\(englobante)") {
                journal.ajouteGroupe(application: émetteur, englobante: englobante)
            }

            let cheminApplication = jetons.application.flatMap { résolveur.chemin(pour: $0) } ?? ""
            let cheminProcessus = jetons.processus.flatMap { résolveur.chemin(pour: $0) } ?? ""
            // Deux chemins vides : le système n'a pas répondu, il n'y a rien à dire. Mesuré le
            // 17 septembre 2026, une ligne « identité de chrome_crashpad_handler : » sans chemin.
            guard !cheminApplication.isEmpty || !cheminProcessus.isEmpty else { return }
            let différent = !cheminApplication.isEmpty && !cheminProcessus.isEmpty
                && cheminApplication != cheminProcessus
            guard résolveur.estNouvelle("\(émetteur)|\(cheminProcessus)|\(cheminApplication)") else { return }
            journal.ajouteIdentité(application: émetteur, cheminProcessus: cheminProcessus,
                                   cheminApplication: cheminApplication, différent: différent)
        }
    }

    // MARK: Le nom d'hôte que le système donne déjà, observation seule

    /// Combien de flux portent un nom d'hôte, et combien en tout, depuis le démarrage du filtre.
    /// Verrou parce que rien ne garantit que `handleNewFlow` soit sérialisé, et qu'un compteur
    /// faux ne mesurerait rien.
    private final class CompteurNoms: @unchecked Sendable {
        private let verrou = NSLock()
        private var nommés = 0
        private var vus = 0
        func compte(nommé: Bool) -> (nommés: Int, vus: Int) {
            verrou.lock()
            defer { verrou.unlock() }
            vus += 1
            if nommé { nommés += 1 }
            return (nommés, vus)
        }
    }

    private let compteurNoms = CompteurNoms()

    /// Une ligne par paire (émetteur, nom) nouvelle, comme pour les identités : à 1 300 flux par
    /// minute, une ligne par flux noierait le fichier. Les compteurs, eux, comptent TOUT.
    private func noteNom(_ nom: String, adresse: String, port: Int, émetteur: String) {
        let compte = compteurNoms.compte(nommé: !nom.isEmpty)
        guard !nom.isEmpty else { return }
        let résolveur = identités
        let journal = fluxÉcrits
        fileDesIdentités.async {
            guard résolveur.estNouvelle("N|\(émetteur)|\(nom)|\(port)") else { return }
            journal.ajouteNom(application: émetteur, nom: nom, adresse: adresse, port: port,
                              nommés: compte.nommés, vus: compte.vus)
        }
    }

    // MARK: Combien de temps Narc tient une connexion, mesuré

    /// Moyenne et maximum du temps passé dans `handleNewFlow`, par tranche de 500 flux.
    /// 500 : à 33 flux par minute, la moyenne du 17 septembre 2026, c'est une ligne tous les
    /// quarts d'heure ; dans une rafale à 1 300 par minute, une ligne toutes les 23 secondes.
    /// Une rafale est justement le moment où une lenteur se verrait.
    private final class ChronoVerdict: @unchecked Sendable {
        static let fenêtre = 500
        private let verrou = NSLock()
        private var nombre = 0
        private var totalNs: UInt64 = 0
        private var maximumNs: UInt64 = 0

        /// Rend la moyenne et le maximum en MICROSECONDES quand la fenêtre est pleine, et
        /// remet les compteurs à zéro ; `nil` le reste du temps.
        func ajoute(_ ns: UInt64) -> (moyenne: Int, maximum: Int)? {
            verrou.lock()
            defer { verrou.unlock() }
            nombre += 1
            totalNs += ns
            maximumNs = max(maximumNs, ns)
            guard nombre >= Self.fenêtre else { return nil }
            let mesure = (Int(totalNs / UInt64(nombre) / 1000), Int(maximumNs / 1000))
            nombre = 0
            totalNs = 0
            maximumNs = 0
            return mesure
        }
    }

    private let chrono = ChronoVerdict()

    // MARK: Couper une connexion déjà ouverte

    /// La file de la veille. `dernièresBloquées` n'est lue et écrite que sur elle.
    private let fileDesRègles = DispatchQueue(label: "com.emm.Vigyl.Narc.règles", qos: .utility)
    private var veilleLancée = false

    private lazy var veilleDesRègles: DispatchSourceTimer = {
        let t = DispatchSource.makeTimerSource(queue: fileDesRègles)
        t.schedule(deadline: .now() + 2, repeating: 2)
        t.setEventHandler { [weak self] in self?.appliqueLesRèglesAuxFluxVivants() }
        return t
    }()
    private var dernièresBloquées: Set<String> = []

    private func appliqueLesRèglesAuxFluxVivants() {
        let bloquées = Self.applicationsBloquées(dans: filterConfiguration)
        let nouvelles = bloquées.subtracting(dernièresBloquées)
        dernièresBloquées = bloquées
        compteur.fixeBloquées(bloquées)
        for application in nouvelles {
            let vivants = compteur.fluxVivants(de: application)
            for (_, identité, flux) in vivants {
                update(flux, using: .drop(), for: .any)
                fluxÉcrits.ajouteCoupure(application: identité.application, adresse: identité.adresse,
                                         port: identité.port, protocole: identité.protocole)
            }
            compteur.noteCoupés(vivants.map(\.id))
            fluxÉcrits.ajouteDiagnostic(genre: "R", application: application,
                                        valeur1: vivants.count, valeur2: compteur.nombreDeFluxSuivis())
            Self.journal.notice("règle nouvelle : \(application, privacy: .public), \(vivants.count, privacy: .public) flux vivant(s) reçoivent le verdict drop")
        }

        let repris = compteur.prendsÀCouper().filter { bloquées.contains($0.application) }
        guard !repris.isEmpty else { return }
        for r in repris {
            update(r.flux, using: .drop(), for: .any)
        }
        compteur.noteCoupés(repris.map(\.id))
        for (application, flux) in Dictionary(grouping: repris, by: \.application) {
            fluxÉcrits.ajouteDiagnostic(genre: "P", application: application,
                                        valeur1: flux.count, valeur2: compteur.nombreDeFluxSuivis())
            Self.journal.notice("flux repris : \(application, privacy: .public), \(flux.count, privacy: .public) flux reçoivent le verdict drop")
        }
    }

    // MARK: Les octets, comptés par le système et rapportés ici

    override func handle(_ report: NEFilterReport) {
        guard let flow = report.flow else { return }
        switch report.event {
        case .statistics:
            let entrants = Int(report.bytesInboundCount)
            let sortants = Int(report.bytesOutboundCount)
            if !compteur.connaît(flow.identifier) {
                let socket = flow as? NEFilterSocketFlow
                let (adresse, port) = Self.extrémité(socket)
                // L'englobante est relue dans le cache : sans elle, un flux repris échapperait
                // à une règle posée sur son application, alors qu'elle est déjà connue.
                let englobante = identités.englobantConnu(pour: IdentitéFlux.jetons(flow))
                compteur.suit(flow.identifier,
                              .init(application: Self.émetteur(flow), adresse: adresse, port: port,
                                    protocole: Int(socket?.socketProtocol ?? 0),
                                    englobante: englobante),
                              flux: socket, cumulEntrants: entrants, cumulSortants: sortants)
            }
            compteur.rapporte(flow.identifier, entrantsCumulés: entrants, sortantsCumulés: sortants)
            // Un rapport d'une application bloquée veut dire que ce flux vit encore malgré la règle :
            // il est marqué, la veille le coupe à son prochain passage, 2 s au plus. Pas d'appel à
            // `update` ici : la documentation le décrit « hors de tout rappel », et ceci en est un.
            compteur.marqueSiBloqué(flow.identifier)
        case .flowClosed:
            compteur.rapporte(flow.identifier, entrantsCumulés: Int(report.bytesInboundCount),
                              sortantsCumulés: Int(report.bytesOutboundCount))
            compteur.oublie(flow.identifier)
        default:
            break
        }
    }

    // MARK: Lecture des champs, et rien d'autre

    /// L'identifiant de l'application émettrice.
    ///
    /// La PROPRIÉTÉ Swift `sourceAppIdentifier` est marquée iOS seulement et le compilateur
    /// la refuse sur macOS. La DONNÉE, elle, est bien présente : mesuré le 9 septembre 2026,
    /// la description d'un flux contient `sourceAppIdentifier = 5DPYRBHEAR.org.m0k.transmission`.
    /// On la lit donc par le runtime Objective C, en vérifiant d'abord que le sélecteur existe :
    /// appeler `value(forKey:)` sur une clé absente lève une exception que Swift ne rattrape
    /// pas, et une exception dans un processus racine est un plantage du filtre réseau.
    private static func émetteur(_ flow: NEFilterFlow) -> String {
        let sélecteur = Selector(("sourceAppIdentifier"))
        guard flow.responds(to: sélecteur),
              let valeur = flow.value(forKey: "sourceAppIdentifier") as? String else { return "" }
        // Les binaires d'Apple arrivent avec un préfixe d'équipe VIDE, donc un point en tête :
        // « .com.apple.MobileSMS » (mesuré le 9 septembre 2026). L'app retire ce point à la lecture et
        // range la règle sans lui. Jusqu'à la version 10 l'extension comparait la règle au nom brut :
        // aucune application d'Apple ne pouvait être bloquée. Mesuré le 10 septembre 2026 à 15:48,
        // règle sur com.apple.MobileSMS, ligne R « 0 flux vivant(s) », puis sonde « passés 1 PASSÉS
        // MALGRÉ LA RÈGLE ». On retire le point ICI, à la source : règle, compteur et fichier parlent
        // désormais du même nom. Un identifiant réduit à « . » devient vide, donc non nommé.
        let sansPoint = valeur.hasPrefix(".") ? String(valeur.dropFirst()) : valeur
        // Et sans le préfixe d'équipe, pour la même raison qu'on retire le point : macOS donne le
        // même programme tantôt « 59GAB85EFG.com.apple.dt.Xcode », tantôt « com.apple.dt.Xcode »,
        // et une règle posée sur l'une des deux formes laissait passer l'autre. Une seule forme
        // partout, décidée le 18 septembre 2026.
        return IdentitéFlux.sansPréfixeDÉquipe(sansPoint)
    }

    /// L'extrémité distante. `remoteHostname` est nil sur les 24 flux de M7, mesuré le
    /// 9 septembre 2026 : le nom d'hôte n'accompagne pas un flux de socket. On rend donc
    /// l'adresse et le port, qui sont toujours là, et jamais un nom inventé.
    private static func extrémité(_ socket: NEFilterSocketFlow?) -> (String, Int) {
        guard let point = socket?.remoteFlowEndpoint else { return ("", 0) }
        switch point {
        case .hostPort(let hôte, let port):
            return ("\(hôte)", Int(port.rawValue))
        default:
            // Les autres formes (service Bonjour, URL) n'apparaissent pas sur un flux de
            // socket. Si l'une arrive un jour, on l'écrit telle quelle plutôt que de la perdre.
            return ("\(point)", 0)
        }
    }
}
