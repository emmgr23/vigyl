//  PanneauProcessus.swift
//  Vigyl
//
//  Les deux lisent la même chose que l'onglet Mémoire de Performance (`LectureMémoire` : chaque
//  app avec ses aides, Brave et ses moteurs de rendu comptés ensemble), plus le processeur de
//  chaque membre sur l'intervalle (`Consommation.passeDirecte`, comme le Moniteur d'activité) et la
//  réponse de WindowServer (`RéponseDesApps`).

import AppKit
import SwiftUI

/// Relu toutes les 3 secondes tant qu'un des deux onglets est affiché ET le panneau visible.
@MainActor @Observable final class LectureActivité {
    let mémoire = LectureMémoire()
    /// Le processeur de chaque groupe, en % d'un cœur (somme de ses membres). Vide à la première
    /// lecture : un pourcentage se mesure sur un intervalle.
    private(set) var processeur: [String: Double] = [:]
    private(set) var sansRéponse: Set<pid_t> = []
    private(set) var lecture: [String: Double] = [:]
    private(set) var écriture: [String: Double] = [:]
    /// Les pids des apps à fenêtres, celles que « Forcer à quitter » de macOS montre.
    private(set) var àFenêtres: Set<pid_t> = []
    @ObservationIgnored private var avant: ÉchantillonConso?

    /// 3 secondes : la cadence de l'onglet Mémoire de Performance ; 1 seconde pour la première
    /// mesure du processeur, pour que les pourcentages arrivent vite à l'ouverture.
    static let cadence: Duration = .seconds(3)
    static let premièreMesure: Duration = .seconds(1)

    func boucle(visible: @escaping () -> Bool) async {
        avant = nil
        var premier = true
        while !Task.isCancelled {
            if visible() {
                await mémoire.relis()
                await mesureLeProcesseur()
                if premier {
                    premier = false
                    do { try await Task.sleep(for: Self.premièreMesure) } catch { return }
                    await mesureLeProcesseur()
                }
            }
            do { try await Task.sleep(for: Self.cadence) } catch { return }
        }
    }

    private func mesureLeProcesseur() async {
        #if DEBUG
        if let p = MacFictif.processeur { processeur = p; àFenêtres = Set((99_001...99_007).map { pid_t($0) }); return }
        #endif
        let groupes = mémoire.groupes
        let pids = groupes.flatMap { $0.membres.map(\.pid) }
        let précédent = avant
        let é = await Task.detached(priority: .utility) { Consommation.passeDirecte(pids, avant: précédent) }.value
        if précédent != nil {
            var p: [String: Double] = [:], l: [String: Double] = [:], e: [String: Double] = [:]
            for g in groupes {
                let valeurs = g.membres.compactMap { é.valeurs[$0.pid]?.cpu }
                if !valeurs.isEmpty { p[g.id] = valeurs.reduce(0, +) }
                let lus = g.membres.compactMap { é.valeurs[$0.pid]?.luParSeconde }
                if !lus.isEmpty { l[g.id] = lus.reduce(0, +) }
                let écrits = g.membres.compactMap { é.valeurs[$0.pid]?.écritParSeconde }
                if !écrits.isEmpty { e[g.id] = écrits.reduce(0, +) }
            }
            processeur = p
            lecture = l
            écriture = e
        }
        avant = é
        let apps = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular }.map(\.processIdentifier)
        àFenêtres = Set(apps)
        sansRéponse = RéponseDesApps.sansRéponse(apps)
    }
}

// MARK: - Une ligne et son bouton à deux temps

struct LigneApp: View {
    let nom: String
    let cheminPaquet: String?
    let valeur: String
    var alerte: String? = nil
    /// « Quitter » ou « Forcer » : le mot du second temps.
    let geste: String
    let symbole: String
    let aide: String
    let agit: (() -> Void)?
    @State private var armé = false
    /// La ligne s'éclaire sous la souris, comme les lignes de « À traiter ».
    @State private var survol = false

    var body: some View {
        HStack(spacing: 10) {
            icône
            VStack(alignment: .leading, spacing: 1) {
                Text(nom).font(.system(size: 13, weight: .medium)).foregroundStyle(Thème.texte).lineLimit(1)
                if let alerte {
                    Text(alerte).font(.system(size: 11, weight: .semibold)).foregroundStyle(Thème.rouge)
                }
            }
            Spacer(minLength: 8)
            Text(valeur).font(.system(size: 12.5).monospacedDigit()).foregroundStyle(alerte == nil ? Thème.texteSecondaire : Thème.rouge)
            if let agit {
                Button {
                    if armé { agit(); armé = false } else { armé = true }
                } label: {
                    if armé {
                        // Le point d'interrogation passe par le catalogue : espace avant en
                        // français (« Forcer ? »), aucune en anglais (« Force? »).
                        Text(String(localized: "\(geste) ?", comment: "Panneau de la barre, bouton armé : le geste suivi d'un point d'interrogation")).font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 8).padding(.vertical, 3)
                            .background(Thème.rouge, in: .capsule)
                    } else {
                        Image(systemName: symbole).font(.system(size: 15))
                            .foregroundStyle(Thème.texteTertiaire)
                    }
                }
                .buttonStyle(.plain)
                .frame(minWidth: 26)
                .help(aide)
                // 3 secondes pour confirmer, puis le bouton se désarme seul.
                .task(id: armé) {
                    guard armé else { return }
                    try? await Task.sleep(for: .seconds(3))
                    armé = false
                }
            } else {
                Color.clear.frame(width: 26, height: 1)
            }
        }
        .padding(.vertical, 6).padding(.horizontal, 10)
        .background(Color.primary.opacity(survol ? 0.06 : 0))
        .animation(.snappy(duration: 0.15), value: survol)
        .onHover { survol = $0 }
    }

    @ViewBuilder private var icône: some View {
        if let c = cheminPaquet {
            Image(nsImage: NSWorkspace.shared.icon(forFile: c)).resizable().frame(width: 20, height: 20)
        } else {
            Image(systemName: "gearshape.2").font(.system(size: 13)).foregroundStyle(Thème.texteTertiaire).frame(width: 20, height: 20)
        }
    }
}

// MARK: - L'onglet Mémoire

struct OngletMémoireDuPanneau: View {
    let lecture: LectureActivité
    /// 12 lignes : ce qui tient sans défiler dans le panneau ; le reste est dans Performance.
    static let lignes = 12

    var body: some View {
        let groupes = Array(lecture.mémoire.groupes.prefix(Self.lignes))
        VStack(alignment: .leading, spacing: 8) {
            ÉtiquetteDeSection(titre: String(localized: "Mémoire", comment: "Tuile Performance"),
                               précision: lecture.mémoire.pression.map { String(localized: "pression \(VuePerformance.motPression($0).lowercased(with: Langue.locale))", comment: "Panneau de la barre, onglet Mémoire") })
            if groupes.isEmpty {
                ProgressView().controlSize(.small).frame(maxWidth: .infinity, minHeight: 80)
            } else {
                VStack(spacing: 0) {
                    ForEach(groupes) { g in
                        if g.simulateurs {
                            LigneApp(nom: g.nom, cheminPaquet: g.cheminPaquet,
                                     valeur: Octets.lisible(Int(clamping: g.octets)),
                                     geste: String(localized: "Éteindre", comment: "Panneau de la barre, geste"),
                                     symbole: "power.circle",
                                     aide: String(localized: "Éteindre tous les iPhone et iPad simulés, ceux du Simulateur et ceux des aperçus d'Xcode. Clique une seconde fois pour confirmer.", comment: "Panneau de la barre, aide"),
                                     agit: { Task { await lecture.mémoire.éteintLesSimulateurs(g) } })
                        } else {
                            LigneApp(nom: g.nom, cheminPaquet: g.cheminPaquet,
                                     valeur: Octets.lisible(Int(clamping: g.octets)),
                                     geste: String(localized: "Quitter", comment: "Panneau de la barre, geste"),
                                     symbole: "xmark.circle",
                                     aide: String(localized: "Quitter cette application, comme ⌘Q : elle peut te demander d'enregistrer. Clique une seconde fois pour confirmer.", comment: "Panneau de la barre, aide"),
                                     agit: (g.pidApplication != nil && g.pidApplication != getpid()) ? { lecture.mémoire.quitte(g) } : nil)
                        }
                        if g.id != groupes.last?.id { Divider().padding(.leading, 40) }
                    }
                }
                .clipShape(.rect(cornerRadius: 12, style: .continuous))
                .surfaceDePanneau(rayon: 12)
            }
            Text("macOS et les pages web n'ont pas de bouton : ils ne se quittent pas d'ici.")
                .font(.system(size: 11)).foregroundStyle(Thème.texteTertiaire)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

// MARK: - L'onglet Activité

struct OngletActivitéDuPanneau: View {
    let lecture: LectureActivité
    enum Ordre: String, CaseIterable, Identifiable { case bloquées, processeur; var id: String { rawValue } }
    @State private var ordre: Ordre = .bloquées
    static let lignes = 12
    /// Combien de lignes montrer : 12 dans l'œil, 6 dans le panneau du widget CPU.
    var nombre: Int = OngletActivitéDuPanneau.lignes
    /// Vrai : les lignes absentes restent vides (32 points chacune, la hauteur de `LigneApp`), pour
    /// que le panneau de survol du widget garde sa taille quand la liste change.
    var réserve = false

    private var lignes: [(GroupeMémoire, Double?, Bool)] {
        let g = lecture.mémoire.groupes.filter { $0.pidApplication.map(lecture.àFenêtres.contains) ?? false }
        let l = g.map { ($0, lecture.processeur[$0.id], $0.pidApplication.map(lecture.sansRéponse.contains) ?? false) }
        return Array(l.sorted { a, b in
            if ordre == .bloquées, a.2 != b.2 { return a.2 }
            return (a.1 ?? -1) > (b.1 ?? -1)
        }.prefix(nombre))
    }

    var body: some View {
        let lignes = self.lignes
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                ÉtiquetteDeSection(titre: String(localized: "Applications", comment: "Panneau de la barre, onglet Activité"))
                Spacer()
                Picker("", selection: $ordre) {
                    Text("Bloquées d'abord").tag(Ordre.bloquées)
                    Text("Processeur").tag(Ordre.processeur)
                }
                .pickerStyle(.segmented).labelsHidden().controlSize(.small).fixedSize()
            }
            if lignes.isEmpty {
                ProgressView().controlSize(.small).frame(maxWidth: .infinity, minHeight: réserve ? CGFloat(nombre) * 32 : 80)
            } else {
                VStack(spacing: 0) {
                    ForEach(lignes, id: \.0.id) { ligne in
                        let (g, cpu, bloquée) = ligne
                        LigneApp(nom: g.nom, cheminPaquet: g.cheminPaquet,
                                 valeur: cpu.map { "\(Int($0.rounded())) %" } ?? "…",
                                 alerte: bloquée ? String(localized: "Ne répond pas", comment: "Panneau de la barre, onglet Activité") : nil,
                                 geste: String(localized: "Forcer", comment: "Panneau de la barre, geste"),
                                 symbole: "xmark.circle.fill",
                                 aide: String(localized: "Forcer à quitter, comme le fait macOS : ce qui n'est pas enregistré est perdu. Clique une seconde fois pour confirmer.", comment: "Panneau de la barre, aide"),
                                 agit: g.pidApplication != getpid() ? { lecture.mémoire.forceÀQuitter(g) } : nil)
                        if g.id != lignes.last?.0.id { Divider().padding(.leading, 40) }
                    }
                    if réserve && lignes.count < nombre {
                        Color.clear.frame(height: CGFloat(nombre - lignes.count) * 32)
                    }
                }
                .clipShape(.rect(cornerRadius: 12, style: .continuous))
                .surfaceDePanneau(rayon: 12)
            }
            Text(RéponseDesApps.disponible
                 ? String(localized: "Processeur en % d'un cœur, sur les 3 dernières secondes, aides comprises (un navigateur et ses onglets comptent ensemble).", comment: "Panneau de la barre, onglet Activité")
                 : String(localized: "Processeur en % d'un cœur, aides comprises. macOS ne donne pas à Vigyl l'état « ne répond pas » sur ce Mac.", comment: "Panneau de la barre, onglet Activité"))
                .font(.system(size: 11)).foregroundStyle(Thème.texteTertiaire)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
