//  VueWidgets.swift
//  Vigyl
//
//  Le même dessin sert trois fois : l'étiquette (`ÉtiquetteDeWidget`) dans la barre virtuelle,
//  dans la vraie barre (rendue en image modèle) et sur la carte ; le panneau (`DétailDeWidget`)
//  au clic dans la vraie barre et ici, sous la barre virtuelle, pour le widget choisi.

import AppKit
import SwiftUI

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
    private var c1: Color? { widgets.couleur(widget, 1).couleur }

    @ViewBuilder private var contenu: some View {
        switch widget {
        case .processeur: Self.étiquetteEtValeur("CPU", widgets.processeur.map(Self.pc) ?? "…", c0, c1)
        case .gpu: Self.étiquetteEtValeur("GPU", widgets.gpu.map(Self.pc) ?? "…", c0, c1)
        case .mémoire: Self.étiquetteEtValeur("MEM", Self.partMémoire(widgets).map { "\($0)%" } ?? "…", c0, c1)
        case .disque:
            let utilisé = zip2(widgets.disqueTotal, widgets.disqueLibre).map { Octets.lisible(Int(clamping: $0 - $1)) } ?? "…"
            let libre = widgets.disqueLibre.map { Octets.lisible(Int(clamping: $0)) } ?? "…"
            // Le gabarit du disque est sa propre valeur, chiffres changés en 8 : la place bouge
            // lentement, la largeur ne change qu'avec le nombre de chiffres ou l'unité.
            Self.deuxLignes("U " + utilisé, "F " + libre,
                            gabarit: Self.enHuit("U " + (utilisé.count >= libre.count ? utilisé : libre)), c0, c1)
        case .réseau:
            Self.deuxLignes("↑ " + (widgets.envoi.map { Octets.débit($0) + "/s" } ?? "…"),
                            "↓ " + (widgets.réception.map { Octets.débit($0) + "/s" } ?? "…"),
                            gabarit: "↑ 888 KB/s", c0, c1)
        case .chaleur: Self.icôneEtTexte("thermometer.medium", Self.motChaleur(widgets.chaleur, court: true), gabarit: nil, c0, c1)
        case .batterie:
            Self.icôneEtTexte(widgets.batterie?.enCharge == true ? "battery.100percent.bolt" : "battery.75percent",
                              widgets.batterie.map { "\($0.pourCent)%" } ?? "…", gabarit: "100%", c0, c1)
        case .uptime: Self.icôneEtTexte("power", Self.durée(depuis: SignauxPerformance.démarrage()), gabarit: "88 h 88 min", c0, c1)
        case .coupés: Self.icôneEtTexte("hand.raised.fill", Nombre.lisible(vigie.coupésAujourdhui), gabarit: "88 888", c0, c1)
        case .premièresParoles: Self.icôneEtTexte("quote.bubble", "\(vigie.nombreDePremièresParolesAujourdhui)", gabarit: "888", c0, c1)
        case .portefeuilles:
            let c = vigie.coffre
            let gardées = c?.apps.filter { $0.gardéeDepuis != nil }.count ?? 0
            let àVérifier = (c?.navigateurs.flatMap(\.extensions) ?? []).filter { $0.verdict != .officielle && $0.verdict != .reconnue }.count
            Self.icôneEtTexte("bitcoinsign.circle", àVérifier > 0 ? "\(gardées) · \(àVérifier)" : "\(gardées)", gabarit: "88 · 88", c0, c1)
        }
    }

    // Les trois formes d'iStat Menus, aux mêmes tailles : 8 et 12,5 points pour l'étiquette et la
    // valeur, 9,5 points sur deux lignes.
    static func étiquetteEtValeur(_ é: String, _ v: String, _ c0: Color?, _ c1: Color?) -> some View {
        VStack(alignment: .center, spacing: -2) {
            Text(verbatim: é).font(.system(size: 8, weight: .bold)).foregroundStyle(teinte(c0))
            stable(v, gabarit: "88%", calé: .center).font(.system(size: 12.5, weight: .semibold).monospacedDigit()).foregroundStyle(teinte(c1))
        }
    }
    static func deuxLignes(_ a: String, _ b: String, gabarit: String, _ c0: Color?, _ c1: Color?) -> some View {
        VStack(alignment: .leading, spacing: -1) {
            stable(a, gabarit: gabarit).foregroundStyle(teinte(c0))
            stable(b, gabarit: gabarit).foregroundStyle(teinte(c1))
        }
        .font(.system(size: 9.5, weight: .semibold).monospacedDigit())
    }
    static func icôneEtTexte(_ s: String, _ t: String, gabarit: String?, _ c0: Color?, _ c1: Color?) -> some View {
        HStack(spacing: 4) {
            Image(systemName: s).font(.system(size: 12, weight: .semibold)).foregroundStyle(teinte(c0))
            stable(t, gabarit: gabarit ?? t).font(.system(size: 12.5, weight: .semibold).monospacedDigit()).foregroundStyle(teinte(c1))
        }
    }

    /// Les chiffres changés en 8, le plus large des chiffres : « 1,64 TB » donne « 8,88 TB ».
    static func enHuit(_ t: String) -> String {
        String(t.map { $0.isNumber ? "8" : $0 })
    }

    /// Le texte, calé (à gauche par défaut) dans la largeur de son gabarit. Plus long que le gabarit (« 100% »,
    /// « 12,3 MB/s »), il se tasse jusqu'à 70 % de sa taille pour y tenir : la largeur ne bouge
    /// jamais, et la place réservée reste celle des valeurs courantes.
    static func stable(_ texte: String, gabarit: String, calé: Alignment = .leading) -> some View {
        Text(verbatim: gabarit).hidden()
            .overlay(alignment: calé) {
                Text(verbatim: texte).lineLimit(1).minimumScaleFactor(0.7)
            }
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
        case .gpu:
            GrandChiffre(valeur: widgets.gpu.map(ÉtiquetteDeWidget.pc) ?? "…", légende: String(localized: "Processeur graphique occupé", comment: "Widget GPU"), couleur: Thème.violet)
            PetiteCourbe(valeurs: widgets.courbeGPU, couleur: Thème.violet).frame(height: 40)
            Note(texte: String(localized: "Les deux dernières minutes, une lecture toutes les 2 secondes.", comment: "Widget de la barre de menus"))
            DétailGPUParApp()
        case .chaleur:
            GrandChiffre(valeur: ÉtiquetteDeWidget.motChaleur(widgets.chaleur), légende: String(localized: "État thermique donné par macOS", comment: "Widget Chaleur"), couleur: widgets.chaleur.rawValue >= 2 ? Thème.orange : Thème.vert)
            Note(texte: widgets.chaleur.rawValue >= 2
                 ? String(localized: "macOS réduit les performances pour refroidir le Mac.", comment: "Widget Chaleur")
                 : String(localized: "macOS ne réduit pas les performances pour refroidir. Il donne un état, pas une température.", comment: "Widget Chaleur"))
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
            GrandChiffre(valeur: Nombre.lisible(vigie.coupésAujourdhui), légende: String(localized: "Flux coupés par tes règles depuis minuit", comment: "Widget de la barre de menus"), couleur: Thème.rouge)
            Note(texte: String(localized: "\(vigie.règlesNarc.applicationsBloquées.count) applications bloquées par toi.", comment: "Widget de la barre de menus ; accordé au pluriel par le catalogue"))
        case .premièresParoles:
            GrandChiffre(valeur: "\(vigie.nombreDePremièresParolesAujourdhui)", légende: String(localized: "Apps qui ont parlé pour la première fois aujourd'hui", comment: "Widget de la barre de menus"), couleur: Thème.ambre)
            Note(texte: String(localized: "Elles sont marquées « 1re fois » dans la rubrique Réseau.", comment: "Widget de la barre de menus"))
        case .portefeuilles:
            let c = vigie.coffre
            let gardées = c?.apps.filter { $0.gardéeDepuis != nil }.count ?? 0
            let àVérifier = (c?.navigateurs.flatMap(\.extensions) ?? []).filter { $0.verdict != .officielle && $0.verdict != .reconnue }.count
            HStack {
                GrandChiffre(valeur: "\(gardées)", légende: String(localized: "Sous garde", comment: "Widget Portefeuilles"), couleur: Thème.vert)
                GrandChiffre(valeur: "\(àVérifier)", légende: String(localized: "Extensions à vérifier", comment: "Widget Portefeuilles"), couleur: àVérifier > 0 ? Thème.orange : Thème.vert)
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
                Text(verbatim: "\(Int((part * 100).rounded()))%").font(.system(size: 14, weight: .semibold).monospacedDigit())
            }
            .frame(width: 60, height: 60)
            VStack(alignment: .leading, spacing: 3) {
                Text("\(Octets.lisible(Int(libre))) libres").font(.system(size: 18, weight: .semibold))
                Text("\(Octets.lisible(Int(total - libre))) utilisés sur \(Octets.lisible(Int(total)))").font(.system(size: 12.5)).foregroundStyle(Thème.texteSecondaire)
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
                         légende: String(localized: "Utilisée · \(Octets.lisible(Int(clamping: widgets.mémoireUtilisée ?? 0))) sur \(Octets.lisible(Int(clamping: total)))", comment: "Widget Mémoire"),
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
                    LigneApp(nom: g.nom, cheminPaquet: g.cheminPaquet, valeur: Octets.lisible(Int(clamping: g.octets)),
                             geste: String(localized: "Éteindre", comment: "Panneau de la barre, geste"), symbole: "power.circle",
                             aide: String(localized: "Éteindre tous les iPhone et iPad simulés, ceux du Simulateur et ceux des aperçus d'Xcode. Clique une seconde fois pour confirmer.", comment: "Panneau de la barre, aide"),
                             agit: { Task { await lecture.mémoire.éteintLesSimulateurs(g) } })
                } else {
                    LigneApp(nom: g.nom, cheminPaquet: g.cheminPaquet, valeur: Octets.lisible(Int(clamping: g.octets)),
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
    /// Le widget dont le panneau s'affiche sous la barre virtuelle.
    @State private var choisi: WidgetDeBarre = .réseau
    @State private var survolDeLaBarre = false
    /// Le widget dont le réglage des couleurs est ouvert.
    @State private var couleursDe: WidgetDeBarre?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Widgets").font(.system(size: 30, weight: .semibold)).foregroundStyle(Thème.texte)
                    Text("Ce que Vigyl met dans ta barre de menus. Glisse un widget dans la barre pour l'ajouter, hors de la barre pour le retirer, sur un autre pour le placer avant lui. Dans la vraie barre, clique un widget pour son détail, clique ailleurs pour le fermer. Un clic droit ouvre le menu, avec Nettoyer.")
                        .font(.system(size: 15)).foregroundStyle(Thème.texteSecondaire)
                        .fixedSize(horizontal: false, vertical: true)
                }
                HStack(alignment: .top, spacing: 24) {
                    VStack(alignment: .leading, spacing: 26) {
                        barreVirtuelle
                        bibliothèque(.système, titre: String(localized: "Système", comment: "Rubrique Widgets"),
                                     précision: String(localized: "ce que montre iStat Menus, lu par Vigyl", comment: "Rubrique Widgets"))
                        bibliothèque(.vigyl, titre: "Vigyl", précision: String(localized: "ce que seul Vigyl sait", comment: "Rubrique Widgets"))
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    VStack(alignment: .leading, spacing: 10) {
                        ÉtiquetteDeSection(titre: String(localized: "Au clic", comment: "Rubrique Widgets"),
                                           précision: choisi.titre)
                        DétailDeWidget(widget: choisi)
                            .id(choisi)
                            .background(Thème.carte, in: .rect(cornerRadius: 14, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Thème.liseréFort))
                        Text("Clique un widget de la barre, ou « Voir le panneau » sur une carte, pour voir le sien.")
                            .font(.system(size: 12)).foregroundStyle(Thème.texteTertiaire)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(width: 380)
                }
            }
            .padding(28)
            .frame(maxWidth: 1440, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
    }

    // MARK: La barre virtuelle

    private var barreVirtuelle: some View {
        VStack(alignment: .leading, spacing: 10) {
            ÉtiquetteDeSection(titre: String(localized: "Ta barre de menus", comment: "Rubrique Widgets"),
                               précision: String(localized: "le côté droit de la vraie barre, dans le même ordre", comment: "Rubrique Widgets"))
            ZStack(alignment: .top) {
                LinearGradient(colors: [Color(red: 0.23, green: 0.37, blue: 0.70), Color(red: 0.36, green: 0.23, blue: 0.56), Color(red: 0.11, green: 0.12, blue: 0.20)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                HStack(spacing: 4) {
                    Image(systemName: "apple.logo").font(.system(size: 14))
                    Text(verbatim: "Vigyl").font(.system(size: 13, weight: .bold)).padding(.leading, 10)
                    Spacer(minLength: 20)
                    Image(systemName: "eye").font(.system(size: 13, weight: .semibold)).padding(.leading, 7)
                        // Groupé avec les widgets, l'œil suit le même écart qu'eux (4 : celui de la rangée).
                        .padding(.trailing, widgets.avecLŒil ? écartVirtuel - 4 : 7)
                        .help("L'œil de Vigyl, toujours dans la barre")
                    HStack(spacing: écartVirtuel) {
                    ForEach(widgets.placés) { w in
                        Button { choisi = w } label: {
                            ÉtiquetteDeWidget(widget: w, widgets: widgets, vigie: vigie)
                                .background {
                                    RoundedRectangle(cornerRadius: 5).fill(choisi == w ? Color.white.opacity(0.22) : .clear).padding(.horizontal, -3)
                                }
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
                    .padding(.trailing, 6)
                    // La place de dépôt au bout de la barre.
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(Color.white.opacity(survolDeLaBarre ? 0.9 : 0.45), style: StrokeStyle(lineWidth: 1.2, dash: [4, 3]))
                        .background(Color.white.opacity(survolDeLaBarre ? 0.18 : 0.06), in: .rect(cornerRadius: 6))
                        .frame(width: 64, height: 22)
                        .dropDestination(for: String.self) { ids, _ in
                            guard let id = ids.first, let glissé = WidgetDeBarre(rawValue: id) else { return false }
                            withAnimation(.snappy) { widgets.place(glissé) }
                            return true
                        } isTargeted: { survolDeLaBarre = $0 }
                    HStack(spacing: 14) {
                        Image(systemName: "wifi")
                        Image(systemName: "switch.2")
                        Text(Date.now.formatted(date: .omitted, time: .shortened)).font(.system(size: 13, weight: .medium))
                    }
                    .font(.system(size: 14))
                    .padding(.leading, 10)
                }
                .foregroundStyle(.white)
                .environment(\.colorScheme, .dark)
                .padding(.horizontal, 14)
                .frame(height: 30)
                .background(.black.opacity(0.28))
            }
            .frame(height: 120)
            .clipShape(.rect(cornerRadius: Thème.rayon, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Thème.rayon, style: .continuous).strokeBorder(Thème.liseré))
            HStack(spacing: 18) {
                Label(String(localized: "\(widgets.placés.count) widgets dans la barre", comment: "Rubrique Widgets ; accordé au pluriel par le catalogue"), systemImage: "menubar.rectangle")
                Label(String(localized: "Relu toutes les 2 s, sans aucun privilège", comment: "Rubrique Widgets"), systemImage: "clock")
                Spacer()
                Button(String(localized: "Revenir à la barre par défaut", comment: "Rubrique Widgets")) { withAnimation(.snappy) { widgets.remetParDéfaut() } }
                    .buttonStyle(.neutre)
            }
            .font(.system(size: 13)).foregroundStyle(Thème.texteTertiaire)
            réglagesDeLaBarre
        }
    }

    private var écartVirtuel: CGFloat { widgets.regroupés ? CGFloat(widgets.écartDesImages) : 8 + CGFloat(widgets.espacement) }

    private var réglagesDeLaBarre: some View {
        VStack(alignment: .leading, spacing: 12) {
            Toggle(isOn: Binding(get: { widgets.regroupés }, set: { v in withAnimation(.snappy) { widgets.regroupe(v) } })) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Regrouper en un seul élément").font(.system(size: 13.5, weight: .medium)).foregroundStyle(Thème.texte)
                    Text(widgets.regroupés
                         ? "L'écart entre les widgets est celui du curseur : à 0, ils se touchent. ⌘ glisser déplace le groupe entier ; un clic ouvre le panneau du widget sous la souris."
                         : "Un élément par widget, que ⌘ glisser range un par un. Entre deux éléments, macOS garde son propre écart, qu'aucune app ne règle : pour coller les widgets, regroupe les.")
                        .font(.system(size: 12)).foregroundStyle(Thème.texteTertiaire)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .toggleStyle(.switch)
            if widgets.regroupés {
                Toggle(isOn: Binding(get: { widgets.œilGroupé }, set: { v in withAnimation(.snappy) { widgets.groupeLŒil(v) } })) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Avec l'œil de Vigyl").font(.system(size: 13.5, weight: .medium)).foregroundStyle(Thème.texte)
                        Text("L'œil se place à gauche des widgets, dans le même élément. Un clic sur l'œil ouvre toujours son panneau.")
                            .font(.system(size: 12)).foregroundStyle(Thème.texteTertiaire)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .toggleStyle(.switch)
            }
            HStack(spacing: 12) {
                Text("Espacement").font(.system(size: 13.5, weight: .medium)).foregroundStyle(Thème.texte)
                Slider(value: Binding(get: { widgets.espacement }, set: { widgets.espace($0) }), in: Widgets.espacements)
                    .controlSize(.small)
                Text(verbatim: "\(widgets.espacement.formatted(.number.precision(.fractionLength(0...1)).locale(Langue.locale))) pt").font(.system(size: 12.5).monospacedDigit()).foregroundStyle(Thème.texteSecondaire)
                    .frame(width: 40, alignment: .trailing)
                Button(String(localized: "Par défaut", comment: "Rubrique Widgets, espacement")) { widgets.espace(widgets.espacementParDéfaut) }
                    .buttonStyle(.neutrePetit)
                    .disabled(widgets.espacement == widgets.espacementParDéfaut)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .surfaceDeCarte()
    }

    // MARK: La bibliothèque

    private func bibliothèque(_ groupe: WidgetDeBarre.Groupe, titre: String, précision: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            ÉtiquetteDeSection(titre: titre, précision: précision)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 270), spacing: 14, alignment: .top)], spacing: 14) {
                ForEach(WidgetDeBarre.allCases.filter { $0.groupe == groupe }) { w in carte(w) }
            }
        }
        // Lâcher un widget de la barre sur la bibliothèque le retire de la barre.
        .dropDestination(for: String.self) { ids, _ in
            guard let id = ids.first, let w = WidgetDeBarre(rawValue: id), widgets.placés.contains(w) else { return false }
            withAnimation(.snappy) { widgets.retire(w) }
            return true
        }
    }

    private func boutonsDeCarte(_ w: WidgetDeBarre, placé: Bool, compact: Bool) -> some View {
        HStack(spacing: 8) {
            Button(placé ? String(localized: "Retirer", comment: "Rubrique Widgets") : String(localized: "Ajouter", comment: "Rubrique Widgets")) {
                withAnimation(.snappy) { if placé { widgets.retire(w) } else { widgets.place(w) } }
            }
            .buttonStyle(.neutrePetit).fixedSize()
            if compact {
                Button { choisi = w } label: { Image(systemName: "rectangle.on.rectangle") }
                    .buttonStyle(.neutrePetit).fixedSize()
                    .help(String(localized: "Voir le panneau", comment: "Rubrique Widgets"))
            } else {
                Button(String(localized: "Voir le panneau", comment: "Rubrique Widgets")) { choisi = w }
                    .buttonStyle(.neutrePetit).fixedSize()
            }
            Spacer(minLength: 8)
            Button { couleursDe = w } label: { PastillesDeCouleur(widget: w) }
                .buttonStyle(.plain).fixedSize()
                .help(String(localized: "Couleurs de \(w.titre)", comment: "Rubrique Widgets"))
        }
    }

    private func carte(_ w: WidgetDeBarre) -> some View {
        let placé = widgets.placés.contains(w)
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                ÉtiquetteDeWidget(widget: w, widgets: widgets, vigie: vigie)
                    .foregroundStyle(.white)
                    .environment(\.colorScheme, .dark)
                    .padding(.horizontal, 8).frame(height: 30)
                    .background(Color(white: 0.13), in: .rect(cornerRadius: 7))
                    .draggable(w.rawValue)
                Spacer()
                if placé {
                    PointDÉtat(texte: String(localized: "Dans la barre", comment: "Rubrique Widgets"), couleur: Thème.vert)
                }
            }
            Text(w.titre).font(.system(size: 15, weight: .semibold)).foregroundStyle(Thème.texte).lineLimit(1)
            // Deux lignes réservées : toutes les cartes d'une rangée ont la même hauteur.
            Text(w.phrase).font(.system(size: 12.5)).foregroundStyle(Thème.texteSecondaire)
                .lineLimit(2, reservesSpace: true)
                .frame(maxWidth: .infinity, alignment: .topLeading)
            // Les libellés entiers s'ils tiennent, sinon « Voir le panneau » devient une icône :
            // un bouton ne passe jamais sur deux lignes.
            ViewThatFits(in: .horizontal) {
                boutonsDeCarte(w, placé: placé, compact: false)
                boutonsDeCarte(w, placé: placé, compact: true)
            }
            // La flèche vers la palette, au bout droit de la rangée (9/10 de sa largeur).
            .popover(isPresented: Binding(get: { couleursDe == w }, set: { if !$0 { couleursDe = nil } }),
                     attachmentAnchor: .point(UnitPoint(x: 0.92, y: 0.5)), arrowEdge: .bottom) {
                RéglageDesCouleurs(widget: w)
            }
        }
        .padding(14)
        .surfaceDeCarte()
        .overlay(RoundedRectangle(cornerRadius: Thème.rayon, style: .continuous)
            .strokeBorder(placé ? Thème.vert.opacity(0.25) : .clear, lineWidth: 1))
    }
}

// MARK: - Les couleurs d'un widget

/// Les deux couleurs du widget, en deux demi pastilles : le bouton qui ouvre leur réglage.
private struct PastillesDeCouleur: View {
    let widget: WidgetDeBarre
    @Environment(Widgets.self) private var widgets

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: "paintpalette").font(.system(size: 12))
            HStack(spacing: -4) {
                Pastille(couleur: widgets.couleur(widget, 0), côté: 13)
                Pastille(couleur: widgets.couleur(widget, 1), côté: 13)
            }
        }
        .foregroundStyle(Thème.texteSecondaire)
        .padding(.horizontal, 8).frame(height: 24)
        .surfaceDeChamp(rayon: 7)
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

private struct RéglageDesCouleurs: View {
    let widget: WidgetDeBarre
    @Environment(Widgets.self) private var widgets
    @Environment(Vigie.self) private var vigie

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Couleurs de \(widget.titre)").font(.system(size: 14, weight: .semibold)).foregroundStyle(Thème.texte)
            ÉtiquetteDeWidget(widget: widget, widgets: widgets, vigie: vigie)
                .environment(\.colorScheme, .dark)
                .padding(.horizontal, 12).frame(height: 32)
                .frame(maxWidth: .infinity)
                .background(Color(white: 0.13), in: .rect(cornerRadius: 8, style: .continuous))
            ForEach(Array(widget.parties.enumerated()), id: \.offset) { i, nom in
                VStack(alignment: .leading, spacing: 7) {
                    Text(nom).font(.system(size: 12, weight: .medium)).foregroundStyle(Thème.texteSecondaire)
                    HStack(spacing: 6) {
                        ForEach(CouleurDeWidget.allCases) { c in
                            let choisie = widgets.couleur(widget, i) == c
                            Button { widgets.colore(widget, i, en: c) } label: {
                                Pastille(couleur: c, côté: 18)
                                    .padding(2)
                                    .overlay(Circle().strokeBorder(choisie ? Thème.texte : .clear, lineWidth: 1.5))
                            }
                            .buttonStyle(.plain)
                            .help(c.nom)
                        }
                    }
                }
            }
            Text("Comme la barre : blanc sur une barre sombre, noir sur une claire.")
                .font(.system(size: 11.5)).foregroundStyle(Thème.texteTertiaire)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(width: 284)
        .padding(20)
    }
}
