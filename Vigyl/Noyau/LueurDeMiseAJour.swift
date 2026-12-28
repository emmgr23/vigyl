//  LueurDeMiseAJour.swift
//  Vigyl
//
//  UNE ALERTE GRAVE PASSE DEVANT, et ne se confond pas : elle, c'est l'œil PLEIN et rouge qui bat toutes les 0,6 s. Ici l'œil reste
//  fin, garde chaque couleur 1,4 s et glisse vers la suivante.

import AppKit
import SwiftUI

@MainActor enum LueurDeMiseÀJour {
    /// 1,4 s par couleur, puis 4 teintes de passage de 0,14 s : 2 s par couleur au lieu de 3,6. 153 images par minute, déjà dessinées.
    nonisolated private static let tenue = 1.4, passage = 0.14, teintes = 4
    private static let couleurs = [Thème.roseVif, Thème.violetVif]
    private static var gardées: [Bool: [NSImage]] = [:]

    /// Réduire les animations : une seule couleur, fixe.
    nonisolated static var calme: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    /// Où en est le cycle à cet instant, et quand vient la teinte suivante. 10 rangs : rose, 4 passages, violet, 4 passages.
    nonisolated static func rang(_ d: Date) -> (rang: Int, suivant: Date) {
        if calme { return (0, d.addingTimeInterval(60)) }
        let moitié = tenue + Double(teintes) * passage
        let s = d.timeIntervalSinceReferenceDate, n = (s / moitié).rounded(.down), dedans = s - n * moitié
        let k = dedans < tenue ? 0 : min(teintes, 1 + Int((dedans - tenue) / passage))
        // Un millième de plus : sans lui, un réveil pile sur la limite relisait le même rang.
        return (Int(n.truncatingRemainder(dividingBy: 2)) * (teintes + 1) + k, d.addingTimeInterval(tenue + Double(k) * passage - dedans + 0.001))
    }

    static func teinte(_ rang: Int) -> Color {
        let (c, t) = rang.quotientAndRemainder(dividingBy: teintes + 1)
        return couleurs[c].mix(with: couleurs[1 - c], by: Double(t) / Double(teintes + 1))
    }

    /// Les images du cycle, dessinées une fois par apparence de la barre.
    static func images(sombre: Bool) -> [NSImage] {
        if let g = gardées[sombre] { return g }
        let l = (0..<2 * (teintes + 1)).compactMap { r -> NSImage? in
            // 15 points dans 22 : la taille et la place de l'œil ordinaire, la barre ne bouge pas.
            let i = DessinDeBarre.image(Image(systemName: "eye").font(.system(size: 15, weight: .medium)).foregroundStyle(teinte(r)).frame(width: 22, height: 22), sombre ? .dark : .light)
            i?.isTemplate = false
            return i
        }
        gardées[sombre] = l
        return l
    }

    /// Déroule le cycle jusqu'à l'annulation. Écran éteint, rien ne se dessine.
    static func déroule(sombre: Bool, _ montre: (NSImage) -> Void) async {
        let l = images(sombre: sombre)
        guard !l.isEmpty else { return }
        while !Task.isCancelled {
            if CGDisplayIsAsleep(CGMainDisplayID()) != 0 { do { try await Task.sleep(for: .seconds(5)) } catch { return }; continue }
            let (r, suivant) = rang(.now)
            montre(l[min(r, l.count - 1)])
            do { try await Task.sleep(for: .seconds(max(0.02, suivant.timeIntervalSinceNow))) } catch { return }
        }
    }

    /// Les instants où une vue change de teinte : ceux de l'œil.
    struct Cadence: TimelineSchedule {
        func entries(from début: Date, mode: TimelineScheduleMode) -> AnyIterator<Date> {
            var d = début
            return AnyIterator { defer { d = LueurDeMiseÀJour.rang(d).suivant }; return d }
        }
    }
}
