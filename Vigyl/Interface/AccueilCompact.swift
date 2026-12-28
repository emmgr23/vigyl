//  AccueilCompact.swift
//  Vigyl
//
//  `GrilleDesCapteurs` : une carte, neuf lignes compactes sur trois colonnes, sans trou. La bande « Aujourd'hui » est
//  partie le 24 décembre 2026 : ses compteurs ne disaient pas qui (voir `CarteRéseau`).

import SwiftUI

/// LES NEUF CAPTEURS EN UNE CARTE. Chaque ligne : la pastille, le nom, l'état en couleur, ce qui
/// demande un regard (ou les deux détails suivants), et le chiffre principal à droite. « Mesuré il
/// y a 34 s » passe en bulle d'aide : il était écrit neuf fois, identique à la seconde près.
struct GrilleDesCapteurs: View {
    struct Entrée: Identifiable {
        var id: CapteurID { capteur }
        let capteur: CapteurID
        let état: ÉtatCapteur
        let détails: [DétailCapteur]
        let ouvre: () -> Void
    }
    let entrées: [Entrée]
    let colonnes: Int
    let maintenant: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ÉtiquetteDeSection(titre: String(localized: "Ce que Vigyl surveille", comment: "Section de l'accueil"),
                               précision: String(localized: "un capteur aveugle n'est jamais vert", comment: "Section de l'accueil"))
            Grid(alignment: .leading, horizontalSpacing: 0, verticalSpacing: 0) {
                ForEach(Array(stride(from: 0, to: entrées.count, by: colonnes)), id: \.self) { début in
                    if début > 0 { Divider().gridCellUnsizedAxes(.horizontal) }
                    GridRow {
                        ForEach(début..<min(début + colonnes, entrées.count), id: \.self) { i in
                            LigneCapteur(entrée: entrées[i], maintenant: maintenant)
                        }
                    }
                }
            }
            .surfaceDeCarte()
        }
    }
}

private struct LigneCapteur: View {
    let entrée: GrilleDesCapteurs.Entrée
    let maintenant: Date
    @State private var survolée = false

    var body: some View {
        let àRegarder = entrée.détails.contains(where: \.àRegarder)
        Button(action: entrée.ouvre) {
            // UN NOM ET CE QU'IL VOIT. Le grand nombre de droite (« 505 fichiers suivis ») se lisait avant le nom, neuf fois,
            // et aucun ne disait s'il fallait faire quelque chose. Le mot de l'état n'apparaît que s'il n'est pas « Actif ».
            HStack(spacing: 11) {
                CarréTeinté(symbole: entrée.capteur.symbole, couleur: entrée.capteur.teinte, côté: 28)
                VStack(alignment: .leading, spacing: 1) {
                    Text(entrée.capteur.nom).font(.system(size: 13, weight: .semibold)).foregroundStyle(Thème.texte).lineLimit(1)
                    Text(résumé).font(.system(size: 12)).foregroundStyle(àRegarder ? Thème.orange : Thème.texteSecondaire).lineLimit(1)
                }
                Spacer(minLength: 8)
                if case .actif = entrée.état { Circle().fill(Thème.vert).frame(width: 7, height: 7).accessibilityLabel(motDÉtat) }
                else { PointDÉtat(texte: motDÉtat, couleur: couleurDÉtat) }
            }
            .padding(.horizontal, 16).padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(survolée ? Color.primary.opacity(0.04) : Color.clear)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { survolée = $0 }
        .help(pied)
    }

    /// Le mot du point d'état. Vert seulement quand le capteur est actif : un capteur aveugle n'est
    /// jamais vert (D5).
    private var motDÉtat: String {
        switch entrée.état {
        case .actif: String(localized: "Actif", comment: "État d'un capteur")
        case .arrêté: String(localized: "Arrêté", comment: "État d'un capteur")
        case .aveugle: String(localized: "Aveugle", comment: "État d'un capteur")
        }
    }
    private var couleurDÉtat: Color {
        switch entrée.état {
        case .actif: Thème.vert
        case .arrêté: Thème.orange
        case .aveugle: Thème.texteTertiaire
        }
    }

    /// Ce qui demande un regard d'abord ; sinon les deux premiers détails.
    /// Un capteur aveugle dit pourquoi, jamais des zéros (D5).
    private var résumé: String {
        if case .aveugle(let raison) = entrée.état { return raison.texte }
        let regard = entrée.détails.filter(\.àRegarder)
        // « Changements non traités 0 » : un zéro n'est pas une nouvelle. Le premier fait, lui, reste toujours.
        let montrés = regard.isEmpty ? Array(entrée.détails.enumerated().filter { $0.offset == 0 || $0.element.valeur != "0" }.map(\.element).prefix(2)) : regard
        if montrés.isEmpty { return entrée.capteur.sousTitre }
        return montrés.map { "\($0.clé) \($0.valeur)" }.joined(separator: " · ")
    }

    private var pied: String {
        switch entrée.état {
        case .actif(let d): String(localized: "Mesuré \(Relatif.texte(d, depuis: maintenant))", comment: "Pied d'une carte de capteur : depuis quand les chiffres sont vrais")
        case .arrêté(let d): String(localized: "Arrêté \(Relatif.texte(d, depuis: maintenant))", comment: "Pied d'une carte de capteur arrêté")
        case .aveugle(let raison): raison.texte
        }
    }
}
