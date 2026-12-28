//  AgrégatFlux.swift
//  Vigyl, capteur 5 : ce que Narc a vu, rangé par application puis par correspondant.
//
//  C'est la matière de la rubrique Narc, dans l'esprit de la colonne de gauche de Little
//  Snitch : une ligne par application, dépliable sur ses correspondants. Type valeur, aucune
//  lecture disque, aucune résolution de nom : on compte ce qu'on a reçu, rien de plus.

import Foundation

/// Une extrémité distante vue par une application : adresse, port, protocole.
nonisolated struct Correspondant: Sendable, Identifiable, Hashable {
    /// La clé d'une table : trois valeurs, pas un texte à fabriquer pour chacune des 4 millions de lignes d'une journée.
    nonisolated struct Clé: Hashable, Sendable { let adresse: String, port: Int, protocole: Int }
    let adresse: String
    let port: Int
    let protocole: Int
    var sortants = 0
    var entrants = 0
    var octetsEntrants = 0
    var octetsSortants = 0
    var premierVu: Date
    var dernierVu: Date
    /// Tous les protocoles vus vers cette extrémité. Un serveur répond souvent en TCP ET en QUIC,
    /// donc en UDP, et ce sont deux entrées distinctes dans le modèle. Elles ne font qu'une ligne
    /// à l'écran depuis D60, où le protocole a quitté la ligne : sans ce champ, deux lignes
    /// rigoureusement identiques s'affichaient l'une sous l'autre, mesuré le 18 septembre 2026
    /// sur `api.anthropic.com` chez Claude.
    var protocolesVus: Set<Int> = []

    var id: String { "\(adresse)|\(port)|\(protocole)" }
    /// Adresse et port comme une adresse se lit, crochets compris en IPv6. Même règle que pour
    /// un flux, écrite une seule fois.
    var extrémité: String { FluxVu.extrémité(adresse: adresse, port: port) }
    var total: Int { sortants + entrants }
    var nomProtocole: String {
        switch protocole {
        case 6: "TCP"
        case 17: "UDP"
        default: String(localized: "protocole \(protocole)", comment: "Numéro de protocole IP sans nom")
        }
    }

    /// Le ou les protocoles de cette ligne, pour le survol. « TCP et UDP » quand le serveur est
    /// joint des deux façons, ce qui est le cas courant d'un site en HTTP/3.
    var nomProtocoles: String {
        let noms = protocolesVus.sorted().map { p -> String in
            switch p {
            case 6: "TCP"
            case 17: "UDP"
            default: String(localized: "protocole \(p)", comment: "Numéro de protocole IP sans nom")
            }
        }
        guard !noms.isEmpty else { return nomProtocole }
        return noms.formatted(.list(type: .and).locale(Langue.locale))
    }
}

/// Une application émettrice et tout ce qu'elle a touché.
nonisolated struct ÉmetteurVu: Sendable, Identifiable {
    /// L'identifiant tel que l'extension l'a écrit : préfixe d'équipe, point, identifiant de
    /// paquet. Vide quand le système n'a rien fourni.
    let identifiant: String
    var correspondants: [Correspondant.Clé: Correspondant] = [:]
    var sortants = 0
    var entrants = 0
    var bloqués = 0
    var octetsEntrants = 0
    var octetsSortants = 0
    /// Octets vus depuis le dernier relevé de l'app, remis à zéro par `débute(relevé:)`. C'est
    /// la matière du débit : octets de la fenêtre divisés par sa durée.
    var fenêtreEntrants = 0
    var fenêtreSortants = 0
    var dernierVu: Date

    var id: String { identifiant }
    var total: Int { sortants + entrants }

    /// Le préfixe d'équipe est un détail de signature, pas un nom : « KL8N8XSYF4.com.brave.Browser »
    /// se lit « com.brave.Browser ». Les binaires d'Apple n'ont pas de préfixe et arrivent déjà nus.
    static func paquet(de identifiant: String) -> String {
        guard let point = identifiant.firstIndex(of: ".") else { return identifiant }
        let préfixe = identifiant[identifiant.startIndex..<point]
        // Un préfixe d'équipe fait exactement 10 caractères alphanumériques majuscules.
        let estÉquipe = préfixe.count == 10 && préfixe.allSatisfy { $0.isUppercase || $0.isNumber }
        return estÉquipe ? String(identifiant[identifiant.index(after: point)...]) : identifiant
    }

    var identifiantDePaquet: String { Self.paquet(de: identifiant) }

    var équipe: String? {
        let paquet = identifiantDePaquet
        return paquet == identifiant ? nil : String(identifiant.prefix(10))
    }

    /// Les correspondants les plus actifs d'abord, puis les plus récents.
    var correspondantsTriés: [Correspondant] {
        correspondants.values.sorted { a, b in
            a.total != b.total ? a.total > b.total : a.dernierVu > b.dernierVu
        }
    }
}

/// L'agrégat complet, mis à jour flux par flux sur l'acteur principal.
nonisolated struct AgrégatFlux: Sendable {
    /// Correspondants gardés par application. 300 : Transmission en a touché une vingtaine en
    /// vingt secondes (M7), donc un client pair à pair en fait des centaines par heure ; au delà
    /// on oublie le moins récent, le compteur global de l'application reste juste.
    static let correspondantsMaximum = 300

    private(set) var applications: [String: ÉmetteurVu] = [:]
    private(set) var fluxTotal = 0
    var octetsEntrants = 0
    var octetsSortants = 0
    /// Durée de la dernière fenêtre de relevé, pour convertir les octets de fenêtre en débit.
    /// 10 secondes par défaut, la cadence du battement ; la vraie durée est mesurée à chaque relevé.
    var duréeFenêtre: TimeInterval = 10
    private var débutFenêtre: Date?

    /// À appeler au début de chaque relevé : fige la durée de la fenêtre précédente et remet
    /// les compteurs de fenêtre à zéro. Le débit affiché est celui de la fenêtre qui vient de
    /// se fermer, pas une moyenne depuis le démarrage.
    mutating func débute(relevé maintenant: Date) {
        if let d = débutFenêtre { duréeFenêtre = max(1, maintenant.timeIntervalSince(d)) }
        débutFenêtre = maintenant
        for clé in applications.keys {
            applications[clé]?.fenêtreEntrants = 0
            applications[clé]?.fenêtreSortants = 0
        }
    }

    mutating func encaisse(_ flux: FluxVu) {
        if flux.estRelevéOctets {
            octetsEntrants += flux.octetsEntrants
            octetsSortants += flux.octetsSortants
        } else {
            fluxTotal += 1
        }
        Self.encaisse(flux, dans: &applications[flux.application, default: ÉmetteurVu(identifiant: flux.application, dernierVu: flux.horodatage)])
    }

    private static func encaisse(_ flux: FluxVu, dans app: inout ÉmetteurVu) {
        app.dernierVu = max(app.dernierVu, flux.horodatage)
        if flux.estRelevéOctets {
            app.octetsEntrants += flux.octetsEntrants
            app.octetsSortants += flux.octetsSortants
            app.fenêtreEntrants += flux.octetsEntrants
            app.fenêtreSortants += flux.octetsSortants
        } else {
            if flux.sortant { app.sortants += 1 } else { app.entrants += 1 }
            if flux.bloqué { app.bloqués += 1 }
        }
        let clé = Correspondant.Clé(adresse: flux.adresse, port: flux.port, protocole: flux.protocole)
        encaisse(flux, dans: &app.correspondants[clé, default: Correspondant(adresse: flux.adresse, port: flux.port,
                                                                               protocole: flux.protocole,
                                                                               premierVu: flux.horodatage, dernierVu: flux.horodatage,
                                                                               protocolesVus: [flux.protocole])])
        // L'OUBLI PAR PAQUETS. Retirer le plus ancien à chaque dépassement parcourait les 300 correspondants à CHAQUE ligne d'un
        // pair déjà oublié qui revenait. On laisse doubler, puis on revient à 300 en une fois. Et on trie des DATES, pas des
        // correspondants : profil du 27 décembre 2026, trois quarts des 21 s de relecture passaient à recopier des
        // correspondants entiers pour les ranger, 60 oubliés à la fois.
        if app.correspondants.count > correspondantsMaximum * 2 {
            var àOublier = app.correspondants.count - correspondantsMaximum
            let seuil = app.correspondants.values.map(\.dernierVu.timeIntervalSinceReferenceDate).sorted()[àOublier - 1]
            app.correspondants = app.correspondants.filter {
                guard àOublier > 0, $0.value.dernierVu.timeIntervalSinceReferenceDate <= seuil else { return true }
                àOublier -= 1
                return false
            }
        }
    }

    private static func encaisse(_ flux: FluxVu, dans c: inout Correspondant) {
        c.dernierVu = max(c.dernierVu, flux.horodatage)
        if flux.estRelevéOctets {
            c.octetsEntrants += flux.octetsEntrants
            c.octetsSortants += flux.octetsSortants
        } else if flux.sortant {
            c.sortants += 1
        } else {
            c.entrants += 1
        }
    }

}

// MARK: Une application et ceux qui travaillent pour elle

/// Un groupe d'affichage : une application et les programmes que l'extension a rangés sous elle
/// par ses lignes d'appartenance (genre G, 17 septembre 2026). Discord, son assistant et son
/// assistant de rendu tenaient trois lignes dans la rubrique alors qu'une seule règle les coupe
/// tous les trois : ils n'en tiennent plus qu'une, dépliable.
///
/// Le groupe ne garde que ses membres. Tous ses chiffres sont des sommes calculées à la demande,
/// et la fusion des correspondants n'a lieu que pour la ligne dépliée : la liste se redessine à
/// chaque relevé, et fusionner 300 correspondants par émetteur toutes les deux secondes serait
/// payé pour rien.
nonisolated struct GroupeÉmetteurs: Sendable, Identifiable {
    let identifiant: String
    /// Le plus actif d'abord. L'émetteur qui porte l'identifiant du groupe n'a aucun rang
    /// privilégié : c'est le trafic qui classe, comme pour les applications.
    let membres: [ÉmetteurVu]

    var id: String { identifiant }
    var identifiantDePaquet: String { ÉmetteurVu.paquet(de: identifiant) }

    var sortants: Int { membres.reduce(0) { $0 + $1.sortants } }
    var entrants: Int { membres.reduce(0) { $0 + $1.entrants } }
    var bloqués: Int { membres.reduce(0) { $0 + $1.bloqués } }
    var octetsEntrants: Int { membres.reduce(0) { $0 + $1.octetsEntrants } }
    var octetsSortants: Int { membres.reduce(0) { $0 + $1.octetsSortants } }
    var fenêtreEntrants: Int { membres.reduce(0) { $0 + $1.fenêtreEntrants } }
    var fenêtreSortants: Int { membres.reduce(0) { $0 + $1.fenêtreSortants } }
    var total: Int { sortants + entrants }
    var dernierVu: Date { membres.map(\.dernierVu).max() ?? .distantPast }

    /// Les correspondants de tous les membres, fusionnés sur adresse, port et protocole : deux
    /// programmes d'une même application parlent souvent au même serveur, et deux lignes
    /// identiques sous une même application ne diraient rien de plus.
    var correspondantsTriés: [Correspondant] {
        var fusion: [String: Correspondant] = [:]
        for membre in membres {
            for c in membre.correspondants.values {
                // Fusion sur l'adresse ET le port, PAS sur le protocole : depuis D60 la ligne
                // n'affiche plus TCP ou UDP, et un serveur joint en TCP puis en QUIC donnait deux
                // lignes identiques. Les protocoles sont réunis dans `protocolesVus`, montré au
                // survol. Mesuré le 18 septembre 2026 : `api.anthropic.com` apparaissait deux
                // fois sous Claude, 168 flux et 80 flux, sans rien pour les distinguer.
                let clé = "\(c.adresse)|\(c.port)"
                guard var d = fusion[clé] else { fusion[clé] = c; continue }
                d.sortants += c.sortants
                d.entrants += c.entrants
                d.octetsEntrants += c.octetsEntrants
                d.octetsSortants += c.octetsSortants
                d.premierVu = min(d.premierVu, c.premierVu)
                d.dernierVu = max(d.dernierVu, c.dernierVu)
                d.protocolesVus.formUnion(c.protocolesVus)
                fusion[clé] = d
            }
        }
        return fusion.values.sorted { a, b in
            a.total != b.total ? a.total > b.total : a.dernierVu > b.dernierVu
        }
    }
}

extension AgrégatFlux {
    /// L'application sous laquelle ranger un émetteur, en suivant la table d'appartenance.
    /// Quatre sauts au plus : l'extension n'écrit qu'un niveau, le paquet qui contient le
    /// programme, et la borne tient si deux lignes se répondaient un jour.
    static func chef(de identifiant: String, appartenance: [String: String]) -> String {
        var courant = identifiant
        var vus: Set<String> = [identifiant]
        for _ in 0..<4 {
            guard let dessus = appartenance[courant], !dessus.isEmpty, !vus.contains(dessus) else { return courant }
            vus.insert(dessus)
            courant = dessus
        }
        return courant
    }

    /// Les émetteurs rangés sous l'application qui les englobe, les groupes les plus actifs
    /// d'abord. Un émetteur dont l'application englobante n'a elle même jamais parlé forme un
    /// groupe sous le nom de cette application : la règle porte sur elle, pas sur l'assistant.
    func groupesTriés(appartenance: [String: String]) -> [GroupeÉmetteurs] {
        var membresPar: [String: [ÉmetteurVu]] = [:]
        for émetteur in applications.values {
            let chef = Self.chef(de: émetteur.identifiant, appartenance: appartenance)
            membresPar[chef, default: []].append(émetteur)
        }
        return membresPar.map { identifiant, membres in
            GroupeÉmetteurs(identifiant: identifiant,
                            membres: membres.sorted { a, b in
                                a.total != b.total ? a.total > b.total : a.dernierVu > b.dernierVu
                            })
        }
        .sorted { a, b in a.total != b.total ? a.total > b.total : a.dernierVu > b.dernierVu }
    }
}
