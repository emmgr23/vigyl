//  DefilementDiscret.swift
//  Vigyl

import AppKit
import SwiftUI

@MainActor enum DéfilementDiscret {
    /// 0,4 : le gris clair de macOS tombe à un quart de blanc environ sur le fond sombre, assez pour savoir où l'on est dans la page.
    static let opacité: CGFloat = 0.4

    /// Vigyl demande la barre qui se superpose à la page et s'efface, celle d'un trackpad. Le domaine des arguments ne vit que le
    /// temps de ce lancement : rien n'est écrit dans les réglages du Mac ni dans ceux de Vigyl.
    static func pose() {
        let d = UserDefaults.standard
        d.setVolatileDomain(d.volatileDomain(forName: UserDefaults.argumentDomain).merging(["AppleShowScrollBars": "WhenScrolling"]) { $1 }, forName: UserDefaults.argumentDomain)

        // SwiftUI ne donne aucun réglage de la couleur : chaque barre s'éclaircit en arrivant dans sa fenêtre, une fois.
        let quand = #selector(NSView.viewDidMoveToWindow)
        guard let méthode = class_getInstanceMethod(NSScroller.self, quand) else { return }
        typealias Appel = @convention(c) (NSScroller, Selector) -> Void
        let origine = unsafeBitCast(method_getImplementation(méthode), to: Appel.self)
        let neuve: @convention(block) (NSScroller) -> Void = { b in
            origine(b, quand)
            if b.window != nil { b.alphaValue = opacité }
        }
        // `class_replaceMethod` ajoute la méthode à NSScroller seul quand elle vient de NSView : les autres vues n'y passent pas.
        class_replaceMethod(NSScroller.self, quand, imp_implementationWithBlock(neuve), method_getTypeEncoding(méthode))
    }
}
