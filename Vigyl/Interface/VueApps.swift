//  VueApps.swift
//  Vigyl
//
//  « À propos de Vigyl » et les autres apps du même développeur, dans Réglages.
//
//  Noms et liens relus le 22 décembre 2026 dans le catalogue public de l'App Store (compte
//  1537584717) : cinq apps en vente. Son nom n'est écrit nulle part, à sa demande (1er novembre).

import AppKit
import SwiftUI

/// Une app du même développeur. Sans lien : elle n'est pas encore sortie.
private struct AutreApp: Identifiable {
    let id: String
    let nom: String
    let plateformes: String
    let phrase: String
    var lien: String? = nil
    var boutique = "App Store"
    /// Silim n'a pas de capture sur le site : son icône en grand en tient lieu.
    var capture = true

    static let enLigne: [AutreApp] = [
        .init(id: "kvm", nom: "Remote Desktop", plateformes: "iPhone, iPad, Mac",
              phrase: String(localized: "Contrôler un ordinateur à distance, par VNC ou par un boîtier KVM.", comment: "Réglages, autres apps"),
              lien: "https://apps.apple.com/app/id6825457720"),
        .init(id: "nabukey", nom: "NabuKey", plateformes: "iPhone, iPad",
              phrase: String(localized: "Un clavier avec dictée, correction et traduction, et des thèmes à composer.", comment: "Réglages, autres apps"),
              lien: "https://apps.apple.com/app/id6807318805"),
        .init(id: "silim", nom: "Silim", plateformes: "iPhone, iPad",
              phrase: String(localized: "Un lecteur RSS et un navigateur qui bloque les publicités et les traqueurs.", comment: "Réglages, autres apps"),
              lien: "https://apps.apple.com/app/id6804481963", capture: false),
        .init(id: "plasma", nom: "Plasma Ball", plateformes: "Mac",
              phrase: String(localized: "Une boule de plasma en 3D, animée, en fond d'écran.", comment: "Réglages, autres apps"),
              lien: "https://apps.apple.com/app/id6807157622"),
        .init(id: "calib", nom: "Calib", plateformes: "Mac",
              phrase: String(localized: "Des mires en plein écran pour régler un projecteur, une télé ou un moniteur.", comment: "Réglages, autres apps"),
              lien: "https://apps.apple.com/app/id6832501235"),
        .init(id: "synapsdex", nom: "Synapsdex", plateformes: "Chrome",
              phrase: String(localized: "Un panneau dans X pour préparer ses réponses et ses posts.", comment: "Réglages, autres apps"),
              lien: "https://chromewebstore.google.com/detail/synapsdex/dlbcdaecibhalkjebnjoaklfmakjfoml", boutique: "Chrome Web Store"),
    ]

    static let àVenir: [AutreApp] = [
        .init(id: "nemeka", nom: "Nemeka", plateformes: "Mac",
              phrase: String(localized: "Les modèles d'IA de ton choix dans une fenêtre, avec des agents et la dictée.", comment: "Réglages, autres apps")),
        .init(id: "enki", nom: "Enki Audio", plateformes: "Mac",
              phrase: String(localized: "Un studio audio et vidéo fait de modules à relier.", comment: "Réglages, autres apps")),
        .init(id: "grammatix", nom: "Grammatix", plateformes: "Mac",
              phrase: String(localized: "Corriger et traduire un texte d'un clic droit, dans toutes les apps.", comment: "Réglages, autres apps")),
    ]
}

/// Les cartes des apps, posées dans une rangée du formulaire de Réglages.
struct GrilleDesApps: View {
    /// 230 points : deux cartes dans la fenêtre la plus étroite (820), quatre sur une large.
    private let colonnes = [GridItem(.adaptive(minimum: 230), spacing: 14, alignment: .top)]

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            LazyVGrid(columns: colonnes, spacing: 14) {
                ForEach(AutreApp.enLigne) { CarteDApp(app: $0) }
            }
            VStack(alignment: .leading, spacing: 10) {
                ÉtiquetteDeSection(titre: String(localized: "En préparation", comment: "Réglages, autres apps"))
                LazyVGrid(columns: colonnes, spacing: 14) {
                    ForEach(AutreApp.àVenir) { a in
                        HStack(alignment: .top, spacing: 11) {
                            Image("app-\(a.id)-icone").resizable().interpolation(.high).frame(width: 36, height: 36)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(verbatim: a.nom).font(.system(size: 13.5, weight: .semibold)).foregroundStyle(Thème.texte)
                                Text(a.phrase).font(.system(size: 12)).foregroundStyle(Thème.texteSecondaire)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer(minLength: 0)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
        .padding(.vertical, 6)
    }
}

/// La capture en haut, l'icône et le nom dessous. Toute la carte ouvre la boutique.
private struct CarteDApp: View {
    let app: AutreApp
    @State private var survol = false

    var body: some View {
        Button {
            if let l = app.lien.flatMap(URL.init(string:)) { NSWorkspace.shared.open(l) }
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                vignette
                    // 16 sur 9 : le format des captures produites par le script (960 sur 540).
                    .aspectRatio(16 / 9, contentMode: .fit)
                    .clipped()
                VStack(alignment: .leading, spacing: 9) {
                    HStack(spacing: 10) {
                        Image("app-\(app.id)-icone").resizable().interpolation(.high).frame(width: 40, height: 40)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: app.nom).font(.system(size: 14, weight: .semibold)).foregroundStyle(Thème.texte)
                            Text(verbatim: app.plateformes).font(.system(size: 11.5)).foregroundStyle(Thème.texteTertiaire)
                        }
                        Spacer(minLength: 0)
                    }
                    Text(app.phrase).font(.system(size: 12.5)).foregroundStyle(Thème.texteSecondaire)
                        .multilineTextAlignment(.leading)
                        // Deux lignes réservées : les cartes d'une rangée gardent la même hauteur.
                        .lineLimit(2, reservesSpace: true)
                    HStack(spacing: 5) {
                        Text(verbatim: app.boutique)
                        Image(systemName: "arrow.up.right").font(.system(size: 9.5, weight: .bold))
                    }
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Thème.bleu)
                }
                .padding(13)
            }
            .background(Thème.carte)
            .clipShape(.rect(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(survol ? Thème.bleu.opacity(0.55) : Thème.liseré, lineWidth: 1))
            .contentShape(.rect(cornerRadius: 14))
        }
        .buttonStyle(.plain)
        .onHover { survol = $0 }
        .animation(.snappy(duration: 0.18), value: survol)
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isLink)
        .accessibilityLabel(Text(verbatim: "\(app.nom), \(app.phrase) \(app.boutique)"))
    }

    @ViewBuilder private var vignette: some View {
        if app.capture {
            Image("app-\(app.id)-vue").resizable().interpolation(.high)
        } else {
            LinearGradient(colors: [Color(red: 0.13, green: 0.22, blue: 0.42), Color(red: 0.05, green: 0.08, blue: 0.16)], startPoint: .top, endPoint: .bottom)
                .overlay { Image("app-\(app.id)-icone").resizable().interpolation(.high).scaledToFit().padding(26) }
        }
    }
}

/// Qui est Vigyl, sa version, et ce qu'Apple a accordé, dit tel quel.
struct FicheDeVigyl: View {
    private var version: String {
        let i = Bundle.main.infoDictionary
        return "\(i?["CFBundleShortVersionString"] as? String ?? "?") (\(i?["CFBundleVersion"] as? String ?? "?"))"
    }

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            Image(nsImage: NSApplication.shared.applicationIconImage).resizable().interpolation(.high).frame(width: 64, height: 64)
            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(verbatim: "Vigyl").font(.system(size: 18, weight: .semibold)).foregroundStyle(Thème.texte)
                    Text(verbatim: version).font(.system(size: 12.5).monospacedDigit()).foregroundStyle(Thème.texteTertiaire)
                    // Le numéro ne change qu'à la publication : la date dit si la mise à jour est bien passée.
                    if let d = MiseÀJour.partagé.installée {
                        Text(String(localized: "compilée le \(d.formatted(.dateTime.day().month(.abbreviated).hour().minute().locale(Langue.locale)))", comment: "Fiche de Vigyl, à côté du numéro de version ; une date")).font(.system(size: 12.5)).foregroundStyle(Thème.texteTertiaire)
                    }
                }
                Text("Vigyl regarde ce qui entre sur ton Mac, ce qui démarre tout seul, ce qui parle à internet, et t'explique ce que c'est.")
                    .font(.system(size: 13)).foregroundStyle(Thème.texteSecondaire)
                    .fixedSize(horizontal: false, vertical: true)
                Label("Apple a accordé à Vigyl l'autorisation Endpoint Security, celle qui permet à une app de sécurité de recevoir les événements de macOS au moment où ils arrivent. Ce n'est pas un avis d'Apple sur Vigyl.", systemImage: "apple.logo")
                    .font(.system(size: 12)).foregroundStyle(Thème.texteTertiaire)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 2)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 6)
    }
}
