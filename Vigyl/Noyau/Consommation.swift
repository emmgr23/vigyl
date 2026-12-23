//  Consommation.swift
//  Vigyl
//
//  DEUX SOURCES, PARCE QUE DEUX MESURES L'ONT IMPOSÉ, et chaque valeur dit de laquelle elle vient.
//
//  `top` couvre tout avec une seule méthode (309 sur 309), mais coûte 2,5 s et 10,8 % de CPU par
//  lecture (M15) : un moniteur qui charge la machine qu'il mesure fausse ce qu'il affiche.

import Darwin
import Foundation

nonisolated enum SourceConsommation: Sendable, Equatable {
    /// Lue par Vigyl, mesurée sur l'intervalle.
    case directe
    /// Lue par `ps` : % CPU amorti par le système, mémoire résidente.
    case ps
}

nonisolated struct ConsoProcessus: Sendable, Equatable {
    /// En pour cent d'un cœur, comme le Moniteur d'activité : peut dépasser 100.
    let cpu: Double?
    /// Temps processeur cumulé depuis la naissance, en secondes. Direct seulement.
    let tempsCPU: Double?
    /// Octets. Empreinte en direct, résident par `ps`.
    let mémoire: UInt64?
    let threads: Int?
    /// Réveils du processeur au repos, par seconde, sur l'intervalle (`ri_pkg_idle_wkups`, la colonne
    /// « Idle Wake Ups » du Moniteur d'activité, qui la donne par intervalle et non par seconde).
    /// Direct seulement : `ps` ne la connaît pas.
    var réveils: Double? = nil
    let source: SourceConsommation
    var puissance: Double? = nil
    /// Énergie facturée au processus depuis sa naissance, en joules.
    var énergieTotale: Double? = nil
    /// Octets lus et écrits sur le disque, par seconde sur l'intervalle, puis au total.
    var luParSeconde: Double? = nil
    var écritParSeconde: Double? = nil
    var luTotal: UInt64? = nil
    var écritTotal: UInt64? = nil
}

/// Une passe directe : les compteurs cumulés, pour calculer l'intervalle à la passe suivante.
nonisolated struct ÉchantillonConso: Sendable {
    let instantNs: UInt64
    let ticks: [pid_t: UInt64]
    let réveils: [pid_t: UInt64]
    let valeurs: [pid_t: ConsoProcessus]
    var énergie: [pid_t: UInt64] = [:]
    var lu: [pid_t: UInt64] = [:]
    var écrit: [pid_t: UInt64] = [:]
}

/// La charge du processeur ENTIER, en pour cent du temps de tous les cœurs, sur l'intervalle.
/// Les trois colonnes du bas du Moniteur d'activité : System, User, Idle.
nonisolated struct ChargeGlobale: Sendable, Equatable {
    let système: Double
    let utilisateur: Double
    let repos: Double
}

/// Les compteurs cumulés du processeur entier, dans l'ordre de `CPU_STATE_*`.
typealias CompteursCPU = (utilisateur: UInt32, système: UInt32, repos: UInt32, nice: UInt32)

nonisolated enum Consommation {
    static let base: mach_timebase_info_data_t = {
        var b = mach_timebase_info_data_t()
        mach_timebase_info(&b)
        return b
    }()

    /// Lit en direct tous les processus lisibles. Les refusés (errno 1) sont absents du résultat :
    /// l'appelant les complète par `ps`, et un absent n'est jamais un zéro (D5).
    static func passeDirecte(_ pids: [pid_t], avant: ÉchantillonConso?) -> ÉchantillonConso {
        let maintenant = DispatchTime.now().uptimeNanoseconds
        var ticks: [pid_t: UInt64] = [:]
        var réveils: [pid_t: UInt64] = [:]
        var valeurs: [pid_t: ConsoProcessus] = [:]
        var énergie: [pid_t: UInt64] = [:], lu: [pid_t: UInt64] = [:], écrit: [pid_t: UInt64] = [:]
        let écoulé = avant.map { Double(maintenant &- $0.instantNs) } ?? 0
        let numer = Double(base.numer), denom = Double(max(base.denom, 1))
        for pid in pids {
            var info = rusage_info_v6()
            let r = withUnsafeMutablePointer(to: &info) { ptr in
                ptr.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(pid, RUSAGE_INFO_V6, $0) }
            }
            guard r == 0 else { continue }
            let t = info.ri_user_time &+ info.ri_system_time
            ticks[pid] = t
            var cpu: Double?
            if let a = avant?.ticks[pid], écoulé > 0, t >= a {
                cpu = Double(t - a) * numer / denom / écoulé * 100
            }
            let w = info.ri_pkg_idle_wkups
            réveils[pid] = w
            var parSeconde: Double?
            if let a = avant?.réveils[pid], écoulé > 0, w >= a {
                parSeconde = Double(w - a) / (écoulé / 1_000_000_000)
            }
            var tâche = proc_taskinfo()
            let taille = Int32(MemoryLayout<proc_taskinfo>.size)
            let n = proc_pidinfo(pid, PROC_PIDTASKINFO, 0, &tâche, taille)
            let e = info.ri_billed_energy, l = info.ri_diskio_bytesread, é = info.ri_diskio_byteswritten
            énergie[pid] = e; lu[pid] = l; écrit[pid] = é
            // Un compteur qui recule (processus remplacé sous le même pid) ne donne pas d'intervalle.
            func parSec(_ avant: UInt64?, _ maintenant: UInt64) -> Double? {
                guard let avant, écoulé > 0, maintenant >= avant else { return nil }
                return Double(maintenant - avant) / (écoulé / 1_000_000_000)
            }
            var c = ConsoProcessus(cpu: cpu,
                                   tempsCPU: Double(t) * numer / denom / 1_000_000_000,
                                   mémoire: info.ri_phys_footprint,
                                   threads: n == taille ? Int(tâche.pti_threadnum) : nil,
                                   réveils: parSeconde,
                                   source: .directe)
            // nJ par seconde, divisés par 1e9 : des watts.
            c.puissance = parSec(avant?.énergie[pid], e).map { $0 / 1_000_000_000 }
            c.énergieTotale = Double(e) / 1_000_000_000
            c.luParSeconde = parSec(avant?.lu[pid], l)
            c.écritParSeconde = parSec(avant?.écrit[pid], é)
            c.luTotal = l
            c.écritTotal = é
            valeurs[pid] = c
        }
        return ÉchantillonConso(instantNs: maintenant, ticks: ticks, réveils: réveils, valeurs: valeurs,
                                énergie: énergie, lu: lu, écrit: écrit)
    }

    /// Les compteurs cumulés du processeur entier : utilisateur, système, repos, nice, dans l'ordre
    /// de `CPU_STATE_*`. `host_statistics` avec HOST_CPU_LOAD_INFO, sans privilège : `hypothèse`
    /// jusqu'au premier affichage, et nil s'il refuse, jamais un zéro.
    static func compteursGlobaux() -> CompteursCPU? {
        var info = host_cpu_load_info()
        var nombre = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info_data_t>.size / MemoryLayout<integer_t>.size)
        let r = withUnsafeMutablePointer(to: &info) { ptr in
            ptr.withMemoryRebound(to: integer_t.self, capacity: Int(nombre)) {
                host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, $0, &nombre)
            }
        }
        guard r == KERN_SUCCESS else { return nil }
        let t = info.cpu_ticks
        return (t.0, t.1, t.2, t.3)
    }

    /// La charge entre deux relevés des compteurs globaux. nil si rien n'a bougé.
    static func charge(avant a: CompteursCPU,
                       après b: CompteursCPU) -> ChargeGlobale? {
        // Soustraction avec débordement : ces compteurs sont des entiers 32 bits qui peuvent
        // repartir de zéro, et une différence négative ne veut rien dire.
        let u = Double(b.utilisateur &- a.utilisateur) + Double(b.nice &- a.nice)
        let s = Double(b.système &- a.système)
        let r = Double(b.repos &- a.repos)
        let total = u + s + r
        guard total > 0 else { return nil }
        return ChargeGlobale(système: s / total * 100, utilisateur: u / total * 100, repos: r / total * 100)
    }

    /// `ps -axo pid=,pcpu=,rss=` : tous les processus, dont ceux que la passe directe n'a pas pu
    /// lire. Vide si la commande échoue ; l'appelant dit alors « non lisible », pas zéro.
    static func passePs() async -> [pid_t: ConsoProcessus] {
        guard let r = try? await Commande.lance("/bin/ps", ["-axo", "pid=,pcpu=,rss="], délaiMaximal: 10), r.code == 0 else { return [:] }
        var résultat: [pid_t: ConsoProcessus] = [:]
        for ligne in r.sortieNettoyée.split(separator: "\n") {
            let c = ligne.split(separator: " ", omittingEmptySubsequences: true)
            guard c.count >= 3, let pid = pid_t(c[0]) else { continue }
            // Virgule décimale possible selon la région : « 8,9 ».
            let cpu = Double(c[1].replacingOccurrences(of: ",", with: "."))
            let rssKo = UInt64(c[2])
            résultat[pid] = ConsoProcessus(cpu: cpu, tempsCPU: nil, mémoire: rssKo.map { $0 * 1024 },
                                           threads: nil, source: .ps)
        }
        return résultat
    }

    /// Un temps processeur lisible : « 4,21 s », « 12 min 03 s », « 2 h 05 min ».
    static func durée(_ s: Double) -> String {
        if s < 60 { return String(localized: "\(s.formatted(.number.precision(.fractionLength(2)).locale(Langue.locale))) s", comment: "Temps processeur, secondes") }
        let total = Int(s)
        if total < 3600 { return String(localized: "\(total / 60) min \(String(format: "%02d", total % 60)) s", comment: "Temps processeur, minutes") }
        return String(localized: "\(total / 3600) h \(String(format: "%02d", (total % 3600) / 60)) min", comment: "Temps processeur, heures")
    }
}
