//  MesuresDeBarre.swift
//  Vigyl
//
//  `hypothèse` tant que le premier log ne l'a pas montré : le GPU se lit par la clé
//  « Device Utilization % » de PerformanceStatistics (IOAccelerator) sur Apple Silicon ; les
//  octets du disque par « Statistics » d'IOBlockStorageDriver. Une lecture qui échoue rend nil, et
//  le widget affiche « … » plutôt qu'un zéro (D5).

import Foundation
import IOKit
import IOKit.ps
import Darwin

nonisolated enum MesuresDeBarre {

    // MARK: Réseau

    /// Les compteurs d'octets de chaque interface active hors boucle locale. 32 bits dans
    /// `if_data` : ils repartent de zéro tous les 4 Go, d'où la différence calculée en arithmétique
    /// modulaire par l'appelant (`&-`), juste tant qu'une interface fait moins de 4 Go en 2 s.
    /// Les interfaces qui portent le trafic d'une AUTRE : un VPN (utun, ipsec, ppp), un pont, une machine virtuelle. Avec un
    /// VPN, chaque octet passait par utun puis par en0, et le débit affiché doublait.
    private static let portéesParUneAutre = ["utun", "ipsec", "ppp", "bridge", "vmenet", "vnic", "gif", "stf", "feth", "tap", "tun"]
    static func compteursRéseau() -> [String: (reçus: UInt32, envoyés: UInt32)] {
        var tête: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&tête) == 0 else { return [:] }
        defer { freeifaddrs(tête) }
        var r: [String: (reçus: UInt32, envoyés: UInt32)] = [:]
        var p = tête
        while let i = p {
            let a = i.pointee
            p = a.ifa_next
            guard let adresse = a.ifa_addr, adresse.pointee.sa_family == UInt8(AF_LINK),
                  (a.ifa_flags & UInt32(IFF_UP)) != 0, (a.ifa_flags & UInt32(IFF_LOOPBACK)) == 0,
                  let données = a.ifa_data else { continue }
            let d = données.assumingMemoryBound(to: if_data.self).pointee
            let nom = String(cString: a.ifa_name)
            if !portéesParUneAutre.contains(where: nom.hasPrefix) { r[nom] = (d.ifi_ibytes, d.ifi_obytes) }
        }
        return r
    }

    /// Les adresses IPv4 locales des interfaces actives, pour le panneau du réseau.
    static func adressesLocales() -> [String] {
        var tête: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&tête) == 0 else { return [] }
        defer { freeifaddrs(tête) }
        var r: [String] = []
        var p = tête
        while let i = p {
            let a = i.pointee
            p = a.ifa_next
            guard let adresse = a.ifa_addr, adresse.pointee.sa_family == UInt8(AF_INET),
                  (a.ifa_flags & UInt32(IFF_UP)) != 0, (a.ifa_flags & UInt32(IFF_LOOPBACK)) == 0 else { continue }
            var tampon = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            if getnameinfo(adresse, socklen_t(adresse.pointee.sa_len), &tampon, socklen_t(tampon.count), nil, 0, NI_NUMERICHOST) == 0 {
                let texte = String(cString: tampon)
                if !r.contains(texte) { r.append(texte) }
            }
        }
        return r
    }

    // MARK: Disque

    /// La place du volume de démarrage, comme le Finder la donne (« disponible pour un usage
    /// important » : l'espace purgeable compte comme libre).
    static func placeDuDisque() -> (libre: Int64, total: Int64)? {
        let v = try? URL(fileURLWithPath: "/").resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey, .volumeTotalCapacityKey])
        guard let libre = v?.volumeAvailableCapacityForImportantUsage, let total = v?.volumeTotalCapacity else { return nil }
        return (libre, Int64(total))
    }

    /// Les octets lus et écrits par tous les disques depuis le démarrage (IOBlockStorageDriver).
    static func octetsDuDisque() -> (lus: UInt64, écrits: UInt64)? {
        var itérateur: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOBlockStorageDriver"), &itérateur) == KERN_SUCCESS else { return nil }
        defer { IOObjectRelease(itérateur) }
        var lus: UInt64 = 0, écrits: UInt64 = 0, trouvé = false
        var service = IOIteratorNext(itérateur)
        while service != 0 {
            if let stats = IORegistryEntryCreateCFProperty(service, "Statistics" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? [String: Any] {
                lus &+= (stats["Bytes (Read)"] as? NSNumber)?.uint64Value ?? 0
                écrits &+= (stats["Bytes (Write)"] as? NSNumber)?.uint64Value ?? 0
                trouvé = true
            }
            IOObjectRelease(service)
            service = IOIteratorNext(itérateur)
        }
        return trouvé ? (lus, écrits) : nil
    }

    // MARK: Processeur

    /// Les compteurs de chaque cœur (utilisateur, système, inactif, nice), en ticks.
    static func ticksDesCœurs() -> [[UInt32]] {
        var nombre: natural_t = 0
        var info: processor_info_array_t?
        var taille: mach_msg_type_number_t = 0
        guard host_processor_info(mach_host_self(), PROCESSOR_CPU_LOAD_INFO, &nombre, &info, &taille) == KERN_SUCCESS,
              let info else { return [] }
        defer { vm_deallocate(mach_task_self_, vm_address_t(bitPattern: info), vm_size_t(Int(taille) * MemoryLayout<integer_t>.stride)) }
        let états = Int(CPU_STATE_MAX)
        return (0..<Int(nombre)).map { c in
            (0..<états).map { UInt32(bitPattern: info[c * états + $0]) }
        }
    }

    /// L'occupation de chaque cœur entre deux lectures, en pour cent.
    static func occupation(avant: [[UInt32]], après: [[UInt32]]) -> [Double] {
        guard avant.count == après.count else { return [] }
        return zip(avant, après).map { a, b in
            let d = zip(a, b).map { Double($1 &- $0) }
            let inactif = d.indices.contains(Int(CPU_STATE_IDLE)) ? d[Int(CPU_STATE_IDLE)] : 0
            let total = d.reduce(0, +)
            return total > 0 ? (total - inactif) / total * 100 : 0
        }
    }

    // MARK: GPU

    /// L'occupation du GPU en pour cent, la plus haute des accélérateurs trouvés.
    static func occupationDuGPU() -> Double? {
        var itérateur: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOAccelerator"), &itérateur) == KERN_SUCCESS else { return nil }
        defer { IOObjectRelease(itérateur) }
        var meilleure: Double?
        var service = IOIteratorNext(itérateur)
        while service != 0 {
            if let stats = IORegistryEntryCreateCFProperty(service, "PerformanceStatistics" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? [String: Any],
               let u = (stats["Device Utilization %"] as? NSNumber)?.doubleValue {
                meilleure = max(meilleure ?? 0, u)
            }
            IOObjectRelease(service)
            service = IOIteratorNext(itérateur)
        }
        return meilleure
    }

    static func tempsGPUParProcessus() -> (temps: [pid_t: (nom: String, ns: UInt64)], clients: Int, avecTemps: Int) {
        var résultat: [pid_t: (nom: String, ns: UInt64)] = [:]
        var clients = 0, avecTemps = 0
        var accélérateurs: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOAccelerator"), &accélérateurs) == KERN_SUCCESS else { return ([:], 0, 0) }
        defer { IOObjectRelease(accélérateurs) }
        var accélérateur = IOIteratorNext(accélérateurs)
        while accélérateur != 0 {
            var enfants: io_iterator_t = 0
            if IORegistryEntryGetChildIterator(accélérateur, kIOServicePlane, &enfants) == KERN_SUCCESS {
                var client = IOIteratorNext(enfants)
                while client != 0 {
                    if let texte = IORegistryEntryCreateCFProperty(client, "IOUserClientCreator" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? String,
                       let c = Self.créateur(texte) {
                        let (pid, nom) = c
                        clients += 1
                        if let usages = IORegistryEntryCreateCFProperty(client, "AppUsage" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? [[String: Any]] {
                            let ns = usages.compactMap { ($0["accumulatedGPUTime"] as? NSNumber)?.uint64Value }.reduce(0, &+)
                            if !usages.isEmpty { avecTemps += 1 }
                            résultat[pid, default: (nom, 0)].ns &+= ns
                        }
                    }
                    IOObjectRelease(client)
                    client = IOIteratorNext(enfants)
                }
                IOObjectRelease(enfants)
            }
            IOObjectRelease(accélérateur)
            accélérateur = IOIteratorNext(accélérateurs)
        }
        return (résultat, clients, avecTemps)
    }

    /// « pid 471, WindowServer » donne (471, « WindowServer »).
    static func créateur(_ texte: String) -> (pid_t, String)? {
        guard texte.hasPrefix("pid ") else { return nil }
        let reste = texte.dropFirst(4)
        let morceaux = reste.split(separator: ",", maxSplits: 1)
        guard let premier = morceaux.first, let pid = pid_t(premier.trimmingCharacters(in: .whitespaces)) else { return nil }
        let nom = morceaux.count > 1 ? morceaux[1].trimmingCharacters(in: .whitespaces) : "pid \(pid)"
        return (pid, nom)
    }

    // MARK: Batterie

    nonisolated struct Batterie: Sendable, Equatable {
        let pourCent: Int
        let enCharge: Bool
        let surSecteur: Bool
        /// Minutes avant vide (sur batterie) ou avant plein (en charge), nil si macOS calcule encore.
        let minutes: Int?
        let cycles: Int?
    }

    static func batterie() -> Batterie? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let liste = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        for source in liste {
            guard let d = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                  (d[kIOPSTypeKey] as? String) == kIOPSInternalBatteryType,
                  let actuelle = d[kIOPSCurrentCapacityKey] as? Int, let maximum = d[kIOPSMaxCapacityKey] as? Int, maximum > 0 else { continue }
            let enCharge = (d[kIOPSIsChargingKey] as? Bool) ?? false
            let secteur = (d[kIOPSPowerSourceStateKey] as? String) == kIOPSACPowerValue
            let clé = enCharge ? kIOPSTimeToFullChargeKey : kIOPSTimeToEmptyKey
            let minutes = (d[clé] as? Int).flatMap { $0 > 0 ? $0 : nil }
            return Batterie(pourCent: actuelle * 100 / maximum, enCharge: enCharge, surSecteur: secteur, minutes: minutes, cycles: cyclesDeLaBatterie())
        }
        return nil
    }

    private static func cyclesDeLaBatterie() -> Int? {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }
        return (IORegistryEntryCreateCFProperty(service, "CycleCount" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? NSNumber)?.intValue
    }

    // MARK: Les symboles de macOS

    static func symbolesDeMacOS() -> [String] {
        let domaine = "com.apple.controlcenter" as CFString
        CFPreferencesAppSynchronize(domaine)
        return ["WiFi", "Bluetooth", "Sound", "Battery", "Display", "ScreenMirroring", "FocusModes", "NowPlaying", "BentoBox-0"].compactMap { m -> (String, Double)? in
            guard (CFPreferencesCopyAppValue("NSStatusItem VisibleCC \(m)" as CFString, domaine) as? NSNumber)?.boolValue == true else { return nil }
            return (m, (CFPreferencesCopyAppValue("NSStatusItem Preferred Position \(m)" as CFString, domaine) as? NSNumber)?.doubleValue ?? 0)
        }.sorted { $0.1 > $1.1 }.map(\.0)
    }
}
