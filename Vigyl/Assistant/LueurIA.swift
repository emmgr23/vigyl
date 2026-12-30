//  LueurIA.swift
//  Vigyl, la lumière qui entoure ce qu'on montre à l'assistant.
//
//  LE BLEU EST DÉJÀ PRIS : c'est la couleur des boutons. Une lumière blanche ne dit qu'une chose,
//  « ceci est pour l'assistant ». Elle fait le tour de l'élément, un trait fin net et un halo flou.
//
//  SUR UN ÉLÉMENT, ELLE N'EXISTE QUE SOUS LA SOURIS : la vue est créée au survol et détruite à la sortie,
//  pour les centaines d'éléments explicables d'une page. Sur le bouton de l'assistant, elle est toujours
//  là, et s'arrête quand la fenêtre n'est visible nulle part.
//
//  POURQUOI DES CALQUES ET PAS DU SWIFTUI, `mesuré` le 29 décembre 2026 : la même lumière, écrite
//  avec `TimelineView` à 30 images par seconde, prenait 25 à 40 % d'un cœur (0,7 % sans elle).
//  Ici, macOS fait tourner le dégradé lui même : Vigyl donne l'animation une fois et ne redessine rien.

import SwiftUI
import AppKit
import QuartzCore

struct LueurIA: NSViewRepresentable {
    /// Le rayon des coins, borné par la forme : 100 sur un onglet donne une pilule.
    var rayon: CGFloat = 8
    /// L'assistant répond sur cet élément : la lumière tourne plus vite et brille plus.
    var répond = false

    func makeNSView(context: Context) -> VueDeLaLueur { VueDeLaLueur() }

    func updateNSView(_ v: VueDeLaLueur, context: Context) {
        v.règle(rayon: rayon, répond: répond, sombre: context.environment.colorScheme == .dark,
                sansMouvement: context.environment.accessibilityReduceMotion)
    }
}

final class VueDeLaLueur: NSView {
    /// La place que prend le halo autour de l'élément : trois fois son flou.
    private static let marge: CGFloat = 15
    /// Un carré de 100, étiré aux dimensions de l'élément : sans cela, sur une ligne de 600 points par
    /// 30, la lumière passerait presque tout son temps sur les petits côtés.
    private static let côté: CGFloat = 100

    private let fond = CAShapeLayer()
    /// Deux fois la même lumière : à travers le halo, à travers le trait.
    private let halo = CALayer(), trait = CALayer()
    private let formeDuHalo = CALayer(), formeDuTrait = CAShapeLayer()
    private let étireurs = [CALayer(), CALayer()]
    private let lumières = [CAGradientLayer(), CAGradientLayer()]

    private var rayon: CGFloat = 8
    private var réglage: (répond: Bool, sombre: Bool, sansMouvement: Bool)?

    override var isFlipped: Bool { true }
    /// Elle éclaire, elle ne reçoit rien : ni clic, ni survol, ni clic droit.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        clipsToBounds = false
        setAccessibilityElement(false)
        layer?.addSublayer(fond)
        for (i, porte) in [halo, trait].enumerated() {
            let l = lumières[i]
            l.type = .conic
            l.startPoint = CGPoint(x: 0.5, y: 0.5)
            l.endPoint = CGPoint(x: 1, y: 0.5)
            // Racine de deux, et un peu : le carré couvre encore ses coins quand il tourne.
            l.bounds = CGRect(x: 0, y: 0, width: Self.côté * 1.45, height: Self.côté * 1.45)
            étireurs[i].bounds = CGRect(x: 0, y: 0, width: Self.côté, height: Self.côté)
            l.position = CGPoint(x: Self.côté / 2, y: Self.côté / 2)
            étireurs[i].addSublayer(l)
            porte.addSublayer(étireurs[i])
            layer?.addSublayer(porte)
        }
        // Une ombre sans objet : le halo est le flou d'un trait de 3 points, sans le trait. 5 points de
        // flou ; au delà de 6, il salit la ligne voisine.
        formeDuHalo.shadowColor = .black
        formeDuHalo.shadowOpacity = 1
        formeDuHalo.shadowOffset = .zero
        formeDuHalo.shadowRadius = 5
        halo.mask = formeDuHalo
        formeDuTrait.fillColor = nil
        formeDuTrait.strokeColor = .black
        formeDuTrait.lineWidth = 1
        trait.mask = formeDuTrait
    }

    @available(*, unavailable) required init?(coder: NSCoder) { nil }

    func règle(rayon: CGFloat, répond: Bool, sombre: Bool, sansMouvement: Bool) {
        if rayon != self.rayon { self.rayon = rayon; needsLayout = true }
        if let r = réglage, r == (répond, sombre, sansMouvement) { return }
        réglage = (répond, sombre, sansMouvement)
        // Sans ça, macOS ajoute son propre fondu de 0,25 s à chaque réglage, par dessus le tour.
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        let teintes = sombre ? Self.surNuit : Self.surJour
        for l in lumières {
            l.colors = teintes.map(\.0.cgColor)
            l.locations = teintes.map { NSNumber(value: $0.1) }
        }
        fond.fillColor = sombre ? NSColor.white.withAlphaComponent(0.055).cgColor : NSColor(srgbRed: 0.45, green: 0.42, blue: 0.95, alpha: 0.06).cgColor
        halo.opacity = répond ? 1 : 0.8
        tourne()
    }

    /// Un tour en 5 s au survol : assez lent pour ne pas attirer l'œil pendant qu'on lit. 2,4 s pendant
    /// une réponse : on voit qu'il travaille.
    private func tourne() {
        guard let r = réglage else { return }
        let durée = r.répond ? 2.4 : 5.0
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        // Où elle en est, pour changer d'allure sans sauter ; au départ, en haut à gauche.
        let ici = (lumières[0].presentation()?.value(forKeyPath: "transform.rotation.z") as? Double).flatMap { $0 == 0 ? nil : $0 } ?? 2.4
        for l in lumières {
            l.removeAnimation(forKey: "tour")
            // Mouvement réduit dans les réglages du Mac : la lumière reste posée, sans tourner.
            l.setValue(ici, forKeyPath: "transform.rotation.z")
            guard !r.sansMouvement, visible else { continue }
            let a = CABasicAnimation(keyPath: "transform.rotation.z")
            a.fromValue = ici
            a.toValue = ici + 2 * .pi
            a.duration = durée
            a.repeatCount = .infinity
            // 30 images par seconde suffisent à un tour de 5 s, et coûtent moitié moins que 60.
            a.preferredFrameRateRange = CAFrameRateRange(minimum: 24, maximum: 30, preferred: 30)
            l.add(a, forKey: "tour")
        }
    }

    /// Une vue retirée puis remise dans une fenêtre perd ses animations : elles repartent ici.
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if let o = occlusion { NotificationCenter.default.removeObserver(o); occlusion = nil }
        guard let window else { return }
        occlusion = NotificationCenter.default.addObserver(forName: NSWindow.didChangeOcclusionStateNotification, object: window, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.regardeLaFenêtre() }
        }
        visible = window.occlusionState.contains(.visible)
        tourne()
    }

    /// Fenêtre cachée, réduite ou sur un autre bureau : rien à éclairer, rien ne tourne.
    private var visible = true
    private var occlusion: (any NSObjectProtocol)?
    private func regardeLaFenêtre() {
        let v = window?.occlusionState.contains(.visible) ?? false
        guard v != visible else { return }
        visible = v
        tourne()
    }
    isolated deinit { if let occlusion { NotificationCenter.default.removeObserver(occlusion) } }

    override func layout() {
        super.layout()
        guard bounds.width > 1, bounds.height > 1 else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        let r = min(rayon, bounds.height / 2, bounds.width / 2)
        let plein = Self.arrondi(bounds, r)
        fond.frame = bounds
        fond.path = plein
        let large = bounds.insetBy(dx: -Self.marge, dy: -Self.marge)
        // Les masques gardent les coordonnées de la vue : les porteurs ont la même origine qu'elle.
        for (i, porte) in [halo, trait].enumerated() {
            porte.frame = bounds
            étireurs[i].position = CGPoint(x: bounds.midX, y: bounds.midY)
            étireurs[i].transform = CATransform3DMakeScale(large.width / Self.côté, large.height / Self.côté, 1)
        }
        formeDuHalo.frame = bounds
        formeDuHalo.shadowPath = plein.copy(strokingWithWidth: 3, lineCap: .round, lineJoin: .round, miterLimit: 10)
        formeDuTrait.frame = bounds
        // Un demi point en dedans : le trait d'un point tombe juste sur les pixels.
        formeDuTrait.path = Self.arrondi(bounds.insetBy(dx: 0.5, dy: 0.5), max(0, r - 0.5))
        let échelle = window?.backingScaleFactor ?? 2
        for c in [fond, formeDuTrait, formeDuHalo] { c.contentsScale = échelle }
    }

    /// Les coins continus de macOS, les mêmes que ceux des boutons autour.
    private static func arrondi(_ r: CGRect, _ rayon: CGFloat) -> CGPath {
        RoundedRectangle(cornerRadius: rayon, style: .continuous).path(in: r).cgPath
    }

    private static func teinte(_ r: Double, _ v: Double, _ b: Double, _ a: Double = 1) -> NSColor { NSColor(srgbRed: r, green: v, blue: b, alpha: a) }

    /// SUR FOND SOMBRE, DU BLANC. Une crête blanche, une plus faible en face, à peine teintées sur leurs
    /// bords (glace et lilas), et un fond de 20 % pour que le contour reste entier entre les deux.
    private static let surNuit: [(NSColor, Double)] = [
        (teinte(1, 1, 1, 0.20), 0), (teinte(0.74, 0.87, 1, 0.70), 0.14), (teinte(1, 1, 1), 0.24),
        (teinte(0.89, 0.80, 1, 0.70), 0.34), (teinte(1, 1, 1, 0.20), 0.50), (teinte(1, 1, 1, 0.60), 0.74), (teinte(1, 1, 1, 0.20), 1),
    ]

    /// SUR FOND CLAIR, LE BLANC NE SE VOIT PAS : les mêmes teintes, assez denses pour se lire.
    private static let surJour: [(NSColor, Double)] = [
        (teinte(0.55, 0.56, 0.92, 0.40), 0), (teinte(0.30, 0.62, 0.98, 0.85), 0.14), (teinte(0.45, 0.40, 0.96), 0.24),
        (teinte(0.78, 0.42, 0.92, 0.85), 0.34), (teinte(0.55, 0.56, 0.92, 0.40), 0.50), (teinte(0.50, 0.50, 0.95, 0.70), 0.74), (teinte(0.55, 0.56, 0.92, 0.40), 1),
    ]
}
