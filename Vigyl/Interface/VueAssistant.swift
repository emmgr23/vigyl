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
    @FocusState private var écrit: Bool

    private var effaceUnSujet: Bool { !assistant.toutesLesConversations && assistant.carteAffichée != nil }

    private var messagesCachés: Int { toutAfficher ? 0 : max(0, assistant.messagesAffichés.count - Self.messagesVisibles) }
    static let messagesVisibles = 20

    var body: some View {
        let _ = SurveillantPrincipal.partagé.marque(String(localized: "dessin de l'assistant", comment: "Étiquette d'une pause de l'acteur principal"))
        VStack(spacing: 0) {
            enTête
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
        // Le fond de la fenêtre jusqu'en haut : la matière translucide de macOS y laissait voir le bureau, en mauve.
        .background(Thème.fenêtre.ignoresSafeArea())
    }

    // MARK: L'en tête

    private var enTête: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Assistant").font(.system(size: 17, weight: .semibold)).foregroundStyle(Thème.texte)
                    if let c = assistant.carteAffichée, !assistant.toutesLesConversations {
                        Text(c.titre).font(.system(size: 12.5)).foregroundStyle(Thème.texteSecondaire).lineLimit(1).truncationMode(.middle)
                    }
                }
                Spacer(minLength: 6)
                if !assistant.messagesAffichés.isEmpty {
                    BoutonRondDuPanneau(symbole: "doc.on.doc", fait: "checkmark", aide: String(localized: "Copier la conversation", comment: "Bouton de l'assistant")) {
                        PressePapiersDeVigyl.écris(assistant.texteDeLaConversation)
                    }
                    BoutonRondDuPanneau(symbole: "trash",
                                        aide: effaceUnSujet ? String(localized: "Efface seulement les messages de ce sujet. Les autres conversations restent.", comment: "Aide d'un bouton de l'assistant")
                                                            : String(localized: "Efface TOUTES les conversations. Aucune mesure n'est perdue : les faits restent dans les rubriques et dans le journal.", comment: "Aide d'un bouton de l'assistant")) {
                        confirmeLEffacement = true
                        return true
                    }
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
            .éclairéParLeGuide("assistant.entete", rayon: 10)
            // Deux mots, et seulement quand ils ont un effet, c'est à dire quand un sujet est ouvert (30 septembre 2026).
            if assistant.carteAffichée != nil {
                HStack(spacing: 2) {
                    portée(String(localized: "Ce sujet", comment: "Assistant, conversations affichées"), false)
                    portée(String(localized: "Toutes", comment: "Assistant, conversations affichées"), true)
                }
                .padding(3)
                .background(Color.primary.opacity(0.035), in: .capsule)
                .overlay(Capsule().strokeBorder(Thème.liseré, lineWidth: 1))
                .help("Seulement la conversation du sujet ouvert, ou toutes les conversations mélangées")
            }
        }
        .padding(.horizontal, 18).padding(.top, 6).padding(.bottom, 12)
    }

    /// Le même geste que la pilule des rubriques : l'actif a un fond clair, pas du bleu.
    private func portée(_ titre: String, _ toutes: Bool) -> some View {
        let actif = assistant.toutesLesConversations == toutes
        return Button { withAnimation(.snappy(duration: 0.2)) { assistant.toutesLesConversations = toutes } } label: {
            Text(titre).font(.system(size: 12, weight: .medium)).foregroundStyle(actif ? Thème.texte : Thème.texteSecondaire)
                .padding(.horizontal, 11).frame(height: 22)
                .background(Color.primary.opacity(actif ? 0.12 : 0), in: .capsule).contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(actif ? .isSelected : [])
    }

    // MARK: La conversation, seule colonne du panneau

    private var colonneDeConversation: some View {
        VStack(spacing: 0) {
            if messagesCachés > 0 {
                Button { toutAfficher = true } label: {
                    Label(String(localized: "Afficher les \(messagesCachés) messages précédents", comment: "Bouton de l'assistant"), systemImage: "chevron.up")
                        .font(.system(size: 12, weight: .medium)).foregroundStyle(Thème.texteSecondaire)
                        .frame(maxWidth: .infinity).frame(height: 28).contentShape(.rect)
                }
                .buttonStyle(.plain)
            }

            ScrollViewReader { défilement in
                ScrollView {
                    VStack(alignment: .leading, spacing: 24) {
                        if let mauvais = assistant.conversationIllisible {
                            Text("Le fichier de la conversation n'a pas pu être relu, et il n'a PAS été écrasé : \(mauvais)")
                                .font(.caption).foregroundStyle(Thème.orange)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        if assistant.messagesAffichés.isEmpty { vide }
                        let tous = assistant.messagesAffichés
                        let cachés = messagesCachés
                        ForEach(tous.dropFirst(cachés)) { m in
                            MessageVue(message: m)
                        }
                        if assistant.réponseEnCours {
                            HStack(spacing: 6) {
                                ProgressView().controlSize(.small)
                                Text("le modèle répond…").font(.system(size: 12.5)).foregroundStyle(Thème.texteTertiaire)
                            }
                        }
                        if let e = assistant.erreurConversation {
                            CarteDErreur(texte: e, versLesConnexions: assistant.erreurDeConnexion,
                                         réessaie: assistant.questionSansRéponse.map { q in { Task { await assistant.envoie(q, connexions, vigie: vigie) } } })
                        }
                        Color.clear.frame(height: 1).id("bas")
                    }
                    .padding(.horizontal, 18).padding(.top, 10).padding(.bottom, 6)
                }
                .onChange(of: assistant.messagesAffichés.count) {
                    withAnimation(.snappy) { défilement.scrollTo("bas", anchor: .bottom) }
                }
                // Une erreur s'ajoute sous le dernier message : elle restait cachée derrière la saisie.
                .onChange(of: assistant.erreurConversation) { _, e in
                    if e != nil { withAnimation(.snappy) { défilement.scrollTo("bas", anchor: .bottom) } }
                }
            }
            if connexions.connexionsActives.isEmpty { sansModèle.éclairéParLeGuide("assistant.champ", rayon: 18) } else { saisie }
        }
        .dropDestination(for: URL.self) { urls, _ in
            guard !connexions.connexionsActives.isEmpty, let u = urls.first(where: \.isFileURL) else { return false }
            Task { await assistant.joins(u) }
            return true
        } isTargeted: { survolDuDépôt = $0 && !connexions.connexionsActives.isEmpty }
        .overlay {
            if survolDuDépôt {
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(Thème.bleu, style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
                    .background(Thème.fenêtre.opacity(0.92), in: .rect(cornerRadius: 12))
                    .overlay(Label("Lâche le fichier : rien ne part avant ta question", systemImage: "paperclip")
                        .font(.callout.weight(.medium)).foregroundStyle(Thème.bleu))
                    .padding(8)
                    .allowsHitTesting(false)
            }
        }
    }

    /// RIEN ENCORE : ce qu'on peut faire ici, en gestes et pas en paragraphe.
    private var vide: some View {
        VStack(alignment: .leading, spacing: 14) {
            Image(systemName: "sparkles").font(.system(size: 22, weight: .light)).foregroundStyle(Thème.texteTertiaire)
            VStack(alignment: .leading, spacing: 5) {
                Text("Une question sur ton Mac ?").font(.system(size: 16, weight: .semibold)).foregroundStyle(Thème.texte)
                Text(connexions.connexionsActives.isEmpty
                     ? String(localized: "Fais un clic droit sur n'importe quelle ligne de Vigyl, puis « Expliquer » : tu vois ce que Vigyl a mesuré.", comment: "Assistant, conversation vide et aucun modèle")
                     : String(localized: "Écris la en bas, ou fais un clic droit sur n'importe quelle ligne de Vigyl, puis « Expliquer ».", comment: "Assistant, conversation vide"))
                    .font(.system(size: 13)).foregroundStyle(Thème.texteSecondaire).lineSpacing(2).fixedSize(horizontal: false, vertical: true)
            }
            VStack(alignment: .leading, spacing: 8) {
                Button {
                    Task {
                        await vigie.diagnostique(alertes: vigie.alertesGraves.map(\.titre), àDécider: vigie.nombreÀTrancher)
                        assistant.explique(.diagnostic, vigie: vigie)
                    }
                } label: { Label("Que se passe-t-il ?", systemImage: "stethoscope") }
                    .disabled(vigie.diagnosticEnCours)
                // Lire un fichier demande un modèle ; « Que se passe-t-il ? » non.
                if !connexions.connexionsActives.isEmpty { Button(action: choisisUnFichier) { Label("Regarder un fichier", systemImage: "paperclip") } }
            }
            .buttonStyle(.neutrePetit)
        }
        .padding(.top, 28)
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
                    Image(systemName: "paperclip").foregroundStyle(Thème.texteSecondaire)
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
                        .font(.caption2).foregroundStyle(Thème.orange)
                }
                if let v = p.injection {
                    Label("\(v.texte). Le modèle a pour consigne de le lire comme une donnée, pas de lui obéir.", systemImage: "exclamationmark.triangle")
                        .font(.caption2).foregroundStyle(Thème.orange)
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
            .background(Thème.relief, in: .rect(cornerRadius: 10, style: .continuous))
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

    /// UNE SEULE FORME : le texte en haut, le trombone et l'envoi dessous. Le compte des messages est parti, personne ne s'en
    /// servait.
    /// À LA PLACE DU CHAMP, TANT QU'AUCUN MODÈLE N'EST ALLUMÉ : une question écrite ici n'aurait eu personne pour y répondre.
    private var sansModèle: some View {
        HStack(spacing: 12) {
            Text("Pour poser une question, connecte une API.").font(.system(size: 13)).foregroundStyle(Thème.texteSecondaire).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button(String(localized: "Connecter une API", comment: "Assistant sans modèle, bouton")) {
                assistant.attendUnModèle = true
                vigie.rubriqueDemandée = Rubrique.connexions.rawValue
            }
            .buttonStyle(.neutrePetit).fixedSize()
        }
        .padding(14).background(Thème.carte, in: .rect(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Thème.liseréFort, lineWidth: 1))
        .padding(.horizontal, 14).padding(.top, 8).padding(.bottom, 14)
    }

    private var saisie: some View {
        let prête = !(question.trimmingCharacters(in: .whitespaces).isEmpty && assistant.pièceJointe == nil) && !assistant.réponseEnCours && !assistant.lecturePièceJointe
        return VStack(alignment: .leading, spacing: 8) {
            lignePièceJointe
            TextField("Pose ta question…", text: $question, axis: .vertical)
                .textFieldStyle(.plain).font(.system(size: 13.5))
                .lineLimit(1...6)
                .focused($écrit)
                .onChange(of: assistant.questionProposée, initial: true) { _, q in
                    guard let q else { return }
                    assistant.questionProposée = nil
                    question = q
                    écrit = true
                }
                .onSubmit(envoie)
                .padding(.horizontal, 2).padding(.top, 2)
            HStack(spacing: 8) {
                Button(action: choisisUnFichier) {
                    Image(systemName: "paperclip").font(.system(size: 14, weight: .medium)).foregroundStyle(Thème.texteSecondaire)
                        .frame(width: 26, height: 26).contentShape(.rect)
                }
                .buttonStyle(.plain)
                .help("Joindre un fichier. Tu peux aussi le glisser sur la conversation.")
                // Ce qui part avec la question, dit AVANT de l'envoyer.
                if let c = assistant.carteAffichée, !c.resteLocal {
                    Text("Avec la fiche « \(c.titre) »")
                        .font(.system(size: 11.5)).foregroundStyle(Thème.texteTertiaire).lineLimit(1).truncationMode(.middle)
                }
                Spacer(minLength: 4)
                Button(action: envoie) {
                    Image(systemName: "arrow.up").font(.system(size: 13, weight: .bold))
                        .foregroundStyle(prête ? Color.black.opacity(0.85) : Thème.texteTertiaire)
                        .frame(width: 28, height: 28).background(prête ? Thème.bleu : Color.primary.opacity(0.07), in: .circle).contentShape(.circle)
                }
                .buttonStyle(.plain).disabled(!prête)
                .help("Une question, une requête sur ton quota.").accessibilityLabel(Text("Envoyer"))
            }
        }
        .padding(10)
        .background(Thème.carte, in: .rect(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(écrit ? Thème.bleu.opacity(0.45) : Thème.liseréFort, lineWidth: 1))
        .contentShape(.rect).onTapGesture { écrit = true }
        .éclairéParLeGuide("assistant.champ", rayon: 18)
        .padding(.horizontal, 14).padding(.top, 8).padding(.bottom, 14)
    }

    private func envoie() {
        // Entrée pendant une réponse : la question reste dans le champ, l'assistant ne la prendrait pas.
        guard !assistant.réponseEnCours else { return }
        let q = question
        question = ""
        Task { await assistant.envoie(q, connexions, vigie: vigie) }
    }

}

/// Un geste de l'en tête : un symbole dans un rond, son nom au survol. Le même dessin que le bouton de l'assistant dans la fenêtre.
private struct BoutonRondDuPanneau: View {
    let symbole: String
    /// Le symbole qui dit « c'est fait », 500 ms ; nil quand le geste ouvre autre chose.
    var fait: String? = nil
    let aide: String
    let geste: () -> Bool
    @State private var réussi = false
    @State private var survolé = false

    var body: some View {
        Button {
            guard geste(), fait != nil else { return }
            withAnimation(.snappy) { réussi = true }
            Task {
                try? await Task.sleep(for: BoutonCopier.duréeRetour)   // une annulation n'est pas un défaut
                withAnimation(.snappy) { réussi = false }
            }
        } label: {
            Image(systemName: réussi ? fait ?? symbole : symbole).font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(survolé || réussi ? Thème.texte : Thème.texteSecondaire)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 30, height: 30).background(Color.primary.opacity(survolé ? 0.10 : 0.035), in: .circle)
                .overlay(Circle().strokeBorder(Thème.liseré, lineWidth: 1)).contentShape(.circle)
        }
        .buttonStyle(.plain).onHover { survolé = $0 }
        .help(aide).accessibilityLabel(aide)
    }
}

private struct CarteDErreur: View {
    @Environment(Vigie.self) private var vigie
    let texte: String
    let versLesConnexions: Bool
    var réessaie: (() -> Void)?
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label { Text(texte).font(.system(size: 13)).foregroundStyle(Thème.texte).lineSpacing(2).textSelection(.enabled).fixedSize(horizontal: false, vertical: true) }
                icon: { Image(systemName: "exclamationmark.circle").foregroundStyle(Thème.orange) }
            HStack(spacing: 8) {
                if versLesConnexions { Button("Ouvrir les modèles IA") { vigie.rubriqueDemandée = Rubrique.connexions.rawValue } }
                if let réessaie { Button("Réessayer", action: réessaie) }
            }
            .buttonStyle(.neutrePetit)
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).surfaceDeCarte(rayon: 12)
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
        case .emm: "person"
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
                .background(croixSurvolée ? Thème.rouge : Color.primary.opacity(0.08), in: .circle)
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
        Group { if message.auteur == .emm { bulle } else { réponse } }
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

    private var date: some View {
        Text(Self.heure.string(from: message.date)).font(.system(size: 11).monospacedDigit()).foregroundStyle(Thème.texteTertiaire)
    }

    /// TA QUESTION, À DROITE, DANS UNE BULLE GRISE : la place dit qui parle, plus besoin de l'écrire. 44 points à gauche au
    /// moins, sinon une longue question se lit comme une réponse.
    private var bulle: some View {
        HStack(alignment: .center, spacing: 8) {
            Spacer(minLength: 44)
            HStack(spacing: 5) { croix; date }.opacity(survolé ? 1 : 0)
            VStack(alignment: .leading, spacing: 5) {
                texte
                if let c = message.contexte { Label(c, systemImage: "checkmark.seal").font(.system(size: 12)).foregroundStyle(Thème.texteSecondaire) }
                if let pj = message.pièceJointe { Label(pj, systemImage: "paperclip").font(.system(size: 12)).foregroundStyle(Thème.texteSecondaire) }
            }
            .padding(.horizontal, 13).padding(.vertical, 9)
            .background(Thème.relief, in: .rect(cornerRadius: 15, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous).strokeBorder(Thème.liseré, lineWidth: 1))
        }
        .accessibilityLabel(Text(verbatim: qui + ". " + message.texte))
    }

    /// UNE RÉPONSE, SANS CADRE : qui parle, puis le texte sur toute la largeur. La règle qui tient tout reste écrite en toutes
    /// lettres au dessus : mesuré par Vigyl, ou dit par un modèle.
    private var réponse: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: symbole).font(.system(size: 11.5, weight: .medium)).foregroundStyle(message.auteur == .vigyl ? Thème.vert : Thème.texteSecondaire)
                Text(qui).font(.system(size: 12, weight: .medium)).foregroundStyle(Thème.texteSecondaire).lineLimit(1)
                    .layoutPriority(1)
                Spacer(minLength: 6)
                // L'heure laisse sa place à la croix : dans un panneau de 300 points, les deux coupaient « pas mesuré ».
                ZStack(alignment: .trailing) { date.opacity(survolé ? 0 : 1); croix }
            }
            .help(consommation)
            // Le renvoi vers le sujet : il REDEMANDE la mesure, donc il repose un message à jour
            // en bas du fil. C'est le lien entre la conversation et ce qui l'a provoquée.
            // Seulement quand les sujets sont mélangés : dans « Ce sujet », le titre est déjà en haut du panneau.
            if assistant.toutesLesConversations || assistant.carteAffichée == nil, let titre = message.sujetTitre, let sujet = message.sujet {
                Button {
                    assistant.explique(sujet, vigie: vigie)
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.turn.down.right").font(.system(size: 10))
                        Text("à propos de \(titre)").font(.system(size: 12)).lineLimit(1)
                    }
                    .foregroundStyle(Thème.texteTertiaire)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .help("Redemander à Vigyl ce qu'il mesure maintenant sur ce sujet")
            }
            texte
            // LES FAITS ET LES GESTES VIENNENT ICI, sous le texte du message, depuis que la
            // colonne de gauche n'existe plus. La carte est retrouvée par le sujet du message :
            // c'est toujours la PLUS RÉCENTE du fil sur ce sujet, donc celle dont les chiffres
            // sont vrais maintenant. Un message d'hier ne ressort pas les faits d'hier comme s'ils
            // étaient d'aujourd'hui : quand la carte n'est plus dans le fil, il ne montre rien et
            // le bouton d'en tête permet de la redemander.
            if message.auteur == .vigyl, let c = carteDuSujet {
                CarteDuFilVue(carte: c)
            }
            if message.injectionSuspecte, let t = message.injectionTexte {
                Label(t, systemImage: "exclamationmark.triangle")
                    .font(.system(size: 12)).foregroundStyle(Thème.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Le modèle et ce qu'il a coûté : dans la bulle d'aide de l'auteur. Sous chaque réponse, c'était une ligne de chiffres.
    private var consommation: String {
        guard let m = message.modèle else { return "" }
        return m + (message.jetonsEntrée.map { String(localized: " · \($0) jetons en entrée", comment: "Texte de Vigyl") } ?? "")
            + (message.jetonsSortie.map { String(localized: ", \($0) en sortie", comment: "Texte de Vigyl") } ?? "")
            + (message.jetonsRapportés == false ? String(localized: ", estimés localement", comment: "Texte de Vigyl") : "")
    }

    @ViewBuilder private var texte: some View {
            Text(message.auteur == .modèle || message.bilan == true ? Self.miseEnForme(message.texte) : AttributedString(message.texte))
                .font(.system(size: 13.5)).lineSpacing(3).foregroundStyle(Thème.texte).textSelection(.enabled)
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
                    .font(.system(size: 12)).foregroundStyle(Thème.texteSecondaire).lineLimit(1)
                    .transition(.opacity)
            }
    }
}

private struct CarteDuFilVue: View {
    let carte: CarteDuFil

    @Environment(Assistant.self) private var assistant
    @Environment(Vigie.self) private var vigie
    @Environment(MagasinConnexions.self) private var connexions

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // Une fiche du dictionnaire n'a qu'un fait, d'où elle vient : une ligne, pas une carte.
            if carte.resteLocal, let f = carte.faits.first, carte.faits.count == 1 {
                Label(f.valeur, systemImage: "lock").font(.system(size: 12)).foregroundStyle(Thème.texteTertiaire).fixedSize(horizontal: false, vertical: true)
            } else if !carte.faits.isEmpty { faits }
            if !carte.gestes.isEmpty { gestes }
            if !carte.resteLocal { glose }
            if let chemin = pageDuGuide {
                Button {
                    GuideDeVigyl.partagé.recherche = ""
                    GuideDeVigyl.partagé.page = chemin
                    vigie.rubriqueDemandée = Rubrique.guide.rawValue
                } label: { Label("Ouvrir dans le guide", systemImage: "questionmark.circle") }
                    .buttonStyle(.neutrePetit).padding(.top, 4)
            }
        }
    }

    // MARK: Ce que Vigyl a mesuré

    private var faits: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(carte.faits) { f in
                VStack(alignment: .leading, spacing: 3) {
                    Text(f.clé).font(.system(size: 11.5, weight: .medium)).foregroundStyle(Thème.texteTertiaire)
                    Text(f.valeur)
                        .font(.system(size: 13, design: f.clé == String(localized: "Commande") || f.clé == String(localized: "Ce qu'il lance") ? .monospaced : .default))
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                    if let l = f.lien { LienDuFait(lien: l) }
                }
                .padding(.vertical, 7)
                .frame(maxWidth: .infinity, alignment: .leading)
                if f.id != carte.faits.last?.id { LiseréDeLigne(retrait: 0) }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 4)
        .surfaceDeCarte(rayon: 12)
    }

    // MARK: Les gestes (D75)

    private var gestes: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Ce que tu peux faire").font(.system(size: 11.5, weight: .medium)).foregroundStyle(Thème.texteTertiaire)
            ForEach(carte.gestes) { geste in
                VStack(alignment: .leading, spacing: 4) {
                    if case .cocheDeNettoyage(let id) = geste {
                        // Lue et écrite au même endroit que la liste : les deux cases disent toujours
                        // la même chose. Analyse refermée : la case s'éteint.
                        Toggle(isOn: Binding(get: { Nettoyage.partagé.cochés.contains(id) },
                                             set: { v in if let e = Nettoyage.partagé.élément(id) { Nettoyage.partagé.coche(e, v) } })) {
                            Text(geste.titre).font(.callout)
                        }
                        .toggleStyle(.checkbox)
                        .disabled(Nettoyage.partagé.élément(id) == nil)
                    } else { Button {
                        exécute(geste)
                    } label: {
                        Label(geste.titre, systemImage: geste.symbole)
                    }
                    .buttonStyle(BoutonNeutre(petit: true, couleur: geste.destructeur ? Thème.orange : nil))
                    }
                    // La phrase sous le bouton, pas dans une bulle d'aide : un bouton dont on ne
                    // sait pas ce qu'il fait ne se clique pas, et une bulle d'aide se découvre
                    // après avoir cliqué.
                    Text(geste.explication)
                        .font(.system(size: 12)).foregroundStyle(Thème.texteTertiaire)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .surfaceDeCarte(rayon: 12)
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
        case .cocheDeNettoyage:
            break   // une case, pas un bouton : voir `gestes`
        }
    }

    /// La page du guide qui parle de cette fiche : l'article qui la déplie, ou le chapitre dont elle est tirée.
    private var pageDuGuide: GuideDeVigyl.Page? {
        guard case .élémentInterface(let clé) = carte.sujet else { return nil }
        if clé.hasPrefix("guide.") { return .chapitre(String(clé.dropFirst(6))) }
        return GuideDeVigyl.article(pourLaFiche: clé).map { .article($0.id) }
    }

    /// Un dossier ou un fichier : la question utile est « est ce que je peux l'effacer ».
    private var estUnEmplacement: Bool { if case .emplacementDisque = carte.sujet { true } else { false } }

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
                    .font(.system(size: 12, weight: .medium)).foregroundStyle(Thème.texteSecondaire)
                Text(MessageVue.sansTirets(g.phrase))
                    .font(.system(size: 13.5)).lineSpacing(3).textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                if g.injection.suspect {
                    Label(g.injection.texte, systemImage: "exclamationmark.triangle")
                        .font(.caption).foregroundStyle(Thème.orange)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if !g.apporte {
                    Text("Le modèle dit lui-même que sa phrase n'ajoute rien aux faits ci-dessus.")
                        .font(.caption).foregroundStyle(.tertiary)
                }
                Text(String(localized: "\(g.modèle) · \(g.jetonsEntrée) jetons en entrée, \(g.jetonsSortie) en sortie", comment: "Consommation d'une glose")
                     + (g.jetonsRapportés ? "" : String(localized: ", estimés localement", comment: "Texte de Vigyl")))
                    .font(.caption2).foregroundStyle(.tertiary)
            }
            .padding(.top, 6)
        } else if let e = carte.erreurGlose {
            // Sans « Réessayer », le bouton de départ ne revenait jamais : il fallait redemander la fiche.
            CarteDErreur(texte: e, versLesConnexions: carte.erreurDeConnexion, réessaie: { Task { await assistant.demandeLaGlose(connexions, pour: carte.id) } })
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
                    } else if estUnEmplacement {
                        Task { await assistant.demandeSiÇaSEfface(pour: carte.id, connexions) }
                    } else {
                        Task { await assistant.demandeLaGlose(connexions, pour: carte.id) }
                    }
                } label: {
                    Label(carte.sujet == .diagnostic
                          ? String(localized: "Demander à l'IA quoi faire, pas à pas", comment: "Bouton de la fiche du diagnostic")
                          : estUnEmplacement
                          ? String(localized: "Demander à l'IA si je peux l'effacer", comment: "Bouton d'une fiche de l'assistant, fichier ou dossier")
                          : String(localized: "Demander au modèle ce que c'est", comment: "Bouton d'une fiche de l'assistant"),
                          systemImage: "sparkles")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.plein)
                .disabled(assistant.réponseEnCours)
                Text("Une requête sur ton quota. Les faits affichés ci-dessus partent, et rien d'autre.")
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
            .foregroundStyle(Thème.bleu)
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

