//  Explicable.swift
//  Vigyl
//
//  Une ligne par vue, et la chose devient explicable : menu contextuel « Expliquer », et le panneau
//  s'ouvre sur les faits que Vigyl a mesurés. C'est ce détail qui décide si « tout est explicable »
//  reste vrai dans six mois. Une vue qui affiche une chose sans être explicable est un défaut de revue.
//
//  DEUX CHOSES ÉTAIENT EN CAUSE, et une seule est visuelle.
//
//  1. Le cadre. Sans dessin, rien ne dit où s'arrête l'élément qu'on interroge. Le survol trace
//     maintenant un liseré autour de la zone EXACTE qui partira au panneau.
//  2. La vraie cause du reproche : un `contextMenu` posé sur la LIGNE ENTIÈRE capture le clic droit
//     avant ses éléments, et la liste surligne alors la rangée complète. Une ligne ne porte donc
//     plus de menu : ce sont ses ÉLÉMENTS qui en portent un, son nom compris. « Tout est
//     explicable » veut dire tout élément, pas toute ligne.

import SwiftUI

private struct Explicable: ViewModifier {
    @Environment(Assistant.self) private var assistant
    @Environment(Vigie.self) private var vigie
    let sujet: SujetExplicable
    /// Faux pour le FILET d'une rubrique entière (voir `explicableEnFond`) : un liseré qui
    /// s'allumerait sur toute la fenêtre au moindre survol ne désignerait rien.
    var cadre = true
    @State private var survolé = false

    func body(content: Content) -> some View {
        if cadre {
            content
                // La forme de contenu est bornée à l'élément : sans elle, un texte court ne reçoit le
                // clic droit que sur ses lettres, et viser « 44 » devient un exercice d'adresse.
                .contentShape(.rect)
                .background {
                    // 3 points de débord et un rayon de 5 : assez pour que le chiffre respire dans son
                    // cadre, assez peu pour qu'on voie qu'il désigne CE chiffre et pas sa voisine.
                    RoundedRectangle(cornerRadius: 5)
                        .strokeBorder(Color.accentColor.opacity(survolé ? 0.6 : 0), lineWidth: 1)
                        .background(
                            RoundedRectangle(cornerRadius: 5)
                                .fill(Color.accentColor.opacity(survolé ? 0.10 : 0))
                        )
                        .padding(-3)
                }
                .onHover { survolé = $0 }
                .contextMenu { menu }
        } else {
            content.contextMenu { menu }
        }
    }

    private var menu: some View {
        Button {
            assistant.explique(sujet, vigie: vigie)
        } label: {
            Label("Expliquer", systemImage: "sparkles")
        }
    }
}

extension View {
    /// Rend la vue explicable. Le sujet ne porte jamais de texte libre ni de chemin en paramètre
    /// hors de son rôle d'identifiant : Vigyl le résout et le revérifie elle même (D11).
    func explicable(_ sujet: SujetExplicable) -> some View { modifier(Explicable(sujet: sujet)) }

    func explicableEnFond(_ sujet: SujetExplicable) -> some View { modifier(Explicable(sujet: sujet, cadre: false)) }
}
