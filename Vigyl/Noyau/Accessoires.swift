//  Accessoires.swift
//  Vigyl
//
//  LA FONCTION N'EST PAS DOCUMENTÉE (`IOPSCopyPowerSourcesByType`, la publique ne rend que la batterie du Mac). Cherchée
//  par son nom : si Apple la retire, la liste est vide et rien ne casse.
//
//  Un accessoire éteint disparaît de macOS. Vigyl garde son dernier pourcentage, pâle et daté : c'est celui qu'on veut
//  connaître avant de sortir. L'iPhone, l'iPad et l'Apple Watch passent par `MobilesApple`.

import Foundation
import IOKit.ps

struct Accessoire: Identifiable, Codable, Equatable, Sendable {
    enum Genre: String, Codable, Sendable { case boîtier, écouteurs, souris, clavier, pavé, manette, iphone, ipad, montre, autre }
    enum Côté: String, Codable, Sendable { case gauche, droite }
    let id: String, nom: String
    let genre: Genre
    /// L'oreillette, quand macOS les donne séparées.
    var côté: Côté?
    var pourCent: Int
    var enCharge: Bool
    var vu: Date

    /// « AirPods Pro, gauche » : dans les listes, où les deux portent le même nom.
    var nomComplet: String {
        switch côté {
        case .gauche: String(localized: "\(nom), gauche", comment: "Accessoires, une oreillette ; le nom de l'appareil")
        case .droite: String(localized: "\(nom), droite", comment: "Accessoires, une oreillette ; le nom de l'appareil")
        case nil: nom
        }
    }

    /// « gauche, 80% », ou « gauche, vu hier » : sous le nom, où les deux oreillettes portent le même.
    func précision(là: Bool) -> String {
        let c: String? = switch côté {
        case .gauche: String(localized: "gauche", comment: "Accessoires, l'oreillette gauche")
        case .droite: String(localized: "droite", comment: "Accessoires, l'oreillette droite")
        case nil: nil
        }
        return [c, là ? "\(pourCent)%" : String(localized: "vu \(vu.formatted(.relative(presentation: .named).locale(Langue.locale)))", comment: "Accessoires ; un moment, comme il y a 2 heures")].compactMap { $0 }.joined(separator: ", ")
    }

    var mobile: Bool { [.iphone, .ipad, .montre].contains(genre) }

    /// Le mot au-dessus du pourcentage, dans la barre.
    var sigle: String {
        let airpods = nom.localizedCaseInsensitiveContains("AirPods")
        return switch genre {
        case .boîtier: String(localized: "BOÎTIER", comment: "Barre de menus, étiquette en capitales au-dessus d'une valeur, 7 lettres au plus")
        case .écouteurs: airpods ? (côté == nil ? "AIRPODS" : "AIRPOD") : String(localized: "AUDIO", comment: "Barre de menus, étiquette en capitales au-dessus d'une valeur, 7 lettres au plus")
        case .souris: String(localized: "SOURIS", comment: "Barre de menus, étiquette en capitales au-dessus d'une valeur, 7 lettres au plus")
        case .clavier: String(localized: "CLAVIER", comment: "Barre de menus, étiquette en capitales au-dessus d'une valeur, 7 lettres au plus")
        case .pavé: String(localized: "PAVÉ", comment: "Barre de menus, étiquette en capitales au-dessus d'une valeur, 7 lettres au plus")
        case .manette: String(localized: "MANETTE", comment: "Barre de menus, étiquette en capitales au-dessus d'une valeur, 7 lettres au plus")
        case .iphone: "IPHONE"
        case .ipad: "IPAD"
        case .montre: String(localized: "MONTRE", comment: "Barre de menus, étiquette en capitales au-dessus d'une valeur, 7 lettres au plus")
        case .autre: String(localized: "BATTERIE", comment: "Barre de menus, étiquette en capitales au-dessus d'une valeur, 7 lettres au plus")
        }
    }

    var symbole: String {
        let pro = nom.localizedCaseInsensitiveContains("AirPods Pro"), max = nom.localizedCaseInsensitiveContains("AirPods Max"), airpods = nom.localizedCaseInsensitiveContains("AirPods")
        return switch genre {
        case .boîtier: pro ? "airpodspro.chargingcase.wireless.fill" : airpods ? "airpods.chargingcase.fill" : "earbuds.case.fill"
        case .écouteurs where côté == .gauche && airpods: pro ? "airpodpro.left" : "airpod.left"
        case .écouteurs where côté == .droite && airpods: pro ? "airpodpro.right" : "airpod.right"
        case .écouteurs: pro ? "airpodspro" : max ? "airpodsmax" : airpods ? "airpods" : "headphones"
        case .souris: "computermouse.fill"
        case .clavier: "keyboard.fill"
        case .pavé: "rectangle.and.hand.point.up.left.fill"
        case .manette: "gamecontroller.fill"
        case .iphone: "iphone"
        case .ipad: "ipad"
        case .montre: "applewatch"
        case .autre: "battery.75percent"
        }
    }
}

@MainActor @Observable final class Accessoires {
    static let partagé = Accessoires()

    /// Tous ceux que Vigyl a vus, avec leur dernier pourcentage.
    private(set) var connus: [Accessoire]
    /// Ceux que macOS voit en ce moment.
    private(set) var présents: Set<String> = []
    /// Celui de la barre ; nil : le plus bas de ceux qui sont là.
    private(set) var choisi: String? = UserDefaults.standard.string(forKey: cléChoisi)
    /// Un iPhone ou un iPad au bout du câble, que Vigyl pourrait aussi lire par le Wi-Fi.
    private(set) var sansFil: MobilesApple.SansFil?
    private(set) var écartés: Set<String> = Set(UserDefaults.standard.stringArray(forKey: cléÉcartés) ?? [])

    private static let cléConnus = "accessoiresVus", cléChoisi = "accessoirePrincipal", cléÉcartés = "accessoiresÉcartés"
    @ObservationIgnored private var lecture: Date?
    @ObservationIgnored private var gardé: Date?
    @ObservationIgnored private var tracé = false
    /// Depuis quand le dernier chiffre crédible est gardé, par accessoire (voir `retiens`).
    @ObservationIgnored private var retenues: [String: Date] = [:]
    @ObservationIgnored private var mobiles = false

    private init() {
        let l = UserDefaults.standard.data(forKey: Self.cléConnus).flatMap { try? JSONDecoder().decode([Accessoire].self, from: $0) } ?? []
        // 90 jours sans le voir : vendu, perdu ou renommé.
        connus = l.filter { $0.vu.timeIntervalSinceNow > -90 * 86_400 }
    }

    // MARK: Ce qu'on montre

    var montrés: [Accessoire] {
        connus.filter { !écartés.contains($0.id) }.sorted { a, b in
            let (x, y) = (présents.contains(a.id), présents.contains(b.id))
            return x != y ? x : x ? Self.avant(a, b) : a.vu != b.vu ? a.vu > b.vu : Self.avant(a, b)
        }
    }
    /// Tous, écartés compris, dans un ordre qui ne bouge pas : un choix ne doit pas se déplacer sous la souris.
    var rangés: [Accessoire] { connus.sorted { $0.nom == $1.nom && $0.côté == nil ? $0.genre.rawValue < $1.genre.rawValue : Self.avant($0, $1) } }
    var principal: Accessoire? {
        let l = montrés
        return l.first { $0.id == choisi } ?? l.filter { présents.contains($0.id) }.min { $0.pourCent < $1.pourCent }
    }
    /// Par nom, l'oreillette gauche avant la droite, dans toutes les langues.
    private static func avant(_ a: Accessoire, _ b: Accessoire) -> Bool {
        a.nom == b.nom && a.côté != nil && b.côté != nil ? a.côté == .gauche && b.côté == .droite : a.nom.localizedStandardCompare(b.nom) == .orderedAscending
    }
    func estLà(_ a: Accessoire) -> Bool { présents.contains(a.id) }

    func choisis(_ id: String?) {
        choisi = id
        UserDefaults.standard.set(id, forKey: Self.cléChoisi)
        // Le montrer dans la barre, c'est aussi le vouloir dans la liste.
        if let id, écartés.contains(id) { montre(id, true) }
    }
    func montre(_ id: String, _ oui: Bool) {
        if oui { écartés.remove(id) } else { écartés.insert(id); if choisi == id { choisis(nil) } }
        UserDefaults.standard.set(écartés.sorted(), forKey: Self.cléÉcartés)
    }

    // MARK: Lire

    /// Toutes les 10 s au plus : un pourcentage bouge en minutes.
    func relève(trace: @escaping @MainActor (String) -> Void) {
        #if DEBUG
        if MacFictif.actif { return }
        #endif
        guard lecture.map({ -$0.timeIntervalSinceNow >= 10 }) ?? true else { return }
        lecture = Date()
        if !mobiles {
            mobiles = true
            MobilesApple.partagé.démarre({ l in Task { @MainActor in Accessoires.partagé.reçois(l) } }, propose: { s in Task { @MainActor in Accessoires.partagé.sansFil = s } },
                                         trace: { t in Task { @MainActor in trace(t) } })
        }
        // Un iPhone, un iPad ou une montre lus il y a moins de 15 minutes sont là : trois lectures de 5 minutes.
        let lus = Self.lis().map { a in
            guard let avant = connus.first(where: { $0.id == a.id }) else { return a }
            let depuis = retenues[a.id], (b, r) = Self.retiens(avant, a, depuis: depuis)
            retenues[a.id] = r
            // Des chiffres, jamais le nom de l'appareil.
            if depuis == nil, r != nil { trace(String(localized: "accessoires : \(a.pourCent) % annoncés au branchement, \(avant.pourCent) % gardés le temps que l'appareil se recalcule", comment: "Texte de Vigyl : trace, constat ou notification")) }
            return b
        }, ids = Set(lus.map(\.id)).union(connus.filter { $0.mobile && $0.vu.timeIntervalSinceNow > -900 }.map(\.id))
        var l = connus
        // Vues ensemble avant d'être séparées (la première version ne gardait qu'une ligne) : elle s'en va.
        for a in lus where a.côté != nil { l.removeAll { $0.côté == nil && a.id == "\($0.id).\(a.côté!.rawValue)" } }
        for a in lus { if let i = l.firstIndex(where: { $0.id == a.id }) { l[i] = a } else { l.append(a) } }
        func sansDate(_ l: [Accessoire]) -> [Accessoire] { l.map { var a = $0; a.vu = .distantPast; return a } }
        // Gardé quand un chiffre change, ou que quelqu'un part ; sinon toutes les 5 minutes, pour la date.
        if !lus.isEmpty || !présents.isEmpty, sansDate(l) != sansDate(connus) || ids != présents || -(gardé ?? .distantPast).timeIntervalSinceNow > 300 {
            gardé = Date()
            UserDefaults.standard.set(try? JSONEncoder().encode(l), forKey: Self.cléConnus)
        }
        if l != connus { connus = l }
        if ids != présents { présents = ids }
        if !tracé { tracé = true; trace(String(localized: "accessoires : \(lus.count) avec une batterie", comment: "Texte de Vigyl : trace, constat ou notification")) }
    }

    /// 2 points : un seul est un arrondi. 30 minutes : au delà, l'appareil a pu se vider pour de vrai sans être vu.
    /// 15 minutes : trois fois ce qu'il aurait fallu ici ; après, c'est l'ancien chiffre qui était faux, le nouveau passe.
    nonisolated static func retiens(_ avant: Accessoire, _ lu: Accessoire, depuis: Date?) -> (Accessoire, Date?) {
        guard lu.pourCent < avant.pourCent else { return (lu, nil) }
        let neuve = lu.enCharge && avant.pourCent - lu.pourCent >= 2 && lu.vu.timeIntervalSince(avant.vu) < 1_800
        guard let d = depuis ?? (neuve ? lu.vu : nil), lu.vu.timeIntervalSince(d) < 900 else { return (lu, nil) }
        var a = lu
        a.pourCent = avant.pourCent
        return (a, d)
    }

    /// Ce que l'iPhone, l'iPad ou la montre viennent de dire.
    func reçois(_ l: [MobilesApple.Relevé]) {
        var c = connus
        for r in l {
            let a = Accessoire(id: r.id, nom: r.nom, genre: r.genre, pourCent: r.pourCent, enCharge: r.enCharge, vu: Date())
            if let i = c.firstIndex(where: { $0.id == a.id }) { c[i] = a } else { c.append(a) }
        }
        connus = c
        présents.formUnion(l.map(\.id))
        UserDefaults.standard.set(try? JSONEncoder().encode(c), forKey: Self.cléConnus)
    }

    private nonisolated static let sources: (@convention(c) (Int32) -> Unmanaged<CFTypeRef>?)? = {
        // -2 : RTLD_DEFAULT, les fonctions déjà chargées.
        dlsym(UnsafeMutableRawPointer(bitPattern: -2), "IOPSCopyPowerSourcesByType").map { unsafeBitCast($0, to: (@convention(c) (Int32) -> Unmanaged<CFTypeRef>?).self) }
    }()

    nonisolated static func lis() -> [Accessoire] {
        // 4 : les accessoires seuls (lu en essayant 0 à 5 ; 0 y ajoute la batterie du Mac).
        guard let info = sources?(4)?.takeRetainedValue(), let liste = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return [] }
        return range(liste.compactMap { IOPSGetPowerSourceDescription(info, $0)?.takeUnretainedValue() as? [String: Any] })
    }

    /// Des descriptions de macOS aux accessoires. Séparé pour se vérifier.
    nonisolated static func range(_ descriptions: [[String: Any]], à date: Date = Date()) -> [Accessoire] {
        var l: [Accessoire] = []
        for d in descriptions {
            guard let nom = d[kIOPSNameKey] as? String else { continue }
            let genre = genre(d["Accessory Category"] as? String ?? "")
            let base = "\(d["Vendor ID"] as? Int ?? 0).\(d["Product ID"] as? Int ?? 0).\(genre.rawValue).\(nom)"
            func ajoute(_ x: [String: Any]) {
                guard let c = x[kIOPSCurrentCapacityKey] as? Int, let m = x[kIOPSMaxCapacityKey] as? Int, m > 0 else { return }
                let côté: Accessoire.Côté? = switch x["Part Identifier"] as? String { case "Left": .gauche; case "Right": .droite; default: nil }
                let a = Accessoire(id: côté.map { "\(base).\($0.rawValue)" } ?? base, nom: nom, genre: genre, côté: côté,
                                   pourCent: min(100, c * 100 / m), enCharge: x[kIOPSIsChargingKey] as? Bool ?? false, vu: date)
                if !l.contains(where: { $0.id == a.id }) { l.append(a) }
            }
            let parties = (d["Combined Parts"] as? [[String: Any]] ?? []).filter { ["Left", "Right"].contains($0["Part Identifier"] as? String) }
            if parties.isEmpty { ajoute(d) } else { parties.forEach(ajoute) }
        }
        return l
    }

    private nonisolated static func genre(_ c: String) -> Accessoire.Genre {
        let c = c.lowercased()
        if c.contains("case") { return .boîtier }
        if c.contains("head") || c.contains("ear") || c.contains("speaker") || c.contains("audio") { return .écouteurs }
        if c.contains("mouse") { return .souris }
        if c.contains("keyboard") { return .clavier }
        if c.contains("trackpad") { return .pavé }
        if c.contains("game") { return .manette }
        return .autre
    }

    #if DEBUG
    func écartePourLaVitrine(_ id: String) { écartés.insert(id) }
    func montreLeMacFictif(_ l: [Accessoire], présents p: Set<String>, choisi c: String?, sansFil s: MobilesApple.SansFil? = nil) { (connus, présents, choisi, écartés, sansFil) = (l, p, c, [], s) }
    #endif
}
