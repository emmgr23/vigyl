//  VueGuide.swift
//  Vigyl
//
//  Le guide se lit en deux colonnes : à gauche les chapitres, un par page de Vigyl, à droite ce qu'on lit. La recherche marche
//  sans aucune IA ; l'assistant est proposé quand elle ne trouve pas.

import SwiftUI

struct PageDAide: View {
    @Environment(Vigie.self) private var vigie
    @Binding var rubrique: Rubrique
    /// Pour les captures : l'onglet et la fiche de Retours.
    var essai: VueRetours.Onglet? = nil, ouvert: String? = nil
    @AppStorage("retoursOnglet", store: Nuage.garde) private var gardé = VueRetours.Onglet.signaler.rawValue

    private enum Onglet: Hashable { case guide, signaler, idées }
    private var onglet: Binding<Onglet> {
        Binding(get: { rubrique == .retours ? ((essai?.rawValue ?? gardé) == VueRetours.Onglet.idées.rawValue ? .idées : .signaler) : .guide },
                set: { o in
                    guard o != .guide else { rubrique = .guide; return }
                    gardé = (o == .idées ? VueRetours.Onglet.idées : .signaler).rawValue
                    rubrique = .retours
                })
    }

    var body: some View {
        VStack(spacing: 0) {
            let s = Signalements.partagé.nonLus, d = Demandes.partagé.nouvelles
            OngletsDePage(pages: [(.guide, String(localized: "Guide", comment: "Onglet de la page Aide")),
                                  (.signaler, VueRetours.signaler + (s > 0 ? "  (\(s))" : "")),
                                  (.idées, VueRetours.idées + (d > 0 ? "  (\(d))" : ""))], choix: onglet)
            if rubrique == .retours { VueRetours(essai: essai, ouvert: ouvert) } else { VueGuide() }
        }
        .onChange(of: GuideDeVigyl.partagé.onglet, initial: true) { _, o in
            switch o {
            case .signaler: onglet.wrappedValue = .signaler
            case .idees: onglet.wrappedValue = .idées
            default: return
            }
            GuideDeVigyl.partagé.onglet = nil
        }
    }
}

struct VueGuide: View {
    @Environment(Vigie.self) private var vigie
    @Environment(Assistant.self) private var assistant
    @Bindable private var guide = GuideDeVigyl.partagé
    @FocusState private var cherche: Bool

    private var question: String { guide.recherche.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        HStack(spacing: 0) {
            sommaire.frame(width: 268)
            Rectangle().fill(Thème.liseré).frame(width: 1).padding(.top, 8)
            ScrollViewReader { lecteur in
                ScrollView {
                    Color.clear.frame(height: 0).id("haut")
                    lecture
                        .frame(maxWidth: 820, alignment: .leading)
                        .padding(.horizontal, 36).padding(.top, 20).padding(.bottom, 40)
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                }
                .onChange(of: guide.page) { lecteur.scrollTo("haut", anchor: .top) }
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }

    // MARK: À gauche

    private var chapitreOuvert: String? {
        guard question.isEmpty else { return nil }
        switch guide.page {
        case .accueil: return nil
        case .chapitre(let c): return c
        case .article(let a): return GuideDeVigyl.chapitre(de: a)?.id
        }
    }

    private var sommaire: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").font(.system(size: 12.5)).foregroundStyle(Thème.texteTertiaire)
                    TextField(String(localized: "Chercher dans le guide", comment: "Guide, champ de recherche"), text: $guide.recherche).textFieldStyle(.plain).font(.system(size: 13.5)).focused($cherche)
                    if !guide.recherche.isEmpty {
                        Button { guide.recherche = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(Thème.texteTertiaire) }
                            .buttonStyle(.plain).accessibilityLabel(Text("Effacer la recherche"))
                    }
                }
                .padding(.horizontal, 11).frame(height: 34).surfaceDeCarte(rayon: 10)
                .padding(.bottom, 12)
                ligne("questionmark.circle", String(localized: "Que veux-tu faire ?", comment: "Guide, première page"), nil, ouverte: question.isEmpty && guide.page == .accueil) { guide.page = .accueil }
                    .padding(.bottom, 8)
                ForEach(GuideDeVigyl.chapitres) { c in
                    ligne(c.symbole, c.titre, c.articles.count, ouverte: chapitreOuvert == c.id) { guide.page = .chapitre(c.id) }
                }
            }
            .padding(.leading, 24).padding(.trailing, 12).padding(.top, 10).padding(.bottom, 20)
        }
        .scrollIndicators(.never)
    }

    private func ligne(_ symbole: String, _ titre: String, _ nombre: Int?, ouverte: Bool, _ geste: @escaping () -> Void) -> some View {
        Button { guide.recherche = ""; geste() } label: {
            HStack(spacing: 10) {
                Image(systemName: symbole).font(.system(size: 13, weight: .medium)).foregroundStyle(ouverte ? Thème.texte : Thème.texteSecondaire).frame(width: 20)
                Text(titre).font(.system(size: 13.5, weight: .medium)).foregroundStyle(Thème.texte.opacity(ouverte ? 1 : 0.88)).lineLimit(1)
                Spacer(minLength: 4)
                if let nombre { Text(verbatim: "\(nombre)").font(.system(size: 12.5).monospacedDigit()).foregroundStyle(Thème.texteTertiaire) }
            }
            .padding(.horizontal, 10).frame(height: 32)
        }
        .buttonStyle(LigneDuSommaire(ouverte: ouverte))
        .accessibilityAddTraits(ouverte ? .isSelected : [])
    }

    // MARK: À droite

    @ViewBuilder private var lecture: some View {
        if !question.isEmpty { résultats }
        else {
            switch guide.page {
            case .accueil: accueil
            case .chapitre(let id): if let c = ChapitreDuGuide.tous.first(where: { $0.id == id }) { chapitre(c) }
            case .article(let id): if let a = GuideDeVigyl.article(id) { PageDArticle(article: a).id(id) }
            }
        }
    }

    private func titre(_ t: String, _ sous: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(t).font(.system(size: 30, weight: .semibold)).foregroundStyle(Thème.texte)
            Text(sous).font(.system(size: 15)).foregroundStyle(Thème.texteSecondaire).fixedSize(horizontal: false, vertical: true)
        }
    }

    private var accueil: some View {
        VStack(alignment: .leading, spacing: 0) {
            titre(String(localized: "Que veux-tu faire ?", comment: "Guide, première page"),
                  String(localized: "Choisis, et Vigyl te montre où cliquer.", comment: "Guide, première page"))
            // 208 points au moins : le titre le plus long tient sur deux lignes, et trois cartes tiennent dans une fenêtre de 1 000 points.
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 208), spacing: 12)], spacing: 12) {
                ForEach(GuideDeVigyl.gestesMontrés.compactMap { GuideDeVigyl.article($0) }) { a in CarteDeGeste(article: a) { guide.page = .article(a.id) } }
            }
            .padding(.top, 22)
            ÉtiquetteDeSection(titre: String(localized: "Ce que Vigyl fait tout seul", comment: "Guide, titre")).padding(.top, 30).padding(.bottom, 12)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 300), spacing: 24, alignment: .leading)], alignment: .leading, spacing: 10) {
                seul("doc.text.magnifyingglass", String(localized: "Vérifie chaque programme téléchargé", comment: "Guide, ce que Vigyl fait seul"))
                seul("doc.on.clipboard", String(localized: "Te prévient quand tu copies une commande dangereuse", comment: "Guide, ce que Vigyl fait seul"))
                seul("power", String(localized: "Signale ce qui se met à démarrer tout seul", comment: "Guide, ce que Vigyl fait seul"))
                seul("bell", String(localized: "Garde 30 jours d'alertes", comment: "Guide, ce que Vigyl fait seul"))
            }
            Button(String(localized: "Revoir l'accueil de Vigyl", comment: "Guide, bouton")) { assistant.ouvert = false; Bienvenue.partagé.rouvre() }
                .buttonStyle(.neutrePetit).padding(.top, 30)
        }
    }
    private func seul(_ symbole: String, _ texte: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: symbole).font(.system(size: 13, weight: .medium)).foregroundStyle(Thème.vert).frame(width: 20)
            Text(texte).font(.system(size: 13.5)).foregroundStyle(Thème.texte).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func chapitre(_ c: ChapitreDuGuide) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(c.titre).font(.system(size: 30, weight: .semibold)).foregroundStyle(Thème.texte)
            liste(c.articles, avecChapitre: false).padding(.top, 14)
        }
    }

    private var résultats: some View {
        let l = GuideDeVigyl.trouve(question)
        return VStack(alignment: .leading, spacing: 0) {
            titre(l.isEmpty ? String(localized: "Rien dans le guide pour ces mots", comment: "Guide, recherche vide") : String(localized: "\(l.count) réponses", comment: "Guide, recherche ; accordé au pluriel par le catalogue"),
                  l.isEmpty ? String(localized: "Pose la question à l'assistant, avec tes mots.", comment: "Guide, recherche vide") : String(localized: "Tu ne trouves pas ? Demande à l'assistant.", comment: "Guide, recherche"))
            if !l.isEmpty { liste(Array(l.prefix(12)), avecChapitre: true).padding(.top, 14) }
            BoutonDemande(question: question).padding(.top, 20)
        }
    }

    private func liste(_ l: [ArticleDuGuide], avecChapitre: Bool) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(l.enumerated()), id: \.element.id) { i, a in
                if i > 0 { Rectangle().fill(Thème.liseré).frame(height: 1) }
                LigneDArticle(article: a, précision: avecChapitre ? GuideDeVigyl.chapitre(de: a.id)?.titre : nil) { guide.recherche = ""; guide.page = .article(a.id) }
            }
        }
    }
}

// MARK: - Un article

private struct PageDArticle: View {
    @Environment(Vigie.self) private var vigie
    @Environment(\.accessibilityReduceMotion) private var sansMouvement
    let article: ArticleDuGuide
    @State private var déplié = false
    private var guide: GuideDeVigyl { .partagé }

    var body: some View {
        let chapitre = GuideDeVigyl.chapitre(de: article.id)
        VStack(alignment: .leading, spacing: 0) {
            if let chapitre {
                Button { guide.page = .chapitre(chapitre.id) } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "chevron.left").font(.system(size: 10.5, weight: .semibold))
                        Text(chapitre.titre).font(.system(size: 13, weight: .medium))
                    }
                    .foregroundStyle(Thème.texteSecondaire).contentShape(.rect)
                }
                .buttonStyle(.plain).padding(.bottom, 12)
            }
            Text(article.titre).font(.system(size: 28, weight: .semibold)).foregroundStyle(Thème.texte).fixedSize(horizontal: false, vertical: true)
            Text(article.réponse).font(.system(size: 16)).foregroundStyle(Thème.texte.opacity(0.88)).lineSpacing(4).fixedSize(horizontal: false, vertical: true).padding(.top, 10)
            if let direct = EnDirect.phrase(article.id, vigie) {
                HStack(spacing: 9) {
                    Circle().fill(Thème.vert).frame(width: 7, height: 7)
                    Text("Sur ton Mac :").foregroundStyle(Thème.texteSecondaire)
                    Text(direct).foregroundStyle(Thème.texte)
                }
                .font(.system(size: 13.5)).padding(.horizontal, 14).padding(.vertical, 11).surfaceDeCarte(rayon: 11).padding(.top, 20)
            }
            if !article.étapes.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(Array(article.étapes.enumerated()), id: \.offset) { i, é in
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            Text(verbatim: "\(i + 1)").font(.system(size: 12.5, weight: .semibold).monospacedDigit()).foregroundStyle(Thème.texte)
                                .frame(width: 24, height: 24).background(Thème.relief, in: .circle)
                            Text(é.texte).font(.system(size: 15)).foregroundStyle(Thème.texte).lineSpacing(2).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .padding(.top, 24)
            }
            if let note = article.note {
                Text(note).font(.system(size: 14)).foregroundStyle(Thème.texteSecondaire).lineSpacing(2).fixedSize(horizontal: false, vertical: true).padding(.top, 18)
            }
            HStack(spacing: 10) {
                if article.seMontre {
                    Button { guide.montre(article) } label: { Text("Montre-moi") }.buttonStyle(.plein)
                }
                BoutonDemande(question: article.titre)
            }
            .padding(.top, 26)
            détails
            voirAussi(chapitre)
        }
        .frame(maxWidth: 640, alignment: .leading)
    }

    /// Les fiches du clic droit, mot pour mot : le même texte, au même endroit du code.
    @ViewBuilder private var détails: some View {
        let l = article.détails.compactMap { DictionnaireInterface.entrée($0) }
        if !l.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                Button { withAnimation(sansMouvement ? nil : .snappy(duration: 0.2)) { déplié.toggle() } } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).rotationEffect(.degrees(déplié ? 90 : 0))
                        Text("En détail").font(.system(size: 14, weight: .medium))
                        Spacer()
                    }
                    .foregroundStyle(Thème.texteSecondaire).contentShape(.rect)
                }
                .buttonStyle(.plain).accessibilityValue(déplié ? Text("Déplié") : Text("Replié"))
                if déplié {
                    VStack(alignment: .leading, spacing: 18) {
                        ForEach(Array(l.enumerated()), id: \.offset) { _, e in
                            VStack(alignment: .leading, spacing: 5) {
                                Text(e.titre).font(.system(size: 14, weight: .semibold)).foregroundStyle(Thème.texte)
                                Text(e.texte).font(.system(size: 13.5)).foregroundStyle(Thème.texteSecondaire).lineSpacing(3).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                    .padding(.top, 14).padding(.leading, 19)
                }
            }
            .padding(.top, 30)
        }
    }

    @ViewBuilder private func voirAussi(_ c: ChapitreDuGuide?) -> some View {
        if let c, let i = c.articles.firstIndex(where: { $0.id == article.id }) {
            // Les trois suivants du chapitre, en boucle.
            let l = (1...3).map { c.articles[(i + $0) % c.articles.count] }.filter { $0.id != article.id }
            VStack(alignment: .leading, spacing: 9) {
                ÉtiquetteDeSection(titre: String(localized: "Voir aussi", comment: "Guide"))
                ForEach(l) { a in
                    Button { guide.page = .article(a.id) } label: { Text(a.titre).font(.system(size: 14)).foregroundStyle(Thème.bleu).contentShape(.rect) }.buttonStyle(.plain)
                }
            }
            .padding(.top, 32)
        }
    }
}

/// CE QUE VIGYL MESURE EN CE MOMENT SUR LE SUJET. Rien plutôt qu'un zéro quand ce n'est pas mesuré.
enum EnDirect {
    @MainActor static func phrase(_ id: String, _ v: Vigie) -> String? {
        switch id {
        case "couper":
            guard case .filtreConfiguré = v.étapeNarc else { return nil }
            let n = v.règlesNarc.applicationsBloquées.count
            return n == 0 ? String(localized: "aucune app n'est coupée.", comment: "Guide, en direct") : String(localized: "\(n) apps coupées par toi.", comment: "Guide, en direct ; accordé au pluriel par le catalogue")
        case "filtre":
            if case .filtreConfiguré = v.étapeNarc { return String(localized: "le filtre réseau est allumé.", comment: "Guide, en direct") }
            return String(localized: "le filtre réseau est éteint.", comment: "Guide, en direct")
        case "defenses":
            let n = v.réglagesÀRevoir.count
            guard !v.contrôles.isEmpty else { return nil }
            return n == 0 ? String(localized: "aucune défense à revoir.", comment: "Guide, en direct") : String(localized: "\(n) défenses à revoir.", comment: "Guide, en direct ; accordé au pluriel par le catalogue")
        case "attend", "moi":
            guard v.journalDeBordChargé else { return nil }
            let n = v.nombreÀTrancher
            return n == 0 ? String(localized: "rien n'attend ta réponse.", comment: "Guide, en direct") : String(localized: "\(n) choses attendent ta réponse.", comment: "Guide, en direct ; accordé au pluriel par le catalogue")
        case "place":
            guard let d = Ménage.partagé.disques.first(where: \.interne) else { return nil }
            return String(localized: "\(Octets.lisible(Int(clamping: d.libre))) libres.", comment: "Guide, en direct ; une taille")
        case "ouverture":
            return OuvertureAvecLeMac.partagé.allumée ? String(localized: "Vigyl s'ouvre avec ton Mac.", comment: "Guide, en direct") : String(localized: "Vigyl ne s'ouvre pas tout seul.", comment: "Guide, en direct")
        default: return nil
        }
    }
}

// MARK: - Les pièces

private struct CarteDeGeste: View {
    let article: ArticleDuGuide
    let ouvre: () -> Void
    @State private var survol = false
    var body: some View {
        let forme = RoundedRectangle(cornerRadius: 14, style: .continuous)
        Button(action: ouvre) {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Image(systemName: symbole).font(.system(size: 17, weight: .medium)).foregroundStyle(Thème.texte)
                    Spacer()
                    if GuideDeVigyl.partagé.faits.contains(article.id) {
                        Image(systemName: "checkmark.circle.fill").font(.system(size: 14)).foregroundStyle(Thème.vert).accessibilityLabel(Text("Déjà suivi"))
                    }
                }
                Spacer(minLength: 14)
                Text(article.titre).font(.system(size: 14.5, weight: .semibold)).foregroundStyle(Thème.texte).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            }
            .padding(15).frame(maxWidth: .infinity, alignment: .leading).frame(height: 104)
            .background(survol ? Thème.relief : Thème.carte, in: forme)
            .overlay(forme.strokeBorder(survol ? Color.primary.opacity(0.22) : Thème.liseré, lineWidth: 1))
            .contentShape(forme)
        }
        .buttonStyle(.plain).onHover { survol = $0 }
        .animation(.easeOut(duration: 0.15), value: survol)
    }
    private var symbole: String {
        switch article.id {
        case "expliquer": "sparkles"
        case "couper": "network.slash"
        case "verifier": "doc.text.magnifyingglass"
        case "place": "internaldrive"
        case "desinstaller": "square.grid.2x2"
        case "lent": "gauge.with.dots.needle.50percent"
        case "demarrage": "power"
        case "ranger": "menubar.rectangle"
        default: "bitcoinsign.circle"
        }
    }
}

private struct LigneDArticle: View {
    let article: ArticleDuGuide
    let précision: String?
    let ouvre: () -> Void
    @State private var survol = false
    var body: some View {
        Button(action: ouvre) {
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(article.titre).font(.system(size: 15, weight: .semibold)).foregroundStyle(Thème.texte)
                    Text(article.réponse).font(.system(size: 13.5)).foregroundStyle(Thème.texteSecondaire).lineLimit(1)
                }
                Spacer(minLength: 12)
                if let précision { Text(précision).font(.system(size: 12.5)).foregroundStyle(Thème.texteTertiaire).fixedSize() }
                Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).foregroundStyle(Thème.texteTertiaire.opacity(survol ? 1 : 0.6))
            }
            .padding(.vertical, 12).padding(.horizontal, 12)
            .background(Color.primary.opacity(survol ? 0.045 : 0), in: .rect(cornerRadius: 10, style: .continuous))
            .contentShape(.rect)
        }
        .buttonStyle(.plain).onHover { survol = $0 }
        .padding(.horizontal, -12)
    }
}

/// Pose la question dans l'assistant. Rien n'est envoyé : la phrase attend dans le champ (D12).
private struct BoutonDemande: View {
    @Environment(Assistant.self) private var assistant
    let question: String
    var body: some View {
        Button { assistant.questionProposée = question; assistant.ouvert = true } label: { Label("Demander à l'assistant", systemImage: "sparkles") }.buttonStyle(.neutre)
    }
}

struct LigneDuSommaire: ButtonStyle {
    let ouverte: Bool
    @State private var survol = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(Color.primary.opacity(ouverte ? 0.09 : (configuration.isPressed ? 0.07 : survol ? 0.045 : 0)), in: .rect(cornerRadius: 9, style: .continuous))
            .contentShape(.rect).onHover { survol = $0 }
    }
}
