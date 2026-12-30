//  SigneDIcône.swift
//  Vigyl
//
//  Le petit dessin d'une icône de la barre, le même dans les trois lignes, dans la barre dessinée et sous l'œil :
//  l'icône de l'app, un symbole pour ce qui vient de macOS, et la fusée du mode Jeu.

import SwiftUI

struct SigneDIcône: View {
    let ligne: IcônesDeLaBarre.Ligne
    /// Le côté de l'icône d'une app, et la taille d'un symbole : un symbole de même côté paraîtrait bien plus gros.
    let côté: CGFloat, symbole: CGFloat

    var body: some View {
        if ligne.id == ListeDeLaBarre.modeJeu {
            // 1,1 : la fusée est penchée, ses pointes prennent les coins.
            Fusée().fill(style: FillStyle(eoFill: true)).frame(width: symbole * 1.1, height: symbole * 1.1)
        } else if let s = ligne.symbole {
            Image(systemName: s).font(.system(size: symbole, weight: .medium))
        } else {
            Image(nsImage: IcônesDeLaBarre.image(ligne.chemin)).resizable().interpolation(.high).frame(width: côté, height: côté)
        }
    }
}

/// Dessinée ici : macOS garde son symbole de fusée pour lui (`NSImage(systemSymbolName:)` rend nil, mesuré le 29 décembre 2026).
struct Fusée: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        func pt(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: x, y: y) }
        // Le corps, le nez en haut.
        p.move(to: pt(0.5, -0.06))
        p.addCurve(to: pt(0.655, 0.68), control1: pt(0.70, 0.10), control2: pt(0.735, 0.42))
        p.addLine(to: pt(0.345, 0.68))
        p.addCurve(to: pt(0.5, -0.06), control1: pt(0.265, 0.42), control2: pt(0.30, 0.10))
        p.closeSubpath()
        // Le hublot, en creux.
        p.addEllipse(in: CGRect(x: 0.415, y: 0.235, width: 0.17, height: 0.17))
        // Les ailerons.
        for s in [1.0, -1.0] {
            func x(_ d: Double) -> Double { 0.5 + s * d }
            p.move(to: pt(x(0.235), 0.44))
            p.addCurve(to: pt(x(0.33), 0.86), control1: pt(x(0.33), 0.53), control2: pt(x(0.36), 0.68))
            p.addLine(to: pt(x(0.205), 0.72))
            p.closeSubpath()
        }
        // La flamme.
        p.move(to: pt(0.415, 0.75))
        p.addLine(to: pt(0.585, 0.75))
        p.addCurve(to: pt(0.5, 1.06), control1: pt(0.58, 0.88), control2: pt(0.54, 0.98))
        p.addCurve(to: pt(0.415, 0.75), control1: pt(0.46, 0.98), control2: pt(0.42, 0.88))
        p.closeSubpath()
        // Penchée de 45 degrés, comme celle de macOS, puis mise à la taille demandée.
        let c = min(r.width, r.height)
        return p.applying(CGAffineTransform(translationX: -0.5, y: -0.5).concatenating(.init(rotationAngle: .pi / 4)).concatenating(.init(scaleX: c, y: c)).concatenating(.init(translationX: r.midX, y: r.midY)))
    }
}
