//  VueMénage.swift
//  Vigyl
//
//  LA RUBRIQUE MÉNAGE : ce qui prend de la place, du plus gros au plus petit, avec pour chaque
//  dossier ce qu'il contient, ce qui se passe si on le vide, et les deux seuls gestes que Vigyl
//  propose : le montrer dans le Finder, copier la commande de l'outil qui l'a rempli.
//
//  Une barre fine sous chaque ligne donne la taille relative au plus gros dossier : l'oeil compare
//  des longueurs plus vite que des nombres, et les nombres restent là pour qui veut le chiffre.

import SwiftUI
import AppKit

struct VueMénage: View {
    @Environment(Vigie.self) private var vigie
    private var ménage: Ménage { .partagé }
    @State private var toutAfficher = false

    /// 15 lignes d'abord : les dossiers qui comptent tiennent dans le premier écran ; les caches
    /// de quelques kilo-octets, souvent plus d'une centaine, restent derrière un clic.
    private static let lignesVisibles = 15

    var body: some View {
        let _ = SurveillantPrincipal.partagé.marque(String(localized: "dessin Ménage", comment: "Étiquette d'une pause de l'acteur principal"))
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                // L'en tête vit dans sa propre vue : pendant la mesure, le dossier en cours change
                // 194 fois, et seul l'en tête doit se redessiner, pas la liste.
                EnTêteMénage(toutAfficher: $toutAfficher)
                if !ménage.disques.isEmpty { CarteDisques(disques: ménage.disques) }
                if !ménage.grosFichiers.isEmpty { CarteGrosFichiers(fichiers: ménage.grosFichiers) }
                if !ménage.applications.isEmpty { CarteApplications(apps: ménage.applications) }
                if !ménage.mesures.isEmpty { liste }
                pied
            }
            .padding(24)
            .frame(maxWidth: 900, alignment: .leading)
        }
        // LA FENÊTRE VOLANTE DE LA DÉSINSTALLATION (D107), ouverte par une ligne reliée à une app
        // ou par la carte des applications.
        .sheet(item: Bindable(ménage).demande) { d in
            FeuilleDésinstallation(app: d.id)
        }
    }

    // MARK: Liste

    private var liste: some View {
        let toutes = ménage.mesures
        let visibles = toutAfficher ? toutes : Array(toutes.prefix(Self.lignesVisibles))
        let reste = toutes.dropFirst(visibles.count)
        let plusGros = max(1, toutes.first?.octets ?? 1)
        return VStack(alignment: .leading, spacing: 8) {
            ÉtiquetteDeSection(titre: String(localized: "Les plus gros dossiers", comment: "Section de la rubrique Ménage"),
                               précision: String(localized: "du plus gros au plus petit", comment: "Section de la rubrique Ménage"))
            VStack(spacing: 0) {
                ForEach(Array(visibles.enumerated()), id: \.element.id) { i, m in
                    if i > 0 { Rectangle().fill(Thème.liseré).frame(height: 1).padding(.leading, 64) }
                    LigneMénage(mesure: m, plusGros: plusGros)
                }
            }
            .surfaceDeCarte()
            if !reste.isEmpty {
                Button {
                    withAnimation(.snappy) { toutAfficher = true }
                } label: {
                    Text(String(localized: "\(reste.count) autres dossiers, \(Octets.lisible(Int(clamping: reste.reduce(0) { $0 + $1.octets }))) à eux tous", comment: "Bouton de la rubrique Ménage"))
                }
                .buttonStyle(.link)
                .padding(.leading, 4)
            }
        }
    }

    // MARK: Pied

    @ViewBuilder
    private var pied: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let fin = ménage.terminéeÀ, let d = ménage.duréeTotale {
                Text(String(localized: "Mesuré à \(fin.formatted(date: .omitted, time: .standard)), en \(Self.secondes(d)).", comment: "Pied de la rubrique Ménage"))
            }
            Text("~/Library n'est mesurée que pour les dossiers listés : les conteneurs des apps y sont protégés, et les parcourir ferait demander une autorisation par macOS. Les disques externes ne sont pas parcourus, pour la même raison ; leur place libre est lue sans ouvrir un seul fichier.")
            Text("Taille sur le disque, comme l'affiche le Finder. Un fichier cloné par APFS compte dans chaque dossier qui le contient : jeter l'un ne libère pas toujours toute sa taille.")
            if !ménage.absents.isEmpty {
                Text(String(localized: "Absents de ce Mac : \(ménage.absents.map(\.nom).formatted(.list(type: .and)))", comment: "Pied de la rubrique Ménage"))
            }
        }
        .font(.caption).foregroundStyle(.tertiary)
        .fixedSize(horizontal: false, vertical: true)
    }

    nonisolated static func secondes(_ d: Duration) -> String {
        let s = Double(d.components.seconds) + Double(d.components.attoseconds) / 1e18
        return s.formatted(.number.precision(.fractionLength(1)).locale(Langue.locale)) + " s"
    }
}

private struct LigneMénage: View {
    @Environment(Assistant.self) private var assistant
    @Environment(Vigie.self) private var vigie
    let mesure: MesureMénage
    let plusGros: UInt64
    @State private var copiée = false

    private var e: EmplacementMénage { mesure.emplacement }

    var body: some View {
        let _ = SurveillantPrincipal.partagé.compte(String(localized: "dessin d'une ligne Ménage", comment: "Compte d'une pause de l'acteur principal"))
        HStack(alignment: .top, spacing: 14) {
            CarréTeinté(symbole: symbole, couleur: teinte, côté: 36)
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(e.nom).font(.system(size: 15, weight: .semibold)).lineLimit(1)
                        .explicable(.emplacementDisque(chemin: e.id))
                    Text(e.cheminCourt)
                        .font(.caption.monospaced()).foregroundStyle(Thème.texteTertiaire)
                        .lineLimit(1).truncationMode(.middle)
                        .textSelection(.enabled)
                    Spacer(minLength: 8)
                    Text(mesure.refus == nil ? Octets.lisible(Int(clamping: mesure.octets)) : "…")
                        .font(.body.monospacedDigit().weight(.semibold))
                        .foregroundStyle(mesure.refus == nil ? .primary : .tertiary)
                }
                proportion
                Text(e.explication)
                    .font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if let refus = mesure.refus {
                    Label(refus, systemImage: "lock")
                        .font(.caption).foregroundStyle(.orange)
                } else {
                    Text(détails).font(.caption.monospacedDigit()).foregroundStyle(.tertiary)
                }
                gestes.padding(.top, 2)
            }
        }
        .padding(.horizontal, 20).padding(.vertical, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Longueur relative au plus gros dossier mesuré. 3 points au minimum : un dossier de quelques
    /// octets garde une trace visible, et se lit quand même comme « presque rien ».
    private var proportion: some View {
        let fraction = Double(mesure.octets) / Double(plusGros)
        return Capsule().fill(.quaternary).frame(height: 4)
            .overlay(alignment: .leading) {
                GeometryReader { g in
                    Capsule().fill(teinte.opacity(0.75))
                        .frame(width: max(3, g.size.width * fraction))
                }
            }
            .accessibilityHidden(true)
    }

    private var détails: String {
        var t = String(localized: "\(Nombre.lisible(mesure.fichiers)) fichiers, lus en \(VueMénage.secondes(mesure.durée))", comment: "Détail d'une ligne de la rubrique Ménage")
        if mesure.illisibles > 0 {
            t += String(localized: ", \(mesure.illisibles) sous dossiers refusés par macOS, absents du total", comment: "Détail d'une ligne de la rubrique Ménage")
        }
        if !mesure.nonParcourus.isEmpty {
            t += String(localized: ", non parcouru car protégé par macOS : \(mesure.nonParcourus.joined(separator: ", "))", comment: "Détail d'une ligne de la rubrique Ménage")
        }
        if mesure.interrompue {
            t += String(localized: ", mesure arrêtée avant la fin", comment: "Détail d'une ligne de la rubrique Ménage")
        }
        return t
    }

    private var gestes: some View {
        HStack(spacing: 8) {
            Button("Afficher dans le Finder") { RévèleDansFinder.révèle(e.id) }
                .buttonStyle(.neutrePetit)
            // « QU'EST CE QUE C'EST ? », visible, à côté du Finder. Le clic droit « Expliquer »
            // existe aussi sur le nom ; ce bouton évite d'avoir à le deviner.
            Button { assistant.explique(.emplacementDisque(chemin: e.id), vigie: vigie) } label: {
                Label("Qu'est ce que c'est ?", systemImage: "sparkles")
            }
            .buttonStyle(.neutrePetit)
            // DÉSINSTALLER, quand le dossier appartient à une app installée : `~/pinokio` et
            // Pinokio.app. La feuille cherche toutes ses traces avant de rien toucher (D107).
            if let app = mesure.app {
                Button(role: .destructive) { Ménage.partagé.demandeDésinstallation(app) } label: {
                    Label(String(localized: "Désinstaller \(((app as NSString).lastPathComponent as NSString).deletingPathExtension)", comment: "Bouton de la rubrique Ménage"),
                          systemImage: "trash")
                }
                .buttonStyle(.neutreRougePetit)
            }
            if let commande = e.commande {
                Text(commande)
                    .font(.caption.monospaced())
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .background(.quaternary.opacity(0.6), in: .rect(cornerRadius: 6))
                    .textSelection(.enabled)
                Button {
                    if PressePapiersDeVigyl.écris(commande) {
                        copiée = true
                        Task { try? await Task.sleep(for: BoutonCopier.duréeRetour); copiée = false }
                    }
                } label: {
                    Label(copiée ? String(localized: "Copiée", comment: "Bouton de la rubrique Ménage") : String(localized: "Copier la commande", comment: "Bouton de la rubrique Ménage"),
                          systemImage: copiée ? "checkmark" : "doc.on.doc")
                        .contentTransition(.symbolEffect(.replace))
                }
                .buttonStyle(.neutrePetit)
                .help("Vigyl ne la lance pas : colle la dans le Terminal si tu veux vider ce dossier.")
            }
        }
    }

    private var symbole: String {
        switch e.genre {
        case .xcode: "hammer"
        case .simulateur: "iphone"
        case .paquets: "shippingbox"
        case .cache: "archivebox"
        case .corbeille: "trash"
        case .téléchargements: "arrow.down.circle"
        case .personnel: "folder"
        }
    }

    private var teinte: Color {
        switch e.genre {
        case .xcode: .blue
        case .simulateur: .indigo
        case .paquets: .brown
        case .cache: .gray
        case .corbeille: .orange
        case .téléchargements: .teal
        case .personnel: .cyan
        }
    }
}

/// La place de chaque disque, lue avant tout le reste : sur une page de ménage, le premier chiffre
/// utile est ce qui reste libre, pas ce qui est occupé.
private struct CarteDisques: View {
    let disques: [DisqueMénage]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(disques) { d in
                let occupé = max(0, d.total - d.libre)
                let fraction = d.total > 0 ? Double(occupé) / Double(d.total) : 0
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Image(systemName: d.interne ? "internaldrive" : "externaldrive")
                            .foregroundStyle(.secondary)
                        Text(d.nom).font(.body.weight(.medium))
                        Spacer(minLength: 8)
                        Text(String(localized: "\(Octets.lisible(Int(clamping: d.libre))) libres sur \(Octets.lisible(Int(clamping: d.total)))", comment: "Place d'un disque, rubrique Ménage"))
                            .font(.callout.monospacedDigit()).foregroundStyle(.secondary)
                        if !d.interne {
                            Button("Afficher dans le Finder") { RévèleDansFinder.révèle(d.chemin) }
                                .buttonStyle(.neutrePetit)
                        }
                    }
                    Capsule().fill(.quaternary).frame(height: 6)
                        .overlay(alignment: .leading) {
                            GeometryReader { g in
                                Capsule().fill(Thème.bleu)
                                    .frame(width: max(6, g.size.width * fraction))
                            }
                        }
                        .accessibilityLabel(Text(String(localized: "\(Int((fraction * 100).rounded())) % occupé", comment: "Accessibilité, barre d'un disque")))
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .surfaceDeCarte()
    }
}

/// Les plus gros fichiers, tous dossiers confondus. Un fichier de 28 Go se jette d'un geste ;
/// il ne doit pas se cacher dans le total d'un dossier.
private struct CarteGrosFichiers: View {
    @Environment(Assistant.self) private var assistant
    @Environment(Vigie.self) private var vigie
    let fichiers: [GrosFichier]

    var body: some View {
        let _ = SurveillantPrincipal.partagé.marque(String(localized: "dessin des gros fichiers", comment: "Étiquette d'une pause de l'acteur principal"))
        VStack(alignment: .leading, spacing: 10) {
            ÉtiquetteDeSection(titre: String(localized: "Les plus gros fichiers", comment: "Section de la rubrique Ménage"),
                               précision: String(localized: "\(Octets.lisible(Int(clamping: fichiers.reduce(0) { $0 + $1.octets }))) à eux \(fichiers.count)", comment: "Total des gros fichiers, rubrique Ménage"))
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 8) {
                ForEach(fichiers) { f in
                    GridRow {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(f.nom).font(.callout).lineLimit(1).truncationMode(.middle)
                            Text(f.dossierCourt).font(.caption.monospaced()).foregroundStyle(.tertiary)
                                .lineLimit(1).truncationMode(.middle)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .help(f.chemin)
                        .explicable(.emplacementDisque(chemin: f.chemin))
                        Text(Octets.lisible(Int(clamping: f.octets)))
                            .font(.callout.monospacedDigit().weight(.semibold))
                            .gridColumnAlignment(.trailing)
                        Button {
                            RévèleDansFinder.révèle(f.chemin)
                        } label: {
                            Image(systemName: "magnifyingglass")
                        }
                        .buttonStyle(.neutrePetit)
                        .help("Afficher dans le Finder")
                        .accessibilityLabel(Text("Afficher dans le Finder"))
                        Button {
                            assistant.explique(.emplacementDisque(chemin: f.chemin), vigie: vigie)
                        } label: {
                            Image(systemName: "sparkles")
                        }
                        .buttonStyle(.neutrePetit)
                        .help("Qu'est ce que c'est ?")
                        .accessibilityLabel(Text("Qu'est ce que c'est ?"))
                    }
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .surfaceDeCarte()
    }
}

/// LES APPS INSTALLÉES, DU PLUS GROS PAQUET AU PLUS PETIT, chacune avec « Désinstaller ».
/// La taille est celle du paquet seul : ce que l'app a laissé ailleurs se mesure dans la feuille.
private struct CarteApplications: View {
    @Environment(Assistant.self) private var assistant
    @Environment(Vigie.self) private var vigie
    let apps: [AppInstallée]
    @State private var toutes = false

    /// 8 d'abord : les plus grosses tiennent dans un écran, les autres restent derrière un clic.
    private static let visibles = 8
    /// Les icônes lues une fois : `icon(forFile:)` lit le disque.
    @MainActor private static var icônes: [String: NSImage] = [:]

    var body: some View {
        let montrées = toutes ? apps : Array(apps.prefix(Self.visibles))
        VStack(alignment: .leading, spacing: 10) {
            ÉtiquetteDeSection(titre: String(localized: "Les applications", comment: "Section de la rubrique Ménage"),
                               précision: String(localized: "\(apps.count) apps, \(Octets.lisible(Int(clamping: apps.compactMap(\.octets).reduce(0, +))))", comment: "Total des applications, rubrique Ménage"))
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 8) {
                ForEach(montrées) { a in
                    GridRow {
                        HStack(spacing: 8) {
                            Image(nsImage: Self.icône(a.id)).resizable().interpolation(.high).frame(width: 22, height: 22)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(a.nom).font(.callout).lineLimit(1)
                                Text(a.identifiant ?? a.id).font(.caption.monospaced()).foregroundStyle(.tertiary).lineLimit(1).truncationMode(.middle)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .help(a.id)
                        .explicable(.emplacementDisque(chemin: a.id))
                        Text(a.octets.map { Octets.lisible(Int(clamping: $0)) } ?? "…")
                            .font(.callout.monospacedDigit().weight(.semibold))
                            .gridColumnAlignment(.trailing)
                        Button { RévèleDansFinder.révèle(a.id) } label: { Image(systemName: "magnifyingglass") }
                            .buttonStyle(.neutrePetit)
                            .help("Afficher dans le Finder").accessibilityLabel(Text("Afficher dans le Finder"))
                        Button { assistant.explique(.emplacementDisque(chemin: a.id), vigie: vigie) } label: { Image(systemName: "sparkles") }
                            .buttonStyle(.neutrePetit)
                            .help("Qu'est ce que c'est ?").accessibilityLabel(Text("Qu'est ce que c'est ?"))
                        Button(role: .destructive) { Ménage.partagé.demandeDésinstallation(a.id) } label: { Image(systemName: "trash") }
                            .buttonStyle(.neutreRougePetit)
                            .help("Désinstaller").accessibilityLabel(Text("Désinstaller"))
                    }
                }
            }
            if apps.count > Self.visibles {
                Button(toutes ? String(localized: "Moins", comment: "Bouton de la carte des applications")
                              : String(localized: "\(apps.count - Self.visibles) autres apps", comment: "Bouton de la carte des applications")) {
                    withAnimation(.snappy) { toutes.toggle() }
                }
                .buttonStyle(.link)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .surfaceDeCarte()
    }

    private static func icône(_ chemin: String) -> NSImage {
        if let i = icônes[chemin] { return i }
        let i = NSWorkspace.shared.icon(forFile: chemin)
        icônes[chemin] = i
        return i
    }
}

private struct EnTêteMénage: View {
    @Environment(Vigie.self) private var vigie
    @Binding var toutAfficher: Bool
    private var ménage: Ménage { .partagé }

    var body: some View {
        enTête
    }


    private var enTête: some View {
        HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text(Rubrique.ménage.titre)
                    .font(.system(size: 30, weight: .semibold))
                Text(phrase)
                    .font(.system(size: 15)).foregroundStyle(Thème.texteSecondaire)
                    .contentTransition(.numericText())
                    .fixedSize(horizontal: false, vertical: true)
                Text("Mesuré seulement quand tu le demandes. Vigyl ne jette rien de lui même : tu jettes dans le Finder, tu colles la commande de l'outil qui a rempli le dossier, tu désinstalles une app, ou tu ouvres « Nettoyer ». Dans les deux derniers cas, tout part à la corbeille, après que tu l'as vu et laissé coché.")
                    .font(.callout).foregroundStyle(Thème.texteTertiaire)
                    .fixedSize(horizontal: false, vertical: true)
                if ménage.mesureEnCours {
                    ProgressView(value: Double(ménage.faits), total: Double(max(1, ménage.àFaire)))
                        .progressViewStyle(.linear)
                        .frame(maxWidth: 360)
                        .padding(.top, 6)
                }
            }
            Spacer(minLength: 12)
            if ménage.mesureEnCours {
                Button("Arrêter") { ménage.arrête() }
                    .buttonStyle(.neutre)
            } else {
                Button("Nettoyer…") { NotificationCenter.default.post(name: .vigylOuvreLeNettoyage, object: nil) }
                    .buttonStyle(.neutre)
                Button(ménage.mesures.isEmpty ? String(localized: "Mesurer", comment: "Bouton de la rubrique Ménage")
                                              : String(localized: "Mesurer à nouveau", comment: "Bouton de la rubrique Ménage")) {
                    toutAfficher = false
                    ménage.mesure { vigie.trace("ménage", $0) }
                }
                .buttonStyle(.plein)
                .keyboardShortcut("r", modifiers: .command)
            }
        }
    }

    private var phrase: String {
        if let e = ménage.enCours {
            return String(localized: "Mesure de \(e.nom), \(ménage.faits + 1) sur \(ménage.àFaire)", comment: "Phrase de la rubrique Ménage")
        }
        if ménage.mesures.isEmpty {
            return String(localized: "Ce qui prend de la place sur ton disque.", comment: "Phrase de la rubrique Ménage")
        }
        return String(localized: "\(Octets.lisible(Int(clamping: ménage.total))) dans \(ménage.mesures.count) dossiers.", comment: "Phrase de la rubrique Ménage")
    }

}
