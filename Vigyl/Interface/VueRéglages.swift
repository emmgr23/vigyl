//  VueRéglages.swift
//  Vigyl
//
//  Avant : sept sections de natures différentes dans un seul formulaire, et ses apps tout en bas, que personne n'atteignait.
//  Un réglage s'explique en face, avec ce qu'il coûte.

import AppKit
import SwiftUI

// MARK: - Le menu

/// UNE PAGE, UN SUJET. Modèles IA et Traces gardent leur rubrique : un lien venu d'ailleurs y mène comme avant.
enum PageDeRéglages: String, CaseIterable, Identifiable {
    case général, autorisations, notifications, modèles, àPropos, traces
    var id: String { rawValue }

    var titre: String {
        switch self {
        case .général: String(localized: "Général", comment: "Onglet de la page Réglages")
        case .autorisations: String(localized: "Autorisations", comment: "Page des Réglages")
        case .notifications: String(localized: "Notifications", comment: "Page des Réglages")
        case .modèles: Rubrique.connexions.titre
        case .àPropos: String(localized: "À propos", comment: "Page des Réglages")
        case .traces: Rubrique.log.titre
        }
    }
    var symbole: String {
        switch self {
        case .général: "gearshape"
        case .autorisations: "hand.raised"
        case .notifications: "bell"
        case .modèles: Rubrique.connexions.symbole
        case .àPropos: "info.circle"
        case .traces: Rubrique.log.symbole
        }
    }
    var rubrique: Rubrique {
        switch self {
        case .modèles: .connexions
        case .traces: .log
        default: .réglages
        }
    }
    /// Ce qui manque encore sur cette page, compté dans le menu.
    var demandes: [MiseEnRoute.Demande] {
        switch self {
        case .général: [.ouverture]
        case .autorisations: [.notifications, .disque, .réseau]
        default: []
        }
    }
    /// La page où se trouve un endroit montré par le guide.
    static func contenant(_ repère: String?) -> PageDeRéglages? {
        switch repère {
        case "reglages.ouverture", "reglages.langue", "reglages.maj", "reglages.crypto": .général
        case "reglages.autorisations", "reglages.lecture": .autorisations
        case "reglages.notifications", "reglages.essai": .notifications
        default: nil
        }
    }
}

struct PageDesRéglages: View {
    @Environment(Vigie.self) private var vigie
    @Binding var rubrique: Rubrique
    /// La dernière page ouverte, tant que Vigyl tourne.
    @State private var page = Self.dernière
    static var dernière = PageDeRéglages.général
    /// Faux avant la première lecture : le menu n'annonce pas un manque qui n'en est pas un.
    @State private var lue = false

    private var pages: [PageDeRéglages] {
        PageDeRéglages.allCases.filter { $0 != .traces || Développeur.partagé.visible }
    }
    private var choisie: PageDeRéglages {
        switch rubrique {
        case .connexions: .modèles
        case .log where Développeur.partagé.visible: .traces
        default: page
        }
    }

    var body: some View {
        GeometryReader { g in
            let large = g.size.width >= 1_000, ample = g.size.width >= 1_240
            HStack(spacing: 0) {
                menu(étroit: !large).frame(width: ample ? 236 : large ? 212 : 64)
                trait
                contenu.frame(maxWidth: .infinity, maxHeight: .infinity)
                trait
                ColonneDesApps(ample: ample).frame(width: ample ? 300 : 256)
            }
        }
        .onChange(of: page) { _, p in Self.dernière = p }
        .onChange(of: GuideDeVigyl.partagé.étape?.repère, initial: true) { _, r in if let p = PageDeRéglages.contenant(r) { page = p } }
        .task { await MiseEnRoute.partagé.relis(); lue = true }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in Task { await MiseEnRoute.partagé.relis() } }
    }

    private var trait: some View { Rectangle().fill(Thème.liseré).frame(width: 1).padding(.top, 8) }

    private func menu(étroit: Bool) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 2) {
                ForEach(pages) { p in ligne(p, étroit: étroit) }
            }
            .padding(.leading, étroit ? 12 : 20).padding(.trailing, 12).padding(.top, 14).padding(.bottom, 20)
        }
        .scrollIndicators(.never)
    }

    private func ligne(_ p: PageDeRéglages, étroit: Bool) -> some View {
        let ouverte = p == choisie
        let manque = lue || MiseEnRoute.partagé.essai != nil ? p.demandes.filter { !MiseEnRoute.partagé.faite($0, vigie) }.count : 0
        return Button {
            if p.rubrique == .réglages { page = p }
            rubrique = p.rubrique
        } label: {
            HStack(spacing: 10) {
                Image(systemName: p.symbole).font(.system(size: 13.5, weight: .medium)).foregroundStyle(ouverte ? Thème.texte : Thème.texteSecondaire).frame(width: 20)
                    .overlay(alignment: .topTrailing) { if étroit, manque > 0 { Circle().fill(Thème.orange).frame(width: 6, height: 6).offset(x: 2, y: -2) } }
                if !étroit {
                    Text(p.titre).font(.system(size: 13.5, weight: .medium)).foregroundStyle(Thème.texte.opacity(ouverte ? 1 : 0.88)).lineLimit(1)
                    Spacer(minLength: 4)
                }
                if manque > 0, !étroit {
                    Text(verbatim: "\(manque)").font(.system(size: 11.5, weight: .semibold).monospacedDigit()).foregroundStyle(Thème.orange)
                        .padding(.horizontal, 6).padding(.vertical, 1.5).background(Thème.orange.opacity(0.16), in: .capsule)
                }
            }
            .padding(.horizontal, 10).frame(height: 34)
        }
        .buttonStyle(LigneDuSommaire(ouverte: ouverte))
        .help(étroit ? Text(verbatim: p.titre) : Text(verbatim: ""))
        .accessibilityLabel(Text(verbatim: p.titre)).accessibilityValue(manque > 0 ? Text("\(manque) à regarder") : Text(verbatim: ""))
        .accessibilityAddTraits(ouverte ? .isSelected : [])
        // Le nom que cherche le guide quand il dit « ouvre cette page ».
        .repère(ouverte ? "onglets" : "reglages.menu")
    }

    @ViewBuilder private var contenu: some View {
        switch choisie {
        case .général: RéglagesGénéraux()
        case .autorisations: RéglagesDesAutorisations()
        case .notifications: RéglagesDesNotifications()
        case .modèles: VueConnexions()
        case .àPropos: RéglagesÀPropos()
        case .traces: VueLog()
        }
    }
}

// MARK: - Les pièces communes

/// Le corps d'une page : son nom, ce qu'on y règle, puis ses blocs. 720 points au plus, la longueur d'une ligne qui se lit.
struct CorpsDeRéglages<Contenu: View>: View {
    @Environment(Vigie.self) private var vigie
    let titre: String, phrase: String
    @ViewBuilder let contenu: () -> Contenu

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(titre).font(.system(size: 28, weight: .semibold)).foregroundStyle(Thème.texte)
                    Text(phrase).font(.system(size: 14)).foregroundStyle(Thème.texteSecondaire).fixedSize(horizontal: false, vertical: true)
                }
                if let e = vigie.réglagesIllisibles {
                    Label("Le fichier de réglages est illisible. Les défauts sont en mémoire et le fichier n'a pas été touché : \(e)", systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(Thème.rouge).font(.system(size: 13)).fixedSize(horizontal: false, vertical: true)
                }
                contenu()
            }
            .frame(maxWidth: 720, alignment: .leading)
            .padding(.horizontal, 28).padding(.top, 20).padding(.bottom, 40)
            .frame(maxWidth: .infinity)
        }
    }
}

/// Un sujet : son nom, une carte, et une note dessous quand il en faut une.
struct BlocDeRéglages<Contenu: View>: View {
    let titre: String
    var note: String? = nil
    @ViewBuilder let contenu: () -> Contenu

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(titre).font(.system(size: 14, weight: .semibold)).foregroundStyle(Thème.texteSecondaire).padding(.leading, 2)
                .accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) { contenu() }.frame(maxWidth: .infinity, alignment: .leading).surfaceDeCarte()
            if let note {
                Text(note).font(.system(size: 12)).foregroundStyle(Thème.texteTertiaire).fixedSize(horizontal: false, vertical: true).padding(.horizontal, 2)
            }
        }
    }
}

/// Une ligne : ce que c'est à gauche, la commande à droite. Le même dessin que la mise en route.
struct LigneDeRéglage<Commande: View>: View {
    var symbole: String? = nil
    var couleur = Thème.texteSecondaire
    let titre: String
    var détail: String? = nil
    @ViewBuilder let commande: () -> Commande

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            if let symbole { CarréTeinté(symbole: symbole, couleur: couleur, côté: 32) }
            VStack(alignment: .leading, spacing: 3) {
                Text(titre).font(.system(size: 14, weight: .semibold)).foregroundStyle(Thème.texte)
                if let détail { Text(détail).font(.system(size: 12.5)).foregroundStyle(Thème.texteSecondaire) }
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 12)
            commande()
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .accessibilityElement(children: .contain)
    }
}

// MARK: - Général

private struct RéglagesGénéraux: View {
    /// Le choix affiché. Il vit dans la vue et pas dans `Réglages` : ce n'est pas un réglage de Vigyl mais un réglage de macOS
    /// POUR Vigyl, écrit dans `AppleLanguages`. Le mettre dans le fichier des réglages en ferait deux sources (règle R3, D94).
    @State private var langue = Langue.choisie
    @Environment(Vigie.self) private var vigie
    @Environment(Widgets.self) private var widgets

    /// La langue choisie n'est pas encore celle de l'écran. Pour celle du système, seul un changement fait ici le dit.
    private var àRouvrir: Bool { langue.code.map { !Langue.serviePasLeBundle.hasPrefix($0) } ?? (langue != Self.auDépart) }
    private static let auDépart = Langue.choisie

    var body: some View {
        CorpsDeRéglages(titre: PageDeRéglages.général.titre, phrase: String(localized: "L'ouverture, la langue, les pages et les mises à jour.", comment: "Page des Réglages, sous le titre")) {
            BlocDeRéglages(titre: String(localized: "Ouverture", comment: "Section des Réglages")) {
                ListeDeMiseEnRoute(demandes: [.ouverture])
            }
            .repère("reglages.ouverture")
            // Lue avant le premier changement, sinon elle vaudrait déjà la nouvelle langue.
            .onAppear { _ = Self.auDépart }
            BlocDeRéglages(titre: String(localized: "Langue", comment: "Section des Réglages")) {
                LigneDeRéglage(symbole: "character.bubble", titre: String(localized: "Langue de Vigyl", comment: "Réglages")) {
                    Picker(selection: $langue) { ForEach(Langue.allCases) { Text($0.nom).tag($0) } } label: { Text("Langue de Vigyl") }
                        .pickerStyle(.menu).labelsHidden().fixedSize()
                        .onChange(of: langue) { _, l in Langue.choisis(l) }
                }
                if àRouvrir {
                    LiseréDeLigne(retrait: 60)
                    LigneDeRéglage(symbole: "arrow.clockwise", couleur: Thème.orange, titre: String(localized: "Rouvre Vigyl pour changer de langue", comment: "Réglages"),
                                   détail: String(localized: "Les textes sont lus à l'ouverture.", comment: "Réglages")) {
                        Button("Rouvrir Vigyl") {
                            // Le même geste qu'une mise à jour : ce Vigyl se ferme, puis macOS l'ouvre à nouveau.
                            if (try? MiseÀJour.rouvreAprèsLArrêt(Bundle.main.bundleURL)) != nil { NSApplication.shared.terminate(nil) }
                        }
                        .buttonStyle(.neutrePetit).fixedSize()
                    }
                }
            }
            .repère("reglages.langue")
            BlocDeRéglages(titre: String(localized: "Pages facultatives", comment: "Section des Réglages")) {
                // Le nom de l'app coupée : tant qu'il y en a une, l'interrupteur attend.
                let coupée = vigie.blocagesD106.values.sorted { $0.depuis < $1.depuis }.first?.nom
                LigneDeRéglage(symbole: Rubrique.crypto.symbole, titre: String(localized: "Garde crypto (expérimental)", comment: "Réglages"),
                               détail: coupée.map { String(localized: "Vigyl a coupé le réseau de \($0). Décide d'abord dans Garde crypto.", comment: "Réglages, Garde crypto") }
                                   ?? String(localized: "Éteins la si tu n'as pas de crypto. La page disparaît, et Vigyl ne surveille plus les portefeuilles ni les adresses que tu copies.", comment: "Réglages, Garde crypto")) {
                    Toggle(isOn: Binding(get: { vigie.réglages.gardeCrypto }, set: { allumée in
                        withAnimation(.snappy(duration: 0.28)) { vigie.règle(gardeCrypto: allumée) }
                        // Son widget ne dirait plus rien : il quitte la barre de menus avec elle.
                        if !vigie.réglages.gardeCrypto, widgets.placés.contains(.portefeuilles) { widgets.retire(.portefeuilles) }
                    })) { Text("Garde crypto (expérimental)") }
                        .toggleStyle(.switch).controlSize(.small).labelsHidden()
                        .disabled(vigie.réglages.gardeCrypto && coupée != nil)
                }
            }
            .repère("reglages.crypto")
            BlocDeRéglages(titre: String(localized: "Mises à jour", comment: "Section des Réglages"),
                           note: String(localized: "Vigyl demande à GitHub le numéro de la dernière version, et n'envoie rien d'autre. Rien ne s'installe sans ton clic.", comment: "Mise à jour, réglage")) {
                RéglageDesMisesÀJour()
            }
            .repère("reglages.maj")
        }
    }
}

// MARK: - Autorisations

private struct RéglagesDesAutorisations: View {
    @Environment(Vigie.self) private var vigie

    var body: some View {
        CorpsDeRéglages(titre: PageDeRéglages.autorisations.titre, phrase: String(localized: "Ce que macOS laisse voir à Vigyl. Tout est facultatif, et Vigyl ne demande jamais de mot de passe.", comment: "Page des Réglages, sous le titre")) {
            BlocDeRéglages(titre: String(localized: "Demandées à macOS", comment: "Section des Réglages")) {
                ListeDeMiseEnRoute(demandes: PageDeRéglages.autorisations.demandes)
            }
            .repère("reglages.autorisations")
            BlocDeRéglages(titre: String(localized: "Lecture détaillée des éléments d'ouverture", comment: "Section des Réglages"),
                           note: String(localized: "La boîte de cette lecture est celle de macOS, pour l'outil sfltool d'Apple. Elle n'a pas de « toujours autoriser » : c'est pourquoi la lecture n'est jamais périodique, et désactivée au départ.", comment: "Réglages, note")) {
                ForEach(ModeLectureDétaillée.allCases) { m in
                    if m != ModeLectureDétaillée.allCases.first { LiseréDeLigne(retrait: 46) }
                    choix(m)
                }
            }
            .repère("reglages.lecture")
            .explicable(.élémentInterface(clé: "réglage.lecturedétaillée"))
        }
    }

    /// Les trois choix avec leur explication, tous lisibles avant de choisir.
    private func choix(_ m: ModeLectureDétaillée) -> some View {
        let pris = vigie.réglages.lectureDétaillée == m
        return Button { vigie.règle(lectureDétaillée: m) } label: {
            HStack(alignment: .top, spacing: 14) {
                Image(systemName: pris ? "largecircle.fill.circle" : "circle").font(.system(size: 16)).foregroundStyle(pris ? Thème.bleu : Thème.texteTertiaire).frame(width: 18, height: 18)
                VStack(alignment: .leading, spacing: 3) {
                    Text(m.titre).font(.system(size: 14, weight: .semibold)).foregroundStyle(Thème.texte)
                    Text(m.explication).font(.system(size: 12.5)).foregroundStyle(Thème.texteSecondaire).multilineTextAlignment(.leading)
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14).padding(.vertical, 12).contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(pris ? .isSelected : [])
    }
}

// MARK: - Notifications

private struct RéglagesDesNotifications: View {
    @Environment(Vigie.self) private var vigie

    /// Douze lignes à la file ne se lisaient pas : trois familles, le danger d'abord. Un genre ajouté un jour tombe dans la dernière.
    static let danger: [GenreNotification] = [.pressePapiers, .baseAntivirus, .règleDApple, .crypto, .intrusion]
    static let changements: [GenreNotification] = [.arrivée, .persistance, .surfaceDExécution, .premièreParole, .identitéPartagée]
    static let reste = GenreNotification.allCases.filter { !danger.contains($0) && !changements.contains($0) }

    var body: some View {
        CorpsDeRéglages(titre: PageDeRéglages.notifications.titre, phrase: String(localized: "Éteindre une notification ne perd rien : le fait reste dans sa page et dans le journal.", comment: "Page des Réglages, sous le titre")) {
            BlocDeRéglages(titre: String(localized: "Danger", comment: "Section des Réglages, notifications")) { lignes(Self.danger.filter { $0 != .crypto || vigie.réglages.gardeCrypto }) }
            BlocDeRéglages(titre: String(localized: "Ce qui change sur ton Mac", comment: "Section des Réglages, notifications")) { lignes(Self.changements) }
            BlocDeRéglages(titre: String(localized: "Le reste", comment: "Section des Réglages, notifications")) { lignes(Self.reste) }
            // L'ESSAI : voir l'alerte telle qu'elle arrivera, sans attendre un vrai danger.
            BlocDeRéglages(titre: String(localized: "Essai", comment: "Section des Réglages, notifications")) {
                LigneDeRéglage(symbole: "eye.fill", couleur: Thème.rouge, titre: String(localized: "Essayer l'alerte", comment: "Réglages"),
                               détail: String(localized: "L'œil de la barre de menus clignote en rouge jusqu'à ce que tu cliques « C'est OK » dans son panneau. L'alarme sonne si la ligne du portefeuille est avec son. Rien ne s'ajoute à la page Alertes.", comment: "Réglages")) {
                    if vigie.alerteDEssai {
                        Button("Arrêter l'essai") { if let e = vigie.alertesGraves.first(where: { $0.id == "essai" }) { vigie.acquitte(e) } }.buttonStyle(.neutrePetit).fixedSize()
                    } else {
                        Button("Essayer") { vigie.essaieLAlerte() }.buttonStyle(.neutrePetit).fixedSize()
                    }
                }
            }
            .repère("reglages.essai")
        }
    }

    private func lignes(_ l: [GenreNotification]) -> some View {
        ForEach(l) { g in
            if g != l.first { LiseréDeLigne(retrait: 60) }
            LigneNotification(genre: g, niveau: vigie.réglages.niveau(de: g), tues: vigie.notificationsTues[g.rawValue] ?? 0) { vigie.règle(notification: g, niveau: $0) }
                .repère(g == Self.danger.first ? "reglages.notifications" : nil)
            // Le sous réglage tient sous SA ligne, en retrait : il ne concerne qu'elle. Affiché même quand la première parole est
            // éteinte, parce qu'un réglage qui disparaît est un réglage qu'on cherche.
            if g == .premièreParole {
                LigneDeRéglage(titre: String(localized: "Inclure les binaires d'Apple", comment: "Réglages"),
                               détail: String(localized: "Les services de macOS parlent souvent pour la première fois après une mise à jour ou l'ouverture d'une app d'Apple. Éteint, ils restent au journal et gardent leur pastille, ils ne t'interrompent plus.", comment: "Réglages")) {
                    Toggle(isOn: Binding(get: { vigie.réglages.premièreParoleInclutApple }, set: { vigie.règle(premièreParoleInclutApple: $0) })) { Text("Inclure les binaires d'Apple") }
                        .toggleStyle(.switch).controlSize(.small).labelsHidden()
                }
                .padding(.leading, 46).padding(.top, -6)
                .explicable(.élémentInterface(clé: "réglage.paroleapple"))
            }
        }
    }
}

/// UNE LIGNE, UN GENRE, TROIS ÉTATS. Un seul contrôle et pas deux interrupteurs : « afficher » et « sonner » ne sont pas deux
/// questions indépendantes, une notification qui sonne sans s'afficher n'existe pas. Le mot est écrit : trois cloches presque
/// pareilles obligeaient à deviner.
private struct LigneNotification: View {
    let genre: GenreNotification
    let niveau: NiveauNotification
    /// Combien celle ci a été tue depuis le lancement. Affiché seulement au dessus de zéro : un « 0 tue » serait du bruit (D60).
    let tues: Int
    let choisis: (NiveauNotification) -> Void

    var body: some View {
        LigneDeRéglage(symbole: genre.capteur.symbole, titre: genre.titre,
                       détail: genre.explication + (tues > 0 ? "\n" + String(localized: "\(tues) tues depuis le lancement, toutes au journal", comment: "Réglages, notifications") : "")) {
            Picker(selection: Binding(get: { niveau }, set: choisis)) {
                ForEach(NiveauNotification.allCases) { n in Label(n.titre, systemImage: n.symbole).tag(n) }
            } label: { Text(genre.titre) }
            .pickerStyle(.menu).labelsHidden()
            // 130 points : « Silencieuse » avec sa cloche. La même largeur partout, pour que les menus s'alignent.
            .frame(width: 130)
        }
        .explicable(.élémentInterface(clé: "réglage.notifications"))
    }
}

// MARK: - À propos

private struct RéglagesÀPropos: View {
    @State private var licencesOuvertes = false

    var body: some View {
        CorpsDeRéglages(titre: PageDeRéglages.àPropos.titre, phrase: String(localized: "La version, et ce que Vigyl embarque.", comment: "Page des Réglages, sous le titre")) {
            BlocDeRéglages(titre: "Vigyl") { FicheDeVigyl().padding(.horizontal, 14).padding(.vertical, 8) }
            // LES LICENCES DES TIERS. Bilan de vente du 31 octobre 2026 : « aucun écran de licences (YARA-X, BSD 3, attribution
            // requise) ». Ressources/Licences-tierces.txt (480 Ko, Outils/licences-tierces.py) donne le texte de YARA-X et des 259
            // crates Rust compilées avec lui.
            BlocDeRéglages(titre: String(localized: "Licences", comment: "Section des Réglages")) {
                LigneDeRéglage(symbole: "doc.text", titre: String(localized: "Licences des logiciels tiers", comment: "Réglages"),
                               détail: String(localized: "Vigyl embarque YARA-X, le moteur de règles de VirusTotal (licence BSD 3 clauses), et les bibliothèques Rust avec lesquelles il est construit. Leurs textes de licence sont ici.", comment: "Réglages")) {
                    Button("Afficher") { licencesOuvertes = true }.buttonStyle(.neutrePetit).fixedSize()
                }
            }
        }
        .sheet(isPresented: $licencesOuvertes) { FeuilleLicences() }
    }
}

/// LA FEUILLE DES LICENCES. Un NSTextView et pas un `Text` : 480 Ko et 8 721 lignes. NSTextView
/// met en page à la demande (mise en page non contiguë), là où un `Text` mesurerait tout le
/// fichier sur l'acteur principal à l'ouverture.
private struct FeuilleLicences: View {
    @Environment(\.dismiss) private var ferme
    private static let fichier = Bundle.main.url(forResource: "Licences-tierces", withExtension: "txt")

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Licences des logiciels tiers").font(.headline)
                Spacer()
                if let f = Self.fichier {
                    Button("Ouvrir dans TextEdit") { NSWorkspace.shared.open(f) }
                }
                Button("Fermer") { ferme() }.keyboardShortcut(.cancelAction)
            }
            .padding(14)
            Divider()
            if let f = Self.fichier, let texte = try? String(contentsOf: f, encoding: .utf8) {
                TexteLong(texte: texte)
            } else {
                Text("Le fichier des licences manque dans cette copie de Vigyl.")
                    .foregroundStyle(.secondary).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(minWidth: 720, idealWidth: 820, minHeight: 520, idealHeight: 640)
    }
}

/// Un texte long, en lecture seule, sélectionnable, à chasse fixe.
private struct TexteLong: NSViewRepresentable {
    let texte: String

    func makeNSView(context: Context) -> NSScrollView {
        let défilement = NSTextView.scrollableTextView()
        guard let vue = défilement.documentView as? NSTextView else { return défilement }
        vue.isEditable = false
        vue.isSelectable = true
        vue.layoutManager?.allowsNonContiguousLayout = true
        vue.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
        vue.textContainerInset = NSSize(width: 12, height: 12)
        vue.string = texte
        return défilement
    }

    func updateNSView(_ nsView: NSScrollView, context: Context) {}
}
