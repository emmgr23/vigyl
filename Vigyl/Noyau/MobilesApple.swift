//  MobilesApple.swift
//  Vigyl
//
//  LE CHEMIN DU FINDER : `MobileDevice`, la bibliothèque privée qui lui montre un iPhone branché. L'appareil répond s'il
//  fait confiance à ce Mac : par le câble, par le Wi-Fi quand « Afficher cet appareil en Wi-Fi » est coché, ou sans rien
//  de tout ça quand il est appairé avec Xcode. La montre s'annonce elle même, ou répond à travers son iPhone (service
//  `com.apple.companion_proxy`). Vigyl ne lit que le nom, le modèle et la batterie. MESURÉ le 26 décembre 2026, sans câble :
//  iPhone 80 %, montre 99 %, iPad 100 %, les trois en moins de 5 s.
//
//  Tout est cherché par son nom : si Apple retire une fonction, aucun appareil ne s'ajoute et le reste du widget continue.

import Foundation

nonisolated final class MobilesApple: @unchecked Sendable {
    static let partagé = MobilesApple()

    struct Relevé: Sendable, Equatable { let id: String, nom: String, genre: Accessoire.Genre, pourCent: Int, enCharge: Bool }
    /// Un appareil au bout du câble que le Mac ne lit pas encore par le Wi-Fi.
    struct SansFil: Sendable, Equatable { let id: String, nom: String }

    private typealias Simple = @convention(c) (AnyObject) -> Int32
    private typealias Valeur = @convention(c) (AnyObject, CFString?, CFString) -> Unmanaged<CFTypeRef>?
    private typealias Pose = @convention(c) (AnyObject, CFString?, CFString, CFTypeRef) -> Int32
    private typealias Identité = @convention(c) (AnyObject) -> Unmanaged<CFString>?
    private typealias Rappel = @convention(c) (UnsafeRawPointer, UnsafeMutableRawPointer?) -> Void
    private typealias Abonne = @convention(c) (Rappel, UInt32, UInt32, UnsafeMutableRawPointer?, UnsafeMutablePointer<UnsafeMutableRawPointer?>) -> Int32
    private typealias AbonneAvec = @convention(c) (Rappel, UInt32, UInt32, UnsafeMutableRawPointer?, UnsafeMutablePointer<UnsafeMutableRawPointer?>, CFDictionary) -> Int32
    private typealias Service = @convention(c) (AnyObject, CFString, CFDictionary?, UnsafeMutablePointer<Unmanaged<AnyObject>?>) -> Int32
    private typealias Octets = @convention(c) (AnyObject, UnsafeMutableRawPointer, Int) -> Int

    private struct Fonctions {
        let connecte, sépare, apparié, valide, ouvre, ferme, interface, prise: Simple
        let valeur: Valeur, pose: Pose, identité: Identité, abonne: Abonne, service: Service, envoie: Octets, reçoit: Octets, coupe: Simple
        let abonneAvec: AbonneAvec?
        init?() {
            guard let h = dlopen("/System/Library/PrivateFrameworks/MobileDevice.framework/MobileDevice", RTLD_NOW) else { return nil }
            func f<T>(_ n: String, _ t: T.Type) -> T? { dlsym(h, n).map { unsafeBitCast($0, to: t) } }
            guard let a = f("AMDeviceConnect", Simple.self), let b = f("AMDeviceDisconnect", Simple.self), let c = f("AMDeviceIsPaired", Simple.self),
                  let d = f("AMDeviceValidatePairing", Simple.self), let e = f("AMDeviceStartSession", Simple.self), let g = f("AMDeviceStopSession", Simple.self),
                  let i = f("AMDeviceGetInterfaceType", Simple.self), let j = f("AMDServiceConnectionGetSocket", Simple.self), let k = f("AMDeviceCopyValue", Valeur.self),
                  let l = f("AMDeviceSetValue", Pose.self), let m = f("AMDeviceCopyDeviceIdentifier", Identité.self), let n = f("AMDeviceNotificationSubscribe", Abonne.self),
                  let o = f("AMDeviceSecureStartService", Service.self), let p = f("AMDServiceConnectionSend", Octets.self), let q = f("AMDServiceConnectionReceive", Octets.self),
                  let r = f("AMDServiceConnectionInvalidate", Simple.self) else { return nil }
            (connecte, sépare, apparié, valide, ouvre, ferme, interface, prise, valeur, pose, identité, abonne, service, envoie, reçoit, coupe) = (a, b, c, d, e, g, i, j, k, l, m, n, o, p, q, r)
            abonneAvec = f("AMDeviceNotificationSubscribeWithOptions", AbonneAvec.self)
        }
    }

    /// Tout ce qui suit ne se touche que dans cette file : une connexion peut attendre plusieurs secondes.
    private let file = DispatchQueue(label: "com.emm.Vigyl.mobiles", qos: .utility)
    private var f: Fonctions?
    private var appareils: [String: AnyObject] = [:]
    private var essayé: [String: Date] = [:], lu: [String: Date] = [:]
    private var dit: Set<String> = []
    private var minuterie: DispatchSourceTimer?
    private var abonnement: UnsafeMutableRawPointer?
    private var rends: @Sendable ([Relevé]) -> Void = { _ in }
    private var propose: @Sendable (SansFil?) -> Void = { _ in }
    private var trace: @Sendable (String) -> Void = { _ in }

    /// Une fois. Appelé de l'acteur principal : c'est sa boucle qui reçoit les annonces.
    @MainActor func démarre(_ rends: @escaping @Sendable ([Relevé]) -> Void, propose: @escaping @Sendable (SansFil?) -> Void, trace: @escaping @Sendable (String) -> Void) {
        guard let f = Fonctions() else { return trace(String(localized: "accessoires : iPhone et iPad illisibles sur cette version de macOS", comment: "Texte de Vigyl : trace, constat ou notification")) }
        file.async { (self.f, self.rends, self.propose, self.trace) = (f, rends, propose, trace) }
        let rappel: Rappel = { info, _ in
            // L'appareil, puis le message : 1 il arrive, 2 il part.
            guard let p = info.load(as: UnsafeRawPointer?.self) else { return }
            let message = info.load(fromByteOffset: 8, as: UInt32.self)
            nonisolated(unsafe) let d = Unmanaged<AnyObject>.fromOpaque(p).takeUnretainedValue()
            let m = MobilesApple.partagé
            m.file.async { if message == 1 { m.arrive(d) } else if message == 2 { m.part(d) } }
        }
        let options = ["NotificationOptionEnableRemoteXPC": true, "NotificationOptionEnableUSBMux": true, "NotificationOptionSearchForPairedDevices": true] as CFDictionary
        if f.abonneAvec?(rappel, 0, 0, nil, &abonnement, options) != 0 { _ = f.abonne(rappel, 0, 0, nil, &abonnement) }
        file.async {
            let t = DispatchSource.makeTimerSource(queue: self.file)
            t.schedule(deadline: .now() + 300, repeating: 300, leeway: .seconds(30))
            t.setEventHandler { MobilesApple.partagé.relisTout() }
            t.resume()
            self.minuterie = t
        }
    }

    private func clé(_ d: AnyObject) -> (id: String, clé: String)? {
        guard let f, let id = f.identité(d)?.takeRetainedValue() as String? else { return nil }
        return (id, "\(id)|\(f.interface(d))")
    }
    private func arrive(_ d: AnyObject) {
        guard let c = clé(d) else { return }
        appareils[c.clé] = d
        essaie(c.id, d)
    }
    private func part(_ d: AnyObject) {
        guard let f, let c = clé(d) else { return }
        appareils[c.clé] = nil
        if f.interface(d) == 1 { propose(nil) }
    }
    private func relisTout() {
        // Le câble (1) avant le Wi-Fi (2) : les clés finissent par ce chiffre.
        for (k, d) in appareils.sorted(by: { $0.key.last! < $1.key.last! }) { essaie(String(k.dropLast(2)), d) }
    }

    private func essaie(_ id: String, _ d: AnyObject) {
        guard let f else { return }
        let câble = f.interface(d) == 1, maintenant = Date()
        // 290 s : la minuterie de 5 minutes ne doit pas tomber juste avant.
        if !câble, let l = lu[id], maintenant.timeIntervalSince(l) < 290 { return }
        if !câble, let e = essayé[id], maintenant.timeIntervalSince(e) < 30 { return }
        essayé[id] = maintenant
        let moyen = câble ? String(localized: "le câble", comment: "Mot d'une trace") : String(localized: "le Wi-Fi", comment: "Mot d'une trace")
        func v(_ domaine: String?, _ k: String) -> Any? { f.valeur(d, domaine as CFString?, k as CFString)?.takeRetainedValue() }
        func compte(_ r: [Relevé], _ classe: String) {
            lu[id] = maintenant
            une(String(localized: "accessoires : \(classe) lu par \(moyen), \(r.count { $0.genre == .montre }) montres", comment: "Texte de Vigyl : trace, constat ou notification"))
            rends(r)
        }
        // Une fois par lancement et par cas : un appareil qui dort en ferait une toutes les 30 s.
        func une(_ t: String) { if dit.insert("\(id)\(t)").inserted { trace(t) } }
        func code(_ r: Int32) -> String { String(UInt32(bitPattern: r), radix: 16) }

        var r = f.connecte(d)
        guard r == 0 else { return une(String(localized: "accessoires : un appareil annoncé par \(moyen) ne répond pas (\(code(r)))", comment: "Texte de Vigyl : trace, constat ou notification")) }
        defer { _ = f.sépare(d) }
        // LA MONTRE (interface 3) : elle dit sa batterie sans session, et refuse d'en ouvrir une (e800001c, mesuré).
        if f.interface(d) == 3 {
            guard v(nil, "DeviceClass") as? String == "Watch", let c = v("com.apple.mobile.battery", "BatteryCurrentCapacity") as? Int else {
                return une(String(localized: "accessoires : un appareil derrière l'iPhone ne dit pas sa batterie", comment: "Texte de Vigyl : trace, constat ou notification"))
            }
            return compte([Relevé(id: id, nom: v(nil, "DeviceName") as? String ?? "Apple Watch", genre: .montre, pourCent: c, enCharge: v("com.apple.mobile.battery", "BatteryIsCharging") as? Bool ?? false)], "Watch")
        }
        guard f.apparié(d) != 0 else { return une(String(localized: "accessoires : un appareil par \(moyen) ne fait pas encore confiance à ce Mac", comment: "Texte de Vigyl : trace, constat ou notification")) }
        r = f.valide(d)
        if r == 0 { r = f.ouvre(d) }
        guard r == 0 else { return une(String(localized: "accessoires : un appareil par \(moyen) refuse la session (\(code(r)))", comment: "Texte de Vigyl : trace, constat ou notification")) }
        defer { _ = f.ferme(d) }

        let classe = v(nil, "DeviceClass") as? String ?? "", nom = v(nil, "DeviceName") as? String ?? classe
        guard let charge = v("com.apple.mobile.battery", "BatteryCurrentCapacity") as? Int else {
            // Session ouverte puis plus rien, pas même son genre : il s'est rendormi (vu sur l'iPad). On réessaie dans 30 s.
            return classe.isEmpty ? une(String(localized: "accessoires : un appareil par \(moyen) s'est rendormi avant de répondre", comment: "Texte de Vigyl : trace, constat ou notification")) : une(String(localized: "accessoires : \(classe) lu par \(moyen), sans batterie", comment: "Texte de Vigyl : trace, constat ou notification"))
        }
        var relevés = [Relevé(id: id, nom: nom, genre: classe == "iPad" ? .ipad : .iphone, pourCent: charge, enCharge: v("com.apple.mobile.battery", "BatteryIsCharging") as? Bool ?? false)]
        if classe == "iPhone" { relevés += montres(d, f) }
        compte(relevés, classe)
        if câble { propose(v("com.apple.mobile.wireless_lockdown", "EnableWifiConnections") as? Bool == true ? nil : SansFil(id: id, nom: nom)) }
    }

    func liSansCâble(_ s: SansFil) {
        file.async { [self] in
            guard let f, let d = appareils["\(s.id)|1"], f.connecte(d) == 0 else { return trace(String(localized: "accessoires : lecture par le Wi-Fi demandée, l'appareil n'est plus au bout du câble", comment: "Texte de Vigyl : trace, constat ou notification")) }
            defer { _ = f.sépare(d) }
            guard f.valide(d) == 0, f.ouvre(d) == 0 else { return }
            defer { _ = f.ferme(d) }
            let r = f.pose(d, "com.apple.mobile.wireless_lockdown" as CFString, "EnableWifiConnections" as CFString, kCFBooleanTrue)
            trace(r == 0 ? String(localized: "accessoires : lecture par le Wi-Fi activée", comment: "Texte de Vigyl : trace, constat ou notification")
                         : String(localized: "accessoires : lecture par le Wi-Fi refusée (\(String(UInt32(bitPattern: r), radix: 16)))", comment: "Texte de Vigyl : trace, constat ou notification"))
            if r == 0 { propose(nil) }
        }
    }

    // MARK: La montre, à travers l'iPhone

    private func montres(_ d: AnyObject, _ f: Fonctions) -> [Relevé] {
        // UNE CONNEXION PAR QUESTION : le service répond une fois puis se tait (mesuré, la deuxième réponse était vide).
        func question(_ q: [String: String]) -> [String: Any]? {
            var c: Unmanaged<AnyObject>?
            guard f.service(d, "com.apple.companion_proxy" as CFString, nil, &c) == 0, let canal = c?.takeRetainedValue() else { return nil }
            defer { _ = f.coupe(canal) }
            // 8 s : sans limite, une montre hors de portée bloquerait la file.
            var limite = timeval(tv_sec: 8, tv_usec: 0)
            setsockopt(f.prise(canal), SOL_SOCKET, SO_RCVTIMEO, &limite, socklen_t(MemoryLayout<timeval>.size))
            return demande(q, canal, f)
        }
        return (question(["Command": "GetDeviceRegistry"])?["PairedDevicesArray"] as? [String] ?? []).compactMap { m in
            func v(_ k: String) -> Any? {
                (question(["Command": "GetValueFromRegistry", "GetValueGizmoUDIDKey": m, "GetValueKeyKey": k])?["RetrievedValueDictionary"] as? [String: Any])?[k]
            }
            guard let charge = v("BatteryCurrentCapacity") as? Int else { return nil }
            return Relevé(id: m, nom: v("DeviceName") as? String ?? "Apple Watch", genre: .montre, pourCent: charge, enCharge: v("BatteryIsCharging") as? Bool ?? false)
        }
    }

    /// Une question, une réponse : la longueur sur 4 octets, le plus fort d'abord, puis une liste de propriétés.
    private func demande(_ q: [String: String], _ canal: AnyObject, _ f: Fonctions) -> [String: Any]? {
        guard let corps = try? PropertyListSerialization.data(fromPropertyList: q, format: .xml, options: 0) else { return nil }
        var paquet = withUnsafeBytes(of: UInt32(corps.count).bigEndian) { Data($0) } + corps
        let total = paquet.count
        guard paquet.withUnsafeMutableBytes({ f.envoie(canal, $0.baseAddress!, total) }) == total else { return nil }
        func lis(_ n: Int) -> Data? {
            var d = Data(count: n), fait = 0
            while fait < n {
                let r = d.withUnsafeMutableBytes { f.reçoit(canal, $0.baseAddress! + fait, n - fait) }
                guard r > 0 else { return nil }
                fait += r
            }
            return d
        }
        // 1 Mo : une réponse fait quelques centaines d'octets.
        guard let t = lis(4).map({ $0.reduce(0) { $0 << 8 | Int($1) } }), t > 0, t < 1_048_576, let r = lis(t) else { return nil }
        return try? PropertyListSerialization.propertyList(from: r, format: nil) as? [String: Any]
    }
}
