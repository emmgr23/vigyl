//  CarteDAirDrop.swift
//  Vigyl
//
//  LA PASTILLE D'AIRDROP, DANS LA PAGE BARRE DE MENUS : un interrupteur, ce qu'il coûte, et le chemin vers ceux
//  qu'Apple montre déjà (vidéos, captures d'écran), que Vigyl ne refait pas. Voir `PastilleDAirDrop`.

import AppKit
import SwiftUI

struct CarteDAirDrop: View {
    @Environment(Vigie.self) private var vigie
    private var p: PastilleDAirDrop { .partagé }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "dot.radiowaves.left.and.right").font(.system(size: 13, weight: .medium)).foregroundStyle(Thème.texteTertiaire)
                .frame(width: 20, height: 18).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 5) {
                Text("Cacher la pastille d'AirDrop").font(.system(size: 13, weight: .medium)).foregroundStyle(Thème.texte).frame(height: 18)
                Text(p.refusée ? String(localized: "macOS n'a pas gardé le changement. La pastille d'AirDrop reste comme elle était.", comment: "Barre de menus, pastille d'AirDrop")
                               : String(localized: "Elle porte les boutons Accepter et Refuser. Sans elle, l'envoi d'une autre personne peut ne pas arriver. Entre tes propres appareils, il n'y a rien à accepter.", comment: "Barre de menus, pastille d'AirDrop"))
                    .font(.system(size: 12)).foregroundStyle(p.refusée ? Thème.orange : Thème.texteTertiaire).fixedSize(horizontal: false, vertical: true)
                Button(String(localized: "Vidéos et captures d'écran : dans Réglages Système", comment: "Barre de menus, bouton vers la page Live Activities de macOS")) { VueIcônesDeLaBarre.ouvreLesRéglages() }
                    .buttonStyle(.plain).font(.system(size: 12, weight: .medium)).foregroundStyle(Thème.bleu).padding(.top, 2)
            }
            Spacer(minLength: 12)
            Toggle("Cacher la pastille d'AirDrop", isOn: Binding(get: { p.cachée }, set: { bascule($0) }))
                .toggleStyle(.switch).controlSize(.small).labelsHidden()
        }
        .padding(.horizontal, 16).padding(.vertical, 14).surfaceDeCarte(rayon: 14)
        .onAppear { p.regarde() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in p.regarde() }
    }

    private func bascule(_ oui: Bool) {
        p.cache(oui)
        vigie.trace("widgets", p.refusée ? String(localized: "pastille d'AirDrop : macOS n'a pas gardé le changement", comment: "Texte de Vigyl : trace, constat ou notification")
                    : p.cachée ? String(localized: "pastille d'AirDrop : cachée", comment: "Texte de Vigyl : trace, constat ou notification")
                    : String(localized: "pastille d'AirDrop : rendue à macOS", comment: "Texte de Vigyl : trace, constat ou notification"))
    }
}
