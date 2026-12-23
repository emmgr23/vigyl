//  AccueilCompact.swift
//  Vigyl
//
//  Deux formes remplacent tout ça :
//  - `BandeDuJour` : les compteurs du jour ET les règles d'Apple, en cinq cellules sur une rangée ;
//  - `GrilleDesCapteurs` : une carte, neuf lignes compactes sur trois colonnes, sans trou.

import SwiftUI

/// Une cellule de la bande du jour : une étiquette, un nombre, une ligne de contexte, un geste.
struct CelluleDuJour: Identifiable {
    let id: String
    let étiquette: String
    let valeur: String
    let contexte: String
    let symbole: String
    let teinte: Color
    var àRegarder = false
    let ouvre: () -> Void
}

struct BandeDuJour: View {
    let titre: String
    let phrase: String
    let cellules: [CelluleDuJour]
    /// Toutes sur une rangée, ou une par ligne quand la fenêtre est étroite : cinq ne se coupe en
    /// colonnes égales que par une ou par cinq.
    let enRangée: Bool
    var enCours = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                ÉtiquetteDeSection(titre: titre, précision: phrase)
                Spacer(minLength: 8)
                if enCours {
                    ProgressView().controlSize(.mini)
                }
            }
            Group {
                if enRangée {
                    HStack(spacing: 0) {
                        ForEach(Array(cellules.enumerated()), id: \.element.id) { i, c in
                            if i > 0 { Divider().frame(height: 40) }
                            Cellule(c)
                        }
                    }
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(cellules.enumerated()), id: \.element.id) { i, c in
                            if i > 0 { Divider() }
                            Cellule(c)
                        }
                    }
                }
            }
            .surfaceDeCarte()
        }
    }

    private struct Cellule: View {
        let c: CelluleDuJour
        @State private var survolée = false
        init(_ c: CelluleDuJour) { self.c = c }

        var body: some View {
            Button(action: c.ouvre) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Image(systemName: c.symbole).font(.caption.weight(.semibold)).foregroundStyle(c.àRegarder ? Color.orange : c.teinte)
                        Text(c.étiquette).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        // 20 points : lisible d'un coup d'oeil, deux fois moins haut que les tuiles d'avant.
                        Text(c.valeur)
                            .font(.system(size: 20, weight: .semibold, design: .rounded).monospacedDigit())
                            .foregroundStyle(c.àRegarder ? Color.orange : Color.primary)
                            .lineLimit(1).minimumScaleFactor(0.7)
                        Text(c.contexte).font(.caption).foregroundStyle(.tertiary).lineLimit(1)
                    }
                }
                .padding(.horizontal, 14).padding(.vertical, 9)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(survolée ? Color.primary.opacity(0.04) : Color.clear)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .onHover { survolée = $0 }
        }
    }
}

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
            ÉtiquetteDeSection(titre: String(localized: "Capteurs", comment: "Section de l'accueil"),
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
        let premier = entrée.détails.first
        let àRegarder = entrée.détails.contains(where: \.àRegarder)
        Button(action: entrée.ouvre) {
            HStack(alignment: .center, spacing: 12) {
                CarréTeinté(symbole: entrée.capteur.symbole, couleur: entrée.capteur.teinte, côté: 34)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 8) {
                        Text(entrée.capteur.nom).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                        PointDÉtat(texte: motDÉtat, couleur: couleurDÉtat)
                    }
                    Text(résumé)
                        .font(.caption)
                        .foregroundStyle(àRegarder ? Color.orange : Color.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                if let premier {
                    VStack(alignment: .trailing, spacing: 0) {
                        Text(premier.valeur)
                            .font(.system(size: 17, weight: .semibold, design: .rounded).monospacedDigit())
                            .foregroundStyle(premier.àRegarder ? Color.orange : Color.primary)
                            .lineLimit(1).minimumScaleFactor(0.7)
                        Text(premier.clé).font(.caption2).foregroundStyle(.tertiary).lineLimit(1)
                    }
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 13)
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

    /// Ce qui demande un regard d'abord ; sinon les deux détails qui suivent le chiffre principal.
    /// Un capteur aveugle dit pourquoi, jamais des zéros (D5).
    private var résumé: String {
        if case .aveugle(let raison) = entrée.état { return raison.texte }
        let suite = entrée.détails.dropFirst()
        let regard = suite.filter(\.àRegarder)
        let montrés = regard.isEmpty ? Array(suite) : Array(regard)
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
