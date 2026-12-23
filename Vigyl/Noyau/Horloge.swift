//  Horloge.swift
//  Vigyl
//
//  L'horloge est injectée dès la première ligne du projet : le banc de Narc
//  simule sept jours, et on ne remplace pas Date() après coup dans un projet entier.
//
//  La règle, précisée par l'audit du 18 septembre 2026, qui avait trouvé cette en tête FAUSSE :
//  « aucun autre fichier n'appelle Date() » ne tenait pas, et il y a trois familles d'appels,
//  dont deux légitimes.
//
//  1. DATER un fait, un relevé, un élément d'inventaire : TOUJOURS par l'horloge. Un Date() ici
//     rend le fait insimulable, donc le banc ne peut plus rejouer sept jours.
//  2. MESURER une durée, entre deux instants rapprochés, pour un chronomètre : Date() est admis.
//     Une durée ne se simule pas et ne date rien. Vigie, Bancs et VueProcessus en usent ainsi.
//  3. L'extension Narc : elle tourne dans un AUTRE processus, sans horloge injectée, et ne peut
//     pas en recevoir une par XPC sans violer D26, qui limite le canal à trois messages. Elle
//     appelle donc Date() directement, et c'est assumé.

import Foundation
import Synchronization

/// Source du temps. Une seule implémentation en production, une par banc.
nonisolated protocol Horloge: Sendable {
    func maintenant() -> Date
}

/// Un chronomètre à deux horloges, lancées au même instant. Documentation de Swift, vérifiée le
/// 25 septembre 2026 : ContinuousClock « ne s'arrête pas pendant que le système dort »,
/// SuspendingClock « s'arrête pendant que le système dort ». La différence des deux est donc le
/// temps passé Mac en veille, MESURÉ et non supposé.
///
/// Né du journal du 24 septembre 2026 : des passages de défenses de 124 723, 244 424 et 500 239 ms,
/// et une lecture de 7 Ko en 11,51 s. Un Mac qui dort au milieu d'un passage donne exactement ces
/// chiffres, mais une commande bloquée aussi : sans les deux horloges, rien ne les distingue.
nonisolated struct Chrono: Sendable {
    let continu = ContinuousClock.now
    let éveillé = SuspendingClock.now

    /// Durée totale, veille comprise, et part passée en veille, en millisecondes.
    func écoulé() -> (totalMs: Int, veilleMs: Int) {
        let total = Int(continu.duration(to: .now) / .milliseconds(1))
        let actif = Int(éveillé.duration(to: .now) / .milliseconds(1))
        return (total, max(0, total - actif))
    }
}

/// L'horloge réelle. Le seul endroit du projet où Date() DATE quelque chose.
nonisolated struct HorlogeSystème: Horloge {
    func maintenant() -> Date { Date() }
}

/// Horloge de banc : elle ne bouge que quand le banc le lui dit.
/// Protégée par un Mutex parce qu'un banc peut la lire depuis plusieurs tâches.
nonisolated final class HorlogeBanc: Horloge, Sendable {
    private let courante: Mutex<Date>

    init(départ: Date) { courante = Mutex(départ) }

    func maintenant() -> Date { courante.withLock { $0 } }

    func avance(de secondes: TimeInterval) {
        courante.withLock { $0 = $0.addingTimeInterval(secondes) }
    }

    func règle(sur date: Date) {
        courante.withLock { $0 = date }
    }
}
