//  VueMénage.swift
//  Vigyl
//
//  LA RUBRIQUE MÉNAGE, UNE SEULE PAGE : retrouver ce qui ne sert plus et prend de la place pour rien.
//  La liste à cocher est dans VueNettoyage.swift ; ici, les parties qui ont leur propre geste : le
//  disque, les apps qu'on n'ouvre plus, les simulateurs, et la carte de la place.

import AppKit
import SwiftUI

struct VueMénage: View {
    @Environment(Vigie.self) private var vigie
    private var ménage: Ménage { .partagé }
    private var n: Nettoyage { .partagé }
    @FocusState private var cherche: Bool

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Text(Rubrique.ménage.titre).font(.system(size: 30, weight: .semibold))
                Spacer(minLength: 0)
                if n.phase != .jet, n.phase != .fin { champ }
                if n.phase == .revue {
                    Button { n.analyse { vigie.trace("ménage", $0) } } label: { Label("Refaire l'analyse", systemImage: "arrow.clockwise") }
                        .buttonStyle(.neutre)
                        .keyboardShortcut("r", modifiers: .command)
                        .disabled(n.fouille)
                }
            }
            .padding(.horizontal, 24).padding(.top, 20).padding(.bottom, 4)
            VueNettoyage()
        }
        // LA FENÊTRE VOLANTE DE LA DÉSINSTALLATION (D107), ouverte par une app ou par un dossier relié à une app.
        .sheet(item: Bindable(ménage).demande) { d in
            FeuilleDésinstallation(apps: d.apps)
        }
    }

    /// Le même champ que les apps du Mac : à droite du titre, et Cmd+F y mène.
    private var champ: some View {
        HStack(spacing: 7) {
            Image(systemName: "magnifyingglass").font(.system(size: 12, weight: .medium)).foregroundStyle(Thème.texteTertiaire)
            TextField("Chercher une app, un fichier", text: Bindable(n).recherche)
                .textFieldStyle(.plain).font(.system(size: 13)).focused($cherche)
                .onExitCommand { n.recherche = ""; cherche = false }
            if !n.recherche.isEmpty {
                Button { n.recherche = "" } label: { Image(systemName: "xmark.circle.fill").font(.system(size: 12)).foregroundStyle(Thème.texteTertiaire) }
                    .buttonStyle(.plain).accessibilityLabel(Text("Effacer la recherche"))
            }
        }
        .padding(.horizontal, 11).frame(width: 260, height: 32)
        .background(Thème.carte, in: .rect(cornerRadius: Thème.rayonBouton, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Thème.rayonBouton, style: .continuous).strokeBorder(cherche ? Thème.bleu.opacity(0.6) : Thème.liseréFort, lineWidth: 1))
        .contentShape(.rect).onTapGesture { cherche = true }
        .background { Button("") { cherche = true }.keyboardShortcut("f", modifiers: .command).opacity(0).accessibilityHidden(true) }
    }

    nonisolated static func secondes(_ d: Duration) -> String {
        let s = Double(d.components.seconds) + Double(d.components.attoseconds) / 1e18
        return s.formatted(.number.precision(.fractionLength(1)).locale(Langue.locale)) + " s"
    }
}

// MARK: - Le disque

/// LA PREMIÈRE CHOSE À VOIR : ce qui reste libre, et ce que la page peut rendre. La barre porte les mêmes
/// couleurs que les quatre avis, à l'échelle du disque entier.
struct CarteDuDisque: View {
    private var ménage: Ménage { .partagé }
    var parts: [(avis: AvisDeNettoyage, octets: UInt64)] = []
    /// Mène à l'onglet du journal ; nil quand on y est déjà.
    var voirPourquoi: (() -> Void)? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let d = ménage.disques.first(where: \.interne) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(Octets.lisible(Int(clamping: d.libre))).font(.system(size: 24, weight: .semibold).monospacedDigit()).foregroundStyle(Thème.texte)
                    Text(String(localized: "libres sur \(Octets.lisible(Int(clamping: d.total)))", comment: "Ménage, place du disque, après la place libre"))
                        .font(.system(size: 13.5)).foregroundStyle(Thème.texteSecondaire)
                    Spacer(minLength: 8)
                    Label(d.nom, systemImage: "internaldrive").font(.system(size: 12.5)).foregroundStyle(Thème.texteTertiaire)
                }
                barre(d)
            }
            // 1 Go : en dessous, une journée ordinaire bouge autant, et la ligne ne dirait rien.
            if let d = ménage.disques.first(where: \.interne), let perdu = JournalDuDisque.partagé.perdu(depuis: 86_400, libre: d.libre), abs(perdu) >= 1_000_000_000 {
                HStack(spacing: 8) {
                    Image(systemName: perdu > 0 ? "arrow.down.right" : "arrow.up.right").font(.system(size: 12, weight: .medium)).foregroundStyle(perdu > 0 ? Thème.ambre : Thème.vert)
                    Text(perdu > 0 ? String(localized: "\(Octets.lisible(Int(clamping: perdu))) de moins qu'hier à la même heure.", comment: "Ménage, carte du disque")
                                   : String(localized: "\(Octets.lisible(Int(clamping: -perdu))) de plus qu'hier à la même heure.", comment: "Ménage, carte du disque"))
                        .font(.system(size: 12.5)).foregroundStyle(Thème.texteSecondaire)
                    Spacer(minLength: 8)
                    if let voirPourquoi, perdu > 0 { Button("Voir l'historique", action: voirPourquoi).buttonStyle(.neutrePetit) }
                }
            }
            if ménage.corbeille >= AnalyseDeNettoyage.tailleMinimale {
                HStack(spacing: 8) {
                    Image(systemName: "trash").font(.system(size: 12, weight: .medium)).foregroundStyle(Thème.ambre)
                    Text(String(localized: "\(Octets.lisible(Int(clamping: ménage.corbeille))) déjà dans la corbeille. La place revient quand tu la vides.", comment: "Ménage, carte du disque"))
                        .font(.system(size: 12.5)).foregroundStyle(Thème.texteSecondaire)
                    Spacer(minLength: 8)
                    Button("Ouvrir la corbeille") { NSWorkspace.shared.open(URL(fileURLWithPath: NSHomeDirectory() + "/.Trash")) }.buttonStyle(.neutrePetit)
                }
            }
            ForEach(ménage.disques.filter { !$0.interne }) { d in
                HStack(spacing: 8) {
                    Image(systemName: "externaldrive").font(.system(size: 12)).foregroundStyle(Thème.texteTertiaire)
                    Text(d.nom).font(.system(size: 12.5)).foregroundStyle(Thème.texteSecondaire)
                    Spacer(minLength: 8)
                    Text(String(localized: "\(Octets.lisible(Int(clamping: d.libre))) libres sur \(Octets.lisible(Int(clamping: d.total)))", comment: "Place d'un disque, rubrique Ménage"))
                        .font(.system(size: 12.5).monospacedDigit()).foregroundStyle(Thème.texteTertiaire)
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .surfaceDeCarte()
        .task { if ménage.disques.isEmpty { ménage.relisLesDisques() } }
    }

    private func barre(_ d: DisqueMénage) -> some View {
        GeometryReader { g in
            let total = Double(max(1, d.total))
            let occupé = Double(max(0, d.total - d.libre))
            let somme = parts.reduce(0) { $0 + Double($1.octets) }
            HStack(spacing: 1.5) {
                ForEach(parts.filter { $0.octets > 0 }, id: \.avis) { p in
                    // 3 points au moins : une part de quelques gigaoctets sur 2 To se voit quand même.
                    Rectangle().fill(p.avis.couleur).frame(width: max(3, g.size.width * Double(p.octets) / total))
                }
                Rectangle().fill(Thème.texteTertiaire).frame(width: max(0, g.size.width * max(0, occupé - somme) / total))
                Spacer(minLength: 0)
            }
            .frame(width: g.size.width, alignment: .leading)
            .background(Thème.relief)
            .clipShape(.capsule)
        }
        .frame(height: 10)
        .accessibilityElement()
        .accessibilityLabel(Text(String(localized: "\(Int((Double(d.total - d.libre) / Double(max(1, d.total)) * 100).rounded())) % occupé", comment: "Accessibilité, barre d'un disque")))
    }
}

// MARK: - Une section repliable, la même partout

/// L'en tête de chaque partie de la page : un carré teinté, un titre, un compte, une taille, un geste.
struct EnTêteDePartie<Geste: View>: View {
    let symbole: String, couleur: Color, titre: String, compte: String
    let octets: UInt64
    @Binding var repliée: Bool
    @ViewBuilder var geste: Geste

    var body: some View {
        HStack(spacing: 10) {
            CarréTeinté(symbole: symbole, couleur: couleur, côté: 28)
            VStack(alignment: .leading, spacing: 1) {
                Text(titre).font(.system(size: 14, weight: .semibold)).foregroundStyle(Thème.texte)
                Text(compte).font(.system(size: 12)).foregroundStyle(Thème.texteTertiaire)
            }
            Spacer(minLength: 8)
            Text(Octets.lisible(Int(clamping: octets))).font(.system(size: 13, weight: .medium).monospacedDigit()).foregroundStyle(Thème.texteSecondaire)
            geste
            Button { withAnimation(.snappy) { repliée.toggle() } } label: {
                Image(systemName: "chevron.down").font(.system(size: 11, weight: .semibold))
                    .rotationEffect(.degrees(repliée ? -90 : 0))
                    .foregroundStyle(Thème.texteTertiaire).frame(width: 22, height: 22).contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(repliée ? Text("Déplier") : Text("Replier"))
        }
    }
}

/// « 19 autres, 3,2 Go » : le reste d'une section, au bas de sa carte.
struct BoutonDuReste: View {
    let nombre: Int, octets: UInt64
    @Binding var tout: Bool
    var body: some View {
        Button { withAnimation(.snappy) { tout.toggle() } } label: {
            HStack(spacing: 6) {
                Text(tout ? String(localized: "Moins", comment: "Bouton de la carte des applications")
                          : String(localized: "\(nombre) autres, \(Octets.lisible(Int(clamping: octets)))", comment: "Ménage, le reste d'une section ; accordé au pluriel par le catalogue"))
                Image(systemName: "chevron.down").font(.system(size: 9.5, weight: .semibold)).rotationEffect(.degrees(tout ? 180 : 0))
            }
            .font(.system(size: 12.5, weight: .medium)).foregroundStyle(Thème.bleu)
            .frame(maxWidth: .infinity).padding(.vertical, 9).contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

/// La loupe et la question, à droite de chaque ligne de la page.
struct GestesDeLigne: View {
    @Environment(Assistant.self) private var assistant
    @Environment(Vigie.self) private var vigie
    let chemin: String
    var body: some View {
        // 16 points de haut pour les deux étiquettes : la loupe seule donnait un bouton plus bas.
        Button { RévèleDansFinder.révèle(chemin) } label: { Image(systemName: "magnifyingglass").frame(height: 16) }
            .buttonStyle(.neutrePetit)
            .help("Afficher dans le Finder").accessibilityLabel(Text("Afficher dans le Finder"))
        Button { assistant.explique(.emplacementDisque(chemin: chemin), vigie: vigie) } label: { Label("C'est quoi ?", systemImage: "sparkles").frame(height: 16) }
            .buttonStyle(.neutrePetit).fixedSize()
            .help("Ce que Vigyl sait de ce dossier, puis demander à l'IA si tu peux l'effacer")
    }
}

/// Le liseré entre deux lignes d'une carte.
struct LiseréDeLigne: View {
    var retrait: CGFloat = 40
    var body: some View { Rectangle().fill(Thème.liseré).frame(height: 1).padding(.leading, retrait) }
}

// MARK: - Les apps

/// DANS SON ONGLET, TOUTE LA LISTE, sans « 60 autres » à déplier. Dans une recherche, celles qui répondent.
struct SectionDesApps: View {
    @Environment(Vigie.self) private var vigie
    private var ménage: Ménage { .partagé }
    /// Les mots cherchés ; vide, c'est l'onglet entier.
    var mots: [String] = []
    @State private var ouvertes: Set<String> = []
    @AppStorage("ménageTriDesApps") private var tri: Tri = .oubliées
    @MainActor private static var icônes: [String: NSImage] = [:]

    /// Son propre ordre : les fichiers se lisent du plus gros au plus petit, les apps par dernière ouverture.
    enum Tri: String { case oubliées, taille, nom }

    static func triées(_ l: [AppInstallée], _ tri: Tri, ouvertes: Set<String>) -> [AppInstallée] {
        switch tri {
        case .taille: return l.sorted { ($0.octets ?? 0) > ($1.octets ?? 0) }
        case .nom: return l.sorted { $0.nom.localizedStandardCompare($1.nom) == .orderedAscending }
        case .oubliées:
            // Une app ouverte depuis vingt jours a une vieille date d'ouverture : elle va en bas quand même.
            // Sans aucune date, rien ne dit qu'elle est oubliée (D5) : juste avant celles qui tournent.
            func clé(_ a: AppInstallée) -> Date { ouvertes.contains(a.id) ? .distantFuture : a.dernierSigne ?? .distantFuture.addingTimeInterval(-1) }
            return l.sorted { (clé($0), $0.nom) < (clé($1), $1.nom) }
        }
    }
    static func trouvées(_ mots: [String]) -> [AppInstallée] {
        mots.isEmpty ? Ménage.partagé.applications : Ménage.partagé.applications.filter { Nettoyage.trouve(mots, dans: [$0.nom, $0.identifiant ?? "", ($0.id as NSString).lastPathComponent]) }
    }

    var body: some View {
        let apps = Self.triées(Self.trouvées(mots), tri, ouvertes: ouvertes)
        VStack(alignment: .leading, spacing: 12) {
            if !apps.isEmpty {
                HStack(spacing: 10) {
                    if mots.isEmpty {
                        Text("Coche celles dont tu ne te sers plus. Avant de jeter quoi que ce soit, Vigyl te montre tout ce qu'elles ont laissé ailleurs.")
                            .font(.system(size: 12.5)).foregroundStyle(Thème.texteSecondaire).fixedSize(horizontal: false, vertical: true)
                    } else {
                        CarréTeinté(symbole: "square.grid.2x2", couleur: Thème.sarcelle, côté: 28)
                        Text("Tes apps").font(.system(size: 14, weight: .semibold)).foregroundStyle(Thème.texte)
                    }
                    Spacer(minLength: 16)
                    Text(String(localized: "\(apps.count) apps, \(Octets.lisible(Int(clamping: apps.reduce(0) { $0 + ($1.octets ?? 0) })))", comment: "Ménage, compte des apps ; accordé au pluriel par le catalogue"))
                        .font(.system(size: 12.5).monospacedDigit()).foregroundStyle(Thème.texteTertiaire).fixedSize()
                    Picker("Trier", selection: $tri) {
                        Text("Pas ouvertes depuis longtemps d'abord").tag(Tri.oubliées)
                        Text("Plus grosses d'abord").tag(Tri.taille)
                        Text("Par nom").tag(Tri.nom)
                    }
                    .labelsHidden().fixedSize().controlSize(.small)
                }
                LazyVStack(spacing: 0) {
                    ForEach(Array(apps.enumerated()), id: \.element.id) { i, a in
                        if i > 0 { LiseréDeLigne(retrait: 76) }
                        ligne(a)
                    }
                }
                .surfaceDeCarte(rayon: 12)
            } else if mots.isEmpty {
                HStack(spacing: 12) {
                    ProgressView().controlSize(.small)
                    Text("Vigyl lit tes apps et leur taille. Rien n'est touché.").font(.system(size: 13)).foregroundStyle(Thème.texteSecondaire)
                    Spacer(minLength: 0)
                }
                .padding(16).surfaceDeCarte(rayon: 12)
            }
        }
        .task { await ménage.lisLesApps { vigie.trace("ménage", $0) } }
        .onAppear { lisLesOuvertes() }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didLaunchApplicationNotification)) { _ in lisLesOuvertes() }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didTerminateApplicationNotification)) { _ in lisLesOuvertes() }
    }

    private func lisLesOuvertes() { ouvertes = Set(NSWorkspace.shared.runningApplications.compactMap { $0.bundleURL?.path }) }

    private func ligne(_ a: AppInstallée) -> some View {
        let cochée = Binding(get: { ménage.appsCochées.contains(a.id) }, set: { if $0 { ménage.appsCochées.insert(a.id) } else { ménage.appsCochées.remove(a.id) } })
        return HStack(spacing: 10) {
            Toggle(isOn: cochée) { Text(a.nom) }.toggleStyle(.checkbox).labelsHidden()
            Image(nsImage: Self.icône(a.id)).resizable().interpolation(.high).frame(width: 28, height: 28)
            VStack(alignment: .leading, spacing: 3) {
                Text(a.nom).font(.system(size: 13, weight: .medium)).foregroundStyle(Thème.texte).lineLimit(1)
                    .explicable(.emplacementDisque(chemin: a.id))
                if ouvertes.contains(a.id) {
                    Text("Ouverte en ce moment").font(.system(size: 12, weight: .medium)).foregroundStyle(Thème.vert)
                } else if a.dernierSigne != nil {
                    Ancienneté(date: a.dernierSigne, repère: a.repère == .écriture ? .inutilisée : a.repère)
                        .help(a.repère == .écriture ? String(localized: "macOS n'a noté aucune ouverture : c'est la date de ses derniers réglages écrits.", comment: "Ménage, aide d'une app") : "")
                } else {
                    Text("macOS n'a noté aucune ouverture").font(.system(size: 12, weight: .medium)).foregroundStyle(Thème.texteTertiaire)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(a.octets.map { Octets.lisible(Int(clamping: $0)) } ?? "…").font(.system(size: 12.5).monospacedDigit()).foregroundStyle(Thème.texteSecondaire)
            GestesDeLigne(chemin: a.id)
            Button("Désinstaller…") { ménage.demandeDésinstallation(a.id) }.buttonStyle(.neutreRougePetit).fixedSize()
        }
        .padding(.horizontal, 12).padding(.vertical, 9)
    }

    /// Les icônes lues une fois : `icon(forFile:)` lit le disque.
    private static func icône(_ chemin: String) -> NSImage {
        if let i = icônes[chemin] { return i }
        let i = NSWorkspace.shared.icon(forFile: chemin)
        icônes[chemin] = i
        return i
    }
}

/// Toutes les apps cochées, dans une seule feuille. Au pied de la page, visible quel que soit l'endroit de la liste.
struct BoutonDésinstallerLesApps: View {
    private var ménage: Ménage { .partagé }
    var body: some View {
        let l = ménage.appsChoisies
        Button(String(localized: "Désinstaller \(l.count) apps…", comment: "Ménage, bouton qui ouvre la feuille de désinstallation ; accordé au pluriel par le catalogue")) { ménage.demandeDésinstallation(l.map(\.id)) }
            .buttonStyle(BoutonNeutre(petit: false, couleur: Thème.rouge)).fixedSize()
    }
}

// MARK: - Les systèmes des simulateurs

struct SystèmesDesSimulateurs: View {
    private var ménage: Ménage { .partagé }
    @State private var repliée = false
    @State private var copiée: String?

    var body: some View {
        let l = ménage.systèmesSimulés.sorted { $0.dépassé && !$1.dépassé }
        if !l.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                EnTêteDePartie(symbole: "cpu", couleur: Thème.violet, titre: String(localized: "Systèmes des simulateurs", comment: "Ménage, section"),
                                compte: String(localized: "\(l.count) éléments", comment: "Nettoyage, tuile d'un avis ; accordé au pluriel par le catalogue"),
                                octets: l.reduce(0) { $0 + $1.octets }, repliée: $repliée) { EmptyView() }
                if !repliée {
                    Text("Ils n'ont pas de case : macOS les garde à part, et la commande d'Apple les efface pour de bon, sans la corbeille.")
                        .font(.system(size: 12)).foregroundStyle(Thème.texteTertiaire).fixedSize(horizontal: false, vertical: true)
                    VStack(spacing: 0) {
                        ForEach(Array(l.enumerated()), id: \.element.id) { i, s in
                            if i > 0 { LiseréDeLigne(retrait: 12) }
                            rangée(s)
                        }
                    }
                    .surfaceDeCarte(rayon: 12)
                }
            }
        }
    }

    private func rangée(_ s: SystèmeSimulé) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text(verbatim: s.nom).font(.system(size: 13, weight: .medium)).foregroundStyle(Thème.texte)
                    PastilleDAvis(avis: s.dépassé ? .effaçable : .àRegarder)
                }
                Ancienneté(date: s.utilisé, repère: .ouverture)
                Text(s.dépassé ? String(localized: "En trop : une version plus récente est installée. Ses simulateurs ne démarreront plus.", comment: "Ménage, raison d'une ligne")
                               : String(localized: "Tous tes simulateurs de cette version en ont besoin.", comment: "Ménage, raison d'une ligne"))
                    .font(.system(size: 12)).foregroundStyle(Thème.texteSecondaire).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(Octets.lisible(Int(clamping: s.octets))).font(.system(size: 12.5).monospacedDigit()).foregroundStyle(Thème.texteSecondaire)
            Button {
                guard PressePapiersDeVigyl.écris(s.commande) else { return }
                copiée = s.id
                Task { try? await Task.sleep(for: BoutonCopier.duréeRetour); copiée = nil }   // une annulation n'est pas un défaut
            } label: {
                Label(copiée == s.id ? String(localized: "Copiée", comment: "Bouton de la rubrique Ménage") : String(localized: "Copier la commande", comment: "Bouton de la rubrique Ménage"), systemImage: copiée == s.id ? "checkmark" : "doc.on.doc")
                    .contentTransition(.symbolEffect(.replace)).frame(height: 16)
            }
            .buttonStyle(.neutrePetit).fixedSize()
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
        .help(s.commande)
    }
}

// MARK: - Où est la place

/// LA CARTE : chaque gros dossier, et ce qu'il y a dedans au clic. Rien ne se coche ici : elle répond à « où
/// sont passés mes gigaoctets ? », et la liste du dessus à « qu'est-ce que je peux jeter ? ».
struct SectionDeLaPlace: View {
    private var ménage: Ménage { .partagé }
    @State private var repliée = false
    @State private var tout = false
    @State private var ouverts: Set<String> = []

    var body: some View {
        // 100 Mo : la carte cherche les gigaoctets, pas la centaine de petits dossiers cachés d'un compte.
        let liste = ménage.mesures.filter { $0.refus == nil && $0.octets >= Parcours.seuilGros && $0.emplacement.genre != .corbeille }
        if !liste.isEmpty {
            let visibles = tout ? liste : Array(liste.prefix(VueNettoyage.lignes))
            let max = liste.first?.octets ?? 1
            VStack(alignment: .leading, spacing: 8) {
                EnTêteDePartie(symbole: "chart.bar.xaxis", couleur: Thème.bleu, titre: String(localized: "Où est ta place", comment: "Ménage, section"),
                                compte: String(localized: "Clique un dossier pour voir ce qu'il contient", comment: "Ménage, section"),
                                octets: liste.reduce(0) { $0 + $1.octets }, repliée: $repliée) { EmptyView() }
                if !repliée {
                    LazyVStack(spacing: 0) {
                        ForEach(Array(visibles.enumerated()), id: \.element.id) { i, m in
                            if i > 0 { LiseréDeLigne(retrait: 12) }
                            dossier(m, max)
                        }
                        if liste.count > VueNettoyage.lignes {
                            LiseréDeLigne(retrait: 0)
                            BoutonDuReste(nombre: liste.count - VueNettoyage.lignes, octets: liste.dropFirst(VueNettoyage.lignes).reduce(0) { $0 + $1.octets }, tout: $tout)
                        }
                    }
                    .surfaceDeCarte(rayon: 12)
                }
            }
        }
    }

    @ViewBuilder private func dossier(_ m: MesureMénage, _ max: UInt64) -> some View {
        let ouvert = ouverts.contains(m.id)
        let enfants = m.enfants.filter { $0.octets >= Parcours.seuilGros / 10 }.prefix(12)
        VStack(alignment: .leading, spacing: 0) {
            Button { withAnimation(.snappy) { if ouvert { ouverts.remove(m.id) } else { ouverts.insert(m.id) } } } label: {
                HStack(spacing: 10) {
                    Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold)).foregroundStyle(Thème.texteTertiaire)
                        .rotationEffect(.degrees(ouvert ? 90 : 0)).frame(width: 12)
                        .opacity(enfants.isEmpty ? 0 : 1)
                    Text(m.emplacement.nom).font(.system(size: 13, weight: .medium)).foregroundStyle(Thème.texte).lineLimit(1)
                        .frame(width: 210, alignment: .leading)
                    barre(m.octets, max, 6)
                    Text(Octets.lisible(Int(clamping: m.octets))).font(.system(size: 12.5).monospacedDigit()).foregroundStyle(Thème.texteSecondaire).frame(width: 80, alignment: .trailing)
                }
                .padding(.horizontal, 12).padding(.vertical, 10).contentShape(.rect)
            }
            .buttonStyle(.plain)
            .explicable(.emplacementDisque(chemin: m.id))
            if ouvert {
                VStack(alignment: .leading, spacing: 8) {
                    Text(m.emplacement.explication).font(.system(size: 12)).foregroundStyle(Thème.texteTertiaire).fixedSize(horizontal: false, vertical: true)
                    ForEach(enfants) { e in
                        HStack(spacing: 10) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(nom(e)).font(.system(size: 12.5)).foregroundStyle(Thème.texte).lineLimit(1).truncationMode(.middle)
                                Ancienneté(date: e.écrit)
                            }
                            .frame(width: 210, alignment: .leading)
                            barre(e.octets, m.octets, 4)
                            Text(Octets.lisible(Int(clamping: e.octets))).font(.system(size: 12.5).monospacedDigit()).foregroundStyle(Thème.texteSecondaire).frame(width: 80, alignment: .trailing)
                            GestesDeLigne(chemin: e.chemin)
                        }
                    }
                    if let app = m.app {
                        Button { ménage.demandeDésinstallation(app) } label: {
                            Label(String(localized: "Désinstaller \(((app as NSString).lastPathComponent as NSString).deletingPathExtension)", comment: "Bouton de la rubrique Ménage"), systemImage: "trash")
                        }
                        .buttonStyle(.neutreRougePetit)
                    }
                }
                .padding(.leading, 34).padding(.trailing, 12).padding(.bottom, 12)
            }
        }
    }

    /// Le dossier d'un appareil simulé est une suite de 36 caractères : son nom dit de quoi on parle.
    private func nom(_ e: EnfantMesuré) -> String {
        ménage.simulateurs.first { $0.id == e.nom }.map { $0.nom + ", " + $0.système } ?? (e.nom.hasSuffix(".app") ? String(e.nom.dropLast(4)) : e.nom)
    }

    private func barre(_ o: UInt64, _ max: UInt64, _ h: CGFloat) -> some View {
        Capsule().fill(Thème.relief).frame(height: h)
            .overlay(alignment: .leading) {
                GeometryReader { g in Capsule().fill(Thème.bleu.opacity(0.8)).frame(width: Swift.max(h, g.size.width * Double(o) / Double(Swift.max(1, max)))) }
            }
            .accessibilityHidden(true)
    }
}
