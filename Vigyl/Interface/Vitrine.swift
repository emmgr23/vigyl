//  Vitrine.swift
//  Vigyl
//
//  Le schéma « Vigyl Captures » lance l'app avec VIGYL_CAPTURES=<dossier> : elle dessine chaque vue
//  dans une fenêtre, l'écrit en PNG, et se ferme. L'aperçu d'Xcode aurait suffi, mais il ne sait pas
//  charger Vigyl (« Failed linking @rpath/Vigyl.debug.dylib », 22 décembre 2026, YARA-X lié en
//  statique, `hypothèse`).

#if DEBUG
import AppKit
import SwiftUI

@MainActor enum Vitrine {
    /// Le dossier demandé par le schéma ; nil dans un lancement ordinaire.
    static let dossier = ProcessInfo.processInfo.environment["VIGYL_CAPTURES"].map { URL(fileURLWithPath: $0, isDirectory: true) }

    /// Dessine tout, puis ferme l'app.
    static func photographie() async {
        guard let dossier else { return }
        NSApplication.shared.setActivationPolicy(.accessory)
        try? FileManager.default.createDirectory(at: dossier, withIntermediateDirectories: true)
        let v = MacFictif.vigie(), w = MacFictif.widgets()
        // Le disque d'abord : l'accueil le montre aussi.
        Ménage.partagé.montreLeMacFictif(disques: [MacFictif.disque], mesures: [], applications: MacFictif.apps, simulateurs: [])
        let journal = MacFictif.journal
        JournalDuDisque.partagé.montreLeMacFictif(journal.points, journal.écritures,
                                                  états: Dictionary(uniqueKeysWithValues: journal.écritures.map { ($0.id, $0.lieu.hasSuffix("/Downloads") ? .parti : .là) }))
        do {
            let racineSonde = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/bin/sh")
            p.arguments = ["-c", ###"""
exec > sonde-essai.txt 2>&1
export GIT_TERMINAL_PROMPT=0 LANG=en_US.UTF-8
../Outils/publier-sur-github.sh "Update to the 1.0 build" < /dev/null
echo "code $?"
echo FINI

"""###]
            p.currentDirectoryURL = racineSonde.appendingPathComponent("_a_supprimer")
            try? p.run()
            while p.isRunning { try? await Task.sleep(for: .milliseconds(200)) }
            exit(0)
        }
        await capture("overview", 1280, 1130) { fenêtre(.ensemble, vigie: v) }
        // L'inspecteur de SwiftUI ne se dessine pas hors de l'écran (textes noirs, bandes blanches) : le
        // même panneau, posé à côté de la fenêtre comme l'app le pose.
        await capture("assistant", 1400, 860) {
            HStack(spacing: 0) {
                fenêtre(.ensemble, vigie: v).frame(width: 940)
                Rectangle().fill(Thème.liseréFort).frame(width: 1)
                VueAssistant().padding(.top, 30).environment(v).environment(MacFictif.assistant(ouvert: true)).environment(MacFictif.connexions())
                    .background(Thème.fenêtre)
            }
        }
        await capture("network", 1280, 860) { fenêtre(.narc, vigie: v) }
        await capture("virus-scan", 1280, 860) { fenêtre(.bases, vigie: v) }
        await capture("security", 1280, 860) { fenêtre(.shield, vigie: v) }
        await capture("alerts", 1280, 860) { fenêtre(.historique, vigie: v) }
        await capture("crypto", 1280, 860) { fenêtre(.crypto, vigie: MacFictif.vigie(portefeuilleDouteux: true)) }
        await capture("settings", 900, 2_700) { VueRéglages().environment(v).environment(MacFictif.assistant(ouvert: false)) }
        await capture("apps", 1100, 900) { ScrollView { GrilleDesApps().padding(24) }.background(Thème.fenêtre) }
        await capture("apps-clair", 1100, 900, sombre: false) { ScrollView { GrilleDesApps().padding(24) }.background(Thème.fenêtre) }
        await capture("widgets", 1240, 580, nue: true) { bureau(v, w) }
        Nettoyage.partagé.montreLeMacFictif(MacFictif.nettoyage, sensibles: 3, programmes: 187)
        await capture("cleanup", 1280, 860) { fenêtre(.ménage, vigie: v) }
        Nettoyage.partagé.partie = .apps
        await capture("uninstall", 1280, 860) { fenêtre(.ménage, vigie: v) }
        Nettoyage.partagé.recommence()
        Nettoyage.partagé.partie = .place
        await capture("journal", 1280, 1300) { fenêtre(.ménage, vigie: v) }
        // Le panneau de l'œil : des apps d'Apple tiennent lieu d'icônes masquées.
        IcônesDeLaBarre.partagé.montreLeMacFictif(.prêt, MacFictif.icônesRangées, masquées: Set(MacFictif.icônesRangées.map(\.id)))
        await capture("eye", 380, 420, nue: true) { Console().environment(v).frame(maxHeight: .infinity, alignment: .top).background(Color(red: 0.13, green: 0.14, blue: 0.17)) }
        let a = MacFictif.vigie(alerte: true)
        await capture("alert", 380, 860, nue: true) { Console().environment(a).frame(maxHeight: .infinity, alignment: .top).background(Color(red: 0.13, green: 0.14, blue: 0.17)) }
        exit(0)
    }

    private static func capture<V: View>(_ nom: String, _ l: CGFloat, _ h: CGFloat, nue: Bool = false, sombre: Bool = true, @ViewBuilder _ vue: () -> V) async {
        let style: NSWindow.StyleMask = nue ? [.borderless] : [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
        let f = NSWindow(contentRect: NSRect(x: 40, y: 40, width: l, height: h), styleMask: style, backing: .buffered, defer: false)
        f.isReleasedWhenClosed = false
        f.titlebarAppearsTransparent = true
        f.titleVisibility = .hidden
        f.appearance = NSAppearance(named: sombre ? .darkAqua : .aqua)
        let hôte = NSHostingView(rootView: vue().frame(width: l, height: h))
        hôte.sizingOptions = []
        f.contentView = hôte
        f.setContentSize(NSSize(width: l, height: h))
        f.orderBack(nil)
        // 2,5 s : les vues lisent leurs valeurs dans une tâche, et les courbes s'animent à l'arrivée.
        try? await Task.sleep(for: .seconds(2.5))
        // Le cadre de la fenêtre et pas son seul contenu : les trois boutons et les coins en font partie.
        if let cadre = f.contentView?.superview ?? f.contentView,
           // Deux pixels par point, quel que soit l'écran où la fenêtre est tombée.
           let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(cadre.bounds.width * 2), pixelsHigh: Int(cadre.bounds.height * 2), bitsPerSample: 8,
                                      samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) {
            rep.size = cadre.bounds.size
            cadre.cacheDisplay(in: cadre.bounds, to: rep)
            try? rep.representation(using: .png, properties: [:])?.write(to: dossier!.appendingPathComponent("\(nom).png"))
        }
        f.close()
    }

    /// La fenêtre entière, telle que l'app l'ouvre.
    private static func fenêtre(_ rubrique: Rubrique, vigie: Vigie, assistant ouvert: Bool = false) -> some View {
        vigie.rubriqueDemandée = rubrique.rawValue
        return FenêtrePrincipale()
            .environment(vigie).environment(MacFictif.assistant(ouvert: ouvert)).environment(MacFictif.connexions())
            .environment(Bancs()).environment(MacFictif.widgets())
    }

    /// La barre de menus et trois panneaux, sur un fond de bureau.
    private static func bureau(_ v: Vigie, _ w: Widgets) -> some View {
        ZStack(alignment: .top) {
            LinearGradient(colors: [Color(red: 0.23, green: 0.37, blue: 0.70), Color(red: 0.36, green: 0.23, blue: 0.56), Color(red: 0.11, green: 0.12, blue: 0.20)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            VStack(spacing: 14) {
                HStack(spacing: 12) {
                    Spacer()
                    Image(systemName: "eye").font(.system(size: 15))
                    ForEach(w.placés) { ÉtiquetteDeWidget(widget: $0, widgets: w, vigie: v) }
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 24).frame(height: 34).background(.black.opacity(0.25))
                HStack(alignment: .top, spacing: 18) {
                    ForEach([WidgetDeBarre.processeur, .mémoire, .réseau]) { x in
                        // Le verre de macOS ne se dessine pas hors de l'écran : un voile sombre à sa place.
                        DétailDeWidget(widget: x).background(Color(red: 0.12, green: 0.13, blue: 0.20).opacity(0.82), in: .rect(cornerRadius: 20, style: .continuous))
                    }
                }
                Spacer(minLength: 0)
            }
        }
        .environment(v).environment(w)
    }
}
#endif
