//  VueBasesAntivirus.swift
//  Vigyl
//
//  Rien ne part sans la clé que la personne a collée, et rien d'autre qu'une empreinte ne part.
//  Le bouton « Tester » est le banc de chaque service : la réponse brute va au log.

import AppKit
import SwiftUI

struct VueBasesAntivirus: View {
    @Environment(Vigie.self) private var vigie
    /// Par où on entre : Fichiers entrés montre tout ce qui est arrivé, Règles d'Apple déplie sa section.
    var porte: Rubrique = .bases
    @State private var montre: FichierEntré.Provenance = .programmes
    /// La liste affichée, réunie hors de l'écran : 41 ms pour 8 600 lignes, trop pour chaque dessin.
    @State private var réunis: [FichierEntré] = []
    private struct Clé: Equatable {
        let montre: FichierEntré.Provenance, vérifications: Int, vérification: UUID?, arrivées: Int, arrivée: Date?, analyses: Int, analyse: Date?
    }
    private var clé: Clé {
        Clé(montre: montre, vérifications: vigie.vérificationsFaites.count, vérification: vigie.vérificationsFaites.first?.id, arrivées: vigie.arrivées.count,
            arrivée: vigie.arrivées.first?.dateFichier, analyses: vigie.analyses.count, analyse: vigie.analyses.first?.date)
    }
    @State private var règlesOuvertes = false
    /// Vrai pendant qu'un fichier glissé survole la zone de dépôt.
    @State private var survolDeDépôt = false
    @State private var saisies: [ServiceAntivirus: String] = [:]
    @State private var présentes: Set<ServiceAntivirus> = []
    @State private var résultats: [ServiceAntivirus: RéponseService] = [:]
    @State private var enTest: Set<ServiceAntivirus> = []
    @State private var étapesOuvertes: Set<ServiceAntivirus> = []
    @State private var erreurs: [ServiceAntivirus: String] = [:]
    @State private var largeur: CGFloat = 900
    /// Le dernier test de chaque service, relu du disque à l'ouverture (DernierTest).
    @State private var derniers: [ServiceAntivirus: DernierTest] = [:]
    /// L'étape en cours de l'installation ou du retrait de ClamAV, nil au repos.
    @State private var phaseClamAV: String?
    @State private var débutClamAV: Date?
    @State private var erreurClamAV: String?
    @State private var confirmeRetraitClamAV = false
    /// Change à chaque fin d'installation ou de retrait, pour que la carte relise le disque.
    @State private var révisionClamAV = 0
    /// Le fichier choisi par « Vérifier un fichier », tant que sa vérification tourne.
    @State private var enVérification: String?
    /// Les lignes de l'historique ouvertes sur leur détail.
    @State private var ouvertes: Set<String> = []
    @State private var toutLHistorique = false
    @State private var servicesOuverts = true
    @State private var servicesOuvertsChoisi: Bool?
    /// 50 lignes affichées d'abord : l'historique en garde 500, et une liste de 500 cartes ouvrables
    /// coûterait son dessin à chaque ouverture de la rubrique.
    private static let lignesAffichées = 50

    /// 2 colonnes au delà de 900 points : une carte garde alors 420 points, assez pour une étape
    /// et son bouton « Ouvrir » sur une ligne.
    private var colonnes: Int { largeur >= 900 ? 2 : 1 }

    var body: some View {
        ScrollViewReader { lecteur in
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(Rubrique.bases.titre).font(.system(size: 30, weight: .semibold))
                        Text("Chaque programme ou archive que tu télécharges est vérifié tout seul. S'il est reconnu dangereux, une notification te prévient.")
                            .font(.system(size: 15)).foregroundStyle(Thème.texteSecondaire).fixedSize(horizontal: false, vertical: true)
                    }
                    zoneDeDépôt.repère("analyse.depot")
                    fichiers
                    VStack(alignment: .leading, spacing: 16) {
                        enTêteDesServices.repère("analyse.services")
                        // ClamAV retiré de Vigyl (D104) mais encore installé : on peut le désinstaller
                        // d'ici, Homebrew le retire avec sa base (environ 400 Mo).
                        if InterrogationAntivirus.cheminClamscan != nil || phaseClamAV != nil {
                            resteDeClamAV
                        }
                        if servicesOuverts {
                            entête
                            GrilleSansTrou(éléments: ServiceAntivirus.proposés, colonnes: colonnes,
                                           espacementHorizontal: 16, espacementVertical: 16) { s in
                                carte(s)
                            }
                        }
                    }
                    SectionDesRègles(ouverte: $règlesOuvertes).id("règles")
                }
                .padding(24)
                .frame(maxWidth: 1180, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
            .onChange(of: porte, initial: true) { _, p in
                switch p {
                case .arrivées: montre = .téléchargés
                case .analyse:
                    règlesOuvertes = true
                    // Une règle qui a réagi se lit sur la ligne du fichier, en haut ; sinon, on va aux règles.
                    guard vigie.analysesÀRegarder.isEmpty else { return }
                    Task {
                        do { try await Task.sleep(for: .milliseconds(80)) } catch { return }
                        withAnimation { lecteur.scrollTo("règles", anchor: .top) }
                    }
                default: break
                }
            }
            .onChange(of: vigie.vérificationÀMontrer, initial: true) { _, id in
                guard let demandée = id else { return }
                let id = demandée.uuidString
                ouvertes.insert(id)
                if !réunis.prefix(Self.lignesAffichées).contains(where: { $0.id == id }) { toutLHistorique = true }
                vigie.vérificationÀMontrer = nil
                Task {
                    // Une trame, le temps que la ligne ouverte existe avant qu'on y défile.
                    do { try await Task.sleep(for: .milliseconds(80)) } catch { return }
                    withAnimation { lecteur.scrollTo(id, anchor: .top) }
                }
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { largeur = $0 }
        .task(id: clé) { await réunis() }
        .onAppear {
            relisLesClés()
            relisLesTests()
            if servicesOuvertsChoisi == nil { servicesOuverts = branchés == 0 }
            testeCeQuiEstÀRetester()
        }
    }

    /// Les services, en une ligne de pastilles cliquable : on voit d'un coup ce qui est actif.
    private var enTêteDesServices: some View {
        Button {
            withAnimation(.snappy(duration: 0.2)) {
                servicesOuverts.toggle()
                servicesOuvertsChoisi = servicesOuverts
            }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(.secondary)
                    .rotationEffect(.degrees(servicesOuverts ? 90 : 0))
                Text("Antivirus branchés").font(.system(.title3, design: .rounded).weight(.semibold))
                Text("\(branchés) sur \(ServiceAntivirus.proposés.count)")
                    .font(.callout.weight(.medium)).foregroundStyle(.secondary)
                Spacer(minLength: 12)
                HStack(spacing: 6) {
                    ForEach(ServiceAntivirus.proposés) { s in
                        Image(systemName: s.symbole)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 22, height: 22)
                            .background(estVert(s) ? s.teinte : Color.secondary.opacity(0.35), in: .rect(cornerRadius: 6))
                            .help(s.nom)
                    }
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    // MARK: L'en tête

    private var branchés: Int {
        ServiceAntivirus.proposés.filter { s in
            s == .clamAV ? InterrogationAntivirus.cheminClamscan != nil : présentes.contains(s)
        }.count
    }

    private var entête: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("VirusTotal suffit : environ 70 antivirus d'un coup. MalwareBazaar ajoute un second avis, celui des chercheurs, sur les logiciels malveillants les plus récents. La même empreinte n'est pas redemandée pendant 24 heures.")
                .font(.callout).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(alignment: .top, spacing: 12) {
                promesse("number", "Seule l'empreinte part", "64 caractères qui identifient le fichier. Le fichier lui-même ne quitte jamais ton Mac.")
                promesse("key.horizontal", "Tes clés restent chez toi", "Rangées dans le trousseau de ton Mac, jamais dans un fichier ni dans le journal.")
                promesse("checkmark.seal", "Rien n'est promis « sain »", "« Aucun antivirus ne le reconnaît » dit ce qui est mesuré, pas que le fichier est sûr.")
            }
        }
    }

    private func promesse(_ symbole: String, _ titre: LocalizedStringKey, _ texte: LocalizedStringKey) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: symbole).font(.callout.weight(.semibold)).foregroundStyle(Color.accentColor).frame(width: 20)
            VStack(alignment: .leading, spacing: 2) {
                Text(titre).font(.callout.weight(.semibold))
                Text(texte).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .surfaceDeCarte()
    }

    // MARK: Les fichiers

    private func réunis() async {
        let (v, a, x, m) = (vigie.vérificationsFaites, vigie.arrivées, vigie.analyses, montre)
        let l = await Task.detached(priority: .userInitiated) { FichierEntré.réunis(vérifications: v, arrivées: a, analyses: x).filter { $0.est(m) } }.value
        if !Task.isCancelled { réunis = l }
    }

    private var fichiers: some View {
        let l = réunis
        let attente = Set(vigie.nouvellesArrivées.map(\.chemin))
        // Ce qui est dangereux ou attend une réponse, en haut, quel que soit son âge.
        let signalés = Dictionary(vigie.analysesÀRegarder.flatMap { a in [(a.chemin, a.chemin), (a.nom, a.chemin)] }, uniquingKeysWith: { a, _ in a })
        let devant = l.filter { signalé($0, signalés) != nil || (attente.contains($0.chemin) && $0.arrivée != nil) }
        let devantIds = Set(devant.map(\.id))
        let reste = l.filter { !devantIds.contains($0.id) }
        let visibles = toutLHistorique ? reste : Array(reste.prefix(Self.lignesAffichées))
        return VStack(alignment: .leading, spacing: 12) {
            if !devant.isEmpty {
                ÉtiquetteDeSection(titre: String(localized: "À confirmer", comment: "Section d'une page"), précision: String(localized: "est-ce toi qui les as téléchargés ?", comment: "Analyse virus, section À confirmer"))
                carteDe(devant, attente: attente, signalés: signalés).repère("analyse.liste")
            }
            HStack(spacing: 12) {
                Picker("", selection: $montre) {
                    Text("Programmes et archives").tag(FichierEntré.Provenance.programmes)
                    Text("Tous les téléchargements").tag(FichierEntré.Provenance.téléchargés)
                    Text("Créés sur ce Mac").tag(FichierEntré.Provenance.créésIci)
                }
                .pickerStyle(.segmented).labelsHidden().fixedSize()
                .help("« Tous les téléchargements » : aussi les images, les documents et les vidéos. « Créés sur ce Mac » : les programmes et les scripts qui n'arrivent pas du réseau. Dans Téléchargements, Bureau et Documents.")
                Text("\(l.count) fichiers").font(.system(size: 13).monospacedDigit()).foregroundStyle(Thème.texteTertiaire)
                Spacer(minLength: 0)
            }
            .padding(.top, devant.isEmpty ? 0 : 10)
            if l.isEmpty && enVérification == nil {
                Text("Aucun fichier vérifié pour l'instant.")
                    .font(.callout).foregroundStyle(.tertiary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 18)
                    .surfaceDeCarte()
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    if let enCours = enVérification {
                        HStack(spacing: 10) {
                            ProgressView().controlSize(.small)
                            Text(enCours).font(.callout.weight(.medium))
                            Spacer()
                        }
                        .padding(14)
                        LiseréDeLigne(retrait: 14)
                    }
                    lignes(visibles, attente: attente, signalés: signalés)
                    if reste.count > visibles.count {
                        LiseréDeLigne(retrait: 0)
                        Button("Afficher les \(reste.count) fichiers") { toutLHistorique = true }
                            .buttonStyle(.borderless)
                            .frame(maxWidth: .infinity).padding(12)
                    }
                }
                .surfaceDeCarte().repère("analyse.liste")
            }
        }
    }

    private func carteDe(_ l: [FichierEntré], attente: Set<String>, signalés: [String: String]) -> some View {
        lignes(l, attente: attente, signalés: signalés).surfaceDeCarte()
    }

    /// L'alerte d'une règle d'Apple encore ouverte : par le chemin, ou par le nom pour une app, dont c'est
    /// l'exécutable intérieur qui a été lu.
    private func signalé(_ f: FichierEntré, _ s: [String: String]) -> String? {
        guard f.règles?.isEmpty == false else { return nil }
        return s[f.chemin] ?? s[f.nom]
    }

    private func lignes(_ l: [FichierEntré], attente: Set<String>, signalés: [String: String]) -> some View {
        LazyVStack(spacing: 0) {
            ForEach(Array(l.enumerated()), id: \.element.id) { i, f in
                if i > 0 { LiseréDeLigne(retrait: 14) }
                LigneDeFichierEntré(fichier: f, ouverte: ouvertes.contains(f.id), enAttente: attente.contains(f.chemin) && f.arrivée != nil, signalé: signalé(f, signalés), branché: branchés > 0,
                                 bascule: { withAnimation(.snappy(duration: 0.2)) { if ouvertes.remove(f.id) == nil { ouvertes.insert(f.id) } } },
                                 vérifie: { vérifie([URL(fileURLWithPath: f.chemin)]) })
                    .id(f.id)
            }
        }
    }

    private var zoneDeDépôt: some View {
        // Les règles d'Apple tournent sur ce Mac, sans clé : la zone sert même sans aucun service branché.
        let actif = branchés > 0 || vigie.règles != nil
        return HStack(spacing: 16) {
            Image(systemName: survolDeDépôt ? "arrow.down.doc.fill" : "arrow.down.doc")
                .font(.system(size: 26, weight: .regular))
                .foregroundStyle(survolDeDépôt ? Color.accentColor : Color.secondary)
                .frame(width: 34)
            VStack(alignment: .leading, spacing: 3) {
                Text(actif ? "Dépose un fichier ici pour le vérifier" : "Branche au moins un service pour vérifier un fichier")
                    .font(.callout.weight(.semibold))
                Text(branchés > 0 ? "Les règles d'Apple le lisent sur ton Mac, et seule son empreinte part vers les antivirus. Jamais le fichier."
                                  : "Les règles d'Apple le lisent sur ton Mac. Branche un service plus bas pour ajouter environ 70 antivirus.")
                    .font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            Button {
                choisisUnFichier()
            } label: {
                Label("Choisir un fichier", systemImage: "folder")
            }
            .buttonStyle(.neutre)
            .disabled(!actif)
        }
        .padding(18)
        .frame(maxWidth: .infinity)
        .background(survolDeDépôt ? Color.accentColor.opacity(0.08) : Color.clear, in: .rect(cornerRadius: 14))
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .strokeBorder(survolDeDépôt ? Color.accentColor : Color.primary.opacity(0.15),
                              style: StrokeStyle(lineWidth: survolDeDépôt ? 2 : 1, dash: [6, 4]))
        )
        .animation(.snappy(duration: 0.15), value: survolDeDépôt)
        .dropDestination(for: URL.self) { urls, _ in
            let fichiers = urls.filter(\.isFileURL)
            guard actif, !fichiers.isEmpty else { return false }
            vérifie(fichiers)
            return true
        } isTargeted: { survolDeDépôt = $0 }
    }

    /// Le bouton « Vérifier un fichier » : le même chemin qu'un téléchargement, sur un fichier choisi.
    private func choisisUnFichier() {
        let panneau = NSOpenPanel()
        panneau.canChooseFiles = true
        panneau.canChooseDirectories = false
        panneau.allowsMultipleSelection = true
        panneau.treatsFilePackagesAsDirectories = false
        panneau.message = String(localized: "Choisis le fichier à vérifier. Seule son empreinte part vers les services en ligne.", comment: "Bases antivirus")
        guard panneau.runModal() == .OK, !panneau.urls.isEmpty else { return }
        vérifie(panneau.urls)
    }

    /// Un fichier après l'autre : VirusTotal espace déjà ses demandes de 15 s, les lancer ensemble
    /// ne serait pas plus rapide.
    private func vérifie(_ urls: [URL]) {
        Task {
            for url in urls {
                enVérification = String(localized: "Vérification de \(url.lastPathComponent)…", comment: "Bases antivirus")
                vigie.trace("antivirus", String(localized: "vérification demandée par toi : \(url.lastPathComponent)", comment: "Texte de Vigyl : trace, constat ou notification"))
                await vigie.vérifieÀLaDemande(chemin: url.path, nom: url.lastPathComponent)
            }
            enVérification = nil
        }
    }

    // MARK: Une carte

    private func teinte(_ s: ServiceAntivirus) -> Color {
        switch s {
        case .virusTotal: .blue
        case .malwareBazaar: .orange
        case .metaDefender: .teal
        case .kaspersky: .green
        case .clamAV: .indigo
        }
    }

    private enum État { case àBrancher, enregistrée, enTest, actif, refusée, installé, absent, enCours }

    private func état(_ s: ServiceAntivirus) -> État {
        if s == .clamAV {
            _ = révisionClamAV
            if phaseClamAV != nil { return .enCours }
            return InterrogationAntivirus.cheminClamscan == nil ? .absent : .installé
        }
        guard présentes.contains(s) else { return .àBrancher }
        if enTest.contains(s) { return .enTest }
        // Le test de cette session d'abord, sinon le dernier gardé sur le disque.
        if let r = résultats[s] {
            switch r.verdict {
            case .cléRefusée: return .refusée
            case .erreur, .quotaAtteint: break
            default: return .actif
            }
        }
        if let d = derniers[s] { return d.refusée ? .refusée : (d.actif ? .actif : .enregistrée) }
        return .enregistrée
    }

    private func estVert(_ s: ServiceAntivirus) -> Bool {
        switch état(s) {
        case .actif, .installé: true
        default: false
        }
    }

    private func pastille(_ é: État) -> some View {
        let (texte, couleur): (String, Color) = switch é {
        case .àBrancher: (String(localized: "Clé à ajouter", comment: "État d'une base antivirus"), .secondary)
        case .enregistrée: (String(localized: "Clé enregistrée, pas encore testée", comment: "État d'une base antivirus"), .orange)
        case .enTest: (String(localized: "Test en cours", comment: "État d'une base antivirus"), .secondary)
        case .actif: (String(localized: "Actif", comment: "État d'une base antivirus"), .green)
        case .refusée: (String(localized: "Clé refusée", comment: "État d'une base antivirus"), .red)
        case .installé: (String(localized: "Installé", comment: "État d'une base antivirus"), .green)
        case .absent: (String(localized: "Pas installé", comment: "État d'une base antivirus"), .secondary)
        case .enCours: (String(localized: "En cours", comment: "État d'une base antivirus"), .blue)
        }
        let vert = é == .actif || é == .installé
        return HStack(spacing: 5) {
            if vert {
                Image(systemName: "checkmark.circle.fill").font(.caption2.weight(.bold))
            } else {
                Circle().fill(couleur).frame(width: 6, height: 6)
            }
            Text(texte)
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(couleur == .secondary ? Color.secondary : couleur)
        .padding(.horizontal, 9).padding(.vertical, 4)
        .background(couleur.opacity(0.12), in: .capsule)
    }

    private func carte(_ s: ServiceAntivirus) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 12) {
                Image(systemName: s.symbole)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 38, height: 38)
                    .background(LinearGradient(colors: [teinte(s), teinte(s).opacity(0.7)], startPoint: .topLeading, endPoint: .bottomTrailing),
                                in: .rect(cornerRadius: 10))
                VStack(alignment: .leading, spacing: 1) {
                    Text(s.nom).font(.headline)
                    Text(s.éditeur).font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                pastille(état(s))
            }
            Text(s.apport).font(.callout).fixedSize(horizontal: false, vertical: true)
            Label(s.conditions, systemImage: "info.circle")
                .font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            étapes(s)
            Divider()
            if s.besoinDeClé { champDeClé(s) } else { installationClamAV }
            test(s)
        }
        .padding(18)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .surfaceDeCarte()
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(estVert(s) ? Color.green.opacity(0.45) : Color.primary.opacity(0.06), lineWidth: 1))
    }

    private func étapes(_ s: ServiceAntivirus) -> some View {
        let ouvert = étapesOuvertes.contains(s)
        return VStack(alignment: .leading, spacing: 10) {
            Button {
                withAnimation(.snappy(duration: 0.2)) {
                    if ouvert { étapesOuvertes.remove(s) } else { étapesOuvertes.insert(s) }
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "chevron.right").font(.caption.weight(.bold))
                        .rotationEffect(.degrees(ouvert ? 90 : 0))
                    Text(s.besoinDeClé ? "Comment obtenir ma clé" : "Comment l'installer")
                        .font(.callout.weight(.medium))
                }
                .foregroundStyle(Color.accentColor)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            if ouvert {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(Array(s.étapes.enumerated()), id: \.offset) { i, é in
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Text("\(i + 1)")
                                .font(.caption.weight(.bold).monospacedDigit())
                                .foregroundStyle(.white)
                                .frame(width: 18, height: 18)
                                .background(teinte(s), in: .circle)
                            Text(é.texte).font(.callout).fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 6)
                            if let lien = é.lien {
                                Link(destination: lien) {
                                    Label("Ouvrir", systemImage: "arrow.up.right.square").font(.caption.weight(.semibold))
                                }
                            }
                        }
                    }
                }
                .padding(.leading, 2)
                .transition(.opacity)
            }
        }
    }

    private func champDeClé(_ s: ServiceAntivirus) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if présentes.contains(s) {
                HStack(spacing: 8) {
                    Image(systemName: "lock.fill").foregroundStyle(Color.green)
                    Text("Clé rangée dans le trousseau de ton Mac").font(.callout.weight(.medium)).foregroundStyle(Color.green)
                    Spacer()
                    Button("Retirer", role: .destructive) { retire(s) }
                        .buttonStyle(.borderless)
                }
            } else {
                HStack(spacing: 8) {
                    SecureField(String(localized: "Colle ta clé ici", comment: "Champ d'une base antivirus"),
                                text: Binding(get: { saisies[s] ?? "" }, set: { saisies[s] = $0 }))
                        .textFieldStyle(.roundedBorder)
                        .onSubmit { enregistre(s) }
                    Button("Enregistrer") { enregistre(s) }
                        .buttonStyle(.glassProminent)
                        .disabled((saisies[s] ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            if let e = erreurs[s] {
                Text(e).font(.caption).foregroundStyle(Color.orange).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func test(_ s: ServiceAntivirus) -> some View {
        let possible = s == .clamAV ? InterrogationAntivirus.cheminClamscan != nil : présentes.contains(s)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                Button {
                    Task { await teste(s) }
                } label: {
                    HStack(spacing: 6) {
                        if enTest.contains(s) { ProgressView().controlSize(.small) } else { Image(systemName: "checkmark.circle") }
                        Text(s == .clamAV ? "Vérifier l'installation" : "Tester avec le fichier d'essai")
                    }
                }
                .buttonStyle(.glass)
                .disabled(!possible || enTest.contains(s))
                if s != .clamAV {
                    Text("EICAR, un faux virus que tous les antivirus reconnaissent")
                        .font(.caption).foregroundStyle(.tertiary)
                }
            }
            if let r = résultats[s] {
                lignedeRésultat(r)
            } else if let d = derniers[s], présentes.contains(s) {
                Label {
                    Text("Testé \(d.date.formatted(.relative(presentation: .named))) : \(d.texte)")
                        .fixedSize(horizontal: false, vertical: true)
                } icon: {
                    Image(systemName: d.actif ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                }
                .font(.callout)
                .foregroundStyle(d.actif ? Color.green : Color.orange)
            }
        }
    }

    private func lignedeRésultat(_ r: RéponseService) -> some View {
        let (texte, couleur) = Self.texte(r)
        return Label { Text(texte).fixedSize(horizontal: false, vertical: true) } icon: {
            Image(systemName: couleur == .green ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
        }
        .font(.callout)
        .foregroundStyle(couleur)
    }

    /// Ce que dit le test, en clair. Pour le fichier d'essai, « reconnu » veut dire que tout marche.
    static func texte(_ r: RéponseService) -> (String, Color) {
        let durée = String(localized: " (\(r.ms) ms)", comment: "Durée d'un test de base antivirus")
        if r.service == .clamAV {
            if case .erreur(let e) = r.verdict { return (e, .orange) }
            return (String(localized: "ClamAV répond : \(r.brut)", comment: "Test d'une base antivirus") + durée, .green)
        }
        switch r.verdict {
        case .reconnu(let m, let sur, let nom):
            let qui = m.map { m in sur.map { String(localized: "par \(m) antivirus sur \($0)", comment: "Test d'une base antivirus") } ?? String(localized: "par \(m) antivirus", comment: "Test d'une base antivirus") } ?? ""
            return (String(localized: "Ça marche : le fichier d'essai est reconnu \(qui)", comment: "Test d'une base antivirus") + (nom.map { " (\($0))" } ?? "") + durée, .green)
        case .suspect, .rienTrouvé, .inconnu:
            return (String(localized: "Ça marche : le service répond, mais ne reconnaît pas le fichier d'essai. La clé est bonne.", comment: "Test d'une base antivirus") + durée, .green)
        case .cléRefusée:
            return (String(localized: "Clé refusée par le service. Vérifie-la, ou retire-la et colle-la à nouveau.", comment: "Test d'une base antivirus") + durée, .orange)
        case .quotaAtteint:
            return (String(localized: "Quota du jour atteint chez ce service. Réessaie demain.", comment: "Test d'une base antivirus") + durée, .orange)
        case .erreur(let e):
            return (String(localized: "Réponse inattendue : \(e)", comment: "Test d'une base antivirus") + durée, .orange)
        }
    }

    /// ClamAV n'est plus proposé (D104) : s'il reste installé, une ligne pour le retirer.
    private var resteDeClamAV: some View {
        _ = révisionClamAV
        return HStack(spacing: 10) {
            Image(systemName: "desktopcomputer").foregroundStyle(.secondary)
            if let phase = phaseClamAV {
                ProgressView().controlSize(.small)
                Text(phase).font(.callout)
            } else {
                Text("ClamAV n'est plus utilisé par Vigyl, mais il est encore installé sur ce Mac, avec sa base d'environ 400 Mo.")
                    .font(.callout).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            if phaseClamAV == nil {
                Button("Désinstaller", role: .destructive) { confirmeRetraitClamAV = true }
                    .buttonStyle(.glass)
            }
        }
        .padding(12)
        .surfaceDeCarte()
        .confirmationDialog(String(localized: "Désinstaller ClamAV ?", comment: "Installation de ClamAV"),
                            isPresented: $confirmeRetraitClamAV) {
            Button("Désinstaller", role: .destructive) { Task { await retireClamAV() } }
        } message: {
            Text("Homebrew retire ClamAV, puis Vigyl retire sa base de signatures. Sa configuration, quelques Ko, reste en place.")
        }
        .overlay(alignment: .bottomLeading) {
            if let e = erreurClamAV { Text(e).font(.caption).foregroundStyle(Color.orange).padding(.top, 4).offset(y: 22) }
        }
    }

    // MARK: ClamAV, installé et retiré depuis ici (D101)

    private var installationClamAV: some View {
        let installé = InterrogationAntivirus.cheminClamscan != nil
        let brew = InstallationClamAV.cheminBrew != nil
        _ = révisionClamAV
        return VStack(alignment: .leading, spacing: 8) {
            if let phase = phaseClamAV {
                HStack(spacing: 10) {
                    ProgressView().controlSize(.small)
                    Text(phase).font(.callout.weight(.medium))
                    Spacer()
                    if let début = débutClamAV {
                        // La seconde qui défile dit que rien n'est figé pendant les minutes de brew.
                        TimelineView(.periodic(from: début, by: 1)) { contexte in
                            Text(Duration.seconds(contexte.date.timeIntervalSince(début)).formatted(.time(pattern: .minuteSecond)))
                                .font(.callout.monospacedDigit()).foregroundStyle(.secondary)
                        }
                    }
                }
                Text("Homebrew télécharge ClamAV puis sa base, compte quelques minutes. Tu peux changer de rubrique, l'installation continue.")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            } else if installé {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.seal.fill").foregroundStyle(Color.green)
                    Text("ClamAV est installé sur ce Mac").font(.callout.weight(.medium)).foregroundStyle(Color.green)
                    Spacer()
                    Button("Mettre à jour la base") { Task { await metsÀJourLaBase() } }
                        .buttonStyle(.borderless)
                    Button("Désinstaller", role: .destructive) { confirmeRetraitClamAV = true }
                        .buttonStyle(.borderless)
                }
            } else if brew {
                HStack(spacing: 10) {
                    Button {
                        Task { await installeClamAV() }
                    } label: {
                        Label("Installer ClamAV", systemImage: "arrow.down.circle")
                    }
                    .buttonStyle(.glassProminent)
                    Text("Par Homebrew, sans mot de passe, environ 400 Mo.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            } else {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.circle").foregroundStyle(Color.orange)
                    Text("Homebrew manque. Installe-le d'abord : c'est lui qui demande ton mot de passe, jamais Vigyl.")
                        .font(.callout).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 6)
                    if let lien = URL(string: "https://brew.sh/") {
                        Link(destination: lien) {
                            Label("Ouvrir", systemImage: "arrow.up.right.square").font(.caption.weight(.semibold))
                        }
                    }
                }
            }
            if let e = erreurClamAV {
                Text(e).font(.caption).foregroundStyle(Color.orange).textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .confirmationDialog(String(localized: "Désinstaller ClamAV ?", comment: "Installation de ClamAV"),
                            isPresented: $confirmeRetraitClamAV) {
            Button("Désinstaller", role: .destructive) { Task { await retireClamAV() } }
        } message: {
            Text("Homebrew retire ClamAV, puis Vigyl retire sa base de signatures. Sa configuration, quelques Ko, reste en place.")
        }
    }

    private func commenceClamAV(_ phase: String) {
        if débutClamAV == nil { débutClamAV = vigie.horloge.maintenant() }
        phaseClamAV = phase
        erreurClamAV = nil
    }

    private func finitClamAV() {
        phaseClamAV = nil
        débutClamAV = nil
        révisionClamAV += 1
    }

    /// Une étape, sa sortie au journal, et son erreur à l'écran. Rend false si l'étape a échoué.
    private func étapeClamAV(_ phase: String, _ travail: () async throws -> String) async -> Bool {
        commenceClamAV(phase)
        let chrono = ContinuousClock.now
        do {
            let fin = try await travail()
            let ms = Int(chrono.duration(to: .now) / .milliseconds(1))
            vigie.trace("antivirus", String(localized: "ClamAV, \(phase) : fait en \(ms) ms ; \(fin)", comment: "Texte de Vigyl : trace, constat ou notification"))
            return true
        } catch {
            let ms = Int(chrono.duration(to: .now) / .milliseconds(1))
            erreurClamAV = error.localizedDescription
            vigie.trace("antivirus", String(localized: "ClamAV, \(phase) : ÉCHEC après \(ms) ms ; \(error.localizedDescription)", comment: "Texte de Vigyl : trace, constat ou notification"))
            return false
        }
    }

    private func installeClamAV() async {
        vigie.trace("antivirus", String(localized: "ClamAV : installation demandée par toi", comment: "Texte de Vigyl : trace, constat ou notification"))
        defer { finitClamAV() }
        guard await étapeClamAV(String(localized: "1 sur 3, installation par Homebrew", comment: "Installation de ClamAV"), { try await InstallationClamAV.installeLePaquet() }),
              await étapeClamAV(String(localized: "2 sur 3, configuration", comment: "Installation de ClamAV"), { try await InstallationClamAV.prépareLaConfiguration() }),
              await étapeClamAV(String(localized: "3 sur 3, base de signatures", comment: "Installation de ClamAV"), { try await InstallationClamAV.téléchargeLaBase() })
        else { return }
        await teste(.clamAV)
    }

    private func metsÀJourLaBase() async {
        defer { finitClamAV() }
        _ = await étapeClamAV(String(localized: "mise à jour de la base", comment: "Installation de ClamAV"), { try await InstallationClamAV.téléchargeLaBase() })
    }

    private func retireClamAV() async {
        vigie.trace("antivirus", String(localized: "ClamAV : retrait demandé par toi", comment: "Texte de Vigyl : trace, constat ou notification"))
        defer { finitClamAV() }
        if await étapeClamAV(String(localized: "désinstallation", comment: "Installation de ClamAV"), { try await InstallationClamAV.retire() }) {
            résultats[.clamAV] = nil
        }
    }

    // MARK: Les gestes

    private func relisLesTests() {
        derniers = Dictionary(uniqueKeysWithValues: ServiceAntivirus.proposés.compactMap { s in DernierTest.lis(s).map { (s, $0) } })
    }

    /// À l'ouverture : une clé jamais testée, ou testée il y a plus de 24 heures, est retestée
    /// seule. C'est ce qui donne le droit d'écrire « Actif » : la clé a répondu, pas seulement été rangée.
    private func testeCeQuiEstÀRetester() {
        let maintenant = vigie.horloge.maintenant()
        for s in ServiceAntivirus.proposés where s.besoinDeClé && présentes.contains(s) && !enTest.contains(s) {
            if let d = derniers[s], maintenant.timeIntervalSince(d.date) < DernierTest.validité { continue }
            Task { await teste(s) }
        }
    }

    private func garde(_ t: DernierTest?, pour s: ServiceAntivirus) {
        do {
            try DernierTest.écris(t, pour: s)
            derniers[s] = t
        } catch {
            vigie.trace("antivirus", String(localized: "\(s.nom) : dernier test non gardé, \(error.localizedDescription)", comment: "Texte de Vigyl : trace, constat ou notification"))
        }
    }

    private func relisLesClés() {
        présentes = Set(ServiceAntivirus.proposés.filter { $0.besoinDeClé && TrousseauIA.clePresente(pour: $0.identifiantTrousseau) })
    }

    private func enregistre(_ s: ServiceAntivirus) {
        let clé = (saisies[s] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clé.isEmpty else { return }
        do {
            try TrousseauIA.enregistre(clé, pour: s.identifiantTrousseau)
            saisies[s] = nil
            erreurs[s] = nil
            résultats[s] = nil
            garde(nil, pour: s)
            relisLesClés()
            vigie.trace("antivirus", String(localized: "\(s.nom) : clé enregistrée dans le trousseau", comment: "Texte de Vigyl : trace, constat ou notification"))
            Task { await teste(s) }
        } catch {
            erreurs[s] = error.localizedDescription
        }
    }

    private func retire(_ s: ServiceAntivirus) {
        do {
            try TrousseauIA.supprime(s.identifiantTrousseau)
            résultats[s] = nil
            garde(nil, pour: s)
            relisLesClés()
            vigie.trace("antivirus", String(localized: "\(s.nom) : clé retirée par toi", comment: "Texte de Vigyl : trace, constat ou notification"))
        } catch {
            erreurs[s] = error.localizedDescription
        }
    }

    private func teste(_ s: ServiceAntivirus) async {
        enTest.insert(s)
        defer { enTest.remove(s) }
        let r: RéponseService
        if s == .clamAV {
            r = await InterrogationAntivirus.versionClamAV()
        } else {
            guard let clé = TrousseauIA.clé(pour: s.identifiantTrousseau) else { return }
            r = await InterrogationAntivirus.interroge(s, empreinte: InterrogationAntivirus.empreinteEICAR, clé: clé)
        }
        résultats[s] = r
        if s != .clamAV {
            // Le quota atteint et l'erreur réseau ne disent rien de la clé : le dernier verdict sur
            // elle est gardé tel quel, pour ne pas repasser « Actif » à « pas testée » sur une coupure.
            switch r.verdict {
            case .quotaAtteint, .erreur: break
            case .cléRefusée:
                garde(DernierTest(date: vigie.horloge.maintenant(), actif: false, refusée: true, texte: Self.texte(r).0), pour: s)
            default:
                garde(DernierTest(date: vigie.horloge.maintenant(), actif: true, refusée: false, texte: Self.texte(r).0), pour: s)
            }
        }
        // LA RÉPONSE BRUTE AU LOG : c'est la mesure qui confirmera, ou non, la lecture de chaque
        // format (`hypothèse` jusqu'au premier test réel). La clé n'y est jamais : elle part en en-tête.
        vigie.trace("antivirus", String(localized: "\(s.nom), test : HTTP \(r.codeHTTP.map(String.init) ?? "?") en \(r.ms) ms, \(Self.texte(r).0) ; réponse : \(r.brut.prefix(300))", comment: "Texte de Vigyl : trace, constat ou notification"))
    }
}

/// Des puces posées de gauche à droite, qui passent à la ligne quand la largeur manque. Le
/// bilan d'un fichier compte jusqu'à cinq services : sur une ligne, il déborderait d'une carte.
struct PucesÀLaLigne: Layout {
    var espacement: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let largeur = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, hauteurLigne: CGFloat = 0, plusLarge: CGFloat = 0
        for v in subviews {
            let t = v.sizeThatFits(.unspecified)
            if x > 0, x + t.width > largeur { x = 0; y += hauteurLigne + espacement; hauteurLigne = 0 }
            x += t.width + espacement
            hauteurLigne = max(hauteurLigne, t.height)
            plusLarge = max(plusLarge, x - espacement)
        }
        return CGSize(width: proposal.width ?? plusLarge, height: y + hauteurLigne)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, hauteurLigne: CGFloat = 0
        for v in subviews {
            let t = v.sizeThatFits(.unspecified)
            if x > bounds.minX, x + t.width > bounds.maxX { x = bounds.minX; y += hauteurLigne + espacement; hauteurLigne = 0 }
            v.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(t))
            x += t.width + espacement
            hauteurLigne = max(hauteurLigne, t.height)
        }
    }
}

// MARK: Le détail d'un fichier vérifié

extension ServiceAntivirus {
    var teinte: Color {
        switch self {
        case .virusTotal: .blue
        case .malwareBazaar: .orange
        case .metaDefender: .teal
        case .kaspersky: .green
        case .clamAV: .indigo
        }
    }
}

/// LE DÉTAIL D'UNE VÉRIFICATION : le fichier tel qu'il était, puis ce que chaque service en a dit,
/// moteur par moteur. Partagé par l'historique de Bases antivirus et par le journal de bord.
struct DétailDUneVérification: View {
    let vérification: VérificationFaite
    @State private var brutsOuverts: Set<ServiceAntivirus> = []
    @State private var muetsOuverts: Set<ServiceAntivirus> = []

    /// La gravité d'une règle de comportement, dans les mots de Sigma et des IDS.
    static func couleurDeGravité(_ g: String) -> Color {
        switch g.lowercased() {
        case "critical", "high": .red
        case "medium": .orange
        case "low": .yellow
        default: .secondary
        }
    }

    var body: some View {
        let v = vérification
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Ce que ça veut dire").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                ForEach(Array(v.résumé.enumerated()), id: \.offset) { _, phrase in
                    Text(phrase).font(.callout).fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background((v.dangereux ? Color.red : Color.secondary).opacity(0.08), in: .rect(cornerRadius: 10))
            Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 14, verticalSpacing: 5) {
                if let t = v.taille { ligne(String(localized: "Taille", comment: "Libelle d'un fait mesure"), Octets.lisible(t)) }
                if let n = v.nature { ligne(String(localized: "Nature", comment: "Libelle d'un fait mesure"), n) }
                ligne(String(localized: "Provenance", comment: "Détail d'une vérification"),
                      v.àLaDemande ? String(localized: "déposé ou choisi par toi", comment: "Détail d'une vérification")
                                   : (v.téléchargéPar.map { String(localized: "téléchargé par \($0)", comment: "Détail d'une vérification") } ?? String(localized: "venu du réseau", comment: "Détail d'une vérification")))
                if let t = v.teamID, !t.isEmpty, t != "not set" { ligne(String(localized: "Team ID", comment: "Libelle d'un fait mesure"), t) }
                else if let s = v.signature { ligne(String(localized: "Signature", comment: "Libelle d'un fait mesure"), s) }
                ligne(String(localized: "Chemin", comment: "Libelle d'un fait mesure"), (v.chemin as NSString).abbreviatingWithTildeInPath)
                GridRow {
                    Text("SHA-256").font(.caption).foregroundStyle(.secondary)
                    HStack(spacing: 8) {
                        Text(v.empreinte).font(.caption.monospaced()).textSelection(.enabled).lineLimit(1).truncationMode(.middle)
                        if let u = URL(string: "https://www.virustotal.com/gui/file/\(v.empreinte)") {
                            Link(destination: u) { Label("VirusTotal", systemImage: "arrow.up.right.square").font(.caption.weight(.semibold)) }
                        }
                    }
                }
            }
            ForEach(v.réponses, id: \.service) { r in service(r) }
            if !v.sautés.isEmpty {
                Text(v.sautés.joined(separator: " ; ")).font(.caption).foregroundStyle(.secondary)
            }
            if !v.dangereux, !v.réponses.isEmpty {
                Text("Aucun service ne reconnaît ce fichier. Ce n'est pas une preuve qu'il est sûr : un fichier tout neuf n'est connu de personne.")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func ligne(_ clé: String, _ valeur: String) -> some View {
        GridRow {
            Text(clé).font(.caption).foregroundStyle(.secondary)
            Text(valeur).font(.caption).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func service(_ r: RéponseService) -> some View {
        let détections = r.détails.filter { $0.genre == .détection }
        let renseignements = r.détails.filter { $0.genre == .renseignement }
        let règles = r.détails.filter { $0.genre == .règle }
        let muets = r.détails.filter { $0.genre == .sansDétection }
        let reconnu: Bool = { if case .reconnu = r.verdict { true } else if case .suspect = r.verdict { true } else { false } }()
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: r.service.symbole).font(.caption.weight(.semibold)).foregroundStyle(.white)
                    .frame(width: 20, height: 20)
                    .background(r.service.teinte, in: .rect(cornerRadius: 5))
                Text(Vigie.bilan(r)).font(.callout.weight(.medium)).foregroundStyle(reconnu ? Color.red : Color.primary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 6)
                Text("\(r.ms) ms").font(.caption2.monospacedDigit()).foregroundStyle(.tertiary)
            }
            if !renseignements.isEmpty {
                Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 12, verticalSpacing: 3) {
                    ForEach(renseignements, id: \.self) { d in
                        GridRow {
                            Text(d.clé).font(.caption).foregroundStyle(.secondary)
                            Text(d.valeur).font(.caption).textSelection(.enabled)
                        }
                    }
                }
                .padding(.leading, 28)
            }
            if !détections.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(détections.count) moteurs l'ont reconnu").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 260), spacing: 12, alignment: .leading)], alignment: .leading, spacing: 3) {
                        ForEach(détections, id: \.self) { d in
                            HStack(spacing: 6) {
                                Text(d.clé).font(.caption.weight(.medium)).lineLimit(1)
                                Text(d.valeur).font(.caption.monospaced()).foregroundStyle(Color.red).lineLimit(1).truncationMode(.tail)
                                    .textSelection(.enabled)
                            }
                        }
                    }
                }
                .padding(.leading, 28)
            }
            if !règles.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Comportement observé dans un bac à sable").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    ForEach(règles, id: \.self) { d in
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text(d.clé.uppercased()).font(.caption2.weight(.bold))
                                .foregroundStyle(Self.couleurDeGravité(d.clé))
                                .padding(.horizontal, 6).padding(.vertical, 1)
                                .background(Self.couleurDeGravité(d.clé).opacity(0.12), in: .capsule)
                            Text(d.valeur).font(.caption).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                        }
                    }
                }
                .padding(.leading, 28)
            }
            if !muets.isEmpty {
                let ouvert = muetsOuverts.contains(r.service)
                Button {
                    if ouvert { muetsOuverts.remove(r.service) } else { muetsOuverts.insert(r.service) }
                } label: {
                    Label(ouvert ? "Masquer les \(muets.count) qui ne le reconnaissent pas" : "Voir les \(muets.count) qui ne le reconnaissent pas",
                          systemImage: "list.bullet").font(.caption)
                }
                .buttonStyle(.borderless)
                .padding(.leading, 28)
                if ouvert {
                    Text(muets.map(\.clé).joined(separator: ", "))
                        .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        .padding(.leading, 28)
                }
            }
            if !r.brut.isEmpty {
                let ouvert = brutsOuverts.contains(r.service)
                Button {
                    if ouvert { brutsOuverts.remove(r.service) } else { brutsOuverts.insert(r.service) }
                } label: {
                    Label(ouvert ? "Masquer la réponse brute" : "Réponse brute", systemImage: "chevron.left.forwardslash.chevron.right")
                        .font(.caption)
                }
                .buttonStyle(.borderless)
                .padding(.leading, 28)
                if ouvert {
                    Text(r.brut).font(.caption2.monospaced()).foregroundStyle(.secondary).textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.primary.opacity(0.04), in: .rect(cornerRadius: 8))
                        .padding(.leading, 28)
                }
            }
        }
        .padding(12)
        .background(Color.primary.opacity(0.03), in: .rect(cornerRadius: 10))
    }
}

// MARK: - Les règles d'Apple

/// LES RÈGLES D'APPLE, repliées sous les services (leur page est partie le 23 décembre 2026) : le nombre, la
/// croissance, les familles, et le détail technique. Ce sont des règles écrites par Apple, pas un verdict de
/// Vigyl : « aucune n'a réagi » est une mesure, « ce fichier est sain » serait une promesse (D8).
struct SectionDesRègles: View {
    @Environment(Vigie.self) private var vigie
    @Binding var ouverte: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Button { withAnimation(.snappy(duration: 0.2)) { ouverte.toggle() } } label: {
                HStack(spacing: 10) {
                    Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(.secondary).rotationEffect(.degrees(ouverte ? 90 : 0))
                    Text(Rubrique.analyse.titre).font(.system(.title3, design: .rounded).weight(.semibold))
                    if let r = vigie.règles {
                        Text("\(r.règlesTotales) règles, sur ton Mac").font(.callout.weight(.medium)).foregroundStyle(.secondary)
                    } else {
                        Text("pas chargées").font(.callout.weight(.medium)).foregroundStyle(.orange)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            if ouverte {
                CarteRèglesDApple(règles: vigie.règles, historique: vigie.historiqueRègles, analysesDuJour: vigie.analyses.count,
                                  ontRéagi: vigie.analyses.filter(\.aRéagi).count, msAnalyses: vigie.analyses.reduce(0) { $0 + $1.duréeMs },
                                  maintenant: vigie.horloge.maintenant(), vérification: vigie.vérificationXProtect,
                                  vérifie: { Task { await vigie.vérifieXProtect() } }, ouvre: {})
                if let r = vigie.règles { technique(r) }
                else if case .aveugle(let raison) = vigie.états[.analyse] ?? .aveugle(raison: .pasConstruit) {
                    Label(raison.texte, systemImage: "eye.slash").font(.callout).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
                }
                Text("Vigyl ne télécharge AUCUNE règle. Il lit celles que macOS a déjà sur le disque, qu'Apple signe et met à jour. Il n'y a donc rien à empoisonner en amont.")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func technique(_ r: ÉtatRègles) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if let v = r.versionXProtect {
                ligne(String(localized: "Version", comment: "Libelle d'un fait mesure"), v.texte(depuis: vigie.horloge.maintenant()))
            } else {
                Label("La commande xprotect n'a pas rendu de version reconnaissable. Les règles sont compilées, mais Vigyl ne sait pas les dater.", systemImage: "eye.slash")
                    .font(.callout).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true).padding(12)
            }
            ligne(String(localized: "Règles chargées", comment: "Libelle d'un fait mesure"),
                  "\(r.règlesTotales) · " + r.règlesParFichier.map { "\($0.fichier) \($0.règles.map(String.init) ?? String(localized: "non compté"))" }.joined(separator: ", "))
            ligne(String(localized: "Compilées en", comment: "Libelle d'un fait mesure"), "\(r.duréeCompilationMs) ms, \(Octets.lisible(r.octetsCompilés))")
            ForEach(r.fichiers, id: \.self) { f in
                LienFichier(chemin: f, police: .caption, couleur: .secondary).padding(.horizontal, 14).padding(.vertical, 6)
            }
        }
        .padding(.vertical, 6)
        .surfaceDeCarte()
    }

    private func ligne(_ clé: String, _ valeur: String) -> some View {
        HStack {
            Text(verbatim: clé).font(.callout)
            Spacer(minLength: 12)
            Text(verbatim: valeur).font(.callout.monospacedDigit()).foregroundStyle(.secondary).textSelection(.enabled).lineLimit(2).multilineTextAlignment(.trailing)
        }
        .padding(.horizontal, 14).padding(.vertical, 7)
        .explicableEnFond(.élémentInterface(clé: "capteur.7"))
    }
}
