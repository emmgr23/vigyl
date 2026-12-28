//  Thème.swift
//  Vigyl
//
//  LE LANGAGE VISUEL DE NEMEKA, ÉCRIT UNE FOIS POUR VIGYL.
//
//      fond de fenêtre ............ #141518
//      carte ...................... #1A1B1F, liseré blanc à 7 %
//      relief (bouton neutre) ..... #212227, liseré blanc à 10 %
//      texte ...................... blanc à 93 %, 56 %, 36 %

import SwiftUI
import AppKit

enum Thème {
    private static func adaptée(sombre: NSColor, claire: NSColor) -> Color {
        Color(nsColor: NSColor(name: nil) { a in
            a.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? sombre : claire
        })
    }
    private static func gris(_ v: CGFloat, _ alpha: CGFloat = 1) -> NSColor { NSColor(white: v, alpha: alpha) }
    private static func hex(_ h: UInt32) -> NSColor {
        NSColor(srgbRed: CGFloat((h >> 16) & 0xFF) / 255, green: CGFloat((h >> 8) & 0xFF) / 255,
                blue: CGFloat(h & 0xFF) / 255, alpha: 1)
    }

    // MARK: Surfaces

    static let fenêtre = adaptée(sombre: hex(0x141518), claire: hex(0xF4F4F6))
    static let carte = adaptée(sombre: hex(0x1A1B1F), claire: hex(0xFFFFFF))
    static let relief = adaptée(sombre: hex(0x212227), claire: hex(0xEDEDF0))
    /// Le fond d'un champ ou d'une sous carte posée dans une carte, plus sombre qu'elle (265).
    static let champ = adaptée(sombre: hex(0x101114), claire: hex(0xF4F4F6))
    static let liseré = adaptée(sombre: gris(1, 0.07), claire: gris(0, 0.08))
    static let liseréFort = adaptée(sombre: gris(1, 0.10), claire: gris(0, 0.12))

    // MARK: Texte

    static let texte = adaptée(sombre: gris(1, 0.93), claire: gris(0, 0.88))
    static let texteSecondaire = adaptée(sombre: gris(1, 0.56), claire: gris(0, 0.55))
    static let texteTertiaire = adaptée(sombre: gris(1, 0.36), claire: gris(0, 0.36))

    // MARK: Les sens

    static let bleu = adaptée(sombre: hex(0x4DB8FF), claire: hex(0x0A84FF))
    /// Tient, fait, actif sans souci.
    static let vert = adaptée(sombre: hex(0x4FD273), claire: hex(0x1FA34A))
    /// T'attend, à regarder.
    static let orange = adaptée(sombre: hex(0xFF9F2E), claire: hex(0xD9730D))
    /// Coupé, danger, ou un geste qui retire quelque chose.
    static let rouge = adaptée(sombre: hex(0xF25456), claire: hex(0xD62F31))
    static let violet = adaptée(sombre: hex(0xB29EFF), claire: hex(0x7A5CE6))
    /// L'œil d'une mise à jour, 15 points dans la barre : plus francs que `violet`, sinon les deux se confondent à cette taille.
    static let roseVif = adaptée(sombre: hex(0xFF5FA8), claire: hex(0xE0287A))
    static let violetVif = adaptée(sombre: hex(0xB15CFF), claire: hex(0x8A2BE2))
    static let sarcelle = adaptée(sombre: hex(0x5FD6C7), claire: hex(0x16A394))
    static let ambre = adaptée(sombre: hex(0xF5C452), claire: hex(0xB8860B))

    // MARK: Mesures

    static let rayon: CGFloat = 16
    static let rayonBouton: CGFloat = 10
    static let rayonPuce: CGFloat = 7
}

// MARK: - Surfaces

extension View {
    /// LA CARTE DE NEMEKA : fond gris, liseré blanc à 7 %, coins continus. Remplace partout
    /// `.background(.background.secondary, in: .rect(cornerRadius: 12 ou 14))`.
    func surfaceDeCarte(rayon: CGFloat = Thème.rayon) -> some View {
        let forme = RoundedRectangle(cornerRadius: rayon, style: .continuous)
        return background(Thème.carte, in: forme)
            .overlay(forme.strokeBorder(Thème.liseré, lineWidth: 1))
    }

    func surfaceDeChamp(rayon: CGFloat = Thème.rayonBouton) -> some View {
        let forme = RoundedRectangle(cornerRadius: rayon, style: .continuous)
        return background(Thème.champ, in: forme)
            .overlay(forme.strokeBorder(Thème.liseré, lineWidth: 1))
    }
}

// MARK: - L'étiquette de section

struct ÉtiquetteDeSection: View {
    let titre: String
    var précision: String? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(titre.uppercased(with: Langue.locale))
                .font(.system(size: 11.5, weight: .semibold))
                .tracking(1.4)
                .foregroundStyle(Thème.texteSecondaire)
            if let précision {
                Text(précision)
                    .font(.system(size: 13))
                    .foregroundStyle(Thème.texteTertiaire)
            }
        }
        .lineLimit(1)
    }
}

// MARK: - Le point d'état

/// Un point et un mot dans la couleur du sens : « ● Active », « ● Off ».
struct PointDÉtat: View {
    let texte: String
    let couleur: Color

    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(couleur).frame(width: 7, height: 7)
            Text(texte).font(.system(size: 13, weight: .medium)).foregroundStyle(couleur)
        }
        .lineLimit(1)
    }
}

// MARK: - Le carré teinté

struct CarréTeinté: View {
    let symbole: String
    let couleur: Color
    var côté: CGFloat = 36

    var body: some View {
        Image(systemName: symbole)
            .font(.system(size: côté * 0.45, weight: .medium))
            .foregroundStyle(couleur)
            .frame(width: côté, height: côté)
            .background(couleur.opacity(0.15), in: .rect(cornerRadius: côté * 0.27, style: .continuous))
    }
}

// MARK: - Les boutons

struct BoutonNeutre: ButtonStyle {
    var petit = false
    var couleur: Color? = nil
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: petit ? 12.5 : 13.5, weight: .medium))
            .foregroundStyle(couleur ?? Thème.texte)
            .padding(.horizontal, petit ? 11 : 15)
            .padding(.vertical, petit ? 5 : 8)
            .background(Thème.relief.opacity(configuration.isPressed ? 0.7 : 1),
                        in: .rect(cornerRadius: petit ? 8 : Thème.rayonBouton, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: petit ? 8 : Thème.rayonBouton, style: .continuous)
                .strokeBorder(Thème.liseréFort, lineWidth: 1))
            .contentShape(.rect)
    }
}

/// Le bouton plein : bleu pour l'action principale, rouge pour le seul geste qui retire.
struct BoutonPlein: ButtonStyle {
    var couleur: Color = Thème.bleu
    var petit = false
    var texte: Color = Color.black.opacity(0.85)
    @Environment(\.isEnabled) private var actif
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: petit ? 12.5 : 13.5, weight: .semibold))
            .foregroundStyle(texte)
            .padding(.horizontal, petit ? 11 : 15)
            .padding(.vertical, petit ? 5 : 8)
            .background(couleur.opacity(!actif ? 0.35 : (configuration.isPressed ? 0.8 : 1)),
                        in: .rect(cornerRadius: petit ? 8 : Thème.rayonBouton, style: .continuous))
            .contentShape(.rect)
    }
}

extension ButtonStyle where Self == BoutonNeutre {
    static var neutre: BoutonNeutre { BoutonNeutre() }
    static var neutrePetit: BoutonNeutre { BoutonNeutre(petit: true) }
    static var neutreRougePetit: BoutonNeutre { BoutonNeutre(petit: true, couleur: Thème.rouge) }
}
extension ButtonStyle where Self == BoutonPlein {
    static var plein: BoutonPlein { BoutonPlein() }
    static var pleinRouge: BoutonPlein { BoutonPlein(couleur: Thème.rouge) }
}

// MARK: - Les surfaces du panneau de la barre de menus


extension View {
    /// Un conteneur du panneau (une liste de lignes) : voile à 6 %, liseré à 7 %.
    func surfaceDePanneau(rayon: CGFloat = 12) -> some View {
        let forme = RoundedRectangle(cornerRadius: rayon, style: .continuous)
        return background(Color.primary.opacity(0.06), in: forme)
            .overlay(forme.strokeBorder(Color.primary.opacity(0.07), lineWidth: 1))
    }
}

/// UNE TUILE DU PANNEAU QUI RÉPOND À LA MAIN : elle s'éclaire au survol et s'enfonce à l'appui
/// (0,97, le retour d'un bouton du Centre de contrôle), en 180 ms pour le survol et 120 ms pour
/// l'appui : assez vite pour suivre la souris, assez lent pour se voir.
struct TuileDuPanneau: ButtonStyle {
    var rayon: CGFloat = 12
    func makeBody(configuration: Configuration) -> some View {
        Corps(configuration: configuration, rayon: rayon)
    }

    private struct Corps: View {
        let configuration: ButtonStyleConfiguration
        let rayon: CGFloat
        @State private var survol = false
        var body: some View {
            let forme = RoundedRectangle(cornerRadius: rayon, style: .continuous)
            configuration.label
                .background(Color.primary.opacity(configuration.isPressed ? 0.03 : survol ? 0.11 : 0.06), in: forme)
                .overlay(forme.strokeBorder(Color.primary.opacity(survol ? 0.14 : 0.07), lineWidth: 1))
                .scaleEffect(configuration.isPressed ? 0.97 : 1)
                .animation(.snappy(duration: 0.18), value: survol)
                .animation(.snappy(duration: 0.12), value: configuration.isPressed)
                .onHover { survol = $0 }
        }
    }
}

/// Une ligne dans un conteneur du panneau : rien au repos, un voile au survol.
struct LigneDuPanneau: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Corps(configuration: configuration)
    }

    private struct Corps: View {
        let configuration: ButtonStyleConfiguration
        @State private var survol = false
        var body: some View {
            configuration.label
                .background(Color.primary.opacity(configuration.isPressed ? 0.10 : survol ? 0.06 : 0))
                .animation(.snappy(duration: 0.15), value: survol)
                .onHover { survol = $0 }
        }
    }
}

extension ButtonStyle where Self == LigneDuPanneau {
    static var ligneDuPanneau: LigneDuPanneau { LigneDuPanneau() }
}

/// UNE PETITE COURBE, pour qu'un chiffre du panneau dise aussi d'où il vient. Valeurs entre 0 et
/// `plafond`, de la plus ancienne à la plus récente ; rien sous 2 points.
struct PetiteCourbe: View {
    let valeurs: [Double]
    var plafond: Double = 100
    var couleur: Color = Thème.bleu

    var body: some View {
        GeometryReader { g in
            if valeurs.count >= 2 {
                let pas = g.size.width / CGFloat(valeurs.count - 1)
                let y: (Double) -> CGFloat = { g.size.height * (1 - CGFloat(min(max($0 / plafond, 0), 1))) }
                let ligne = Path { p in
                    p.move(to: CGPoint(x: 0, y: y(valeurs[0])))
                    for (i, v) in valeurs.enumerated().dropFirst() { p.addLine(to: CGPoint(x: CGFloat(i) * pas, y: y(v))) }
                }
                let aire = Path { p in
                    p.addPath(ligne)
                    p.addLine(to: CGPoint(x: g.size.width, y: g.size.height))
                    p.addLine(to: CGPoint(x: 0, y: g.size.height))
                    p.closeSubpath()
                }
                aire.fill(couleur.opacity(0.18))
                ligne.stroke(couleur, style: StrokeStyle(lineWidth: 1.2, lineCap: .round, lineJoin: .round))
            }
        }
    }
}

/// LA COMMANDE EN CAUSE, à chasse fixe, sur fond de champ. Jamais sélectionnable : la recopier
/// d'ici la remettrait dans le presse papiers, prête à être collée. Le texte n'est gardé qu'en
/// mémoire (voir `Vigie.textesDesCopies`).
struct ExtraitDeCommande: View {
    let texte: String
    /// 8 lignes dans la fenêtre, 5 dans le panneau de la barre ; le reste se lit au survol (aide).
    var lignes = 8

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("La commande, gardée en mémoire seulement")
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(Thème.texteTertiaire)
            Text(texte)
                .font(.system(size: 11.5, design: .monospaced))
                .foregroundStyle(Thème.texte)
                .lineLimit(lignes)
                .truncationMode(.tail)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(8)
                .background(Color.primary.opacity(0.07), in: .rect(cornerRadius: 8, style: .continuous))
                .help(texte)
        }
    }
}
