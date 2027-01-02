//  VueWidgets.swift
//  Vigyl
//
//  Le même dessin sert trois fois : l'étiquette (`ÉtiquetteDeWidget`) dans la barre virtuelle,
//  dans la vraie barre (rendue en image modèle) et sur la case ; le panneau (`DétailDeWidget`)
//  au clic dans la vraie barre et ici, sous la barre virtuelle, pour le widget choisi.

import AppKit
import SwiftUI

struct ÉclairDeCharge: ViewModifier {
    let visible: Bool, couleur: AnyShapeStyle
    /// Au milieu d'une icône large et pleine (boîtier, clavier, manette) ; en bas à droite des autres, qu'il cacherait en entier.
    let auMilieu: Bool
    /// 8,5 points au milieu : la hauteur du boîtier, dont on garde la forme. 7,5 dans le coin. 1,1 point de liseré.
    private var taille: CGFloat { auMilieu ? 8.5 : 7.5 }
    private let liseré: CGFloat = 1.1
    private var calé: Alignment { auMilieu ? .center : .bottomTrailing }
    private var écart: CGSize { auMilieu ? .zero : CGSize(width: 2.5, height: 0.5) }

    func body(content: Content) -> some View {
        if visible {
            content
                .overlay(alignment: calé) {
                    ZStack { ForEach(0..<12, id: \.self) { i in éclair.offset(x: liseré * cos(Double(i) * .pi / 6), y: liseré * sin(Double(i) * .pi / 6)) } }
                        .foregroundStyle(.black).blendMode(.destinationOut)
                }
                .compositingGroup()
                .overlay(alignment: calé) { éclair.foregroundStyle(couleur) }
        } else { content }
    }
    private var éclair: some View { Image(systemName: "bolt.fill").font(.system(size: taille, weight: .bold)).offset(écart) }
}

// MARK: - L'étiquette d'un widget, telle que dans la barre

struct ÉtiquetteDeWidget: View {
    let widget: WidgetDeBarre
    let widgets: Widgets
    let vigie: Vigie

    var body: some View {
        contenu
            .foregroundStyle(.primary)
            .fixedSize()
            .frame(height: 22)
            // Aucune marge : l'espacement se règle sur l'élément de la barre ou entre les widgets.
    }

    private var c0: Color? { widgets.couleur(widget, 0).couleur }
    private var c1: Color? { (widgets.niveau(widget) ?? widgets.couleur(widget, 1)).couleur }
    private var sans: Bool { widgets.sansÉtiquette(widget) }

    @ViewBuilder private var contenu: some View {
        switch widgets.forme(widget) {
        case .chiffre: chiffre
        case .courbe:
            if !widget.aUneIcône || widgets.enTexte(widget) {
                VStack(spacing: 0) {
                    if !sans { Text(verbatim: widget.sigle).font(.system(size: 8, weight: .bold)).foregroundStyle(Self.teinte(c0)) }
                    courbe(hauteur: sans ? 15 : 11)
                }
            } else {
                HStack(spacing: 4) {
                    if !sans { Image(systemName: widget.symbole).font(.system(size: 12, weight: .semibold)).foregroundStyle(Self.teinte(c0)) }
                    courbe(hauteur: 15)
                }
            }
        case .lesDeux: HStack(spacing: 4) { chiffre; courbe(hauteur: 15) }
        }
    }

    /// 26 points de large : à peu près « 88% », pour que la barre ne s'allonge pas trop.
    private func courbe(hauteur: CGFloat) -> some View {
        let (v, plafond) = widgets.petiteCourbe(widget)
        return PetiteCourbe(valeurs: v, plafond: plafond, couleur: c1 ?? .primary).padding(1).frame(width: 26, height: hauteur)
            .background(Color.primary.opacity(0.13), in: .rect(cornerRadius: 3, style: .continuous))
    }

    @ViewBuilder private var chiffre: some View {
        switch widget {
        case .processeur: Self.étiquetteEtValeur(sans ? nil : "CPU", widgets.processeur.map(Self.pc) ?? "…", c0, c1)
        case .gpu: Self.étiquetteEtValeur(sans ? nil : "GPU", widgets.gpu.map(Self.pc) ?? "…", c0, c1)
        case .mémoire: Self.étiquetteEtValeur(sans ? nil : "MEM", Self.partMémoire(widgets).map { "\($0)%" } ?? "…", c0, c1)
        case .disque:
            let utilisé = zip2(widgets.disqueTotal, widgets.disqueLibre).map { Octets.lisible(Int(clamping: $0 - $1)) } ?? "…"
            let libre = widgets.disqueLibre.map { Octets.lisible(Int(clamping: $0)) } ?? "…"
            // Le gabarit du disque est sa propre valeur, chiffres changés en 8 : la place bouge
            // lentement, la largeur ne change qu'avec le nombre de chiffres ou l'unité.
            Self.deuxLignes("U " + utilisé, "F " + libre,
                            gabarit: Self.enHuit("U " + (utilisé.count >= libre.count ? utilisé : libre)), c0, c1)
        case .réseau:
            // « 88,8 MB/s » : au delà de 100 Mo/s seulement, la place s'élargit. « 888 KB/s », avant, tassait « 12,3 MB/s ».
            Self.deuxLignes("↑ " + (widgets.envoi.map { Octets.débit($0) + "/s" } ?? "…"),
                            "↓ " + (widgets.réception.map { Octets.débit($0) + "/s" } ?? "…"),
                            gabarit: "↑ 88,8 MB/s", c0, c1)
        // Sans capteur lisible, l'état donné par macOS, comme avant.
        case .chaleur: étiqueté(sans ? nil : "thermometer.medium", widgets.degrés.map(Self.degrés) ?? (widgets.capteursLus ? Self.motChaleur(widgets.chaleur, court: true) : "…"), gabarit: Self.enFahrenheit ? "188°" : "88°")
        case .ventilateurs: étiqueté(sans ? nil : "fan", widgets.capteurs.ventilateurs.map(\.tours).max().map { Nombre.lisible(Int($0.rounded())) } ?? "…", gabarit: "8 888")
        case .énergie: étiqueté(sans ? nil : "bolt", widgets.capteurs.watts.map { "\(Int($0.rounded())) W" } ?? "…", gabarit: "88 W")
        case .micro: étiqueté(sans ? nil : widgets.capteurs.micro.isEmpty ? "mic.slash" : "mic.fill", !widgets.microLu ? "…" : Self.motMicro(!widgets.capteurs.micro.isEmpty),
                                       gabarit: Self.motMicro(true).count > Self.motMicro(false).count ? Self.motMicro(true) : Self.motMicro(false))
        case .batterie:
            étiqueté(sans ? nil : widgets.batterie?.enCharge == true ? "battery.100percent.bolt" : "battery.75percent",
                     widgets.batterie.map { "\($0.pourCent)%" } ?? "…", gabarit: "100%", éclair: widgets.enTexte(.batterie) && widgets.batterie?.enCharge == true)
        case .accessoires:
            // Pâle quand il n'est pas là : c'est son dernier pourcentage, pas celui de maintenant.
            let a = Accessoires.partagé, p = a.principal
            // L'éclair par dessus l'icône pendant la charge ; sans icône, l'éclair seul.
            let charge = p.map { $0.enCharge && a.estLà($0) } ?? false
            étiqueté(sans ? (charge ? "bolt.fill" : nil) : p?.symbole ?? "computermouse", p.map { "\($0.pourCent)%" } ?? "…", gabarit: "100%", sigle: p?.sigle ?? "", éclair: charge)
                .opacity(p.map(a.estLà) ?? true ? 1 : 0.55)
        case .uptime: étiqueté(sans ? nil : "power", Self.durée(depuis: SignauxPerformance.démarrage()), gabarit: "88 h 88 min")
        case .coupés: étiqueté(sans ? nil : "hand.raised.fill", vigie.réseauMesuré ? Nombre.lisible(vigie.coupésAujourdhui) : "…", gabarit: "88 888")
        case .premièresParoles: étiqueté(sans ? nil : "quote.bubble", vigie.réseauMesuré ? "\(vigie.nombreDePremièresParolesAujourdhui)" : "…", gabarit: "888")
        case .portefeuilles:
            let c = vigie.coffre
            let gardées = c?.apps.filter { $0.gardéeDepuis != nil }.count ?? 0
            let àVérifier = (c?.navigateurs.flatMap(\.extensions) ?? []).filter { $0.verdict != .officielle && $0.verdict != .reconnue }.count
            étiqueté(sans ? nil : "bitcoinsign.circle", c == nil ? "…" : àVérifier > 0 ? "\(gardées) · \(àVérifier)" : "\(gardées)", gabarit: "88 · 88")
        }
    }

    @ViewBuilder private func étiqueté(_ s: String?, _ t: String, gabarit: String, sigle: String? = nil, éclair: Bool = false) -> some View {
        if widgets.enTexte(widget) {
            Self.étiquetteEtValeur(sans ? nil : sigle ?? widget.sigle, t, gabarit: gabarit, c0, c1, éclair: éclair)
        } else {
            Self.icôneEtTexte(s, t, gabarit: gabarit, c0, c1, éclair: éclair && !sans)
        }
    }

    // Les trois formes d'iStat Menus, aux mêmes tailles : 8 et 12,5 points pour l'étiquette et la
    // valeur, 9,5 points sur deux lignes.
    static func étiquetteEtValeur(_ é: String?, _ v: String, gabarit: String = "100%", _ c0: Color?, _ c1: Color?, éclair: Bool = false) -> some View {
        VStack(alignment: .center, spacing: -2) {
            if é != nil || éclair {
                HStack(spacing: 1.5) {
                    if let é { Text(verbatim: é) }
                    if éclair { Image(systemName: "bolt.fill").font(.system(size: 7, weight: .bold)) }
                }
                .font(.system(size: 8, weight: .bold)).foregroundStyle(teinte(c0))
            }
            stable(v, gabarit: gabarit, calé: .center).font(.system(size: 12.5, weight: .semibold).monospacedDigit()).foregroundStyle(teinte(c1))
        }
    }
    static func deuxLignes(_ a: String, _ b: String, gabarit: String, _ c0: Color?, _ c1: Color?) -> some View {
        VStack(alignment: .leading, spacing: -1) {
            stable(a, gabarit: gabarit).foregroundStyle(teinte(c0))
            stable(b, gabarit: gabarit).foregroundStyle(teinte(c1))
        }
        .font(.system(size: 9.5, weight: .semibold).monospacedDigit())
    }
    static func icôneEtTexte(_ s: String?, _ t: String, gabarit: String?, _ c0: Color?, _ c1: Color?, éclair: Bool = false) -> some View {
        HStack(spacing: 4) {
            if let s { Image(systemName: s).font(.system(size: 12, weight: .semibold)).foregroundStyle(teinte(c0)).modifier(ÉclairDeCharge(visible: éclair, couleur: teinte(c0), auMilieu: ["case", "keyboard", "gamecontroller"].contains(where: s.contains))) }
            stable(t, gabarit: gabarit ?? t).font(.system(size: 12.5, weight: .semibold).monospacedDigit()).foregroundStyle(teinte(c1))
        }
    }

    /// Les chiffres changés en 8, le plus large des chiffres : « 1,64 TB » donne « 8,88 TB ».
    static func enHuit(_ t: String) -> String {
        String(t.map { $0.isNumber ? "8" : $0 })
    }

    /// Le texte, calé (à gauche par défaut) dans la largeur de son gabarit. JAMAIS RÉDUIT : plus long que le gabarit, ce qui
    /// est rare (« 123,4 MB/s », « 102° »), il élargit sa place.
    static func stable(_ texte: String, gabarit: String, calé: Alignment = .leading) -> some View {
        ZStack(alignment: calé) {
            Text(verbatim: gabarit).hidden()
            Text(verbatim: texte)
        }
        .lineLimit(1).fixedSize()
    }

    /// La couleur choisie, sinon celle de la barre (le texte principal de la vue qui la porte).
    static func teinte(_ c: Color?) -> AnyShapeStyle {
        c.map { AnyShapeStyle($0) } ?? AnyShapeStyle(.primary)
    }

    nonisolated static func pc(_ v: Double) -> String { "\(Int(v.rounded()))%" }

    static func partMémoire(_ w: Widgets) -> Int? {
        guard let u = w.mémoireUtilisée, SignauxPerformance.mémoireTotale > 0 else { return nil }
        return Int((Double(u) / Double(SignauxPerformance.mémoireTotale) * 100).rounded())
    }

    static func motChaleur(_ é: ProcessInfo.ThermalState, court: Bool = false) -> String {
        switch é {
        case .nominal: court ? String(localized: "OK", comment: "Widget Chaleur, état thermique normal, mot court") : VuePerformance.motChaleur(0)
        case .fair: VuePerformance.motChaleur(1)
        case .serious: VuePerformance.motChaleur(2)
        case .critical: VuePerformance.motChaleur(3)
        @unknown default: "…"
        }
    }

    /// En degrés du pays réglé sur le Mac : Celsius, ou Fahrenheit aux États Unis.
    nonisolated static func degrés(_ c: Double) -> String {
        "\(Int((enFahrenheit ? c * 9 / 5 + 32 : c).rounded()))°"
    }
    /// Le choix fait dans Réglages Système (Langue et région, Température) ; sinon, l'usage du pays.
    nonisolated static var enFahrenheit: Bool {
        UserDefaults.standard.string(forKey: "AppleTemperatureUnit").map { $0 == "Fahrenheit" } ?? (Locale.current.measurementSystem == .us)
    }
    static func motMicro(_ ouvert: Bool) -> String {
        ouvert ? String(localized: "ouvert", comment: "Widget Micro, mot court") : String(localized: "au repos", comment: "Widget Micro, mot court")
    }

    static func durée(depuis d: Date?) -> String {
        guard let d else { return "…" }
        let s = Int(Date().timeIntervalSince(d))
        let j = s / 86_400, h = (s % 86_400) / 3_600, m = (s % 3_600) / 60
        if j > 0 { return String(localized: "\(j) j \(h) h", comment: "Durée courte : jours et heures") }
        if h > 0 { return String(localized: "\(h) h \(m) min", comment: "Durée courte : heures et minutes") }
        return String(localized: "\(m) min", comment: "Durée courte : minutes")
    }
}

private func zip2<A, B>(_ a: A?, _ b: B?) -> (A, B)? {
    guard let a, let b else { return nil }
    return (a, b)
}

// MARK: - Le panneau d'un widget

struct DétailDeWidget: View {
    let widget: WidgetDeBarre
    @Environment(Widgets.self) private var widgets
    @Environment(Vigie.self) private var vigie

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 9) {
                CarréTeinté(symbole: widget.symbole, couleur: Thème.bleu, côté: 26)
                Text(widget.titre).font(.system(size: 14, weight: .semibold)).foregroundStyle(Thème.texte)
                Spacer()
                Button {
                    vigie.rubriqueDemandée = widget.rubrique
                    NotificationCenter.default.post(name: .vigylOuvreLAccueil, object: nil)
                } label: { Image(systemName: "arrow.up.forward.app").font(.system(size: 14)) }
                .buttonStyle(.plain).foregroundStyle(Thème.texteTertiaire)
                .help("Ouvrir dans Vigyl")
            }
            contenu
        }
        .padding(16)
        .frame(width: 380)
    }

    @ViewBuilder private var contenu: some View {
        switch widget {
        case .réseau: DétailRéseau()
        case .disque: DétailDisque()
        case .mémoire: DétailMémoire()
        case .processeur: DétailProcesseur()
        case .accessoires: DétailAccessoires()
        case .gpu:
            GrandChiffre(valeur: widgets.gpu.map(ÉtiquetteDeWidget.pc) ?? "…", légende: String(localized: "Processeur graphique occupé", comment: "Widget GPU"), couleur: Thème.violet)
            PetiteCourbe(valeurs: widgets.courbeGPU, couleur: Thème.violet).frame(height: 40)
            Note(texte: String(localized: "Les \(Widgets.historique) dernières lectures, une toutes les \(widgets.cadence) s.", comment: "Widget de la barre de menus"))
            DétailGPUParApp()
        case .chaleur:
            let k = widgets.capteurs
            if k.processeur == nil, k.gpu == nil {
                GrandChiffre(valeur: ÉtiquetteDeWidget.motChaleur(widgets.chaleur), légende: String(localized: "État thermique donné par macOS", comment: "Widget Chaleur"), couleur: widgets.chaleur.rawValue >= 2 ? Thème.orange : Thème.vert)
                Note(texte: String(localized: "Ce Mac ne donne pas ses degrés à Vigyl.", comment: "Widget Température"))
            } else {
                HStack {
                    GrandChiffre(valeur: k.processeur.map(ÉtiquetteDeWidget.degrés) ?? "…", légende: String(localized: "Processeur", comment: "Panneau de la barre, cellule"), couleur: Thème.orange)
                    GrandChiffre(valeur: k.gpu.map(ÉtiquetteDeWidget.degrés) ?? "…", légende: "GPU", couleur: Thème.violet)
                }
                PetiteCourbe(valeurs: widgets.courbeTempérature, plafond: 110, couleur: Thème.orange).frame(height: 40)
                HStack {
                    GrandChiffre(valeur: k.stockage.map(ÉtiquetteDeWidget.degrés) ?? "…", légende: String(localized: "Stockage", comment: "Widget Température"), couleur: Thème.bleu)
                    GrandChiffre(valeur: k.batterie.map(ÉtiquetteDeWidget.degrés) ?? "…", légende: String(localized: "Batterie", comment: "Widget de la barre de menus"), couleur: Thème.vert)
                }
                Note(texte: (widgets.chaleur.rawValue >= 2
                     ? String(localized: "macOS réduit les performances pour refroidir le Mac.", comment: "Widget Chaleur")
                     : String(localized: "macOS ne ralentit pas le Mac pour le refroidir.", comment: "Widget Température"))
                     + " " + String(localized: "Processeur et GPU : la moyenne de leurs capteurs.", comment: "Widget Température"))
            }
        case .ventilateurs:
            let l = widgets.capteurs.ventilateurs
            if l.isEmpty {
                Note(texte: widgets.capteursLus ? String(localized: "Aucun ventilateur sur ce Mac.", comment: "Widget Ventilateurs") : String(localized: "Mesure en cours…", comment: "Widget de la barre de menus"))
            } else {
                HStack {
                    ForEach(Array(l.enumerated()), id: \.offset) { n, v in
                        GrandChiffre(valeur: Nombre.lisible(Int(v.tours.rounded())), légende: v.maximum > 0
                                     ? String(localized: "Ventilateur \(n + 1), \(Int((v.tours / v.maximum * 100).rounded()))%", comment: "Widget Ventilateurs ; la part de sa vitesse maximale")
                                     : String(localized: "Ventilateur \(n + 1)", comment: "Widget Ventilateurs"), couleur: Thème.sarcelle)
                    }
                }
                Note(texte: String(localized: "En tours par minute. Vigyl les lit, macOS les règle.", comment: "Widget Ventilateurs"))
            }
        case .énergie:
            GrandChiffre(valeur: widgets.capteurs.watts.map { "\(Int($0.rounded())) W" } ?? "…", légende: String(localized: "Tout le Mac", comment: "Widget Consommation"), couleur: Thème.ambre)
            PetiteCourbe(valeurs: widgets.courbeWatts, plafond: max(60, widgets.courbeWatts.max() ?? 0), couleur: Thème.ambre).frame(height: 40)
            Note(texte: String(localized: "Les \(Widgets.historique) dernières lectures, une toutes les \(widgets.cadence) s.", comment: "Widget de la barre de menus"))
        case .micro:
            let qui = widgets.quiÉcoute
            GrandChiffre(valeur: !widgets.microLu ? "…" : qui.isEmpty ? String(localized: "Personne n'écoute", comment: "Widget Micro") : qui.formatted(.list(type: .and)),
                         légende: qui.isEmpty ? String(localized: "Aucune app ne tient le micro", comment: "Widget Micro") : String(localized: "Tient le micro ouvert", comment: "Widget Micro"),
                         couleur: qui.isEmpty ? Thème.vert : Thème.orange)
            Note(texte: String(localized: "Relu toutes les \(widgets.cadence) s. Vigyl n'ouvre pas le micro et n'entend rien.", comment: "Widget Micro"))
        case .batterie:
            if let b = widgets.batterie {
                HStack {
                    GrandChiffre(valeur: "\(b.pourCent)%", légende: b.enCharge ? String(localized: "En charge", comment: "Widget Batterie") : (b.surSecteur ? String(localized: "Sur secteur", comment: "Widget Batterie") : String(localized: "Sur batterie", comment: "Widget Batterie")), couleur: b.pourCent <= 20 && !b.surSecteur ? Thème.orange : Thème.vert)
                    GrandChiffre(valeur: b.minutes.map { "\($0 / 60) h \(String(format: "%02d", $0 % 60))" } ?? "…", légende: b.enCharge ? String(localized: "Avant la charge complète", comment: "Widget Batterie") : String(localized: "Restant", comment: "Widget Batterie"), couleur: Thème.bleu)
                }
                Note(texte: b.cycles.map { String(localized: "\($0) cycles de charge", comment: "Widget Batterie ; accordé au pluriel par le catalogue") } ?? "")
            } else {
                Note(texte: String(localized: "Aucune batterie sur ce Mac.", comment: "Widget Batterie"))
            }
        case .uptime:
            GrandChiffre(valeur: ÉtiquetteDeWidget.durée(depuis: SignauxPerformance.démarrage()), légende: String(localized: "Depuis le démarrage", comment: "Widget Allumé depuis"), couleur: Thème.bleu)
            if let d = SignauxPerformance.démarrage() {
                Note(texte: String(localized: "Démarré le \(d.formatted(date: .long, time: .shortened)).", comment: "Widget Allumé depuis"))
            }
        case .coupés:
            GrandChiffre(valeur: vigie.réseauMesuré ? Nombre.lisible(vigie.coupésAujourdhui) : "…", légende: String(localized: "Flux coupés par tes règles depuis minuit", comment: "Widget de la barre de menus"), couleur: Thème.rouge)
            Note(texte: String(localized: "\(vigie.règlesNarc.applicationsBloquées.count) applications bloquées par toi.", comment: "Widget de la barre de menus ; accordé au pluriel par le catalogue"))
        case .premièresParoles:
            GrandChiffre(valeur: vigie.réseauMesuré ? "\(vigie.nombreDePremièresParolesAujourdhui)" : "…", légende: String(localized: "Apps qui ont parlé pour la première fois aujourd'hui", comment: "Widget de la barre de menus"), couleur: Thème.ambre)
            Note(texte: String(localized: "Elles sont marquées « 1re fois » dans la rubrique Réseau.", comment: "Widget de la barre de menus"))
        case .portefeuilles:
            let c = vigie.coffre
            let gardées = c?.apps.filter { $0.gardéeDepuis != nil }.count ?? 0
            let àVérifier = (c?.navigateurs.flatMap(\.extensions) ?? []).filter { $0.verdict != .officielle && $0.verdict != .reconnue }.count
            HStack {
                GrandChiffre(valeur: c == nil ? "…" : "\(gardées)", légende: String(localized: "Sous garde", comment: "Widget Portefeuilles"), couleur: Thème.vert)
                GrandChiffre(valeur: c == nil ? "…" : "\(àVérifier)", légende: String(localized: "Extensions à vérifier", comment: "Widget Portefeuilles"), couleur: àVérifier > 0 ? Thème.orange : Thème.vert)
            }
        }
    }
}

// MARK: - Les pièces des panneaux

struct GrandChiffre: View {
    let valeur: String
    let légende: String
    let couleur: Color
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: valeur).font(.system(size: 24, weight: .semibold).monospacedDigit()).foregroundStyle(Thème.texte)
                .lineLimit(1).minimumScaleFactor(0.7)
            HStack(spacing: 5) {
                Circle().fill(couleur).frame(width: 7, height: 7)
                Text(légende).font(.system(size: 12)).foregroundStyle(Thème.texteSecondaire)
                    .lineLimit(1).minimumScaleFactor(0.8)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct Note: View {
    let texte: String
    var body: some View {
        if !texte.isEmpty {
            Text(texte).font(.system(size: 11.5)).foregroundStyle(Thème.texteTertiaire)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// Un histogramme en miroir : en haut une série, en bas l'autre, chacune à son propre maximum.
struct Miroir: View {
    let haut: [Double]
    let bas: [Double]
    var couleurHaut: Color = Thème.rouge
    var couleurBas: Color = Thème.bleu

    var body: some View {
        Canvas { ctx, taille in
            let n = max(haut.count, bas.count, 1)
            let l = taille.width / CGFloat(WidgetsConstantes.colonnes)
            let m = taille.height / 2
            let maxH = max(haut.max() ?? 0, 1), maxB = max(bas.max() ?? 0, 1)
            let départ = CGFloat(WidgetsConstantes.colonnes - n) * l
            for (i, v) in haut.enumerated() {
                let h = m * CGFloat(v / maxH)
                ctx.fill(Path(CGRect(x: départ + CGFloat(i) * l, y: m - h, width: max(l - 1.2, 1), height: h)), with: .color(couleurHaut.opacity(0.85)))
            }
            for (i, v) in bas.enumerated() {
                let h = m * CGFloat(v / maxB)
                ctx.fill(Path(CGRect(x: départ + CGFloat(i) * l, y: m, width: max(l - 1.2, 1), height: h)), with: .color(couleurBas.opacity(0.85)))
            }
            ctx.fill(Path(CGRect(x: 0, y: m - 0.5, width: taille.width, height: 1)), with: .color(.white.opacity(0.12)))
        }
        .frame(height: 70)
    }
}

struct ListeFixe<Élément, Ligne: View>: View {
    let éléments: [Élément]
    let nombre: Int
    /// 20 points : une ligne de texte de 12,5 points et son interligne.
    var hauteur: CGFloat = 20
    let vide: String
    @ViewBuilder let ligne: (Élément) -> Ligne

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(0..<nombre, id: \.self) { i in
                Group {
                    if i < éléments.count {
                        ligne(éléments[i])
                    } else if i == 0 {
                        Text(vide).font(.system(size: 12)).foregroundStyle(Thème.texteTertiaire)
                    } else {
                        Color.clear
                    }
                }
                .frame(maxWidth: .infinity, minHeight: hauteur, maxHeight: hauteur, alignment: .leading)
            }
        }
    }
}

enum WidgetsConstantes {
    /// Les colonnes d'un histogramme : les 60 lectures de `Widgets.historique`.
    static let colonnes = Widgets.historique
}

private struct DétailRéseau: View {
    @Environment(Widgets.self) private var widgets
    var body: some View {
        HStack {
            GrandChiffre(valeur: widgets.envoi.map { Octets.débit($0) + "/s" } ?? "…", légende: String(localized: "Envoi", comment: "Widget Réseau"), couleur: Thème.rouge)
            GrandChiffre(valeur: widgets.réception.map { Octets.débit($0) + "/s" } ?? "…", légende: String(localized: "Réception", comment: "Widget Réseau"), couleur: Thème.bleu)
        }
        Miroir(haut: widgets.courbeEnvoi, bas: widgets.courbeRéception)
        HStack {
            Text("Pointe d'envoi \(Octets.débit(widgets.courbeEnvoi.max() ?? 0))/s")
            Spacer()
            Text("Pointe de réception \(Octets.débit(widgets.courbeRéception.max() ?? 0))/s")
        }
        .font(.system(size: 11)).foregroundStyle(Thème.texteTertiaire)
        if !widgets.adresses.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                ÉtiquetteDeSection(titre: String(localized: "Adresses locales", comment: "Widget Réseau"))
                Text(verbatim: widgets.adresses.joined(separator: " · ")).font(.system(size: 12, design: .monospaced)).foregroundStyle(Thème.texte)
                    .textSelection(.enabled)
                    // Deux lignes réservées : une adresse qui arrive ou part ne fait pas sauter le panneau.
                    .lineLimit(2, reservesSpace: true)
            }
            .padding(10).frame(maxWidth: .infinity, alignment: .leading).surfaceDePanneau()
        }
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                ÉtiquetteDeSection(titre: String(localized: "Apps en ce moment", comment: "Widget Réseau"))
                Spacer()
                Text(verbatim: "↑          ↓").font(.system(size: 11, weight: .semibold)).foregroundStyle(Thème.texteTertiaire)
            }
            ListeFixe(éléments: widgets.appsRéseau, nombre: 5, vide: String(localized: "Aucune app ne parle en ce moment.", comment: "Widget Réseau")) { a in
                HStack {
                    Text(verbatim: a.nom).font(.system(size: 12.5)).foregroundStyle(Thème.texte).lineLimit(1)
                    Spacer()
                    Text(verbatim: Octets.débit(a.envoi)).font(.system(size: 12, design: .monospaced)).foregroundStyle(Thème.texteSecondaire).frame(width: 70, alignment: .trailing)
                    Text(verbatim: Octets.débit(a.réception)).font(.system(size: 12, design: .monospaced)).foregroundStyle(Thème.texteSecondaire).frame(width: 70, alignment: .trailing)
                }
            }
        }
        .padding(10).frame(maxWidth: .infinity, alignment: .leading).surfaceDePanneau()
        Note(texte: String(localized: "Par app, d'après le filtre réseau de Vigyl, qui voit chaque connexion du Mac.", comment: "Widget Réseau"))
    }
}

private struct DétailGPUParApp: View {
    @Environment(Widgets.self) private var widgets

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                ÉtiquetteDeSection(titre: String(localized: "Qui l'occupe", comment: "Widget GPU"))
                Spacer()
                Text(verbatim: "% GPU").font(.system(size: 11, weight: .semibold)).foregroundStyle(Thème.texteTertiaire)
            }
            if let apps = widgets.appsGPU {
                ListeFixe(éléments: apps, nombre: 8, hauteur: 22,
                          vide: String(localized: "Rien n'occupe le GPU en ce moment.", comment: "Widget GPU")) { a in
                    HStack(spacing: 8) {
                        if let icône = NSRunningApplication(processIdentifier: a.pid)?.icon {
                            Image(nsImage: icône).resizable().frame(width: 16, height: 16)
                        } else {
                            Image(systemName: "gearshape.2").font(.system(size: 11)).foregroundStyle(Thème.texteTertiaire).frame(width: 16, height: 16)
                        }
                        Text(verbatim: a.nom).font(.system(size: 12.5)).foregroundStyle(Thème.texte).lineLimit(1)
                        Spacer()
                        Text(verbatim: a.pourCent.formatted(.number.precision(.fractionLength(1)).locale(Langue.locale)))
                            .font(.system(size: 12, design: .monospaced)).foregroundStyle(Thème.texteSecondaire)
                    }
                }
            } else {
                // Avant la deuxième lecture, ou si macOS ne donne pas le temps GPU par app.
                Text(widgets.gpuParAppMesuré ? String(localized: "macOS ne donne pas à Vigyl le temps GPU de chaque app sur ce Mac.", comment: "Widget GPU")
                                             : String(localized: "Mesure en cours…", comment: "Widget de la barre de menus"))
                    .font(.system(size: 12)).foregroundStyle(Thème.texteTertiaire)
                    .frame(maxWidth: .infinity, minHeight: 8 * 22, alignment: .topLeading)
            }
        }
        .padding(10).frame(maxWidth: .infinity, alignment: .leading).surfaceDePanneau()
    }
}

private struct DétailDisque: View {
    @Environment(Widgets.self) private var widgets
    @State private var lecture = LectureActivité()

    struct Lecteur { let g: GroupeMémoire; let l: Double; let é: Double }

    /// Les 5 groupes qui lisent ou écrivent le plus, sur l'intervalle de la dernière lecture.
    static func lecteurs(_ lecture: LectureActivité) -> [Lecteur] {
        var t: [Lecteur] = []
        for g in lecture.mémoire.groupes {
            let l: Double = lecture.lecture[g.id] ?? 0
            let é: Double = lecture.écriture[g.id] ?? 0
            if l + é > 0 { t.append(Lecteur(g: g, l: l, é: é)) }
        }
        t.sort { $0.l + $0.é > $1.l + $1.é }
        return Array(t.prefix(5))
    }

    var body: some View {
        let total = Double(widgets.disqueTotal ?? 0), libre = Double(widgets.disqueLibre ?? 0)
        let part = total > 0 ? (total - libre) / total : 0
        HStack(spacing: 14) {
            ZStack {
                Circle().stroke(Color.primary.opacity(0.08), lineWidth: 7)
                Circle().trim(from: 0, to: part).stroke(part > 0.9 ? Thème.orange : Thème.bleu, style: StrokeStyle(lineWidth: 7, lineCap: .round)).rotationEffect(.degrees(-90))
                Text(verbatim: total > 0 ? "\(Int((part * 100).rounded()))%" : "…").font(.system(size: 14, weight: .semibold).monospacedDigit())
            }
            .frame(width: 60, height: 60)
            VStack(alignment: .leading, spacing: 3) {
                Text(total > 0 ? String(localized: "\(Octets.lisible(Int(libre))) libres", comment: "Widget Disque") : String(localized: "Mesure en cours…", comment: "Widget de la barre de menus")).font(.system(size: 18, weight: .semibold))
                if total > 0 { Text("\(Octets.lisible(Int(total - libre))) utilisés sur \(Octets.lisible(Int(total)))").font(.system(size: 12.5)).foregroundStyle(Thème.texteSecondaire) }
            }
        }
        HStack {
            GrandChiffre(valeur: widgets.lecture.map { Octets.débit($0) + "/s" } ?? "…", légende: String(localized: "Lecture", comment: "Widget Disque"), couleur: Thème.rouge)
            GrandChiffre(valeur: widgets.écriture.map { Octets.débit($0) + "/s" } ?? "…", légende: String(localized: "Écriture", comment: "Widget Disque"), couleur: Thème.bleu)
        }
        Miroir(haut: widgets.courbeLecture, bas: widgets.courbeÉcriture)
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                ÉtiquetteDeSection(titre: String(localized: "Qui lit et écrit", comment: "Widget Disque"))
                Spacer()
                Text(verbatim: "R          W").font(.system(size: 11, weight: .semibold)).foregroundStyle(Thème.texteTertiaire)
            }
            ListeFixe(éléments: Self.lecteurs(lecture), nombre: 5, vide: String(localized: "Mesure en cours…", comment: "Widget de la barre de menus")) { x in
                HStack {
                    Text(verbatim: x.g.nom).font(.system(size: 12.5)).foregroundStyle(Thème.texte).lineLimit(1)
                    Spacer()
                    Text(verbatim: Octets.débit(x.l)).font(.system(size: 12, design: .monospaced)).foregroundStyle(Thème.texteSecondaire).frame(width: 70, alignment: .trailing)
                    Text(verbatim: Octets.débit(x.é)).font(.system(size: 12, design: .monospaced)).foregroundStyle(Thème.texteSecondaire).frame(width: 70, alignment: .trailing)
                }
            }
        }
        .padding(10).frame(maxWidth: .infinity, alignment: .leading).surfaceDePanneau()
        .task { await lecture.boucle(visible: { true }) }
    }
}

private struct DétailMémoire: View {
    @Environment(Widgets.self) private var widgets
    @State private var lecture = LectureActivité()

    var body: some View {
        let total = SignauxPerformance.mémoireTotale
        HStack {
            GrandChiffre(valeur: ÉtiquetteDeWidget.partMémoire(widgets).map { "\($0)%" } ?? "…",
                         légende: String(localized: "Utilisée · \(Octets.mémoire(Int(clamping: widgets.mémoireUtilisée ?? 0))) sur \(Octets.mémoire(Int(clamping: total)))", comment: "Widget Mémoire"),
                         couleur: Thème.bleu)
            GrandChiffre(valeur: VuePerformance.motPression(widgets.pression), légende: String(localized: "Pression", comment: "Carte Mémoire de l'accueil"),
                         couleur: (widgets.pression ?? 1) >= 2 ? Thème.orange : Thème.vert)
        }
        VStack(alignment: .leading, spacing: 0) {
            ÉtiquetteDeSection(titre: String(localized: "Qui la tient", comment: "Widget Mémoire")).padding(.bottom, 4)
            ListeFixe(éléments: Array(lecture.mémoire.groupes.prefix(10)), nombre: 10, hauteur: 32,
                      vide: String(localized: "Mesure en cours…", comment: "Widget de la barre de menus")) { g in
                if g.simulateurs {
                    // Comme l'onglet Mémoire de l'œil : les simulateurs s'éteignent par `simctl`.
                    LigneApp(nom: g.nom, cheminPaquet: g.cheminPaquet, valeur: Octets.mémoire(Int(clamping: g.octets)),
                             geste: String(localized: "Éteindre", comment: "Panneau de la barre, geste"), symbole: "power.circle",
                             aide: String(localized: "Éteindre tous les iPhone et iPad simulés, ceux du Simulateur et ceux des aperçus d'Xcode. Clique une seconde fois pour confirmer.", comment: "Panneau de la barre, aide"),
                             agit: { Task { await lecture.mémoire.éteintLesSimulateurs(g) } })
                } else {
                    LigneApp(nom: g.nom, cheminPaquet: g.cheminPaquet, valeur: Octets.mémoire(Int(clamping: g.octets)),
                             geste: String(localized: "Quitter", comment: "Panneau de la barre, geste"), symbole: "xmark.circle",
                             aide: String(localized: "Quitter cette application, comme ⌘Q : elle peut te demander d'enregistrer. Clique une seconde fois pour confirmer.", comment: "Panneau de la barre, aide"),
                             agit: (g.pidApplication != nil && g.pidApplication != getpid()) ? { lecture.mémoire.quitte(g) } : nil)
                }
            }
        }
        .padding(10).frame(maxWidth: .infinity, alignment: .leading).surfaceDePanneau()
        .task { await lecture.boucle(visible: { true }) }
    }
}

private struct DétailProcesseur: View {
    @Environment(Widgets.self) private var widgets
    @State private var lecture = LectureActivité()

    var body: some View {
        GrandChiffre(valeur: widgets.processeur.map(ÉtiquetteDeWidget.pc) ?? "…", légende: String(localized: "Processeur occupé, tous les cœurs", comment: "Widget Processeur"), couleur: Thème.bleu)
        PetiteCourbe(valeurs: widgets.courbeProcesseur, couleur: Thème.bleu).frame(height: 36)
        // Un trait par cœur, à la hauteur de son occupation.
        HStack(alignment: .bottom, spacing: 3) {
            ForEach(Array(widgets.cœurs.enumerated()), id: \.offset) { _, v in
                VStack(spacing: 0) {
                    Spacer(minLength: 0)
                    RoundedRectangle(cornerRadius: 2).fill(v > 80 ? Thème.orange : Thème.bleu)
                        .frame(height: max(2, 30 * CGFloat(v / 100)))
                }
                .frame(maxWidth: .infinity)
                .frame(height: 30)
                .background(Color.primary.opacity(0.06), in: .rect(cornerRadius: 2))
            }
        }
        Note(texte: String(localized: "\(widgets.cœurs.count) cœurs, du premier au dernier.", comment: "Widget Processeur ; accordé au pluriel par le catalogue"))
        OngletActivitéDuPanneau(lecture: lecture, nombre: 6, réserve: true)
            .task { await lecture.boucle(visible: { true }) }
    }
}

// MARK: - La rubrique

struct VueWidgets: View {
    @Environment(Widgets.self) private var widgets
    @Environment(Vigie.self) private var vigie
    /// Le widget choisi : il se règle sous les cases, son panneau est à droite.
    @State private var choisi: WidgetDeBarre
    @State private var survolDeLaBarre = false
    init(choisi: WidgetDeBarre = .processeur) { _choisi = State(initialValue: choisi) }
    private var icônes: IcônesDeLaBarre { .partagé }
    private var photo: PhotoDeLaBarre { .partagé }
    /// L'écran où est la fenêtre : c'est sa barre qu'on montre.
    @State private var écran: NSScreen?
    @State private var explique = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                VStack(alignment: .leading, spacing: 14) {
                    Text(Rubrique.widgets.titre).font(.system(size: 30, weight: .semibold)).foregroundStyle(Thème.texte)
                    Text("Glisse les icônes de tes apps, coche tes widgets.")
                        .font(.system(size: 15)).foregroundStyle(Thème.texteSecondaire)
                        .fixedSize(horizontal: false, vertical: true)
                }
                // DEUX COLONNES : à gauche ce qu'on choisit, à droite le widget choisi, à la largeur du vrai
                // panneau (380 points). Sa hauteur change sans déplacer la gauche.
                VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 7) { aperçu; légendeDeLAperçu }.repère("barre.dessin")
                VueIcônesDeLaBarre()
                CarteDAirDrop().repère("barre.airdrop")
                HStack(alignment: .top, spacing: 24) {
                    VStack(alignment: .leading, spacing: 16) { cases.repère("barre.widgets"); personnalisation.repère("barre.reglages") }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    DétailDeWidget(widget: choisi).id(choisi).frame(width: 380).surfaceDeCarte(rayon: 14)
                }
                }
            }
            .padding(28)
            .background(ÉcranDeLaFenêtre(écran: $écran))
            .onAppear { widgets.pageOuverte = true; photo.prends(écran) }
            .onChange(of: écran) { photo.prends(écran) }
            // Après chaque changement, une fois la barre posée : 1,2 s, pour un glissement de 0,7 (mesuré).
            .onChange(of: icônes.affichées.map(\.id)) { photo.prends(écran, délai: 1.2) }
            .onChange(of: widgets.placés) { photo.prends(écran, délai: 1.2) }
            .onChange(of: widgets.espacement) { photo.prends(écran, délai: 1.2) }
            .onChange(of: widgets.couleurs) { photo.prends(écran, délai: 1.2) }
            .onChange(of: widgets.réglages) { photo.prends(écran, délai: 1.2) }
            .onChange(of: Accessoires.partagé.choisi) { photo.prends(écran, délai: 1.2) }
            .onDisappear { widgets.pageOuverte = false }
            .frame(maxWidth: 1440, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
    }

    // MARK: L'aperçu de la barre

    @ViewBuilder private var aperçu: some View {
        if let i = photo.image {
            Image(nsImage: i).frame(maxWidth: .infinity, alignment: .trailing).clipped()
                .clipShape(.rect(cornerRadius: 10, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(survolDeLaBarre ? Thème.bleu : Thème.liseréFort, lineWidth: survolDeLaBarre ? 1.5 : 1))
                .contentShape(.rect)
                .dropDestination(for: String.self) { ids, _ in reçoit(ids) } isTargeted: { survolDeLaBarre = $0 }
                .accessibilityLabel(Text("Photo de ta barre de menus"))
        } else { barreVirtuelle }
    }

    private var légendeDeLAperçu: some View {
        HStack(spacing: 12) {
            if photo.image != nil, let d = photo.prise {
                Text("Ta vraie barre, photo de \(d.formatted(date: .omitted, time: .shortened))").foregroundStyle(Thème.texteTertiaire)
                Button("Refaire") { photo.prends(écran) }
                Button("Revenir au dessin") { withAnimation(.snappy) { photo.revientAuDessin() } }
            } else if photo.attendLeDroit {
                Text("Autorise Vigyl dans Enregistrement de l'écran, puis quitte et rouvre Vigyl.").foregroundStyle(Thème.orange)
                Button("Ouvrir Réglages Système") {
                    if let u = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") { NSWorkspace.shared.open(u) }
                }
                Button("Annuler") { photo.revientAuDessin() }
            } else {
                Text("Dessinée par Vigyl : les apps sont rangées par nom.").foregroundStyle(Thème.texteTertiaire)
                Button("Montrer la vraie…") { explique = true }
                    .popover(isPresented: $explique, arrowEdge: .bottom) { explication }
            }
            Spacer()
        }
        .buttonStyle(.plain).foregroundStyle(Thème.bleu).font(.system(size: 12)).padding(.leading, 4)
    }

    private var explication: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Montrer ta vraie barre").font(.system(size: 13, weight: .semibold)).foregroundStyle(Thème.texte)
            Text("macOS ne donne le dessin et la place des icônes que par une photo de l'écran. Il faut donc autoriser Vigyl dans « Enregistrement de l'écran », un droit qui permet à une app de voir tout l'écran.")
            Text("Vigyl ne prend que la bande de la barre, quand cette page s'ouvre et quand tu changes quelque chose. La photo reste en mémoire, elle n'est ni enregistrée ni envoyée. macOS peut montrer son signal d'enregistrement à ce moment là.")
            HStack {
                Spacer()
                Button("Pas maintenant") { explique = false }.buttonStyle(.neutrePetit)
                Button("Continuer") { explique = false; photo.demande(écran) }.buttonStyle(.plein)
            }
        }
        .font(.system(size: 12.5)).foregroundStyle(Thème.texteSecondaire).fixedSize(horizontal: false, vertical: true)
        .padding(18).frame(width: 380)
    }

    private func reçoit(_ ids: [String]) -> Bool {
        guard let id = ids.first else { return false }
        if let glissé = WidgetDeBarre(rawValue: id) { withAnimation(.snappy) { widgets.place(glissé) }; return true }
        guard let a = icônes.lignes.first(where: { $0.id == id }), a.choix != .visible else { return false }
        withAnimation(.snappy) { icônes.choisis(a, .visible) }
        return true
    }

    // MARK: La barre virtuelle

    private var barreVirtuelle: some View {
        HStack(spacing: 4) {
            Image(systemName: "apple.logo").font(.system(size: 14)).padding(.trailing, 16)
            // Trop d'icônes : celles de gauche disparaissent, comme dans la vraie barre.
            HStack(spacing: 9) {
                ForEach(icônes.affichées) { a in
                    SigneDIcône(ligne: a, côté: 18, symbole: 13)
                    .draggable(a.id).help(a.nom).transition(.scale.combined(with: .opacity))
                }
            }
            .fixedSize().frame(maxWidth: .infinity, alignment: .trailing).clipped()
            .animation(.snappy, value: icônes.affichées.map(\.id))
            .padding(.trailing, 4)
            Image(systemName: "eye").font(.system(size: 13, weight: .semibold)).padding(.leading, 7)
                // Groupé avec les widgets, l'œil suit le même écart qu'eux (4 : celui de la rangée).
                .padding(.trailing, widgets.avecLŒil ? écartVirtuel - 4 : 7)
                .help("L'œil de Vigyl, toujours dans la barre")
            HStack(spacing: écartVirtuel) {
                ForEach(widgets.placés) { w in
                    Button { choisi = w } label: {
                        ÉtiquetteDeWidget(widget: w, widgets: widgets, vigie: vigie)
                            .background { RoundedRectangle(cornerRadius: 5).fill(choisi == w ? Color.white.opacity(0.22) : .clear).padding(.horizontal, -3) }
                    }
                    .buttonStyle(.plain)
                    .draggable(w.rawValue) { ÉtiquetteDeWidget(widget: w, widgets: widgets, vigie: vigie).padding(6).background(Color(white: 0.18), in: .rect(cornerRadius: 7)) }
                    .dropDestination(for: String.self) { ids, _ in
                        guard let id = ids.first, let glissé = WidgetDeBarre(rawValue: id), glissé != w else { return false }
                        withAnimation(.snappy) { widgets.place(glissé, avant: w) }
                        return true
                    }
                    .help(String(localized: "\(w.titre) : glisse sur le côté pour le déplacer, hors de la barre pour le retirer", comment: "Rubrique Widgets"))
                }
            }
            .padding(.trailing, 10)
            HStack(spacing: 12) {
                ForEach(widgets.symbolesDeMacOS.isEmpty ? ["WiFi", "BentoBox-0"] : widgets.symbolesDeMacOS, id: \.self) { Self.symboleDeMacOS($0) }
                Text(Date.now.formatted(.dateTime.weekday().day().month().hour().minute())).font(.system(size: 13, weight: .medium)).lineLimit(1).fixedSize()
            }
            .font(.system(size: 13)).opacity(0.75)
        }
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
        .padding(.horizontal, 14).frame(height: 36)
        .background(LinearGradient(colors: [Color(red: 0.20, green: 0.29, blue: 0.52), Color(red: 0.28, green: 0.20, blue: 0.43)], startPoint: .leading, endPoint: .trailing),
                    in: .rect(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(survolDeLaBarre ? Color.white.opacity(0.8) : Color.white.opacity(0.10), lineWidth: survolDeLaBarre ? 1.5 : 1))
        .contentShape(.rect)
        // Toute la barre reçoit, et plus une petite case au bout.
        .dropDestination(for: String.self) { ids, _ in reçoit(ids) } isTargeted: { survolDeLaBarre = $0 }
        .animation(.snappy(duration: 0.18), value: survolDeLaBarre)
    }

    @ViewBuilder private static func symboleDeMacOS(_ m: String) -> some View {
        switch m {
        case "WiFi": Image(systemName: "wifi")
        // SF Symbols n'a pas le signe Bluetooth ; AppKit, si.
        case "Bluetooth": if let i = NSImage(named: NSImage.bluetoothTemplateName) { Image(nsImage: i).renderingMode(.template).resizable().scaledToFit().frame(height: 13) }
        case "Sound": Image(systemName: "speaker.wave.2.fill")
        case "Battery": Image(systemName: "battery.75percent")
        case "Display": Image(systemName: "sun.max.fill")
        case "ScreenMirroring": Image(systemName: "rectangle.on.rectangle")
        case "FocusModes": Image(systemName: "moon.fill")
        case "NowPlaying": Image(systemName: "play.circle")
        default: Image(systemName: "switch.2")
        }
    }

    private var écartVirtuel: CGFloat { widgets.regroupés ? CGFloat(widgets.écartDesImages) : 8 + CGFloat(widgets.espacement) }

    // MARK: Les cases

    private var cases: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 118), spacing: 6)], spacing: 6) {
            ForEach(WidgetDeBarre.allCases.filter { $0 != .portefeuilles || PagesMontrées.partagé.crypto }) { caseDe($0) }
        }
        .padding(10).surfaceDeCarte(rayon: 14)
        // Lâcher un widget de la barre sur les cases le retire de la barre.
        .dropDestination(for: String.self) { ids, _ in
            guard let id = ids.first, let w = WidgetDeBarre(rawValue: id), widgets.placés.contains(w) else { return false }
            withAnimation(.snappy) { widgets.retire(w) }
            return true
        }
    }

    private func caseDe(_ w: WidgetDeBarre) -> some View {
        let placé = widgets.placés.contains(w), ici = choisi == w
        let forme = RoundedRectangle(cornerRadius: 10, style: .continuous)
        return Button { choisi = w } label: {
            VStack(alignment: .leading, spacing: 3) {
                ÉtiquetteDeWidget(widget: w, widgets: widgets, vigie: vigie).opacity(placé ? 1 : 0.55)
                Text(w.titre).font(.system(size: 11.5)).foregroundStyle(placé ? Thème.texte : Thème.texteSecondaire).lineLimit(1).minimumScaleFactor(0.85)
            }
            .padding(.horizontal, 10).frame(maxWidth: .infinity, alignment: .leading).frame(height: 58)
            .background(ici ? AnyShapeStyle(Thème.bleu.opacity(0.10)) : AnyShapeStyle(Thème.relief), in: forme)
            .overlay(forme.strokeBorder(ici ? Thème.bleu.opacity(0.7) : .clear, lineWidth: 1.5))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .draggable(w.rawValue)
        // Une case sur une autre qui est dans la barre : elle se place avant. Sur une case décochée : elle sort.
        .dropDestination(for: String.self) { ids, _ in
            guard let id = ids.first, let glissé = WidgetDeBarre(rawValue: id), glissé != w else { return false }
            guard placé || widgets.placés.contains(glissé) else { return false }
            withAnimation(.snappy) { if placé { widgets.place(glissé, avant: w) } else { widgets.retire(glissé) } }
            return true
        }
        .overlay(alignment: .topTrailing) {
            Button { bascule(w) } label: {
                Image(systemName: placé ? "checkmark.circle.fill" : "circle").font(.system(size: 14))
                    .foregroundStyle(placé ? AnyShapeStyle(Thème.bleu) : AnyShapeStyle(Thème.texteTertiaire))
                    .frame(width: 30, height: 30).contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(w.titre).accessibilityValue(placé ? String(localized: "Dans la barre", comment: "Rubrique Widgets") : "").accessibilityAddTraits(.isToggle)
        }
        .help(w.phrase)
    }

    private func bascule(_ w: WidgetDeBarre) {
        choisi = w
        withAnimation(.snappy) { if widgets.placés.contains(w) { widgets.retire(w) } else { widgets.place(w) } }
    }

    // MARK: La personnalisation

    private var personnalisation: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                ÉtiquetteDeWidget(widget: choisi, widgets: widgets, vigie: vigie)
                    .foregroundStyle(.white).environment(\.colorScheme, .dark)
                    .padding(.horizontal, 9).frame(height: 28).background(Color(white: 0.13), in: .rect(cornerRadius: 7, style: .continuous))
                Text(choisi.titre).font(.system(size: 13.5, weight: .semibold)).foregroundStyle(Thème.texte)
                Spacer(minLength: 12)
                if widgets.couleursAvant != nil {
                    Button("Remettre mes couleurs") { withAnimation(.snappy) { widgets.reprendsLesCouleurs() } }
                        .buttonStyle(.plain).font(.system(size: 12)).foregroundStyle(Thème.orange)
                }
                Button("Mêmes couleurs pour tous") { withAnimation(.snappy) { widgets.donneSesCouleurs(choisi) } }
                    .buttonStyle(.plain).font(.system(size: 12)).foregroundStyle(Thème.bleu)
            }
            .padding(.horizontal, 14).frame(height: 46)
            if choisi.aUneCourbe {
                rang(String(localized: "Montrer", comment: "Personnalisation d'un widget")) {
                    Picker("Montrer", selection: Binding(get: { widgets.forme(choisi) }, set: { widgets.choisis($0, pour: choisi) })) {
                        ForEach(FormeDeWidget.allCases) { Text($0.nom).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }
            }
            if choisi == .chaleur {
                rang(String(localized: "Capteur", comment: "Personnalisation du widget Température")) {
                    Picker("Capteur", selection: Binding(get: { widgets.sonde }, set: { widgets.choisis($0) })) {
                        ForEach(SondeDeWidget.allCases) { Text($0.nom).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }
            }
            if choisi.aUneIcône {
                rang(String(localized: "Étiquette", comment: "Widget, partie à colorer")) {
                    Picker("Étiquette", selection: Binding(get: { widgets.enTexte(choisi) }, set: { v in withAnimation(.snappy) { widgets.écris(v, pour: choisi) } })) {
                        Text(String(localized: "Icône", comment: "Widget, partie à colorer")).tag(false)
                        Text(String(localized: "Texte au-dessus", comment: "Personnalisation d'un widget")).tag(true)
                    }
                    .pickerStyle(.segmented)
                }
                .opacity(widgets.sansÉtiquette(choisi) ? 0.4 : 1).disabled(widgets.sansÉtiquette(choisi))
            }
            if choisi == .accessoires { choixDesAccessoires }
            rang(choisi.aUneIcône ? String(localized: "Montrer l'étiquette", comment: "Personnalisation d'un widget") : choisi.parties[0]) {
                pastilles(0).opacity(widgets.sansÉtiquette(choisi) ? 0.3 : 1).disabled(widgets.sansÉtiquette(choisi))
                if choisi.étiquetteSeCache {
                    Toggle(choisi.parties[0], isOn: Binding(get: { !widgets.sansÉtiquette(choisi) }, set: { widgets.montreLÉtiquette($0, de: choisi) })).toggleStyle(.switch).frame(width: 38, alignment: .trailing)
                }
            }
            rang(widgets.parties(choisi)[1]) {
                pastilles(1)
                // La place de l'interrupteur du dessus : les deux rangées de couleurs restent alignées.
                if choisi.étiquetteSeCache { Color.clear.frame(width: 38, height: 1) }
            }
            if let seuils = choisi.seuils {
                rang(String(localized: "Alerte", comment: "Personnalisation d'un widget"), précision: seuils) {
                    Toggle("Alerte", isOn: Binding(get: { widgets.alerte(choisi) }, set: { widgets.alerte($0, sur: choisi) })).toggleStyle(.switch)
                }
            }
            Rectangle().fill(Thème.liseréFort).frame(height: 1)
            HStack {
                Text("Toute la barre").font(.system(size: 13.5, weight: .semibold)).foregroundStyle(Thème.texte)
                Spacer()
                // Deux choix séparés : remettre l'espacement ne doit pas défaire les widgets choisis.
                Menu {
                    Button("Remettre l'espacement") { withAnimation(.snappy) { widgets.espace(widgets.espacementParDéfaut) } }.disabled(widgets.espacement == widgets.espacementParDéfaut)
                    Button(String(localized: "Revenir à la barre par défaut", comment: "Rubrique Widgets")) { withAnimation(.snappy) { widgets.remetParDéfaut() } }
                } label: { Image(systemName: "ellipsis").font(.system(size: 13, weight: .semibold)).foregroundStyle(Thème.texteTertiaire).frame(width: 28, height: 24).contentShape(.rect) }
                    .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize().accessibilityLabel(Text("Remettre par défaut"))
            }
            .padding(.horizontal, 14).frame(height: 42)
            rang(String(localized: "Regrouper", comment: "Personnalisation de la barre")) {
                Toggle("Regrouper", isOn: Binding(get: { widgets.regroupés }, set: { v in withAnimation(.snappy) { widgets.regroupe(v) } })).toggleStyle(.switch)
            }
            .help(widgets.regroupés
                  ? "L'écart entre les widgets est celui du curseur : à 0, ils se touchent. ⌘ glisser déplace le groupe entier ; un clic ouvre le panneau du widget sous la souris."
                  : "Un élément par widget, que ⌘ glisser range un par un. Entre deux éléments, macOS garde son propre écart, qu'aucune app ne règle : pour coller les widgets, regroupe les.")
            if widgets.regroupés {
                rang(String(localized: "Avec l'œil", comment: "Personnalisation de la barre")) {
                    Toggle("Avec l'œil", isOn: Binding(get: { widgets.œilGroupé }, set: { v in withAnimation(.snappy) { widgets.groupeLŒil(v) } })).toggleStyle(.switch)
                }
                .help("L'œil se place à gauche des widgets, dans le même élément. Un clic sur l'œil ouvre toujours son panneau.")
            }
            rang(String(localized: "Espacement", comment: "Personnalisation de la barre")) {
                Text(verbatim: "\(widgets.espacement.formatted(.number.precision(.fractionLength(0...1)).locale(Langue.locale))) pt").font(.system(size: 12).monospacedDigit()).foregroundStyle(Thème.texteTertiaire)
                Slider(value: Binding(get: { widgets.espacement }, set: { widgets.espace($0) }), in: Widgets.espacements).frame(width: 180)
            }
            rang(String(localized: "Mise à jour", comment: "Personnalisation de la barre")) {
                Picker("Mise à jour", selection: Binding(get: { widgets.cadence }, set: { widgets.change(cadence: $0) })) {
                    ForEach(Widgets.cadences, id: \.self) { Text(verbatim: "\($0) s").tag($0) }
                }
                .pickerStyle(.segmented)
            }
        }
        .surfaceDeCarte(rayon: 14)
    }

    /// Lequel dans la barre, et lesquels dans la liste.
    @ViewBuilder private var choixDesAccessoires: some View {
        let a = Accessoires.partagé
        rang(String(localized: "Dans la barre", comment: "Personnalisation du widget Accessoires")) {
            Picker("Dans la barre", selection: Binding(get: { a.montrés.contains { $0.id == a.choisi } ? a.choisi : nil }, set: { a.choisis($0) })) {
                Text("Le plus bas").tag(String?.none)
                Divider()
                ForEach(a.connus) { Text($0.nomComplet).tag(String?.some($0.id)) }
            }
            .pickerStyle(.menu)
        }
        // Le geste qui manque, et seulement lui.
        if !a.connus.contains(where: { $0.genre == .iphone }) {
            rang(String(localized: "iPhone et Apple Watch", comment: "Personnalisation du widget Accessoires"), précision: String(localized: "branche l'iPhone une fois au Mac, déverrouillé", comment: "Personnalisation du widget Accessoires")) { EmptyView() }
        }
        if !a.connus.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text("Dans la liste").font(.system(size: 12.5)).foregroundStyle(Thème.texteSecondaire)
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                    ForEach(a.rangés) { choixDUnAccessoire($0, a) }
                }
            }
            .padding(.horizontal, 14).padding(.top, 11).padding(.bottom, 14)
            .overlay(alignment: .top) { LiseréDeLigne(retrait: 14) }
        }
    }

    private func choixDUnAccessoire(_ x: Accessoire, _ a: Accessoires) -> some View {
        let oui = !a.écartés.contains(x.id)
        return Button { withAnimation(.snappy(duration: 0.18)) { a.montre(x.id, !oui) } } label: {
            HStack(spacing: 10) {
                Image(systemName: x.symbole).font(.system(size: 14, weight: .medium)).foregroundStyle(oui ? Thème.texte : Thème.texteTertiaire).frame(width: 22)
                VStack(alignment: .leading, spacing: 1) {
                    Text(x.nom).font(.system(size: 12.5, weight: .medium)).foregroundStyle(oui ? Thème.texte : Thème.texteSecondaire).lineLimit(1).truncationMode(.middle)
                    Text(x.précision(là: a.estLà(x))).font(.system(size: 11.5)).foregroundStyle(Thème.texteTertiaire).lineLimit(1)
                }
                Spacer(minLength: 6)
                Image(systemName: oui ? "checkmark.circle.fill" : "circle").font(.system(size: 16)).foregroundStyle(oui ? Thème.bleu : Thème.texteTertiaire)
            }
            .padding(.horizontal, 10).frame(height: 44)
            .background(Color.primary.opacity(oui ? 0.06 : 0.02), in: .rect(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(oui ? Thème.liseréFort : Thème.liseré, lineWidth: 1))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .help(x.nomComplet)
        .accessibilityLabel(x.nomComplet).accessibilityAddTraits(oui ? .isSelected : [])
    }

    private func rang<Commande: View>(_ titre: String, précision: String? = nil, @ViewBuilder _ commande: () -> Commande) -> some View {
        HStack(spacing: 12) {
            Text(titre).font(.system(size: 12.5)).foregroundStyle(Thème.texteSecondaire).lineLimit(1).fixedSize()
            if let précision { Text(précision).font(.system(size: 12)).foregroundStyle(Thème.texteTertiaire).lineLimit(1).truncationMode(.tail) }
            Spacer(minLength: 12)
            HStack(spacing: 12) { commande() }.labelsHidden().controlSize(.small).fixedSize()
        }
        .padding(.horizontal, 14).frame(height: 36)
        .overlay(alignment: .top) { LiseréDeLigne(retrait: 14) }
    }

    private func pastilles(_ i: Int) -> some View {
        HStack(spacing: 1) {
            ForEach(CouleurDeWidget.allCases) { c in
                Button { widgets.colore(choisi, i, en: c) } label: {
                    Pastille(couleur: c, côté: 14).padding(3)
                        .overlay(Circle().strokeBorder(widgets.couleur(choisi, i) == c ? Thème.texte : .clear, lineWidth: 1.5))
                        .padding(.horizontal, 1).contentShape(.rect)
                }
                .buttonStyle(.plain).help(c.nom).accessibilityLabel("\(choisi.parties[i]), \(c.nom)")
            }
        }
    }
}

/// Une pastille : la couleur, ou pour « Comme la barre », moitié blanche moitié noire.
private struct Pastille: View {
    let couleur: CouleurDeWidget
    var côté: CGFloat = 20

    var body: some View {
        Group {
            if let c = couleur.couleur {
                Circle().fill(c)
            } else {
                Circle().fill(LinearGradient(stops: [.init(color: .white, location: 0.5), .init(color: .black, location: 0.5)], startPoint: .topLeading, endPoint: .bottomTrailing))
            }
        }
        .frame(width: côté, height: côté)
        .overlay(Circle().strokeBorder(Color.primary.opacity(0.18), lineWidth: 1))
    }
}

/// L'écran où se trouve la fenêtre, suivi quand elle en change.
private struct ÉcranDeLaFenêtre: NSViewRepresentable {
    @Binding var écran: NSScreen?
    final class Vue: NSView {
        var change: (NSScreen?) -> Void = { _ in }
        private var écoute: NSObjectProtocol?
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let écoute { NotificationCenter.default.removeObserver(écoute) }
            écoute = nil
            guard let window else { return }
            change(window.screen)
            écoute = NotificationCenter.default.addObserver(forName: NSWindow.didChangeScreenNotification, object: window, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.change(self?.window?.screen) }
            }
        }
    }
    func makeNSView(context: Context) -> Vue {
        let v = Vue()
        // Au tour suivant : la vue est posée pendant que SwiftUI calcule, et un état ne change pas à ce moment là.
        v.change = { e in Task { @MainActor in if écran != e { écran = e } } }
        return v
    }
    func updateNSView(_ v: Vue, context: Context) {}
}
