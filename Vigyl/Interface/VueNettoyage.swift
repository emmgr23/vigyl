//  VueNettoyage.swift
//  Vigyl
//
//  CHAQUE LIGNE SE DEMANDE À L'ASSISTANT (même message) : « lui demander ce que c'est et est-ce que ça
//  craint si je l'efface ». Le bouton ouvre la fiche des faits mesurés ; la question à l'IA est le
//  bouton d'après, une fois qu'on a vu ce qui partirait (D12).
//
//  Trois temps, comme la désinstallation : analyser (rien n'est touché), montrer tout avec une case
//  par ligne et la raison de chaque case, puis, au bouton rouge seulement, la corbeille (D107).

import AppKit
import SwiftUI

nonisolated extension Notification.Name {
    /// Le menu du clic droit et le panneau de l'œil demandent cette page (reçu par
    /// `OuvreurDeFenêtres`).
    static let vigylOuvreLeNettoyage = Notification.Name("com.emm.Vigyl.ouvreLeNettoyage")
}

// MARK: - L'avis et l'ancienneté

extension AvisDeNettoyage {
    var couleur: Color {
        switch self {
        case .effaçable: Thème.vert
        case .seRefait: Thème.bleu
        case .àRegarder: Thème.orange
        case .pasMaintenant: Thème.rouge
        }
    }
}

/// « Tu peux l'effacer », « Regarde avant » : l'avis, à côté du nom, dans la couleur de son sens.
struct PastilleDAvis: View {
    let avis: AvisDeNettoyage
    var body: some View {
        Label { Text(avis.titre) } icon: { Image(systemName: avis.symbole).font(.system(size: 9.5, weight: .bold)) }
            .labelStyle(.titleAndIcon)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(avis.couleur)
            .padding(.horizontal, 8).padding(.vertical, 2.5)
            .background(avis.couleur.opacity(0.14), in: .capsule)
            .fixedSize()
            .help(avis.explication)
    }
}

struct Ancienneté: View {
    let date: Date?
    var repère: ÉlémentANettoyer.Repère = .écriture

    var body: some View {
        if let texte {
            Label { Text(texte) } icon: { Image(systemName: "clock").font(.system(size: 10.5, weight: .semibold)) }
                .labelStyle(.titleAndIcon)
                .font(.system(size: 12, weight: .medium)).foregroundStyle(Thème.ambre)
                .lineLimit(1)
        }
    }
    private var texte: String? {
        // Par jour du calendrier : écrit hier soir, c'était « aujourd'hui » jusqu'à la même heure.
        let c = Calendar.current
        guard let date, let j = c.dateComponents([.day], from: c.startOfDay(for: date), to: c.startOfDay(for: Date())).day.map({ max(0, $0) }) else { return nil }
        switch repère {
        case .ouverture:
            return j == 0 ? String(localized: "Ouvert aujourd'hui", comment: "Ancienneté d'un fichier")
                          : String(localized: "Pas ouvert depuis \(j) jours", comment: "Ancienneté d'un fichier ; accordé au pluriel par le catalogue")
        case .arrivée:
            return j == 0 ? String(localized: "Arrivé aujourd'hui", comment: "Ancienneté d'un fichier")
                          : String(localized: "Là depuis \(j) jours, aucune ouverture notée", comment: "Ancienneté d'un fichier ; accordé au pluriel par le catalogue")
        case .inutilisée:
            return j == 0 ? String(localized: "Réglages écrits aujourd'hui", comment: "Ancienneté d'une app")
                          : String(localized: "Semble inutilisée depuis \(j) jours", comment: "Ancienneté d'une app ; accordé au pluriel par le catalogue")
        case .écriture:
            return j == 0 ? String(localized: "Écrit aujourd'hui", comment: "Ancienneté d'un dossier")
                          : String(localized: "Rien d'écrit depuis \(j) jours", comment: "Ancienneté d'un dossier ; accordé au pluriel par le catalogue")
        }
    }
}

/// Des pastilles côte à côte, qui passent à la ligne quand la fenêtre est étroite.
struct RangéeQuiPasseÀLaLigne: Layout {
    var espace: CGFloat = 8

    private func place(_ largeur: CGFloat, _ vues: Subviews) -> (points: [CGPoint], taille: CGSize) {
        var points: [CGPoint] = [], x: CGFloat = 0, y: CGFloat = 0, haut: CGFloat = 0, droite: CGFloat = 0
        for v in vues {
            let t = v.sizeThatFits(.unspecified)
            if x > 0, x + t.width > largeur { x = 0; y += haut + espace; haut = 0 }
            points.append(CGPoint(x: x, y: y))
            x += t.width + espace
            haut = max(haut, t.height)
            droite = max(droite, x - espace)
        }
        return (points, CGSize(width: droite, height: y + haut))
    }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        place(proposal.width ?? .infinity, subviews).taille
    }
    func placeSubviews(in cadre: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (v, p) in zip(subviews, place(cadre.width, subviews).points) {
            v.place(at: CGPoint(x: cadre.minX + p.x, y: cadre.minY + p.y), proposal: .unspecified)
        }
    }
}

struct VueNettoyage: View {
    @Environment(Vigie.self) private var vigie
    private var n: Nettoyage { .partagé }
    private var ménage: Ménage { .partagé }
    @State private var repliées: Set<ÉlémentANettoyer.Catégorie> = []
    @State private var entières: Set<ÉlémentANettoyer.Catégorie> = []
    @State private var dépliées: Set<String> = []
    @State private var demande = false
    /// Le bouton rouge vient de mener aux lignes cochées : un double clic ne doit pas jeter dans la foulée.
    @State private var vientDArriver = false

    static let lignes = 6

    var body: some View {
        VStack(spacing: 0) {
            switch n.phase {
            case .jet: attente.frame(maxWidth: .infinity, maxHeight: .infinity)
            case .fin: fin.frame(maxWidth: .infinity, maxHeight: .infinity)
            default:
                onglets.padding(.horizontal, 24).padding(.top, 12).padding(.bottom, 2)
                page.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            if piedUtile {
                Rectangle().fill(Thème.liseré).frame(height: 1)
                pied.padding(.horizontal, 24).padding(.vertical, 14)
            }
        }
        .animation(.snappy(duration: 0.25), value: n.phase)
        // Une section repliée ailleurs cacherait des lignes qui vont partir.
        .onChange(of: n.partie) { _, p in if p == .cochés { repliées = [] } }
    }

    // MARK: Les onglets

    /// LA BANDE DES PARTIES. Toujours là, même avant l'analyse : désinstaller une app ou lire l'historique n'en a pas
    /// besoin. Des noms seulement : les tailles sont au résumé, une fois.
    private var onglets: some View {
        RangéeQuiPasseÀLaLigne(espace: 8) {
            ForEach(Nettoyage.Partie.allCases.filter { $0 != .cochés || n.partie == .cochés || !n.sélection.isEmpty }) { p in
                let choisi = n.partie == p && n.mots.isEmpty
                Button { withAnimation(.snappy(duration: 0.2)) { n.partie = p } } label: {
                    HStack(spacing: 6) {
                        Image(systemName: symbole(p)).font(.system(size: 11, weight: .medium)).foregroundStyle(teinte(p))
                        Text(p == .cochés ? titre(p) + " " + String(n.sélection.count) : titre(p)).font(.system(size: 12.5, weight: choisi ? .semibold : .medium))
                            .foregroundStyle(choisi ? Thème.texte : Thème.texteSecondaire)
                    }
                    // Une hauteur pour toutes : les symboles n'ont pas la même, et la rangée ondulait.
                    .padding(.horizontal, 13).frame(height: 32)
                    .background(choisi ? teinte(p).opacity(0.14) : Thème.carte, in: .capsule)
                    .overlay(Capsule().strokeBorder(choisi ? teinte(p).opacity(0.5) : Thème.liseré, lineWidth: 1))
                    .contentShape(.capsule)
                }
                .buttonStyle(.plain)
                .repère(Self.repère(p))
                .accessibilityAddTraits(choisi ? .isSelected : [])
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    /// Le nom de l'onglet pour le guide. Le résumé et les cochés n'ont pas d'article à eux.
    private static func repère(_ p: Nettoyage.Partie) -> String? {
        switch p {
        case .apps: "menage.onglet.apps"
        case .développement: "menage.onglet.dev"
        case .restes: "menage.onglet.restes"
        case .fichiers: "menage.onglet.fichiers"
        case .place: "menage.onglet.place"
        case .ensemble, .cochés: nil
        }
    }
    private func titre(_ p: Nettoyage.Partie) -> String {
        switch p {
        case .ensemble: String(localized: "Résumé", comment: "Ménage, onglet")
        case .apps: String(localized: "Désinstaller", comment: "Ménage, onglet")
        case .développement: String(localized: "Développement", comment: "Ménage, partie de la page")
        case .restes: String(localized: "Restes et caches", comment: "Ménage, onglet")
        case .fichiers: String(localized: "Tes fichiers", comment: "Ménage, onglet")
        case .place: String(localized: "Place du disque", comment: "Ménage, onglet")
        case .cochés: String(localized: "Cochés", comment: "Ménage, onglet des lignes cochées")
        }
    }
    private func symbole(_ p: Nettoyage.Partie) -> String {
        switch p {
        case .ensemble: "gauge.with.dots.needle.33percent"
        case .apps: "square.grid.2x2"
        case .développement: "hammer"
        case .restes: "archivebox"
        case .fichiers: "film.stack"
        case .place: "chart.bar.xaxis"
        case .cochés: "checkmark.square"
        }
    }
    private func teinte(_ p: Nettoyage.Partie) -> Color {
        switch p {
        case .ensemble: Thème.vert
        case .apps: Thème.sarcelle
        case .développement: Thème.violet
        case .restes: Thème.bleu
        case .fichiers: Thème.ambre
        case .place: Thème.bleu
        case .cochés: Thème.rouge
        }
    }

    /// Ce que l'onglet montre. Les apps et la place se lisent sans analyse ; le reste l'attend.
    @ViewBuilder private var page: some View {
        if !n.mots.isEmpty { résultats }
        else if n.partie == .apps { défile { SectionDesApps() } }
        else if n.partie == .place {
            défile {
                CarteDuDisque()
                SectionDuJournal()
                SectionDeLaPlace()
            }
        }
        else if n.phase == .accueil { accueil }
        else if n.phase == .analyse { attente }
        else { revue }
    }
    /// Une page neuve par onglet : en gardant la même, on arrivait au milieu de la suivante.
    private func défile<C: View>(@ViewBuilder _ c: () -> C) -> some View {
        ScrollView { VStack(alignment: .leading, spacing: 20) { c() }.padding(.horizontal, 24).padding(.top, 14).padding(.bottom, 24) }
            .id(n.partie)
    }

    // MARK: La recherche

    private var résultats: some View {
        let l = n.trouvés, apps = SectionDesApps.trouvées(n.mots)
        return défile {
            if l.isEmpty, apps.isEmpty, !ménage.appsEnLecture {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Rien de ce nom ici").font(.system(size: 15, weight: .semibold)).foregroundStyle(Thème.texte)
                    Text("La recherche porte sur tes apps et sur ce que l'analyse a listé. Un fichier à toi de moins de 100 Mo n'y est pas.")
                        .font(.system(size: 13)).foregroundStyle(Thème.texteSecondaire).fixedSize(horizontal: false, vertical: true)
                }
                .padding(18).frame(maxWidth: .infinity, alignment: .leading).surfaceDeCarte()
            }
            if !apps.isEmpty { SectionDesApps(mots: n.mots) }
            sections(l)
            if n.phase != .revue {
                HStack(spacing: 12) {
                    Text("Pour chercher aussi dans les caches, les fichiers et le développement, il faut d'abord analyser.")
                        .font(.system(size: 12.5)).foregroundStyle(Thème.texteTertiaire).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 8)
                    Button("Analyser") { n.analyse { vigie.trace("ménage", $0) } }.buttonStyle(.neutrePetit).fixedSize().disabled(n.phase == .analyse)
                }
            } else if n.fouille { attenteDeLaFouille }
        }
        .task { await ménage.lisLesApps { vigie.trace("ménage", $0) } }
    }

    // MARK: Accueil

    private var accueil: some View {
        défile {
            CarteDuDisque(voirPourquoi: { n.partie = .place })
            HStack(spacing: 20) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Retrouver ce qui ne sert plus").font(.system(size: 18, weight: .semibold)).foregroundStyle(Thème.texte)
                    Text("Restes d'apps parties, caches, vieux projets, doublons, gros fichiers et apps que tu n'ouvres plus. Vigyl dit depuis quand chaque chose dort et si tu peux l'effacer. Tu choisis, et tout part à la corbeille.")
                        .font(.system(size: 13)).foregroundStyle(Thème.texteSecondaire).fixedSize(horizontal: false, vertical: true)
                    Label("Les dossiers de portefeuilles, de clés et de mots de passe ne sont jamais proposés.", systemImage: "key.slash")
                        .font(.system(size: 12)).foregroundStyle(Thème.texteTertiaire).padding(.top, 2)
                }
                Spacer(minLength: 8)
                Button("Analyser") { n.analyse { vigie.trace("ménage", $0) } }.buttonStyle(.plein).fixedSize().repère("menage.analyser")
            }
            .padding(18).surfaceDeCarte()
        }
    }

    // MARK: Attente

    private var attente: some View {
        VStack(spacing: 14) {
            ProgressView().controlSize(.large)
            Text(n.phase == .jet ? String(localized: "Mise à la corbeille…", comment: "Fenêtre de nettoyage") : String(localized: "Analyse. Rien n'est touché.", comment: "Fenêtre de nettoyage"))
                .font(.system(size: 14, weight: .medium)).foregroundStyle(Thème.texte)
            if n.phase == .analyse {
                // Une ligne réservée : le chemin en cours change sans faire bouger la fenêtre.
                Text(verbatim: n.étape.isEmpty ? " " : n.étape)
                    .font(.system(size: 12, design: .monospaced)).foregroundStyle(Thème.texteTertiaire)
                    .lineLimit(1).truncationMode(.middle)
                    .frame(maxWidth: 400)
                Button("Arrêter") { n.arrête() }.buttonStyle(.neutre)
            }
        }
        .padding(40)
    }

    // MARK: Revue

    private var revue: some View {
        défile {
            if n.partie == .ensemble {
                VStack(alignment: .leading, spacing: 10) {
                    CarteDuDisque(parts: AvisDeNettoyage.allCases.map { a in (a, n.éléments(a).reduce(0) { $0 + $1.octets }) },
                                  voirPourquoi: { n.partie = .place })
                    résumé
                }
                if n.filtre == nil { sommaire } else { sections(n.vus) }
                if n.fouille { attenteDeLaFouille }
                notes
            } else {
                let l = n.vus
                barreDePartie(l)
                sections(l)
                if n.partie == .développement { SystèmesDesSimulateurs() }
                if n.fouille, n.partie == .développement || n.partie == .fichiers { attenteDeLaFouille }
                else if l.isEmpty { rien }
            }
        }
    }

    /// Les lignes, par genre. Le développement montre d'abord ce qui est en trop ; le reste, le plus gros. Ce qui se
    /// jette dans le Finder ferme la page : Vigyl n'y peut rien.
    @ViewBuilder private func sections(_ l: [ÉlémentANettoyer]) -> some View {
        let d = Dictionary(grouping: l, by: \.catégorie)
        let ordre = d.keys.sorted { a, b in
            if (a == .finder) != (b == .finder) { return b == .finder }
            return n.partie == .développement ? poids(d[a] ?? []) > poids(d[b] ?? []) : poids(d[a] ?? []).1 > poids(d[b] ?? []).1
        }
        ForEach(ordre) { c in section(c, d[c] ?? []) }
    }
    /// Ce qui est en trop, puis la taille entière.
    private func poids(_ l: [ÉlémentANettoyer]) -> (UInt64, UInt64) {
        (l.filter { $0.avis == .effaçable }.reduce(0) { $0 + $1.octets }, l.reduce(0) { $0 + $1.octets })
    }

    private var rien: some View {
        Text(n.partie == .cochés ? String(localized: "Rien n'est coché.", comment: "Ménage, onglet vide") : String(localized: "Rien à montrer ici.", comment: "Ménage, onglet vide"))
            .font(.system(size: 13)).foregroundStyle(Thème.texteSecondaire)
            .padding(18).frame(maxWidth: .infinity, alignment: .leading).surfaceDeCarte()
    }

    // MARK: Le sommaire

    /// CINQ LIGNES À LA PLACE DE TROIS CENTS : ce que chaque partie pèse, ce qu'on peut y effacer, et un clic y mène.
    private var sommaire: some View {
        VStack(spacing: 0) {
            ForEach([Nettoyage.Partie.apps, .développement, .restes, .fichiers]) { p in
                if p != .apps { LiseréDeLigne(retrait: 60) }
                entrée(p)
            }
        }
        .surfaceDeCarte()
    }
    private func entrée(_ p: Nettoyage.Partie) -> some View {
        let l = n.éléments(p), apps = ménage.applications
        let octets = p == .apps ? apps.reduce(0) { $0 + ($1.octets ?? 0) } : l.reduce(0) { $0 + $1.octets }
        let sûr = l.filter { $0.avis == .effaçable }.reduce(0) { $0 + $1.octets }
        return Button { withAnimation(.snappy(duration: 0.2)) { n.partie = p } } label: {
            HStack(spacing: 12) {
                CarréTeinté(symbole: symbole(p), couleur: teinte(p), côté: 34)
                VStack(alignment: .leading, spacing: 2) {
                    Text(titre(p)).font(.system(size: 14.5, weight: .semibold)).foregroundStyle(Thème.texte)
                    Text(contenu(p)).font(.system(size: 12.5)).foregroundStyle(Thème.texteSecondaire).lineLimit(1)
                }
                Spacer(minLength: 12)
                // 1 Mo : en dessous, ce n'est pas de la place.
                if sûr >= AnalyseDeNettoyage.tailleMinimale {
                    Text(String(localized: "\(Octets.lisible(Int(clamping: sûr))) à effacer", comment: "Ménage, résumé d'une partie ; une taille"))
                        .font(.system(size: 12.5, weight: .medium).monospacedDigit()).foregroundStyle(Thème.vert)
                }
                Text(octets == 0 && (n.fouille || p == .apps && apps.isEmpty) ? "…" : Octets.lisible(Int(clamping: octets)))
                    .font(.system(size: 14, weight: .semibold).monospacedDigit()).foregroundStyle(Thème.texte).frame(minWidth: 84, alignment: .trailing)
                Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).foregroundStyle(Thème.texteTertiaire)
            }
            .padding(.horizontal, 14).padding(.vertical, 12).contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
    private func contenu(_ p: Nettoyage.Partie) -> String {
        switch p {
        case .apps:
            // 180 jours : la moitié d'une année sans un signe, assez pour ne pas accuser l'app d'une saison.
            guard !ménage.applications.isEmpty else { return String(localized: "Lecture de tes apps…", comment: "Ménage, résumé des apps") }
            let vieilles = ménage.applications.filter { (RèglesDeNettoyage.jours(depuis: $0.dernierSigne, maintenant: Date()) ?? 0) >= 180 }.count
            let toutes = String(localized: "\(ménage.applications.count) apps", comment: "Ménage, résumé des apps ; accordé au pluriel par le catalogue")
            return vieilles == 0 ? toutes : toutes + ", " + String(localized: "\(vieilles) semblent inutilisées depuis 6 mois", comment: "Ménage, résumé des apps ; accordé au pluriel par le catalogue")
        case .développement: return String(localized: "Xcode, tes appareils, les simulateurs et les outils", comment: "Ménage, résumé d'une partie")
        case .restes: return String(localized: "Ce que des apps parties ont laissé, et ce que les autres gardent pour aller vite", comment: "Ménage, résumé d'une partie")
        case .fichiers: return String(localized: "Gros fichiers, doublons, captures et installateurs", comment: "Ménage, résumé d'une partie")
        case .ensemble, .place, .cochés: return ""
        }
    }

    // MARK: La barre d'une partie

    /// Une phrase à gauche, les gestes à droite : ce qui est en trop d'un clic, tout d'un autre. « Tout cocher » n'est
    /// pas sur tes fichiers, 631 Go de films et de documents : là, chaque section a le sien.
    private func barreDePartie(_ l: [ÉlémentANettoyer]) -> some View {
        let cochables = l.filter { $0.bloqué == nil && $0.catégorie != .finder }, trop = cochables.filter { $0.avis == .effaçable }
        return HStack(spacing: 10) {
            Text(n.partie == .cochés ? String(localized: "Ce qui partira à la corbeille. Décoche ce que tu veux garder.", comment: "Ménage, onglet des lignes cochées") : contenu(n.partie))
                .font(.system(size: 12.5)).foregroundStyle(Thème.texteSecondaire).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 12)
            if n.partie == .fichiers {
                Picker("Âge", selection: Bindable(n).délai) {
                    ForEach(Nettoyage.délais, id: \.self) { d in
                        Text(d == 0 ? String(localized: "Tous, même récents", comment: "Nettoyage, âge des fichiers montrés")
                                    : String(localized: "Oubliés depuis \(d) jours", comment: "Nettoyage, âge des fichiers montrés")).tag(d)
                    }
                }
                .labelsHidden().fixedSize().controlSize(.small)
            }
            Picker("Trier", selection: Bindable(n).tri) {
                Text("Plus gros d'abord").tag(Nettoyage.Tri.taille)
                Text("Plus vieux d'abord").tag(Nettoyage.Tri.ancienneté)
            }
            .labelsHidden().fixedSize().controlSize(.small)
            if n.partie != .cochés {
                if !trop.isEmpty, !trop.allSatisfy({ n.cochés.contains($0.id) }) {
                    Button { withAnimation(.snappy) { n.coche(trop, true) } } label: {
                        Label(String(localized: "Cocher ce que tu peux effacer, \(Octets.lisible(Int(clamping: trop.reduce(0) { $0 + $1.octets })))", comment: "Ménage, bouton d'une partie ; une taille"), systemImage: "checkmark.square")
                    }
                    .buttonStyle(.neutre).fixedSize()
                }
                if n.partie != .fichiers, !cochables.isEmpty {
                    let tout = cochables.allSatisfy { n.cochés.contains($0.id) }
                    Button(tout ? String(localized: "Tout décocher", comment: "Fenêtre de nettoyage") : String(localized: "Tout cocher", comment: "Fenêtre de nettoyage")) { withAnimation(.snappy) { n.coche(cochables, !tout) } }
                        .buttonStyle(.neutre).fixedSize()
                }
            }
        }
    }

    /// Ce qui reste à lire, à sa place dans la page : la liste du dessus se trie déjà.
    private var attenteDeLaFouille: some View {
        let m = Ménage.partagé
        return HStack(spacing: 14) {
            ProgressView().controlSize(.small)
            VStack(alignment: .leading, spacing: 5) {
                Text("Vigyl lit encore tes dossiers, tes apps et tes simulateurs").font(.system(size: 13, weight: .medium)).foregroundStyle(Thème.texte)
                Text(verbatim: m.étape.isEmpty ? " " : m.étape).font(.system(size: 11, design: .monospaced)).foregroundStyle(Thème.texteTertiaire).lineLimit(1).truncationMode(.middle)
                ProgressView(value: Double(min(m.faits, m.àFaire)), total: Double(max(1, m.àFaire))).progressViewStyle(.linear).frame(maxWidth: 360)
            }
            Spacer(minLength: 0)
        }
        .padding(14).surfaceDeCarte(rayon: 12)
    }

    private var notes: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(sousTitre)
            if !n.rapport.refusés.isEmpty {
                Label(String(localized: "macOS a refusé à Vigyl la lecture de \(n.rapport.refusés.joined(separator: ", ")). Ce qui s'y trouve n'est pas listé.", comment: "Note de la feuille de désinstallation"), systemImage: "lock")
            }
            if !n.rapport.conteneursLus {
                Text("Pas regardé : les conteneurs des apps, que macOS ne montre qu'avec l'accès complet au disque.")
            }
            Text("L'avis vient de ce que Vigyl a mesuré : l'app est-elle là, un programme a-t-il un fichier ouvert dedans, y a-t-il des documents, depuis quand rien n'y est écrit. Une app qui lit sans écrire ne se voit pas, et macOS ne note l'ouverture d'un fichier que quand tu l'ouvres toi-même. Tout passe par la corbeille.")
            Text("Taille sur le disque. Un fichier dupliqué dans le Finder partage sa place avec l'original : jeter l'un ne rend pas toujours toute sa taille.")
        }
        .font(.system(size: 12)).foregroundStyle(Thème.texteTertiaire)
        .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: Le résumé

    /// QUATRE TUILES, UNE PAR AVIS : ce que la page conclut, avant la liste. Un clic ne montre que
    /// celles là, un second montre tout.
    private var résumé: some View {
        HStack(alignment: .top, spacing: 10) {
            ForEach(AvisDeNettoyage.allCases) { a in
                let l = n.éléments(a)
                let choisi = n.filtre == a
                Button { withAnimation(.snappy(duration: 0.2)) { n.filtre = choisi ? nil : a } } label: {
                    VStack(alignment: .leading, spacing: 5) {
                        Label { Text(a.titre).lineLimit(1).minimumScaleFactor(0.8) } icon: { Image(systemName: a.symbole).font(.system(size: 11, weight: .bold)).frame(width: 16, height: 14) }
                            .font(.system(size: 12.5, weight: .semibold)).foregroundStyle(a.couleur)
                        Text(Octets.lisible(Int(clamping: l.reduce(0) { $0 + $1.octets })))
                            .font(.system(size: 21, weight: .semibold).monospacedDigit()).foregroundStyle(Thème.texte)
                        Text(String(localized: "\(l.count) éléments", comment: "Nettoyage, tuile d'un avis ; accordé au pluriel par le catalogue"))
                            .font(.system(size: 12)).foregroundStyle(Thème.texteTertiaire)
                    }
                    .padding(13)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(choisi ? a.couleur.opacity(0.12) : Thème.carte, in: .rect(cornerRadius: 13, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(choisi ? a.couleur.opacity(0.6) : Thème.liseré, lineWidth: 1))
                    .contentShape(.rect(cornerRadius: 13))
                }
                .buttonStyle(.plain)
                .disabled(l.isEmpty).opacity(l.isEmpty ? 0.45 : 1)
                .help(a.explication)
                .accessibilityAddTraits(choisi ? .isSelected : [])
            }
        }
        .repère("menage.totaux")
    }

    private var sousTitre: String {
        var t = String(localized: "Comparé à \(n.rapport.programmes) programmes présents sur ce Mac, en \(VueMénage.secondes(n.rapport.durée)).", comment: "Fenêtre de nettoyage")
        if n.rapport.sensibles > 0 {
            t += " " + String(localized: "\(n.rapport.sensibles) dossiers de portefeuilles, de clés ou de mots de passe laissés de côté.", comment: "Fenêtre de nettoyage ; accordé au pluriel par le catalogue")
        }
        return t
    }

    private func section(_ c: ÉlémentANettoyer.Catégorie, _ tous: [ÉlémentANettoyer]) -> some View {
        let éléments = tous.sorted { a, b in
            if c.deDéveloppement, (a.avis == .effaçable) != (b.avis == .effaçable) { return a.avis == .effaçable }
            return n.tri == .taille ? a.octets > b.octets : (a.dernièreÉcriture ?? .distantFuture) < (b.dernièreÉcriture ?? .distantFuture)
        }
        let cochables = éléments.filter { $0.bloqué == nil }
        let nombre = cochables.filter { n.cochés.contains($0.id) }.count
        let sûrs = cochables.filter { $0.avis != .àRegarder }
        let mêlés = !sûrs.isEmpty && sûrs.count < cochables.count
        let tousCochés = !cochables.isEmpty && nombre == cochables.count
        let entière = entières.contains(c)
        // Une recherche ou les lignes cochées : toutes, rien à déplier.
        let premières = Set(éléments.prefix(n.partie == .cochés || !n.mots.isEmpty ? .max : Self.lignes).map(\.id)).union(n.dépliésParLaCase)
        let visibles = entière ? éléments : éléments.filter { premières.contains($0.id) }
        let reste = éléments.filter { !premières.contains($0.id) }
        let repliée = Binding(get: { repliées.contains(c) }, set: { if $0 { repliées.insert(c) } else { repliées.remove(c) } })
        return VStack(alignment: .leading, spacing: 8) {
            EnTêteDePartie(symbole: symbole(c), couleur: teinte(c), titre: titre(c),
                            compte: String(localized: "\(nombre) cochés sur \(éléments.count)", comment: "Fenêtre de nettoyage, compte d'une catégorie"),
                            octets: éléments.reduce(0) { $0 + $1.octets }, repliée: repliée) {
                if mêlés, !sûrs.allSatisfy({ n.cochés.contains($0.id) }) {
                    Button(String(localized: "Cocher ce qui est sûr, \(Octets.lisible(Int(clamping: sûrs.reduce(0) { $0 + $1.octets })))", comment: "Fenêtre de nettoyage ; une taille")) { n.coche(sûrs, true) }
                        .buttonStyle(.neutrePetit).fixedSize()
                }
                if !cochables.isEmpty {
                    Button(tousCochés ? String(localized: "Tout décocher", comment: "Fenêtre de nettoyage") : String(localized: "Tout cocher", comment: "Fenêtre de nettoyage")) { n.coche(cochables, !tousCochés) }
                        .buttonStyle(.neutrePetit).fixedSize()
                }
            }
            if !repliée.wrappedValue {
                // Parmi les lignes cochées, « Vigyl ne les coche jamais » se lirait de travers.
                if n.partie != .cochés, let note = note(c) {
                    Text(note).font(.system(size: 12)).foregroundStyle(Thème.texteTertiaire).fixedSize(horizontal: false, vertical: true)
                }
                LazyVStack(spacing: 0) {
                    ForEach(Array(visibles.enumerated()), id: \.element.id) { i, e in
                        if i > 0 { LiseréDeLigne() }
                        ligne(e)
                    }
                    if !reste.isEmpty {
                        LiseréDeLigne(retrait: 0)
                        BoutonDuReste(nombre: reste.count, octets: reste.reduce(0) { $0 + $1.octets },
                                      tout: Binding(get: { entières.contains(c) }, set: { if $0 { entières.insert(c) } else { entières.remove(c) } }))
                    }
                }
                .surfaceDeCarte(rayon: 12)
            }
        }
    }

    private func note(_ c: ÉlémentANettoyer.Catégorie) -> String? {
        switch c {
        case .finder: String(localized: "Ces dossiers sont à macOS : les jeter demande ton mot de passe, et Vigyl n'en demande jamais. La loupe les ouvre dans le Finder.", comment: "Nettoyage, note d'une catégorie")
        case .gros: String(localized: "Ceux de plus de 100 Mo dans tes dossiers. Ils sont à toi et ne se refont pas : Vigyl ne les coche jamais.", comment: "Nettoyage, note d'une catégorie")
        case .appareils: String(localized: "Quand tu branches un iPhone ou un iPad, Xcode copie une partie de son système pour savoir lire les plantages. Il recommence à chaque mise à jour et garde l'ancienne copie.", comment: "Nettoyage, note d'une catégorie")
        case .archives: String(localized: "Une par build exporté. En trop : celles qu'un build plus récent de la même version a remplacées. La dernière de chaque version reste à regarder.", comment: "Nettoyage, note d'une catégorie")
        case .simulateurs: String(localized: "Un simulateur garde les apps que tu y as installées et leurs données d'essai. Vigyl met son dossier à la corbeille et le retire de la liste d'Xcode.", comment: "Nettoyage, note d'une catégorie")
        case .doublons: String(localized: "Comparés du premier au dernier octet. L'autre exemplaire reste en place.", comment: "Nettoyage, note d'une catégorie")
        default: nil
        }
    }

    /// TROIS LIGNES AU PLUS : le nom et l'avis, l'âge et l'endroit, la raison. Une ligne qui porte plusieurs
    /// chemins les montre au clic, tous (D107).
    private func ligne(_ e: ÉlémentANettoyer) -> some View {
        let dépliée = dépliées.contains(e.id)
        return HStack(alignment: .top, spacing: 10) {
            if let bloqué = e.bloqué {
                Image(systemName: "lock.fill").font(.system(size: 11, weight: .semibold)).foregroundStyle(Thème.texteTertiaire)
                    .frame(width: 16, height: 16).padding(.top, 3)
                    .help(bloqué).accessibilityLabel(Text(verbatim: e.titre + ". " + bloqué))
            } else {
                Toggle(isOn: Binding(get: { n.cochés.contains(e.id) }, set: { n.coche(e, $0) })) { Text(e.titre) }
                    .toggleStyle(.checkbox).labelsHidden().padding(.top, 1)
            }
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text(e.titre).font(.system(size: 13, weight: .medium)).foregroundStyle(Thème.texte)
                        .lineLimit(1).truncationMode(.middle)
                        .explicable(.emplacementDisque(chemin: e.id))
                    PastilleDAvis(avis: e.avis)
                }
                HStack(spacing: 10) {
                    Ancienneté(date: e.dernièreÉcriture, repère: e.repère).fixedSize()
                    if e.chemins.count == 1 {
                        Text(verbatim: e.chemins[0].court).font(.system(size: 11, design: .monospaced)).foregroundStyle(Thème.texteTertiaire)
                            .lineLimit(1).truncationMode(.middle).textSelection(.enabled).help(e.chemins[0].court)
                    } else {
                        Button { withAnimation(.snappy) { if dépliée { dépliées.remove(e.id) } else { dépliées.insert(e.id) } } } label: {
                            HStack(spacing: 4) {
                                Text(String(localized: "\(e.chemins.count) emplacements", comment: "Nettoyage, bouton qui montre tous les chemins d'une ligne"))
                                Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold)).rotationEffect(.degrees(dépliée ? 180 : 0))
                            }
                            .font(.system(size: 12)).foregroundStyle(Thème.bleu).contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                    }
                }
                if dépliée {
                    ForEach(e.chemins) { c in
                        Text(verbatim: c.court).font(.system(size: 11, design: .monospaced)).foregroundStyle(Thème.texteTertiaire)
                            .lineLimit(1).truncationMode(.middle).textSelection(.enabled)
                    }
                }
                Text(e.raison).font(.system(size: 12)).foregroundStyle(Thème.texteSecondaire)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(Octets.lisible(Int(clamping: e.octets)))
                .font(.system(size: 12.5).monospacedDigit()).foregroundStyle(Thème.texteSecondaire)
                .padding(.top, 5)
            GestesDeLigne(chemin: e.id)
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
        .contentShape(.rect)
    }

    private func titre(_ c: ÉlémentANettoyer.Catégorie) -> String {
        switch c {
        case .restes: String(localized: "Restes d'apps parties", comment: "Nettoyage, catégorie")
        case .caches: String(localized: "Caches des apps", comment: "Nettoyage, catégorie")
        case .journaux: String(localized: "Journaux", comment: "Genre d'une trace d'app")
        case .compilations: String(localized: "Compilations d'Xcode", comment: "Nettoyage, catégorie")
        case .appareils: String(localized: "Fichiers système copiés de tes appareils", comment: "Nettoyage, catégorie")
        case .outils: String(localized: "Caches des outils", comment: "Nettoyage, catégorie")
        case .modèles: String(localized: "Modèles d'IA téléchargés", comment: "Nettoyage, catégorie")
        case .simulateurs: String(localized: "Simulateurs", comment: "Emplacement de la rubrique Ménage")
        case .captures: String(localized: "Captures oubliées", comment: "Nettoyage, catégorie")
        case .installateurs: String(localized: "Installateurs oubliés", comment: "Nettoyage, catégorie")
        case .whatsapp: String(localized: "Fichiers WhatsApp oubliés", comment: "Nettoyage, catégorie")
        case .sansApp: String(localized: "Dossiers sans app", comment: "Nettoyage, catégorie")
        case .archives: String(localized: "Archives d'Xcode", comment: "Nettoyage, catégorie")
        case .projets: String(localized: "Ce que tes projets refont", comment: "Nettoyage, catégorie")
        case .gros: n.délai == 0 ? String(localized: "Tes gros fichiers", comment: "Nettoyage, catégorie") : String(localized: "Gros fichiers oubliés", comment: "Nettoyage, catégorie")
        case .doublons: String(localized: "Doublons", comment: "Nettoyage, catégorie")
        case .finder: String(localized: "À jeter dans le Finder", comment: "Nettoyage, catégorie")
        }
    }
    private func symbole(_ c: ÉlémentANettoyer.Catégorie) -> String {
        switch c {
        case .restes: "app.dashed"
        case .caches: "archivebox"
        case .journaux: "doc.text"
        case .compilations: "hammer"
        case .appareils: "iphone.gen3"
        case .outils: "terminal"
        case .modèles: "brain"
        case .simulateurs: "iphone"
        case .captures: "camera.viewfinder"
        case .installateurs: "shippingbox"
        case .whatsapp: "bubble.left"
        case .sansApp: "folder.badge.questionmark"
        case .archives: "archivebox"
        case .projets: "shippingbox.and.arrow.backward"
        case .gros: "film.stack"
        case .doublons: "doc.on.doc"
        case .finder: "lock"
        }
    }
    private func teinte(_ c: ÉlémentANettoyer.Catégorie) -> Color {
        switch c {
        case .restes: Thème.orange
        case .caches: Thème.bleu
        case .journaux: Thème.sarcelle
        case .compilations, .appareils, .outils, .modèles, .simulateurs: Thème.violet
        case .captures, .installateurs: Thème.ambre
        case .whatsapp: Thème.vert
        case .sansApp: Thème.orange
        case .projets, .archives: Thème.violet
        case .gros, .doublons: Thème.ambre
        case .finder: Thème.texteSecondaire
        }
    }

    // MARK: Fin

    private var fin: some View {
        let refusés = n.refusés
        return ScrollView {
            VStack(spacing: 16) {
                Image(systemName: refusés.isEmpty ? "checkmark.circle" : "exclamationmark.circle")
                    .font(.system(size: 42, weight: .light)).foregroundStyle(refusés.isEmpty ? Thème.vert : Thème.orange)
                    .padding(.top, 40)
                Text(String(localized: "\(Octets.lisible(Int(clamping: n.octetsJetés))) à la corbeille", comment: "Fenêtre de nettoyage, résultat"))
                    .font(.system(size: 22, weight: .semibold)).foregroundStyle(Thème.texte)
                Text("La place revient quand tu vides la corbeille. D'ici là, « Remettre » dans le Finder remet chaque élément à sa place.")
                    .font(.system(size: 13)).foregroundStyle(Thème.texteSecondaire).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true).frame(maxWidth: 380)
                if !refusés.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        ÉtiquetteDeSection(titre: String(localized: "Laissés en place", comment: "Fenêtre de nettoyage"))
                        ForEach(refusés) { c in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(verbatim: c.court).font(.system(size: 11.5, design: .monospaced)).foregroundStyle(Thème.texte).lineLimit(1).truncationMode(.middle)
                                if case .refusé(let pourquoi) = n.résultats[c.chemin] {
                                    Text(pourquoi).font(.system(size: 12)).foregroundStyle(Thème.texteSecondaire).fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }
                    }
                    .padding(14).frame(maxWidth: .infinity, alignment: .leading).surfaceDeCarte()
                }
            }
            .padding(24).frame(maxWidth: .infinity)
        }
    }

    // MARK: Pied

    /// Pas de pied vide : sur les apps et la place, il n'arrive qu'avec quelque chose de coché.
    private var piedUtile: Bool {
        switch n.phase {
        case .fin: true
        case .jet: false
        case .accueil, .analyse: !ménage.appsChoisies.isEmpty
        case .revue: !ménage.appsChoisies.isEmpty || (!surLesApps && (!n.sélection.isEmpty || !n.mots.isEmpty || n.partie != .place))
        }
    }
    /// Dans l'onglet des apps, un seul bouton au pied, le leur : à côté, « Mettre à la corbeille » se lirait comme « jeter ces apps ».
    private var surLesApps: Bool { n.partie == .apps && n.mots.isEmpty }

    @ViewBuilder private var pied: some View {
        HStack(spacing: 10) {
            if n.phase != .fin {
                let choisis = n.sélection, apps = ménage.appsChoisies
                let àRevoir = choisis.filter { $0.avis == .àRegarder }
                if n.phase == .revue, n.partie != .cochés, !n.mots.isEmpty || (n.partie != .apps && n.partie != .place) { MenuDeSélection().fixedSize() }
                if !choisis.isEmpty || !apps.isEmpty {
                    Button("Tout décocher") { withAnimation(.snappy) { if !surLesApps { n.décocheTout() }; ménage.appsCochées = [] } }.buttonStyle(.neutre)
                }
                Spacer()
                // Les apps ne partent pas par le bouton rouge : leur feuille montre d'abord tout ce qu'elles ont laissé.
                if !apps.isEmpty { BoutonDésinstallerLesApps() }
                if n.phase == .revue, !surLesApps, !choisis.isEmpty || apps.isEmpty {
                Button { withAnimation(.snappy(duration: 0.2)) { n.partie = .cochés } } label: {
                    Text(String(localized: "\(choisis.count) cochés, \(Octets.lisible(Int(clamping: choisis.reduce(0) { $0 + $1.octets })))", comment: "Pied de la feuille de désinstallation"))
                        .font(.system(size: 13).monospacedDigit()).foregroundStyle(Thème.texteSecondaire).contentShape(.rect)
                }
                .buttonStyle(.plain).disabled(choisis.isEmpty).help("Voir ce qui est coché")
                // « REGARDE AVANT » SE REDEMANDE. Depuis « Tout cocher », ces lignes peuvent partir sans avoir été lues.
                // Et ce qui n'est pas sous les yeux se montre d'abord (`cachés`).
                Button("Mettre à la corbeille") {
                    if !n.cachés.isEmpty {
                        vientDArriver = true
                        withAnimation(.snappy(duration: 0.2)) { n.partie = .cochés }
                        // 0,8 s : plus que l'intervalle d'un double clic de macOS, 0,5 s au départ.
                        Task { try? await Task.sleep(for: .seconds(0.8)); vientDArriver = false }   // une annulation n'est pas un défaut
                    } else if àRevoir.isEmpty { n.jette { vigie.trace("ménage", $0) } } else { demande = true }
                }
                    .buttonStyle(BoutonPlein(couleur: Thème.rouge, texte: .white))
                    .disabled(choisis.isEmpty || vientDArriver)
                    .repère("menage.corbeille")
                    .confirmationDialog(String(localized: "Mettre \(choisis.count) éléments à la corbeille ?", comment: "Nettoyage, question ; accordé au pluriel par le catalogue"), isPresented: $demande) {
                        Button(String(localized: "Tout mettre à la corbeille", comment: "Nettoyage, réponse"), role: .destructive) { n.jette { vigie.trace("ménage", $0) } }
                        Button(String(localized: "Sans les « Regarde avant »", comment: "Nettoyage, réponse")) {
                            n.coche(àRevoir, false)
                            n.jette { vigie.trace("ménage", $0) }
                        }
                    } message: {
                        Text("\(àRevoir.count) sont marqués « Regarde avant », \(Octets.lisible(Int(clamping: àRevoir.reduce(0) { $0 + $1.octets }))) : tes fichiers, ou des données qui ne se refont pas. Tu peux les remettre tant que la corbeille n'est pas vidée.")
                    }
                }
            } else {
                Button("Ouvrir la corbeille") { NSWorkspace.shared.open(URL(fileURLWithPath: NSHomeDirectory() + "/.Trash")) }.buttonStyle(.neutre)
                Spacer()
                Button("Revenir à la liste") { n.reprend() }.buttonStyle(.plein)
            }
        }
    }
}

// MARK: - Tout sélectionner

/// « SÉLECTIONNER », au pied, donc visible à tout moment de la liste : ce que tu peux effacer, avec ce qui
/// se refait, ou tout ce que la page montre. La taille est écrite avant le clic. Un filtre d'avis ou d'âge limite
/// aussi la sélection : on ne coche jamais ce qui n'est pas affiché (D107).
struct MenuDeSélection: View {
    private var n: Nettoyage { .partagé }

    var body: some View {
        let l = n.cochables
        let sûrs = l.filter { $0.avis == .effaçable }, refaits = l.filter { $0.avis == .effaçable || $0.avis == .seRefait }
        Menu {
            if !sûrs.isEmpty { choix(String(localized: "Ce que tu peux effacer, \(taille(sûrs))", comment: "Nettoyage, menu Sélectionner ; une taille"), sûrs) }
            if refaits.count > sûrs.count { choix(String(localized: "Avec ce qui se refait tout seul, \(taille(refaits))", comment: "Nettoyage, menu Sélectionner ; une taille"), refaits) }
            if l.count > refaits.count { choix(String(localized: "Tout, avec « Regarde avant », \(taille(l))", comment: "Nettoyage, menu Sélectionner ; une taille"), l) }
            Divider()
            Button("Tout décocher") { withAnimation(.snappy) { n.décocheTout() } }.disabled(n.sélection.isEmpty)
        } label: {
            Label("Sélectionner", systemImage: "checklist")
        }
        .menuStyle(.button).buttonStyle(.neutre)
        .disabled(l.isEmpty)
    }

    /// La sélection devient exactement ce choix : passer de « tout » à « ce que tu peux effacer » décoche le reste.
    private func choix(_ titre: String, _ l: [ÉlémentANettoyer]) -> some View {
        Button(titre) {
            withAnimation(.snappy) {
                let auRésumé = n.auRésumé
                n.décocheTout()
                n.coche(l, true)
                if auRésumé { n.partie = .cochés }
            }
        }
    }
    private func taille(_ l: [ÉlémentANettoyer]) -> String { Octets.lisible(Int(clamping: l.reduce(0) { $0 + $1.octets })) }
}
