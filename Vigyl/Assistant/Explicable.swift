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
//
//  DEPUIS LE 29 DÉCEMBRE 2026, le liseré bleu est une lumière blanche : voir `LueurIA`.

import SwiftUI

private struct Explicable: ViewModifier {
    @Environment(Assistant.self) private var assistant
    @Environment(Vigie.self) private var vigie
    let sujet: SujetExplicable
    /// Faux pour le FILET d'une rubrique entière (voir `explicableEnFond`) : un liseré qui
    /// s'allumerait sur toute la fenêtre au moindre survol ne désignerait rien.
    var cadre = true
    /// 8 points, le rayon des boutons de Vigyl. Un onglet de la barre en demande plus : il est en pilule.
    var rayon: CGFloat = 8
    /// 4 points de débord : assez pour que le chiffre respire dans son cadre, assez peu pour qu'on voie
    /// qu'il désigne CE chiffre et pas sa voisine.
    var débord: CGFloat = 4
    @State private var survolé = false
    /// Vrai dès que cet élément a été expliqué : lui seul regarde alors si l'assistant répond. Les
    /// centaines d'autres éléments de la page ne se redessinent pas à chaque réponse.
    @State private var demandé = false

    func body(content: Content) -> some View {
        if cadre {
            content
                // La forme de contenu est bornée à l'élément : sans elle, un texte court ne reçoit le
                // clic droit que sur ses lettres, et viser « 44 » devient un exercice d'adresse.
                .contentShape(.rect)
                .background {
                    ZStack {
                        if survolé || réponseEnCours {
                            LueurIA(rayon: rayon, répond: réponseEnCours).padding(-débord).transition(.opacity)
                        }
                    }
                    // 60 ms avant de s'allumer : une souris qui traverse la page ne laisse pas de traînée.
                    .animation(survolé ? .easeOut(duration: 0.25).delay(0.06) : .easeOut(duration: 0.2), value: survolé)
                    .animation(.easeInOut(duration: 0.35), value: réponseEnCours)
                }
                .onHover { survolé = $0 }
                .contextMenu { menu }
        } else {
            content.contextMenu { menu }
        }
    }

    /// Le modèle écrit sa réponse sur CET élément : la lumière reste, même souris partie.
    private var réponseEnCours: Bool {
        guard demandé, assistant.ouvert, let c = assistant.carteAffichée, c.sujet == sujet else { return false }
        return c.gloseEnCours || assistant.réponseEnCours
    }

    private var menu: some View {
        Button {
            demandé = true
            assistant.explique(sujet, vigie: vigie)
        } label: {
            Label("Expliquer", systemImage: "sparkles")
        }
    }
}

extension View {
    /// Rend la vue explicable. Le sujet ne porte jamais de texte libre ni de chemin en paramètre
    /// hors de son rôle d'identifiant : Vigyl le résout et le revérifie elle même (D11).
    func explicable(_ sujet: SujetExplicable, rayon: CGFloat = 8, débord: CGFloat = 4) -> some View {
        modifier(Explicable(sujet: sujet, rayon: rayon, débord: débord))
    }

    func explicableEnFond(_ sujet: SujetExplicable) -> some View { modifier(Explicable(sujet: sujet, cadre: false)) }
}
