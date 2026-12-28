//  AccueilMaintenant.swift
//  Vigyl
//
//  « TON MAC EN CE MOMENT », SUR L'ACCUEIL.
//
//  Rien n'est calculé ici qui ne le soit déjà ailleurs : les relevés de Performance (toutes les
//  10 s, toujours actifs) et la lecture de l'onglet Mémoire, la même classe, plus lente.

import AppKit
import SwiftUI

struct TonMacEnCeMoment: View {
    @Environment(Vigie.self) private var vigie
    let mémoire: LectureMémoire
    /// 2 côte à côte, ou 1 l'une sous l'autre, décidé par l'accueil sur sa largeur mesurée.
    let colonnes: Int
    let ouvrePerformance: () -> Void
    let ouvreMémoire: () -> Void
    let ouvreDisque: () -> Void
    let ouvreRéseau: () -> Void

    static let cadenceMémoire: Duration = .seconds(10)

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ÉtiquetteDeSection(titre: String(localized: "Ton Mac en ce moment", comment: "Section de l'accueil"),
                               précision: String(localized: "clique une carte pour le détail", comment: "Section de l'accueil"))
            if colonnes >= 2 {
                Grid(horizontalSpacing: 14, verticalSpacing: 14) {
                    GridRow { mém; flu }
                    GridRow { dis; rés }
                }
            } else { mém; flu; dis; rés }
        }
    }
    private var mém: some View { CarteMémoireCourte(mémoire: mémoire, ouvre: ouvreMémoire).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading) }
    private var flu: some View { CarteFluidité(ouvre: ouvrePerformance).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading) }
    private var dis: some View { CarteDisque(ouvre: ouvreDisque).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading) }
    private var rés: some View { CarteRéseau(ouvre: ouvreRéseau).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading) }
}

/// Un état en trois couleurs, comme le Moniteur d'activité : vert, orange, rouge.
private enum Niveau3 {
    case bon, tendu, mauvais
    var couleur: Color {
        switch self {
        case .bon: .green
        case .tendu: .orange
        case .mauvais: .red
        }
    }
}

/// Le cadre commun des deux cartes : fond, coins, et le clic sur toute la surface.
private struct CadreDeCarte<Contenu: View>: View {
    let titre: String
    let symbole: String
    /// Depuis quand ces chiffres comptent, quand ce n'est pas « maintenant ».
    var depuis: String? = nil
    let ouvre: () -> Void
    @ViewBuilder let contenu: Contenu

    var body: some View {
        Button(action: ouvre) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    Image(systemName: symbole).foregroundStyle(.secondary)
                    Text(titre).font(.callout.weight(.semibold))
                    if let depuis { Text(depuis).font(.callout).foregroundStyle(.tertiary) }
                    Spacer()
                    Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
                }
                contenu
            }
            .padding(16)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .surfaceDeCarte()
            .contentShape(.rect(cornerRadius: 12))
        }
        .buttonStyle(.plain)
    }
}

/// Un chiffre, sa couleur et une ligne qui dit à quoi le comparer.
private struct Jauge: View {
    let titre: String
    let valeur: String
    let contexte: String
    let niveau: Niveau3?

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Circle().fill(niveau?.couleur ?? Color.secondary.opacity(0.4)).frame(width: 7, height: 7)
                Text(titre).font(.caption.weight(.medium)).foregroundStyle(.secondary)
            }
            Text(valeur)
                .font(.system(.title2, design: .rounded).weight(.semibold).monospacedDigit())
                .lineLimit(1).minimumScaleFactor(0.7)
            Text(contexte).font(.caption).foregroundStyle(.secondary)
                .lineLimit(2).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: La fluidité

private struct CarteFluidité: View {
    @Environment(Vigie.self) private var vigie
    let ouvre: () -> Void
    @State private var lourds: [ProcessusLourd] = []
    /// 5 programmes : la même longueur que la liste de la Mémoire, côte à côte.
    static let programmesMontrés = 5

    var body: some View {
        let heure = vigie.relevésPerformance
        let r = heure.last
        let ws = heure.compactMap(\.windowServerCPU).sorted()
        let médiane = ws.isEmpty ? nil : ws[ws.count / 2]
        let carte = CadreDeCarte(titre: String(localized: "Fluidité", comment: "Carte de l'accueil"), symbole: "gauge.with.dots.needle.67percent", ouvre: ouvre) {
            if let r {
                HStack(alignment: .top, spacing: 14) {
                    Jauge(titre: String(localized: "Processeur", comment: "Carte Fluidité de l'accueil"),
                          valeur: r.cpuOccupé.map { "\(Int($0.rounded())) %" } ?? "?",
                          contexte: r.charge.map { String(localized: "charge \($0.formatted(.number.precision(.fractionLength(1)).locale(Langue.locale))) pour \(SignauxPerformance.cœurs) cœurs", comment: "Tuile Performance") } ?? "",
                          niveau: r.cpuOccupé.map { Self.niveauProcesseur($0) })
                    Jauge(titre: String(localized: "Affichage", comment: "Carte Fluidité de l'accueil"),
                          valeur: r.windowServerCPU.map { "\(Int($0.rounded())) %" } ?? "?",
                          contexte: médiane.map { String(localized: "habituel : \(Int($0.rounded())) %", comment: "Carte Fluidité de l'accueil") } ?? "",
                          niveau: r.windowServerCPU.map { Self.niveauAffichage($0, médiane: médiane) })
                    Jauge(titre: String(localized: "Chaleur", comment: "Tuile Performance"),
                          valeur: Self.chaleur(r.thermique),
                          contexte: String(localized: "état thermique de macOS", comment: "Carte Fluidité de l'accueil"),
                          niveau: r.thermique == 0 ? .bon : (r.thermique == 1 ? .tendu : .mauvais))
                }
                // Une phrase, pour qui ne sait pas lire les trois chiffres.
                Text(Self.phrase(r, médiane: médiane))
                    .font(.callout).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if !lourds.isEmpty { quiPrendLeProcesseur }
            } else {
                Text("Premier relevé dans quelques secondes.").font(.callout).foregroundStyle(.secondary)
            }
        }
        return carte.task {
            #if DEBUG
            if let l = MacFictif.lourds { lourds = l; return }
            #endif
            while !Task.isCancelled {
                let (parCPU, _) = await SignauxPerformance.lourds()
                guard !Task.isCancelled else { return }
                lourds = Array(parCPU.prefix(Self.programmesMontrés))
                do { try await Task.sleep(for: TonMacEnCeMoment.cadenceMémoire) } catch { return }
            }
        }
    }

    private var quiPrendLeProcesseur: some View {
        let plusGros = max(lourds.first?.cpu ?? 1, 1)
        return VStack(alignment: .leading, spacing: 7) {
            // ps compte en cœurs : 100 % veut dire un cœur entier, et un programme peut dépasser 100.
            Text("Qui prend le processeur (100 % = un cœur)").font(.caption.weight(.medium)).foregroundStyle(.secondary)
            ForEach(lourds, id: \.pid) { p in
                let app = NSRunningApplication(processIdentifier: p.pid)
                HStack(spacing: 10) {
                    Group {
                        if let icône = app?.icon {
                            Image(nsImage: icône).resizable().interpolation(.high)
                        } else {
                            Image(systemName: "gearshape.2").font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary)
                        }
                    }
                    .frame(width: 18, height: 18)
                    Text(app?.localizedName ?? p.nom).font(.callout).lineLimit(1)
                    Spacer(minLength: 8)
                    Capsule().fill(Color.orange.opacity(0.85))
                        .frame(width: max(4, 90 * p.cpu / plusGros), height: 5)
                        .frame(width: 90, alignment: .leading)
                    Text("\(Int(p.cpu.rounded())) %")
                        .font(.callout.monospacedDigit()).foregroundStyle(.secondary)
                        .frame(width: 72, alignment: .trailing)
                }
            }
        }
    }

    /// 60 et 85 % du Mac entier : `hypothèse`. Au dessus de 60 %, plus de la moitié des cœurs
    /// travaillent ; au dessus de 85 %, il n'en reste presque plus pour ce que tu fais.
    static func niveauProcesseur(_ v: Double) -> Niveau3 { v < 60 ? .bon : (v < 85 ? .tendu : .mauvais) }

    /// Les seuils du diagnostic (`Diagnostic.windowServerSature`) : orange au dessus de 60 % ET du
    /// double de l'habituel, rouge au dessus du triple.
    static func niveauAffichage(_ v: Double, médiane: Double?) -> Niveau3 {
        guard v >= Diagnostic.windowServerSature else { return .bon }
        guard let m = médiane, m > 0 else { return .tendu }
        return v >= 3 * m ? .mauvais : (v >= 2 * m ? .tendu : .bon)
    }

    static func chaleur(_ t: Int) -> String {
        switch t {
        case 0: String(localized: "Normale", comment: "État thermique")
        case 1: String(localized: "Tiède", comment: "État thermique")
        case 2: String(localized: "Chaude", comment: "État thermique")
        default: String(localized: "Critique", comment: "État thermique")
        }
    }

    static func phrase(_ r: RelevéPerformance, médiane: Double?) -> String {
        if r.thermique >= Diagnostic.chaleurSérieuse {
            return String(localized: "Le Mac chauffe : macOS ralentit lui-même le processeur pour refroidir.", comment: "Verdict du diagnostic")
        }
        if let ws = r.windowServerCPU, niveauAffichage(ws, médiane: médiane) != .bon {
            return String(localized: "L'affichage travaille plus que d'habitude : les fenêtres peuvent saccader.", comment: "Carte Fluidité de l'accueil")
        }
        if let c = r.cpuOccupé, niveauProcesseur(c) != .bon {
            return String(localized: "Le processeur est très occupé. La rubrique Performance dit par qui.", comment: "Carte Fluidité de l'accueil")
        }
        return String(localized: "Rien ne freine le Mac dans ces trois mesures.", comment: "Carte Fluidité de l'accueil")
    }
}

// MARK: La mémoire

private struct CarteMémoireCourte: View {
    let mémoire: LectureMémoire
    let ouvre: () -> Void

    static let applicationsMontrées = 5

    var body: some View {
        CadreDeCarte(titre: String(localized: "Mémoire", comment: "Tuile Performance"), symbole: "memorychip", ouvre: ouvre) {
            if let c = mémoire.composition {
                let utilisée = c.programmes + c.système + c.compressée
                let part = Int((Double(utilisée) / Double(max(c.total, 1)) * 100).rounded())
                let niveau = Self.niveau(pression: mémoire.pression, pourCent: mémoire.pressionPourCent)
                HStack(alignment: .top, spacing: 14) {
                    Jauge(titre: String(localized: "Utilisée", comment: "Carte Mémoire de l'accueil"),
                          valeur: "\(part) %",
                          contexte: String(localized: "\(Octets.mémoire(Int(clamping: utilisée))) sur \(Octets.mémoire(Int(clamping: c.total)))", comment: "Carte Mémoire de l'accueil"),
                          niveau: nil)
                    Jauge(titre: String(localized: "Pression", comment: "Carte Mémoire de l'accueil"),
                          valeur: mémoire.pressionPourCent.map { "\($0) %" } ?? "?",
                          contexte: niveau == .bon ? String(localized: "il y en a assez", comment: "Carte Mémoire de l'accueil") : String(localized: "elle commence à manquer", comment: "Carte Mémoire de l'accueil"),
                          niveau: niveau)
                    Jauge(titre: String(localized: "Disponible", comment: "Carte Mémoire de l'accueil"),
                          valeur: Octets.mémoire(Int(clamping: c.libre + c.cache)),
                          contexte: (mémoire.swap ?? 0) >= Diagnostic.swapNotable
                            ? String(localized: "\(Octets.mémoire(Int(clamping: mémoire.swap ?? 0))) partis sur le disque", comment: "Carte Mémoire de l'accueil")
                            : String(localized: "tout de suite", comment: "Carte Mémoire de l'accueil"),
                          niveau: nil)
                }
                barre(c)
                lesPlusLourdes
            } else {
                Text("Lecture en cours…").font(.callout).foregroundStyle(.secondary)
            }
        }
    }

    /// Le niveau 2 ou 4 de macOS d'abord, qui est une mesure ; le seuil du diagnostic ensuite.
    static func niveau(pression: Int32?, pourCent: Int?) -> Niveau3 {
        if (pression ?? 1) >= 4 { return .mauvais }
        if (pression ?? 1) >= 2 || (pourCent ?? 0) >= Diagnostic.pressionTendue { return .tendu }
        return .bon
    }

    /// Les cinq parts, dans les couleurs de l'onglet Mémoire, sans légende : la carte du détail
    /// la donne. 8 points de haut : une part de 3 % reste visible sur 400 points.
    private func barre(_ c: CompositionMémoire) -> some View {
        let parts: [(UInt64, Color)] = [(c.programmes, .blue), (c.compressée, .orange), (c.système, .gray),
                                        (c.cache, .teal), (c.libre, Color.secondary.opacity(0.25))]
        let total = Double(max(c.total, 1))
        return GeometryReader { g in
            HStack(spacing: 1.5) {
                ForEach(parts.indices, id: \.self) { i in
                    Rectangle().fill(parts[i].1)
                        .frame(width: max(0, g.size.width * Double(parts[i].0) / total - 1.5))
                }
            }
        }
        .frame(height: 8)
        .clipShape(.capsule)
    }

    private var lesPlusLourdes: some View {
        // Les applications, pas macOS : on ne quitte pas macOS, et la carte dit qui on PEUT fermer.
        let groupes = mémoire.groupes.filter { $0.famille != .macOS }.prefix(Self.applicationsMontrées)
        let plusGros = Double(max(groupes.first?.octets ?? 1, 1))
        return VStack(alignment: .leading, spacing: 7) {
            Text("Qui prend le plus").font(.caption.weight(.medium)).foregroundStyle(.secondary)
            ForEach(Array(groupes)) { g in
                HStack(spacing: 10) {
                    IcôneDeGroupe(groupe: g)
                    Text(g.nom).font(.callout).lineLimit(1)
                    Spacer(minLength: 8)
                    Capsule().fill(g.famille.couleur.opacity(0.85))
                        .frame(width: max(4, 90 * Double(g.octets) / plusGros), height: 5)
                        .frame(width: 90, alignment: .leading)
                    Text(Octets.mémoire(Int(clamping: g.octets)))
                        .font(.callout.monospacedDigit()).foregroundStyle(.secondary)
                        .frame(width: 72, alignment: .trailing)
                }
            }
        }
    }
}

// MARK: Le disque

/// CE QUI RESTE, CE QUI A BOUGÉ, ET CE QUI L'A FAIT BOUGER. Lu dans l'historique du disque, qui tourne déjà : l'accueil ne
/// parcourt aucun dossier.
private struct CarteDisque: View {
    let ouvre: () -> Void
    @State private var ajouts: [(id: UUID, quoi: String, octets: Int64)] = []
    private var journal: JournalDuDisque { .partagé }

    var body: some View {
        let d = Ménage.partagé.disques.first(where: \.interne)
        CadreDeCarte(titre: String(localized: "Disque", comment: "Carte de l'accueil"), symbole: "internaldrive", ouvre: ouvre) {
            if let d {
                HStack(alignment: .top, spacing: 14) {
                    Jauge(titre: String(localized: "Libre", comment: "Carte Disque de l'accueil"), valeur: Octets.lisible(Int(clamping: d.libre)),
                          contexte: String(localized: "sur \(Octets.lisible(Int(clamping: d.total)))", comment: "Carte Disque de l'accueil ; la taille du disque"),
                          niveau: Self.niveau(libre: d.libre, total: d.total))
                    Jauge(titre: String(localized: "Occupé", comment: "Carte Disque de l'accueil"),
                          valeur: "\(Int((Double(d.total - d.libre) / Double(max(d.total, 1)) * 100).rounded())) %",
                          contexte: Octets.lisible(Int(clamping: d.total - d.libre)), niveau: nil)
                    écart(journal.perdu(depuis: 86_400, libre: d.libre))
                }
                GeometryReader { g in
                    Rectangle().fill(Thème.relief).overlay(alignment: .leading) {
                        Rectangle().fill(Color.blue).frame(width: g.size.width * Double(max(0, d.total - d.libre)) / Double(max(1, d.total)))
                    }
                }
                .frame(height: 8).clipShape(.capsule)
                if ajouts.isEmpty {
                    // Le premier jour, « rien » ne serait pas une mesure (D5).
                    Text(journal.perdu(depuis: 86_400, libre: d.libre) == nil
                         ? String(localized: "Vigyl vient de commencer à noter ton disque : ce qui s'y ajoute sera ici demain.", comment: "Carte Disque de l'accueil, premier jour")
                         : String(localized: "Rien de plus de 50 Mo ajouté depuis hier.", comment: "Carte Disque de l'accueil")).font(.callout).foregroundStyle(.secondary)
                } else {
                    let plusGros = Double(max(ajouts.first?.octets ?? 1, 1))
                    VStack(alignment: .leading, spacing: 7) {
                        Text("Ajouté depuis hier, et encore là").font(.caption.weight(.medium)).foregroundStyle(.secondary)
                        ForEach(ajouts, id: \.id) { a in
                            HStack(spacing: 10) {
                                Image(systemName: "plus").font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary).frame(width: 18, height: 18)
                                Text(a.quoi).font(.callout).lineLimit(1).truncationMode(.middle)
                                Spacer(minLength: 8)
                                Capsule().fill(Thème.ambre.opacity(0.85)).frame(width: max(4, 90 * Double(a.octets) / plusGros), height: 5).frame(width: 90, alignment: .leading)
                                Text(Octets.lisible(Int(clamping: a.octets))).font(.callout.monospacedDigit()).foregroundStyle(.secondary).frame(width: 72, alignment: .trailing)
                            }
                        }
                    }
                }
            } else {
                Text("Lecture en cours…").font(.callout).foregroundStyle(.secondary)
            }
        }
        .task {
            #if DEBUG
            if MacFictif.actif { return }
            #endif
            // 60 s : la cadence de l'historique du disque, une question au système de fichiers.
            while !Task.isCancelled {
                Ménage.partagé.relisLesDisques()
                do { try await Task.sleep(for: JournalDuDisque.regard) } catch { return }
            }
        }
        .task(id: journal.écritures) { await relis() }
    }

    /// 10 % puis 5 % : les seuils de l'alerte du widget Disque.
    static func niveau(libre: Int64, total: Int64) -> Niveau3 {
        let part = Double(libre) / Double(max(total, 1)) * 100
        return part < 5 ? .mauvais : part < 10 ? .tendu : .bon
    }

    private func écart(_ perdu: Int64?) -> some View {
        Jauge(titre: String(localized: "Depuis hier", comment: "Carte Disque de l'accueil"),
              valeur: perdu.map { Octets.lisible(Int(clamping: abs($0))) } ?? "?",
              contexte: perdu.map { $0 > 0 ? String(localized: "de place en moins", comment: "Carte Disque de l'accueil") : String(localized: "de place en plus", comment: "Carte Disque de l'accueil") }
                  ?? String(localized: "l'historique est trop court", comment: "Carte Disque de l'accueil"),
              niveau: nil)
    }

    /// Hors du fil principal : dire si un fichier est encore là demande au disque, et nommer un simulateur lit sa fiche.
    private func relis() async {
        let tous = journal.écritures, hier = Date().addingTimeInterval(-86_400)
        var fictifs: [UUID: LieuxDuDisque.État]?
        #if DEBUG
        fictifs = journal.étatsFictifs
        #endif
        let connus = fictifs
        let l = await Task.detached(priority: .utility) { () -> [(id: UUID, quoi: String, octets: Int64)] in
            let swap = SuiviDuDisque.swap()
            var parLieu: [String: (id: UUID, quoi: String, octets: Int64)] = [:]
            // Un même dossier s'écrit plusieurs fois par jour : une ligne pour tous ses ajouts.
            for e in tous where e.fin >= hier && e.octets > 0 {
                let état = connus.map { $0[e.id] ?? .là } ?? LieuxDuDisque.état(e, après: tous.filter { $0.lieu == e.lieu && $0.fin > e.fin }, swap: swap)
                guard état != .parti else { continue }
                let quoi = LieuxDuDisque.phrase(e)
                parLieu[quoi, default: (e.id, quoi, 0)].octets += e.octets
            }
            return Array(parLieu.values.sorted { $0.octets > $1.octets }.prefix(5))
        }.value
        if !Task.isCancelled { ajouts = l }
    }
}

// MARK: Le réseau

/// QUI PARLE LE PLUS, DEPUIS MINUIT. L'accueil disait « envoyé 93,06 Go » et rien d'autre : c'était Transmission pour 65 Go et
/// un service nommé veldrad pour 20 (mesuré le 24 décembre 2026). Le total seul inquiète ; le nom répond.
///
/// UN RELEVÉ TOUTES LES 10 SECONDES, comme les autres cartes : lire l'agrégat pendant le dessin la recalculait à chaque paquet.
private struct CarteRéseau: View {
    @Environment(Vigie.self) private var vigie
    let ouvre: () -> Void
    private struct Relevé {
        var reçus = 0, envoyés = 0, programmes = 0, nouvelles = 0, bloquées = 0, coupés = 0
        var qui: [(id: String, reçus: Int, envoyés: Int)] = []
        var enCours = false
    }
    @State private var relevé = Relevé()
    private var éteint: Bool { if case .aveugle = vigie.états[.réseau], vigie.agrégatFlux.applications.isEmpty { true } else { false } }

    private func relève() {
        let a = vigie.agrégatFlux
        var r = Relevé(reçus: a.octetsEntrants, envoyés: a.octetsSortants, programmes: a.applications.count, nouvelles: vigie.nombreDePremièresParolesAujourdhui,
                       bloquées: vigie.règlesNarc.applicationsBloquées.count, coupés: vigie.coupésAujourdhui, enCours: vigie.rattrapageEnCours)
        r.qui = Array(a.groupesTriés(appartenance: vigie.englobantePar).map { (id: $0.identifiantDePaquet, reçus: $0.octetsEntrants, envoyés: $0.octetsSortants) }
            .filter { $0.reçus + $0.envoyés > 0 }.sorted { $0.reçus + $0.envoyés > $1.reçus + $1.envoyés }.prefix(5))
        relevé = r
    }

    var body: some View {
        let qui = relevé.qui, bloquées = relevé.bloquées
        let plusGros = Double(max(qui.first.map { $0.reçus + $0.envoyés } ?? 1, 1))
        CadreDeCarte(titre: String(localized: "Réseau", comment: "Nom d'une rubrique, dans la barre du haut et le titre de la fenetre"), symbole: "globe",
                     depuis: String(localized: "depuis minuit", comment: "Carte Réseau de l'accueil"), ouvre: ouvre) {
            // PAS DE ZÉRO QUAND PERSONNE NE COMPTE (D5) : sans le filtre, « 0 reçu, 0 envoyé » se lisait comme un Mac muet.
            if éteint {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Vigyl ne voit pas encore le réseau.").font(.callout.weight(.medium))
                    Text("Clique pour l'allumer, en deux étapes.").font(.callout).foregroundStyle(.secondary)
                }
                .padding(.vertical, 8)
            } else {
            HStack(alignment: .top, spacing: 14) {
                Jauge(titre: String(localized: "Reçu", comment: "Carte Réseau de l'accueil"), valeur: Octets.lisible(relevé.reçus),
                      contexte: String(localized: "par \(relevé.programmes) programmes", comment: "Carte Réseau de l'accueil ; accordé au pluriel par le catalogue"), niveau: nil)
                Jauge(titre: String(localized: "Envoyé", comment: "Carte Réseau de l'accueil"), valeur: Octets.lisible(relevé.envoyés),
                      contexte: String(localized: "internet et ta maison", comment: "Carte Réseau de l'accueil"), niveau: nil)
                Jauge(titre: String(localized: "Nouvelles", comment: "Carte Réseau de l'accueil : apps entendues pour la première fois"), valeur: "\(relevé.nouvelles)",
                      contexte: vigie.jourDeLaLigneDeBase ? String(localized: "ligne de base posée aujourd'hui", comment: "Texte de Vigyl") : String(localized: "jamais entendues avant", comment: "Texte de Vigyl"), niveau: nil)
            }
            if bloquées > 0 {
                Text(String(localized: "\(bloquées) applications bloquées par toi.", comment: "Widget de la barre de menus ; accordé au pluriel par le catalogue") + " " + String(localized: "Tentatives coupées : \(Nombre.lisible(relevé.coupés))", comment: "Carte Réseau de l'accueil ; des connexions"))
                    .font(.callout).foregroundStyle(.secondary)
            }
            if qui.isEmpty {
                Text(relevé.enCours ? String(localized: "Lecture en cours…", comment: "Carte de l'accueil") : String(localized: "Aucun échange mesuré depuis minuit.", comment: "Carte Réseau de l'accueil"))
                    .font(.callout).foregroundStyle(.secondary)
            } else {
                VStack(alignment: .leading, spacing: 7) {
                    HStack(spacing: 10) {
                        Text("Qui échange le plus")
                        Spacer(minLength: 8)
                        Text("Reçu").frame(width: 72, alignment: .trailing)
                        Text("Envoyé").frame(width: 72, alignment: .trailing)
                    }
                    .font(.caption.weight(.medium)).foregroundStyle(.secondary)
                    ForEach(qui, id: \.id) { q in
                        HStack(spacing: 10) {
                            Group {
                                if let i = NomApplication.icône(pour: q.id) { Image(nsImage: i).resizable().interpolation(.high) }
                                else { Image(systemName: "gearshape.2").font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary) }
                            }
                            .frame(width: 18, height: 18)
                            Text(NomApplication.nom(pour: q.id)).font(.callout).lineLimit(1).truncationMode(.middle)
                            Spacer(minLength: 8)
                            Capsule().fill(Thème.bleu.opacity(0.85)).frame(width: max(4, 90 * Double(q.reçus + q.envoyés) / plusGros), height: 5).frame(width: 90, alignment: .leading)
                            Text(Octets.lisible(q.reçus)).font(.callout.monospacedDigit()).foregroundStyle(.secondary).frame(width: 72, alignment: .trailing)
                            Text(Octets.lisible(q.envoyés)).font(.callout.monospacedDigit()).foregroundStyle(.secondary).frame(width: 72, alignment: .trailing)
                        }
                    }
                }
            }
            }
        }
        .onAppear { relève() }
        .task {
            while !Task.isCancelled {
                // 2 s puis 10 : au lancement, le fichier du jour est encore en train de se lire.
                do { try await Task.sleep(for: relevé.enCours || relevé.qui.isEmpty ? .seconds(2) : TonMacEnCeMoment.cadenceMémoire) } catch { return }
                relève()
            }
        }
    }
}

/// L'icône d'un groupe de mémoire, lue une fois par paquet : `icon(forFile:)` lit le disque.
private struct IcôneDeGroupe: View {
    let groupe: GroupeMémoire
    @MainActor private static var cache: [String: NSImage] = [:]

    var body: some View {
        Group {
            if let chemin = groupe.cheminPaquet {
                Image(nsImage: Self.icône(chemin)).resizable().interpolation(.high)
            } else {
                Image(systemName: groupe.simulateurs ? "iphone" : groupe.id == "webkit" ? "safari" : "gearshape.2")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(groupe.famille.couleur)
            }
        }
        .frame(width: 18, height: 18)
    }

    private static func icône(_ chemin: String) -> NSImage {
        if let i = cache[chemin] { return i }
        let i = NSWorkspace.shared.icon(forFile: chemin)
        cache[chemin] = i
        return i
    }
}
