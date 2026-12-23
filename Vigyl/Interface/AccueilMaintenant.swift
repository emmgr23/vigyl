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

    static let cadenceMémoire: Duration = .seconds(10)

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ÉtiquetteDeSection(titre: String(localized: "Ton Mac en ce moment", comment: "Section de l'accueil"),
                               précision: String(localized: "relu toutes les 10 secondes · clique une carte pour le détail", comment: "Section de l'accueil"))
            if colonnes >= 2 {
                Grid(horizontalSpacing: 14, verticalSpacing: 14) {
                    GridRow {
                        CarteMémoireCourte(mémoire: mémoire, ouvre: ouvreMémoire)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        CarteFluidité(ouvre: ouvrePerformance)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    }
                }
            } else {
                CarteMémoireCourte(mémoire: mémoire, ouvre: ouvreMémoire)
                CarteFluidité(ouvre: ouvrePerformance)
            }
        }
    }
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
    let ouvre: () -> Void
    @ViewBuilder let contenu: Contenu

    var body: some View {
        Button(action: ouvre) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    Image(systemName: symbole).foregroundStyle(.secondary)
                    Text(titre).font(.callout.weight(.semibold))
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
            return String(localized: "Le Mac chauffe : macOS ralentit lui même le processeur pour refroidir.", comment: "Verdict du diagnostic")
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
                          contexte: String(localized: "\(Octets.lisible(Int(clamping: utilisée))) sur \(Octets.lisible(Int(clamping: c.total)))", comment: "Carte Mémoire de l'accueil"),
                          niveau: nil)
                    Jauge(titre: String(localized: "Pression", comment: "Carte Mémoire de l'accueil"),
                          valeur: mémoire.pressionPourCent.map { "\($0) %" } ?? "?",
                          contexte: niveau == .bon ? String(localized: "il y en a assez", comment: "Carte Mémoire de l'accueil") : String(localized: "elle commence à manquer", comment: "Carte Mémoire de l'accueil"),
                          niveau: niveau)
                    Jauge(titre: String(localized: "Disponible", comment: "Carte Mémoire de l'accueil"),
                          valeur: Octets.lisible(Int(clamping: c.libre + c.cache)),
                          contexte: (mémoire.swap ?? 0) >= Diagnostic.swapNotable
                            ? String(localized: "\(Octets.lisible(Int(clamping: mémoire.swap ?? 0))) partis sur le disque", comment: "Carte Mémoire de l'accueil")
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
                    Text(Octets.lisible(Int(clamping: g.octets)))
                        .font(.callout.monospacedDigit()).foregroundStyle(.secondary)
                        .frame(width: 72, alignment: .trailing)
                }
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
