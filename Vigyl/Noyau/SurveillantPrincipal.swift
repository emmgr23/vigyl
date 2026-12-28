//  SurveillantPrincipal.swift
//  Vigyl
//
//  LES PAUSES DE L'ACTEUR PRINCIPAL DE VIGYL, mesurées sans aucun réveil de plus.
//
//  Un observateur de la boucle principale note l'instant où elle se réveille et l'instant où elle
//  se rendort. Entre les deux, rien ne se redessine : Core Animation valide ses changements juste
//  avant que la boucle ne se rendorme. Une itération de plus de 33 ms est une pause visible.
//  L'observateur ne se réveille jamais de lui même : il ne coûte que deux appels par itération.
//
//  Qui a bloqué ? Les endroits chauds de Vigyl appellent `marque(_:)` en reprenant la main ; une
//  pause garde les étiquettes posées pendant son itération. Une pause sans étiquette vient d'un
//  code non marqué, le plus souvent le dessin SwiftUI. C'est une indication, pas une preuve : une
//  tâche marquée au début de son itération peut partager celle ci avec une autre, non marquée.

import AppKit
import CoreFoundation
import Darwin
import QuartzCore
import Synchronization

@MainActor
final class SurveillantPrincipal {
    static let partagé = SurveillantPrincipal()

    /// 33 ms : 4 images à 120 Hz, 2 à 60 Hz. En dessous, une pause ne se voit pas à l'oeil.
    static let seuil: CFTimeInterval = 0.033
    /// 300 pauses gardées : le premier rapport M17 en comptait 65 en 30 s, soit une marge de plus du
    /// quadruple pour un banc, et assez pour qu'une minute chargée ne perde pas sa pire pause.
    static let gardées = 300

    struct Pause: Sendable {
        /// Instant du réveil de la boucle, en temps média (CACurrentMediaTime).
        let début: CFTimeInterval
        let durée: CFTimeInterval
        /// Le temps processeur du fil principal pendant la pause. Proche de `durée` : Vigyl calculait.
        /// Loin en dessous : Vigyl attendait, le temps est passé ailleurs.
        let calcul: CFTimeInterval
        let étiquettes: [String]
        let jalons: [Jalon]
        var chronos: [Chrono] = []

        /// « rendu réseau à 2 ms, dessin de la rubrique Vue d'ensemble à 481 ms » : le récit d'une pause.
        var récit: String {
            guard !jalons.isEmpty else { return String(localized: "rien de marqué", comment: "Pause sans étiquette") }
            let récit = jalons.map { String(localized: "\($0.nom) à \(Int(($0.instant * 1000).rounded())) ms", comment: "Jalon d'une pause de l'acteur principal") }
                .joined(separator: ", ")
            guard !chronos.isEmpty else { return récit }
            let mesurés = chronos.map { c in
                c.secondes.map { String(localized: "\(c.nom) \(c.fois) fois, \(Int(($0 * 1000).rounded())) ms", comment: "Chrono d'une pause de l'acteur principal") }
                    ?? String(localized: "\(c.nom) \(c.fois) fois", comment: "Compte d'une pause de l'acteur principal")
            }.joined(separator: ", ")
            return récit + String(localized: " ; chronométré : \(mesurés)", comment: "Chronos d'une pause de l'acteur principal")
        }
    }

    struct Chrono: Sendable {
        let nom: String
        var fois: Int
        /// Nil pour un simple compte (`compte(_:)`), sans durée.
        var secondes: CFTimeInterval?
    }

    struct Jalon: Sendable {
        let nom: String
        let instant: CFTimeInterval
    }

    private(set) var pauses: [Pause] = []
    private var débutItération: CFTimeInterval?
    private var calculAuDébut: UInt64 = 0
    private var étiquettes: Set<String> = []
    private var jalons: [Jalon] = []
    private var chronos: [String: Chrono] = [:]
    private var ordreDesChronos: [String] = []
    private var nombreDeLaMinute = 0
    private var pireDeLaMinute: Pause?
    private var observateur: CFRunLoopObserver?

    static let seuilDit: CFTimeInterval = 0.25
    /// Appelé pour chaque pause au delà de `seuilDit`. Posé par la Vigie, qui écrit le journal.
    var surPauseLongue: ((Pause) -> Void)?

    // MARK: Le guetteur, hors de l'acteur principal

    nonisolated struct ÉtatDuGuet: Sendable {
        var début: CFTimeInterval?
        var jalons: [String] = []
        /// Les paliers déjà dits pour l'itération en cours, pour ne pas répéter chaque seconde.
        var paliersDits = 0
    }
    nonisolated let guet = Mutex(ÉtatDuGuet())
    /// 5, 30 puis 120 secondes : 5 s n'arrive jamais dans un usage normal (la pire pause mesurée
    /// jusqu'ici est de 1,9 s, le 9 octobre) ; 30 et 120 disent qu'elle dure encore.
    nonisolated static let paliersDuGuet: [CFTimeInterval] = [5, 30, 120]
    /// Appelé HORS de l'acteur principal, puisqu'il est bloqué. Posé par la Vigie : il écrit sur
    /// le disque sans passer par l'acteur principal.
    nonisolated(unsafe) var surFigement: (@Sendable (String) -> Void)?
    private var minuteurDuGuet: DispatchSourceTimer?

    private func démarreLeGuet() {
        guard minuteurDuGuet == nil else { return }
        let m = DispatchSource.makeTimerSource(queue: .global(qos: .utility))
        // Une seconde : le premier palier est à 5 s, une seconde de retard sur lui ne change rien.
        m.schedule(deadline: .now() + 1, repeating: 1)
        let paliers = Self.paliersDuGuet
        m.setEventHandler { [weak self] in
            guard let self else { return }
            let maintenant = CACurrentMediaTime()
            let àDire: (CFTimeInterval, [String])? = self.guet.withLock { é in
                guard let d = é.début, é.paliersDits < paliers.count, maintenant - d >= paliers[é.paliersDits] else { return nil }
                é.paliersDits += 1
                return (maintenant - d, é.jalons)
            }
            guard let (durée, jalons) = àDire else { return }
            let marques = jalons.isEmpty ? String(localized: "rien de marqué, sans doute le dessin SwiftUI", comment: "Figement sans étiquette") : jalons.joined(separator: ", ")
            let mémoire = Self.empreinteDeVigyl().map { Octets.mémoire(Int(clamping: $0)) } ?? "?"
            let texte = String(localized: "ACTEUR PRINCIPAL FIGÉ depuis \(Int(durée)) s, Vigyl ne répond plus : étiquettes posées pendant cette itération : \(marques) ; mémoire de Vigyl \(mémoire)", comment: "Trace du guetteur, écrite pendant un figement")
            self.surFigement?(texte)
        }
        m.resume()
        minuteurDuGuet = m
    }

    /// L'empreinte mémoire de Vigyl, lue par le noyau, sans passer par l'acteur principal.
    nonisolated static func empreinteDeVigyl() -> UInt64? {
        var info = rusage_info_v4()
        let r = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(getpid(), RUSAGE_INFO_V4, $0) }
        }
        return r == 0 ? info.ri_phys_footprint : nil
    }

    func installe() {
        guard observateur == nil else { return }
        let activités = CFRunLoopActivity.afterWaiting.rawValue | CFRunLoopActivity.beforeWaiting.rawValue
        let o = CFRunLoopObserverCreateWithHandler(kCFAllocatorDefault, activités, true, 0) { [weak self] _, activité in
            MainActor.assumeIsolated { self?.observe(activité) }
        }
        CFRunLoopAddObserver(CFRunLoopGetMain(), o, .commonModes)
        observateur = o
        installeLesGestesDeFenêtre()
        démarreLeGuet()
    }

    private var gestesDeFenêtre: [NSObjectProtocol] = []

    private func installeLesGestesDeFenêtre() {
        guard gestesDeFenêtre.isEmpty else { return }
        let centre = NotificationCenter.default
        let gestes: [(Notification.Name, String)] = [
            (NSWindow.willMiniaturizeNotification, String(localized: "fenêtre réduite dans le Dock", comment: "Étiquette d'une pause de l'acteur principal")),
            (NSWindow.didDeminiaturizeNotification, String(localized: "fenêtre rouverte depuis le Dock", comment: "Étiquette d'une pause de l'acteur principal")),
            (NSWindow.willCloseNotification, String(localized: "fenêtre fermée", comment: "Étiquette d'une pause de l'acteur principal")),
            (NSWindow.didBecomeKeyNotification, String(localized: "fenêtre au premier plan", comment: "Étiquette d'une pause de l'acteur principal")),
            (NSWindow.didEndLiveResizeNotification, String(localized: "fenêtre redimensionnée", comment: "Étiquette d'une pause de l'acteur principal")),
            (NSApplication.didBecomeActiveNotification, String(localized: "Vigyl activée", comment: "Étiquette d'une pause de l'acteur principal")),
        ]
        for (nom, étiquette) in gestes {
            gestesDeFenêtre.append(centre.addObserver(forName: nom, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.marque(étiquette) }
            })
        }
    }

    /// Pose une étiquette sur l'itération en cours. Sans effet quand l'itération n'a pas commencé
    /// par un réveil (le lancement), faute d'instant de départ.
    func marque(_ étiquette: String) {
        guard let d = débutItération else { return }
        if étiquettes.insert(étiquette).inserted {
            jalons.append(Jalon(nom: étiquette, instant: CACurrentMediaTime() - d))
            // 20 étiquettes au plus pour le guetteur : la plus longue pause marquée en portait 12.
            guet.withLock { if $0.jalons.count < 20 { $0.jalons.append(étiquette) } }
        }
    }

    /// Mesure la durée d'un travail sur l'acteur principal et l'ajoute à l'itération en cours.
    /// Deux lectures de l'horloge par appel : quelques dizaines de nanosecondes, rien devant ce
    /// qu'on cherche (des dizaines de millisecondes).
    func chronomètre<T>(_ nom: String, _ travail: () throws -> T) rethrows -> T {
        guard débutItération != nil else { return try travail() }
        marque(nom)
        let t0 = CACurrentMediaTime()
        defer { ajoute(nom, secondes: CACurrentMediaTime() - t0) }
        return try travail()
    }

    /// Compte un événement de l'itération en cours, sans durée : combien de messages dessinés.
    func compte(_ nom: String) {
        guard débutItération != nil else { return }
        ajoute(nom, secondes: nil)
    }

    private func ajoute(_ nom: String, secondes: CFTimeInterval?) {
        if var c = chronos[nom] {
            c.fois += 1
            if let s = secondes { c.secondes = (c.secondes ?? 0) + s }
            chronos[nom] = c
        } else {
            chronos[nom] = Chrono(nom: nom, fois: 1, secondes: secondes)
            ordreDesChronos.append(nom)
        }
    }

    /// Le compte de la minute écoulée, puis remise à zéro. Lu par la ligne de coût de Vigyl.
    func videLaMinute() -> (nombre: Int, pire: Pause?) {
        defer { nombreDeLaMinute = 0; pireDeLaMinute = nil }
        return (nombreDeLaMinute, pireDeLaMinute)
    }

    /// Les pauses dont le début tombe dans un intervalle de temps média, pour un banc.
    func pauses(entre a: CFTimeInterval, et b: CFTimeInterval) -> [Pause] {
        pauses.filter { $0.début >= a && $0.début <= b }
    }

    private func observe(_ activité: CFRunLoopActivity) {
        let t = CACurrentMediaTime()
        if activité == .afterWaiting {
            débutItération = t
            guet.withLock { $0.début = t; $0.jalons.removeAll(keepingCapacity: true); $0.paliersDits = 0 }
            calculAuDébut = clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)
            // Vidés seulement s'ils ont servi : la plupart des itérations ne posent aucune
            // étiquette. Time Profiler du 2 octobre à 9 h 02 : 36 échantillons sur 1 204 du fil
            // principal dans cet observateur, appelé à chaque itération de la boucle.
            if !étiquettes.isEmpty {
                étiquettes.removeAll(keepingCapacity: true)
                jalons.removeAll(keepingCapacity: true)
            }
            if !chronos.isEmpty {
                chronos.removeAll(keepingCapacity: true)
                ordreDesChronos.removeAll(keepingCapacity: true)
            }
            return
        }
        guard let d = débutItération else { return }
        débutItération = nil
        guet.withLock { $0.début = nil }
        let durée = t - d
        guard durée >= Self.seuil else { return }
        let calcul = Double(clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID) &- calculAuDébut) / 1_000_000_000
        let p = Pause(début: d, durée: durée, calcul: calcul, étiquettes: étiquettes.sorted(), jalons: jalons,
                      chronos: ordreDesChronos.compactMap { chronos[$0] })
        pauses.append(p)
        if pauses.count > Self.gardées { pauses.removeFirst(pauses.count - Self.gardées) }
        nombreDeLaMinute += 1
        if durée > (pireDeLaMinute?.durée ?? 0) { pireDeLaMinute = p }
        if durée >= Self.seuilDit { surPauseLongue?(p) }
    }
}
