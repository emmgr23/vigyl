//  InvitationAuModèle.swift
//  Vigyl
//
//  AVANT, le panneau s'ouvrait, la question s'écrivait, et l'absence de modèle n'était dite qu'après l'envoi.
//
//  ELLE NE BLOQUE RIEN : « Continuer sans » ouvre le panneau, où « Expliquer » montre toujours ce que Vigyl a mesuré, et elle
//  ne revient plus. Le chemin se referme seul : la première connexion créée s'active, et l'assistant s'ouvre.

import SwiftUI

struct InvitationAuModèle: View {
    @Environment(MagasinConnexions.self) private var connexions
    @Environment(Assistant.self) private var assistant
    @Environment(\.dismiss) private var ferme
    /// Ouvre la page des modèles.
    let ouvreLesModèles: () -> Void

    /// Une connexion existe mais rien n'est allumé : ce n'est pas le même message, ni le même geste.
    private var éteinte: ConnexionIA? { connexions.connexions.first }

    var body: some View {
        VStack(spacing: 0) {
            Image(systemName: "sparkles").font(.system(size: 23)).foregroundStyle(Thème.texte)
                .frame(width: 58, height: 58)
                // La lumière du bouton qu'on vient de cliquer : c'est bien de lui qu'on parle.
                .background(LueurIA(rayon: 100))
                .padding(.top, 34).padding(.bottom, 20)
                .accessibilityHidden(true)
            Text(éteinte == nil ? String(localized: "Tu n'as pas encore connecté d'API", comment: "Assistant sans modèle, titre de la fenêtre")
                                : String(localized: "Ton modèle est éteint", comment: "Assistant sans modèle actif, titre de la fenêtre"))
                .font(.system(size: 19, weight: .semibold)).foregroundStyle(Thème.texte)
            Text(éteinte.map { String(localized: "« \($0.nom) » est enregistré. Active-le pour poser tes questions à l'assistant.", comment: "Assistant sans modèle actif ; le nom d'une connexion") }
                 ?? String(localized: "L'assistant a besoin d'un modèle d'IA pour répondre à tes questions. C'est toi qui choisis lequel.", comment: "Assistant sans modèle, explication"))
                .font(.system(size: 13.5)).foregroundStyle(Thème.texteSecondaire).lineSpacing(2).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true).padding(.top, 7).padding(.horizontal, 24)
            if éteinte == nil { ChoixDeModèles().padding(.top, 22) }
            HStack(spacing: 10) {
                Button { assistant.sansModèle = true; ferme(); assistant.ouvert = true } label: { Text("Continuer sans").frame(maxWidth: .infinity) }
                    .buttonStyle(.neutre)
                Button { connecte() } label: {
                    Text(éteinte == nil ? String(localized: "Connecter une API", comment: "Assistant sans modèle, bouton") : String(localized: "L'activer", comment: "Assistant sans modèle actif, bouton"))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.plein).keyboardShortcut(.defaultAction)
            }
            .padding(.top, 24).padding(.bottom, 22)
        }
        .padding(.horizontal, 24)
        // 440 points : la phrase la plus longue tient sur deux lignes, en français comme en anglais.
        .frame(width: 440)
        .background(Thème.fenêtre)
        .onExitCommand { ferme() }
    }

    private func connecte() {
        assistant.attendUnModèle = true
        ferme()
        // Allumée d'un clic si elle peut l'être ; sans clé enregistrée, la page dit ce qui manque.
        if let c = éteinte, connexions.bascule(c) == nil { return }
        ouvreLesModèles()
    }
}

/// Les trois sortes de connexions de la page, pour savoir laquelle chercher avant d'y arriver.
struct ChoixDeModèles: View {
    var body: some View {
        VStack(spacing: 0) {
            sorte("gift", String(localized: "Une clé gratuite", comment: "Assistant sans modèle, une sorte de connexion"), "Gemini, Groq")
            LiseréDeLigne(retrait: 48)
            sorte("creditcard", String(localized: "Une clé payante", comment: "Assistant sans modèle, une sorte de connexion"), "ChatGPT, Claude, Grok, Mistral")
            LiseréDeLigne(retrait: 48)
            sorte("desktopcomputer", String(localized: "Un modèle sur ton Mac, rien n'en sort", comment: "Assistant sans modèle, une sorte de connexion"), "Ollama, LM Studio")
        }
        .surfaceDeCarte(rayon: 12)
    }
    private func sorte(_ symbole: String, _ titre: String, _ noms: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbole).font(.system(size: 14, weight: .medium)).foregroundStyle(Thème.texteSecondaire).frame(width: 22)
            VStack(alignment: .leading, spacing: 2) {
                Text(titre).font(.system(size: 13, weight: .medium)).foregroundStyle(Thème.texte)
                Text(verbatim: noms).font(.system(size: 12)).foregroundStyle(Thème.texteSecondaire)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .accessibilityElement(children: .combine)
    }
}
