//  MesureIntention.swift
//  Vigyl
//
//  Les signaux d'intention qui ne demandent ni entitlement ni racine.
//  Étape 1 : inactivité et app au premier plan seulement. Le presse papiers attend M4.

import AppKit
import CoreGraphics

@MainActor
enum MesureIntention {
    /// Types d'entrée matérielle considérés comme une intention : une frappe ou un geste de souris.
    private static let typesEntrée: [CGEventType] = [.keyDown, .leftMouseDown, .rightMouseDown, .mouseMoved, .scrollWheel]

    static func maintenant() -> Intention {
        #if DEBUG
        if MacFictif.actif { return Intention(secondesDepuisDernièreEntrée: 1, appAuPremierPlan: "com.apple.Safari", pressePapiersChangéIlYA: 40) }
        #endif
        // hypothèse (M1) : .hidSystemState ne compte que le matériel. Tant que M1 n'a pas tourné,
        // la valeur est enregistrée mais aucune règle ne s'appuie dessus.
        let secondes = typesEntrée
            .map { CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: $0) }
            .min()
        let app = NSWorkspace.shared.frontmostApplication
        return Intention(
            secondesDepuisDernièreEntrée: secondes,
            appAuPremierPlan: app?.bundleIdentifier ?? app?.localizedName,
            pressePapiersChangéIlYA: nil
        )
    }
}
