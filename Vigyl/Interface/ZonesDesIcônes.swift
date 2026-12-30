//  ZonesDesIcônes.swift
//  Vigyl

import AppKit
import SwiftUI

struct ZonesDesIcônes: View {
    typealias Ligne = IcônesDeLaBarre.Ligne
    typealias Choix = IcônesDeLaBarre.Choix
    private var i: IcônesDeLaBarre { .partagé }
    private var micro: IcôneDuMicro { .partagé }
    /// La ligne que survole une app glissée.
    @State private var visée: Choix?
    /// L'app sous la souris : son nom s'affiche au dessus.
    @State private var survolée: String?
    /// L'app dont le petit menu est ouvert.
    @State private var ouverte: String?
    @State private var aide = false
    init(survolée: String? = nil, visée: Choix? = nil) { _survolée = State(initialValue: survolée); _visée = State(initialValue: visée) }

    private var actif: Bool { i.état == .prêt && i.concurrent == nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(spacing: 0) {
                ligne(.visible)
                LiseréDeLigne(retrait: 0)
                ligne(.masquée)
                LiseréDeLigne(retrait: 0)
                ligne(.jamais)
            }
            .surfaceDeCarte(rayon: 14).repère("barre.zones")
            commandes
            if micro.refusée {
                Text("Cette version de macOS ne laisse plus Vigyl cacher l'icône du micro. Tes autres icônes ne changent pas.")
                    .font(.system(size: 12.5)).foregroundStyle(Thème.orange).fixedSize(horizontal: false, vertical: true)
            }
        }
        .disabled(!actif).opacity(actif ? 1 : 0.55)
    }

    // MARK: Les mots

    private static func titre(_ c: Choix) -> String {
        switch c {
        case .visible: String(localized: "Barre de menus", comment: "Titre d'une rubrique, et première ligne des icônes")
        case .masquée: String(localized: "Sous l'œil", comment: "Barre de menus, zone")
        case .jamais: String(localized: "Jamais", comment: "Barre de menus, zone")
        }
    }
    private static func symbole(_ c: Choix) -> String {
        switch c { case .visible: "menubar.rectangle"; case .masquée: "eye"; case .jamais: "eye.slash" }
    }

    // MARK: Une ligne

    private func ligne(_ c: Choix) -> some View {
        let toutes = i.lignes.filter { $0.choix == c }
        let ouvertes = toutes.filter(\.ouverte), fermées = toutes.filter { !$0.ouverte }
        let reçoit = visée == c
        return HStack(alignment: .top, spacing: 0) {
            HStack(spacing: 9) {
                Image(systemName: Self.symbole(c)).font(.system(size: 13, weight: .medium)).foregroundStyle(reçoit ? Thème.bleu : Thème.texteTertiaire).frame(width: 20)
                Text(Self.titre(c)).font(.system(size: 13, weight: .medium)).foregroundStyle(Thème.texte)
            }
            .frame(width: 134, height: Self.côté, alignment: .leading)
            RangéeQuiPasseÀLaLigne(espace: 2) {
                ForEach(ouvertes) { icône($0) }
                if !ouvertes.isEmpty, !fermées.isEmpty {
                    Rectangle().fill(Thème.liseréFort).frame(width: 1, height: 16).padding(.horizontal, 7).frame(height: Self.côté)
                }
                ForEach(fermées) { icône($0) }
            }
            .frame(maxWidth: .infinity, minHeight: Self.côté, alignment: .topLeading)
        }
        .padding(.horizontal, 16).padding(.vertical, 11)
        .background(Thème.bleu.opacity(reçoit ? 0.12 : 0), in: .rect(cornerRadius: 10, style: .continuous).inset(by: 4))
        .contentShape(.rect)
        .dropDestination(for: String.self) { ids, _ in
            guard let l = i.lignes.first(where: { ids.contains($0.id) }), l.choix != c else { return false }
            withAnimation(.snappy) { i.choisis(l, c) }
            return true
        } isTargeted: { dessus in
            if dessus { visée = c } else if visée == c { visée = nil }
        }
        .animation(.snappy(duration: 0.18), value: visée)
    }

    // MARK: Une app

    /// 34 points de côté pour 24 d'icône : 26 apps par ligne à 1 100 points, et une cible assez grande.
    private static let côté: CGFloat = 34

    private func dessin(_ l: Ligne) -> some View {
        SigneDIcône(ligne: l, côté: 24, symbole: 15)
            .foregroundStyle(l.système || micro.écoutent.isEmpty ? Thème.texteSecondaire : Thème.orange)
            .frame(width: Self.côté, height: Self.côté)
    }

    private func nom(_ l: Ligne) -> String {
        l.ouverte ? l.nom : l.système ? String(localized: "\(l.nom), pas dans la barre en ce moment", comment: "Barre de menus, au survol ; une icône de macOS") : String(localized: "\(l.nom), pas ouverte", comment: "Barre de menus, au survol ; un nom d'app")
    }

    /// Glisser, ou cliquer : le petit menu fait la même chose, sans la souris et avec VoiceOver.
    private func icône(_ l: Ligne) -> some View {
        let dessus = survolée == l.id
        return Button { ouverte = l.id } label: {
            dessin(l)
                // Les fermées restent lisibles : à 0,35 l'icône se reconnaît encore sur le fond sombre.
                .opacity(l.ouverte || dessus ? 1 : 0.35)
                .background(Color.primary.opacity(dessus ? 0.09 : 0), in: .rect(cornerRadius: 9, style: .continuous))
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .draggable(l.id) { dessin(l) }
        .onHover { oui in if oui { survolée = l.id } else if survolée == l.id { survolée = nil } }
        .overlay(alignment: .top) {
            if dessus, ouverte == nil {
                Text(nom(l)).font(.system(size: 12, weight: .medium)).foregroundStyle(Thème.texte).lineLimit(1).fixedSize()
                    .padding(.horizontal, 9).frame(height: 24)
                    .background(Thème.relief, in: .capsule).overlay(Capsule().strokeBorder(Thème.liseréFort, lineWidth: 1))
                    .shadow(color: .black.opacity(0.28), radius: 8, y: 3)
                    .offset(y: -27).allowsHitTesting(false).accessibilityHidden(true)
            }
        }
        .zIndex(dessus ? 1 : 0)
        .popover(isPresented: Binding(get: { ouverte == l.id }, set: { if !$0, ouverte == l.id { ouverte = nil } }), arrowEdge: .bottom) { choix(l) }
        .accessibilityLabel(nom(l)).accessibilityValue(Self.titre(l.choix))
    }

    private func choix(_ l: Ligne) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(l.nom).font(.system(size: 12, weight: .medium)).foregroundStyle(Thème.texteSecondaire).lineLimit(1).padding(.horizontal, 8).padding(.vertical, 5)
            ForEach(Choix.allCases, id: \.self) { c in
                Button { ouverte = nil; if l.choix != c { withAnimation(.snappy) { i.choisis(l, c) } } } label: {
                    HStack(spacing: 8) {
                        Image(systemName: Self.symbole(c)).font(.system(size: 12, weight: .medium)).frame(width: 18)
                        Text(Self.titre(c)).font(.system(size: 13))
                        Spacer(minLength: 16)
                        Image(systemName: "checkmark").font(.system(size: 11, weight: .semibold)).opacity(l.choix == c ? 1 : 0)
                    }
                    .foregroundStyle(Thème.texte).padding(.horizontal, 8).frame(height: 28).contentShape(.rect)
                }
                .buttonStyle(.ligneDuPanneau)
                .accessibilityAddTraits(l.choix == c ? .isSelected : [])
            }
        }
        .padding(6).frame(width: 210)
    }

    // MARK: Les commandes

    private var commandes: some View {
        HStack(spacing: 10) {
            Button(i.replié ? String(localized: "Montrer dans la barre", comment: "Barre de menus, bouton") : String(localized: "Ranger", comment: "Barre de menus, bouton")) { i.bascule() }
                .buttonStyle(.neutrePetit).disabled(!i.active)
            Menu {
                Picker("Durée", selection: Bindable(i).délai) { ForEach(IcônesDeLaBarre.délais, id: \.self) { Text(Self.durée($0)).tag($0) } }
                    .pickerStyle(.inline).labelsHidden()
            } label: {
                HStack(spacing: 5) {
                    Text(Self.durée(i.délai)).font(.system(size: 12.5))
                    Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold))
                }
                .foregroundStyle(Thème.texteSecondaire).frame(height: 28).contentShape(.rect)
            }
            .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
            Spacer()
            Button { aide = true } label: {
                Image(systemName: "questionmark.circle").font(.system(size: 15)).foregroundStyle(Thème.texteTertiaire).frame(width: 28, height: 28).contentShape(.rect)
            }
            .buttonStyle(.plain).accessibilityLabel(Text("Aide et autres réglages"))
            .popover(isPresented: $aide, arrowEdge: .bottom) { fiche }
        }
    }

    private static func durée(_ d: Int) -> String {
        d == 0 ? String(localized: "jusqu'à ce que je les range", comment: "Barre de menus, délai") : String(localized: "pendant \(d) secondes", comment: "Barre de menus, délai")
    }

    // MARK: L'aide

    private var fiche: some View {
        VStack(alignment: .leading, spacing: 13) {
            note("arrow.left.and.right", String(localized: "Pour changer l'ordre des icônes, garde ⌘ appuyé et glisse une dans la barre.", comment: "Barre de menus"))
            note("mic", micro.existe
                 ? String(localized: "L'icône du micro se range comme les autres : cachée, elle est sous l'œil tant qu'une app écoute. Elle revient dans la barre si une caméra s'allume, ou quand ta souris y va. Vigyl ne touche pas au point orange de macOS.", comment: "Barre de menus, icône du micro")
                 : String(localized: "La pastille du micro reste : macOS 27.3 l'affiche tant qu'une app écoute, et ne laisse aucune app la cacher.", comment: "Barre de menus, indicateurs de macOS"))
            if i.lignes.contains(where: { $0.id == ListeDeLaBarre.modeJeu }) {
                note("gamecontroller", String(localized: "La fusée est à macOS : c'est son mode Jeu, là quand un jeu est ouvert. La ranger ne change rien au jeu.", comment: "Barre de menus, icône de macOS"))
            }
            if i.lignes.contains(where: { $0.id == ListeDeLaBarre.indicateur }) {
                note(VueIcônesDeLaBarre.symbole, String(localized: "« Une app contrôle ce Mac » est l'avertissement de macOS. Cachée, l'icône ne te préviendra plus.", comment: "Barre de menus, indicateur de macOS")
                     + (i.contrôleurs.isEmpty ? "" : " " + String(localized: "Depuis une heure : \(i.contrôleurs.formatted(.list(type: .and))).", comment: "Barre de menus, indicateur de macOS ; des noms d'apps")))
            }
            if !AXIsProcessTrusted() {
                note("hand.tap", String(localized: "Pour qu'un clic sous l'œil ouvre aussi le menu, autorise Vigyl dans Accessibilité. S'il y est déjà, retire le puis ajoute le de nouveau.", comment: "Barre de menus"))
            }
            HStack(spacing: 8) {
                Button("Tout remettre dans la barre") { aide = false; withAnimation(.snappy) { i.remetsTout() } }.disabled(i.lignes.allSatisfy { $0.choix == .visible })
                if !AXIsProcessTrusted() {
                    Button(String(localized: "Ouvrir Accessibilité", comment: "Barre de menus, bouton")) {
                        if let u = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") { NSWorkspace.shared.open(u) }
                    }
                }
            }
            .buttonStyle(.neutrePetit).padding(.top, 3)
        }
        .padding(18).frame(width: 400, alignment: .leading)
    }
    private func note(_ symbole: String, _ texte: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: symbole).font(.system(size: 12, weight: .medium)).foregroundStyle(Thème.texteTertiaire).frame(width: 18)
            Text(texte).font(.system(size: 12.5)).foregroundStyle(Thème.texteSecondaire).fixedSize(horizontal: false, vertical: true)
        }
    }
}
