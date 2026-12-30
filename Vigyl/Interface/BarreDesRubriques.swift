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
    @Environment(Vigie.self) private var vigie
    @Namespace private var espace

    private var attente: Color? {
        !vigie.blocagesD106.isEmpty || vigie.nombreDAlertesGraves > 0 ? Thème.rouge : vigie.nombreÀTrancher > 0 ? Thème.orange : nil
    }

    private var nonLus: Int { Signalements.partagé.nonLus + Demandes.partagé.nouvelles }

    /// AVEC LES MOTS QUAND ILS TIENNENT, LES ICÔNES SEULES SINON. Neuf mots font environ 950 points
    /// de pilule ; la fenêtre descend à 820. `ViewThatFits` prend la première forme qui tient,
    /// sans seuil écrit à la main.
    static let hauteur: CGFloat = 38

    var body: some View {
        ViewThatFits(in: .horizontal) {
            pilule(avecMots: true)
            // Les mots, plus serrés : « Menu Bar » a remplacé « Widgets », et 1 280 points ne suffisaient plus
            // (24 décembre 2026). 8 points de moins par onglet, avant d'abandonner les mots.
            pilule(avecMots: true, serrée: true)
            pilule(avecMots: false)
        }
        .onHover { dedans in if !dedans { survolée = nil } }
    }

    private func pilule(avecMots: Bool, serrée: Bool = false) -> some View {
        HStack(spacing: 2) {
            ForEach(Array(Rubrique.barre.enumerated()), id: \.element) { index, r in
                // Un trait fin quand on change de famille : la vue d'ensemble, les capteurs, les outils.
                if index > 0, Rubrique.barre[index - 1].famille != r.famille {
                    Rectangle().fill(Thème.liseréFort).frame(width: 1, height: 18).padding(.horizontal, 4)
                }
                onglet(r, avecMots: avecMots, serrée: serrée)
            }
            if Développeur.partagé.visible {
                Rectangle().fill(Thème.liseréFort).frame(width: 1, height: 18).padding(.horizontal, 4)
                BoutonDuLog(côté: Self.hauteur - 6, dansLaPilule: true)
            }
        }
        .padding(3)
        .background(Capsule(style: .continuous).fill(Color.primary.opacity(0.035)))
        .overlay(Capsule(style: .continuous).strokeBorder(Thème.liseré, lineWidth: 1))
        .fixedSize()
    }

    private func onglet(_ r: Rubrique, avecMots: Bool, serrée: Bool) -> some View {
        // Une rubrique rangée allume l'onglet qui la range (Avancé, Développeur) : la barre dit toujours où l'on est.
        let actif = r == rubrique || r == rubrique.parent
        return Button {
            // AIDE répond sur la page qu'on quitte. Une réponse non lue passe devant : c'est elle que le chiffre annonce.
            if r == .guide, rubrique != .guide, rubrique != .retours { GuideDeVigyl.partagé.ouvreDepuis(rubrique) }
            let cible: Rubrique = r == .guide && nonLus > 0 && rubrique != .retours ? .retours : r
            withAnimation(.snappy(duration: 0.28, extraBounce: 0.02)) { rubrique = cible }
        } label: {
            HStack(spacing: serrée ? 4 : 7) {
                Image(systemName: r.symbole).font(.system(size: 13.5, weight: .medium))
                    .overlay(alignment: .topTrailing) {
                        if r == .ensemble, let attente { Circle().fill(attente).frame(width: 7, height: 7).offset(x: 4, y: -3) }
                        // 14 points : le chiffre se lit, et ne touche pas le mot.
                        if r == .guide, nonLus > 0 { PastilleDuNouveau(nombre: nonLus, côté: 14).offset(x: 6, y: -7) }
                    }
                if avecMots, r != .développeur { Text(r.titre).font(.system(size: 13.5, weight: .medium)).lineLimit(1) }
            }
            .foregroundStyle(actif ? Thème.texte : (survolée == r ? Thème.texte.opacity(0.85) : Thème.texteSecondaire))
            // 8 points serrée : avec Feedback, 10 faisaient 1 190 points de pilule pour 1 156 de place dans une fenêtre de 1 280
            // (27 décembre 2026), et tous les mots disparaissaient.
            .padding(.horizontal, !avecMots ? 10 : (serrée ? 8 : 13))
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
        .repère("onglet." + r.rawValue)
        .onHover { dedans in survolée = dedans ? r : (survolée == r ? nil : survolée) }
        .help(r.titre)
        .accessibilityLabel(r.titre)
        .accessibilityValue(r == .ensemble && attente != nil ? Text("Quelque chose attend ton avis") : (r == .guide && nonLus > 0 ? Text("\(nonLus) nouveaux") : Text(verbatim: "")))
        .modifier(ExplicableSiConnue(clé: r.cléExplication, rayon: 100, débord: 0))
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
        .help(String(localized: "Copier le log Live et le vider : la prochaine copie ne contiendra que la suite. Le disque garde tout, dans Réglages, Traces.", comment: "Aide du bouton du log de la barre"))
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
