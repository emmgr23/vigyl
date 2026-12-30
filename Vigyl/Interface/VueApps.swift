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
    func ouvre() { if let l = lien.flatMap(URL.init(string:)) { NSWorkspace.shared.open(l) } }

    static let enLigne: [AutreApp] = [
        // Publiée sur GitHub le 29 décembre 2026 (Gramatix 1.0), avec un seul m dans son nom.
        .init(id: "grammatix", nom: "Gramatix", plateformes: "Mac",
              phrase: String(localized: "Corriger, expliquer et traduire le texte sélectionné, partout sur le Mac, d'un clic droit maintenu.", comment: "Réglages, autres apps"),
              lien: "https://github.com/emmgr23/Gramatix", boutique: "GitHub"),
        // Enki Audio jusqu'au 23 décembre 2026 ; publiée sous le nom Eko le 28.
        .init(id: "eko", nom: "Eko", plateformes: "Mac",
              phrase: String(localized: "Capter le son d'une app, le traiter, et l'envoyer vers les sorties de ton choix.", comment: "Réglages, autres apps"),
              lien: "https://github.com/emmgr23/Eko", boutique: "GitHub"),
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
    ]
}

// MARK: - La colonne

struct ColonneDesApps: View {
    @Environment(\.accessibilityReduceMotion) private var sansMouvement
    @State private var montrée = AutreApp.enLigne[0]
    @State private var attente: Task<Void, Never>?
    private static var tour = 0
    /// 300 points de large au lieu de 256.
    let ample: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                ÉtiquetteDeSection(titre: String(localized: "Du même développeur", comment: "Réglages, autres apps"))
                scène
                VStack(spacing: 2) { ForEach(AutreApp.enLigne) { ligne($0) } }
                ÉtiquetteDeSection(titre: String(localized: "En préparation", comment: "Réglages, autres apps")).padding(.top, 8)
                VStack(spacing: 2) { ForEach(AutreApp.àVenir) { ligne($0) } }
            }
            .padding(.horizontal, 16).padding(.top, 18).padding(.bottom, 14)
        }
        .scrollIndicators(.never)
        .onAppear { montrée = AutreApp.enLigne[Self.tour % AutreApp.enLigne.count]; Self.tour += 1 }
        .onDisappear { attente?.cancel() }
    }

    private var scène: some View {
        Button { montrée.ouvre() } label: {
            VStack(alignment: .leading, spacing: 0) {
                // 16 sur 9 : le format des captures produites par Outils/images-des-apps.py (960 sur 540).
                VignetteDApp(app: montrée).aspectRatio(16 / 9, contentMode: .fit).clipped()
                VStack(alignment: .leading, spacing: 8) {
                    Text(verbatim: montrée.nom).font(.system(size: 14, weight: .semibold)).foregroundStyle(Thème.texte)
                    // La place de la plus longue phrase, réservée : la liste ne bouge pas sous la souris quand l'app change.
                    Text(montrée.phrase).font(.system(size: 12.5)).foregroundStyle(Thème.texteSecondaire).multilineTextAlignment(.leading).lineLimit(ample ? 2 : 3, reservesSpace: true)
                    HStack(spacing: 5) {
                        if montrée.lien == nil { Text("En préparation").foregroundStyle(Thème.texteTertiaire) }
                        else { Text(verbatim: montrée.boutique); Image(systemName: "arrow.up.right").font(.system(size: 9.5, weight: .bold)) }
                    }
                    .font(.system(size: 12, weight: .semibold)).foregroundStyle(Thème.bleu)
                }
                .padding(12)
            }
            .id(montrée.id).transition(.opacity)
            .surfaceDeCarte(rayon: 14).clipShape(.rect(cornerRadius: 14, style: .continuous))
            .contentShape(.rect(cornerRadius: 14))
        }
        .buttonStyle(.plain)
        .animation(sansMouvement ? nil : .easeOut(duration: 0.18), value: montrée.id)
        // La ligne de l'app dit déjà la même chose à VoiceOver.
        .accessibilityHidden(true)
    }

    private func ligne(_ a: AutreApp) -> some View {
        Button { a.ouvre() } label: {
            HStack(spacing: 11) {
                Image("app-\(a.id)-icone").resizable().interpolation(.high).frame(width: 32, height: 32)
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: a.nom).font(.system(size: 13, weight: .semibold)).foregroundStyle(Thème.texte)
                    Text(verbatim: a.plateformes).font(.system(size: 11.5)).foregroundStyle(Thème.texteTertiaire)
                }
                .lineLimit(1)
                Spacer(minLength: 4)
                if a.lien != nil { Image(systemName: "arrow.up.right").font(.system(size: 10, weight: .semibold)).foregroundStyle(a.id == montrée.id ? Thème.bleu : Thème.texteTertiaire) }
            }
            .padding(.horizontal, 8).padding(.vertical, 4)
        }
        .buttonStyle(LigneDuSommaire(ouverte: a.id == montrée.id))
        .onHover { dedans in
            attente?.cancel()
            guard dedans else { return }
            // 120 ms : monter vers la scène traverse les autres lignes, et ne doit pas changer d'app à chacune.
            attente = Task { try? await Task.sleep(for: .milliseconds(120)); if !Task.isCancelled { montrée = a } }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(a.lien == nil ? [] : .isLink)
        .accessibilityLabel(Text(verbatim: "\(a.nom), \(a.phrase) \(a.lien == nil ? "" : a.boutique)"))
    }
}

private struct VignetteDApp: View {
    let app: AutreApp
    var body: some View {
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
    private var version: String { RéglageDesMisesÀJour.version }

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
