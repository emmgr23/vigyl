//  CompteurFlux.swift
//  Narc, les octets par flux, comptés en passant. Rien n'est lu, rien n'est gardé : un
//  entier par sens et par flux, remis à zéro à chaque écriture.
//
//  Écrit le 9 septembre 2026 pour le débit par application dans la rubrique. Les octets sont
//  comptés par le système et rapportés à l'extension (NEFilterReport) : aucune donnée ne
//  passe par ici. La première version demandait à voir chaque morceau, et a coupé le réseau
//  du Mac ; celle ci ne touche à rien.

import Foundation
import NetworkExtension

nonisolated final class CompteurFlux: @unchecked Sendable {

    /// Ce qu'on retient d'un flux, pour l'écrire à côté de ses octets.
    struct Identité {
        let application: String
        let adresse: String
        let port: Int
        let protocole: Int
        /// L'application qui CONTIENT le programme ayant ouvert ce flux, quand elle existe et
        /// qu'elle diffère de l'émetteur : l'assistant de Brave a pour englobante Brave lui même
        /// (mesuré le 17 septembre 2026). Vide tant que la résolution du jeton d'audit n'a pas
        /// répondu, ou quand le programme ne vit dans aucun paquet.
        var englobante: String = ""
    }

    private struct Compte {
        var identité: Identité
        /// Le flux lui même, gardé tant qu'il vit, pour pouvoir changer son verdict plus tard
        /// avec `update(_:using:for:)`. Relâché à la fermeture ou après 120 s de silence.
        let flux: NEFilterSocketFlow?
        /// Octets à écrire au prochain passage, différence depuis le dernier rapport.
        var entrants = 0
        var sortants = 0
        /// Derniers cumuls rapportés par le système, pour faire la différence.
        var cumulEntrants = 0
        var cumulSortants = 0
        var dernièreActivité: TimeInterval
        /// Depuis quand un petit compte attend d'être écrit. Voir `petitCompte`.
        var retenuDepuis: TimeInterval?
    }

    static let cadence: TimeInterval = 1
    /// UN PETIT COMPTE ATTEND. Le fichier du 26 décembre 2026 pèse 408 Mo, et sept lignes sur dix y disent quelques dizaines
    /// d'octets : un pair de torrent qui dit bonjour chaque seconde. Sous 2 000 octets, une ligne ne change pas un débit écrit
    /// en Ko/s : elle attend 10 s au plus et se cumule. Rien n'est perdu, le total est le même.
    static let petitCompte = 2_000
    static let retenue: TimeInterval = 10
    /// Un flux sans données depuis ce délai est oublié. 120 secondes : un flux UDP n'annonce
    /// jamais sa fin, et une connexion TCP inactive plus longtemps ne pèse plus dans un débit.
    static let oubli: TimeInterval = 120

    private let verrou = NSLock()
    private var comptes: [UUID: Compte] = [:]
    private let écrit: @Sendable (_ identité: Identité, _ entrants: Int, _ sortants: Int, _ horodatage: Double) -> Void
    private let minuterie: DispatchSourceTimer

    init(écrit: @escaping @Sendable (Identité, Int, Int, Double) -> Void) {
        self.écrit = écrit
        minuterie = DispatchSource.makeTimerSource(queue: DispatchQueue(label: "com.emm.Vigyl.Narc.compteur", qos: .utility))
        minuterie.schedule(deadline: .now() + Self.cadence, repeating: Self.cadence)
        minuterie.setEventHandler { [weak self] in self?.vide() }
        minuterie.resume()
    }

    /// Commence à suivre un flux. `cumulEntrants` et `cumulSortants` valent zéro pour un flux
    /// nouveau ; pour un flux REPRIS (oublié après 120 s de silence puis revenu dans un rapport),
    /// ce sont les cumuls du rapport qui le fait revenir : sans eux, la première différence
    /// porterait tous les octets depuis l'ouverture, parfois des Go, dans une seule seconde de
    /// débit. On préfère perdre les octets de la période d'oubli que mentir sur le débit.
    func suit(_ id: UUID, _ identité: Identité, flux: NEFilterSocketFlow?,
              cumulEntrants: Int = 0, cumulSortants: Int = 0) {
        verrou.lock(); defer { verrou.unlock() }
        comptes[id] = Compte(identité: identité, flux: flux, cumulEntrants: cumulEntrants,
                             cumulSortants: cumulSortants, dernièreActivité: Date().timeIntervalSince1970)
    }

    /// Note l'application englobante d'un flux, une fois le jeton d'audit résolu. Cela arrive
    /// APRÈS le verdict, jamais sur le chemin du réseau. Sans cette mise à jour, le premier flux
    /// d'un programme jamais vu échapperait à une règle posée sur son application.
    func noteEnglobante(_ id: UUID, _ englobante: String) {
        verrou.lock(); defer { verrou.unlock() }
        guard !englobante.isEmpty, var c = comptes[id] else { return }
        c.identité.englobante = englobante
        comptes[id] = c
        // L'application vient d'être connue, le flux est déjà passé : si elle est bloquée, la veille
        // le coupe à son prochain passage, sans attendre un premier rapport d'octets.
        if estBloquée(c.identité), !déjàCoupés.contains(id) { àCouper.insert(id) }
    }

    /// Vrai si le flux est suivi en ce moment.
    func connaît(_ id: UUID) -> Bool {
        verrou.lock(); defer { verrou.unlock() }
        return comptes[id] != nil
    }

    // MARK: Flux à couper hors du changement de règle

    /// Flux d'une application bloquée vus dans un rapport APRÈS la remise de la règle, en attente
    /// du prochain passage de la veille (2 s). Cas mesuré en creux le 10 septembre 2026 : la ligne
    /// R de Telegram disait « 1 flux vivant, 109 suivis » ; une connexion ouverte mais muette
    /// depuis plus de 120 s est oubliée par `vide`, donc absente de `fluxVivants`, donc jamais
    /// coupée par le changement de règle. Si elle se réveille, son rapport la ramène ici.
    private var àCouper: Set<UUID> = []
    /// Flux qui ont déjà reçu drop, pour ne pas les recouper à chaque rapport.
    private var déjàCoupés: Set<UUID> = []

    /// Copie de la liste des applications bloquées, posée par la veille à chaque passage. Lire la
    /// configuration du filtre à chaque rapport créerait un ensemble par rapport, et les rapports
    /// arrivent environ une fois par seconde PAR FLUX (`.medium`), soit des centaines par seconde.
    private var bloquées: Set<String> = []

    func fixeBloquées(_ liste: Set<String>) {
        verrou.lock(); defer { verrou.unlock() }
        bloquées = liste
    }

    /// Vrai si l'une des deux identités du flux est bloquée : son émetteur, ou l'application qui
    /// contient son programme. Les deux comptent, parce qu'elles peuvent se contredire : mesuré le
    /// 17 septembre 2026, un flux annoncé « com.apple.webprivacyd » dont les deux jetons d'audit
    /// désignaient /usr/libexec/trustd. À n'appeler que le verrou tenu.
    private func estBloquée(_ identité: Identité) -> Bool {
        (!identité.application.isEmpty && bloquées.contains(identité.application))
            || (!identité.englobante.isEmpty && bloquées.contains(identité.englobante))
    }

    /// Marque le flux s'il appartient à une application bloquée et n'a pas déjà reçu drop.
    func marqueSiBloqué(_ id: UUID) {
        verrou.lock(); defer { verrou.unlock() }
        guard let c = comptes[id], estBloquée(c.identité), !déjàCoupés.contains(id) else { return }
        àCouper.insert(id)
    }

    func noteCoupés(_ ids: [UUID]) {
        verrou.lock(); defer { verrou.unlock() }
        déjàCoupés.formUnion(ids)
        àCouper.subtract(ids)
    }

    /// Retire et rend les flux marqués, encore suivis et encore bloqués, avec leur application.
    func prendsÀCouper() -> [(id: UUID, application: String, flux: NEFilterSocketFlow)] {
        verrou.lock(); defer { verrou.unlock() }
        let pris = àCouper.compactMap { id -> (id: UUID, application: String, flux: NEFilterSocketFlow)? in
            guard let c = comptes[id], let flux = c.flux, estBloquée(c.identité) else { return nil }
            return (id, c.identité.application, flux)
        }
        àCouper.removeAll()
        return pris
    }

    func fluxVivants(de application: String) -> [(id: UUID, identité: Identité, flux: NEFilterSocketFlow)] {
        verrou.lock(); defer { verrou.unlock() }
        return comptes.compactMap { id, c in
            guard c.identité.application == application || c.identité.englobante == application,
                  let flux = c.flux else { return nil }
            // L'identité voyage avec le flux depuis le 18 septembre 2026 : sans elle, l'extension
            // savait COMBIEN de connexions vivantes elle coupait, mais pas lesquelles, et ne
            // pouvait donc pas les écrire une par une.
            return (id, c.identité, flux)
        }
    }

    /// Combien de flux sont suivis en ce moment, toutes applications confondues. Sert à la ligne
    /// de diagnostic R : zéro flux vivant pour l'application ET zéro au total voudrait dire que
    /// le compteur ne retient rien, pas que l'application était muette.
    func nombreDeFluxSuivis() -> Int {
        verrou.lock(); defer { verrou.unlock() }
        return comptes.count
    }

    /// Un rapport du système, en cumuls depuis l'ouverture du flux. On retient la différence
    /// avec le rapport précédent ; un cumul qui recule (jamais vu, mais un compteur qui
    /// repart de zéro n'est pas impossible) est pris tel quel plutôt que de donner un négatif.
    func rapporte(_ id: UUID, entrantsCumulés: Int, sortantsCumulés: Int) {
        verrou.lock(); defer { verrou.unlock() }
        guard var c = comptes[id] else { return }
        let dE = entrantsCumulés - c.cumulEntrants
        let dS = sortantsCumulés - c.cumulSortants
        c.entrants += dE >= 0 ? dE : entrantsCumulés
        c.sortants += dS >= 0 ? dS : sortantsCumulés
        c.cumulEntrants = entrantsCumulés
        c.cumulSortants = sortantsCumulés
        if dE != 0 || dS != 0 { c.dernièreActivité = Date().timeIntervalSince1970 }
        comptes[id] = c
    }

    func oublie(_ id: UUID) {
        verrou.lock(); defer { verrou.unlock() }
        // Ce qui reste à écrire l'est au prochain passage de la minuterie : on marque, on
        // n'écrit pas ici, pour ne jamais faire d'entrée sortie sur le chemin des données.
        guard let c = comptes[id], c.entrants == 0, c.sortants == 0 else { return }
        comptes.removeValue(forKey: id)
        déjàCoupés.remove(id)
        àCouper.remove(id)
    }

    /// Sur la file de la minuterie : écrit ce qui a bougé, remet à zéro, oublie les silencieux.
    private func vide() {
        let maintenant = Date().timeIntervalSince1970
        var àÉcrire: [(Identité, Int, Int)] = []
        verrou.lock()
        for (id, c) in comptes {
            if c.entrants > 0 || c.sortants > 0 {
                if c.entrants + c.sortants < Self.petitCompte {
                    guard let d = c.retenuDepuis else { comptes[id]?.retenuDepuis = maintenant; continue }
                    if maintenant - d < Self.retenue { continue }
                }
                àÉcrire.append((c.identité, c.entrants, c.sortants))
                comptes[id] = Compte(identité: c.identité, flux: c.flux, cumulEntrants: c.cumulEntrants,
                                     cumulSortants: c.cumulSortants, dernièreActivité: c.dernièreActivité)
            } else if maintenant - c.dernièreActivité > Self.oubli {
                comptes.removeValue(forKey: id)
                déjàCoupés.remove(id)
            }
        }
        verrou.unlock()
        for (identité, e, s) in àÉcrire { écrit(identité, e, s, maintenant) }
    }
}
