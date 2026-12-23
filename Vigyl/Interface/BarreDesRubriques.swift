//  BarreDesRubriques.swift
//  Vigyl, la navigation entre les quinze rubriques, en haut et à l'horizontale.
//
//  CE QUE ÇA REND, MESURÉ : la colonne de gauche faisait 200 points d'idéal et 180 de minimum,
//  toujours présente, pour quinze lignes qu'on lit une fois et qu'on ne relit jamais. La pilule
//  fait environ 380 points et ne coûte RIEN en largeur au contenu, puisqu'elle est dans la barre
//  d'outils. Sur une fenêtre de 980 points, la rubrique Narc gagne donc 200 points de large, soit
//  un cinquième, et c'est là que vivent ses 1275 correspondants.
//
//  LES DOSAGES VIENNENT DE SA VIDÉO, PAS DE MON GOÛT. Relevés au pixel sur l'image 6 de sa
//  capture, en clarté sur 255, sur un fond de barre à 36 :
//
//      bordure de la pilule ....... 51   soit du blanc à 7 %
//      anneau de l'actif .......... 64   soit du blanc à 11 %
//      fond de la pilule .......... 38   soit deux niveaux, presque rien
//
//  C'est une capsule TRACÉE, pas remplie. Un fond franc en aurait fait un bouton, et la barre
//  serait devenue le sujet de la fenêtre au lieu d'en être le bord.

import SwiftUI

struct BarreDesRubriques: View {
    @Binding var rubrique: Rubrique
    /// La rubrique sous la souris. Gardée pour l'infobulle et l'accessibilité ; le nom s'écrit
    /// maintenant DANS l'onglet, il n'a plus à s'afficher au dessus.
    @Binding var survolée: Rubrique?
    @Namespace private var espace

    /// AVEC LES MOTS QUAND ILS TIENNENT, LES ICÔNES SEULES SINON. Neuf mots font environ 950 points
    /// de pilule ; la fenêtre descend à 820. `ViewThatFits` prend la première forme qui tient,
    /// sans seuil écrit à la main.
    static let hauteur: CGFloat = 38

    var body: some View {
        ViewThatFits(in: .horizontal) {
            pilule(avecMots: true)
            pilule(avecMots: false)
        }
        .onHover { dedans in if !dedans { survolée = nil } }
    }

    private func pilule(avecMots: Bool) -> some View {
        HStack(spacing: 2) {
            ForEach(Array(Rubrique.barre.enumerated()), id: \.element) { index, r in
                // Un trait fin quand on change de famille : la vue d'ensemble, les capteurs, les outils.
                if index > 0, Rubrique.barre[index - 1].famille != r.famille {
                    Rectangle().fill(Thème.liseréFort).frame(width: 1, height: 18).padding(.horizontal, 4)
                }
                onglet(r, avecMots: avecMots)
            }
            Rectangle().fill(Thème.liseréFort).frame(width: 1, height: 18).padding(.horizontal, 4)
            BoutonDuLog(côté: Self.hauteur - 6, dansLaPilule: true)
        }
        .padding(3)
        .background(Capsule(style: .continuous).fill(Color.primary.opacity(0.035)))
        .overlay(Capsule(style: .continuous).strokeBorder(Thème.liseré, lineWidth: 1))
        .fixedSize()
    }

    private func onglet(_ r: Rubrique, avecMots: Bool) -> some View {
        // Une rubrique d'Avancé ouverte allume l'onglet Avancé : la barre dit toujours où l'on est.
        let actif = r == rubrique || (r == .avancé && Rubrique.avancées.contains(rubrique))
        return Button {
            withAnimation(.snappy(duration: 0.28, extraBounce: 0.02)) { rubrique = r }
        } label: {
            HStack(spacing: 7) {
                Image(systemName: r.symbole).font(.system(size: 13.5, weight: .medium))
                if avecMots { Text(r.titre).font(.system(size: 13.5, weight: .medium)).lineLimit(1) }
            }
            .foregroundStyle(actif ? Thème.texte : (survolée == r ? Thème.texte.opacity(0.85) : Thème.texteSecondaire))
            .padding(.horizontal, avecMots ? 13 : 10)
            .frame(height: Self.hauteur - 6)
            .background {
                if actif {
                    Capsule(style: .continuous)
                        .fill(Color.primary.opacity(0.12))
                        .overlay(Capsule(style: .continuous).strokeBorder(Color.primary.opacity(0.09), lineWidth: 1))
                        .matchedGeometryEffect(id: "onglet", in: espace)
                }
            }
            .contentShape(Capsule(style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { dedans in survolée = dedans ? r : (survolée == r ? nil : survolée) }
        .help(r.titre)
        .accessibilityLabel(r.titre)
        .modifier(ExplicableSiConnue(clé: r.cléExplication))
    }
}

struct BoutonDuLog: View {
    @Environment(Vigie.self) private var vigie
    @State private var état: État = .repos
    private enum État { case repos, copié, vide, refusé }
    var côté: CGFloat = 30
    /// Dans la pilule : la forme d'un onglet, sans rond ni liseré propres.
    var dansLaPilule = false

    var body: some View {
        Button(action: copie) {
            Image(systemName: état == .copié ? "checkmark" : (état == .vide ? "tray" : (état == .refusé ? "xmark" : "doc.on.clipboard")))
                .font(.system(size: dansLaPilule ? 13.5 : côté * 0.45, weight: .medium))
                .foregroundStyle(état == .copié ? Thème.orange : (état == .refusé ? Thème.rouge : Thème.texteSecondaire))
                .frame(width: côté, height: côté)
                .background(Circle().fill(Color.primary.opacity(dansLaPilule ? 0 : 0.03)))
                .overlay(Circle().strokeBorder(dansLaPilule ? Color.clear : Thème.liseré, lineWidth: 1))
                .contentTransition(.symbolEffect(.replace))
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .help(String(localized: "Copier le log Live et le vider : la prochaine copie ne contiendra que la suite. Le disque garde tout, dans Traces.", comment: "Aide du bouton du log de la barre"))
        .accessibilityLabel(String(localized: "Copier le log et le vider", comment: "Étiquette d'accessibilité du bouton du log"))
    }

    private func copie() {
        let lignes = vigie.logLive.map(\.texte)
        guard !lignes.isEmpty else { montre(.vide); return }
        guard PressePapiersDeVigyl.écris(lignes.joined(separator: "\n")) else { montre(.refusé); return }
        vigie.effaceLogLive()
        montre(.copié)
    }

    private func montre(_ é: État) {
        withAnimation(.snappy) { état = é }
        Task {
            try? await Task.sleep(for: .milliseconds(500))
            withAnimation(.snappy) { état = .repos }
        }
    }
}

struct ÉtatDeLaFenêtre: View {
    @Environment(Vigie.self) private var vigie
    /// 13 dans l'en tête de la fenêtre, 17 en titre du panneau de la barre de menus.
    var taille: CGFloat = 13

    var body: some View {
        let coupées = vigie.blocagesD106.count
        let graves = vigie.nombreDAlertesGraves
        HStack(spacing: 5) {
            if coupées > 0 {
                Text(String(localized: "\(coupées) app coupée", comment: "État de la fenêtre, D106")).fontWeight(.semibold).foregroundStyle(Thème.rouge)
                Text(String(localized: "· t'attend", comment: "État de la fenêtre")).foregroundStyle(Thème.texteSecondaire)
            } else if graves > 0 {
                Text(String(localized: "\(graves) à regarder", comment: "État de la fenêtre")).fontWeight(.semibold).foregroundStyle(Thème.orange)
                Text(String(localized: "· t'attend", comment: "État de la fenêtre")).foregroundStyle(Thème.texteSecondaire)
            } else {
                Text(String(localized: "Veille", comment: "État de la fenêtre, rien à signaler")).fontWeight(.semibold).foregroundStyle(Thème.texte)
                Text(String(localized: "· rien à signaler", comment: "État de la fenêtre")).foregroundStyle(Thème.texteSecondaire)
            }
        }
        .font(.system(size: taille))
        .lineLimit(1)
    }
}

/// LE NOM DE LA RUBRIQUE SURVOLÉE, AU DESSUS DE LA PILULE.
///
/// Clair et très espacé, comme dans sa vidéo : ce n'est pas un titre de fenêtre qui se lit, c'est
/// une étiquette qui se devine. `.light` et trois points de chasse la rendent présente sans
/// attirer l'oeil, ce qui est exactement son rôle, puisqu'elle change à chaque passage de souris.
///
/// Elle affiche le SURVOL quand il y en a un, et la rubrique OUVERTE sinon. Le nom au centre
/// répond donc à « qu'est ce que cette icône », et le nom à gauche à « où suis je ». Deux
/// questions différentes, deux places différentes, jamais une seule qui répond aux deux.
struct TitreDeLaRubrique: View {
    let titre: String
    var body: some View {
        Text(titre)
            .font(.system(size: 16, weight: .light))
            .tracking(4)
            .foregroundStyle(.secondary)
            .lineLimit(1)
            // Animation courte sur le changement de nom : sans elle, le texte sautait d'un mot à
            // l'autre à chaque passage de souris sur une barre de quinze icônes, et le clignotement
            // attirait l'oeil plus que la barre. 120 ms, le temps d'un fondu qu'on ne remarque pas.
            .animation(.easeOut(duration: 0.12), value: titre)
    }
}

/// LA RANGÉE D'ACTIONS D'UNE RUBRIQUE, QUI A REMPLACÉ SA BARRE D'OUTILS.
///
/// CETTE BANDE EST LE MATÉRIAU D'UNE BARRE D'OUTILS, posé par macOS derrière ses éléments et plus
/// clair que le fond de la fenêtre par construction. La fenêtre n'en a plus, mais SEPT rubriques
/// gardaient la leur, Posture, Historique, Applications, Arrivées, Bancs, Processus, Shield et
/// Narc : la bande serait revenue au premier clic sur l'une d'elles. Une barre cachée ici et pas
/// là aurait fait deux fenêtres dans la même application.
struct ActionsDeRubrique<Contenu: View>: View {
    @ViewBuilder var contenu: Contenu

    var body: some View {
        HStack(spacing: 10) {
            Spacer(minLength: 0)
            contenu
        }
        .padding(.horizontal, 14)
        // 6 points, contre 2. Ils s'ajoutent aux 22 de l'en tête : la rangée d'actions est à ce
        // moment là clairement SOUS la barre d'icônes, et non collée à elle.
        .padding(.top, 6)
        .padding(.bottom, 10)
    }
}
