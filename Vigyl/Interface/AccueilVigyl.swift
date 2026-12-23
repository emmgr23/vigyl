//  AccueilVigyl.swift
//  Vigyl
//
//  CE QUI RASSURE SANS MENTIR, C'EST DE VOIR LES YEUX OUVERTS : ce qui est regardé, combien, et
//  depuis quand. Un capteur qui dort se voit alors tout seul, et c'est la seule chose qui devrait
//  inquiéter quelqu'un.

import SwiftUI

// MARK: Une ligne par chose regardée

/// Ce qu'une ligne de l'accueil affiche. Le nombre et la date viennent TOUJOURS d'une mesure ;
/// `nil` en date veut dire « ce capteur n'a jamais tourné », ce qui s'écrit et ne se cache pas.
nonisolated struct ChoseRegardée: Identifiable, Sendable {
    let id: String
    let titre: String
    let précision: String      // comment c'est lu, en une ligne
    let valeur: String
    let dernierPassage: Date?
    let raisonAveugle: String?  // non nil quand le capteur ne voit rien, et il le dit (D5)
    let capteur: CapteurID
}

/// Sept lignes pleine largeur coûtaient environ 380 points de hauteur pour porter sept nombres.
/// En carreaux de 220 points de large, la même information tient sur une ou deux rangées selon la
/// fenêtre, soit 90 à 180 points. C'est le même contenu, exactement, rangé autrement : rien n'est
/// retiré, et la valeur reste l'élément le plus gros du carreau.
///
/// Le point vert n'est JAMAIS seul : le délai est écrit à côté, en toutes lettres. C'est la règle
/// des couleurs du projet, et elle vaut ici comme ailleurs.
struct CarreauRegardé: View {
    let chose: ChoseRegardée
    let maintenant: Date
    let ouvre: () -> Void

    /// 10 secondes, comme `LigneRegardée` : au delà, un capteur qui passe toutes les 2 s a raté
    /// quatre tours et le point s'éteint.
    private static let fraîcheur: TimeInterval = 10

    private var frais: Bool {
        guard let d = chose.dernierPassage else { return false }
        return maintenant.timeIntervalSince(d) < Self.fraîcheur
    }

    private var quand: String {
        guard let d = chose.dernierPassage else { return String(localized: "jamais", comment: "Dernier passage d'un capteur") }
        return maintenant.timeIntervalSince(d) < 2 ? String(localized: "à l'instant", comment: "Texte de Vigyl") : Relatif.texte(d, depuis: maintenant)
    }

    var body: some View {
        Button(action: ouvre) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(chose.valeur)
                        .font(.system(.title2, design: .rounded).weight(.medium).monospacedDigit())
                        .foregroundStyle(chose.raisonAveugle == nil ? Color.primary : Color.orange)
                    Spacer(minLength: 4)
                    Circle()
                        .fill(frais ? Color.green : Color.secondary.opacity(0.4))
                        .frame(width: 6, height: 6)
                    Text(quand)
                        .font(.caption2).foregroundStyle(.tertiary)
                        .lineLimit(1)
                }
                Text(chose.titre)
                    .font(.callout.weight(.medium)).foregroundStyle(.primary)
                    .lineLimit(1).truncationMode(.tail)
                Text(chose.raisonAveugle ?? chose.précision)
                    .font(.caption2)
                    .foregroundStyle(chose.raisonAveugle == nil ? Color.secondary : Color.orange)
                    .lineLimit(1).truncationMode(.tail)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(Thème.relief, in: .rect(cornerRadius: 10, style: .continuous))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .help("\(chose.titre) : \(chose.raisonAveugle ?? chose.précision). Dernier passage \(quand).")
    }
}

/// Une ligne. Le point vert n'est JAMAIS seul : le délai est écrit à côté, en toutes lettres.
/// C'est la règle des couleurs du projet, et elle vaut ici comme ailleurs.
struct LigneRegardée: View {
    let chose: ChoseRegardée
    let maintenant: Date
    let ouvre: () -> Void

    /// 10 secondes : au delà, un capteur qui passe toutes les 2 s a raté quatre tours, et le point
    /// s'éteint. En deçà, il bat. C'est le seuil qui rend un capteur endormi visible sans le dire.
    private static let fraîcheur: TimeInterval = 10

    private var frais: Bool {
        guard let d = chose.dernierPassage else { return false }
        return maintenant.timeIntervalSince(d) < Self.fraîcheur
    }

    private var quand: String {
        guard let d = chose.dernierPassage else { return String(localized: "jamais", comment: "Dernier passage d'un capteur") }
        let écart = maintenant.timeIntervalSince(d)
        if écart < 2 { return String(localized: "à l'instant", comment: "Texte de Vigyl") }
        return Relatif.texte(d, depuis: maintenant)
    }

    var body: some View {
        Button(action: ouvre) {
            HStack(alignment: .center, spacing: 14) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(chose.titre).font(.body.weight(.medium)).foregroundStyle(.primary)
                    Text(chose.raisonAveugle ?? chose.précision)
                        .font(.caption)
                        .foregroundStyle(chose.raisonAveugle == nil ? Color.secondary : Color.orange)
                        .lineLimit(2)
                }
                Spacer(minLength: 10)
                Text(chose.valeur)
                    .font(.system(.title3, design: .rounded).weight(.medium).monospacedDigit())
                    .foregroundStyle(.primary)
                    .frame(minWidth: 84, alignment: .trailing)
                HStack(spacing: 6) {
                    Circle()
                        .fill(frais ? Color.green : Color.secondary.opacity(0.45))
                        .frame(width: 6, height: 6)
                    Text(quand)
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(frais ? Color.green : Color.secondary)
                }
                .frame(minWidth: 96, alignment: .trailing)
            }
            .padding(.vertical, 11)
            .padding(.horizontal, 16)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .explicable(.élémentInterface(clé: "accueil.\(chose.id)"))
    }
}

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
                Label("Les règles ne sont pas chargées. Vigyl ne lit rien du contenu des fichiers tant que c'est le cas, et elle le dit plutôt que de laisser croire le contraire.",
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
            Text("Quand Apple publie une version, Vigyl repasse les nouvelles règles sur ce qu'elle a déjà vu entrer, pas sur ton disque.")
                .font(.callout).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Text(phraseDuDernierPassage)
                .font(.callout)
                .foregroundStyle(ontRéagi > 0 ? Color.orange : Color.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Text("Vigyl ne parcourt jamais ton disque entier. Elle sait déjà ce qui est arrivé, et quand. « Aucune règle n'a réagi » est une mesure ; « ce fichier est sain » est une promesse que Vigyl ne fait pas.")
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

/// LE VERDICT, EN MOTS SIMPLES, EN TÊTE DE L'ACCUEIL. Même demande du 6 octobre 2026. Avant, la
/// seule trace d'une alerte sur l'accueil était une phrase de corps de texte, orange, sous le titre :
/// lisible pour qui sait déjà quoi chercher. Trois tons seulement, et le calme n'est jamais vert ni
/// « protégé » (D5) : Vigyl dit ce qu'il voit, pas que le Mac est sain.
struct BandeauDeVigilance: View {
    enum Ton { case calme, àRegarder, alerte }
    let ton: Ton
    let titre: String
    let phrase: String
    var libelléAction: String = ""
    var action: (() -> Void)? = nil

    private var teinte: Color {
        switch ton {
        case .calme: .secondary
        case .àRegarder: .orange
        case .alerte: .red
        }
    }

    private var symbole: String {
        switch ton {
        case .calme: "eye"
        case .àRegarder: "exclamationmark.circle.fill"
        case .alerte: "exclamationmark.octagon.fill"
        }
    }

    var body: some View {
        if let action {
            Button(action: action) { contenu.contentShape(.rect(cornerRadius: 14)) }
                .buttonStyle(.plain)
        } else {
            contenu
        }
    }

    private var contenu: some View {
        HStack(alignment: .center, spacing: 14) {
            Image(systemName: symbole)
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(teinte)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 4) {
                Text(titre)
                    .font(.system(.title3, design: .rounded).weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                Text(phrase)
                    .font(.callout).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 12)
            if action != nil, !libelléAction.isEmpty {
                HStack(spacing: 4) {
                    Text(libelléAction)
                    Image(systemName: "chevron.right").font(.caption.weight(.semibold))
                }
                .font(.callout.weight(.medium))
                .foregroundStyle(ton == .calme ? Color.accentColor : teinte)
                .fixedSize()
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        // Données sur fond opaque, pas de verre. 10 % de teinte : assez pour qu'une alerte se voie
        // d'un regard en mode clair comme en mode sombre, pas assez pour couvrir le texte.
        .background(teinte.opacity(ton == .calme ? 0.06 : 0.10), in: .rect(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(teinte.opacity(0.25), lineWidth: 1))
        .accessibilityElement(children: .combine)
    }
}

struct LignePointDAttention: View {
    let point: PointDAttention
    let ouvre: () -> Void
    /// « J'ai vu », seulement pour les alertes qui n'ont pas de geste dans leur rubrique.
    var marqueVu: (() -> Void)? = nil
    /// Ouvre le journal de bord sur le fait de cette carte : revenir sur ce qui s'est passé.
    var ouvreJournal: (() -> Void)? = nil

    private var teinte: Color { point.grave ? .red : .orange }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            // Le contenu ouvre la rubrique ; « J'ai vu » est un bouton à part, à droite, et non un
            // bouton dans un bouton, dont le clic irait à l'un ou à l'autre selon la version.
            Button(action: ouvre) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        // 15 points : le nom de la chose est ce qui doit se lire en premier, et à
                        // la taille du corps de texte il se noyait dans la phrase qui le suit.
                        Text(point.titre)
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(.primary)
                            .fixedSize(horizontal: false, vertical: true)
                        if let i = point.identifiant, !i.isEmpty {
                            Text(i).font(.caption2.monospaced()).foregroundStyle(.tertiary)
                                .lineLimit(1).truncationMode(.middle)
                                .textSelection(.enabled)
                        }
                    }
                    Text(point.pourquoi)
                        .font(.callout).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if let extrait = point.extrait { ExtraitDeCommande(texte: extrait) }
                    if let conseil = point.conseil {
                        // En couleur du texte et non en gris : c'est la ligne qu'un débutant lit.
                        Text("**Que faire :** \(conseil)")
                            .font(.callout).foregroundStyle(.primary)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 3)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            VStack(alignment: .trailing, spacing: 8) {
                Text(point.étiquette)
                    .font(.caption2.weight(.semibold))
                    .textCase(.uppercase).kerning(0.6)
                    .foregroundStyle(teinte)
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .overlay(Capsule().strokeBorder(teinte, lineWidth: 1))
                    .fixedSize()
                if let marqueVu {
                    Button("J'ai vu", action: marqueVu)
                        .buttonStyle(.glass)
                        .controlSize(.small)
                        .help(String(localized: "Retire cette alerte de l'accueil. Le Journal la garde.", comment: "Aide du bouton J'ai vu d'une alerte de l'accueil"))
                }
                if let ouvreJournal {
                    Button(action: ouvreJournal) {
                        Label("Journal de bord", systemImage: "clock.arrow.circlepath")
                    }
                    .buttonStyle(.link)
                    .font(.caption)
                    .help(String(localized: "Revoir ce qui s'est passé exactement, et à quel moment.", comment: "Aide du lien Journal de bord d'une carte de l'accueil"))
                }
            }
        }
        // 10 points au lieu de 13 : avec deux lignes de texte au lieu de trois, l'air d'origine
        // rendait l'entrée plus haute que son contenu.
        .padding(.vertical, 10)
        .padding(.leading, 15)
        .padding(.trailing, 14)
        // Haut ET large : dans la grille de l'accueil, deux entrées côte à côte prennent la
        // hauteur de la plus haute, sinon leurs fonds finissent à deux hauteurs différentes.
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Thème.relief, in: .rect(cornerRadius: 10, style: .continuous))
        .overlay(alignment: .leading) {
            UnevenRoundedRectangle(topLeadingRadius: 10, bottomLeadingRadius: 10,
                                   bottomTrailingRadius: 0, topTrailingRadius: 0)
                .fill(teinte)
                .frame(width: 3)
        }
        .explicable(.élémentInterface(clé: "accueil.attention"))
    }
}

