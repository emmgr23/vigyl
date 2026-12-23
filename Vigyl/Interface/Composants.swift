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

/// Une pastille par capteur, en verre interactif. Le point de couleur porte l'état, le symbole porte le capteur.
struct PastilleÉtat: View {
    let capteur: CapteurID
    let état: ÉtatCapteur

    var body: some View {
        VStack(spacing: 5) {
            Image(systemName: capteur.symbole)
                .font(.system(size: 16, weight: .medium))
                .frame(height: 19)
            Circle()
                .fill(état.couleur)
                .frame(width: 6, height: 6)
        }
        // 46 points : six pastilles et cinq espaces de 10 tiennent dans les 344 du panneau.
        .frame(width: 46, height: 46)
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(capteur.nom), \(état.texte)")
        .help("\(capteur.nom) : \(état.texte)")
    }
}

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

struct CarteCapteur: View {
    let capteur: CapteurID
    let état: ÉtatCapteur
    let maintenant: Date
    /// Trois lignes au plus. Au delà, la carte redevient un tableau, et une vue d'ensemble qui
    /// demande à être lue ligne à ligne n'est plus une vue d'ensemble.
    var détails: [DétailCapteur] = []
    /// Le geste : ouvrir la rubrique de ce capteur. Nil quand la carte n'est pas cliquable.
    var ouvre: (() -> Void)? = nil

    @State private var survolée = false

    var body: some View {
        Button { ouvre?() } label: { corps }
            .buttonStyle(.plain)
            .disabled(ouvre == nil)
            .onHover { survolée = $0 }
    }

    private var corps: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .center) {
                PastilleSymbole(symbole: capteur.symbole, teinte: capteur.teinte)
                Text(capteur.nom)
                    .font(.headline)
                Spacer(minLength: 8)
                Label(état.texte, systemImage: état.symbole)
                    .labelStyle(.titleAndIcon)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(état.couleur)
                    .lineLimit(1)
            }
            if détails.isEmpty {
                // Aveugle ou pas encore construit : on dit pourquoi, on n'affiche pas de zéros.
                // Un zéro se lit « rien ne s'est passé », ce qui serait un mensonge (D5).
                Text(capteur.sousTitre)
                    .font(.callout).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                // Mesuré sur sa capture : les trois détails d'une carte étaient au même corps de
                // texte, `.callout`, et les huit cartes avaient donc vingt-quatre lignes de la
                // même taille. Un mur de chiffres identiques n'a pas de premier regard, donc il
                // se lit de gauche à droite comme un tableau, ce qu'une vue d'ensemble ne doit
                // jamais demander. Le PREMIER détail est celui que le capteur mesure vraiment,
                // les suivants le qualifient : la typographie le dit maintenant.
                VStack(alignment: .leading, spacing: 7) {
                    if let premier = détails.first {
                        VStack(alignment: .leading, spacing: 0) {
                            HStack(alignment: .firstTextBaseline, spacing: 6) {
                                Text(premier.valeur)
                                    // 26 points : lisible d'un coup d'oeil à un mètre, et deux
                                    // fois moins que le 540 de la carte des règles, qui reste le
                                    // seul très grand nombre de la page.
                                    .font(.system(size: 26, weight: .medium, design: .rounded).monospacedDigit())
                                    .foregroundStyle(premier.àRegarder ? Color.orange : Color.primary)
                                    .lineLimit(1).minimumScaleFactor(0.7)
                                if premier.àRegarder {
                                    Circle().fill(Color.orange).frame(width: 6, height: 6)
                                        .alignmentGuide(.firstTextBaseline) { _ in 5 }
                                }
                            }
                            Text(premier.clé)
                                .font(.caption).foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                    ForEach(détails.dropFirst()) { d in
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            if d.àRegarder {
                                Circle().fill(Color.orange).frame(width: 5, height: 5)
                                    .alignmentGuide(.firstTextBaseline) { _ in 4 }
                            }
                            Text(d.clé)
                                .font(.caption)
                                .foregroundStyle(d.àRegarder ? Color.primary : Color.secondary)
                            Spacer(minLength: 10)
                            Text(d.valeur)
                                .font(.caption.weight(.medium).monospacedDigit())
                                .foregroundStyle(d.àRegarder ? Color.orange : Color.secondary)
                                .lineLimit(1)
                        }
                    }
                }
            }
            Spacer(minLength: 0)
            Text(pied)
                .font(.caption2).foregroundStyle(.tertiary)
                .lineLimit(1)
        }
        .padding(13)
        .frame(maxWidth: .infinity, minHeight: 142, alignment: .leading)
        // Fond opaque : ce sont des données, pas des commandes. Le survol ne change que la
        // bordure : un fond qui s'éclaire sous la souris ferait clignoter huit cartes au passage.
        .surfaceDeCarte()
        // LA BORDURE NE SERT QU'AU SURVOL. Un fond ET une bordure permanente sont deux façons de
        // dire la même limite : sur vingt-six rectangles, la seconde devient du bruit. Elle
        // redevient utile quand elle désigne LA carte sous la souris, ce qu'un fond ne fait pas.
        .overlay {
            RoundedRectangle(cornerRadius: 14)
                .strokeBorder(Color.primary.opacity(survolée && ouvre != nil ? 0.16 : 0), lineWidth: 1)
        }
        .contentShape(.rect(cornerRadius: 14))
    }

    /// L'heure du dernier passage descend en pied de carte, en petit : elle ne dit pas ce qui s'est
    /// passé sur le Mac, elle dit depuis quand les chiffres au dessus sont vrais.
    private var pied: String {
        switch état {
        case .actif(let d): String(localized: "Mesuré \(Relatif.texte(d, depuis: maintenant))", comment: "Pied d'une carte de capteur : depuis quand les chiffres sont vrais")
        case .arrêté(let d): String(localized: "Arrêté \(Relatif.texte(d, depuis: maintenant))", comment: "Pied d'une carte de capteur arrêté")
        case .aveugle(let raison): raison.texte
        }
    }
}

/// UNE TUILE DE STATISTIQUE : une étiquette, un nombre, une ligne de contexte.
///
/// PAS UN GRAPHIQUE, ET C'EST LA BONNE FORME. Une poignée de nombres de tête se lit dans une
/// rangée de tuiles ; un graphique à barres de six valeurs sans rapport entre elles demanderait au
/// lecteur de comparer des choses qui ne se comparent pas, des octets avec des applications.
///
/// LE NOMBRE PORTE L'ENCRE DU TEXTE, PAS UNE COULEUR DE SÉRIE. La couleur d'état est réservée à
/// ce qui demande un regard, et elle arrive TOUJOURS avec un symbole : une information portée par
/// la couleur seule n'existe pas pour qui ne la distingue pas.
struct TuileStat: View {
    let étiquette: String
    let valeur: String
    var contexte: String? = nil
    var symbole: String? = nil
    /// Vrai quand ce nombre demande un regard. Il prend alors la couleur d'avertissement, avec
    /// son symbole.
    var àRegarder = false
    /// La couleur d'identité du symbole (voir `CapteurID.teinte`). Nil : gris, comme avant.
    /// Le nombre, lui, garde l'encre du texte : seule l'attention le colore.
    var teinte: Color? = nil
    var ouvre: (() -> Void)? = nil

    @State private var survolée = false

    var body: some View {
        let carte = VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 7) {
                if let symbole {
                    if let couleur = àRegarder ? Color.orange : teinte {
                        PastilleSymbole(symbole: symbole, teinte: couleur, côté: 20)
                    } else {
                        Image(systemName: symbole)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Text(étiquette)
                    .font(.caption).foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer(minLength: 0)
                if ouvre != nil {
                    // Le chevron n'apparaît qu'au survol : une flèche permanente sur six tuiles
                    // ferait six flèches à regarder, et l'accueil en a déjà assez à montrer.
                    Image(systemName: "chevron.right")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.tertiary)
                        .opacity(survolée ? 1 : 0)
                }
            }
            // Chiffres proportionnels, pas tabulaires : une valeur isolée à cette taille paraît
            // lâche quand chaque chiffre occupe la largeur d'un zéro. Le tabulaire est pour les
            // colonnes qui doivent s'aligner, pas pour un nombre seul.
            Text(valeur)
                .font(.system(size: 26, weight: .semibold))
                .foregroundStyle(àRegarder ? Color.orange : Color.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            if let contexte {
                Text(contexte)
                    .font(.caption2).foregroundStyle(.tertiary)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 14).padding(.vertical, 12)
        .surfaceDeCarte()
        // 1 point de bordure au survol, dans la teinte de la tuile : c'est le seul signe que la
        // carte est un bouton, et il suffit. Un fond qui change ferait clignoter six tuiles.
        .overlay {
            if survolée && ouvre != nil {
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(àRegarder ? Color.orange.opacity(0.7) : Color.secondary.opacity(0.5),
                                  lineWidth: 1)
            }
        }
        .contentShape(.rect)

        if let ouvre {
            Button(action: ouvre) { carte }
                .buttonStyle(.plain)
                .onHover { survolée = $0 }
                .animation(.snappy(duration: 0.12), value: survolée)
        } else {
            carte
        }
    }
}

// MARK: Le cadre d'appel d'une section

extension View {
    /// Le cadre est dessiné 8 points À L'EXTÉRIEUR de la section, donc il n'écarte rien et la
    /// mise en page ne bouge pas quand il apparaît.
    func appelée(_ oui: Bool) -> some View {
        overlay {
            if oui {
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(Color.green, lineWidth: 2)
                    .padding(-8)
                    .allowsHitTesting(false)
            }
        }
        .animation(.snappy, value: oui)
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

