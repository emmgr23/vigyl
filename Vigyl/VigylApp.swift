//  VigylApp.swift
//  Vigyl
//
//  Vigyl vit dans la barre de menus. Un clic ouvre la console ; la fenêtre principale
//  porte l'historique, la posture et l'intégrité.

import SwiftUI
import UserNotifications

@main
struct VigylApp: App {
    @State private var vigie: Vigie
    @State private var assistant = Assistant()
    /// Les connexions vers les modèles. Vide au premier lancement, et c'est le défaut voulu.
    @State private var connexions = MagasinConnexions()
    /// Visible dans toutes les configurations depuis le 9 septembre 2026, comme le Log.
    @State private var bancs = Bancs()
    /// Les widgets de la barre de menus (rubrique Widgets, 9 décembre 2026) : posés au lancement,
    /// pas à l'ouverture de la fenêtre, puisqu'ils vivent dans la barre.
    @State private var widgets: Widgets

    init() {
        // Démarre au lancement, pas à la première ouverture d'une fenêtre : le battement
        // doit exister dès que l'app existe, sinon le journal a un trou à chaque session.
        let v = Vigie()
        // Les captures de la page GitHub lancent aussi cette app (voir Vitrine.swift) : sans ce garde,
        // un deuxième Vigyl surveillerait le Mac et poserait ses widgets dans la vraie barre.
        #if DEBUG
        let réel = Vitrine.dossier == nil
        if !réel { Task { await Vitrine.photographie() } }
        #else
        let réel = true
        #endif
        if réel { v.démarre() }
        _vigie = State(initialValue: v)
        let w = Widgets()
        if réel { w.démarre(vigie: v) }
        _widgets = State(initialValue: w)
        let m = MagasinConnexions()
        m.journalise = { [weak v] source, message in v?.trace(source, message) }
        m.note(String(localized: "\(m.connexions.count) connexions enregistrées", comment: "Accordé au pluriel par le catalogue") + ", " + String(localized: "\(m.connexionsActives.count) actives", comment: "Accordé au pluriel par le catalogue"))
        _connexions = State(initialValue: m)
        // Posé au lancement, avant toute notification : sans délégué, macOS n'affiche pas une
        // notification quand Vigyl est au premier plan, et un clic n'ouvre aucune fenêtre.
        UNUserNotificationCenter.current().delegate = DéléguéDesNotifications.partagé
    }

    var body: some Scene {
        MenuBarExtra {
            Console()
                .environment(vigie)
        } label: {
            IcôneDeLaBarre(vigie: vigie, groupe: widgets.groupe)
        }
        .menuBarExtraStyle(.window)

        Window("Vigyl", id: FenêtrePrincipale.identifiant) {
            FenêtrePrincipale()
                .environment(vigie)
                .environment(assistant)
                .environment(connexions)
                .environment(bancs)
                .environment(widgets)
        }
        .defaultSize(width: 980, height: 640)
        // TITRE DE FENÊTRE CACHÉ, ET C'EST CE QUI FAIT DISPARAÎTRE LA BANDE CLAIRE.
        //
        // Cette bande était le MATÉRIAU de la barre de titre et d'outils, posé par macOS derrière
        // ses éléments, plus clair que le fond de la fenêtre par construction. On ne la teinte pas,
        // on la supprime : la fenêtre n'a plus ni titre ni barre d'outils, son contenu remonte
        // jusqu'en haut, et les trois boutons flottent dessus. L'en tête, nom et barre d'icônes,
        // est devenu une vue ordinaire du contenu, voir `FenêtrePrincipale.enTête`.
        //
        // La zone du haut reste attrapable à la souris pour déplacer la fenêtre : macOS la garde,
        // même invisible, partout où le contenu ne prend pas le clic.
        .windowStyle(.hiddenTitleBar)

        Window("Nettoyer", id: VueNettoyage.identifiant) {
            VueNettoyage()
                .environment(vigie)
        }
        .defaultSize(width: 540, height: 680)
        .defaultLaunchBehavior(.suppressed)
        .restorationBehavior(.disabled)
    }
}

struct IcôneDeLaBarre: View {
    let vigie: Vigie
    let groupe: GroupeDeLŒil
    @Environment(\.openWindow) private var openWindow
    /// L'œil rouge allumé ou éteint, pour le clignotement.
    @State private var allumé = true

    static let demiPériode: Duration = .milliseconds(600)

    var body: some View {
        ŒilOuGroupe(vigie: vigie, groupe: groupe)
        // Le clic sur une notification arrive ici : cette vue vit tant que Vigyl vit, même fenêtre
        // fermée, et c'est elle qui sait ouvrir une fenêtre.
        .onReceive(NotificationCenter.default.publisher(for: .vigylOuvreLAccueil)) { n in
            if let texte = n.userInfo?["vérification"] as? String, let id = UUID(uuidString: texte) {
                vigie.vérificationÀMontrer = id
            }
            openWindow(id: FenêtrePrincipale.identifiant)
            NSApplication.shared.activate()
        }
        .onReceive(NotificationCenter.default.publisher(for: .vigylOuvreLeNettoyage)) { _ in
            openWindow(id: VueNettoyage.identifiant)
            NSApplication.shared.activate()
        }
    }

}

private struct ŒilOuGroupe: View {
    let vigie: Vigie
    let groupe: GroupeDeLŒil

    var body: some View {
        if let image = groupe.image {
            Image(nsImage: image).accessibilityLabel(String(localized: "Vigyl et ses widgets", comment: "Étiquette d'accessibilité de l'icône de la barre de menus"))
        } else {
            ŒilDeLaBarre(alerte: vigie.nombreDAlertesGraves > 0)
        }
    }
}

/// L'œil de la barre, seul à se redessiner pendant le clignotement.
private struct ŒilDeLaBarre: View {
    let alerte: Bool
    @State private var allumé = true

    var body: some View {
        let _ = SurveillantPrincipal.partagé.compte(String(localized: "bascule de l'œil de la barre", comment: "Compte d'une pause de l'acteur principal"))
        Group {
            if alerte {
                Image(nsImage: allumé ? IcôneDeLaBarre.alerte : IcôneDeLaBarre.œilÉteint)
                    .accessibilityLabel(String(localized: "Vigyl : quelque chose d'anormal à regarder", comment: "Étiquette d'accessibilité de l'icône rouge de la barre de menus"))
            } else {
                Image(systemName: "eye")
                    .accessibilityLabel("Vigyl")
            }
        }
        // Le clignotement ne tourne que pendant une alerte : rien ne se réveille sinon.
        .task(id: alerte) {
            allumé = true
            guard alerte else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: IcôneDeLaBarre.demiPériode)
                allumé.toggle()
            }
        }
    }
}

extension IcôneDeLaBarre {
    static let alerte: NSImage = {
        let config = NSImage.SymbolConfiguration(pointSize: 15, weight: .semibold)
            .applying(NSImage.SymbolConfiguration(paletteColors: [.systemRed]))
        let image = NSImage(systemSymbolName: "eye.fill", accessibilityDescription: nil)?
            .withSymbolConfiguration(config) ?? NSImage()
        image.isTemplate = false
        return image
    }()

    /// La phase éteinte du clignotement : l'œil ordinaire, en modèle, de la couleur de la barre.
    static let œilÉteint: NSImage = {
        let image = NSImage(systemSymbolName: "eye", accessibilityDescription: nil)?
            .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 15, weight: .semibold)) ?? NSImage()
        image.isTemplate = true
        return image
    }()
}

/// Le délégué des notifications. Sans état, donc partageable entre fils.
nonisolated final class DéléguéDesNotifications: NSObject, UNUserNotificationCenterDelegate, Sendable {
    static let partagé = DéléguéDesNotifications()

    /// Vigyl au premier plan : la notification s'affiche quand même. Par défaut, macOS la tait.
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let vérification = response.notification.request.content.userInfo["vérification"] as? String
        await MainActor.run {
            NotificationCenter.default.post(name: .vigylOuvreLAccueil, object: nil,
                                            userInfo: vérification.map { ["vérification": $0] })
        }
    }
}
