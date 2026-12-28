//  CorbeilleDuFinder.swift
//  Vigyl
//
//  UN SEUL MESSAGE POUR TOUS LES CHEMINS : une demande de mot de passe pour dix apps, pas dix.

import Foundation
import CoreServices

nonisolated enum CorbeilleDuFinder {
    enum Issue: Sendable, Equatable {
        case fait
        case annulé
        /// macOS n'autorise pas Vigyl à parler au Finder : Réglages Système, Automatisation.
        case interdit
        case échec(Int)
    }

    private static let attente: TimeInterval = 600

    /// Demande au Finder de tout mettre à la corbeille, puis attend sa réponse. Sur un fil à part : l'attente
    /// peut durer des minutes, et ni la fenêtre ni les autres tâches ne doivent la payer.
    static func jette(_ chemins: [String]) async -> Issue {
        guard !chemins.isEmpty else { return .fait }
        return await withCheckedContinuation { suite in
            DispatchQueue.global(qos: .userInitiated).async { suite.resume(returning: demande(chemins)) }
        }
    }

    /// Ce que macOS répondrait, sans rien afficher : 0 déjà permis, -1744 il demandera, -1743 refusé.
    static func droit(demande: Bool = false) -> OSStatus {
        let finder = NSAppleEventDescriptor(bundleIdentifier: "com.apple.finder")
        return AEDeterminePermissionToAutomateTarget(finder.aeDesc, typeWildCard, typeWildCard, demande)
    }

    private static func demande(_ chemins: [String]) -> Issue {
        guard droit(demande: true) != OSStatus(errAEEventNotPermitted) else { return .interdit }
        let liste = NSAppleEventDescriptor.list()
        for (i, c) in chemins.enumerated() { liste.insert(NSAppleEventDescriptor(fileURL: URL(fileURLWithPath: c)), at: i + 1) }
        // « delete » de la suite standard : pour le Finder, c'est « mettre à la corbeille ».
        let e = NSAppleEventDescriptor(eventClass: AEEventClass(kAECoreSuite), eventID: AEEventID(kAEDelete),
                                       targetDescriptor: NSAppleEventDescriptor(bundleIdentifier: "com.apple.finder"),
                                       returnID: AEReturnID(kAutoGenerateReturnID), transactionID: AETransactionID(kAnyTransactionID))
        e.setParam(liste, forKeyword: AEKeyword(keyDirectObject))
        do {
            let r = try e.sendEvent(options: [.waitForReply, .alwaysInteract], timeout: attente)
            let code = r.paramDescriptor(forKeyword: AEKeyword(keyErrorNumber)).map { Int($0.int32Value) } ?? 0
            return issue(code)
        } catch { return issue((error as NSError).code) }
    }

    private static func issue(_ code: Int) -> Issue {
        switch code {
        case 0: .fait
        case Int(userCanceledErr): .annulé
        case Int(errAEEventNotPermitted): .interdit
        default: .échec(code)
        }
    }
}
