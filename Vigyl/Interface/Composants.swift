//  Composants.swift
//  Vigyl
//
//  Les briques d'interface. Deux règles dures d'affichage : un capteur aveugle n'est jamais vert (D5),
//  et le verre est réservé aux commandes, jamais posé derrière une donnée qui se lit.

import SwiftUI

// MARK: Couleurs d'état

extension ÉtatCapteur {
    var couleur: Color {
        switch self {
        case .actif: .green
        case .aveugle: .red
        case .arrêté: .secondary
        }
    }

    var texte: String {
        switch self {
        case .actif: String(localized: "Actif", comment: "État d'un capteur")
        case .aveugle(let raison): raison.texte
        case .arrêté: String(localized: "Arrêté", comment: "État d'un capteur")
        }
    }

    var symbole: String {
        switch self {
        case .actif: "checkmark"
        case .aveugle: "eye.slash"
        case .arrêté: "pause"
        }
    }
}

extension VerdictContrôle {
    var couleur: Color {
        switch self {
        case .bon: .green
        case .àRegarder: .orange
        case .cléAbsente: .secondary
        case .aveugle: .red
        }
    }

    var symbole: String {
        switch self {
        case .bon: "checkmark.circle.fill"
        case .àRegarder: "exclamationmark.circle.fill"
        case .cléAbsente: "questionmark.circle"
        case .aveugle: "eye.slash.circle.fill"
        }
    }
}

extension Niveau {
    var couleur: Color {
        switch self {
        case .journal: .secondary
        case .indicateur: .orange
        case .interruption: .red
        }
    }
}

// MARK: Temps relatif, depuis l'horloge injectée

enum Relatif {
    private static let formateur: RelativeDateTimeFormatter = {
        let f = RelativeDateTimeFormatter()
        f.locale = Langue.locale
        f.unitsStyle = .short
        return f
    }()

    static func texte(_ date: Date, depuis maintenant: Date) -> String {
        formateur.localizedString(for: date, relativeTo: maintenant)
    }
}

// MARK: Pastille d'état d'un capteur

// MARK: Carte de capteur, pour la vue d'ensemble

/// Une ligne de détail d'une carte de capteur : ce que le capteur a vu, pas ce qu'il est.
nonisolated struct DétailCapteur: Identifiable, Sendable {
    let clé: String
    let valeur: String
    /// Vrai quand cette ligne demande un regard. Elle prend alors la couleur d'état ET un point,
    /// jamais la couleur seule : une information portée par la couleur seule n'existe pas pour
    /// qui ne la distingue pas.
    var àRegarder = false
    var id: String { clé }
}

/// LA CARTE D'UN CAPTEUR : CE QU'IL A VU, PAS CE QU'IL EST.
///
/// Il a raison, et « dernier passage il y a une minute » était même le pire cas : c'est une mesure
/// sur VIGYL, pas sur le Mac. Une carte de capteur doit répondre à « qu'est ce qui s'est passé
/// chez moi », pas à « est ce que ton code tourne ». L'heure du dernier passage reste, en petit,
/// tout en bas : elle dit depuis quand les chiffres au dessus sont vrais.
///
/// AUCUN CHIFFRE N'EST INVENTÉ ICI. Chaque ligne vient d'une propriété que la Vigie mesure déjà,
/// et un capteur aveugle n'affiche aucun détail : il dit pourquoi il est aveugle (D5).
// MARK: La couleur d'identité

/// LA COULEUR DIT QUI, JAMAIS SEULE, ET JAMAIS CE QUI VA MAL.
///
/// La forme est celle des Réglages Système de macOS : chaque rubrique a SA teinte, posée sur une
/// pastille arrondie autour de son symbole. Elle ne dit pas l'état, elle dit l'identité, et le nom
/// est toujours écrit à côté : qui ne distingue pas les couleurs ne perd rien.
///
/// VERT, ORANGE ET ROUGE SONT EXCLUS DES IDENTITÉS. Ce sont les couleurs d'état de Vigyl (actif,
/// à regarder, coupé par toi) ; une carte d'identité verte se lirait « tout va bien ». Les huit
/// teintes viennent de la palette système d'Apple, qui s'adapte seule au mode sombre.
extension CapteurID {
    var teinte: Color {
        switch self {
        case .intention: .purple
        case .surfaceExécution: .indigo
        case .posture: .blue
        case .persistance: .teal
        case .réseau: .cyan
        case .arrivées: .pink
        case .analyse: .mint
        case .applications: .brown
        case .intrusion: .orange
        case .vigyl: .gray
        }
    }
}

/// Un symbole sur une pastille teintée. Fond à 18 % de la teinte et symbole en teinte pleine :
/// la pastille pleine des Réglages Système, en blanc sur couleur, pèserait huit fois plus lourd
/// sur un fond sombre et prendrait le pas sur les nombres, qui sont ce qu'on vient lire.
struct PastilleSymbole: View {
    let symbole: String
    let teinte: Color
    /// 26 points pour les cartes de capteurs, 20 pour les tuiles : à peu près deux fois la hauteur
    /// de capitale du titre qu'elles accompagnent.
    var côté: CGFloat = 26

    var body: some View {
        Image(systemName: symbole)
            .font(.system(size: côté * 0.5, weight: .semibold))
            .foregroundStyle(teinte)
            .frame(width: côté, height: côté)
            .background(teinte.opacity(0.18), in: .rect(cornerRadius: côté * 0.28))
            .accessibilityHidden(true)
    }
}

// MARK: Ligne de contrôle de posture

struct LigneContrôle: View {
    let contrôle: Contrôle
    @Environment(\.openURL) private var openURL
    @State private var détail = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Image(systemName: contrôle.verdict.symbole)
                    .foregroundStyle(contrôle.verdict.couleur)
                    .frame(width: 18)
                VStack(alignment: .leading, spacing: 2) {
                    Text(contrôle.nom).font(.body.weight(.medium))
                    Text(contrôle.pourquoi).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Text(contrôle.verdict.texte)
                    .font(.callout)
                    .foregroundStyle(contrôle.verdict.couleur)
                    .multilineTextAlignment(.trailing)
                    .frame(maxWidth: 260, alignment: .trailing)
                Button {
                    withAnimation(.snappy) { détail.toggle() }
                } label: {
                    Image(systemName: "chevron.right")
                        .rotationEffect(.degrees(détail ? 90 : 0))
                        .font(.caption.weight(.semibold))
                }
                .buttonStyle(.plain)
                .foregroundStyle(.tertiary)
                .accessibilityLabel(détail ? String(localized: "Masquer la trace", comment: "Texte de Vigyl") : String(localized: "Afficher la trace", comment: "Texte de Vigyl"))
            }
            if détail {
                VStack(alignment: .leading, spacing: 8) {
                    Text(contrôle.commande)
                        .font(.system(.caption, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                    Text(contrôle.trace.isEmpty ? String(localized: "Aucune sortie", comment: "Texte de Vigyl") : contrôle.trace)
                        .font(.system(.caption, design: .monospaced))
                        .textSelection(.enabled)
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Thème.relief, in: .rect(cornerRadius: 8, style: .continuous))
                    if let lien = contrôle.lienRéglages, case .àRegarder = contrôle.verdict {
                        Button("Ouvrir les Réglages Système") { openURL(lien) }
                            .buttonStyle(.glass)
                            .controlSize(.small)
                    }
                }
                .padding(.leading, 28)
            }
        }
        .padding(.vertical, 6)
    }
}

// MARK: Carte de statistique

struct CarteChiffre: View {
    let titre: String
    let valeur: String
    var détail: String? = nil
    var couleur: Color = .primary

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(titre).font(.caption).foregroundStyle(.secondary)
            Text(valeur)
                .font(.system(.title, design: .rounded, weight: .semibold))
                .foregroundStyle(couleur)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            if let détail {
                Text(détail).font(.caption2).foregroundStyle(.tertiary).lineLimit(2)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .surfaceDeCarte()
    }
}

// MARK: Le verre de macOS, et son remplaçant sur les captures

extension View {
    /// Le bouton de verre de macOS. Sur les captures de la page GitHub (Debug seulement), un bouton
    /// ordinaire : le verre ne se dessine pas hors de l'écran, et « Copy » sortait en noir sur noir
    /// (vu sur la page le 23 décembre 2026).
    @ViewBuilder func styleDeVerre(saillant: Bool = false) -> some View {
        #if DEBUG
        if MacFictif.actif {
            if saillant { buttonStyle(.borderedProminent) } else { buttonStyle(.bordered) }
        } else if saillant { buttonStyle(.glassProminent) } else { buttonStyle(.glass) }
        #else
        if saillant { buttonStyle(.glassProminent) } else { buttonStyle(.glass) }
        #endif
    }
}

// MARK: Bouton Copier, commun au Log et à l'Historique

struct BoutonCopier: View {
    let texte: () -> String
    var raccourci: KeyEquivalent? = "c"
    @State private var copié = false
    @State private var erreur = false

    /// 500 ms : assez pour être vu, assez court pour ne pas gêner une deuxième copie.
    static let duréeRetour: Duration = .milliseconds(500)

    var body: some View {
        Button {
            copie()
        } label: {
            Label(copié ? "Copié" : (erreur ? "Refusé" : "Copier"), systemImage: copié ? "checkmark" : "doc.on.doc")
                .frame(minWidth: 72)
                .contentTransition(.symbolEffect(.replace))
        }
        .styleDeVerre(saillant: true)
        .tint(copié ? .orange : (erreur ? .red : .green))
        .help("Copier tout ce qui est affiché, avec les filtres en cours")
        .modifier(RaccourciFacultatif(touche: raccourci))
    }

    private func copie() {
        guard PressePapiersDeVigyl.écris(texte()) else {
            withAnimation(.snappy) { erreur = true }
            return
        }
        erreur = false
        withAnimation(.snappy) { copié = true }
        Task {
            try? await Task.sleep(for: Self.duréeRetour)   // une annulation n'est pas un défaut
            withAnimation(.snappy) { copié = false }
        }
    }
}

private struct RaccourciFacultatif: ViewModifier {
    let touche: KeyEquivalent?
    func body(content: Content) -> some View {
        if let touche { content.keyboardShortcut(touche, modifiers: [.command, .shift]) } else { content }
    }
}

extension Relevé {
    /// Une ligne tabulée, collable dans un rapport : date ISO, capteur, niveau, trace, app au premier plan, inactivité.
    var ligneExport: String {
        let date = ISO8601DateFormatter().string(from: self.date)
        let inactivité = intention.secondesDepuisDernièreEntrée.map { "\(Int($0)) s" } ?? ""
        return [date, capteur.nom, niveau.nom, trace, intention.appAuPremierPlan ?? "", inactivité].joined(separator: "\t")
    }
}

// MARK: La grille sans trou

/// Ici l'appelant CHOISIT le nombre de colonnes, et choisit un diviseur du nombre d'éléments
/// quand il le connaît. Pour une liste de longueur variable, la dernière rangée incomplète
/// s'étire : son dernier élément prend les colonnes restantes. Et dans une rangée, toutes les
/// cases prennent la hauteur de la plus haute, pour que les fonds s'alignent.
struct GrilleSansTrou<Élément: Identifiable, Contenu: View>: View {
    let éléments: [Élément]
    let colonnes: Int
    var espacementHorizontal: CGFloat = 12
    var espacementVertical: CGFloat = 12
    @ViewBuilder let contenu: (Élément) -> Contenu

    private var pas: Int { max(colonnes, 1) }

    var body: some View {
        Grid(horizontalSpacing: espacementHorizontal, verticalSpacing: espacementVertical) {
            ForEach(Array(stride(from: 0, to: éléments.count, by: pas)), id: \.self) { début in
                let fin = min(début + pas, éléments.count)
                GridRow {
                    ForEach(début..<fin, id: \.self) { i in
                        contenu(éléments[i])
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                            // Le dernier d'une rangée incomplète prend ce qui reste.
                            .gridCellColumns(i == fin - 1 ? pas - (fin - début) + 1 : 1)
                    }
                }
            }
        }
    }
}

