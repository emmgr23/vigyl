//  SuiviDesApps.swift
//  Vigyl
//
//  MESURÉ le même jour avec une app d'essai sans icône dans le Dock : `didLaunchApplicationNotification` ne l'annonce
//  JAMAIS (Apple le dit dans sa documentation), et ce sont justement les apps qui vivent dans la barre. La propriété
//  `runningApplications`, elle, change en 0,8 s. Vigyl n'écoute plus que celle là, une seule fois pour toute l'app.

import AppKit

@MainActor enum SuiviDesApps {
    nonisolated static let changement = Notification.Name("com.emm.Vigyl.appsOuvertes")
    private static var observation: NSKeyValueObservation?

    static func démarre() {
        guard observation == nil else { return }
        observation = NSWorkspace.shared.observe(\.runningApplications) { _, _ in
            DispatchQueue.main.async { NotificationCenter.default.post(name: changement, object: nil) }
        }
    }
}
