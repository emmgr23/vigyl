//  Commande.swift
//  Vigyl
//
//  Lancement d'une commande système par Process, depuis l'app et jamais depuis
//  un Terminal qui aurait déjà des droits (M2). Le code de retour et la sortie
//  sont rendus tels quels : la trace est affichée, jamais interprétée hors du capteur.

import Foundation
import Synchronization

nonisolated enum Commande {
    struct Résultat: Sendable {
        let code: Int32
        let sortie: String
        var sortieNettoyée: String { sortie.trimmingCharacters(in: .whitespacesAndNewlines) }
    }

    enum Erreur: LocalizedError, Sendable, CustomStringConvertible {
        var errorDescription: String? { description }
        case lancement(exécutable: String, détail: String)
        case délaiDépassé(exécutable: String, secondes: TimeInterval)

        var description: String {
            switch self {
            case .lancement(let exécutable, let détail):
                String(localized: "\(exécutable) n'a pas pu être lancé : \(détail)", comment: "Erreur d'une commande système")
            case .délaiDépassé(let exécutable, let secondes):
                String(localized: "\(exécutable) n'a pas répondu en \(Int(secondes)) s, la commande a été arrêtée", comment: "Erreur d'une commande système")
            }
        }
    }

    /// Lance et attend la fin. Sortie standard et erreur mélangées, comme à l'écran.
    /// La lecture commence pendant que la commande tourne : le tube du système fait 65 536 octets,
    /// et une commande plus bavarde (sfltool dumpbtm en rend davantage, Shield l'a payé le
    /// 5 septembre 2026) se bloquerait avant de terminer si on attendait sa fin pour lire.
    /// Délai au delà duquel la commande est TUÉE. Une commande qui ne rend jamais la main bloque son
    /// capteur pour toujours, et un capteur bloqué est pire qu'un capteur absent : il se croit vivant.
    /// Payé le 8 septembre 2026, le capteur 8 est resté sur « lecture… » indéfiniment sans une ligne
    /// de log. 30 secondes : cent fois le pire cas mesuré jusqu'ici (388 ms pour tmutil localsnapshot).
    static let délaiMaximal: TimeInterval = 30

    static func lance(_ exécutable: String, _ arguments: [String] = [],
                      délaiMaximal: TimeInterval = Commande.délaiMaximal) async throws -> Résultat {
        let processus = Process()
        processus.executableURL = URL(fileURLWithPath: exécutable)
        processus.arguments = arguments
        let tube = Pipe()
        processus.standardOutput = tube
        processus.standardError = tube

        // Désormais : la sortie arrive par `readabilityHandler`, la fin par `terminationHandler`,
        // deux rappels du système qui ne bloquent rien. La suite est rendue quand les deux sont
        // arrivés, ou par le chien de garde, une seule fois.
        let boîte = BoîteDeCommande()
        tube.fileHandleForReading.readabilityHandler = { poignée in
            let morceau = poignée.availableData
            if morceau.isEmpty {
                // Fin du tube : l'enfant et tous ceux qui l'ont hérité l'ont fermé.
                poignée.readabilityHandler = nil
                boîte.état.withLock { $0.finDuTube = true }
                boîte.rendsSiPrêt()
            } else {
                boîte.état.withLock { $0.données.append(morceau) }
            }
        }
        processus.terminationHandler = { _ in
            boîte.état.withLock { $0.fini = true }
            boîte.rendsSiPrêt()
            // Un petit enfant peut garder le tube ouvert après la sortie de son parent : la fin du
            // tube ne viendrait jamais. 1 seconde après la sortie, on rend ce qu'on a lu. ps,
            // launchctl ou netstat écrivent tout avant de sortir ; 1 s couvre la dernière lecture.
            DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 1) {
                boîte.rendsSiPrêt(sansAttendreLeTube: true)
                tube.fileHandleForReading.readabilityHandler = nil
            }
        }
        do {
            try processus.run()
        } catch {
            tube.fileHandleForReading.readabilityHandler = nil
            throw Erreur.lancement(exécutable: exécutable, détail: error.localizedDescription)
        }

        let données: Data? = await withCheckedContinuation { (suite: CheckedContinuation<Data?, Never>) in
            boîte.état.withLock { $0.suite = suite }
            // La commande a pu finir avant que la suite soit posée : on vérifie tout de suite.
            boîte.rendsSiPrêt()
            // Le chien de garde ne bloque aucun fil : deux minuteurs, rien d'autre.
            DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + délaiMaximal) {
                guard !boîte.état.withLock({ $0.rendue }) else { return }
                boîte.état.withLock { $0.tuéeParLeChien = true }
                if processus.isRunning { processus.terminate() }
                // 2 secondes après le signal : ps ou launchctl meurent en quelques millisecondes.
                // Au delà, l'enfant est tué sans appel et l'appelant repart sans sa sortie.
                DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 2) {
                    if processus.isRunning { kill(processus.processIdentifier, SIGKILL) }
                    tube.fileHandleForReading.readabilityHandler = nil
                    boîte.abandonne()
                }
            }
        }
        guard let données, !boîte.état.withLock({ $0.tuéeParLeChien }) else {
            throw Erreur.délaiDépassé(exécutable: exécutable, secondes: délaiMaximal)
        }
        return Résultat(code: processus.terminationStatus, sortie: String(decoding: données, as: UTF8.self))
    }

    /// Une ligne de shell quand un tube est nécessaire (netstat | grep). Le texte est le nôtre, jamais une entrée hostile.
    static func shell(_ ligne: String) async throws -> Résultat {
        try await lance("/bin/sh", ["-c", ligne])
    }
}

/// L'état partagé entre les rappels d'une commande : sortie lue, fin du tube, fin du processus,
/// suite à rendre. Une classe pour être capturée par les rappels, un Mutex pour leurs fils.
nonisolated final class BoîteDeCommande: Sendable {
    struct État: Sendable {
        var données = Data()
        var finDuTube = false
        var fini = false
        var tuéeParLeChien = false
        var rendue = false
        var suite: CheckedContinuation<Data?, Never>?
    }
    let état = Mutex(État())

    /// Rend la sortie si le tube est fermé et le processus fini (ou, après le délai de grâce, si le
    /// processus seul est fini). Ne rend jamais deux fois.
    func rendsSiPrêt(sansAttendreLeTube: Bool = false) {
        let prêt: (CheckedContinuation<Data?, Never>, Data)? = état.withLock { e in
            guard !e.rendue, let s = e.suite, e.fini, e.finDuTube || sansAttendreLeTube else { return nil }
            e.rendue = true
            e.suite = nil
            return (s, e.données)
        }
        if let (s, d) = prêt { s.resume(returning: d) }
    }

    /// Le chien de garde a renoncé : l'appelant repart sans sortie.
    func abandonne() {
        let s: CheckedContinuation<Data?, Never>? = état.withLock { e in
            guard !e.rendue else { return nil }
            e.rendue = true
            defer { e.suite = nil }
            return e.suite
        }
        s?.resume(returning: nil)
    }
}
