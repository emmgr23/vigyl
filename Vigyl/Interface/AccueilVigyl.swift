//  AccueilVigyl.swift
//  Vigyl
//
//  CE QUI RASSURE SANS MENTIR, C'EST DE VOIR LES YEUX OUVERTS : ce qui est regardé, combien, et
//  depuis quand. Un capteur qui dort se voit alors tout seul, et c'est la seule chose qui devrait
//  inquiéter quelqu'un.

import SwiftUI

// MARK: Une ligne par chose regardée

// MARK: La carte des règles d'Apple

/// LA CARTE QUI PORTE LE PLUS. C'est l'écran que tous les antivirus mettent en avant, sauf que
/// celui ci est vrai et vérifiable : la version vient de `/usr/bin/xprotect`, le nombre de règles
/// du compilateur, la date d'installation du système de fichiers, et la croissance de relevés que
/// Vigyl a pris elle même, un par version.
struct CarteRèglesDApple: View {
    let règles: ÉtatRègles?
    let historique: [RelevéRègles]
    let analysesDuJour: Int
    let ontRéagi: Int
    let msAnalyses: Int
    let maintenant: Date
    let vérification: VérificationXProtect?
    let vérifie: () -> Void
    let ouvre: () -> Void
    var compacte = false

    /// 30 jours : Apple publie une version toutes les deux à trois semaines (5341, 5351, 5353,
    /// 5356, 5358, 5360 entre juillet et septembre 2026). Au delà d'un mois, ce n'est pas Apple
    /// qui se repose, c'est la mise à jour qui est cassée, et le point cesse d'être vert.
    private static let joursDeFraîcheur = 30

    private var fraîche: Bool {
        guard let v = règles?.versionXProtect else { return false }
        return v.jours(depuis: maintenant) <= Self.joursDeFraîcheur
    }

    var body: some View {
        if compacte { versionCompacte } else { versionComplète }
    }

    private var versionCompacte: some View {
        VStack(alignment: .leading, spacing: 8) {
            enTête
            leRésultatDeVérification
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                if let r = règles {
                    Text("\(r.règlesTotales)")
                        .font(.system(.title2, design: .rounded).weight(.semibold).monospacedDigit())
                    Text("règles · XProtect \(r.versionXProtect?.numéro ?? String(localized: "version non reconnue"))")
                        .font(.callout).foregroundStyle(.secondary)
                    if let premier = historique.first, let dernier = historique.last, premier.version != dernier.version {
                        Text("·").foregroundStyle(.tertiary)
                        Text("+\(dernier.règles - premier.règles) depuis le \(premier.relevéLe.formatted(.dateTime.day().month(.wide).locale(Langue.locale)))")
                            .font(.callout).foregroundStyle(.secondary)
                    }
                    Text("·").foregroundStyle(.tertiary)
                    if ontRéagi > 0 {
                        Text("\(ontRéagi) fichiers reconnus par une règle")
                            .font(.callout.weight(.semibold)).foregroundStyle(Color.red)
                    } else {
                        Text("aucun des \(analysesDuJour) fichiers analysés n'a réagi")
                            .font(.callout).foregroundStyle(.secondary)
                    }
                } else {
                    Label("Les règles ne sont pas chargées : Vigyl ne lit rien du contenu des fichiers.", systemImage: "eye.slash")
                        .font(.callout).foregroundStyle(Color.orange)
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
            }
            .lineLimit(1)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .surfaceDeCarte()
        .contentShape(.rect)
        .onTapGesture(perform: ouvre)
        .explicable(.élémentInterface(clé: "accueil.règles"))
    }

    private var versionComplète: some View {
        VStack(alignment: .leading, spacing: 0) {
            enTête
            leRésultatDeVérification
            if let r = règles {
                leNombre(r)
                laCroissance(r)
                FriseDesRègles(relevés: historique, maintenant: maintenant)
                    .padding(.top, 12)
                if !r.familles.isEmpty { lesFamilles(r.familles) }
            } else {
                // D5 : un capteur qui ne voit rien n'est JAMAIS vert, et il dit pourquoi.
                Label("Les règles ne sont pas chargées. Vigyl ne lit rien du contenu des fichiers tant que c'est le cas, et il le dit plutôt que de laisser croire le contraire.",
                      systemImage: "eye.slash")
                    .font(.callout).foregroundStyle(Color.orange)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 12)
            }

            Divider().padding(.vertical, 14)

            leRescan
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .surfaceDeCarte()
        .contentShape(.rect)
        .onTapGesture(perform: ouvre)
        .explicable(.élémentInterface(clé: "accueil.règles"))
    }

    private var enTête: some View {
        HStack(alignment: .firstTextBaseline) {
            Text("Règles d'Apple, écrites pour macOS")
                .font(.callout.weight(.semibold))
            Spacer(minLength: 8)
            if let v = règles?.versionXProtect {
                HStack(spacing: 6) {
                    Circle()
                        .fill(fraîche ? Color.green : Color.orange)
                        .frame(width: 6, height: 6)
                    Text(texteDeMiseÀJour(v))
                        .font(.caption)
                        .foregroundStyle(fraîche ? Color.green : Color.orange)
                }
            }
            leBoutonVérifier
        }
    }

    private var leBoutonVérifier: some View {
        let enCours = vérification == .enCours
        return Button(action: vérifie) {
            HStack(spacing: 4) {
                // Largeur fixe de 12 points pour l'icône comme pour la roue : le mot ne bouge pas
                // quand l'une remplace l'autre.
                ZStack {
                    if enCours { ProgressView().controlSize(.mini) }
                    else { Image(systemName: "arrow.clockwise") }
                }
                .frame(width: 12)
                Text(enCours ? "Vérification…" : "Vérifier")
            }
            .font(.caption)
        }
        .buttonStyle(.borderless)
        .foregroundStyle(.secondary)
        .disabled(enCours)
        .help(Text("Demander à Apple s'il existe une version plus récente de ses règles"))
        .padding(.leading, 10)
    }

    /// Le résultat du dernier geste, sous l'en tête. Vert seulement quand une version nouvelle a
    /// réellement été installée et compilée ; sinon neutre, parce que « rien de nouveau » n'est ni
    /// une bonne ni une mauvaise nouvelle, et qu'un refus de macOS n'est pas une alerte.
    @ViewBuilder
    private var leRésultatDeVérification: some View {
        if case .faite(_, let texte, let issue) = vérification {
            VStack(alignment: .leading, spacing: 6) {
                Label {
                    Text(texte).fixedSize(horizontal: false, vertical: true)
                } icon: {
                    Image(systemName: Self.icône(issue))
                }
                .foregroundStyle(issue == .installée ? Color.green : Color.secondary)
                if issue == .proposée, let panneau = Vigie.panneauMiseÀJour {
                    Link(destination: panneau) {
                        Label("Ouvrir Mise à jour de logiciels", systemImage: "arrow.up.forward.app")
                    }
                    .padding(.leading, 20)
                }
            }
            .font(.caption)
            .padding(.top, 6)
            .transition(.opacity)
        }
    }

    private static func icône(_ issue: IssueVérification) -> String {
        switch issue {
        case .installée: "arrow.down.circle.fill"
        case .proposée: "arrow.down.circle"
        case .àJour: "checkmark.circle"
        case .impossible: "exclamationmark.circle"
        }
    }

    private func texteDeMiseÀJour(_ v: VersionXProtect) -> String {
        switch v.jours(depuis: maintenant) {
        case 0: String(localized: "mise à jour aujourd'hui", comment: "Texte de Vigyl")
        case 1: String(localized: "mise à jour hier", comment: "Texte de Vigyl")
        case let j where j <= Self.joursDeFraîcheur: String(localized: "mise à jour il y a \(j) jours", comment: "Texte de Vigyl")
        case let j: String(localized: "dernière mise à jour il y a \(j) jours", comment: "Texte de Vigyl")
        }
    }

    /// 40 points : le nombre est le seul élément de l'accueil qui doit se lire de loin. Mesuré
    /// contre la largeur minimale de la fenêtre, un total à quatre chiffres tient encore.
    private func leNombre(_ r: ÉtatRègles) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 9) {
            Text("\(r.règlesTotales)")
                .font(.system(size: 40, weight: .semibold, design: .rounded).monospacedDigit())
                .foregroundStyle(.primary)
            Text("règles · XProtect \(r.versionXProtect?.numéro ?? String(localized: "version non reconnue"))")
                .font(.callout).foregroundStyle(.secondary)
        }
        .padding(.top, 12)
    }

    /// LA PHRASE DE CROISSANCE, et elle n'existe QUE s'il y a deux relevés. Avec un seul point,
    /// Vigyl dit qu'elle attend la prochaine version d'Apple plutôt que d'inventer une pente.
    @ViewBuilder
    private func laCroissance(_ r: ÉtatRègles) -> some View {
        let compilation = String(localized: "Compilées en \(r.duréeCompilationMs) ms au lancement.", comment: "Texte de Vigyl")
        if let premier = historique.first, let dernier = historique.last,
           premier.version != dernier.version {
            let écart = dernier.règles - premier.règles
            let depuis = premier.relevéLe.formatted(.dateTime.day().month(.wide).locale(Langue.locale))
            Text(écart >= 0
                 ? String(localized: "Apple en a ajouté \(écart) depuis le \(depuis). \(compilation)", comment: "Texte de Vigyl")
                 : String(localized: "Apple en a retiré \(-écart) depuis le \(depuis). \(compilation)", comment: "Texte de Vigyl"))
                .font(.callout).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 4)
        } else {
            Text("Premier relevé. La croissance s'affichera à la prochaine version publiée par Apple. \(compilation)")
                .font(.callout).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 4)
        }
    }

    /// LES FAMILLES, LUES DANS LES NOMS DES RÈGLES D'APPLE. Elles répondent à la seule question
    /// que pose un nombre de 540 : contre QUOI. Une puce porte son compte, parce que « Adload »
    /// sans chiffre ne dit pas si la famille pèse trois règles ou cinquante.
    private func lesFamilles(_ familles: [FamilleRègles]) -> some View {
        HStack(spacing: 6) {
            ForEach(familles) { f in
                Text(f.règles > 0 ? "\(f.nom) \(f.règles)" : f.nom)
                    .font(.caption2.monospaced())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .padding(.horizontal, 9).padding(.vertical, 3)
                    .overlay(Capsule().strokeBorder(Color.secondary.opacity(0.35), lineWidth: 1))
            }
            Spacer(minLength: 0)
        }
        .padding(.top, 12)
    }

    private var leRescan: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Quand Apple publie une version, Vigyl repasse les nouvelles règles sur ce qu'il a déjà vu entrer, pas sur ton disque.")
                .font(.callout).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Text(phraseDuDernierPassage)
                .font(.callout)
                .foregroundStyle(ontRéagi > 0 ? Color.orange : Color.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Text("Vigyl ne parcourt jamais ton disque entier. Il sait déjà ce qui est arrivé, et quand. « Aucune règle n'a réagi » est une mesure ; « ce fichier est sain » est une promesse que Vigyl ne fait pas.")
                .font(.caption).foregroundStyle(.tertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var phraseDuDernierPassage: String {
        guard analysesDuJour > 0 else { return String(localized: "Aucun fichier repassé pour l'instant.", comment: "Texte de Vigyl") }
        // La durée n'est affichée que si elle a été mesurée : une analyse sans durée est une
        // analyse qu'on n'a pas chronométrée, pas une analyse instantanée.
        let durée = msAnalyses > 0
            ? String(localized: " en \((Double(msAnalyses) / 1000).formatted(.number.precision(.fractionLength(1)))) s", comment: "Texte de Vigyl")
            : ""
        let quoi = String(localized: "\(analysesDuJour) fichiers repassés", comment: "Accordé au pluriel par le catalogue") + durée
        return ontRéagi == 0
            ? String(localized: "Dernière fois : \(quoi), aucune règle n'a réagi.", comment: "Texte de Vigyl")
            : String(localized: "Dernière fois : \(quoi), \(ontRéagi) ont fait réagir une règle.", comment: "Texte de Vigyl")
    }
}

/// LA FRISE. Une barre par version de XProtect que Vigyl a comptée elle même, la dernière en vert.
///
/// L'ÉCHELLE EST RESSERRÉE, ET C'EST ÉCRIT. De 527 à 540 règles, une échelle partant de zéro rend
/// deux barres identiques et ne montre rien ; une échelle resserrée montre l'écart mais exagère la
/// pente. Les deux sont des choix, un seul est honnête : resserrer ET le dire, avec les valeurs
/// écrites au dessus tant qu'elles tiennent.
/// LA CROISSANCE DES RÈGLES D'APPLE, EN SPARKLINE.
///
/// Il avait raison et le défaut était structurel, pas cosmétique : chaque barre portait
/// `.frame(maxWidth: .infinity)`, donc avec DEUX relevés chaque barre occupait la moitié de la
/// carte, soit près de 700 points de large pour 34 de haut. Une forme qui se dégrade quand les
/// données sont rares est une mauvaise forme : la frise doit se lire pareil avec deux relevés et
/// avec quarante.
///
/// La sparkline n'a pas ce défaut. Sa largeur est bornée, sa hauteur est fixe, et son poids visuel
/// ne dépend pas du nombre de points. Le nombre de règles reste l'élément principal de la carte,
/// la courbe n'est qu'une note de bas de page qui montre une pente.
struct FriseDesRègles: View {
    let relevés: [RelevéRègles]
    let maintenant: Date

    /// 44 points de haut. Assez pour lire une pente, trop peu pour concurrencer le 540 en 40 points.
    private static let hauteur: CGFloat = 44
    /// 340 points de large au maximum. Au delà, une courbe de deux points devient un trait de
    /// plusieurs centaines de points qui traverse la carte sans rien dire de plus.
    private static let largeurMaximale: CGFloat = 340
    /// 1,5 point : le trait d'une sparkline, pas celui d'un graphique. Il se lit sans peser.
    private static let épaisseur: CGFloat = 1.5
    /// 3,5 points de rayon pour le dernier point, le seul marqué : c'est la valeur d'aujourd'hui.
    private static let rayonDuPoint: CGFloat = 3.5
    private static let opacitéDeLAire: Double = 0.22

    var body: some View {
        if relevés.count >= 2 {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .center, spacing: 10) {
                    Text("\(relevés[0].règles)")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.tertiary)
                    courbe
                        .frame(maxWidth: Self.largeurMaximale)
                        .frame(height: Self.hauteur)
                    Text("\(relevés[relevés.count - 1].règles)")
                        .font(.caption.monospacedDigit().weight(.medium))
                        .foregroundStyle(Color.green)
                    Spacer(minLength: 0)
                }
                .help(infobulle)
                Text(String(localized: "Un relevé par version d'XProtect, compté par Vigyl. Échelle resserrée sur l'écart, pas sur zéro.", comment: "Légende de la frise des règles")
                     + (relevés.contains { $0.mesureConsignée != nil }
                        ? String(localized: " Le premier point vient d'une mesure consignée du 7 septembre.", comment: "Texte de Vigyl") : ""))
                    .font(.caption2).foregroundStyle(.tertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// Le détail est dans l'infobulle, plus dans le dessin : une valeur écrite au dessus de chaque
    /// point redevient illisible dès que les relevés s'accumulent. 6 : au delà, l'infobulle elle
    /// même devient un pavé, et seuls les deux bouts et le compte importent.
    private static let relevésDétaillés = 6

    private var infobulle: String {
        let jour: (Date) -> String = { $0.formatted(.dateTime.day().month(.abbreviated).locale(Langue.locale)) }
        guard relevés.count > Self.relevésDétaillés else {
            return relevés.map { String(localized: "XProtect \($0.version) le \(jour($0.relevéLe)) : \($0.règles) règles", comment: "Texte de Vigyl")
                + ($0.mesureConsignée.map { m in " (\(m))" } ?? "") }.joined(separator: "\n")
        }
        let a = relevés[0], b = relevés[relevés.count - 1]
        return String(localized: "\(relevés.count) relevés. XProtect \(a.version) le \(jour(a.relevéLe)) : \(a.règles) règles.", comment: "Texte de Vigyl")
            + String(localized: " XProtect \(b.version) le \(jour(b.relevéLe)) : \(b.règles) règles.", comment: "Texte de Vigyl")
    }

    private var courbe: some View {
        let valeurs = relevés.map { CGFloat($0.règles) }
        let mini = valeurs.min() ?? 0
        let maxi = valeurs.max() ?? 1
        return Canvas { contexte, taille in
            // La marge vaut le rayon du point plus 1 : sans elle, le dernier point serait coupé en
            // deux par le bord droit et par le bord haut.
            let marge = Self.rayonDuPoint + 1
            let largeurUtile = max(taille.width - marge * 2, 1)
            let hauteurUtile = max(taille.height - marge * 2, 1)

            func point(_ i: Int) -> CGPoint {
                let x = marge + largeurUtile * CGFloat(i) / CGFloat(max(valeurs.count - 1, 1))
                // maxi == mini : toutes les versions ont le même compte. La courbe est alors plate
                // et centrée, ce qui est la vérité, plutôt qu'une pente inventée.
                let part = maxi > mini ? (valeurs[i] - mini) / (maxi - mini) : 0.5
                return CGPoint(x: x, y: marge + hauteurUtile * (1 - part))
            }

            var ligne = Path()
            ligne.move(to: point(0))
            for i in 1..<valeurs.count { ligne.addLine(to: point(i)) }

            var aire = ligne
            aire.addLine(to: CGPoint(x: point(valeurs.count - 1).x, y: taille.height))
            aire.addLine(to: CGPoint(x: point(0).x, y: taille.height))
            aire.closeSubpath()
            contexte.fill(aire, with: .linearGradient(
                Gradient(colors: [Color.green.opacity(Self.opacitéDeLAire), Color.green.opacity(0)]),
                startPoint: CGPoint(x: 0, y: 0), endPoint: CGPoint(x: 0, y: taille.height)))

            contexte.stroke(ligne, with: .color(Color.green.opacity(0.9)),
                            style: StrokeStyle(lineWidth: Self.épaisseur, lineCap: .round, lineJoin: .round))

            let dernier = point(valeurs.count - 1)
            let r = Self.rayonDuPoint
            contexte.fill(Path(ellipseIn: CGRect(x: dernier.x - r, y: dernier.y - r, width: r * 2, height: r * 2)),
                          with: .color(Color.green))
        }
        .accessibilityLabel(Text(infobulle))
    }
}

// MARK: Ce qui mérite un regard

/// Une entrée de la liste courte. Elle porte son GESTE ou son état, jamais une couleur seule.
nonisolated struct PointDAttention: Identifiable, Sendable {
    let id: String
    let titre: String
    let pourquoi: String
    let identifiant: String?
    let étiquette: String
    let grave: Bool
    let capteur: CapteurID
    var décidéParEmm: Bool = false
    var conseil: String? = nil
    /// L'identifiant à marquer vu, pour les alertes qui n'ont pas de geste dans leur rubrique.
    var vu: String? = nil
    /// Le fait du journal de bord qui raconte cette carte, quand il est retrouvé.
    var relevé: Relevé.ID? = nil
    /// Le texte en cause (une commande copiée), montré à chasse fixe, gardé en mémoire seulement.
    var extrait: String? = nil
    var sujet: SujetExplicable? = nil
    var sujetÀExpliquer: SujetExplicable? { sujet ?? relevé.map { .relevé(id: $0) } }
}

