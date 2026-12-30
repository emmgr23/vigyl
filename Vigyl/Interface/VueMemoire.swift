//  VueMemoire.swift
//  Vigyl

import AppKit
import SwiftUI

/// Relu toutes les 3 secondes tant que l'onglet est affiché, jamais en dehors.
@MainActor @Observable final class LectureMémoire {
    private(set) var groupes: [GroupeMémoire] = []
    private(set) var composition: CompositionMémoire?
    private(set) var pression: Int32?
    private(set) var pressionPourCent: Int?
    private(set) var swap: UInt64?
    private(set) var luLe: Date?
    @ObservationIgnored private var argumentsConnus: [String: [String]?] = [:]
    @ObservationIgnored private var mémoirePs: [pid_t: ConsoProcessus] = [:]
    @ObservationIgnored private var psLuLe: ContinuousClock.Instant?
    /// L'équipe signataire de chaque paquet ouvert, lue une fois par chemin (voir `RegroupementMémoire.équipe`).
    @ObservationIgnored private var paquetsConnus: [String: InfoPaquet] = [:]
    /// Les services sans fenêtre restés seuls, tracés une fois chacun avec ce qui a été lu d'eux.
    @ObservationIgnored private var seulsTracés: Set<String> = []
    @ObservationIgnored private var pressionTracée = false
    private(set) var fermetures: [String: FermetureEnCours] = [:]
    /// La dernière fermeture aboutie, affichée 10 secondes.
    private(set) var dernièreLibération: Libération?
    @ObservationIgnored var journalise: (String) -> Void = { _ in }
    static let délaiAvantForcer: TimeInterval = 5
    /// 60 secondes : au delà, on cesse de suivre et on dit ce qui a été rendu jusque là.
    static let suiviMaximal: TimeInterval = 60
    static let duréeDuMessage: TimeInterval = 10

    /// 3 secondes : le temps de voir la mémoire baisser après avoir fermé une application, sans
    /// relire 1 400 processus plus souvent que le Moniteur d'activité (5 s par défaut).
    nonisolated static let cadence: Duration = .seconds(3)
    /// `ps` coûte 126 ms (M15) : il ne sert qu'aux processus de root, relus toutes les 15 s.
    static let cadencePs: Duration = .seconds(15)

    /// `cadence` : 3 s dans l'onglet Mémoire, plus lent sur l'accueil (voir `TonMacEnCeMoment`).
    func boucle(cadence: Duration = LectureMémoire.cadence) async {
        while !Task.isCancelled {
            await relis()
            do { try await Task.sleep(for: cadence) } catch { return }
        }
    }

    func relis() async {
        #if DEBUG
        if let e = MacFictif.mémoire {
            groupes = e.groupes; composition = e.composition; pression = 1; pressionPourCent = 21; swap = 0; luLe = .now
            return
        }
        #endif
        let ouvertes = NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy != .prohibited }
            .map { AppOuverte(pid: $0.processIdentifier, nom: $0.localizedName ?? "?", identifiant: $0.bundleIdentifier,
                              cheminPaquet: $0.bundleURL?.path, aDesFenêtres: $0.activationPolicy == .regular) }
        if psLuLe.map({ $0.duration(to: .now) > Self.cadencePs }) ?? true {
            mémoirePs = await Consommation.passePs()
            psLuLe = .now
        }
        let connus = argumentsConnus, ps = mémoirePs, paquetsAvant = paquetsConnus
        let (processus, groupes, paquets, lues) = await Task.detached(priority: .utility) { () -> ([ProcessusVu], [GroupeMémoire], [String: InfoPaquet], [AppOuverte]) in
            var paquets = paquetsAvant
            var ouvertes = ouvertes
            for i in ouvertes.indices {
                guard let c = ouvertes[i].cheminPaquet else { continue }
                let info = paquets[c] ?? RegroupementMémoire.info(c)
                paquets[c] = info
                ouvertes[i].équipe = info.équipe
                ouvertes[i].catégorie = info.catégorie
            }
            let processus = Processus.tous(avecArguments: true, connus: connus)
            let direct = Consommation.passeDirecte(processus.map(\.pid), avant: nil).valeurs
            return (processus, RegroupementMémoire.regroupe(processus, direct: direct, ps: ps, ouvertes: ouvertes), paquets, ouvertes)
        }.value
        paquetsConnus = paquets
        // UN SERVICE QUI RESTE SEUL SE DIT, avec ce qui a été lu de lui : si le regroupement rate
        // encore, le prochain log dit pourquoi au lieu de le laisser deviner.
        for a in lues where !a.aDesFenêtres && seulsTracés.insert(a.nom).inserted {
            guard let g = groupes.first(where: { $0.pidApplication == a.pid }), g.nom == a.nom else { continue }
            let mêmeÉquipe = lues.filter { $0.aDesFenêtres && $0.équipe != nil && $0.équipe == a.équipe }.map(\.nom)
            journalise(String(localized: "mémoire : \(a.nom) reste seul, identifiant \(a.identifiant ?? "?"), équipe \(a.équipe ?? String(localized: "non lue", comment: "Mot d'une trace")), apps ouvertes de la même équipe : \(mêmeÉquipe.isEmpty ? String(localized: "aucune", comment: "Mot d'une trace") : mêmeÉquipe.joined(separator: ", "))", comment: "Texte de Vigyl : trace, constat ou notification"))
        }
        var connusNeufs: [String: [String]?] = [:]
        for p in processus { connusNeufs[p.id] = p.arguments }
        argumentsConnus = connusNeufs
        self.groupes = groupes
        suisLesFermetures(groupes)
        composition = CompositionMémoire(vm: SignauxPerformance.mémoire(), taillePage: SignauxPerformance.taillePage, total: SignauxPerformance.mémoireTotale)
        pression = SignauxPerformance.pression()
        pressionPourCent = SignauxPerformance.pressionPourCent()
        if !pressionTracée {
            pressionTracée = true
            journalise(String(localized: "mémoire : pression en pour cent, \(SignauxPerformance.lectureBruteDuNiveau())", comment: "Texte de Vigyl : trace, constat ou notification"))
        }
        swap = SignauxPerformance.swapUtilisé()
        luLe = .now
    }

    // MARK: Les gestes

    func quitte(_ g: GroupeMémoire) {
        guard let pid = g.pidApplication, pid != getpid(), let app = NSRunningApplication(processIdentifier: pid) else { return }
        let accepté = app.terminate()
        fermetures[g.id] = FermetureEnCours(nom: g.nom, octetsAvant: g.octets, depuis: .now, appli: true)
        journalise(String(localized: "mémoire : Quitter demandé par toi pour \(g.nom) (\(Octets.mémoire(Int(clamping: g.octets)))), \(accepté ? String(localized: "demande transmise", comment: "Mot d'une trace") : String(localized: "REFUSÉE par macOS", comment: "Mot d'une trace"))", comment: "Texte de Vigyl : trace, constat ou notification"))
        Task { await relisDansUnInstant() }
    }

    func forceÀQuitter(_ g: GroupeMémoire) {
        guard let pid = g.pidApplication, pid != getpid(), let app = NSRunningApplication(processIdentifier: pid) else { return }
        let accepté = app.forceTerminate()
        fermetures[g.id]?.forcerPossible = false
        journalise(String(localized: "mémoire : Forcer à quitter demandé par toi pour \(g.nom), \(accepté ? String(localized: "demande transmise", comment: "Mot d'une trace") : String(localized: "REFUSÉE par macOS", comment: "Mot d'une trace"))", comment: "Texte de Vigyl : trace, constat ou notification"))
        Task { await relisDansUnInstant() }
    }

    func éteintLesSimulateurs(_ g: GroupeMémoire) async {
        fermetures[g.id] = FermetureEnCours(nom: g.nom, octetsAvant: g.octets, depuis: .now, appli: false)
        for ligne in await Simulateurs.éteins() { journalise(ligne) }
        await relis()
    }

    /// Une relecture une seconde après le geste : sans elle, la ligne ne bougerait qu'au relevé
    /// suivant, jusqu'à 3 secondes plus tard, et le clic paraîtrait sans effet.
    private func relisDansUnInstant() async {
        do { try await Task.sleep(for: .seconds(1)) } catch { return }
        await relis()
    }

    private func suisLesFermetures(_ groupes: [GroupeMémoire]) {
        let maintenant = Date.now
        if let l = dernièreLibération, maintenant.timeIntervalSince(l.date) > Self.duréeDuMessage { dernièreLibération = nil }
        for (id, f) in fermetures {
            let reste = groupes.first { $0.id == id }?.octets
            let écoulé = maintenant.timeIntervalSince(f.depuis)
            if reste == nil || écoulé > Self.suiviMaximal {
                let rendu = f.octetsAvant > (reste ?? 0) ? f.octetsAvant - (reste ?? 0) : 0
                fermetures[id] = nil
                dernièreLibération = Libération(nom: f.nom, octets: rendu, complet: reste == nil, date: maintenant)
                journalise(String(localized: "mémoire : \(f.nom) \(reste == nil ? String(localized: "fermé", comment: "Mot d'une trace") : String(localized: "encore là après 60 s", comment: "Mot d'une trace")), \(Octets.mémoire(Int(clamping: rendu))) rendus, mesurés", comment: "Texte de Vigyl : trace, constat ou notification"))
            } else if f.appli, écoulé > Self.délaiAvantForcer, !f.forcerPossible, f.forcerProposé == false {
                fermetures[id]?.forcerPossible = true
                fermetures[id]?.forcerProposé = true
            }
        }
    }
}

/// Une fermeture demandée et pas encore aboutie.
nonisolated struct FermetureEnCours: Equatable, Sendable {
    let nom: String
    let octetsAvant: UInt64
    let depuis: Date
    /// Vrai pour une application, qu'on peut forcer à quitter ; faux pour les simulateurs.
    let appli: Bool
    var forcerPossible = false
    var forcerProposé = false
}

/// Ce qu'une fermeture a rendu, mesuré à la disparition du groupe.
nonisolated struct Libération: Equatable, Sendable {
    let nom: String
    let octets: UInt64
    /// Faux si le groupe était encore là au bout du suivi : la valeur est ce qui a baissé.
    let complet: Bool
    let date: Date
}

/// Le geste demandé, en attente de confirmation.
nonisolated enum ActionMémoire: Identifiable, Sendable {
    case quitter(GroupeMémoire), forcer(GroupeMémoire), éteindre(GroupeMémoire)
    var id: String {
        switch self {
        case .quitter(let g): "q:" + g.id
        case .forcer(let g): "f:" + g.id
        case .éteindre(let g): "e:" + g.id
        }
    }
    var groupe: GroupeMémoire {
        switch self {
        case .quitter(let g), .forcer(let g), .éteindre(let g): g
        }
    }
}

extension FamilleMémoire {
    var couleur: Color {
        switch self {
        case .application: .blue
        case .développement: .purple
        case .arrièrePlan: .teal
        case .macOS: .gray
        }
    }

    var titre: String {
        switch self {
        case .application: String(localized: "Applications", comment: "Famille de la rubrique Mémoire")
        case .développement: String(localized: "Développement", comment: "Famille de la rubrique Mémoire")
        case .arrièrePlan: String(localized: "Arrière-plan", comment: "Famille de la rubrique Mémoire")
        case .macOS: String(localized: "macOS", comment: "Famille de la rubrique Mémoire")
        }
    }

    /// Ce que c'est, et ce qu'on peut en faire, en une phrase.
    var explication: String {
        switch self {
        case .application: String(localized: "Une application que tu as ouverte. La quitter rend sa mémoire.", comment: "Explication d'une famille de la rubrique Mémoire")
        case .développement: String(localized: "Un outil pour programmer. Le fermer quand tu ne codes pas libère souvent beaucoup.", comment: "Explication d'une famille de la rubrique Mémoire")
        case .arrièrePlan: String(localized: "Un programme qui tourne sans fenêtre, installé par une application.", comment: "Explication d'une famille de la rubrique Mémoire")
        case .macOS: String(localized: "Fait partie de macOS, qui gère cette mémoire tout seul. Rien à faire ici.", comment: "Explication d'une famille de la rubrique Mémoire")
        }
    }
}

struct VueMémoire: View {
    @Environment(Vigie.self) private var vigie
    @State private var lecture = LectureMémoire()
    @State private var déplié: String?
    @State private var toutAfficher = false
    @State private var demande: ActionMémoire?

    /// 25 lignes : de quoi voir tout ce qui pèse plus de quelques centaines de Mo sur un Mac
    /// chargé ; le reste tient en une ligne, ouvrable.
    static let lignesAffichées = 25

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            if let c = lecture.composition {
                ÉtatDeLaMémoire(composition: c, pression: lecture.pression, pressionPourCent: lecture.pressionPourCent, swap: lecture.swap)
                BarreDeComposition(composition: c, swap: lecture.swap)
            } else {
                HStack(spacing: 8) { ProgressView().controlSize(.small); Text("Lecture de la mémoire…").foregroundStyle(.secondary) }
            }
            if !lecture.groupes.isEmpty {
                ParFamille(groupes: lecture.groupes)
                liste.repère("memoire.liste")
            }
        }
        .task {
            // Vigie vit tant que l'app vit : une référence forte ne retient rien de plus.
            let v = vigie
            lecture.journalise = { v.trace("performance", $0) }
            await lecture.boucle()
        }
        .confirmationDialog(titre(demande), isPresented: Binding(get: { demande != nil }, set: { if !$0 { demande = nil } }), presenting: demande) { a in
            switch a {
            case .quitter(let g):
                Button(String(localized: "Quitter \(g.nom)", comment: "Bouton de confirmation de la rubrique Mémoire")) { lecture.quitte(g) }
            case .forcer(let g):
                Button(String(localized: "Forcer \(g.nom) à quitter", comment: "Bouton de confirmation de la rubrique Mémoire"), role: .destructive) { lecture.forceÀQuitter(g) }
            case .éteindre(let g):
                Button(String(localized: "Éteindre les simulateurs", comment: "Bouton de confirmation de la rubrique Mémoire")) { Task { await lecture.éteintLesSimulateurs(g) } }
            }
            Button(String(localized: "Annuler", comment: "Bouton de confirmation de la rubrique Mémoire"), role: .cancel) {}
        } message: { a in
            Text(message(a))
        }
    }

    private func titre(_ a: ActionMémoire?) -> String {
        switch a {
        case .quitter(let g): String(localized: "Quitter \(g.nom) ?", comment: "Titre de confirmation de la rubrique Mémoire")
        case .forcer(let g): String(localized: "Forcer \(g.nom) à quitter ?", comment: "Titre de confirmation de la rubrique Mémoire")
        case .éteindre: String(localized: "Éteindre les simulateurs iOS ?", comment: "Titre de confirmation de la rubrique Mémoire")
        case nil: ""
        }
    }

    private func message(_ a: ActionMémoire) -> String {
        let o = Octets.mémoire(Int(clamping: a.groupe.octets))
        return switch a {
        case .quitter(let g): String(localized: "Ses fenêtres se ferment, comme avec ⌘Q. Si quelque chose n'est pas enregistré, \(g.nom) te le demandera. Il occupe \(o) en ce moment.", comment: "Message de confirmation de la rubrique Mémoire")
        case .forcer(let g): String(localized: "\(g.nom) ne répond pas à la demande normale. Le forcer le ferme tout de suite : ce qui n'est pas enregistré est perdu.", comment: "Message de confirmation de la rubrique Mémoire")
        case .éteindre: String(localized: "Les iPhone simulés, ceux du Simulateur et ceux des aperçus d'Xcode, s'arrêtent avec ce qui tourne dedans. Tes projets ne sont pas touchés. Ils occupent \(o) en ce moment.", comment: "Message de confirmation de la rubrique Mémoire")
        }
    }

    private var liste: some View {
        let tous = lecture.groupes
        let affichés = toutAfficher ? tous : Array(tous.prefix(Self.lignesAffichées))
        let plusGros = Double(tous.first?.octets ?? 1)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("Qui prend la mémoire").font(.headline)
                Text("du plus gros au plus petit, relu toutes les 3 secondes").font(.caption).foregroundStyle(.secondary)
                Spacer()
            }
            if let l = lecture.dernièreLibération {
                // CE QUI A ÉTÉ RENDU, MESURÉ : la mémoire du groupe quand il a disparu.
                HStack(spacing: 10) {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                    Text(l.complet
                         ? String(localized: "\(l.nom) est fermé : \(Octets.mémoire(Int(clamping: l.octets))) rendus à ton Mac.", comment: "Message après une fermeture dans la rubrique Mémoire")
                         : String(localized: "\(l.nom) tourne encore en partie : \(Octets.mémoire(Int(clamping: l.octets))) rendus jusqu'ici.", comment: "Message après une fermeture partielle dans la rubrique Mémoire"))
                        .font(.callout.weight(.medium))
                    Spacer()
                }
                .padding(12)
                .background(Color.green.opacity(0.10), in: .rect(cornerRadius: 10))
                .transition(.opacity)
            }
            VStack(spacing: 0) {
                ForEach(affichés) { g in
                    LigneMémoire(groupe: g, échelle: plusGros, déplié: déplié == g.id,
                                 fermeture: lecture.fermetures[g.id],
                                 estVigyl: g.pidApplication == getpid(),
                                 bascule: { withAnimation(.snappy(duration: 0.2)) { déplié = déplié == g.id ? nil : g.id } },
                                 demande: { demande = $0 })
                    if g.id != affichés.last?.id { Divider().padding(.leading, 56) }
                }
                if !toutAfficher, tous.count > Self.lignesAffichées {
                    let reste = tous.dropFirst(Self.lignesAffichées)
                    Divider().padding(.leading, 56)
                    Button {
                        toutAfficher = true
                    } label: {
                        HStack {
                            Text("\(reste.count) autres, \(Octets.mémoire(Int(clamping: reste.reduce(0) { $0 + $1.octets }))) en tout")
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text("Tout afficher").foregroundStyle(Color.accentColor)
                        }
                        .font(.callout)
                        .padding(.vertical, 10).padding(.horizontal, 14)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                }
            }
            // Données sur fond opaque, pas de verre.
            .surfaceDeCarte()
            Text("Les valeurs sont celles du Moniteur d'activité. Dans le détail d'une ligne, « environ » marque un programme qui tourne avec les droits du système : Vigyl ne peut lire sa mémoire qu'à peu près, en comptant aussi ce qu'il partage avec d'autres.")
                .font(.caption).foregroundStyle(.tertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

// MARK: L'état

/// LA PHRASE DU HAUT, DANS LA COULEUR DE MACOS. Vert, orange, rouge viennent du niveau de pression
/// que macOS publie lui même (1 normale, 2 tendue, 4 critique), jamais d'un seuil de Vigyl.
private struct ÉtatDeLaMémoire: View {
    let composition: CompositionMémoire
    let pression: Int32?
    let pressionPourCent: Int?
    let swap: UInt64?

    private var utilisée: UInt64 { composition.programmes + composition.système + composition.compressée }
    private var partUtilisée: Int { Int((Double(utilisée) / Double(max(composition.total, 1)) * 100).rounded()) }

    private var teinte: Color {
        switch pression {
        case 1: .green
        case 2: .orange
        case 4: .red
        default: .secondary
        }
    }

    private var titre: String {
        switch pression {
        case 1: String(localized: "La mémoire suffit", comment: "État de la rubrique Mémoire")
        case 2: String(localized: "La mémoire manque, c'est ce qui ralentit ton Mac", comment: "État de la rubrique Mémoire")
        case 4: String(localized: "La mémoire est à bout", comment: "État de la rubrique Mémoire")
        default: String(localized: "État de la mémoire inconnu", comment: "État de la rubrique Mémoire")
        }
    }

    private var phrase: String {
        let utilisé = Octets.mémoire(Int(clamping: utilisée))
        let total = Octets.mémoire(Int(clamping: composition.total))
        let disponible = Octets.mémoire(Int(clamping: composition.libre + composition.cache))
        let base = String(localized: "Les programmes, le système et la mémoire compressée occupent \(utilisé) sur \(total) ; \(disponible) sont disponibles tout de suite, libres ou en cache.", comment: "Phrase de la rubrique Mémoire")
        switch pression {
        case 1:
            if let swap, swap > 0 {
                return base + " " + String(localized: "Elle suffit en ce moment, mais \(Octets.mémoire(Int(clamping: swap))) ont débordé sur le disque plus tôt et y sont encore.", comment: "Phrase de la rubrique Mémoire, pression normale avec swap")
            }
            return base + " " + String(localized: "macOS n'a pas besoin d'en libérer.", comment: "Phrase de la rubrique Mémoire, pression normale")
        case 2, 4:
            let disque = (swap ?? 0) > 0
                ? " " + String(localized: "\(Octets.mémoire(Int(clamping: swap ?? 0))) débordent sur le disque, bien plus lent.", comment: "Phrase de la rubrique Mémoire, swap")
                : ""
            return base + " " + String(localized: "macOS comprime ce qu'il peut pour faire de la place.", comment: "Phrase de la rubrique Mémoire, pression tendue") + disque
                + " " + String(localized: "Fermer ce qui est en haut de la liste ci-dessous est ce qui aide vraiment.", comment: "Phrase de la rubrique Mémoire, pression tendue")
        default: return base
        }
    }

    private func chiffre(_ valeur: String, _ légende: String) -> some View {
        VStack(alignment: .trailing, spacing: 0) {
            Text(valeur).font(.system(size: 26, weight: .semibold, design: .rounded).monospacedDigit())
            Text(légende).font(.caption).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            Image(systemName: "memorychip.fill")
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(teinte)
                .frame(width: 30)
            VStack(alignment: .leading, spacing: 4) {
                Text(titre).font(.system(.title3, design: .rounded).weight(.semibold))
                Text(phrase).font(.callout).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 16)
            // Les deux chiffres qu'affichent iStat Menus et le Moniteur d'activité, pour qu'ils se
            // comparent sans calcul.
            HStack(spacing: 22) {
                chiffre("\(partUtilisée) %", String(localized: "utilisée", comment: "Sous un pourcentage de la rubrique Mémoire"))
                if let p = pressionPourCent {
                    chiffre("\(p) %", String(localized: "pression", comment: "Sous un pourcentage de la rubrique Mémoire"))
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(teinte.opacity(pression == 1 ? 0.07 : 0.11), in: .rect(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(teinte.opacity(0.25), lineWidth: 1))
    }
}

// MARK: La barre

/// OÙ EST PASSÉE LA MÉMOIRE : cinq parts qui font le total, chacune expliquée en dessous.
private struct BarreDeComposition: View {
    let composition: CompositionMémoire
    let swap: UInt64?

    private struct Part: Identifiable {
        let id: String
        let titre: String
        let explication: String
        let octets: UInt64
        let couleur: Color
    }

    private var parts: [Part] {
        [Part(id: "programmes", titre: String(localized: "Applications et programmes", comment: "Part de la mémoire"),
              explication: String(localized: "Ce que tes applications et programmes utilisent.", comment: "Explication d'une part de la mémoire"),
              octets: composition.programmes, couleur: .blue),
         Part(id: "compressée", titre: String(localized: "Compressée", comment: "Part de la mémoire"),
              explication: String(localized: "Serrée par macOS pour faire de la place. Beaucoup veut dire qu'il en manque.", comment: "Explication d'une part de la mémoire"),
              octets: composition.compressée, couleur: .orange),
         Part(id: "système", titre: String(localized: "Système", comment: "Part de la mémoire"),
              explication: String(localized: "Réservée à macOS lui-même, elle ne bouge pas.", comment: "Explication d'une part de la mémoire"),
              octets: composition.système, couleur: .gray),
         Part(id: "cache", titre: String(localized: "Fichiers en cache", comment: "Part de la mémoire"),
              explication: String(localized: "Des copies pour aller plus vite, rendues dès qu'il faut. Pas un problème.", comment: "Explication d'une part de la mémoire"),
              octets: composition.cache, couleur: .teal),
         Part(id: "libre", titre: String(localized: "Libre", comment: "Part de la mémoire"),
              explication: String(localized: "Pas utilisée du tout.", comment: "Explication d'une part de la mémoire"),
              octets: composition.libre, couleur: Color.secondary.opacity(0.25))]
    }

    var body: some View {
        let parts = self.parts
        let total = Double(max(composition.total, 1))
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text("Où est passée la mémoire").font(.headline)
                Spacer()
                Text("\(Octets.mémoire(Int(clamping: composition.total))) dans ce Mac").font(.callout).foregroundStyle(.secondary)
            }
            // 16 points de haut : assez pour qu'une part de 2 % reste visible sur 900 points.
            GeometryReader { g in
                HStack(spacing: 2) {
                    ForEach(parts) { p in
                        Rectangle().fill(p.couleur)
                            .frame(width: max(0, (g.size.width - 8) * Double(p.octets) / total))
                    }
                }
                .clipShape(.rect(cornerRadius: 5))
            }
            .frame(height: 16)
            .accessibilityHidden(true)
            // La légende : deux colonnes, la couleur, le nom, la valeur, ce que ça veut dire.
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 24, alignment: .top), GridItem(.flexible(), spacing: 24, alignment: .top)],
                      alignment: .leading, spacing: 12) {
                ForEach(parts) { p in
                    HStack(alignment: .top, spacing: 10) {
                        RoundedRectangle(cornerRadius: 3).fill(p.couleur).frame(width: 10, height: 10).padding(.top, 4)
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(alignment: .firstTextBaseline, spacing: 6) {
                                Text(p.titre).font(.callout.weight(.medium))
                                Text(Octets.mémoire(Int(clamping: p.octets))).font(.callout.monospacedDigit()).foregroundStyle(.secondary)
                            }
                            Text(p.explication).font(.caption).foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .combine)
                }
            }
            if let swap, swap > 0 {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "externaldrive.fill.badge.exclamationmark")
                        .foregroundStyle(.orange)
                    Text("**\(Octets.mémoire(Int(clamping: swap))) écrits sur le disque** (le « swap »). Quand la mémoire ne suffit plus, macOS y range ce qui ne tient pas, et le disque est des centaines de fois plus lent. Redémarrer le Mac le vide.")
                        .font(.callout)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.orange.opacity(0.08), in: .rect(cornerRadius: 10))
            }
        }
        .padding(16)
        .surfaceDeCarte()
    }
}

// MARK: Par famille

/// Les quatre familles, leur total et leur couleur : la légende de la liste, et sa synthèse.
private struct ParFamille: View {
    let groupes: [GroupeMémoire]

    var body: some View {
        let totaux = Dictionary(grouping: groupes, by: \.famille).mapValues { $0.reduce(0) { $0 + $1.octets } }
        HStack(spacing: 12) {
            ForEach(FamilleMémoire.allCases) { f in
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Circle().fill(f.couleur).frame(width: 8, height: 8)
                        Text(f.titre).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    }
                    Text(Octets.mémoire(Int(clamping: totaux[f] ?? 0)))
                        .font(.system(.title3, design: .rounded).weight(.semibold).monospacedDigit())
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .surfaceDeCarte()
                .overlay(alignment: .leading) {
                    UnevenRoundedRectangle(topLeadingRadius: 12, bottomLeadingRadius: 12, bottomTrailingRadius: 0, topTrailingRadius: 0)
                        .fill(f.couleur).frame(width: 3)
                }
                .help(f.explication)
            }
        }
    }
}

// MARK: Une ligne

private struct LigneMémoire: View {
    let groupe: GroupeMémoire
    let échelle: Double
    let déplié: Bool
    let fermeture: FermetureEnCours?
    let estVigyl: Bool
    let bascule: () -> Void
    let demande: (ActionMémoire) -> Void

    /// LE GESTE DE LA LIGNE, s'il y en a un. Largeur fixe : les valeurs restent alignées en colonne
    /// que la ligne ait un bouton ou non. 150 points : « Forcer à quitter » en petit, en anglais aussi.
    private var geste: some View {
        ZStack(alignment: .trailing) {
            Color.clear
            if let f = fermeture {
                if f.forcerPossible {
                    Button(String(localized: "Forcer à quitter", comment: "Bouton de la rubrique Mémoire")) { demande(.forcer(groupe)) }
                        .buttonStyle(.glass).tint(.red)
                } else {
                    HStack(spacing: 6) {
                        ProgressView().controlSize(.mini)
                        Text("Fermeture…").font(.caption).foregroundStyle(.secondary)
                    }
                }
            } else if groupe.simulateurs {
                Button(String(localized: "Éteindre", comment: "Bouton de la rubrique Mémoire")) { demande(.éteindre(groupe)) }
                    .buttonStyle(.glass)
            } else if groupe.pidApplication != nil && !estVigyl {
                Button(String(localized: "Quitter", comment: "Bouton de la rubrique Mémoire")) { demande(.quitter(groupe)) }
                    .buttonStyle(.glass)
            }
        }
        .controlSize(.small)
        .frame(width: 150, height: 24)
    }

    /// Les icônes des paquets, lues une fois : `icon(forFile:)` lit le disque.
    @MainActor private static var icônes: [String: NSImage] = [:]

    private var icône: some View {
        Group {
            if let chemin = groupe.cheminPaquet {
                Image(nsImage: Self.icônePaquet(chemin)).resizable().interpolation(.high)
            } else {
                Image(systemName: groupe.id == "simulateur" ? "iphone" : groupe.id == "webkit" ? "safari" : groupe.famille == .macOS ? "apple.logo" : "gearshape.2")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(groupe.famille.couleur)
                    .frame(width: 28, height: 28)
                    .background(groupe.famille.couleur.opacity(0.14), in: .rect(cornerRadius: 7))
            }
        }
        .frame(width: 28, height: 28)
    }

    private static func icônePaquet(_ chemin: String) -> NSImage {
        if let i = icônes[chemin] { return i }
        let i = NSWorkspace.shared.icon(forFile: chemin)
        icônes[chemin] = i
        return i
    }

    private var valeur: String { Octets.mémoire(Int(clamping: groupe.octets)) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button(action: bascule) {
                HStack(alignment: .center, spacing: 14) {
                    icône
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text(groupe.nom).font(.body.weight(.medium)).lineLimit(1)
                            Text(groupe.famille.titre)
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(groupe.famille.couleur)
                                .padding(.horizontal, 7).padding(.vertical, 2)
                                .background(groupe.famille.couleur.opacity(0.13), in: .capsule)
                        }
                        Text(groupe.membres.count == 1 ? groupe.famille.explication
                             : String(localized: "\(groupe.membres.count) processus. ", comment: "Nombre de processus d'un groupe de la rubrique Mémoire") + groupe.famille.explication)
                            .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer(minLength: 12)
                    // La barre est à l'échelle du plus gros : on compare d'un regard. 180 points :
                    // la place qui reste à 1 000 points de fenêtre une fois le nom et le texte posés.
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.secondary.opacity(0.12))
                        Capsule().fill(groupe.famille.couleur)
                            .frame(width: max(3, 180 * Double(groupe.octets) / max(échelle, 1)))
                    }
                    .frame(width: 180, height: 8)
                    Text(valeur)
                        .font(.callout.weight(.semibold).monospacedDigit())
                        .frame(width: 96, alignment: .trailing)
                    geste
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
                        .rotationEffect(.degrees(déplié ? 90 : 0))
                }
                .padding(.vertical, 10).padding(.horizontal, 14)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            if déplié {
                // Les morceaux du groupe, 10 au plus : au delà, ce sont des miettes.
                VStack(alignment: .leading, spacing: 5) {
                    ForEach(groupe.membres.prefix(10)) { m in
                        HStack {
                            Text(m.nom).font(.caption.monospaced()).lineLimit(1).truncationMode(.middle)
                            Text("pid \(m.pid)").font(.caption2.monospacedDigit()).foregroundStyle(.tertiary)
                            Spacer()
                            Text(m.approximatif ? String(localized: "environ \(Octets.mémoire(Int(clamping: m.octets)))", comment: "Mémoire approximative d'un processus") : Octets.mémoire(Int(clamping: m.octets)))
                                .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                        }
                    }
                    if groupe.membres.count > 10 {
                        Text("et \(groupe.membres.count - 10) autres").font(.caption).foregroundStyle(.tertiary)
                    }
                }
                .padding(.leading, 56).padding(.trailing, 40).padding(.bottom, 12)
                .transition(.opacity)
                .textSelection(.enabled)
            }
        }
    }
}
