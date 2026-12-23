//  VueAssistant.swift
//  Vigyl
//
//  LE PANNEAU EST UN FIL (D74).
//
//  Il voulait couper la fenêtre en trois. Mesuré sur sa capture : 1794 points de large, dont 1140
//  pour la liste de Narc, qui en a besoin. Une troisième colonne aurait laissé 320 points à chaque
//  moitié du panneau, soit quarante caractères par ligne. Donc deux colonnes, et le panneau DEVIENT
//  la conversation : les faits mesurés sont le premier message, la glose le suivant, et chaque
//  « Expliquer » empile une carte sous la précédente au lieu d'écraser la précédente.
//
//  RÈGLE QUI TIENT TOUT LE RESTE : chaque bloc porte sa source, visible sans effort. Mesuré par
//  Vigyl, ou dit par un modèle. Sans ça, au bout de dix messages une phrase inventée pèse autant
//  qu'un octet compté.
//
//  D38 est remplacée par D75 : des gestes vivent ici désormais, mais ils sont calculés par Vigyl à
//  partir du sujet, avant tout appel, et ils sont tous réversibles. Un modèle ne peut pas faire
//  apparaître un bouton ni en changer l'effet.

import AppKit
import SwiftUI

struct VueAssistant: View {
    @Environment(Assistant.self) private var assistant
    @Environment(Vigie.self) private var vigie
    @Environment(MagasinConnexions.self) private var connexions
    @State private var question = ""
    @State private var toutAfficher = false
    @State private var confirmeLEffacement = false
    /// Le contenu du fichier joint, déplié pour voir mot pour mot ce qui partira.
    @State private var voirCeQuiPart = false
    @State private var survolDuDépôt = false

    private var effaceUnSujet: Bool { !assistant.toutesLesConversations && assistant.carteAffichée != nil }

    private var messagesCachés: Int { toutAfficher ? 0 : max(0, assistant.messagesAffichés.count - Self.messagesVisibles) }
    static let messagesVisibles = 20

    var body: some View {
        let _ = SurveillantPrincipal.partagé.marque(String(localized: "dessin de l'assistant", comment: "Étiquette d'une pause de l'acteur principal"))
        VStack(spacing: 0) {
            barreDuPanneau
            Divider()
            // UNE SEULE COLONNE, ET C'EST LA CONVERSATION (D91).
            //
            // Il avait raison, et le défaut était écrit en toutes lettres dans mon propre code de
            // la veille : « les faits sont déjà à gauche, et les recopier ferait deux fois le même
            // écran ». J'avais évité de recopier les FAITS et recopié l'EXPLICATION, qui est le
            // texte le plus long des deux. Sa capture montre le même paragraphe mot pour mot dans
            // les deux colonnes.
            //
            // Deux colonnes qui affichent le même sujet finissent toujours par afficher la même
            // chose : la seule façon de ne pas se répéter est de n'avoir qu'un endroit où écrire.
            colonneDeConversation
                .frame(maxWidth: .infinity)
                .task { assistant.chargeLaConversation() }
        }
        .frame(minHeight: 0, idealHeight: 300, maxHeight: .infinity)
    }

    // MARK: La conversation, seule colonne du panneau

    private var colonneDeConversation: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                Image(systemName: "bubble.left.and.bubble.right").font(.caption2)
                Text(assistant.toutesLesConversations
                     ? String(localized: "Toutes les conversations", comment: "Texte de Vigyl")
                     : (assistant.carteAffichée.map { String(localized: "Conversation · \($0.titre)", comment: "Texte de Vigyl") } ?? String(localized: "Conversation", comment: "Titre du panneau de l'assistant")))
                    .font(.caption.weight(.semibold)).lineLimit(1).truncationMode(.middle)
                Spacer(minLength: 6)
                if assistant.carteAffichée != nil {
                    Picker("Conversations affichées", selection: Binding(get: { assistant.toutesLesConversations },
                                                                          set: { assistant.toutesLesConversations = $0 })) {
                        Text("Ce sujet").tag(false)
                        Text("Toutes").tag(true)
                    }
                    .pickerStyle(.segmented).labelsHidden().controlSize(.small)
                    .fixedSize()
                    .help("Seulement la conversation du sujet ouvert, ou toutes les conversations mélangées")
                }
                if !assistant.messagesAffichés.isEmpty {
                    Button(role: .destructive) {
                        confirmeLEffacement = true
                    } label: {
                        Label(effaceUnSujet ? String(localized: "Effacer ce sujet", comment: "Bouton de l'assistant") : String(localized: "Tout effacer", comment: "Bouton de l'assistant"),
                              systemImage: "trash")
                            .font(.caption)
                    }
                    .buttonStyle(.glass).controlSize(.small)
                    .help(effaceUnSujet
                          ? String(localized: "Efface seulement les messages de ce sujet. Les autres conversations restent.", comment: "Aide d'un bouton de l'assistant")
                          : String(localized: "Efface TOUTES les conversations. Aucune mesure n'est perdue : les faits restent dans les rubriques et dans le journal.", comment: "Aide d'un bouton de l'assistant"))
                    .confirmationDialog(effaceUnSujet ? String(localized: "Effacer les messages de ce sujet ?", comment: "Confirmation de l'assistant")
                                                      : String(localized: "Effacer toutes les conversations ?", comment: "Confirmation de l'assistant"),
                                        isPresented: $confirmeLEffacement) {
                        Button(effaceUnSujet ? String(localized: "Effacer ce sujet", comment: "Bouton de l'assistant") : String(localized: "Tout effacer", comment: "Bouton de l'assistant"),
                               role: .destructive) {
                            withAnimation(.snappy) {
                                if effaceUnSujet, let c = assistant.carteAffichée {
                                    assistant.supprimeLaConversation(de: c.sujet)
                                } else {
                                    assistant.videLaConversation()
                                }
                            }
                        }
                    } message: {
                        Text(String(localized: "\(assistant.messagesAffichés.count) messages seront effacés. Aucune mesure n'est perdue : les faits restent dans les rubriques et dans le journal.", comment: "Confirmation de l'assistant, accordé au pluriel par le catalogue"))
                    }
                }
            }
            .foregroundStyle(Color.purple.opacity(0.85))
            .padding(.horizontal, 16).padding(.vertical, 8)
            .background(.background.secondary)

            if messagesCachés > 0 {
                HStack(spacing: 6) {
                    Text(String(localized: "Les \(Self.messagesVisibles) derniers sur \(assistant.messagesAffichés.count)", comment: "Messages de l'assistant affichés"))
                        .font(.caption2).foregroundStyle(.secondary)
                    Spacer(minLength: 6)
                    Button {
                        toutAfficher = true
                    } label: {
                        Label(String(localized: "Afficher les \(messagesCachés) messages précédents", comment: "Bouton de l'assistant"), systemImage: "chevron.up")
                            .font(.caption2)
                    }
                    .buttonStyle(.link)
                }
                .padding(.horizontal, 16).padding(.vertical, 5)
                Divider()
            }

            ScrollViewReader { défilement in
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        if let mauvais = assistant.conversationIllisible {
                            Text("Le fichier de la conversation n'a pas pu être relu, et il n'a PAS été écrasé : \(mauvais)")
                                .font(.caption).foregroundStyle(Color.orange)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        if assistant.messagesAffichés.isEmpty {
                            Text(assistant.toutesLesConversations || assistant.carteAffichée == nil
                                 ? String(localized: "Rien encore. Demande une explication depuis n'importe quelle ligne, ou écris ta question ci dessous. Tout reste ici, même après avoir fermé l'application.", comment: "Texte de Vigyl")
                                 : String(localized: "Rien encore sur ce sujet. Chaque sujet a sa propre conversation : celle d'un autre ne vient pas se mélanger ici.", comment: "Texte de Vigyl"))
                                .font(.caption).foregroundStyle(.tertiary)
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(.top, 20)
                        }
                        let tous = assistant.messagesAffichés
                        let cachés = messagesCachés
                        ForEach(tous.dropFirst(cachés)) { m in
                            MessageVue(message: m)
                        }
                        if assistant.réponseEnCours {
                            HStack(spacing: 6) {
                                ProgressView().controlSize(.small)
                                Text("le modèle répond…").font(.caption).foregroundStyle(.tertiary)
                            }
                        }
                        if let e = assistant.erreurConversation {
                            Text(e).font(.caption).foregroundStyle(Color.orange)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Color.clear.frame(height: 1).id("bas")
                    }
                    .padding(16)
                }
                .onChange(of: assistant.messagesAffichés.count) {
                    withAnimation(.snappy) { défilement.scrollTo("bas", anchor: .bottom) }
                }
            }
            Divider()
            saisie
        }
        .dropDestination(for: URL.self) { urls, _ in
            guard let u = urls.first(where: \.isFileURL) else { return false }
            Task { await assistant.joins(u) }
            return true
        } isTargeted: { survolDuDépôt = $0 }
        .overlay {
            if survolDuDépôt {
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(Color.accentColor, style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
                    .background(Color.accentColor.opacity(0.06), in: .rect(cornerRadius: 12))
                    .overlay(Label("Lâche le fichier : rien ne part avant ta question", systemImage: "paperclip")
                        .font(.callout.weight(.medium)).foregroundStyle(Color.accentColor))
                    .padding(8)
                    .allowsHitTesting(false)
            }
        }
    }

    /// Le fichier joint, au dessus du champ : son nom, ce qui a été masqué, et ce qui partira.
    @ViewBuilder private var lignePièceJointe: some View {
        if assistant.lecturePièceJointe {
            HStack(spacing: 6) {
                ProgressView().controlSize(.small)
                Text("lecture du fichier…").font(.caption).foregroundStyle(.tertiary)
            }
        } else if let p = assistant.pièceJointe {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Image(systemName: "paperclip").foregroundStyle(Color.accentColor)
                    Text(p.nom).font(.callout.weight(.medium)).lineLimit(1).truncationMode(.middle)
                    Text(Octets.lisible(p.octets)).font(.caption).foregroundStyle(.secondary)
                    Spacer(minLength: 6)
                    if p.texte != nil {
                        Button(voirCeQuiPart ? "Masquer" : "Voir ce qui part") {
                            withAnimation(.snappy(duration: 0.18)) { voirCeQuiPart.toggle() }
                        }
                        .buttonStyle(.borderless).font(.caption)
                    }
                    Button { voirCeQuiPart = false; assistant.retireLaPièceJointe() } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .help("Retirer le fichier")
                }
                Group {
                    if p.texte == nil {
                        Text("\(p.nature) : seuls le nom, l'emplacement et la taille partiront, pas le contenu.")
                    } else if p.secretsMasqués > 0 {
                        Text("\(p.secretsMasqués) valeurs qui ressemblent à des clés ou des mots de passe sont masquées avant l'envoi.")
                    } else {
                        Text("Aucune valeur secrète reconnue. Le contenu partira avec ta question.")
                    }
                }
                .font(.caption2).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                if p.tronqué {
                    Text("Fichier long : seuls les \(LecturePièceJointe.caractèresMaximum) premiers caractères partiront.")
                        .font(.caption2).foregroundStyle(Color.orange)
                }
                if let v = p.injection {
                    Label("\(v.texte). Le modèle a pour consigne de le lire comme une donnée, pas de lui obéir.", systemImage: "exclamationmark.triangle")
                        .font(.caption2).foregroundStyle(Color.orange)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if voirCeQuiPart, let t = p.texte {
                    // 6 000 caractères montrés au plus : de quoi lire un fichier de réglages en
                    // entier sans dessiner 40 000 caractères sur l'acteur principal. La totalité part.
                    ScrollView {
                        Text(t.count > 6_000 ? String(t.prefix(6_000)) + "\n…" : t)
                            .font(.caption.monospaced()).textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(minHeight: 0, idealHeight: 160, maxHeight: 220)
                    .padding(8)
                    .background(Color.primary.opacity(0.05), in: .rect(cornerRadius: 8))
                }
            }
            .padding(10)
            .background(Color.accentColor.opacity(0.06), in: .rect(cornerRadius: 10))
        }
    }

    private func choisisUnFichier() {
        let panneau = NSOpenPanel()
        panneau.canChooseFiles = true
        panneau.canChooseDirectories = false
        panneau.allowsMultipleSelection = false
        panneau.showsHiddenFiles = true
        panneau.message = String(localized: "Le fichier à joindre à ta question. Rien ne part avant que tu l'envoies.", comment: "Message du panneau d'ouverture d'un fichier joint")
        guard panneau.runModal() == .OK, let u = panneau.url else { return }
        Task { await assistant.joins(u) }
    }

    private var saisie: some View {
        VStack(alignment: .leading, spacing: 6) {
            lignePièceJointe
            if let c = assistant.carteAffichée, !c.resteLocal {
                // Ce qui part avec la question, dit AVANT de l'envoyer.
                Text("Ta question partira avec la fiche de « \(c.titre) ».")
                    .font(.caption2).foregroundStyle(.tertiary)
                    .lineLimit(1)
            }
            HStack(spacing: 8) {
                Button(action: choisisUnFichier) {
                    Image(systemName: "paperclip").font(.body)
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .help("Joindre un fichier. Tu peux aussi le glisser sur la conversation.")
                TextField("Pose ta question…", text: $question, axis: .vertical)
                    .textFieldStyle(.plain)
                    .lineLimit(1...4)
                    .padding(.horizontal, 10).padding(.vertical, 7)
                    .background(Color.primary.opacity(0.06), in: .rect(cornerRadius: 9))
                    .onSubmit(envoie)
                Button(action: envoie) {
                    Image(systemName: "arrow.up.circle.fill").font(.title3)
                }
                .buttonStyle(.plain)
                .disabled((question.trimmingCharacters(in: .whitespaces).isEmpty && assistant.pièceJointe == nil)
                          || assistant.réponseEnCours || assistant.lecturePièceJointe)
                .foregroundStyle(question.trimmingCharacters(in: .whitespaces).isEmpty && assistant.pièceJointe == nil
                                 ? Color.secondary : Color.accentColor)
                .help("Une question, une requête sur ton quota.")
            }
            HStack(spacing: 10) {
                Text(String(localized: "\(assistant.messagesAffichés.count) messages", comment: "Accordé au pluriel par le catalogue")
                     + (assistant.toutesLesConversations
                        ? String(localized: ", \(assistant.nombreDeConversations) conversations", comment: "Accordé au pluriel par le catalogue") : ""))
                    .font(.caption2).foregroundStyle(.tertiary)
                Spacer()
            }
        }
        .padding(12)
    }

    private func envoie() {
        let q = question
        question = ""
        Task { await assistant.envoie(q, connexions) }
    }

    private func enTêteDeColonne(_ titre: String, symbole: String, teinte: Color) -> some View {
        HStack(spacing: 6) {
            Image(systemName: symbole).font(.caption2)
            Text(titre).font(.caption.weight(.semibold))
            Spacer()
        }
        .foregroundStyle(teinte)
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(.background.secondary)
    }

    private var barreDuPanneau: some View {
        // Les cinq boutons de largeur sont partis le 25 septembre 2026 : la largeur se tire à la
        // main et se mémorise (voir `Assistant.largeurMémorisée`).
        return HStack(spacing: 8) {
            Spacer(minLength: 8)

            // Les deux boutons « Mesuré » et « Conversation » ont disparu avec les deux colonnes.
            // Un bouton qui ouvre une colonne qui n'existe plus n'a rien à faire dans une barre.
            BoutonCopier(texte: { assistant.texteDeLaConversation }, raccourci: nil)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

}

/// UN MESSAGE DE LA CONVERSATION. Son auteur est écrit, pas suggéré : la couleur seule ne porte
/// jamais cette information là, parce que c'est la plus importante de l'écran.
private struct MessageVue: View {
    let message: MessageConversation
    @Environment(Assistant.self) private var assistant
    @Environment(Vigie.self) private var vigie
    @State private var copiée: String?
    /// La souris est sur le message : la croix d'effacement apparaît.
    @State private var survolé = false
    /// La souris est sur la croix elle même : elle passe au rouge, pour dire ce qu'elle fait.
    @State private var croixSurvolée = false

    private static let heure: DateFormatter = {
        let f = DateFormatter(); f.dateFormat = "HH:mm"; return f
    }()

    private var teinte: Color {
        switch message.auteur {
        case .emm: Color.accentColor
        case .vigyl: Color.green.opacity(0.85)
        case .modèle: Color.purple.opacity(0.85)
        }
    }

    /// La carte du fil qui porte les faits de ce message. `last` et non `first` : plusieurs cartes
    /// peuvent exister sur un même sujet après un geste, et c'est la dernière qui est à jour.
    private var carteDuSujet: CarteDuFil? {
        guard let sujet = message.sujet else { return nil }
        return assistant.fil.last { $0.sujet == sujet }
    }

    private var qui: String {
        switch message.auteur {
        case .emm: String(localized: "Toi", comment: "Auteur d'un message")
        case .vigyl: String(localized: "Mesuré par Vigyl", comment: "Texte de Vigyl")
        case .modèle: String(localized: "Dit par un modèle, pas mesuré", comment: "Texte de Vigyl")
        }
    }

    private var symbole: String {
        switch message.auteur {
        case .emm: "person.fill"
        case .vigyl: "checkmark.seal.fill"
        case .modèle: "sparkles"
        }
    }

    private func efface() {
        withAnimation(.snappy) { assistant.supprime(message.id) }
    }

    private var croix: some View {
        Button(action: efface) {
            Image(systemName: "xmark")
                .font(.system(size: 8, weight: .bold))
                .foregroundStyle(croixSurvolée ? Color.white : Color.secondary)
                // 18 points : la cible d'un bouton de fermeture d'onglet de macOS.
                .frame(width: 18, height: 18)
                .background(croixSurvolée ? Color.red.opacity(0.85) : Color.primary.opacity(0.08), in: .circle)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        // -3 points en haut et en bas : 18 points dans une ligne de légende de 13 environ, sans que
        // la ligne ne grandisse pour tous les messages.
        .padding(.vertical, -3)
        .onHover { croixSurvolée = $0 }
        .opacity(survolé ? 1 : 0)
        .allowsHitTesting(survolé)
        .accessibilityHidden(true)
        .help("Effacer ce message")
    }

    var body: some View {
        let _ = SurveillantPrincipal.partagé.compte(String(localized: "dessin d'un message", comment: "Compte d'une pause de l'acteur principal"))
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Label(qui, systemImage: symbole)
                    .font(.caption2.weight(.semibold)).foregroundStyle(teinte)
                Spacer(minLength: 6)
                Text(Self.heure.string(from: message.date))
                    .font(.caption2.monospacedDigit()).foregroundStyle(.tertiary)
                croix
            }
            // Le renvoi vers le sujet : il REDEMANDE la mesure, donc il repose un message à jour
            // en bas du fil. C'est le lien entre la conversation et ce qui l'a provoquée.
            if let titre = message.sujetTitre, let sujet = message.sujet {
                Button {
                    assistant.explique(sujet, vigie: vigie)
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.left").font(.caption2)
                        Text("à propos de \(titre)").font(.caption2).lineLimit(1)
                    }
                    .foregroundStyle(.secondary)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .help("Redemander à Vigyl ce qu'elle mesure maintenant sur ce sujet")
            }
            Text(message.auteur == .modèle ? Self.miseEnForme(message.texte) : AttributedString(message.texte))
                .font(.callout).textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                // Les deux gestes d'un texte de modèle, et AUCUN autre : révéler un dossier, copier
                // une commande. Ni l'un ni l'autre ne modifie quoi que ce soit (D38).
                .environment(\.openURL, OpenURLAction { url in
                    if let chemin = LiensFichiers.chemin(de: url) {
                        Self.ouvre(chemin)
                        return .handled
                    }
                    if let commande = Self.commande(de: url) {
                        PressePapiersDeVigyl.écris(commande)
                        copiée = commande
                        Task {
                            // 1,2 s : le temps de lire « copiée » sans que le mot reste affiché.
                            try? await Task.sleep(for: .milliseconds(1200))
                            if copiée == commande { copiée = nil }
                        }
                        return .handled
                    }
                    return .discarded   // tout autre lien est refusé, voir `miseEnForme`
                })
            if let c = copiée {
                Label(String(localized: "Copiée : \(c)", comment: "Commande copiée d'un clic dans une réponse du modèle"), systemImage: "doc.on.doc")
                    .font(.caption).foregroundStyle(.orange).lineLimit(1)
                    .transition(.opacity)
            }
            // LES FAITS ET LES GESTES VIENNENT ICI, sous le texte du message, depuis que la
            // colonne de gauche n'existe plus. La carte est retrouvée par le sujet du message :
            // c'est toujours la PLUS RÉCENTE du fil sur ce sujet, donc celle dont les chiffres
            // sont vrais maintenant. Un message d'hier ne ressort pas les faits d'hier comme s'ils
            // étaient d'aujourd'hui : quand la carte n'est plus dans le fil, il ne montre rien et
            // le bouton d'en tête permet de la redemander.
            if message.auteur == .vigyl, let c = carteDuSujet {
                CarteDuFilVue(carte: c, montre: .faitsEtGestes)
            }
            if let pj = message.pièceJointe {
                Label(pj, systemImage: "paperclip")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if message.injectionSuspecte, let t = message.injectionTexte {
                Label(t, systemImage: "exclamationmark.triangle")
                    .font(.caption).foregroundStyle(Color.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let m = message.modèle {
                Text("\(m)"
                     + (message.jetonsEntrée.map { String(localized: " · \($0) jetons en entrée", comment: "Texte de Vigyl") } ?? "")
                     + (message.jetonsSortie.map { String(localized: ", \($0) en sortie", comment: "Texte de Vigyl") } ?? "")
                     + (message.jetonsRapportés == false ? String(localized: ", estimés localement", comment: "Texte de Vigyl") : ""))
                    .font(.caption2).foregroundStyle(.tertiary)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(message.auteur == .emm ? Color.accentColor.opacity(0.08)
                    : (message.auteur == .modèle ? Color.purple.opacity(0.06)
                       : Color.primary.opacity(0.04)),
                    in: .rect(cornerRadius: 10))
        .overlay(alignment: .leading) {
            Rectangle().fill(teinte.opacity(0.4)).frame(width: 2)
        }
        .clipShape(.rect(cornerRadius: 10))
        .onHover { dessus in
            withAnimation(.easeOut(duration: 0.12)) { survolé = dessus }
        }
        // Au clavier et à VoiceOver, la croix invisible n'existe pas : l'action est sur le message.
        .accessibilityAction(named: Text("Effacer ce message")) { efface() }
        .contextMenu {
            Button(role: .destructive) {
                efface()
            } label: {
                Label("Supprimer ce message", systemImage: "trash")
            }
            if let sujet = message.sujet {
                Button(role: .destructive) {
                    withAnimation(.snappy) { assistant.supprimeLaConversation(de: sujet) }
                } label: {
                    Label("Supprimer toute cette conversation", systemImage: "trash.slash")
                }
            }
            Divider()
            Button {
                PressePapiersDeVigyl.écris(message.texte)
            } label: {
                Label("Copier ce message", systemImage: "doc.on.doc")
            }
        }
    }
}

private struct CarteDuFilVue: View {
    /// CE QUE LA CARTE MONTRE, dit par un cas et non par deux booléens. Les deux booléens
    /// précédents, `dansLaConversation` et `montreLaRéponse`, avaient quatre combinaisons dont
    /// deux n'avaient aucun sens, et c'est dans une de ces combinaisons que le doublon du
    /// 20 septembre s'est logé.
    enum Montre {
        /// Sous un message de Vigyl : les faits et les gestes, RIEN D'AUTRE. Le titre et
        /// l'explication sont déjà dans le texte du message, juste au dessus.
        case faitsEtGestes
        /// Tout, pour un aperçu ou un banc hors de la conversation.
        case tout
    }

    let carte: CarteDuFil
    var montre: Montre = .faitsEtGestes

    @Environment(Assistant.self) private var assistant
    @Environment(Vigie.self) private var vigie
    @Environment(MagasinConnexions.self) private var connexions

    private static let heure: DateFormatter = {
        let f = DateFormatter(); f.dateFormat = "HH:mm:ss"; return f
    }()

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if montre == .tout {
                entête
                if let e = carte.explicationLocale { explication(e) }
            }
            if !carte.faits.isEmpty { faits }
            if !carte.gestes.isEmpty { gestes }
            if montre == .tout || !carte.resteLocal { glose }
        }
    }

    // MARK: Ce que Vigyl a mesuré

    private var entête: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            VStack(alignment: .leading, spacing: 3) {
                // LA SOURCE, sur chaque bloc. Un point, un mot, et on sait qui parle.
                Label("Mesuré par Vigyl", systemImage: "checkmark.seal.fill")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Color.green.opacity(0.85))
                Text(carte.titre)
                    .font(.title3.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }
            Spacer(minLength: 8)
            Text(Self.heure.string(from: carte.posée))
                .font(.caption2.monospacedDigit()).foregroundStyle(.tertiary)
        }
    }

    private func explication(_ texte: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(texte)
                .font(.callout)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
            if let d = carte.décision {
                Text("Décision \(d) du document d'architecture")
                    .font(.caption2).foregroundStyle(.tertiary)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .surfaceDeCarte()
    }

    private var faits: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(carte.faits) { f in
                VStack(alignment: .leading, spacing: 3) {
                    Text(f.clé).font(.caption.weight(.medium)).foregroundStyle(.secondary)
                    Text(f.valeur)
                        .font(.system(.callout, design: f.clé == String(localized: "Commande") || f.clé == String(localized: "Ce qu'il lance") ? .monospaced : .default))
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                    if let l = f.lien { LienDuFait(lien: l) }
                }
                .padding(.vertical, 7)
                .frame(maxWidth: .infinity, alignment: .leading)
                if f.id != carte.faits.last?.id { Divider() }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 4)
        .surfaceDeCarte()
    }

    // MARK: Les gestes (D75)

    private var gestes: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Ce que tu peux faire", systemImage: "hand.tap")
                .font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
            ForEach(carte.gestes) { geste in
                VStack(alignment: .leading, spacing: 4) {
                    Button {
                        exécute(geste)
                    } label: {
                        Label(geste.titre, systemImage: geste.symbole)
                            .font(.callout)
                    }
                    .buttonStyle(.borderless)
                    .foregroundStyle(geste.destructeur ? Color.orange : Color.accentColor)
                    // La phrase sous le bouton, pas dans une bulle d'aide : un bouton dont on ne
                    // sait pas ce qu'il fait ne se clique pas, et une bulle d'aide se découvre
                    // après avoir cliqué.
                    Text(geste.explication)
                        .font(.caption).foregroundStyle(.tertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Thème.relief, in: .rect(cornerRadius: 10, style: .continuous))
    }

    private func exécute(_ geste: GesteDeCarte) {
        switch geste {
        case .règleNarc(let identifiant, let bloquée):
            vigie.bloqueNarc(identifiant, bloquer: !bloquée)
            // La carte est refaite SUR PLACE : son geste porte l'état d'AVANT, et un bouton qui
            // dirait encore « Couper » après avoir coupé serait un mensonge d'un seul clic.
            // Sur place et non empilée : un geste n'est pas une nouvelle question.
            assistant.rafraîchis(carte.id, vigie: vigie)
        case .diagnostic(let g):
            Task {
                await vigie.exécute(g)
                assistant.rafraîchis(carte.id, vigie: vigie)
            }
        }
    }

    // MARK: Ce qu'un modèle en dit

    @ViewBuilder
    private var glose: some View {
        if carte.resteLocal {
            Label("Pas besoin d'un modèle ici : cette explication est écrite dans Vigyl, et rien ne part de ta machine.",
                  systemImage: "checkmark.seal")
                .font(.caption).foregroundStyle(.tertiary)
                .fixedSize(horizontal: false, vertical: true)
        } else if let g = carte.glose {
            // Le renvoi « Réponse du modèle dans la conversation → » a disparu avec la colonne
            // d'à côté : la réponse du modèle est un message du fil, et il n'y a plus qu'un fil.
            VStack(alignment: .leading, spacing: 6) {
                Label("Dit par un modèle, pas mesuré", systemImage: "sparkles")
                    .font(.caption2.weight(.semibold)).foregroundStyle(Color.purple.opacity(0.85))
                Text(MessageVue.sansTirets(g.phrase))
                    .font(.callout).textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                if g.injection.suspect {
                    Label(g.injection.texte, systemImage: "exclamationmark.triangle")
                        .font(.caption).foregroundStyle(Color.orange)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if !g.apporte {
                    Text("Le modèle dit lui même que sa phrase n'ajoute rien aux faits ci dessus.")
                        .font(.caption).foregroundStyle(.tertiary)
                }
                Text(String(localized: "\(g.modèle) · \(g.jetonsEntrée) jetons en entrée, \(g.jetonsSortie) en sortie", comment: "Consommation d'une glose")
                     + (g.jetonsRapportés ? "" : String(localized: ", estimés localement", comment: "Texte de Vigyl")))
                    .font(.caption2).foregroundStyle(.tertiary)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.purple.opacity(0.06), in: .rect(cornerRadius: 10))
            .overlay(alignment: .leading) {
                // Le liseré : à trois cartes de distance, il dit qui parle avant qu'on ait lu.
                Rectangle().fill(Color.purple.opacity(0.35)).frame(width: 2)
            }
            .clipShape(.rect(cornerRadius: 10))
        } else if let e = carte.erreurGlose {
            Text(e).font(.caption).foregroundStyle(Color.orange)
                .fixedSize(horizontal: false, vertical: true)
        } else if carte.gloseEnCours {
            HStack(spacing: 6) {
                ProgressView().controlSize(.small)
                Text("le modèle répond…").font(.caption).foregroundStyle(.tertiary)
            }
        } else if carte.introuvable {
            // Un sujet introuvable ne propose PAS de bouton : un modèle ne ferait que broder sur
            // une absence, et ça coûterait une requête du quota pour une réponse inutile.
            Label("Rien à demander : ce sujet n'est plus dans ce que Vigyl tient en mémoire.",
                  systemImage: "questionmark.circle")
                .font(.caption).foregroundStyle(.tertiary)
                .fixedSize(horizontal: false, vertical: true)
        } else {
            VStack(alignment: .leading, spacing: 6) {
                Button {
                    // LE DIAGNOSTIC DEMANDE UNE MARCHE À SUIVRE, pas trois phrases : il passe par la
                    // conversation (règle 11 de sa consigne), avec la fiche de cette carte.
                    if carte.sujet == .diagnostic {
                        Task { await assistant.demandeLaMarcheÀSuivre(pour: carte.id, connexions) }
                    } else {
                        Task { await assistant.demandeLaGlose(connexions, pour: carte.id) }
                    }
                } label: {
                    Label(carte.sujet == .diagnostic
                          ? String(localized: "Demander à l'IA quoi faire, pas à pas", comment: "Bouton de la fiche du diagnostic")
                          : String(localized: "Demander au modèle ce que c'est", comment: "Bouton d'une fiche de l'assistant"),
                          systemImage: "sparkles")
                        .font(.callout.weight(.medium))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 4)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                Text("Une requête sur ton quota. Les faits affichés ci dessus partent, et rien d'autre.")
                    .font(.caption2).foregroundStyle(.tertiary)
            }
            .padding(.top, 2)
        }
    }
}

/// Le lien d'un fait. Il révèle un fichier ou ouvre un panneau des Réglages Système : il ne
/// modifie rien, et c'est ce qui le distingue d'un geste.
private struct LienDuFait: View {
    let lien: LienFait
    @State private var survolé = false

    var body: some View {
        Button {
            switch lien {
            case .fichier(let chemin):
                RévèleDansFinder.révèle(chemin)
            case .réglagesSystème(let url), .page(let url):
                if let u = URL(string: url) { NSWorkspace.shared.open(u) }
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: symbole).font(.caption2)
                Text(texte).font(.caption)
            }
            .foregroundStyle(Color.accentColor)
            .underline(survolé)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { survolé = $0 }
        .padding(.top, 2)
    }

    private var symbole: String {
        switch lien {
        case .fichier: "folder"
        case .réglagesSystème: "gearshape"
        case .page: "safari"
        }
    }

    private var texte: String {
        switch lien {
        case .fichier: String(localized: "Révéler dans le Finder", comment: "Texte de Vigyl")
        case .réglagesSystème: String(localized: "Ouvrir dans Réglages Système", comment: "Texte de Vigyl")
        case .page: String(localized: "Ouvrir la page", comment: "Texte de Vigyl")
        }
    }
}

extension MessageVue {
    static func sansTirets(_ t: String) -> String {
        t.replacingOccurrences(of: " — ", with: ", ")
            .replacingOccurrences(of: " – ", with: ", ")
            .replacingOccurrences(of: "—", with: ", ")
            .replacingOccurrences(of: "–", with: "-")
    }

    @MainActor private static var misesEnForme: [String: AttributedString] = [:]
    /// 400 : au dessus des 300 messages qu'un fichier de conversation garde au plus
    /// (`FichierConversation.messagesMaximum`). À 200, une conversation de 250 messages vidait le
    /// cache à chaque dessin et le recalculait en entier : il ne servait plus à rien.
    private static let misesEnFormeGardées = 400

    @MainActor static func miseEnForme(_ texte: String) -> AttributedString {
        if let connue = misesEnForme[texte] { return connue }
        let rendue = SurveillantPrincipal.partagé.chronomètre(String(localized: "mise en forme d'un message", comment: "Chrono d'une pause de l'acteur principal")) {
            calculeLaMiseEnForme(texte)
        }
        if misesEnForme.count >= Self.misesEnFormeGardées { misesEnForme.removeAll(keepingCapacity: true) }
        misesEnForme[texte] = rendue
        return rendue
    }

    private static func calculeLaMiseEnForme(_ texte: String) -> AttributedString {
        let texte = sansTirets(texte)
        guard var a = try? AttributedString(markdown: texte, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)) else {
            return AttributedString(texte)
        }
        for run in a.runs where run.link != nil { a[run.range].link = nil }
        for run in a.runs {
            guard let intention = run.inlinePresentationIntent, intention.contains(.code) else { continue }
            let morceau = String(a[run.range].characters).trimmingCharacters(in: .whitespaces)
            guard !morceau.isEmpty else { continue }
            if morceau.hasPrefix("/") || morceau.hasPrefix("~") {
                let chemin = Self.développe(morceau)
                if FileManager.default.fileExists(atPath: chemin), let url = Self.urlFichier(chemin) {
                    a[run.range].link = url
                }
            } else if let url = Self.urlCommande(morceau) {
                a[run.range].link = url
            }
        }
        return a
    }

    static func développe(_ chemin: String) -> String {
        var c = (chemin as NSString).expandingTildeInPath
        while c.count > 1, c.hasSuffix("/") { c.removeLast() }
        return c
    }

    private static func urlFichier(_ chemin: String) -> URL? {
        guard let encodé = chemin.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) else { return nil }
        return URL(string: "\(LiensFichiers.schéma)://\(encodé)")
    }

    /// Le schéma des commandes à copier. Produit par Vigyl, consommé par Vigyl, jamais ouvert ailleurs.
    static let schémaCopie = "vigyl-copier"

    private static func urlCommande(_ commande: String) -> URL? {
        var c = URLComponents()
        c.scheme = schémaCopie
        c.host = "commande"
        c.queryItems = [URLQueryItem(name: "texte", value: commande)]
        return c.url
    }

    static func commande(de url: URL) -> String? {
        guard url.scheme == schémaCopie else { return nil }
        return URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "texte" }?.value
    }

    /// Un DOSSIER s'ouvre, pour montrer ce qu'il contient ; tout le reste se révèle, sélectionné.
    /// Une application est un dossier aussi, mais l'OUVRIR la lancerait : elle se révèle.
    static func ouvre(_ chemin: String) {
        var estDossier: ObjCBool = false
        let existe = FileManager.default.fileExists(atPath: chemin, isDirectory: &estDossier)
        if existe, estDossier.boolValue, !NSWorkspace.shared.isFilePackage(atPath: chemin) {
            NSWorkspace.shared.open(URL(fileURLWithPath: chemin, isDirectory: true))
        } else {
            RévèleDansFinder.révèle(chemin)
        }
    }
}

