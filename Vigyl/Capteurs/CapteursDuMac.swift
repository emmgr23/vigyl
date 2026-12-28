//  CapteursDuMac.swift
//  Vigyl
//
//  CES CLÉS NE SONT PAS DOCUMENTÉES par Apple et changent d'une puce à l'autre. Vigyl ne les suppose donc pas :
//  il demande au Mac la liste de ses clés, une fois, et ne garde que celles d'une famille connue dont la valeur
//  est plausible. Rien de trouvé : nil, et le widget le dit. Vigyl LIT seulement, il ne règle aucun ventilateur.

import CoreAudio
import Foundation
import IOKit

/// Ce que les capteurs disent à un instant.
nonisolated struct RelevéDesCapteurs: Sendable, Equatable {
    /// En degrés Celsius. Processeur et GPU : la moyenne de leurs capteurs.
    var processeur: Double?, gpu: Double?, stockage: Double?, batterie: Double?
    var ventilateurs: [Ventilateur] = []
    /// Ce que tout le Mac consomme, en watts.
    var watts: Double?
    /// Les programmes qui tiennent le micro ouvert.
    var micro: [pid_t] = []
    struct Ventilateur: Sendable, Equatable { let tours: Double, maximum: Double }
}

actor CapteursDuMac {
    private var lien: io_connect_t = 0
    private var prêt = false
    private var clésProcesseur: [UInt32] = [], clésGPU: [UInt32] = [], clésStockage: [UInt32] = [], clésBatterie: [UInt32] = []
    private var ventilateurs: [(tours: UInt32, maximum: Double)] = []
    /// La taille et le type de chaque clé, demandés une fois : une lecture sur deux en moins.
    private var fiches: [UInt32: (taille: UInt32, type: UInt32)] = [:]

    func relève(degrés: Bool, micro: Bool) -> RelevéDesCapteurs {
        var r = RelevéDesCapteurs()
        if micro { r.micro = Self.quiTientLeMicro() }
        guard degrés else { return r }
        if !prêt { prépare() }
        r.processeur = moyenne(clésProcesseur)
        r.gpu = moyenne(clésGPU)
        r.stockage = moyenne(clésStockage)
        r.batterie = moyenne(clésBatterie)
        r.ventilateurs = ventilateurs.compactMap { v in nombre(v.tours).map { .init(tours: max(0, $0), maximum: v.maximum) } }
        // 500 W : aucun Mac portable n'en approche, un Mac Pro oui, mais au delà la clé dit autre chose.
        r.watts = nombre(Self.code("PSTR")).flatMap { $0 > 0 && $0 < 500 ? $0 : nil }
        return r
    }

    // MARK: Trouver les clés

    private func prépare() {
        prêt = true
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"))
        guard service != 0 else { return }
        defer { IOObjectRelease(service) }
        guard IOServiceOpen(service, mach_task_self_, 0, &lien) == KERN_SUCCESS, let c = octets(Self.code("#KEY")), c.count == 4 else { return }
        let n = c.reduce(UInt32(0)) { $0 << 8 | UInt32($1) }
        guard n < 10_000 else { return }
        for i in 0..<n {
            var e = [UInt8](repeating: 0, count: 80)
            e[42] = 8
            Self.met(&e, 44, i)
            guard let r = appelle(e) else { continue }
            let clé = Self.u32(r, 0), nom = Self.texte(clé)
            guard nom.hasPrefix("T"), let v = nombre(clé), Self.plausible(v) else { continue }
            // Tp, Te, Tf : les cœurs des puces Apple. TC : ceux des Mac Intel, et sur une puce Apple des résumés
            // qu'on n'ajoute pas. Tg : le GPU. TH : le stockage. TB : la batterie.
            switch nom.prefix(2) {
            case "Tp", "Te", "Tf": clésProcesseur.append(clé)
            case "Tg", "TG": clésGPU.append(clé)
            case "TH": clésStockage.append(clé)
            case "TB": clésBatterie.append(clé)
            default: break
            }
        }
        if clésProcesseur.isEmpty { clésProcesseur = ["TC0P", "TC0D", "TC0E", "TC0F"].map(Self.code).filter { nombre($0).map(Self.plausible) ?? false } }
        let combien = Int(nombre(Self.code("FNum")) ?? 0)
        // 10 : un Mac Pro en a quatre.
        for i in 0..<max(0, min(combien, 10)) where nombre(Self.code("F\(i)Ac")) != nil {
            ventilateurs.append((Self.code("F\(i)Ac"), nombre(Self.code("F\(i)Mx")) ?? 0))
        }
    }

    private static func plausible(_ v: Double) -> Bool { v > 10 && v < 125 }

    private func moyenne(_ clés: [UInt32]) -> Double? {
        let v = clés.compactMap(nombre).filter(Self.plausible)
        return v.isEmpty ? nil : v.reduce(0, +) / Double(v.count)
    }

    // MARK: Parler à AppleSMC

    // Un message de 80 octets : la clé en 0, la taille en 28, le type en 32, le résultat en 40, l'ordre en 42 (5 lire,
    // 8 la clé numéro n, 9 sa fiche), un nombre en 44, la valeur à partir de 48.
    private func appelle(_ e: [UInt8]) -> [UInt8]? {
        var s = [UInt8](repeating: 0, count: 80), n = 80
        // 2 : l'entrée du pilote qui prend ce message.
        return lien != 0 && IOConnectCallStructMethod(lien, 2, e, 80, &s, &n) == KERN_SUCCESS && n == 80 && s[40] == 0 ? s : nil
    }

    private func fiche(_ clé: UInt32) -> (taille: UInt32, type: UInt32)? {
        if let f = fiches[clé] { return f }
        var e = [UInt8](repeating: 0, count: 80)
        Self.met(&e, 0, clé)
        e[42] = 9
        guard let r = appelle(e) else { return nil }
        let f = (Self.u32(r, 28), Self.u32(r, 32))
        guard f.0 > 0, f.0 <= 32 else { return nil }
        fiches[clé] = f
        return f
    }

    private func octets(_ clé: UInt32) -> [UInt8]? {
        guard let f = fiche(clé) else { return nil }
        var e = [UInt8](repeating: 0, count: 80)
        Self.met(&e, 0, clé)
        Self.met(&e, 28, f.taille)
        e[42] = 5
        return appelle(e).map { Array($0[48..<48 + Int(f.taille)]) }
    }

    private func nombre(_ clé: UInt32) -> Double? {
        guard let f = fiche(clé), let o = octets(clé) else { return nil }
        let v: Double? = switch (Self.texte(f.type), o.count) {
        case ("flt ", 4): Double(Float(bitPattern: Self.u32(o, 0)))
        case ("ui8 ", 1): Double(o[0])
        case ("ui16", 2): Double(UInt16(o[0]) << 8 | UInt16(o[1]))
        // Les Mac Intel : degrés et tours en virgule fixe.
        case ("sp78", 2): Double(Int16(bitPattern: UInt16(o[0]) << 8 | UInt16(o[1]))) / 256
        case ("fpe2", 2): Double(UInt16(o[0]) << 8 | UInt16(o[1])) / 4
        default: nil
        }
        return v.flatMap { $0.isFinite ? $0 : nil }
    }

    private static func code(_ x: String) -> UInt32 { x.utf8.reduce(0) { $0 << 8 | UInt32($1) } }
    private static func texte(_ x: UInt32) -> String { String(decoding: [24, 16, 8, 0].map { UInt8(x >> $0 & 255) }, as: UTF8.self) }
    private static func u32(_ b: [UInt8], _ i: Int) -> UInt32 { (0..<4).reduce(UInt32(0)) { $0 | UInt32(b[i + $1]) << (8 * UInt32($1)) } }
    private static func met(_ b: inout [UInt8], _ i: Int, _ v: UInt32) { for j in 0..<4 { b[i + j] = UInt8(v >> (8 * UInt32(j)) & 255) } }

    // MARK: Le micro

    /// Les programmes qui enregistrent, par CoreAudio : public, sans autorisation, et sans ouvrir le micro.
    private static func quiTientLeMicro() -> [pid_t] {
        func lis<T: BitwiseCopyable>(_ o: AudioObjectID, _ s: AudioObjectPropertySelector, _ départ: T) -> T? {
            var a = AudioObjectPropertyAddress(mSelector: s, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
            var n = UInt32(MemoryLayout<T>.size), v = départ
            return AudioObjectGetPropertyData(o, &a, 0, nil, &n, &v) == noErr ? v : nil
        }
        var a = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyProcessObjectList, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        let système = AudioObjectID(kAudioObjectSystemObject)
        var n: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(système, &a, 0, nil, &n) == noErr, n > 0 else { return [] }
        var l = [AudioObjectID](repeating: 0, count: Int(n) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(système, &a, 0, nil, &n, &l) == noErr else { return [] }
        return l.prefix(Int(n) / MemoryLayout<AudioObjectID>.size).filter { (lis($0, kAudioProcessPropertyIsRunningInput, UInt32(0)) ?? 0) != 0 }
            .compactMap { lis($0, kAudioProcessPropertyPID, pid_t(0)) }
    }
}
