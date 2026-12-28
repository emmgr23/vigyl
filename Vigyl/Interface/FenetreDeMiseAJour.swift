//  FenetreDeMiseAJour.swift
//  Vigyl

import AppKit
import SwiftUI

@MainActor final class FenêtreDeMiseÀJour {
    static let partagé = FenêtreDeMiseÀJour()
    private var panneau: NSPanel?

    func ouvre() {
        let p = panneau ?? crée()
        panneau = p
        if !p.isVisible {
            // Au tiers haut de l'écran où est la souris : là où macOS pose ses propres questions.
            let é = NSScreen.screens.first { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) } ?? NSScreen.main
            if let z = é?.visibleFrame { p.setFrameTopLeftPoint(NSPoint(x: z.midX - p.frame.width / 2, y: z.maxY - z.height * 0.22)) }
        }
        NSApplication.shared.activate()
        p.makeKeyAndOrderFront(nil)
    }
    func ferme() { panneau?.orderOut(nil) }

    func crée() -> NSPanel {
        let c = NSHostingController(rootView: VueDeMiseÀJour(ferme: { FenêtreDeMiseÀJour.partagé.ferme() }))
        c.sizingOptions = .preferredContentSize
        // Sans quoi macOS ajoute la hauteur de la barre de titre, invisible ici : 32 points de vide en bas, mesurés.
        c.safeAreaRegions = []
        let p = NSPanel(contentViewController: c)
        p.styleMask = [.titled, .fullSizeContentView]
        p.titleVisibility = .hidden
        p.titlebarAppearsTransparent = true
        p.isMovableByWindowBackground = true
        p.level = .floating
        p.hidesOnDeactivate = false
        p.isReleasedWhenClosed = false
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        p.layoutIfNeeded()
        return p
    }
}

struct VueDeMiseÀJour: View {
    let ferme: () -> Void
    private var m: MiseÀJour { .partagé }

    var body: some View {
        HStack(alignment: .top, spacing: 18) {
            Image(nsImage: NSApplication.shared.applicationIconImage).resizable().interpolation(.high).frame(width: 60, height: 60).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                contenu
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 22).padding(.top, 24).padding(.bottom, 20)
        .frame(width: 440)
        .background(Thème.fenêtre)
        .onExitCommand { if case .enCours = m.état { return }; ferme() }
    }

    @ViewBuilder private var contenu: some View {
        if m.recherche {
            titre(String(localized: "Recherche d'une nouvelle version", comment: "Fenêtre de mise à jour"))
            ProgressView().progressViewStyle(.linear).padding(.top, 16)
            boutons { Button("Annuler") { ferme() }.buttonStyle(.neutre).keyboardShortcut(.cancelAction) }
        } else {
            switch m.état {
            case .prête(let p): disponible(p)
            case .enCours(let é): progrès(é)
            case .échec(let t):
                titre(String(localized: "Mise à jour arrêtée", comment: "Mise à jour"))
                texte(String(localized: "Rien n'a changé : \(t).", comment: "Mise à jour ; la raison"))
                boutons {
                    Button("Fermer") { ferme() }.buttonStyle(.neutre).keyboardShortcut(.cancelAction)
                    Button("Réessayer") { m.installe() }.buttonStyle(.plein).keyboardShortcut(.defaultAction)
                }
            case .rien:
                titre(m.réponse ?? String(localized: "Pas de réponse, réessaie dans un moment.", comment: "Mise à jour"))
                texte(Self.actuelle)
                boutons { Button("OK") { ferme() }.buttonStyle(.plein).keyboardShortcut(.defaultAction) }
            }
        }
    }

    // MARK: Les trois temps

    @ViewBuilder private func disponible(_ p: MiseÀJour.Proposition) -> some View {
        titre(String(localized: "Mise à jour disponible", comment: "Fenêtre de mise à jour"))
        VStack(alignment: .leading, spacing: 3) {
            Text(Self.nouvelle(p)).font(.system(size: 13, weight: .medium)).foregroundStyle(Thème.texte)
            Text(Self.actuelle).font(.system(size: 12.5)).foregroundStyle(Thème.texteSecondaire)
        }
        .fixedSize(horizontal: false, vertical: true).padding(.top, 8)
        if case .publiée(let v) = p, !v.notes.isEmpty {
            // Le texte de GitHub, tel quel : ni lien ni mise en forme, il vient d'ailleurs.
            ScrollView { Text(verbatim: v.notes).font(.system(size: 12.5)).foregroundStyle(Thème.texteSecondaire).frame(maxWidth: .infinity, alignment: .leading).padding(12) }
                .frame(height: 120).background(Thème.relief, in: .rect(cornerRadius: 10, style: .continuous)).padding(.top, 14)
        }
        boutons {
            Button("Annuler") { ferme() }.buttonStyle(.neutre).keyboardShortcut(.cancelAction)
            Button("Mettre à jour") { m.installe() }.buttonStyle(.plein).keyboardShortcut(.defaultAction)
        }
    }

    @ViewBuilder private func progrès(_ é: MiseÀJour.Étape) -> some View {
        HStack(alignment: .firstTextBaseline) {
            titre(CarteDeMiseÀJour.titre(é))
            Spacer(minLength: 12)
            Text(verbatim: "\(Int(m.avancement * 100)) %").font(.system(size: 13, weight: .medium).monospacedDigit()).foregroundStyle(Thème.texteSecondaire)
        }
        Capsule().fill(Thème.relief).frame(height: 6)
            .overlay(alignment: .leading) { GeometryReader { g in Capsule().fill(Thème.bleu).frame(width: max(6, g.size.width * m.avancement)) } }
            .animation(.linear(duration: 0.12), value: m.avancement)
            .padding(.top, 14)
            .accessibilityElement().accessibilityLabel(CarteDeMiseÀJour.titre(é)).accessibilityValue("\(Int(m.avancement * 100)) %")
        texte(CarteDeMiseÀJour.détail(é))
        boutons {
            // Plus possible une fois le remplacement commencé : il tient en un instant.
            Button("Annuler") { m.annule(); ferme() }.buttonStyle(.neutre).keyboardShortcut(.cancelAction).disabled(é == .remplacement).opacity(é == .remplacement ? 0.4 : 1)
        }
    }

    // MARK: Les pièces

    private static func nouvelle(_ p: MiseÀJour.Proposition) -> String {
        switch p {
        case .compilée(let app, let d):
            let v = (NSDictionary(contentsOf: app.appendingPathComponent("Contents/Info.plist"))?["CFBundleShortVersionString"] as? String) ?? MiseÀJour.version
            return String(localized: "Vigyl \(v), compilée le \(moment(d))", comment: "Fenêtre de mise à jour ; un numéro de version et une date")
        case .publiée(let v): return String(localized: "Vigyl \(v.numéro), \(Octets.lisible(v.octets))", comment: "Fenêtre de mise à jour ; un numéro de version et une taille")
        }
    }
    private static var actuelle: String {
        guard let d = MiseÀJour.partagé.installée else { return String(localized: "Tu as la version \(MiseÀJour.version).", comment: "Fenêtre de mise à jour") }
        return String(localized: "Tu as la version \(MiseÀJour.version), compilée le \(moment(d)).", comment: "Fenêtre de mise à jour ; un numéro de version et une date")
    }
    private static func moment(_ d: Date) -> String { d.formatted(.dateTime.day().month(.abbreviated).hour().minute().locale(Langue.locale)) }

    private func titre(_ t: String) -> some View {
        Text(t).font(.system(size: 15, weight: .semibold)).foregroundStyle(Thème.texte).fixedSize(horizontal: false, vertical: true)
    }
    private func texte(_ t: String) -> some View {
        Text(t).font(.system(size: 12.5)).foregroundStyle(Thème.texteSecondaire).fixedSize(horizontal: false, vertical: true).padding(.top, 8)
    }
    private func boutons<B: View>(@ViewBuilder _ b: () -> B) -> some View {
        HStack(spacing: 10) { Spacer(); b() }.padding(.top, 20)
    }
}
