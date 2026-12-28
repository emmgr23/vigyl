//  FeuilleDésinstallation.swift
//  Vigyl
//
//  Trois temps, jamais mélangés : chercher (rien n'est touché), montrer tout avec une case par
//  trace, puis, au bouton rouge seulement, mettre à la corbeille (D107). La corbeille, pas
//  l'effacement : « Remettre » dans le Finder défait tout tant qu'elle n'est pas vidée.

import SwiftUI
import AppKit

struct FeuilleDésinstallation: View {
    @Environment(Vigie.self) private var vigie
    @Environment(Assistant.self) private var assistant
    @Environment(\.dismiss) private var ferme
    /// Une app, ou plusieurs cochées dans la liste : la même fenêtre, un groupe par app, un seul bouton rouge.
    let apps: [String]

    private enum Phase { case recherche, liste, jet, fin }
    @State private var phase: Phase = .recherche
    @State private var endroit = ""
    @State private var rapports: [RapportDeTraces] = []
    @State private var cochées: Set<String> = []
    /// Les programmes en cours, par app.
    @State private var tournent: [String: [ProcessusVu]] = [:]
    @State private var repliées: Set<String> = []
    @State private var réponseDuFinder: CorbeilleDuFinder.Issue?
    @State private var résultats: [String: RésultatDeJet] = [:]

    /// 1 seconde entre deux relectures des programmes de l'app pendant que la liste est ouverte :
    /// assez vite pour que « Quitter » se voie, et une lecture coûte quelques millisecondes (M9).
    private static let intervalleProcessus: Duration = .seconds(1)

    var body: some View {
        VStack(spacing: 0) {
            enTête.padding(20)
            Divider()
            Group {
                switch phase {
                case .recherche: recherche
                case .liste, .jet: liste
                case .fin: fin
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            Divider()
            pied.padding(16)
        }
        .frame(width: 680, height: 640)
        .background(Thème.carte)
        .task { await cherche() }
        .task(id: phase) { await surveilleLesProcessus() }
    }

    // MARK: En tête

    private var enTête: some View {
        HStack(spacing: 14) {
            // 4 icônes au plus, posées l'une sur l'autre : au delà, le titre dit le nombre.
            HStack(spacing: -22) {
                ForEach(Array(apps.prefix(4)), id: \.self) { a in
                    Image(nsImage: NSWorkspace.shared.icon(forFile: a))
                        .resizable().interpolation(.high)
                        .frame(width: seule ? 52 : 44, height: seule ? 52 : 44)
                }
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(seule ? String(localized: "Désinstaller \(nom(apps[0]))", comment: "Titre de la feuille de désinstallation")
                           : String(localized: "Désinstaller \(apps.count) apps", comment: "Titre de la feuille de désinstallation ; accordé au pluriel par le catalogue"))
                    .font(.title3.weight(.semibold))
                Text(seule ? sousTitre(apps[0]) : apps.map { nom($0) }.joined(separator: ", "))
                    .font(seule ? .caption.monospaced() : .caption).foregroundStyle(.secondary)
                    .lineLimit(seule ? 1 : 2).truncationMode(seule ? .middle : .tail)
                    .textSelection(.enabled)
            }
            Spacer(minLength: 8)
        }
    }

    private var seule: Bool { apps.count == 1 }
    private func rapport(_ app: String) -> RapportDeTraces? { rapports.first { $0.app == app } }
    private func nom(_ app: String) -> String { rapport(app)?.nom ?? ((app as NSString).lastPathComponent as NSString).deletingPathExtension }

    private func sousTitre(_ app: String) -> String {
        let rapport = rapport(app)
        var parts: [String] = []
        if let v = rapport?.version { parts.append(v) }
        if let id = rapport?.identifiant { parts.append(id) }
        if let é = rapport?.équipe { parts.append(String(localized: "équipe \(é)", comment: "Sous titre de la feuille de désinstallation")) }
        return parts.isEmpty ? app : parts.joined(separator: "  ·  ")
    }

    // MARK: Recherche

    private var recherche: some View {
        VStack(spacing: 14) {
            ProgressView().controlSize(.large)
            Text("Vigyl cherche tout ce que l'app a laissé sur ton Mac. Rien n'est touché.")
                .font(.callout).foregroundStyle(.secondary)
            if !seule, rapports.count < apps.count {
                Text(String(localized: "\(nom(apps[rapports.count])), \(rapports.count + 1) sur \(apps.count)", comment: "Recherche d'une désinstallation de plusieurs apps ; un nom, un rang, un nombre"))
                    .font(.callout.weight(.medium)).foregroundStyle(Thème.texte)
            }
            Text(endroit)
                .font(.caption.monospaced()).foregroundStyle(.tertiary)
                .lineLimit(1).truncationMode(.middle)
                .frame(maxWidth: 480)
                .contentTransition(.opacity)
        }
        .padding(40)
    }

    private func cherche() async {
        for app in apps {
            let r = await Désinstallation.cherche(app) { endroit = $0 }
            guard !Task.isCancelled else { return }
            // COCHÉ D'AVANCE : ce qui est à l'app sans doute possible, au système compris. Pour une seule app,
            // aussi ce qui porte son nom dans la bibliothèque. JAMAIS ce qui n'est trouvé que par son nom dans le dossier
            // personnel : `~/Obsidian` est l'app pour le nom et les notes de quelqu'un pour le contenu. Pour
            // plusieurs, personne ne relit cent lignes, donc jamais. Un portefeuille ou un coffre : jamais.
            cochées.formUnion(r.traces.filter { !$0.sensible && ($0.sûr || (seule && $0.àToi && $0.lieu != .personnel)) }.map(\.id))
            rapports.append(r)
            note(r)
        }
        withAnimation(.snappy) { phase = .liste }
    }

    private func note(_ r: RapportDeTraces) {
        let total = r.traces.compactMap(\.octets).reduce(0, +)
        vigie.trace("ménage", String(localized: "désinstallation, recherche pour \(r.nom) : \(r.traces.count) traces, \(Octets.lisible(Int(clamping: total))), \(r.refusés.count) endroits refusés, en \(Vigie.ms(r.durée)) ms", comment: "Trace de la rubrique Ménage"))
        for t in r.traces {
            vigie.trace("ménage", "  \(t.sûr ? "sûr" : "nom") \(t.àToi ? "" : "[système] ")\(t.cheminCourt), \(t.octets.map { Octets.lisible(Int(clamping: $0)) } ?? "?")")
        }
        for e in r.refusés { vigie.trace("ménage", String(localized: "  refusé à la lecture : \(e)", comment: "Trace de la rubrique Ménage")) }
    }

    /// Relit les programmes de l'app pendant que la liste est affichée : le bouton rouge reste
    /// éteint tant qu'un d'eux tourne.
    private func surveilleLesProcessus() async {
        guard phase == .liste else { return }
        while !Task.isCancelled {
            let chemins = apps
            let vus = await Task.detached(priority: .userInitiated) { Désinstallation.enCours(chemins) }.value
            if vus.mapValues({ $0.map(\.id) }) != tournent.mapValues({ $0.map(\.id) }) { withAnimation(.snappy) { tournent = vus } }
            try? await Task.sleep(for: Self.intervalleProcessus)
        }
    }

    // MARK: Liste

    private var liste: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if !tournent.isEmpty { bandeauEnCours }
                ForEach(rapports, id: \.app) { r in
                    if seule { détail(r) } else {
                        VStack(alignment: .leading, spacing: 14) {
                            titreDUneApp(r)
                            if !repliées.contains(r.app) { détail(r) }
                        }
                        .padding(14)
                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Thème.liseré, lineWidth: 1))
                    }
                }
            }
            .padding(20)
        }
        .disabled(phase == .jet)
    }

    @ViewBuilder private func détail(_ r: RapportDeTraces) -> some View {
        ForEach(TraceDApp.Lieu.allCases, id: \.self) { lieu in
            let traces = r.traces.filter { $0.lieu == lieu }
            if !traces.isEmpty { section(lieu, traces) }
        }
        notes(r)
    }

    /// Une app parmi plusieurs : ce qu'elle rend, et tout son détail dessous, qui se replie.
    private func titreDUneApp(_ r: RapportDeTraces) -> some View {
        let prises = r.traces.filter { cochées.contains($0.id) }
        let repliée = repliées.contains(r.app)
        return Button { withAnimation(.snappy) { if repliée { repliées.remove(r.app) } else { repliées.insert(r.app) } } } label: {
            HStack(spacing: 10) {
                Image(nsImage: NSWorkspace.shared.icon(forFile: r.app)).resizable().interpolation(.high).frame(width: 30, height: 30)
                VStack(alignment: .leading, spacing: 1) {
                    Text(r.nom).font(.system(size: 14, weight: .semibold)).foregroundStyle(Thème.texte).lineLimit(1)
                    Text(String(localized: "\(prises.count) cochés sur \(r.traces.count)", comment: "Fenêtre de nettoyage, compte d'une catégorie"))
                        .font(.system(size: 12)).foregroundStyle(Thème.texteTertiaire)
                }
                Spacer(minLength: 8)
                Text(Octets.lisible(Int(clamping: prises.compactMap(\.octets).reduce(0, +))))
                    .font(.system(size: 13, weight: .medium).monospacedDigit()).foregroundStyle(Thème.texteSecondaire)
                Image(systemName: "chevron.down").font(.system(size: 11, weight: .semibold))
                    .rotationEffect(.degrees(repliée ? -90 : 0)).foregroundStyle(Thème.texteTertiaire)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    private var bandeauEnCours: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "exclamationmark.circle.fill").foregroundStyle(.orange).font(.title3)
            VStack(alignment: .leading, spacing: 4) {
                let programmes = tournent.values.flatMap { $0 }
                Text(seule ? String(localized: "\(nom(apps[0])) tourne encore, \(programmes.count) programmes.", comment: "Bandeau de la feuille de désinstallation")
                           : String(localized: "Encore ouvertes : \(apps.filter { tournent[$0] != nil }.map { nom($0) }.joined(separator: ", ")).", comment: "Bandeau de la feuille de désinstallation ; des noms d'apps"))
                    .font(.callout.weight(.medium))
                Text(Array(Set(programmes.map(\.nom))).sorted().joined(separator: ", "))
                    .font(.caption).foregroundStyle(.secondary)
                Text("Quitte la d'abord : un programme jeté pendant qu'il tourne vit jusqu'à sa fin, et certains se relancent.")
                    .font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            Button(seule ? String(localized: "Quitter \(nom(apps[0]))", comment: "Bouton de la feuille de désinstallation")
                         : String(localized: "Les quitter", comment: "Bouton de la feuille de désinstallation, plusieurs apps")) { quitte() }
                .buttonStyle(.neutrePetit)
        }
        .padding(14)
        .background(Thème.orange.opacity(0.10), in: .rect(cornerRadius: 12, style: .continuous))
    }

    /// Demande à l'app de se fermer, comme Cmd+Q : jamais tuée. Ses aides se ferment avec elle.
    private func quitte() {
        for a in NSWorkspace.shared.runningApplications {
            guard let p = a.bundleURL?.path, apps.contains(where: { p == $0 || p.hasPrefix($0 + "/") }) else { continue }
            a.terminate()
        }
        vigie.trace("ménage", String(localized: "désinstallation, fermeture demandée à \(apps.filter { tournent[$0] != nil }.map { nom($0) }.joined(separator: ", "))", comment: "Trace de la rubrique Ménage"))
    }

    private func titre(_ lieu: TraceDApp.Lieu) -> String {
        switch lieu {
        case .application: String(localized: "L'application", comment: "Section de la feuille de désinstallation")
        case .bibliothèque: String(localized: "Ses données dans ta bibliothèque", comment: "Section de la feuille de désinstallation")
        case .personnel: String(localized: "Dans ton dossier personnel", comment: "Section de la feuille de désinstallation")
        case .système: String(localized: "Au niveau du système", comment: "Section de la feuille de désinstallation")
        }
    }

    private func note(_ lieu: TraceDApp.Lieu) -> String? {
        switch lieu {
        case .personnel: String(localized: "Trouvés par leur nom. Ce que tu as créé avec l'app peut s'y trouver : regarde avant de les jeter.", comment: "Note d'une section de la feuille de désinstallation")
        case .système: String(localized: "Ce qui appartient au système part par le Finder.", comment: "Note d'une section de la feuille de désinstallation")
        default: nil
        }
    }

    private func section(_ lieu: TraceDApp.Lieu, _ traces: [TraceDApp]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            // LA SECTION DE LA MAQUETTE VIGYL 3 : capitales espacées, le total à droite.
            HStack(alignment: .firstTextBaseline) {
                ÉtiquetteDeSection(titre: titre(lieu))
                Spacer()
                Text(Octets.lisible(Int(clamping: traces.compactMap(\.octets).reduce(0, +))))
                    .font(.system(size: 12).monospacedDigit()).foregroundStyle(Thème.texteSecondaire)
            }
            if let n = note(lieu) {
                Text(n).font(.caption).foregroundStyle(lieu == .personnel ? Thème.orange : Thème.texteSecondaire)
                    .fixedSize(horizontal: false, vertical: true)
            }
            VStack(spacing: 0) {
                ForEach(Array(traces.enumerated()), id: \.element.id) { i, t in
                    if i > 0 { Rectangle().fill(Thème.liseré).frame(height: 1).padding(.leading, 40) }
                    ligne(t)
                }
            }
            .surfaceDeChamp(rayon: 12)
        }
    }

    private func ligne(_ t: TraceDApp) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Toggle(isOn: Binding(get: { cochées.contains(t.id) },
                                 set: { if $0 { cochées.insert(t.id) } else { cochées.remove(t.id) } })) { EmptyView() }
                .toggleStyle(.checkbox)
                .labelsHidden()
                .padding(.top, 1)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(t.nom).font(.callout.weight(.medium)).lineLimit(1).truncationMode(.middle)
                    Text(t.genre)
                        .font(.caption2.weight(.medium))
                        .padding(.horizontal, 6).padding(.vertical, 1)
                        .background(.quaternary.opacity(0.7), in: .capsule)
                        .foregroundStyle(.secondary)
                }
                Text(t.raison).font(.caption).foregroundStyle(t.sûr ? Color.secondary : Color.orange)
                if t.sensible {
                    Label("Peut garder un portefeuille ou des mots de passe : à toi de le cocher.", systemImage: "key").font(.caption).foregroundStyle(Thème.orange)
                } else if !t.àToi {
                    Label("Le Finder te demandera ton mot de passe ou Touch ID.", systemImage: "touchid").font(.caption).foregroundStyle(.secondary)
                }
                Text(t.cheminCourt).font(.caption.monospaced()).foregroundStyle(.tertiary)
                    .lineLimit(1).truncationMode(.middle)
                    .textSelection(.enabled)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .explicable(.emplacementDisque(chemin: t.id))
            VStack(alignment: .trailing, spacing: 2) {
                Text(t.octets.map { Octets.lisible(Int(clamping: $0)) } ?? "…")
                    .font(.callout.monospacedDigit().weight(.semibold))
                    .foregroundStyle(t.octets == nil ? .tertiary : .primary)
                if t.octets == nil {
                    Text("protégé par macOS").font(.caption2).foregroundStyle(.tertiary)
                } else if t.fichiers > 1 {
                    Text(String(localized: "\(Nombre.lisible(t.fichiers)) fichiers", comment: "Nombre de fichiers d'une trace")).font(.caption2).foregroundStyle(.tertiary)
                }
            }
            Button { RévèleDansFinder.révèle(t.id) } label: { Image(systemName: "magnifyingglass") }
                .buttonStyle(.borderless)
                .help("Afficher dans le Finder")
                .accessibilityLabel(Text("Afficher dans le Finder"))
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
    }

    @ViewBuilder
    private func notes(_ r: RapportDeTraces) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if let jeton = r.cask {
                let commande = "brew uninstall --cask --zap \(jeton)"
                VStack(alignment: .leading, spacing: 6) {
                    Label("Installée par Homebrew", systemImage: "shippingbox").font(.callout.weight(.medium))
                    Text("Homebrew garde sa trace de l'installation. Sa commande retire l'app, ses restes connus, et cette trace ; Vigyl ne la lance pas.")
                        .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    HStack {
                        Text(commande).font(.caption.monospaced()).textSelection(.enabled)
                            .padding(.horizontal, 8).padding(.vertical, 4)
                            .background(.quaternary.opacity(0.6), in: .rect(cornerRadius: 6))
                        BoutonCopier(texte: { commande }, raccourci: nil).controlSize(.small)
                    }
                }
            }
            if !r.extensionsSystème.isEmpty {
                Label {
                    Text(String(localized: "Elle embarque une extension système (\(r.extensionsSystème.joined(separator: ", "))). Retire la depuis l'app, ou dans Réglages Système, Général, Éléments de connexion et extensions, AVANT de la jeter : jeter les fichiers ne la désactive pas de façon sûre.", comment: "Note de la feuille de désinstallation"))
                } icon: { Image(systemName: "puzzlepiece.extension").foregroundStyle(.orange) }
                .font(.caption).fixedSize(horizontal: false, vertical: true)
            }
            if !r.reçus.isEmpty {
                Label {
                    Text(String(localized: "Installée par un paquet .pkg (\(r.reçus.joined(separator: ", "))). Le paquet a pu poser d'autres fichiers au système ; si l'éditeur fournit un désinstalleur, il les connaît mieux que personne.", comment: "Note de la feuille de désinstallation"))
                } icon: { Image(systemName: "shippingbox").foregroundStyle(.secondary) }
                .font(.caption).fixedSize(horizontal: false, vertical: true)
            }
            if !r.refusés.isEmpty {
                Label {
                    Text(String(localized: "macOS a refusé à Vigyl la lecture de \(r.refusés.joined(separator: ", ")). Ce qui s'y trouve n'est pas listé.", comment: "Note de la feuille de désinstallation"))
                } icon: { Image(systemName: "lock").foregroundStyle(.secondary) }
                .font(.caption).fixedSize(horizontal: false, vertical: true)
            }
            Text(String(localized: "Cherché en \(VueMénage.secondes(r.durée)), par identifiant, équipe de signature, agents de lancement et nom exact. Rien n'est cherché par morceau de nom.", comment: "Note de la feuille de désinstallation"))
                .font(.caption).foregroundStyle(.tertiary).fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: Fin

    private var fin: some View {
        let jetées = résultats.filter { $0.value == .jeté }
        let toutes = uniques(rapports.flatMap(\.traces)).filter { résultats[$0.id] != nil }
        let octets = toutes.filter { jetées[$0.id] != nil }.compactMap(\.octets).reduce(0, +)
        // Le refus se règle à un seul endroit : l'accès au Finder s'il a été refusé, sinon la gestion des apps.
        let appRefusée = toutes.contains { $0.lieu == .application && résultats[$0.id] != .jeté }
        let services = toutes.contains { $0.lieu == .système && $0.id.contains("/Launch") && résultats[$0.id] == .jeté }
        return ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 10) {
                    Image(systemName: jetées.count == résultats.count ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                        .font(.title2).foregroundStyle(jetées.count == résultats.count ? .green : .orange)
                    Text(String(localized: "\(jetées.count) sur \(résultats.count) à la corbeille, \(Octets.lisible(Int(clamping: octets))).", comment: "Résultat de la feuille de désinstallation"))
                        .font(.title3.weight(.semibold))
                }
                Text("La place revient quand tu vides la corbeille. D'ici là, « Remettre » dans le Finder remet chaque élément à sa place.")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                if services {
                    Label("Un service du système est parti avec elle. Il peut tourner jusqu'au prochain redémarrage de ton Mac.", systemImage: "arrow.clockwise.circle")
                        .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                if réponseDuFinder == .interdit {
                    Button("Ouvrir Automatisation") {
                        if let u = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation") { NSWorkspace.shared.open(u) }
                    }
                    .buttonStyle(.neutrePetit)
                } else if appRefusée, réponseDuFinder != .annulé {
                    Button("Ouvrir Gestion des apps") {
                        if let u = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AppBundles") { NSWorkspace.shared.open(u) }
                    }
                    .buttonStyle(.neutrePetit)
                }
                VStack(spacing: 0) {
                    ForEach(Array(toutes.enumerated()), id: \.element.id) { i, t in
                        if i > 0 { Divider().padding(.leading, 36) }
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: résultats[t.id] == .jeté ? "checkmark.circle.fill" : "xmark.circle.fill")
                                .foregroundStyle(résultats[t.id] == .jeté ? .green : .red)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(t.cheminCourt).font(.caption.monospaced()).lineLimit(1).truncationMode(.middle)
                                if case .refusé(let pourquoi) = résultats[t.id] {
                                    Text(pourquoi).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                                }
                            }
                            Spacer(minLength: 8)
                            if résultats[t.id] != .jeté {
                                Button { RévèleDansFinder.révèle(t.id) } label: { Image(systemName: "magnifyingglass") }
                                    .buttonStyle(.borderless).help("Afficher dans le Finder")
                            }
                        }
                        .padding(.horizontal, 12).padding(.vertical, 8)
                    }
                }
                .surfaceDeCarte()
            }
            .padding(20)
        }
    }

    // MARK: Pied

    /// Deux apps du même éditeur peuvent montrer le même dossier : il ne compte et ne part qu'une fois.
    private func uniques(_ l: [TraceDApp]) -> [TraceDApp] {
        var vus = Set<String>()
        return l.filter { vus.insert($0.id).inserted }
    }
    private var sélection: [TraceDApp] { uniques(rapports.flatMap(\.traces)).filter { cochées.contains($0.id) } }

    private var pied: some View {
        HStack(spacing: 10) {
            switch phase {
            case .recherche:
                Spacer()
                Button("Annuler") { ferme() }.keyboardShortcut(.cancelAction).buttonStyle(.neutre)
            case .liste, .jet:
                let octets = sélection.compactMap(\.octets).reduce(0, +)
                Text(String(localized: "\(sélection.count) cochés, \(Octets.lisible(Int(clamping: octets)))", comment: "Pied de la feuille de désinstallation"))
                    .font(.callout.monospacedDigit()).foregroundStyle(.secondary)
                Spacer()
                Button("Annuler") { ferme() }.keyboardShortcut(.cancelAction).buttonStyle(.neutre).disabled(phase == .jet)
                Button(role: .destructive) { Task { await jette() } } label: {
                    if phase == .jet { ProgressView().controlSize(.small).padding(.horizontal, 30) }
                    else { Text(String(localized: "Tout mettre à la corbeille", comment: "Bouton rouge de la feuille de désinstallation")) }
                }
                .buttonStyle(.pleinRouge)
                .disabled(sélection.isEmpty || !tournent.isEmpty || phase == .jet)
                .help(!tournent.isEmpty ? String(localized: "Quitte l'app d'abord", comment: "Aide du bouton rouge") : "")
            case .fin:
                Button("Ouvrir la corbeille") { NSWorkspace.shared.open(URL(fileURLWithPath: NSHomeDirectory() + "/.Trash")) }
                    .buttonStyle(.neutre)
                Spacer()
                Button("Terminé") { ferme() }.keyboardShortcut(.defaultAction).buttonStyle(.plein)
            }
        }
    }

    private func jette() async {
        let choisies = sélection
        guard !choisies.isEmpty else { return }
        withAnimation(.snappy) { phase = .jet }
        vigie.trace("ménage", String(localized: "désinstallation de \(apps.map { nom($0) }.joined(separator: ", ")) : \(choisies.count) éléments vers la corbeille, à ton geste", comment: "Trace de la rubrique Ménage"))
        let ids = Set(choisies.map(\.id))
        let bilan = await Désinstallation.jette(rapports.map { r in (r.app, r.traces.filter { ids.contains($0.id) }) })
        let r = bilan.résultats
        résultats = r
        réponseDuFinder = bilan.finder
        if let f = bilan.finder { vigie.trace("ménage", String(localized: "  réponse du Finder : \("\(f)")", comment: "Trace de la rubrique Ménage")) }
        for t in choisies {
            switch r[t.id] {
            case .jeté: vigie.trace("ménage", String(localized: "  à la corbeille : \(t.cheminCourt)", comment: "Trace de la rubrique Ménage"))
            case .refusé(let pourquoi): vigie.trace("ménage", String(localized: "  refusé : \(t.cheminCourt), \(pourquoi)", comment: "Trace de la rubrique Ménage"))
            case nil: break
            }
        }
        Ménage.partagé.retire(Set(r.filter { $0.value == .jeté }.map(\.key)))
        withAnimation(.snappy) { phase = .fin }
    }
}
