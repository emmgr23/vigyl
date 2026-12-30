//  IcôneDuMicro.swift
//  Vigyl
//
//  RIEN À DÉFAIRE : macOS rend tout dès que Vigyl s'arrête, même d'un coup. La bêta 1 de 27.4 refuse ce mode aux
//  autres apps que celles d'Apple : Vigyl le dit et n'insiste pas.

import AppKit
import CoreAudio
import CoreMediaIO

@MainActor @Observable final class IcôneDuMicro {
    static let partagé = IcôneDuMicro()
    /// Sa place dans les lignes de `IcônesDeLaBarre`. Pas un identifiant d'app : la liste de macOS ne le voit jamais.
    nonisolated static let id = "vigyl.micro"

    private(set) var choix = IcônesDeLaBarre.Choix(rawValue: UserDefaults.standard.string(forKey: clé) ?? "") ?? .visible
    /// Les apps qui tiennent le micro en ce moment, par identifiant.
    private(set) var écoutent: [String] = []
    private(set) var cachée = false
    /// macOS a dit non : version trop récente, ou fonction disparue.
    private(set) var refusée = false

    private static let clé = "barreMicro"
    @ObservationIgnored private var trace: (String) -> Void = { _ in }
    @ObservationIgnored private var oreille: OreilleDuMicro?
    @ObservationIgnored private var garde: Task<Void, Never>?
    @ObservationIgnored private var visite: Task<Void, Never>?
    @ObservationIgnored private var restriction: AnyObject?
    @ObservationIgnored private var dite = false
    @ObservationIgnored private var lancements: NSObjectProtocol?

    /// Vrai quand macOS montre l'ancienne icône et pas la pastille noire. Lu une fois : le changer demande de redémarrer.
    let existe: Bool = {
        #if DEBUG
        if MacFictif.actif { return true }
        #endif
        let d = NSDictionary(contentsOfFile: "/Library/Preferences/FeatureFlags/Domain/ControlCenter.plist")
        return (d?["AVLiveActivity"] as? [String: Any])?["Enabled"] as? Bool == false
    }()

    /// Son nom, et qui écoute.
    var nom: String {
        écoutent.isEmpty ? String(localized: "Micro, personne n'écoute", comment: "Barre de menus, icône du micro")
            : String(localized: "Micro, utilisé par \(écoutent.map { $0.hasPrefix("/") ? ($0 as NSString).lastPathComponent : NomApplication.nom(pour: $0) }.formatted(.list(type: .and)))", comment: "Barre de menus, icône du micro ; des noms d'apps")
    }

    func démarre(trace: @escaping (String) -> Void) {
        self.trace = trace
        réveille()
    }

    func choisis(_ c: IcônesDeLaBarre.Choix) {
        choix = c
        UserDefaults.standard.set(c.rawValue, forKey: Self.clé)
        trace(c == .visible ? String(localized: "barre de menus : icône du micro laissée dans la barre", comment: "Texte de Vigyl : trace, constat ou notification")
                            : String(localized: "barre de menus : icône du micro à cacher quand une app écoute", comment: "Texte de Vigyl : trace, constat ou notification"))
        refusée = false
        visite?.cancel(); visite = nil
        réveille()
    }

    /// Un clic sous l'œil : elle revient dans la barre, le temps de cliquer dessus.
    func montreUnMoment(_ secondes: Int) {
        visite?.cancel()
        visite = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(secondes)) } catch { return }
            self?.visite = nil
            await self?.regarde()
        }
        lâche()
        IcônesDeLaBarre.partagé.relis()
    }

    /// Laissée visible : rien n'écoute CoreAudio et rien n'est demandé à macOS.
    private func réveille() {
        guard existe, choix != .visible else { oreille?.arrête(); oreille = nil; lâche(); return }
        if oreille == nil {
            oreille = OreilleDuMicro { Task { @MainActor in await IcôneDuMicro.partagé.regarde() } }
            // Une app lancée pendant que l'icône est cachée n'est pas dans la liste des permises : elle y entre.
            if lancements == nil {
                SuiviDesApps.démarre()
                lancements = NotificationCenter.default.addObserver(forName: SuiviDesApps.changement, object: nil, queue: .main) { _ in
                    MainActor.assumeIsolated { let m = IcôneDuMicro.partagé; if m.cachée { m.demande() } }
                }
            }
        }
        Task { await regarde() }
    }

    /// Lit qui écoute, et décide. Appelé par CoreAudio, par la page, et quand l'œil montre ou range les icônes.
    func regarde() async {
        #if DEBUG
        if MacFictif.actif { return }
        #endif
        guard existe else { return }
        let (pids, caméra) = await Task.detached(priority: .userInitiated) { (OreilleDuMicro.quiÉcoute(), OreilleDuMicro.caméraOuverte()) }.value
        let l = Array(Set(pids.compactMap(Self.app))).sorted(), avant = (écoutent, cachée)
        if l != écoutent { écoutent = l }
        let i = IcônesDeLaBarre.partagé
        let montrée = visite != nil || (choix == .masquée && !i.replié)
        if Self.cache(choix, écoutent: l, caméra: caméra, montrée: montrée), !refusée, i.concurrent == nil { tiens() } else { lâche() }
        if avant != (écoutent, cachée) { i.relis() }
    }

    /// Séparé pour se vérifier.
    nonisolated static func cache(_ c: IcônesDeLaBarre.Choix, écoutent: [String], caméra: Bool, montrée: Bool) -> Bool {
        c != .visible && !écoutent.isEmpty && !caméra && !montrée
    }

    /// L'app derrière un programme : « com.brave.Browser.helper » est Brave. Les services de macOS qui écoutent toujours
    /// (Dis Siri) n'allument pas l'icône : ils ne comptent pas. Un programme sans identifiant compte, sous son chemin.
    private static func app(_ pid: pid_t) -> String? {
        let a = NSRunningApplication(processIdentifier: pid)
        var tampon = [CChar](repeating: 0, count: Int(4 * MAXPATHLEN))
        let chemin = a?.executableURL?.path ?? (proc_pidpath(pid, &tampon, UInt32(tampon.count)) > 0 ? String(cString: tampon) : "")
        if chemin.hasPrefix("/System/Library/") || chemin.hasPrefix("/usr/libexec/") || chemin.hasPrefix("/usr/sbin/") { return nil }
        guard let id = a?.bundleIdentifier else { return chemin.isEmpty ? "?" : chemin }
        return id.range(of: ".helper", options: .caseInsensitive).map { String(id[..<$0.lowerBound]) } ?? id
    }

    // MARK: Cacher et rendre

    private func lâche() { garde?.cancel(); garde = nil; rends() }

    /// 120 ms entre deux regards sur la souris, seulement pendant une dictée : l'horloge répond avant qu'on la clique.
    private func tiens() {
        guard garde == nil else { return }
        garde = Task { [weak self] in
            var entrée: Date?, pasAvant = Date.distantPast
            while !Task.isCancelled, let self {
                if Self.sourisDansLaBarre {
                    if entrée == nil { entrée = Date() }
                    if self.cachée { self.rends(); IcônesDeLaBarre.partagé.relis() }
                } else {
                    if let e = entrée {
                        // Un clic dans la barre a pu ouvrir le calendrier ou un menu : 10 s pour s'en servir. Sinon 500 ms.
                        let clic = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .leftMouseDown) < Date().timeIntervalSince(e)
                        pasAvant = Date().addingTimeInterval(clic ? 10 : 0.5)
                        entrée = nil
                    }
                    if !self.cachée, !self.refusée, Date() >= pasAvant { self.demande(); IcônesDeLaBarre.partagé.relis() }
                }
                do { try await Task.sleep(for: .milliseconds(120)) } catch { return }
            }
        }
    }
    private static var sourisDansLaBarre: Bool {
        let p = NSEvent.mouseLocation
        return NSScreen.screens.contains { é in
            // La hauteur de la barre de cet écran ; 5 points quand macOS la masque toute seule.
            NSMouseInRect(p, é.frame, false) && p.y >= é.frame.maxY - max(5, é.frame.maxY - é.visibleFrame.maxY)
        }
    }

    private func rends() {
        if let r = restriction { ModeRestreint.rends(r) }
        restriction = nil
        if cachée { cachée = false }
    }

    private func demande() {
        // Tout ce qui tourne et tout ce que la barre connaît : seule l'icône du micro doit partir.
        var permises = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
        for i in (try? ListeDeLaBarre.lis()) ?? [] { permises.formUnion(([i.id] + i.porteurs).filter { !$0.hasPrefix("/") }) }
        let avant = restriction
        restriction = ModeRestreint.demande(permises.sorted()) { erreur in
            Task { @MainActor in IcôneDuMicro.partagé.réponse(erreur) }
        }
        // La nouvelle d'abord, l'ancienne ensuite : dans l'autre ordre, l'icône clignoterait.
        if let avant { ModeRestreint.rends(avant) }
        guard restriction != nil else { réponse("absent"); return }
        cachée = true
    }

    private func réponse(_ erreur: String?) {
        if let erreur {
            refusée = true
            lâche()
            IcônesDeLaBarre.partagé.relis()
            trace(String(localized: "barre de menus : macOS refuse de cacher l'icône du micro (\(erreur))", comment: "Texte de Vigyl : trace, constat ou notification"))
        } else if !dite {
            // Une fois par lancement : une dictée par minute remplirait le journal.
            dite = true
            trace(String(localized: "barre de menus : macOS accepte de cacher l'icône du micro", comment: "Texte de Vigyl : trace, constat ou notification"))
        }
    }

    #if DEBUG
    func montreLeMacFictif(_ c: IcônesDeLaBarre.Choix, _ a: [String]) { (choix, écoutent) = (c, a) }
    #endif
}

/// LA FONCTION PRIVÉE, et elle seule. Tout est cherché par son nom au moment de s'en servir : si Apple la retire ou change
/// sa forme, la réponse est nil et rien ne se passe.
private enum ModeRestreint {
    private typealias Alloue = @convention(c) (AnyClass, Selector) -> UnsafeRawPointer?
    private typealias Prépare = @convention(c) (UnsafeRawPointer, Selector, NSArray, NSArray) -> UnsafeRawPointer?
    private typealias Naît = @convention(c) (UnsafeRawPointer, Selector) -> UnsafeRawPointer?
    private typealias Active = @convention(c) (AnyObject, Selector, AnyObject, @escaping @convention(block) @Sendable (UnsafeRawPointer?) -> Void) -> Void
    private typealias Rend = @convention(c) (AnyObject, Selector) -> Void

    private static let envoi: UnsafeMutableRawPointer? = {
        guard dlopen("/System/Library/PrivateFrameworks/MenuBarClientCore.framework/MenuBarClientCore", RTLD_NOW) != nil else { return nil }
        // -2 : RTLD_DEFAULT, les fonctions déjà chargées.
        return dlsym(UnsafeMutableRawPointer(bitPattern: -2), "objc_msgSend")
    }()

    static func demande(_ apps: [String], _ réponse: @escaping @Sendable (String?) -> Void) -> AnyObject? {
        let prépare = NSSelectorFromString("initWithAllowedSystemItems:allowedBundleIdentifiers:"), active = NSSelectorFromString("activateWithConfiguration:completionHandler:")
        let alloc = NSSelectorFromString("alloc")
        guard let envoi, let C = NSClassFromString("MBAssessmentModeConfiguration"), let A = NSClassFromString("MBAssessmentModeAssertion"),
              class_getInstanceMethod(C, prépare) != nil, class_getInstanceMethod(A, active) != nil, class_getInstanceMethod(A, NSSelectorFromString("invalidate")) != nil,
              // 0 à 63 : tous les éléments de macOS (horloge, Wi-Fi, son…), les numéros inconnus sont ignorés.
              let c = unsafeBitCast(envoi, to: Alloue.self)(C, alloc).flatMap({ unsafeBitCast(envoi, to: Prépare.self)($0, prépare, (0..<64).map { NSNumber(value: $0) } as NSArray, apps as NSArray) }),
              let a = unsafeBitCast(envoi, to: Alloue.self)(A, alloc).flatMap({ unsafeBitCast(envoi, to: Naît.self)($0, NSSelectorFromString("init")) }) else { return nil }
        let réglage = Unmanaged<AnyObject>.fromOpaque(c).takeRetainedValue(), objet = Unmanaged<AnyObject>.fromOpaque(a).takeRetainedValue()
        unsafeBitCast(envoi, to: Active.self)(objet, active, réglage) { e in
            réponse(e.map { let n = Unmanaged<NSError>.fromOpaque($0).takeUnretainedValue(); return "\(n.domain) \(n.code)" })
        }
        return objet
    }
    static func rends(_ o: AnyObject) {
        guard let envoi else { return }
        unsafeBitCast(envoi, to: Rend.self)(o, NSSelectorFromString("invalidate"))
    }
}

/// PRÉVIENT QUAND UN PROGRAMME OUVRE OU FERME LE MICRO, par CoreAudio : public, sans autorisation, sans ouvrir le micro, et
/// sans rien demander entre deux changements.
nonisolated final class OreilleDuMicro: @unchecked Sendable {
    private let file = DispatchQueue(label: "com.emm.Vigyl.oreilleDuMicro", qos: .userInitiated)
    private let signal: @Sendable () -> Void
    private var suivis: [AudioObjectID: AudioObjectPropertyListenerBlock] = [:]
    private var liste: AudioObjectPropertyListenerBlock?

    init(_ signal: @escaping @Sendable () -> Void) {
        self.signal = signal
        file.async { [self] in
            let b: AudioObjectPropertyListenerBlock = { [weak self] _, _ in self?.suis(); self?.signal() }
            liste = b
            var a = Self.adresse(kAudioHardwarePropertyProcessObjectList)
            AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &a, file, b)
            suis()
        }
    }

    /// Un guet par programme audio ; ceux des programmes partis disparaissent avec eux.
    private func suis() {
        let là = Set(Self.programmes())
        for o in suivis.keys where !là.contains(o) { suivis[o] = nil }
        for o in là where suivis[o] == nil {
            let b: AudioObjectPropertyListenerBlock = { [weak self] _, _ in self?.signal() }
            var a = Self.adresse(kAudioProcessPropertyIsRunningInput)
            if AudioObjectAddPropertyListenerBlock(o, &a, file, b) == noErr { suivis[o] = b }
        }
    }

    func arrête() {
        file.async { [self] in
            if let liste { var a = Self.adresse(kAudioHardwarePropertyProcessObjectList); AudioObjectRemovePropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &a, file, liste) }
            for (o, b) in suivis { var a = Self.adresse(kAudioProcessPropertyIsRunningInput); AudioObjectRemovePropertyListenerBlock(o, &a, file, b) }
            liste = nil
            suivis = [:]
        }
    }

    // MARK: Lire

    private static func adresse(_ s: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: s, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    }
    private static func lis<T: BitwiseCopyable>(_ o: AudioObjectID, _ s: AudioObjectPropertySelector, _ départ: T) -> T? {
        var a = adresse(s), n = UInt32(MemoryLayout<T>.size), v = départ
        return AudioObjectGetPropertyData(o, &a, 0, nil, &n, &v) == noErr ? v : nil
    }
    private static func programmes() -> [AudioObjectID] {
        var a = adresse(kAudioHardwarePropertyProcessObjectList), n: UInt32 = 0
        let système = AudioObjectID(kAudioObjectSystemObject)
        guard AudioObjectGetPropertyDataSize(système, &a, 0, nil, &n) == noErr, n > 0 else { return [] }
        var l = [AudioObjectID](repeating: 0, count: Int(n) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(système, &a, 0, nil, &n, &l) == noErr else { return [] }
        return Array(l.prefix(Int(n) / MemoryLayout<AudioObjectID>.size))
    }

    /// Les programmes qui enregistrent en ce moment.
    static func quiÉcoute() -> [pid_t] {
        programmes().filter { (lis($0, kAudioProcessPropertyIsRunningInput, UInt32(0)) ?? 0) != 0 }.compactMap { lis($0, kAudioProcessPropertyPID, pid_t(0)) }
    }

    /// Une caméra tourne quelque part : macOS met les deux dans la même pastille.
    static func caméraOuverte() -> Bool {
        var a = CMIOObjectPropertyAddress(mSelector: CMIOObjectPropertySelector(kCMIOHardwarePropertyDevices), mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal), mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain))
        var n: UInt32 = 0, lu: UInt32 = 0
        let système = CMIOObjectID(kCMIOObjectSystemObject)
        guard CMIOObjectGetPropertyDataSize(système, &a, 0, nil, &n) == noErr, n > 0 else { return false }
        var l = [CMIOObjectID](repeating: 0, count: Int(n) / MemoryLayout<CMIOObjectID>.size)
        guard CMIOObjectGetPropertyData(système, &a, 0, nil, n, &lu, &l) == noErr else { return false }
        a.mSelector = CMIOObjectPropertySelector(kCMIODevicePropertyDeviceIsRunningSomewhere)
        return l.contains { o in
            var v: UInt32 = 0, m: UInt32 = 0
            return CMIOObjectGetPropertyData(o, &a, 0, nil, UInt32(MemoryLayout<UInt32>.size), &m, &v) == noErr && v != 0
        }
    }
}
