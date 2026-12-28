//  AccueilATraiter.swift
//  Vigyl
//
//  « À TRAITER », LA CARTE QUI REMPLACE LE BANDEAU ET LES CARTES D'ATTENTION DE L'ACCUEIL.
//
//  Une ligne par chose, deux gestes à droite : « C'était moi » (ou « Vu » pour ce qui est grave),
//  qui la fait partir pour de bon, et « Voir », qui ouvre sa rubrique. Le détail (que faire,
//  l'identifiant technique, le journal) se déplie au clic sur la ligne, il ne s'impose plus.
//  Les réglages de macOS à revoir tiennent sur une ligne à part, en pastilles.

import SwiftUI

struct CarteÀTraiter: View {
    @Environment(Assistant.self) private var assistant
    @Environment(Vigie.self) private var vigie
    let points: [PointDAttention]
    let réglages: [Contrôle]
    let voir: (PointDAttention) -> Void
    let reconnaît: (PointDAttention) -> Void
    let ouvreJournal: (Relevé.ID) -> Void
    let toutLeJournal: () -> Void
    let ouvreDéfenses: () -> Void
    let garde: (Contrôle) -> Void

    @State private var ouverte: String?
    @State private var tout = false

    /// 4 lignes visibles : un regard suffit pour les lire, au delà elles redeviennent une liste.
    static let lignesVisibles = 4

    var body: some View {
        let graves = points.filter(\.grave).count
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: graves > 0 ? "exclamationmark.triangle.fill" : (points.isEmpty ? "checkmark.circle" : "circle.fill"))
                    .font(.system(size: points.isEmpty || graves > 0 ? 15 : 8, weight: .semibold))
                    .foregroundStyle(graves > 0 ? Color.red : (points.isEmpty ? Color.secondary : Color.orange))
                    .frame(width: 18)
                Text(titre(graves: graves)).font(.headline).fixedSize()
                // Sur la même ligne : quand rien n'attend, la carte n'a pas à en faire trois.
                if points.isEmpty {
                    Text("Ça ne prouve pas que ton Mac est sain : c'est ce que Vigyl a mesuré.").font(.system(size: 12.5)).foregroundStyle(Thème.texteTertiaire).lineLimit(1)
                }
                Spacer(minLength: 8)
                Button(action: toutLeJournal) {
                    HStack(spacing: 3) {
                        Text("Alertes")
                        Image(systemName: "chevron.right").font(.caption2.weight(.semibold))
                    }
                    .font(.callout)
                }
                .buttonStyle(.borderless)
            }
            .padding(.horizontal, 16).padding(.vertical, 12)

            if !points.isEmpty {
                let visibles = tout ? points : Array(points.prefix(Self.lignesVisibles))
                ForEach(visibles) { p in
                    Divider().padding(.leading, 44)
                    ligne(p)
                }
                if points.count > Self.lignesVisibles {
                    Divider().padding(.leading, 44)
                    Button(tout ? String(localized: "Réduire", comment: "Carte À traiter")
                                : String(localized: "+ \(points.count - Self.lignesVisibles) autres", comment: "Carte À traiter")) {
                        withAnimation(.snappy(duration: 0.2)) { tout.toggle() }
                    }
                    .buttonStyle(.borderless)
                    .font(.callout)
                    .padding(.leading, 44).padding(.vertical, 9)
                }
            }

            if !réglages.isEmpty {
                Divider()
                ligneDesRéglages
            }
        }
        // Toute la hauteur offerte : à côté du « Jour du doute », les deux rectangles ont la même
        // hauteur, comme ceux de « Ton Mac en ce moment ».
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Thème.carte, in: .rect(cornerRadius: Thème.rayon, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Thème.rayon, style: .continuous)
            .strokeBorder(graves > 0 ? Thème.rouge.opacity(0.45) : Thème.liseré, lineWidth: 1))
    }

    private func titre(graves: Int) -> String {
        if points.isEmpty { return String(localized: "Rien à traiter", comment: "Carte À traiter") }
        if graves > 0 {
            return graves == 1 ? String(localized: "1 chose anormale à regarder", comment: "Carte À traiter")
                               : String(localized: "\(graves) choses anormales à regarder", comment: "Carte À traiter")
        }
        return points.count == 1 ? String(localized: "1 chose à traiter", comment: "Carte À traiter")
                                 : String(localized: "\(points.count) choses à traiter", comment: "Carte À traiter")
    }

    private func ligne(_ p: PointDAttention) -> some View {
        let dépliée = ouverte == p.id
        let teinte: Color = p.grave ? .red : .orange
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 12) {
                Button {
                    withAnimation(.snappy(duration: 0.18)) { ouverte = dépliée ? nil : p.id }
                } label: {
                    HStack(alignment: .center, spacing: 12) {
                        Circle().fill(teinte).frame(width: 7, height: 7).frame(width: 18)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(p.titre).font(.callout.weight(.medium)).lineLimit(1).truncationMode(.middle)
                            Text(p.pourquoi).font(.caption).foregroundStyle(.secondary)
                                .lineLimit(dépliée ? nil : 1)
                                .fixedSize(horizontal: false, vertical: dépliée)
                        }
                        Spacer(minLength: 8)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .modifier(SujetDeLaLigne(sujet: p.sujetÀExpliquer))
                if p.vu != nil {
                    Button(p.grave ? String(localized: "Vu", comment: "Carte À traiter") : String(localized: "C'était moi", comment: "Carte À traiter")) {
                        withAnimation(.snappy(duration: 0.2)) { reconnaît(p) }
                    }
                    .buttonStyle(.neutrePetit)
                }
                Button(String(localized: "Voir", comment: "Carte À traiter")) { voir(p) }
                    .buttonStyle(.neutrePetit)
            }
            if dépliée {
                VStack(alignment: .leading, spacing: 6) {
                    if let extrait = p.extrait { ExtraitDeCommande(texte: extrait) }
                    if let c = p.conseil {
                        Text("**Que faire :** \(c)").font(.caption).fixedSize(horizontal: false, vertical: true)
                    }
                    if let i = p.identifiant, !i.isEmpty {
                        Text(i).font(.caption2.monospaced()).foregroundStyle(.tertiary)
                            .textSelection(.enabled).lineLimit(3)
                    }
                    HStack(spacing: 14) {
                        if let r = p.relevé {
                            Button { ouvreJournal(r) } label: {
                                Label("Voir dans Alertes", systemImage: "bell").font(.caption)
                            }
                            .buttonStyle(.borderless)
                        }
                        if let s = p.sujetÀExpliquer {
                            Button { assistant.explique(s, vigie: vigie) } label: {
                                Label("Demander à l'assistant", systemImage: "sparkles").font(.caption)
                            }
                            .buttonStyle(.borderless)
                        }
                    }
                }
                .padding(.leading, 30)
                .transition(.opacity)
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 9)
    }

    /// Les réglages de macOS à revoir, en pastilles. Chacune ouvre un petit menu : Défenses, le
    /// panneau des Réglages Système qui le corrige, ou « Je le garde ainsi ».
    private var ligneDesRéglages: some View {
        HStack(alignment: .center, spacing: 10) {
            Image(systemName: "gearshape").font(.callout).foregroundStyle(.secondary).frame(width: 18)
            Text("Réglages de macOS à revoir").font(.callout).foregroundStyle(.secondary)
                .fixedSize()
            PucesÀLaLigne(espacement: 6) {
                ForEach(réglages) { c in
                    Menu {
                        Button("Voir dans Défenses", action: ouvreDéfenses)
                        if let u = c.lienRéglages {
                            Button("Ouvrir les Réglages Système") { NSWorkspace.shared.open(u) }
                        }
                        Divider()
                        Button("Je le garde ainsi") { withAnimation(.snappy(duration: 0.2)) { garde(c) } }
                    } label: {
                        HStack(spacing: 4) {
                            Text(c.nom)
                            Image(systemName: "chevron.down").font(.system(size: 8, weight: .bold))
                        }
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Color.orange)
                        .padding(.horizontal, 9).padding(.vertical, 4)
                        .background(Color.orange.opacity(0.12), in: .capsule)
                    }
                    // Un bouton nu : le style d'avant effaçait la pastille orange et ne laissait qu'une flèche (24 décembre 2026).
                    .menuStyle(.button).buttonStyle(.plain)
                    .menuIndicator(.hidden)
                    .fixedSize()
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16).padding(.vertical, 10)
    }
}

/// Rend la ligne explicable quand elle a un sujet ; sinon elle reste telle quelle et le clic droit
/// retombe sur l'explication de l'accueil.
private struct SujetDeLaLigne: ViewModifier {
    let sujet: SujetExplicable?
    func body(content: Content) -> some View {
        if let sujet { content.explicable(sujet) } else { content }
    }
}
