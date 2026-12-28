//  PagesRéunies.swift
//  Vigyl
//
//  LES PAGES QUI EN RÉUNISSENT PLUSIEURS (23 décembre 2026). Sécurité tient les quatre pages qui parlent du
//  Mac lui même ; Réglages, l'IA et le log. Chaque page garde sa rubrique : le choix de l'onglet EST la
//  rubrique affichée, donc un lien venu de l'accueil ou d'une notification ouvre le bon onglet tout seul.

import SwiftUI

/// Les onglets d'une page, le même dessin partout : alignés à gauche, sous la barre.
struct OngletsDePage<Choix: Hashable>: View {
    let pages: [(choix: Choix, titre: String)]
    @Binding var choix: Choix

    var body: some View {
        HStack {
            Picker("", selection: $choix) {
                ForEach(pages, id: \.choix) { p in Text(verbatim: p.titre).tag(p.choix) }
            }
            .pickerStyle(.segmented).labelsHidden().fixedSize()
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 24).padding(.top, 14).padding(.bottom, 6)
    }
}

// MARK: - Sécurité

/// QUATRE TUILES QUI SONT AUSSI LES ONGLETS : on lit d'un regard ce qui attend et où, avant d'ouvrir quoi que
/// ce soit. Sans rien choisir, la page s'ouvre sur la première qui a quelque chose à regarder.
struct VueSécurité: View {
    @Environment(Vigie.self) private var vigie
    @Binding var rubrique: Rubrique
    @State private var première: Rubrique = .posture

    private var choisie: Rubrique { Rubrique.pagesDeSécurité.contains(rubrique) ? rubrique : première }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(Rubrique.sécurité.titre).font(.system(size: 30, weight: .semibold))
                    Text("Les réglages qui gardent ton Mac, et ce qui s'y lance sans toi.")
                        .font(.system(size: 15)).foregroundStyle(Thème.texteSecondaire)
                }
                HStack(spacing: 10) { ForEach(Rubrique.pagesDeSécurité) { tuile($0) } }
            }
            .padding(.horizontal, 24).padding(.top, 24).padding(.bottom, 6)
            Group { switch choisie {
            case .shield: VueShield()
            case .surface: VueSurface()
            case .applications: VueApplications()
            default: VuePosture()
            } }
            // 10 points : les lignes d'une liste commencent alors sous le bord des tuiles, à 24.
            .padding(.horizontal, 10)
        }
        .onChange(of: rubrique, initial: true) { _, r in
            if r == .sécurité { première = Rubrique.pagesDeSécurité.first { àRegarder($0) > 0 } ?? .posture }
        }
    }

    private func àRegarder(_ r: Rubrique) -> Int {
        switch r {
        case .posture: vigie.réglagesÀRevoir.count
        case .shield: vigie.démarragesÀTrancher
        case .surface: vigie.surfaceÀTrancher
        case .applications: vigie.identitésÀTrancher
        default: 0
        }
    }

    private func compte(_ r: Rubrique) -> String {
        switch r {
        case .posture: String(localized: "\(vigie.contrôles.count) contrôles", comment: "Accordé au pluriel par le catalogue")
        case .shield: String(localized: "\(vigie.élémentsShield.count) éléments", comment: "Accordé au pluriel par le catalogue")
        case .surface: String(localized: "\(vigie.fichiersSurface.count) fichiers", comment: "Accordé au pluriel par le catalogue")
        default: String(localized: "\(vigie.applicationsVues) apps", comment: "Tuile de la page Sécurité ; accordé au pluriel par le catalogue")
        }
    }

    private func tuile(_ r: Rubrique) -> some View {
        let n = àRegarder(r), ouverte = r == choisie
        return Button { withAnimation(.snappy(duration: 0.2)) { rubrique = r } } label: {
            HStack(spacing: 12) {
                CarréTeinté(symbole: r.symbole, couleur: n > 0 ? Thème.orange : (ouverte ? Thème.bleu : Thème.texteSecondaire), côté: 32)
                VStack(alignment: .leading, spacing: 2) {
                    Text(r.titre).font(.system(size: 13.5, weight: .semibold)).foregroundStyle(Thème.texte)
                    Text(n > 0 ? String(localized: "\(n) à regarder", comment: "Texte de Vigyl") : compte(r))
                        .font(.system(size: 12, weight: n > 0 ? .semibold : .regular).monospacedDigit())
                        .foregroundStyle(n > 0 ? Thème.orange : Thème.texteSecondaire)
                }
                .lineLimit(1).minimumScaleFactor(0.85)
                Spacer(minLength: 0)
            }
            .padding(12)
            .frame(maxWidth: .infinity)
            .background(ouverte ? Thème.bleu.opacity(0.10) : Thème.carte, in: .rect(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(ouverte ? Thème.bleu.opacity(0.55) : Thème.liseré, lineWidth: 1))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(ouverte ? .isSelected : [])
    }
}

// MARK: - Réglages

/// Les réglages de Vigyl, les modèles d'IA et le log : trois choses qu'on règle ou qu'on copie, pas qu'on surveille.
struct PageDesRéglages: View {
    @Binding var rubrique: Rubrique

    var body: some View {
        VStack(spacing: 0) {
            let développeur = Développeur.partagé.visible
            OngletsDePage(pages: [(.réglages, String(localized: "Général", comment: "Onglet de la page Réglages")), (.connexions, Rubrique.connexions.titre)]
                          + (développeur ? [(.log, Rubrique.log.titre)] : []), choix: $rubrique)
            switch rubrique {
            case .connexions: VueConnexions()
            case .log where développeur: VueLog()
            default: VueRéglages()
            }
        }
    }
}
