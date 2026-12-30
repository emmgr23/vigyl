//  VigylApp.swift
//  Vigyl
//
//  Vigyl vit dans la barre de menus. Un clic ouvre la console ; la fenêtre principale
//  porte l'historique, la posture et l'intégrité.

import SwiftUI
import UserNotifications

@main
struct VigylApp: App {
    /// Fermer la fenêtre n'est pas quitter : voir `DéléguéDeLApp`.
    @NSApplicationDelegateAdaptor(DéléguéDeLApp.self) private var délégué
    @Environment(\.openWindow) private var openWindow
    @State private var vigie: Vigie
    @State private var assistant = Assistant()
    /// Les connexions vers les modèles. Vide au premier lancement, et c'est le défaut voulu.
    @State private var connexions = MagasinConnexions()
    /// Visible dans toutes les configurations depuis le 9 septembre 2026, comme le Log.
    @State private var bancs = Bancs()
    /// Les widgets de la barre de menus (rubrique Widgets, 9 décembre 2026) : posés au lancement,
    /// pas à l'ouverture de la fenêtre, puisqu'ils vivent dans la barre.
    @State private var widgets: Widgets

    /// Gardée toute la vie de l'app : la perdre rendrait Vigyl à App Nap.
    private static var éveil: (any NSObjectProtocol)?

    init() {
        // LA BARRE DE DÉFILEMENT DISCRÈTE, avant la première vue (voir `DéfilementDiscret`).
        DéfilementDiscret.pose()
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
        // JAMAIS ENDORMI PAR macOS. Mesuré le 27 décembre 2026 : 40 s après que sa fenêtre est cachée par une autre, App Nap fait
        // tomber Vigyl de la priorité 46 à 4, donc aux 2 cœurs lents du Mac, avec tout le travail de fond. L'app se figeait 5 à 13 s
        // pour 0,3 s de calcul, 10 fois en 32 min, et un presse-papiers piégé doit être vidé en 2 s. Avec cette activité : 20.
        // Le Mac garde le droit de se mettre en veille.
        if réel { Self.éveil = ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep, reason: "Vigyl surveille ce Mac") }
        if réel { v.démarre() }
        if réel { Développeur.partagé.cherche { [weak v] in v?.trace("vigyl", $0) } }
        _vigie = State(initialValue: v)
        let w = Widgets()
        if réel { w.démarre(vigie: v) }
        _widgets = State(initialValue: w)
        let m = MagasinConnexions()
        m.journalise = { [weak v] source, message in v?.trace(source, message) }
        // Une copie d'essai partage ce log : sa ligne se lisait comme un relancement de Vigyl.
        if réel { m.note(String(localized: "\(m.connexions.count) connexions enregistrées", comment: "Accordé au pluriel par le catalogue") + ", " + String(localized: "\(m.connexionsActives.count) actives", comment: "Accordé au pluriel par le catalogue")) }
        _connexions = State(initialValue: m)
        // Posé au lancement, avant toute notification : sans délégué, macOS n'affiche pas une
        // notification quand Vigyl est au premier plan, et un clic n'ouvre aucune fenêtre.
        UNUserNotificationCenter.current().delegate = DéléguéDesNotifications.partagé
    }

    var body: some Scene {
        let _ = OuvreurDeFenêtres.partagé.retiens(openWindow, vigie: vigie)
        // RETIRÉ QUAND L'ŒIL EST GROUPÉ AVEC LES WIDGETS : le groupe a son propre élément (voir
        // `GroupeDeLŒil`). La fermeture de l'app dont parle la documentation d'Apple ne vise que le
        // retrait par l'utilisateur ; retiré d'ici, Vigyl continue (essai du 23 décembre 2026).
        MenuBarExtra(isInserted: Binding(get: { !widgets.groupe.actif && !widgets.groupe.œilSorti }, set: { if !$0 { widgets.groupe.ramèneLŒil(vigie) } })) {
            Console()
                .environment(vigie)
        } label: {
            IcôneDeLaBarre(vigie: vigie)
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
        // OUVRIR VIGYL OUVRE SA FENÊTRE. macOS retient qu'elle était fermée et ne la rouvre pas au lancement suivant (reproduit
        // trois fois par sonde le 25 décembre 2026) : maintenant que le bouton rouge ne quitte plus, ce serait le cas courant.
        .defaultLaunchBehavior(.presented)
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
        .commands {
            // LE MENU AIDE DE macOS mène au guide. Sans ça, il disait « Aucune aide n'est disponible pour Vigyl ».
            CommandGroup(replacing: .help) {
                Button("Guide de Vigyl") {
                    GuideDeVigyl.partagé.page = .accueil
                    vigie.rubriqueDemandée = Rubrique.guide.rawValue
                    OuvreurDeFenêtres.partagé.ouvre(FenêtrePrincipale.identifiant)
                }
                .keyboardShortcut("?", modifiers: .command)
            }
        }
    }
}

/// LA CAUSE, reproduite par sonde : macOS arrête une app dont la dernière fenêtre se ferme, sauf si elle a un
/// `MenuBarExtra`. Depuis le 23 décembre, l'œil groupé avec les widgets retire celui de Vigyl.
@MainActor final class DéléguéDeLApp: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    /// Un clic sur l'icône du Dock rouvre la fenêtre fermée. `hasVisibleWindows` ne suffit pas : les panneaux de la barre
    /// comptent aussi. Rangée dans le Dock par le bouton jaune, macOS la ressort lui même.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        let principale = sender.windows.first { $0.identifier?.rawValue == FenêtrePrincipale.identifiant }
        guard principale?.isVisible != true, principale?.isMiniaturized != true else { return true }
        OuvreurDeFenêtres.partagé.ouvre(FenêtrePrincipale.identifiant)
        return false
    }
}

struct IcôneDeLaBarre: View {
    let vigie: Vigie

    static let demiPériode: Duration = .milliseconds(600)

    var body: some View {
        ŒilDeLaBarre(alerte: vigie.nombreDAlertesGraves > 0 || GuideDeVigyl.partagé.œilClignote, miseÀJour: MiseÀJour.partagé.disponible)
    }
}

/// OUVRIR UNE FENÊTRE, D'OÙ QU'ON LE DEMANDE : une notification, le menu du clic droit, le panneau de
/// l'œil groupé. Le geste vivait dans l'icône de SwiftUI, qui n'existe plus quand l'œil est groupé
/// avec les widgets (23 décembre 2026) ; il vit ici tant que Vigyl vit.
@MainActor final class OuvreurDeFenêtres {
    static let partagé = OuvreurDeFenêtres()
    private var action: OpenWindowAction?
    private weak var vigie: Vigie?
    private var écoutes: [NSObjectProtocol] = []

    func retiens(_ a: OpenWindowAction, vigie: Vigie) {
        action = a
        self.vigie = vigie
        guard écoutes.isEmpty else { return }
        let centre = NotificationCenter.default
        écoutes = [
            centre.addObserver(forName: .vigylOuvreLAccueil, object: nil, queue: .main) { n in
                let id = (n.userInfo?["vérification"] as? String).flatMap(UUID.init(uuidString:))
                MainActor.assumeIsolated {
                    if let id { OuvreurDeFenêtres.partagé.vigie?.vérificationÀMontrer = id }
                    OuvreurDeFenêtres.partagé.ouvre(FenêtrePrincipale.identifiant)
                }
            },
            centre.addObserver(forName: .vigylOuvreLesRetours, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated {
                    OuvreurDeFenêtres.partagé.vigie?.rubriqueDemandée = Rubrique.retours.rawValue
                    OuvreurDeFenêtres.partagé.ouvre(FenêtrePrincipale.identifiant)
                }
            },
            centre.addObserver(forName: .vigylOuvreLeNettoyage, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated {
                    OuvreurDeFenêtres.partagé.vigie?.rubriqueDemandée = Rubrique.ménage.rawValue
                    OuvreurDeFenêtres.partagé.ouvre(FenêtrePrincipale.identifiant)
                }
            },
        ]
    }

    func ouvre(_ identifiant: String) {
        action?(id: identifiant)
        NSApplication.shared.activate()
    }
}

/// L'œil de la barre, seul à se redessiner pendant le clignotement.
private struct ŒilDeLaBarre: View {
    let alerte: Bool, miseÀJour: Bool
    @State private var allumé = true
    @State private var lueur: NSImage?
    @Environment(\.colorScheme) private var schéma

    var body: some View {
        let _ = SurveillantPrincipal.partagé.compte(String(localized: "bascule de l'œil de la barre", comment: "Compte d'une pause de l'acteur principal"))
        Group {
            if alerte {
                Image(nsImage: allumé ? IcôneDeLaBarre.alerte : IcôneDeLaBarre.œilÉteint)
                    .accessibilityLabel(String(localized: "Vigyl : quelque chose d'anormal à regarder", comment: "Étiquette d'accessibilité de l'icône rouge de la barre de menus"))
            } else if miseÀJour, let lueur {
                Image(nsImage: lueur)
                    .accessibilityLabel(String(localized: "Vigyl : une mise à jour est prête", comment: "Étiquette d'accessibilité de l'icône de la barre de menus"))
            } else {
                Image(systemName: "eye")
                    .accessibilityLabel("Vigyl")
            }
        }
        // Le clignotement ne tourne que pendant une alerte ou une mise à jour : rien ne se réveille sinon.
        .task(id: "\(alerte) \(miseÀJour) \(schéma)") {
            allumé = true
            lueur = nil
            if miseÀJour, !alerte { await LueurDeMiseÀJour.déroule(sombre: schéma == .dark) { lueur = $0 } }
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
        let infos = response.notification.request.content.userInfo
        let vérification = infos["vérification"] as? String, ménage = infos["ménage"] != nil, retours = infos["retours"] as? String
        await MainActor.run {
            if let retours { CheminDesRetours.partagé.cible = .init(retours); NotificationCenter.default.post(name: .vigylOuvreLesRetours, object: nil); return }
            if ménage { NotificationCenter.default.post(name: .vigylOuvreLeNettoyage, object: nil); return }
            NotificationCenter.default.post(name: .vigylOuvreLAccueil, object: nil,
                                            userInfo: vérification.map { ["vérification": $0] })
        }
    }
}
