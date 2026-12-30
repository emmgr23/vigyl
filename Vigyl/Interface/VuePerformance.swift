//  VuePerformance.swift
//  Vigyl

import SwiftUI

struct VuePerformance: View {
    @Environment(Vigie.self) private var vigie
    @Environment(Assistant.self) private var assistant
    /// `.processus` ouvre l'onglet Programmes : la rubrique affichée EST l'onglet (voir PagesRéunies.swift).
    @Binding var rubrique: Rubrique
    @State private var largeur: CGFloat = 1000
    /// La photo demandée par « Ce qui pèse en ce moment ». Jamais gardée : elle disparaît avec la vue.
    @State private var aperçu: MomentMarqué?
    @State private var aperçuEnCours = false
    @State private var onglet: OngletPerformance = .ensemble

    enum OngletPerformance: Hashable { case ensemble, mémoire, programmes }

    private var choix: Binding<OngletPerformance> {
        Binding(get: { rubrique == .processus ? .programmes : onglet },
                set: { o in
                    if o == .programmes { rubrique = .processus } else { onglet = o; rubrique = .performance }
                })
    }

    private func ouvreLOngletDemandé() {
        guard vigie.ouvrirLOngletMémoire else { return }
        vigie.ouvrirLOngletMémoire = false
        onglet = .mémoire
    }


    /// 4 tuiles côte à côte à partir de 900 points, sinon 2 : sous 900, une tuile de 200 points ne
    /// tient plus son nombre et sa courbe.
    private var colonnes: Int { largeur >= 900 ? 4 : 2 }

    var body: some View {
        VStack(spacing: 0) {
            OngletsDePage(pages: [(.ensemble, String(localized: "Vue d'ensemble", comment: "Onglet de Performance")),
                                  (.mémoire, String(localized: "Mémoire", comment: "Onglet de Performance")),
                                  (.programmes, Rubrique.processus.titre)], choix: choix)
            if rubrique == .processus { VueProcessus() } else { page }
        }
        // La carte Mémoire de l'accueil mène ICI, à l'onglet Mémoire, pas à la vue d'ensemble.
        .onAppear { ouvreLOngletDemandé() }
        .onChange(of: vigie.ouvrirLOngletMémoire) { ouvreLOngletDemandé() }
        .onChange(of: GuideDeVigyl.partagé.onglet, initial: true) { _, o in
            guard o == .vue || o == .memoire else { return }
            GuideDeVigyl.partagé.onglet = nil
            choix.wrappedValue = o == .vue ? .ensemble : .mémoire
        }
    }

    private var page: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if onglet == .mémoire {
                    VueMémoire()
                } else {
                EnTêtePerformance()
                TuilesPerformance(colonnes: colonnes).repère("performance.tuiles")
                CarteDémarrage().repère("performance.demarrage")
                boutonRalentissement.repère("performance.boutons")
                if let aperçu {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("En ce moment").font(.headline)
                            Text("pour information, pas gardé").font(.caption).foregroundStyle(.tertiary)
                            Spacer()
                            Button { self.aperçu = nil } label: { Image(systemName: "xmark.circle.fill") }
                                .buttonStyle(.plain).foregroundStyle(.tertiary)
                                .help("Fermer")
                        }
                        CarteMoment(moment: aperçu, symbole: "eye", teinte: .blue,
                                    demandeÀLIA: { demandeÀLIA(aperçu) })
                    }
                }
                moments
                pied
                }
            }
            .padding(.horizontal, 24).padding(.top, 14).padding(.bottom, 24)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { largeur = $0 }
    }

    static func motPression(_ p: Int32?) -> String {
        switch p {
        case 1: String(localized: "Normale", comment: "Pression mémoire")
        case 2: String(localized: "Tendue", comment: "Pression mémoire")
        case 4: String(localized: "Critique", comment: "Pression mémoire")
        case nil: "…"
        default: String(localized: "Niveau \(Int(p ?? 0))", comment: "Pression mémoire de valeur inconnue")
        }
    }

    static func motChaleur(_ t: Int?) -> String {
        switch t {
        case 0: String(localized: "Normale", comment: "État thermique")
        case 1: String(localized: "Tiède", comment: "État thermique")
        case 2: String(localized: "Élevée", comment: "État thermique")
        case 3: String(localized: "Critique", comment: "État thermique")
        default: "…"
        }
    }

    // MARK: Le bouton

    private var boutonRalentissement: some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 10) {
            Button {
                Task { await vigie.marqueUnRalentissement() }
            } label: {
                Label(vigie.photoEnCours ? String(localized: "Photo en cours…", comment: "Bouton de la rubrique Performance") : String(localized: "Mon Mac rame maintenant", comment: "Bouton de la rubrique Performance"),
                      systemImage: "tortoise.fill")
                    .font(.body.weight(.semibold))
                    .padding(.vertical, 2)
            }
            .buttonStyle(.glassProminent)
            .tint(.orange)
            .controlSize(.large)
            .disabled(vigie.photoEnCours)
            Button {
                Task {
                    aperçuEnCours = true
                    aperçu = await vigie.photographieLInstant()
                    aperçuEnCours = false
                }
            } label: {
                Label(aperçuEnCours ? String(localized: "Lecture…", comment: "Bouton de la rubrique Performance") : String(localized: "Ce qui pèse en ce moment", comment: "Bouton de la rubrique Performance"),
                      systemImage: "eye")
                    .padding(.vertical, 2)
            }
            .buttonStyle(.glass)
            .controlSize(.large)
            .disabled(aperçuEnCours)
            Button {
                Task {
                    aperçuEnCours = true
                    aperçu = await vigie.photographieLInstant()
                    aperçuEnCours = false
                    vigie.momentÀExpliquer = nil
                    assistant.explique(.performance, vigie: vigie)
                }
            } label: {
                Label(String(localized: "Demander à l'IA", comment: "Bouton de la rubrique Performance"), systemImage: "sparkles")
                    .padding(.vertical, 2)
            }
            .buttonStyle(.glass)
            .controlSize(.large)
            .disabled(aperçuEnCours)
            }
            .fixedSize()
            VStack(alignment: .leading, spacing: 6) {
                Text("**Mon Mac rame maintenant** : seulement quand les fenêtres saccadent vraiment. Vigyl garde la photo, et c'est de ces moments qu'il apprendra à reconnaître un ralentissement pour t'avertir, une seule fois par épisode.")
                Text("**Ce qui pèse en ce moment** : pour regarder, quand tu veux. Rien n'est gardé, rien n'apprend.")
                Text("**Demander à l'IA** : l'assistant reçoit ces chiffres et t'aide à trouver ce qui fait ramer, et quoi essayer.")
            }
            .font(.callout).foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .surfaceDeCarte()
    }

    // MARK: Les moments marqués

    @ViewBuilder
    private var moments: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Les moments où ça ramait").font(.headline)
            if vigie.momentsMarqués.isEmpty {
                Text("Aucun pour l'instant. Le prochain lag, un clic sur le bouton suffit.")
                    .font(.callout).foregroundStyle(.tertiary)
            } else {
                ForEach(vigie.momentsMarqués) { m in
                    CarteMoment(moment: m, demandeÀLIA: { demandeÀLIA(m) })
                        .contextMenu {
                            Button { demandeÀLIA(m) } label: {
                                Label("Demander à l'IA", systemImage: "sparkles")
                            }
                            Button(role: .destructive) { vigie.retireLeMoment(m.id) } label: {
                                Label("Retirer ce moment", systemImage: "minus.circle")
                            }
                        }
                }
            }
        }
    }

    private func demandeÀLIA(_ m: MomentMarqué) {
        vigie.momentÀExpliquer = m
        assistant.explique(.performance, vigie: vigie)
    }

    private var pied: some View {
        Text("Relevés gardés \(SignauxPerformance.joursConservés) jours dans ~/Library/Application Support/Vigyl/Performance, environ 2 Mo par jour. Lecture : charge du processeur, pression mémoire et swap, état thermique et WindowServer par ps. Aucune notification tant que les seuils ne sont pas appris.")
            .font(.caption).foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: Une tuile

private struct TuilePerformance: View {
    struct Donnée: Identifiable {
        let id: String
        let titre: String
        let symbole: String
        let teinte: Color
        let valeur: String
        let contexte: String
        let courbe: [PointCourbe]
        /// La valeur du haut de la courbe. Nil : le maximum de l'heure, pour une grandeur sans borne.
        let plafond: Double?
        /// Couleur d'alerte, posée seulement par un niveau que macOS décide lui même.
        let alerte: Color?
    }
    let tuile: Donnée

    /// Ce que couvre la courbe, du premier au dernier relevé : « 7 min » au démarrage, « 1 h » ensuite.
    static func étendue(_ points: [PointCourbe]) -> String {
        guard let a = points.first?.date, let b = points.last?.date else { return "" }
        let minutes = Int(b.timeIntervalSince(a) / 60)
        return minutes >= 60 ? String(localized: "1 h", comment: "Étendue d'une courbe") : String(localized: "\(max(minutes, 1)) min", comment: "Étendue d'une courbe")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                PastilleSymbole(symbole: tuile.symbole, teinte: tuile.alerte ?? tuile.teinte, côté: 22)
                Text(tuile.titre).font(.subheadline.weight(.semibold))
                Spacer(minLength: 0)
                Text(Self.étendue(tuile.courbe))
                    .font(.caption2).foregroundStyle(.tertiary)
            }
            Text(tuile.valeur)
                .font(.system(size: 28, weight: .semibold, design: .rounded).monospacedDigit())
                .foregroundStyle(tuile.alerte ?? Color.primary)
                .lineLimit(1).minimumScaleFactor(0.6)
            Text(tuile.contexte)
                .font(.caption).foregroundStyle(.secondary)
                .lineLimit(1)
            CourbeUneHeure(points: tuile.courbe, plafond: tuile.plafond, couleur: tuile.alerte ?? tuile.teinte)
                // 36 points : une ligne de texte et demie, assez pour voir une tendance sans que la
                // courbe prenne le pas sur le nombre.
                .frame(height: 36)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .surfaceDeCarte()
    }
}

/// Un point de courbe, daté : la courbe se place dans le TEMPS, pas au rang du relevé.
struct PointCourbe {
    let date: Date
    let valeur: Double?
}

/// LA COURBE SE PLACE DANS LE TEMPS, ET UN TROU RESTE UN TROU.
///
/// Depuis le 28 septembre 2026 à 15 h 25, la dernière heure est relue sur le disque au lancement
/// (`Vigie.relisLesRelevésRécents`). Vigyl a pu être arrêté entre deux relevés : placés à la suite,
/// ils auraient fait une ligne continue par dessus le temps où rien n'a été mesuré. Chaque point est
/// donc posé à sa date, et un écart de plus de 30 secondes (trois relevés manqués) coupe la ligne.
private struct CourbeUneHeure: View {
    let points: [PointCourbe]
    let plafond: Double?
    let couleur: Color

    /// Le haut de l'échelle, partagé avec la trace de `VuePerformance` pour qu'elle mesure ce qui
    /// est dessiné et pas une copie du calcul.
    static func haut(plafond: Double?, valeurs: [Double]) -> Double {
        max(plafond ?? (valeurs.max() ?? 1), 0.0001)
    }

    /// La part de la hauteur, bornée entre 0 et 1.
    static func rapport(_ v: Double, _ haut: Double) -> Double {
        min(max(v / haut, 0), 1)
    }
    /// 30 s : trois relevés de 10 s manqués. En dessous, c'est la gigue normale d'une boucle.
    static let trou: TimeInterval = 30

    var body: some View {
        Canvas { ctx, taille in
            let valeurs = points.compactMap(\.valeur)
            guard valeurs.count >= 2, let début = points.first?.date, let fin = points.last?.date,
                  fin > début else { return }
            let haut = Self.haut(plafond: plafond, valeurs: valeurs)
            let durée = fin.timeIntervalSince(début)
            // 1,5 point de marge en haut et en bas : un trait de 1,5 point posé au bord exact
            // du cadre est coupé en deux, et une valeur au maximum ou à zéro disparaissait.
            let marge: CGFloat = 1.5
            func x(_ d: Date) -> CGFloat { taille.width * CGFloat(d.timeIntervalSince(début) / durée) }
            func y(_ v: Double) -> CGFloat { marge + (taille.height - 2 * marge) * (1 - CGFloat(Self.rapport(v, haut))) }
            // Des morceaux continus, coupés à chaque trou.
            var morceaux: [[(CGFloat, CGFloat)]] = [[]]
            var précédente: Date?
            for p in points {
                guard let v = p.valeur else { morceaux.append([]); précédente = nil; continue }
                if let précédente, p.date.timeIntervalSince(précédente) > Self.trou { morceaux.append([]) }
                morceaux[morceaux.count - 1].append((x(p.date), y(v)))
                précédente = p.date
            }
            for m in morceaux where !m.isEmpty {
                var ligne = Path()
                var aire = Path()
                ligne.move(to: CGPoint(x: m[0].0, y: m[0].1))
                aire.move(to: CGPoint(x: m[0].0, y: taille.height))
                for (px, py) in m {
                    ligne.addLine(to: CGPoint(x: px, y: py))
                    aire.addLine(to: CGPoint(x: px, y: py))
                }
                aire.addLine(to: CGPoint(x: m[m.count - 1].0, y: taille.height))
                aire.closeSubpath()
                ctx.fill(aire, with: .color(couleur.opacity(0.14)))
                ctx.stroke(ligne, with: .color(couleur.opacity(0.9)), lineWidth: 1.5)
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: Un moment marqué

private struct CarteMoment: View {
    let moment: MomentMarqué
    /// La tortue pour un ralentissement marqué, l'oeil pour une photo de curiosité.
    var symbole = "tortoise.fill"
    var teinte: Color = .orange
    var demandeÀLIA: (() -> Void)? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Image(systemName: symbole).foregroundStyle(teinte)
                Text(moment.date.formatted(date: .abbreviated, time: .shortened)).font(.subheadline.weight(.semibold))
                Spacer()
                if let r = moment.relevé {
                    Text(résumé(r)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                }
                if let demandeÀLIA {
                    Button(action: demandeÀLIA) {
                        Label("Demander à l'IA", systemImage: "sparkles")
                    }
                    .buttonStyle(.neutrePetit)
                    .help("L'assistant reçoit les chiffres de ce moment, processeur et mémoire, et t'aide à trouver ce qui faisait ramer.")
                }
            }
            HStack(alignment: .top, spacing: 24) {
                // « MOYENNE RÉCENTE » : ce % vient de ps, amorti par le système, alors que le chiffre de
                // WindowServer en haut de la carte est mesuré sur les 10 dernières secondes. Capture
                // du 28 septembre 2026 : 39 % dans la colonne, 34 % en haut, sans rien pour dire pourquoi.
                colonne(String(localized: "Processeur, moyenne récente", comment: "Colonne d'une photo de la rubrique Performance"),
                        moment.parProcesseur.prefix(5).map { ($0.nom, "\(Int($0.cpu.rounded())) %") })
                colonne(String(localized: "Mémoire", comment: "Tuile Performance"),
                        moment.parMémoire.prefix(5).map { ($0.nom, Octets.mémoire($0.mémoire)) })
            }
            if !moment.rapports.isEmpty {
                Text(String(localized: "macOS a écrit \(moment.rapports.count) rapports dans les 10 minutes avant : \(moment.rapports.prefix(3).joined(separator: ", "))", comment: "Carte d'un moment marqué"))
                    .font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .surfaceDeCarte()
        .textSelection(.enabled)
    }

    private func résumé(_ r: RelevéPerformance) -> String {
        let ws = r.windowServerCPU.map { "\(Int($0.rounded())) %" } ?? "?"
        let cpu = r.cpuOccupé.map { "\(Int($0.rounded())) %" } ?? "?"
        return String(localized: "sur 10 s : WindowServer \(ws) · processeur \(cpu) · mémoire \(VuePerformance.motPression(r.pression).lowercased())", comment: "Résumé d'un moment marqué")
    }

    private func colonne(_ titre: String, _ lignes: [(String, String)]) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(titre).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            ForEach(Array(lignes.enumerated()), id: \.offset) { _, l in
                HStack {
                    Text(l.0).font(.callout).lineLimit(1)
                    Spacer(minLength: 12)
                    Text(l.1).font(.callout.monospacedDigit()).foregroundStyle(.secondary)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}


// MARK: L'en tête, seule avec les tuiles à lire les relevés

private struct EnTêtePerformance: View {
    @Environment(Vigie.self) private var vigie
    private var dernier: RelevéPerformance? { vigie.relevésPerformance.last }


    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(phrase)
                .font(.system(.title2, design: .rounded).weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
            Text(dernier.map { String(localized: "Dernier relevé à \($0.date.formatted(date: .omitted, time: .standard)), toutes les 10 secondes, sans aucun privilège.", comment: "Sous titre de la rubrique Performance") }
                 ?? String(localized: "Premier relevé dans quelques secondes.", comment: "Sous titre de la rubrique Performance"))
                .font(.callout).foregroundStyle(.secondary)
        }
    }

    /// La phrase ne dit que ce que macOS qualifie lui même. Sans seuil appris, Vigyl ne décrète pas
    /// « fluide » : il dit ce qu'il voit et qu'il apprend.
    private var phrase: String {
        guard let r = dernier else { return String(localized: "Vigyl commence à écouter ton Mac.", comment: "Phrase de la rubrique Performance") }
        if r.pression == 4 { return String(localized: "La mémoire est sous pression critique.", comment: "Phrase de la rubrique Performance") }
        if r.thermique >= 2 { return String(localized: "Ton Mac chauffe et ralentit pour refroidir.", comment: "Phrase de la rubrique Performance") }
        if r.pression == 2 { return String(localized: "La mémoire commence à manquer.", comment: "Phrase de la rubrique Performance") }
        if r.thermique == 1 { return String(localized: "Pas de manque de mémoire. macOS dit ton Mac tiède, un cran sous le niveau où il ralentit pour refroidir.", comment: "Phrase de la rubrique Performance") }
        return String(localized: "macOS ne signale ni manque de mémoire ni chaleur.", comment: "Phrase de la rubrique Performance")
    }

}

// MARK: Les tuiles

private struct TuilesPerformance: View {
    @Environment(Vigie.self) private var vigie
    let colonnes: Int
    private var dernier: RelevéPerformance? { vigie.relevésPerformance.last }

    var body: some View {
        GrilleSansTrou(éléments: tuiles, colonnes: colonnes, espacementHorizontal: 12, espacementVertical: 12) { t in
            TuilePerformance(tuile: t)
        }
        .onAppear { journaliseLesÉchelles() }
    }

    private func journaliseLesÉchelles() {
        let lignes = tuiles.map { t -> String in
            let valeurs = t.courbe.compactMap(\.valeur)
            guard let v = valeurs.last else { return String(localized: "\(t.titre) sans valeur", comment: "Texte de Vigyl : trace, constat ou notification") }
            let haut = CourbeUneHeure.haut(plafond: t.plafond, valeurs: valeurs)
            let part = Int((CourbeUneHeure.rapport(v, haut) * 100).rounded())
            let lisible = v != 0 && abs(v) < 0.01 ? String(describing: v)
                : v.formatted(.number.precision(.fractionLength(0...2)).locale(Langue.locale))
            return String(localized: "\(t.titre) \(lisible) sur \(haut.formatted(.number.precision(.fractionLength(0...2)).locale(Langue.locale))), \(part) % de la hauteur, \(valeurs.count) points", comment: "Texte de Vigyl : trace, constat ou notification")
        }
        vigie.trace("performance", String(localized: "courbes à l'ouverture : ", comment: "Texte de Vigyl : trace, constat ou notification") + lignes.joined(separator: " ; "))
    }


    private var tuiles: [TuilePerformance.Donnée] {
        // Le temps de ce calcul est compté, avec le nombre d'appels : la ligne de coût dira si les
        // pauses « Performance drawing » viennent de ce code ou du dessin de SwiftUI qui le suit.
        let début = ContinuousClock.now
        defer { vigie.compteTuilesPerformance(µs: Int(début.duration(to: .now) / .microseconds(1))) }
        SurveillantPrincipal.partagé.marque(String(localized: "dessin Performance", comment: "Étiquette d\'une pause de l\'acteur principal"))
        let r = dernier
        let histoire = vigie.relevésPerformance
        let cœurs = SignauxPerformance.cœurs
        return [
            .init(id: "windowserver",
                  // Le mot que tout le monde comprend ; le nom de macOS est dessous (audit du 29 décembre 2026).
                  titre: String(localized: "Affichage", comment: "Tuile Performance"),
                  symbole: "macwindow.on.rectangle", teinte: .indigo,
                  valeur: r?.windowServerCPU.map { "\(Int($0.rounded())) %" } ?? "…",
                  contexte: String(localized: "WindowServer, qui dessine les fenêtres", comment: "Tuile Performance")
                    + (r?.windowServerMémoire.map { " · " + Octets.mémoire($0) } ?? ""),
                  courbe: histoire.map { .init(date: $0.date, valeur: $0.windowServerCPU) }, plafond: 100,
                  alerte: nil),
            .init(id: "processeur",
                  titre: String(localized: "Processeur", comment: "Tuile Performance"),
                  symbole: "cpu", teinte: .blue,
                  valeur: r?.cpuOccupé.map { "\(Int($0.rounded())) %" } ?? "…",
                  contexte: r?.charge.map { String(localized: "charge \($0.formatted(.number.precision(.fractionLength(1)).locale(Langue.locale))) pour \(cœurs) cœurs", comment: "Tuile Performance") } ?? "",
                  courbe: histoire.map { .init(date: $0.date, valeur: $0.cpuOccupé) }, plafond: 100,
                  alerte: nil),
            .init(id: "mémoire",
                  titre: String(localized: "Mémoire", comment: "Tuile Performance"),
                  symbole: "memorychip", teinte: .purple,
                  valeur: VuePerformance.motPression(r?.pression),
                  contexte: [r?.compressé.map { String(localized: "\(Octets.mémoire(Int(clamping: $0))) compressés", comment: "Tuile Performance") },
                             r?.swapUtilisé.map { String(localized: "swap \(Octets.mémoire(Int(clamping: $0)))", comment: "Tuile Performance") }]
                    .compactMap { $0 }.joined(separator: " · "),
                  courbe: histoire.map { r in .init(date: r.date, valeur: r.compressé.map { Double($0) }) },
                  plafond: SignauxPerformance.mémoireTotale > 0 ? Double(SignauxPerformance.mémoireTotale) : nil,
                  alerte: r?.pression == 4 ? .red : (r?.pression == 2 ? .orange : nil)),
            .init(id: "chaleur",
                  titre: String(localized: "Chaleur", comment: "Tuile Performance"),
                  symbole: "thermometer.medium", teinte: .teal,
                  valeur: VuePerformance.motChaleur(r?.thermique),
                  contexte: String(localized: "état donné par macOS", comment: "Tuile Performance"),
                  courbe: histoire.map { .init(date: $0.date, valeur: Double($0.thermique)) }, plafond: 3,
                  alerte: (r?.thermique ?? 0) >= 3 ? .red : ((r?.thermique ?? 0) == 2 ? .orange : nil)),
        ]
    }

}

// MARK: Avant et après le démarrage

private struct CarteDémarrage: View {
    @Environment(Vigie.self) private var vigie

    var body: some View {
        // Sans aucune des deux périodes d'avant, la carte n'était qu'un tableau de points de suspension (premier lancement).
        if let p = vigie.périodesDuDémarrage, p.avant != nil || p.aprèsDémarrage != nil {
            let heure = RésuméDePériode.de(vigie.relevésPerformance)
            let allumé = Date().timeIntervalSince(p.démarrage)
            let jeune = allumé < SignauxPerformance.fenêtreAprèsDémarrage
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    PastilleSymbole(symbole: "power", teinte: .green, côté: 22)
                    Text("Depuis le démarrage").font(.subheadline.weight(.semibold))
                    Spacer(minLength: 8)
                    Text(String(localized: "démarré le \(p.démarrage.formatted(date: .abbreviated, time: .shortened)), il y a \(Self.durée(allumé))", comment: "Carte Depuis le démarrage"))
                        .font(.caption).foregroundStyle(.secondary)
                }
                Grid(alignment: .leading, horizontalSpacing: 28, verticalSpacing: 7) {
                    GridRow {
                        Text("")
                        Text("24 h avant").gridColumnAlignment(.trailing)
                        Text(jeune ? String(localized: "Depuis", comment: "Colonne de la carte Depuis le démarrage") : String(localized: "2 h après", comment: "Colonne de la carte Depuis le démarrage"))
                            .gridColumnAlignment(.trailing)
                        Text("Dernière heure").gridColumnAlignment(.trailing)
                    }
                    .font(.caption.weight(.medium)).foregroundStyle(.secondary)
                    ligne(String(localized: "Mesuré pendant", comment: "Ligne de la carte Depuis le démarrage"), p, heure) { Self.couverture($0.relevés) }
                    ligne(String(localized: "WindowServer, médiane", comment: "Ligne de la carte Depuis le démarrage"), p, heure) { $0.windowServer.map(Self.pourcent) }
                    ligne(String(localized: "WindowServer, 9 relevés sur 10 sous", comment: "Ligne de la carte Depuis le démarrage"), p, heure) { $0.windowServer90.map(Self.pourcent) }
                    ligne(String(localized: "Mémoire de WindowServer", comment: "Ligne de la carte Depuis le démarrage"), p, heure) { $0.windowServerMémoire.map { Octets.mémoire($0) } }
                    ligne(String(localized: "Processeur, médiane", comment: "Ligne de la carte Depuis le démarrage"), p, heure) { $0.processeur.map(Self.pourcent) }
                    ligne(String(localized: "Mémoire compressée", comment: "Ligne de la carte Depuis le démarrage"), p, heure) { $0.compressé.map { Octets.mémoire(Int(clamping: $0)) } }
                    ligne(String(localized: "Swap", comment: "Ligne de la carte Depuis le démarrage"), p, heure) { $0.swap.map { Octets.mémoire(Int(clamping: $0)) } }
                }
                .font(.callout.monospacedDigit())
                Text("Des médianes : la moitié des relevés est au-dessus, l'autre en dessous. Si la dernière heure ressemble plus aux 24 h avant le démarrage qu'aux 2 h après, le Mac dérive depuis qu'il est allumé.")
                    .font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .surfaceDeCarte()
        }
    }

    private func ligne(_ titre: String, _ p: PériodesDuDémarrage, _ heure: RésuméDePériode?,
                       _ valeur: (RésuméDePériode) -> String?) -> some View {
        GridRow {
            Text(titre).foregroundStyle(.secondary)
            cellule(p.avant.flatMap(valeur))
            cellule(p.aprèsDémarrage.flatMap(valeur))
            cellule(heure.flatMap(valeur))
        }
    }

    /// « … » quand la période n'a pas ses 30 relevés : un vide, pas un zéro (D5).
    private func cellule(_ texte: String?) -> some View {
        Text(texte ?? "…")
            .foregroundStyle(texte == nil ? .tertiary : .primary)
            .help(texte == nil ? String(localized: "Moins de 30 relevés sur cette période", comment: "Aide d'une case vide de la carte Depuis le démarrage") : "")
    }

    /// La durée qu'une période couvre vraiment : un relevé toutes les 10 s.
    nonisolated static func couverture(_ relevés: Int) -> String {
        let minutes = relevés * Int(SignauxPerformance.cadence.components.seconds) / 60
        return minutes < 60 ? String(localized: "\(minutes) min", comment: "Durée mesurée d'une période")
                            : String(localized: "\(minutes / 60) h \(String(format: "%02d", minutes % 60))", comment: "Durée mesurée d'une période")
    }

    nonisolated static func pourcent(_ v: Double) -> String { "\(Int(v.rounded())) %" }

    /// En heures sous 48 h, en jours au delà : « il y a 11 h », « il y a 3 j ».
    static func durée(_ secondes: TimeInterval) -> String {
        let heures = Int(secondes / 3600)
        if heures < 1 { return String(localized: "\(max(1, Int(secondes / 60))) min", comment: "Durée depuis le démarrage") }
        if heures < 48 { return String(localized: "\(heures) h", comment: "Durée depuis le démarrage") }
        return String(localized: "\(heures / 24) j", comment: "Durée depuis le démarrage")
    }
}
