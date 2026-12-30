//  MontreMoi.swift
//  Vigyl
//
//  LA PAGE RESTE VIVANTE. L'ombre et la lumière ne prennent aucun clic : on peut faire le geste pour de vrai pendant qu'il est
//  montré. Le guide, lui, ne clique jamais à la place de quelqu'un.

import AppKit
import SwiftUI

// MARK: - Les repères

/// UN REPÈRE EST UNE VUE VIDE POSÉE DERRIÈRE UN ÉLÉMENT, et rien d'autre : elle ne mesure rien, ne prévient personne, et le guide
/// lui demande sa place quand il en a besoin. Les préférences de SwiftUI auraient fait calculer toutes les places, tout le temps.
private struct Repère: NSViewRepresentable {
    let id: String
    func makeNSView(context: Context) -> VueRepère { VueRepère(id: id) }
    func updateNSView(_ v: VueRepère, context: Context) { v.id = id }
}

final class VueRepère: NSView {
    #if DEBUG
    var identité: String { id }
    #endif
    fileprivate var id: String { didSet { if id != oldValue { Repères.partagé.oublie(self, oldValue); Repères.partagé.retiens(self, id) } } }
    fileprivate init(id: String) {
        self.id = id
        super.init(frame: .zero)
        setAccessibilityElement(false)
        Repères.partagé.retiens(self, id)
    }
    @available(*, unavailable) required init?(coder: NSCoder) { nil }
    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    /// Ce qu'on en voit. `visibleRect` déborde de la vue quand elle ne coupe pas son contenu, ce qui est le défaut depuis
    /// macOS 14 : mesuré le 29 décembre 2026, 1 408 points de large pour un sélecteur de 260.
    var vu: NSRect { visibleRect.intersection(bounds) }
}

@MainActor final class Repères {
    static let partagé = Repères()
    private struct Faible { weak var vue: VueRepère? }
    private var vues: [String: [Faible]] = [:]

    fileprivate func retiens(_ v: VueRepère, _ id: String) {
        vues[id] = (vues[id] ?? []).filter { $0.vue != nil } + [Faible(vue: v)]
    }
    fileprivate func oublie(_ v: VueRepère, _ id: String) { vues[id]?.removeAll { $0.vue === v || $0.vue == nil } }

    /// La première vue de ce nom, dans cette fenêtre, qui occupe de la place. Dans une liste, celle du haut.
    func vue(_ id: String, dans fenêtre: NSWindow?) -> VueRepère? {
        guard let fenêtre else { return nil }
        return (vues[id] ?? []).compactMap(\.vue)
            .filter { $0.window === fenêtre && !$0.isHiddenOrHasHiddenAncestor && $0.bounds.width > 4 && $0.bounds.height > 4 }
            .max { $0.convert($0.bounds, to: nil).maxY < $1.convert($1.bounds, to: nil).maxY }
    }
}

extension View {
    /// Donne un nom à cet élément pour que le guide puisse l'éclairer. Nil : rien n'est posé.
    @ViewBuilder func repère(_ id: String?) -> some View {
        if let id { background(Repère(id: id)) } else { self }
    }

    /// Pour ce qui vit dans le panneau de l'assistant, que la couche ne couvre pas : l'élément porte sa lumière.
    func éclairéParLeGuide(_ id: String, rayon: CGFloat) -> some View { repère(id).background { LumièreSurPlace(id: id, rayon: rayon) } }
}

private struct LumièreSurPlace: View {
    let id: String, rayon: CGFloat
    var body: some View { if GuideDeVigyl.partagé.étape?.repère == id { LueurIA(rayon: rayon).padding(-3) } }
}

// MARK: - La couche

/// Posée par dessus toute la fenêtre, et vide tant que rien n'est montré.
struct CoucheDuGuide: View {
    @Environment(Vigie.self) private var vigie
    @Environment(Assistant.self) private var assistant
    @Environment(\.colorScheme) private var schéma
    @Environment(\.accessibilityReduceMotion) private var sansMouvement
    private var guide: GuideDeVigyl { .partagé }
    /// La place du repère dans cette couche. Nil : rien à éclairer, la bulle se met au centre.
    @State private var cadre: CGRect?
    @State private var ancre = AncreDuGuide.Porte()
    @State private var hauteurDeLaBulle: CGFloat = 150
    /// L'endroit est dans le panneau de l'assistant, hors de la couche : il s'éclaire lui même (`éclairéParLeGuide`), et la bulle va à côté.
    @State private var dansLePanneau = false
    /// Ouvert par le guide, donc refermé par lui.
    @State private var panneauOuvertIci = false

    static let largeurDeLaBulle: CGFloat = 372

    var body: some View {
        if let a = guide.enCours, let é = guide.étape {
            GeometryReader { g in
                let trou = cadre.map { $0.insetBy(dx: -6, dy: -6) }
                ZStack(alignment: .topLeading) {
                    AncreDuGuide(porte: ancre)
                    // 58 % en sombre, 34 % en clair : le reste de la page se devine encore.
                    Nuit(trou: trou ?? CGRect(x: g.size.width / 2, y: g.size.height / 2, width: 0, height: 0))
                        .fill(Color.black.opacity(schéma == .dark ? 0.58 : 0.34), style: FillStyle(eoFill: true))
                        .allowsHitTesting(false)
                    if let trou {
                        LueurIA(rayon: Nuit.rayon(trou), répond: false).frame(width: trou.width, height: trou.height)
                            .offset(x: trou.minX, y: trou.minY).allowsHitTesting(false)
                    }
                    bulle(a, é)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { hauteurDeLaBulle = $0 }
                        .offset(place(trou, dans: g.size))
                }
                .animation(sansMouvement ? nil : .snappy(duration: 0.4), value: cadre)
            }
            // Jusqu'en haut de la fenêtre : la barre des rubriques est sous la barre de titre, et elle se montre aussi.
            // En haut seulement : à droite, la marge est celle du panneau de l'assistant, et la couche passerait dessous.
            .ignoresSafeArea(.container, edges: .top)
            .task(id: "\(a.id) \(guide.pas)") { await suis(é) }
            .onExitCommand { guide.termine(vigie) }
            .transition(.opacity)
            .onDisappear {
                if panneauOuvertIci { assistant.ouvert = false; panneauOuvertIci = false }
                (cadre, dansLePanneau) = (nil, false)
            }
        }
    }

    private func bulle(_ a: ArticleDuGuide, _ é: ÉtapeDuGuide) -> some View {
        let dernière = guide.pas + 1 == a.étapes.count
        return VStack(alignment: .leading, spacing: 0) {
            Text("\(guide.pas + 1) sur \(a.étapes.count)").font(.system(size: 12, weight: .medium).monospacedDigit()).foregroundStyle(Thème.texteTertiaire)
            Text(é.texte).font(.system(size: 15.5, weight: .semibold)).foregroundStyle(Thème.texte).lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true).padding(.top, 4)
            HStack {
                Button { guide.termine(vigie) } label: { Text("Retour au guide").font(.system(size: 13)).foregroundStyle(Thème.texteSecondaire).contentShape(.rect) }
                    .buttonStyle(.plain)
                Spacer()
                Button(dernière ? String(localized: "Terminé", comment: "Bouton") : String(localized: "Suivant", comment: "Guide, bouton")) { guide.avance(vigie) }
                    .buttonStyle(.plein).keyboardShortcut(.defaultAction)
            }
            .padding(.top, 16)
        }
        .padding(18)
        .frame(width: Self.largeurDeLaBulle, alignment: .leading)
        .background(Thème.relief, in: .rect(cornerRadius: Thème.rayon, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Thème.rayon, style: .continuous).strokeBorder(Color.primary.opacity(0.16), lineWidth: 1))
        .shadow(color: .black.opacity(0.4), radius: 24, y: 12)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
    }

    /// Dessous s'il y a la place, sinon dessus, sinon dans le bas de l'endroit montré : jamais hors de la fenêtre.
    private func place(_ trou: CGRect?, dans t: CGSize) -> CGSize {
        let l = Self.largeurDeLaBulle, h = hauteurDeLaBulle, écart: CGFloat = 18, bord: CGFloat = 16
        if dansLePanneau { return CGSize(width: max(bord, t.width - l - bord), height: max(bord, t.height - h - bord)) }
        guard let trou else { return CGSize(width: (t.width - l) / 2, height: (t.height - h) / 2) }
        let y = trou.maxY + écart + h + bord <= t.height ? trou.maxY + écart
            : (trou.minY - écart - h >= bord ? trou.minY - écart - h : t.height - h - bord * 2)
        // Du côté où se trouve l'endroit : un bouton de droite a sa bulle à droite.
        let x = trou.midX > t.width / 2 ? trou.maxX - l : trou.minX
        return CGSize(width: min(max(x, bord), max(bord, t.width - l - bord)), height: max(bord, y))
    }

    // MARK: Trouver l'endroit, et le suivre

    private func suis(_ é: ÉtapeDuGuide) async {
        AccessibilityNotification.Announcement(é.texte).post()
        if let r = é.rubrique { vigie.rubriqueDemandée = r.rawValue }
        prépare(é.onglet)
        guard let id = é.repère else { cadre = nil; return }
        // L'onglet de la page : il est toujours là, même quand la page n'a encore rien à montrer.
        let page = é.rubrique.map { "onglet." + ($0.parent ?? $0).rawValue }
        var essais = 0, défilé = false
        while !Task.isCancelled {
            let fenêtre = ancre.vue?.window
            var cible = Repères.partagé.vue(id, dans: fenêtre)
            // 1,5 s (30 essais de 50 ms) : une page met jusqu'à 0,6 s à lire ce qu'elle montre. Ensuite, le plus proche qui existe.
            if cible == nil, essais > 30 { cible = Repères.partagé.vue("onglets", dans: fenêtre) ?? page.flatMap { Repères.partagé.vue($0, dans: fenêtre) } }
            if let cible, let ancreVue = ancre.vue {
                if !défilé { défilé = true; amène(cible) }
                // Ce qui en est visible : une carte plus haute que la fenêtre se montre par ce qu'on en voit.
                var c = ancreVue.convert(cible.vu, from: cible).intersection(ancreVue.bounds.insetBy(dx: 8, dy: 8))
                if c.isNull || c.height < 6 { c = .zero }
                let neuf = c == .zero ? nil : c.integral
                if neuf != cadre { cadre = neuf }
                let panneau = neuf == nil && ancreVue.convert(cible.bounds, from: cible).minX >= ancreVue.bounds.maxX - 1
                if panneau != dansLePanneau { dansLePanneau = panneau }
                #if DEBUG
                guide.témoin = "\(cible.identité)\t\(neuf.map { "\(Int($0.minX)),\(Int($0.minY)),\(Int($0.width)),\(Int($0.height))" } ?? (panneau ? "dans le panneau" : "hors de vue"))"
                #endif
            } else if essais > 30 { cadre = nil }
            essais += 1
            // 50 ms le temps que la page arrive, puis 4 fois par seconde : la lumière suit un défilement ou une fenêtre qu'on tire.
            do { try await Task.sleep(for: .milliseconds(essais < 40 ? 50 : 250)) } catch { return }
        }
    }

    /// Fait défiler la page jusqu'au repère, avec 40 points d'air. Rien ne bouge s'il est déjà entier à l'écran.
    private func amène(_ v: VueRepère) {
        guard v.vu.height + 1 < v.bounds.height else { return }
        v.scrollToVisible(v.bounds.insetBy(dx: 0, dy: v.bounds.height > 400 ? 0 : -40))
    }

    private func prépare(_ o: OngletDuGuide?) {
        guide.onglet = nil
        guard let o else { return }
        let n = Nettoyage.partagé
        switch o {
        case .resume: n.partie = .ensemble
        case .apps: n.partie = .apps
        case .dev: n.partie = .développement
        case .restes: n.partie = .restes
        case .fichiers: n.partie = .fichiers
        case .place: n.partie = .place
        case .assistant: if !assistant.ouvert { assistant.ouvert = true; panneauOuvertIci = true }
        case .oeil: guide.faisClignoterLŒil()
        case .vue, .memoire, .confirmer, .alertes, .technique, .signaler, .idees: guide.onglet = o
        }
    }
}

/// La fenêtre entière, moins l'endroit montré.
private struct Nuit: Shape {
    var trou: CGRect
    var animatableData: AnimatablePair<AnimatablePair<CGFloat, CGFloat>, AnimatablePair<CGFloat, CGFloat>> {
        get { .init(.init(trou.minX, trou.minY), .init(trou.width, trou.height)) }
        set { trou = CGRect(x: newValue.first.first, y: newValue.first.second, width: newValue.second.first, height: newValue.second.second) }
    }
    /// 16 points sur une carte, une pilule sur un bouton : la forme de ce qu'on entoure, à peu près.
    static func rayon(_ r: CGRect) -> CGFloat { r.height > 60 ? 18 : 12 }
    func path(in r: CGRect) -> Path {
        var p = Path(r)
        if trou.width > 1, trou.height > 1 { p.addRoundedRect(in: trou, cornerSize: CGSize(width: Self.rayon(trou), height: Self.rayon(trou)), style: .continuous) }
        return p
    }
}

/// La vue AppKit de la couche : elle dit où est la couche, pour y ramener la place des repères.
private struct AncreDuGuide: NSViewRepresentable {
    final class Porte { weak var vue: NSView? }
    let porte: Porte
    final class Vue: NSView {
        override var isFlipped: Bool { true }
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }
    func makeNSView(context: Context) -> Vue { let v = Vue(); porte.vue = v; return v }
    func updateNSView(_ v: Vue, context: Context) { porte.vue = v }
}
