//  VueConnexions.swift
//  Vigyl
//
//  Les connexions vers les modèles. Vigyl n'en a AUCUNE par défaut, et la page le dit en face :
//  sans modèle, Vigyl détecte exactement pareil, elle explique moins bien. Un mode inférieur ne
//  dégrade jamais la détection.
//
//  Chaque chiffre affiché ici est un compteur, pas une estimation, SAUF le coût, qui est marqué
//  comme estimé partout où il apparaît.

import Charts
import SwiftUI

struct VueConnexions: View {
    @Environment(MagasinConnexions.self) private var magasin
    @State private var enÉdition: ConnexionIA?
    @State private var enCréation: ConnexionIA?
    @State private var refus: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                if let e = magasin.erreur {
                    Label("Le fichier des connexions est illisible. Rien n'a été écrit par dessus : \(e)",
                          systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red).font(.callout)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if magasin.connexions.isEmpty {
                    ancrage
                } else {
                    ForEach(magasin.connexions) { c in
                        CarteConnexion(connexion: c,
                                       modifier: { enÉdition = c },
                                       supprimer: { supprime(c) },
                                       basculer: { refus = magasin.bascule(c) })
                    }
                }

                if let refus {
                    Label(refus, systemImage: "hand.raised.fill")
                        .font(.callout).foregroundStyle(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                }

                catalogue
            }
            .padding(20)
        }
        .sheet(item: $enÉdition) { c in
            FeuilleConnexion(connexion: c, estNouvelle: false).environment(magasin)
        }
        .sheet(item: $enCréation) { c in
            FeuilleConnexion(connexion: c, estNouvelle: true).environment(magasin)
        }
    }

    // MARK: Ce que la page dit quand il n'y a rien

    private var ancrage: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Aucune connexion. C'est le réglage par défaut, et c'est voulu.", systemImage: "circle.slash")
                .font(.callout)
            Text("Sans modèle, Vigyl détecte exactement pareil : elle explique moins bien, elle ne voit pas moins. Une app de sécurité qui exigerait un service tiers aurait un capteur aveugle dès l'installation.")
                .font(.callout).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Text("Un modèle branché ici EXPLIQUE, PROPOSE et TRADUIT. Il ne décide jamais : sa sortie n'est que du texte affiché, à côté des faits mesurés et jamais mélangée avec eux.")
                .font(.callout).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary.opacity(0.3), in: .rect(cornerRadius: 12))
    }

    // MARK: Le catalogue

    private var catalogue: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Ajouter une connexion").font(.headline)
            Text("Ce sont des raccourcis de saisie, pas des dépendances. Vigyl ne parle à aucun de ces services tant que tu n'as pas créé la connexion et saisi ta clé toi même.")
                .font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(FournisseurIA.allCases) { f in
                Button {
                    enCréation = .nouvelle(f)
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: f.symbole)
                            .font(.title3).frame(width: 28)
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(f.nom).font(.callout.weight(.medium))
                                Text(f.étiquette)
                                    .font(.caption2)
                                    .padding(.horizontal, 6).padding(.vertical, 2)
                                    .background(.quaternary, in: .capsule)
                            }
                            Text(f.sousTitre).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: "plus").foregroundStyle(.secondary)
                    }
                    .contentShape(.rect)
                    .padding(12)
                }
                .buttonStyle(.plain)
                .background(.quaternary.opacity(0.25), in: .rect(cornerRadius: 10))
            }
        }
    }

    private func supprime(_ c: ConnexionIA) {
        do { try magasin.supprime(c) } catch { refus = String(describing: error) }
    }
}

// MARK: La carte d'une connexion

/// LE GRAIN DU GRAPHIQUE D'USAGE.
///
/// Les nombres de pas sont choisis pour que CHAQUE BARRE GARDE SON LIBELLÉ : 14 jours, 12 semaines
/// ou 6 mois tiennent dans la largeur d'une carte sans que les dates se chevauchent. Au delà, l'axe
/// se met à sauter des graduations et on ne sait plus quel jour on regarde, ce qui était le défaut
/// de la version précédente.
private enum GrainUsage: String, CaseIterable, Identifiable {
    case jour, semaine, mois

    var id: String { rawValue }

    var titre: String {
        switch self {
        case .jour: String(localized: "Jour", comment: "Fenêtre du graphique")
        case .semaine: String(localized: "Semaine", comment: "Fenêtre du graphique")
        case .mois: String(localized: "Mois", comment: "Fenêtre du graphique")
        }
    }

    var composant: Calendar.Component {
        switch self {
        case .jour: .day
        case .semaine: .weekOfYear
        case .mois: .month
        }
    }

    /// Combien de pas la fenêtre couvre, le pas courant compris.
    var pas: Int {
        switch self {
        case .jour: 14
        case .semaine: 12
        case .mois: 6
        }
    }

    var format: Date.FormatStyle {
        switch self {
        case .jour: .dateTime.day().month(.defaultDigits)
        case .semaine: .dateTime.day().month(.defaultDigits)
        case .mois: .dateTime.month(.abbreviated)
        }
    }

    /// Le début du pas qui contient cette date. C'est la clé de regroupement ET la borne du domaine.
    func début(de date: Date, _ cal: Calendar) -> Date {
        switch self {
        case .jour: cal.startOfDay(for: date)
        case .semaine: cal.dateInterval(of: .weekOfYear, for: date)?.start ?? cal.startOfDay(for: date)
        case .mois: cal.dateInterval(of: .month, for: date)?.start ?? cal.startOfDay(for: date)
        }
    }
}

private struct CarteConnexion: View {
    @Environment(MagasinConnexions.self) private var magasin
    let connexion: ConnexionIA
    /// Le grain du graphique. Par jour au départ : c'est la question qu'on se pose le plus souvent,
    /// « combien aujourd'hui ».
    @State private var grain: GrainUsage = .jour
    let modifier: () -> Void
    let supprimer: () -> Void
    let basculer: () -> Void

    private var usage: UsageConnexion { magasin.usage(de: connexion) }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            entête
            chiffreDominant
            tuiles
            graphique
            piedDePage
        }
        .padding(16)
        .background(.quaternary.opacity(0.25), in: .rect(cornerRadius: 12))
    }

    private var entête: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: connexion.fournisseur.symbole).font(.title3).frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(connexion.nom).font(.headline)
                Text(connexion.fournisseur.nom + (connexion.modèle.isEmpty ? "" : " · " + connexion.modèle))
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                if let e = connexion.prixEntrée, let s = connexion.prixSortie {
                    Text("\(e.formatted()) / \(s.formatted()) le million")
                        .font(.caption).foregroundStyle(.secondary)
                } else if !connexion.fournisseur.estLocal {
                    Text("tarif non renseigné").font(.caption).foregroundStyle(.tertiary)
                }
                Text("\(usage.requêtesTotales) requêtes").font(.caption).foregroundStyle(.secondary)
            }
            Button(connexion.active ? "Active" : "Connecter", action: basculer)
                .buttonStyle(connexion.active ? AnyButtonStyle(.glassProminent) : AnyButtonStyle(.glass))
                .controlSize(.small)
            Button(action: modifier) { Image(systemName: "pencil") }
                .buttonStyle(.glass).controlSize(.small)
            Button(role: .destructive, action: supprimer) { Image(systemName: "trash") }
                .buttonStyle(.glass).controlSize(.small)
        }
    }

    private var chiffreDominant: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(usage.jetonsTotaux.formatted())
                .font(.system(size: 34, weight: .semibold).monospacedDigit())
            Text("jetons sur les \(UsageConnexion.joursGardés) derniers jours, depuis le \(usage.depuis.formatted(date: .abbreviated, time: .omitted))")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private var tuiles: some View {
        HStack(spacing: 12) {
            Tuile(titre: String(localized: "ENTRÉE", comment: "Jetons envoyés au modèle"),
                  valeur: usage.jetonsEntréeTotaux.formatted(),
                  détail: usage.jetonsEnCacheTotaux > 0 ? String(localized: "\(usage.jetonsEnCacheTotaux.formatted()) depuis le cache", comment: "Texte de Vigyl") : nil)
            Tuile(titre: String(localized: "SORTIE", comment: "Jetons rendus par le modèle"), valeur: usage.jetonsSortieTotaux.formatted(), détail: nil)
            if let coût = usage.coûtEstimé(connexion) {
                Tuile(titre: String(localized: "COÛT ESTIMÉ", comment: "Texte de Vigyl"),
                      valeur: coût.formatted(.currency(code: "USD").precision(.fractionLength(3))),
                      détail: String(localized: "estimation, cache au tarif réduit", comment: "Texte de Vigyl"))
            } else {
                Tuile(titre: String(localized: "COÛT", comment: "Coût d'une connexion"), valeur: String(localized: "inconnu", comment: "Coût inconnu"),
                      détail: connexion.fournisseur.estLocal ? String(localized: "modèle local, rien à facturer", comment: "Texte de Vigyl") : String(localized: "tarif non renseigné", comment: "Texte de Vigyl"))
            }
        }
    }

    /// LE GRAPHIQUE.
    private var graphique: some View {
        let cal = Calendar.current
        let pasCourant = grain.début(de: Date(), cal)
        let débutFenêtre = cal.date(byAdding: grain.composant, value: -(grain.pas - 1), to: pasCourant) ?? pasCourant
        // La borne droite est la FIN du pas courant, pas son début : c'est ce qui recolle la barre.
        let finFenêtre = cal.date(byAdding: grain.composant, value: 1, to: pasCourant) ?? pasCourant

        // Les journées du fichier, regroupées au grain choisi. Une barre par pas, jamais une barre
        // par appel : deux appels le même jour font une barre, pas deux.
        let barres = Dictionary(grouping: usage.journées.filter { $0.jour >= débutFenêtre },
                                by: { grain.début(de: $0.jour, cal) })
            .map { (pas: $0.key,
                    jetons: $0.value.reduce(0) { $0 + $1.jetonsTotaux },
                    requêtes: $0.value.reduce(0) { $0 + $1.requêtes }) }
            .sorted { $0.pas < $1.pas }

        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Picker("Grain", selection: $grain) {
                    ForEach(GrainUsage.allCases) { Text($0.titre).tag($0) }
                }
                .pickerStyle(.segmented).labelsHidden().fixedSize()
                Spacer()
                Text(barres.isEmpty
                     ? String(localized: "aucun appel sur cette fenêtre", comment: "Texte de Vigyl")
                     : String(localized: "\(barres.reduce(0) { $0 + $1.requêtes }) requêtes", comment: "Accordé au pluriel par le catalogue") + ", " + String(localized: "\(Nombre.lisible(barres.reduce(0) { $0 + $1.jetons })) jetons sur cette fenêtre", comment: "Texte de Vigyl"))
                    .font(.caption).foregroundStyle(.secondary)
            }

            Chart(barres, id: \.pas) { b in
                BarMark(x: .value(grain.titre, b.pas, unit: grain.composant),
                        y: .value("Jetons", b.jetons))
                    .annotation(position: .top, alignment: .center) {
                        // Le chiffre à côté de la barre : une barre seule au milieu d'un graphique
                        // vide ne dit pas combien elle vaut, et l'axe est trop grossier pour ça.
                        Text("\(b.jetons)").font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
                    }
            }
            .chartXScale(domain: débutFenêtre...finFenêtre)
            .chartXAxis {
                AxisMarks(values: .stride(by: grain.composant)) { valeur in
                    AxisGridLine()
                    AxisValueLabel(format: grain.format, centered: true)
                        .font(.caption2)
                }
            }
            .chartYAxis { AxisMarks(position: .trailing) }
            .frame(height: 130)
            .overlay {
                if barres.isEmpty {
                    Text("Aucun appel sur la période. Ce n'est pas « zéro dépense », c'est « aucun appel ».")
                        .font(.caption).foregroundStyle(.tertiary)
                }
            }

            Text("Le compteur garde \(UsageConnexion.joursGardés) jours. Au delà, une journée sort du fichier et ne peut plus être affichée.")
                .font(.caption2).foregroundStyle(.tertiary)
        }
    }

    private var piedDePage: some View {
        HStack {
            if let plafond = connexion.plafondJournalier {
                Text("Plafond : \(usage.requêtesDuJour(maintenant: Date())) / \(plafond) requêtes aujourd'hui")
                    .font(.caption)
                    .foregroundStyle(magasin.plafondAtteint(connexion) ? .orange : .secondary)
            }
            Spacer()
            Button("Réinitialiser le compteur") { magasin.remetÀZéro(connexion) }
                .buttonStyle(.glass).controlSize(.small)
        }
    }
}

private struct Tuile: View {
    let titre: String
    let valeur: String
    let détail: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(titre).font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
            Text(valeur).font(.title3.monospacedDigit())
            if let détail {
                Text(détail).font(.caption2).foregroundStyle(.tertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(.quaternary.opacity(0.3), in: .rect(cornerRadius: 8))
    }
}

/// Efface le type d'un style de bouton, pour choisir entre verre et verre proéminent selon l'état.
private struct AnyButtonStyle: PrimitiveButtonStyle {
    private let appliquer: (Configuration) -> AnyView

    init<S: PrimitiveButtonStyle>(_ style: S) {
        appliquer = { configuration in
            AnyView(Button(configuration).buttonStyle(style))
        }
    }

    func makeBody(configuration: Configuration) -> some View { appliquer(configuration) }
}

#Preview("Connexions") {
    VueConnexions()
        .environment(MagasinConnexions(racine: URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("VigylAperçu", isDirectory: true)))
        .frame(width: 840, height: 760)
}
