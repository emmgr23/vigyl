//  Performance.swift
//  Vigyl
//
//  LA RUBRIQUE PERFORMANCE, CÔTÉ MESURE (28 septembre 2026).
//
//  Ce qui est lu, et ce que M16 en a mesuré le 28 septembre 2026 à 10:45 (Mac au calme) :
//  - processeur entier, host_statistics sur l'intervalle : 32 % occupé ;
//  - vm.loadavg : 8,29 sur 10 cœurs ;
//  - kern.memorystatus_vm_pressure_level : 1 (normal), lu en 0 ms ;
//  - vm.swapusage : 866 Mo ; HOST_VM_INFO64 : 26,9 Go compressés, 116 Mo libres ;
//  - ProcessInfo.thermalState : 0 ;
//  - WindowServer par ps, en 19 ms : 72 % de CPU réel sur 2 s, 452 Mo.

import Foundation

/// Un relevé des signaux de fluidité. Chaque valeur est nil quand sa lecture a échoué : jamais un
/// zéro à la place d'une absence (D5).
nonisolated struct RelevéPerformance: Codable, Sendable, Equatable {
    let date: Date
    /// Part du processeur entier occupée depuis le relevé précédent, en %.
    let cpuOccupé: Double?
    /// Charge moyenne sur une minute (vm.loadavg), à lire avec le nombre de cœurs.
    let charge: Double?
    /// Niveau de pression mémoire du noyau : 1 normal, 2 avertissement, 4 critique.
    let pression: Int32?
    let swapUtilisé: UInt64?
    let compressé: UInt64?
    let libre: UInt64?
    /// Pages écrites vers le swap depuis le relevé précédent : le Mac qui écrit sa mémoire sur le disque.
    let swapouts: UInt64?
    /// ProcessInfo.ThermalState : 0 nominal, 1 correct, 2 sérieux, 3 critique.
    let thermique: Int
    /// CPU RÉEL de WindowServer depuis le relevé précédent, par différence de son temps cumulé.
    let windowServerCPU: Double?
    let windowServerMémoire: Int?
}

/// Un programme lourd au moment d'une photo, lu par ps (qui couvre tous les comptes, M15).
nonisolated struct ProcessusLourd: Codable, Sendable, Hashable {
    let pid: Int32
    let nom: String
    let cpu: Double
    let mémoire: Int
}

nonisolated struct MomentMarqué: Codable, Sendable, Identifiable {
    let id: UUID
    let date: Date
    let relevé: RelevéPerformance?
    let parProcesseur: [ProcessusLourd]
    let parMémoire: [ProcessusLourd]
    /// Les rapports que macOS a écrits dans les 10 minutes avant le clic (blocage, CPU, mémoire).
    let rapports: [String]
}

nonisolated enum SignauxPerformance {
    /// 10 secondes : M16 a mesuré la lecture complète sous 20 ms, dont ps pour WindowServer à 19 ms,
    /// soit 0,2 % d'un cœur. Assez fin pour qu'un ralentissement de 30 secondes laisse trois relevés.
    static let cadence: Duration = .seconds(10)
    /// 7 jours d'enregistrement : la fenêtre utile de « depuis quelques jours ça rame ». Un relevé
    /// fait environ 250 octets, soit 2 Mo par jour.
    static let joursConservés = 7
    /// Une heure en mémoire pour les courbes : 360 relevés à 10 s.
    static let relevésEnMémoire = 360
    /// Programmes cités dans une photo, par colonne.
    static let lourdsParPhoto = 8
    /// Les rapports de macOS regardés avant un clic : 10 minutes, la durée d'un « ça rame depuis un moment ».
    static let fenêtreRapports: TimeInterval = 600

    static func litSysctl<T: BitwiseCopyable>(_ nom: String, _ valeur: inout T) -> Bool {
        var taille = MemoryLayout<T>.size
        return sysctlbyname(nom, &valeur, &taille, nil, 0) == 0
    }

    static var cœurs: Int {
        var n: Int32 = 0
        return litSysctl("hw.ncpu", &n) ? Int(n) : 0
    }

    /// La mémoire physique, pour mettre la mémoire compressée à l'échelle de ce que le Mac possède.
    static var mémoireTotale: UInt64 {
        var t: UInt64 = 0
        return litSysctl("hw.memsize", &t) ? t : 0
    }

    static var taillePage: UInt64 {
        var p: Int64 = 0
        return litSysctl("hw.pagesize", &p) && p > 0 ? UInt64(p) : 0
    }

    static func charge() -> Double? {
        var c = loadavg()
        guard litSysctl("vm.loadavg", &c), c.fscale > 0 else { return nil }
        return Double(c.ldavg.0) / Double(c.fscale)
    }

    static func pression() -> Int32? {
        var p: Int32 = 0
        return litSysctl("kern.memorystatus_vm_pressure_level", &p) ? p : nil
    }

    static func pressionPourCent() -> Int? {
        var niveau: Int32 = 0
        guard litSysctl("kern.memorystatus_level", &niveau), (0...100).contains(niveau) else { return nil }
        return 100 - Int(niveau)
    }

    /// Ce que `kern.memorystatus_level` rend, tel quel, pour la trace : la valeur et sa taille, ou
    /// l'errno du refus. Sert à comprendre pourquoi `pressionPourCent` rend nil.
    static func lectureBruteDuNiveau() -> String {
        var niveau: Int32 = 0
        var taille = MemoryLayout<Int32>.size
        guard sysctlbyname("kern.memorystatus_level", &niveau, &taille, nil, 0) == 0 else {
            return String(localized: "kern.memorystatus_level refusé, errno \(errno)", comment: "Texte de Vigyl : trace, constat ou notification")
        }
        return String(localized: "kern.memorystatus_level = \(niveau) (\(taille) octets), pression affichée \(pressionPourCent().map { "\($0) %" } ?? String(localized: "aucune, hors de 0 à 100", comment: "Mot d'une trace"))", comment: "Texte de Vigyl : trace, constat ou notification")
    }

    static func swapUtilisé() -> UInt64? {
        var s = xsw_usage()
        return litSysctl("vm.swapusage", &s) ? s.xsu_used : nil
    }

    static func mémoire() -> vm_statistics64? {
        var info = vm_statistics64()
        var nombre = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.size / MemoryLayout<integer_t>.size)
        let r = withUnsafeMutablePointer(to: &info) { ptr in
            ptr.withMemoryRebound(to: integer_t.self, capacity: Int(nombre)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &nombre)
            }
        }
        return r == KERN_SUCCESS ? info : nil
    }

    /// Le pid de WindowServer, par son nom noyau, lisible pour tous les comptes.
    static func pidWindowServer() -> pid_t? {
        Processus.tous(avecArguments: false).first { $0.commande == "WindowServer" }?.pid
    }

    /// Temps processeur cumulé (secondes) et mémoire résidente (octets) d'un processus, par ps.
    // `@concurrent` : avec SWIFT_APPROACHABLE_CONCURRENCY, une fonction asynchrone non isolée
    // tourne sur l'acteur de l'appelant, ici l'acteur principal. Le lancement de ps et la lecture
    // de sa sortie n'ont rien à y faire : 800 lignes à découper à chaque photo.
    @concurrent static func tempsEtMémoire(_ pid: pid_t) async -> (temps: Double, mémoire: Int)? {
        guard let r = try? await Commande.lance("/bin/ps", ["-p", "\(pid)", "-o", "time=,rss="], délaiMaximal: 5),
              r.code == 0 else { return nil }
        let c = r.sortieNettoyée.split(separator: " ", omittingEmptySubsequences: true).map(String.init)
        guard c.count >= 2 else { return nil }
        // « 123:45.67 » ou « 1:02:03.45 » : les champs se lisent de droite à gauche, 1, 60, 3600.
        var temps = 0.0
        for (i, morceau) in c[0].split(separator: ":").reversed().enumerated() {
            temps += (Double(morceau.replacingOccurrences(of: ",", with: ".")) ?? 0) * pow(60, Double(i))
        }
        return (temps, (Int(c[1]) ?? 0) * 1024)
    }

    @concurrent static func lourds() async -> (processeur: [ProcessusLourd], mémoire: [ProcessusLourd]) {
        guard let r = try? await Commande.lance("/bin/ps", ["-axo", "pid=,pcpu=,rss=,comm="], délaiMaximal: 10),
              r.code == 0 else { return ([], []) }
        let tous: [ProcessusLourd] = r.sortieNettoyée.split(separator: "\n").compactMap { ligne in
            let c = ligne.split(separator: " ", maxSplits: 3, omittingEmptySubsequences: true).map(String.init)
            guard c.count == 4, let pid = Int32(c[0]) else { return nil }
            return ProcessusLourd(pid: pid,
                                  nom: (c[3] as NSString).lastPathComponent,
                                  cpu: Double(c[1].replacingOccurrences(of: ",", with: ".")) ?? 0,
                                  mémoire: (Int(c[2]) ?? 0) * 1024)
        }
        return (Array(tous.sorted { $0.cpu > $1.cpu }.prefix(lourdsParPhoto)),
                Array(tous.sorted { $0.mémoire > $1.mémoire }.prefix(lourdsParPhoto)))
    }

    /// Les rapports que macOS a écrits depuis `date` : blocages, CPU excessif, mémoire (jetsam),
    /// plantages. Lus par M16 en 32 et 10 ms. Le NOM seul, jamais le contenu.
    static func rapports(depuis date: Date) -> [String] {
        var noms: [(String, Date)] = []
        for dossier in [NSHomeDirectory() + "/Library/Logs/DiagnosticReports", "/Library/Logs/DiagnosticReports"] {
            guard let liste = try? FileManager.default.contentsOfDirectory(atPath: dossier) else { continue }
            for n in liste {
                let a = try? FileManager.default.attributesOfItem(atPath: dossier + "/" + n)
                if let d = a?[.modificationDate] as? Date, d >= date { noms.append((n, d)) }
            }
        }
        return noms.sorted { $0.1 > $1.1 }.map(\.0)
    }
}

// MARK: Avant et après un redémarrage

nonisolated struct RésuméDePériode: Sendable, Equatable {
    let relevés: Int
    /// Médiane du CPU réel de WindowServer, en %.
    let windowServer: Double?
    /// 9 relevés sur 10 sont en dessous : le haut ordinaire, sans le pire isolé.
    let windowServer90: Double?
    let windowServerMémoire: Int?
    let processeur: Double?
    let compressé: UInt64?
    let swap: UInt64?

    /// 30 relevés au moins, soit 5 minutes à un relevé toutes les 10 s : en dessous, une médiane
    /// dit l'instant plus que la période.
    static let relevésMinimum = 30

    static func de(_ r: [RelevéPerformance]) -> RésuméDePériode? {
        guard r.count >= relevésMinimum else { return nil }
        func rang<T: Comparable>(_ v: [T], _ part: Double) -> T? {
            guard !v.isEmpty else { return nil }
            let t = v.sorted()
            return t[min(t.count - 1, Int(Double(t.count - 1) * part))]
        }
        let ws = r.compactMap(\.windowServerCPU)
        return RésuméDePériode(relevés: r.count,
                               windowServer: rang(ws, 0.5),
                               windowServer90: rang(ws, 0.9),
                               windowServerMémoire: rang(r.compactMap(\.windowServerMémoire), 0.5),
                               processeur: rang(r.compactMap(\.cpuOccupé), 0.5),
                               compressé: rang(r.compactMap(\.compressé), 0.5),
                               swap: rang(r.compactMap(\.swapUtilisé), 0.5))
    }
}

/// Les deux périodes fixes d'un démarrage : elles ne bougent plus une fois les 2 h passées.
nonisolated struct PériodesDuDémarrage: Sendable, Equatable {
    let démarrage: Date
    let avant: RésuméDePériode?
    let aprèsDémarrage: RésuméDePériode?
}

nonisolated extension SignauxPerformance {
    /// 24 h avant le démarrage : une journée d'usage ordinaire, celle que le redémarrage a coupée.
    static let fenêtreAvantDémarrage: TimeInterval = 86_400
    /// 2 h après le démarrage : le Mac propre, applications rouvertes, pas encore dérivé.
    static let fenêtreAprèsDémarrage: TimeInterval = 7_200

    /// L'heure du démarrage, par kern.boottime, lisible sans privilège.
    static func démarrage() -> Date? {
        var t = timeval()
        guard litSysctl("kern.boottime", &t), t.tv_sec > 0 else { return nil }
        return Date(timeIntervalSince1970: Double(t.tv_sec) + Double(t.tv_usec) / 1_000_000)
    }

    /// Relit sur le disque les relevés d'un intervalle. Les fichiers sont nommés par jour UTC,
    /// comme `écrisLeRelevé` les écrit : on ouvre chaque jour touché par l'intervalle.
    static func relevés(dans dossier: URL, de début: Date, à fin: Date) -> [RelevéPerformance] {
        guard fin > début else { return [] }
        let décodeur = JSONDecoder(); décodeur.dateDecodingStrategy = .millisecondsSince1970
        var r: [RelevéPerformance] = []
        var jour = début
        var vus: Set<String> = []
        while jour <= fin.addingTimeInterval(86_400) {
            let nom = jour.formatted(.iso8601.year().month().day())
            jour = jour.addingTimeInterval(86_400)
            guard vus.insert(nom).inserted,
                  let données = try? Data(contentsOf: dossier.appendingPathComponent("\(nom).jsonl")) else { continue }
            for ligne in données.split(separator: 0x0A) {
                if let relevé = try? décodeur.decode(RelevéPerformance.self, from: Data(ligne)),
                   relevé.date >= début, relevé.date < fin { r.append(relevé) }
            }
        }
        return r.sorted { $0.date < $1.date }
    }
}
