//  RaisonDArret.swift
//  Vigyl

import AppKit

@MainActor enum RaisonDArrêt {
    private static let clé = "vigylDernierArrêt", enCours = "en cours"
    private static var guet: NSObjectProtocol?

    static func démarre(trace: (String) -> Void) {
        guard guet == nil else { return }
        if let d = UserDefaults.standard.string(forKey: clé) {
            trace(d == enCours ? String(localized: "arrêt précédent : SANS PRÉVENIR, un plantage, une fermeture forcée ou une coupure", comment: "Texte de Vigyl : trace, constat ou notification")
                               : String(localized: "arrêt précédent : \(d)", comment: "Texte de Vigyl : trace, constat ou notification"))
        }
        UserDefaults.standard.set(enCours, forKey: clé)
        guet = NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { UserDefaults.standard.set(raison(), forKey: clé) }
        }
    }

    private static func raison() -> String {
        let quand = Date().formatted(.dateTime.day().month(.abbreviated).hour().minute().second().locale(Langue.locale))
        // Une autre app, ou macOS à la fermeture de session, demande l'arrêt par un message.
        if let e = NSAppleEventManager.shared().currentAppleEvent, e.eventID == AEEventID(kAEQuitApplication) {
            let pid = e.attributeDescriptor(forKeyword: AEKeyword(keySenderPIDAttr))?.int32Value ?? 0
            let qui = NSRunningApplication(processIdentifier: pid)?.localizedName ?? (pid > 0 ? "pid \(pid)" : "macOS")
            return String(localized: "demandé par \(qui), \(quand)", comment: "Raison d'un arrêt ; un nom d'app, une date")
        }
        switch NSApplication.shared.currentEvent?.type {
        case .keyDown, .keyUp: return String(localized: "⌘Q au clavier, \(quand)", comment: "Raison d'un arrêt ; une date")
        case .leftMouseDown, .leftMouseUp, .rightMouseUp: return String(localized: "clic sur Quitter, \(quand)", comment: "Raison d'un arrêt ; une date")
        default: return String(localized: "normal, \(quand)", comment: "Raison d'un arrêt ; une date")
        }
    }
}
