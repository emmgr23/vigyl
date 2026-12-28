//  VueIcônesDeLaBarre.swift
//  Vigyl
//
//  L'ONGLET « ICÔNES DES APPS » DE LA BARRE DE MENUS : ce qui empêche Vigyl d'agir, s'il y a quelque chose, puis
//  les trois zones (`ZonesDesIcônes`).

import AppKit
import SwiftUI

struct VueIcônesDeLaBarre: View {
    private var i: IcônesDeLaBarre { .partagé }
    static let symbole = "macwindow.and.cursorarrow"
    static func ouvreLesRéglages() {
        if let u = URL(string: "x-apple.systempreferences:com.apple.ControlCenter-Settings.extension") { NSWorkspace.shared.open(u) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            if let c = i.concurrent {
                avis("exclamationmark.triangle", Thème.orange, String(localized: "\(c) est ouvert", comment: "Barre de menus, avis ; un nom d'app"),
                     String(localized: "Deux apps ne peuvent pas ranger la même barre : quitte la, et Vigyl prend le relais. Tes choix sont gardés.", comment: "Barre de menus, avis")) {
                    Button(String(localized: "Fermer \(c) et reprendre la barre", comment: "Barre de menus, bouton ; un nom d'app")) { i.fermeLeConcurrent() }.buttonStyle(.plein)
                    // Sinon elle revient au prochain démarrage du Mac, avant Vigyl.
                    Button(String(localized: "Voir ce qui s'ouvre au démarrage", comment: "Barre de menus, bouton")) {
                        if let u = URL(string: "x-apple.systempreferences:com.apple.LoginItems-Settings.extension") { NSWorkspace.shared.open(u) }
                    }.buttonStyle(.neutre)
                }
            }
            switch i.état {
            case .inconnu, .vérifie:
                HStack(spacing: 10) {
                    ProgressView().controlSize(.small)
                    Text("Vigyl vérifie que macOS accepte ses changements").font(.system(size: 13)).foregroundStyle(Thème.texteSecondaire)
                }
                .padding(16).frame(maxWidth: .infinity, alignment: .leading).surfaceDeCarte()
            case .sansAccès:
                avis("lock", Thème.orange, String(localized: "Il manque l'accès complet au disque", comment: "Barre de menus, avis"),
                     String(localized: "macOS garde la liste des icônes dans un dossier protégé. Autorise Vigyl dans Réglages Système, puis reviens ici.", comment: "Barre de menus, avis")) {
                    ouvre(String(localized: "Ouvrir Réglages Système", comment: "Bouton"), "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles")
                    revérifie
                }
            case .àAutoriser:
                avis("hand.tap", Thème.bleu, String(localized: "Une autorisation, une seule fois", comment: "Barre de menus, avis"),
                     String(localized: "macOS veut que tu désignes toi-même le fichier où il note les icônes de la barre. Vigyl ne change dedans que l'interrupteur des apps que tu choisis.", comment: "Barre de menus, avis")) {
                    Button(String(localized: "Choisir le fichier…", comment: "Barre de menus, bouton")) { i.demandeLeFichier() }.buttonStyle(.plein)
                }
            case .illisible:
                avis("questionmark.circle", Thème.orange, String(localized: "Vigyl ne sait pas masquer les icônes sur cette version de macOS", comment: "Barre de menus, avis"),
                     String(localized: "La réponse de macOS n'est pas celle attendue. Vigyl ne touche à rien. Les mêmes interrupteurs sont dans Réglages Système, Barre des menus.", comment: "Barre de menus, avis")) {
                    réglagesDeMacOS
                    revérifie
                }
            case .prêt: EmptyView()
            }
            if !i.lignes.isEmpty { ZonesDesIcônes() }
        }
        .task {
            if i.état != .prêt { await i.vérifie() } else { i.regardeLesApps() }
            await IcôneDuMicro.partagé.regarde()
        }
        // De retour de Réglages Système : la liste a pu changer, ou l'accès être donné.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            if i.état == .sansAccès { Task { await i.vérifie() } } else { i.regardeLesApps() }
        }
    }

    // MARK: Les pièces

    private var revérifie: some View {
        Button(String(localized: "Vérifier de nouveau", comment: "Barre de menus, bouton")) { Task { await i.vérifie() } }.buttonStyle(.neutre)
    }
    private var réglagesDeMacOS: some View {
        Button(String(localized: "Voir dans Réglages Système", comment: "Barre de menus, bouton")) { Self.ouvreLesRéglages() }
        .buttonStyle(.neutrePetit)
    }
    private func ouvre(_ titre: String, _ url: String) -> some View {
        Button(titre) { if let u = URL(string: url) { NSWorkspace.shared.open(u) } }.buttonStyle(.plein)
    }

    private func avis<Gestes: View>(_ symbole: String, _ couleur: Color, _ titre: String, _ texte: String, @ViewBuilder _ gestes: () -> Gestes) -> some View {
        HStack(alignment: .top, spacing: 14) {
            CarréTeinté(symbole: symbole, couleur: couleur, côté: 32)
            VStack(alignment: .leading, spacing: 5) {
                Text(titre).font(.system(size: 14, weight: .semibold)).foregroundStyle(Thème.texte)
                Text(texte).font(.system(size: 13)).foregroundStyle(Thème.texteSecondaire).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 10) { gestes() }.padding(.top, 6)
            }
            Spacer(minLength: 0)
        }
        .padding(16).surfaceDeCarte()
    }
}
