//  VueProcessus.swift
//  Vigyl
//
//  Autorisée par une mesure, le 7 septembre 2026 sur 1 646 processus : 1 ms pour la structure de
//  l'arbre, 38 ms avec les lignes de commande, arguments lisibles pour 1 268. Le seuil qu'on s'était
//  donné pour une vue rafraîchie en continu était 100 ms.

import SwiftUI

struct VueProcessus: View {
    /// Cadence de rafraîchissement. 2 secondes : à 38 ms par passage, c'est moins de 2 % d'un cœur, et
    /// c'est la cadence du Moniteur d'activité d'Apple, donc celle à laquelle un humain lit une liste
    /// qui bouge sans qu'elle lui saute au visage.
    static let cadence: Duration = .seconds(5)
    static let cadenceTableaux: Duration = .seconds(5)
    /// Au delà, la liste n'est plus lisible et le rendu coûte plus que la mesure. La recherche existe
    /// pour aller chercher au delà.
    static let plafondAffiché = 400

    @State private var tous: [ProcessusVu] = []
    @State private var lu: Date?
    @State private var duréeMs = 0
    @State private var recherche = ""
    @State private var seulementMoi = true
    @State private var tri: Tri = .nom
    @State private var groupé = true
    @State private var déplié: Set<String> = []
    @State private var groupesOuverts: Set<String> = []
    /// `nil` = toutes les origines. Un filtre à nil par défaut : on n'ouvre pas une rubrique sur une vue partielle sans l'avoir demandé.
    @State private var origine: OrigineProcessus?

    enum Onglet: String, CaseIterable, Identifiable {
        case liste, processeur, mémoire, énergie, disque
        var id: String { rawValue }
        var titre: String {
            switch self {
            case .liste: String(localized: "Liste", comment: "Onglet de la rubrique Programmes")
            case .processeur: String(localized: "Processeur", comment: "Onglet de la rubrique Programmes")
            case .mémoire: String(localized: "Mémoire", comment: "Onglet de la rubrique Programmes")
            case .énergie: String(localized: "Énergie", comment: "Onglet de la rubrique Programmes")
            case .disque: String(localized: "Disque", comment: "Onglet de la rubrique Programmes")
            }
        }
    }
    @State private var onglet: Onglet = .liste
    /// UN SEUL MENU « TRIER PAR » (23 décembre 2026) au lieu de deux sélecteurs, cinq onglets et A → Z ou Récents :
    /// la page vit maintenant sous les onglets de Performance, et « Mémoire » s'y lisait deux fois.
    private enum Classement: Hashable, CaseIterable {
        case nom, récents, processeur, mémoire, énergie, disque
        var titre: String {
            switch self {
            case .nom: String(localized: "Nom", comment: "Programmes, menu Trier par")
            case .récents: Tri.naissance.titre
            case .processeur: Onglet.processeur.titre
            case .mémoire: Onglet.mémoire.titre
            case .énergie: Onglet.énergie.titre
            case .disque: Onglet.disque.titre
            }
        }
    }
    private var classement: Binding<Classement> {
        Binding(get: {
            switch onglet {
            case .liste: tri == .nom ? .nom : .récents
            case .processeur: .processeur
            case .mémoire: .mémoire
            case .énergie: .énergie
            case .disque: .disque
            }
        }, set: { c in
            switch c {
            case .nom: tri = .nom; onglet = .liste
            case .récents: tri = .naissance; onglet = .liste
            case .processeur: onglet = .processeur
            case .mémoire: onglet = .mémoire
            case .énergie: onglet = .énergie
            case .disque: onglet = .disque
            }
        })
    }
    @State private var conso: [pid_t: ConsoProcessus] = [:]
    @State private var échantillon: ÉchantillonConso?
    @State private var parPs: [pid_t: ConsoProcessus] = [:]
    @State private var passesDepuisPs = 0
    @State private var sélection = Set<ProcessusVu.ID>()
    /// Le tri des tableaux, par colonne cliquée. Par défaut la mesure de l'onglet, la plus forte
    /// en haut, comme le Moniteur d'activité à l'ouverture.
    @State private var ordre: [KeyPathComparator<LigneConso>] = [KeyPathComparator(\LigneConso.cpu, comparator: PlusGrandDabord())]
    /// La charge globale, un point par passe, pour la courbe du bandeau.
    /// Les arguments déjà lus : ils ne changent pas de la vie d'un processus (voir `Processus.tous`).
    @State private var argumentsConnus: [String: [String]?] = [:]
    @Environment(Assistant.self) private var assistant
    @Environment(Vigie.self) private var vigie

    /// `ps` une passe sur trois, soit toutes les 6 secondes : 126 ms mesurés par M15, et sa valeur
    /// est déjà une moyenne amortie par le système, la relire plus souvent n'apprend rien.
    private static let passesEntrePs = 3

    nonisolated enum Tri: String, CaseIterable, Identifiable, Sendable {
        case nom, naissance
        var id: String { rawValue }
        var titre: String { self == .naissance ? String(localized: "Récents", comment: "Tri des processus") : String(localized: "A → Z", comment: "Texte de Vigyl") }
        var symbole: String { self == .naissance ? "clock" : "textformat.abc" }
    }

    /// CE QUE LA VUE AFFICHE, CALCULÉ UNE FOIS PAR LECTURE ET PLUS À CHAQUE REDESSIN.
    nonisolated struct VueCalculée: Sendable {
        var filtrés: [ProcessusVu] = []
        var groupes: [(nom: String, membres: [ProcessusVu])] = []
        var indexée: [pid_t: ProcessusVu] = [:]
        var parOrigine: [OrigineProcessus: Int] = [:]
        var sousMonCompte = 0
        var illisibles = 0
    }

    nonisolated struct Réglages: Equatable, Sendable {
        var recherche: String
        var seulementMoi: Bool
        var origine: OrigineProcessus?
        var tri: Tri
    }

    private var réglages: Réglages {
        Réglages(recherche: recherche, seulementMoi: seulementMoi, origine: origine, tri: tri)
    }

    nonisolated static func calcule(_ tous: [ProcessusVu], _ r: Réglages) -> VueCalculée {
        let moi = getuid()
        let q = r.recherche.trimmingCharacters(in: .whitespaces).lowercased()
        var f = tous.filter { p in
            (!r.seulementMoi || p.uid == moi)
            && (r.origine == nil || OrigineProcessus.de(p.chemin) == r.origine)
            && (q.isEmpty || p.nom.lowercased().contains(q) || p.ligne.lowercased().contains(q) || String(p.pid) == q)
        }
        switch r.tri {
        case .naissance: f.sort { $0.naissance > $1.naissance }
        case .nom: f.sort { $0.nom.localizedCaseInsensitiveCompare($1.nom) == .orderedAscending }
        }
        // Les groupes, toujours en ordre alphabétique quel que soit le tri interne : le groupe est ce
        // qu'on CHERCHE, la ligne est ce qu'on lit une fois trouvée.
        let g = Dictionary(grouping: f, by: { Processus.groupe(de: $0) })
            .map { (nom: $0.key, membres: $0.value) }
            // Les apps d'abord, puis les groupes qui n'ont qu'un dossier pour nom.
            .sorted { a, b in
                let (x, y) = (a.nom.hasPrefix("/") || a.nom.hasPrefix("~"), b.nom.hasPrefix("/") || b.nom.hasPrefix("~"))
                return x == y ? a.nom.localizedCaseInsensitiveCompare(b.nom) == .orderedAscending : !x
            }
        var v = VueCalculée()
        v.filtrés = f
        v.groupes = g
        v.indexée = Dictionary(tous.map { ($0.pid, $0) }, uniquingKeysWith: { a, _ in a })
        for p in tous {
            v.parOrigine[OrigineProcessus.de(p.chemin), default: 0] += 1
            if p.uid == moi { v.sousMonCompte += 1 }
            if p.arguments == nil { v.illisibles += 1 }
        }
        return v
    }

    @State private var vue = VueCalculée()
    private var filtrés: [ProcessusVu] { vue.filtrés }
    private var groupes: [(nom: String, membres: [ProcessusVu])] { vue.groupes }
    private var table: [pid_t: ProcessusVu] { vue.indexée }

    /// Une recherche en cours ouvre tout : celui qui cherche veut voir les résultats, pas des dossiers
    /// fermés à ouvrir un par un.
    private var chercheEnCours: Bool { !recherche.trimmingCharacters(in: .whitespaces).isEmpty }

    var body: some View {
        // Mesure (voir `Vigie.compteRedessinProcessus`) : combien de fois ce corps est évalué.
        let _ = vigie.compteRedessinProcessus()
        Group {
            if onglet == .liste { liste } else { tableConso }
        }
        .onChange(of: onglet, initial: true) { _, o in vigie.ongletProcessus = o.titre }
        .onDisappear { vigie.ongletProcessus = "" }
        .navigationSubtitle(sousTitre)
        .scrollEdgeEffectStyle(.hard, for: .top)
        .safeAreaBar(edge: .top, spacing: 0) { ActionsDeRubrique { barre } }
        // Retour à la liste : l'échantillon est oublié, sinon le premier % CPU au retour serait une
        // moyenne sur tout le temps passé ailleurs, affichée comme celle des dernières secondes.
        .onChange(of: onglet) { _, nouvel in
            switch nouvel {
            case .liste: échantillon = nil; conso = [:]
            case .processeur: ordre = [KeyPathComparator(\LigneConso.cpu, comparator: PlusGrandDabord())]
            case .mémoire: ordre = [KeyPathComparator(\LigneConso.mémoire, comparator: PlusGrandDabord())]
            case .énergie: ordre = [KeyPathComparator(\LigneConso.puissance, comparator: PlusGrandDabord())]
            case .disque: ordre = [KeyPathComparator(\LigneConso.écritParSeconde, comparator: PlusGrandDabord())]
            }
        }
        // Un filtre changé se voit tout de suite, sans attendre la lecture suivante (2 à 5 s).
        .onChange(of: réglages) { _, r in vue = Self.calcule(tous, r) }
        // Annulée quand la rubrique disparaît : la boucle meurt avec la vue.
        // Relancée au passage de la liste aux tableaux : sinon le tableau restait vide jusqu'à la lecture suivante, 5 s.
        .task(id: onglet == .liste) {
            while !Task.isCancelled {
                let t0 = Date()
                let connus = argumentsConnus
                // LA CONSOMMATION NE SE LIT QUE SI UN ONGLET QUI LA MONTRE EST OUVERT : rien lu pour
                // rien, et la liste d'avant garde son coût d'avant.
                let avecConso = onglet != .liste
                let réglagesDeLaPasse = réglages
                let avant = échantillon
                let psDû = avecConso && (parPs.isEmpty || passesDepuisPs >= Self.passesEntrePs)
                let (lus, é, calculée) = await Task.detached(priority: .utility) { () -> ([ProcessusVu], ÉchantillonConso?, VueCalculée) in
                    let lus = Processus.tous(avecArguments: true, connus: connus)
                    let é = avecConso ? Consommation.passeDirecte(lus.map(\.pid), avant: avant) : nil
                    return (lus, é, Self.calcule(lus, réglagesDeLaPasse))
                }.value
                let ps = psDû ? await Consommation.passePs() : nil
                guard !Task.isCancelled else { return }

                tous = lus
                vue = réglages == réglagesDeLaPasse ? calculée : Self.calcule(lus, réglages)
                // Le cache ne garde que les vivants : un processus mort n'a plus rien à relire.
                argumentsConnus = Dictionary(lus.map { ($0.id, $0.arguments) }, uniquingKeysWith: { a, _ in a })
                if let é {
                    échantillon = é
                    if let ps { parPs = ps; passesDepuisPs = 0 } else { passesDepuisPs += 1 }
                    // La lecture directe prime : c'est la mesure sur l'intervalle. `ps` ne remplit que
                    // ce que le système refuse à Vigyl.
                    conso = (ps ?? parPs).merging(é.valeurs) { _, direct in direct }
                }
                duréeMs = Int(Date().timeIntervalSince(t0) * 1000)
                vigie.ajouteLectureProcessus(ms: duréeMs)
                lu = Date()
                // 1 s après la première lecture d'un tableau : un pourcentage est une différence, il lui en faut deux.
                try? await Task.sleep(for: avecConso && avant == nil ? .seconds(1) : onglet == .liste ? Self.cadence : Self.cadenceTableaux)
            }
        }
    }

    // MARK: Les onglets CPU et Mémoire

    /// Une ligne des tableaux, avec des valeurs TRIABLES : `Table` trie par chemin de clé, et une
    /// valeur absente vaut -1 pour descendre en bas quel que soit le sens, sans jamais s'AFFICHER
    /// comme un nombre (l'affichage passe par `conso`, qui dit « non lisible »).
    struct LigneConso: Identifiable {
        let id: String
        let processus: ProcessusVu
        let nom: String
        let cpu: Double
        let tempsCPU: Double
        let threads: Double
        let réveils: Double
        let mémoire: Double
        let pid: Double
        let compte: String
        let puissance: Double
        let énergieTotale: Double
        let luParSeconde: Double
        let écritParSeconde: Double
        let luTotal: Double
        let écritTotal: Double
    }

    struct PlusGrandDabord: SortComparator, Hashable, Sendable {
        var order: SortOrder = .reverse
        func compare(_ a: Double, _ b: Double) -> ComparisonResult {
            let r: ComparisonResult = a < b ? .orderedAscending : (a > b ? .orderedDescending : .orderedSame)
            guard order == .reverse else { return r }
            return r == .orderedAscending ? .orderedDescending : (r == .orderedDescending ? .orderedAscending : .orderedSame)
        }
    }

    private func lignesConso() -> [LigneConso] {
        let moi = getuid()
        return filtrés.map { p in
            let c = conso[p.pid]
            return LigneConso(id: p.id, processus: p,
                              nom: p.nom,
                              cpu: c?.cpu ?? -1,
                              tempsCPU: c?.tempsCPU ?? -1,
                              // `{ Double($0) }` : sur un UInt64, `.map(Double.init)` prend
                              // `init(bitPattern:)` (courbe Mémoire du 29 septembre). Le tri
                              // tenait par chance, l'ordre des bits suivant celui des entiers.
                              threads: c?.threads.map { Double($0) } ?? -1,
                              réveils: c?.réveils ?? -1,
                              mémoire: c?.mémoire.map { Double($0) } ?? -1,
                              pid: Double(p.pid),
                              compte: p.uid == moi ? String(localized: "toi", comment: "Colonne Compte des onglets de consommation")
                                    : (p.uid == 0 ? "root" : "uid \(p.uid)"),
                              puissance: c?.puissance ?? -1,
                              énergieTotale: c?.énergieTotale ?? -1,
                              luParSeconde: c?.luParSeconde ?? -1,
                              écritParSeconde: c?.écritParSeconde ?? -1,
                              luTotal: c?.luTotal.map { Double($0) } ?? -1,
                              écritTotal: c?.écritTotal.map { Double($0) } ?? -1)
        }
    }

    @ViewBuilder
    private var tableConso: some View {
        let débutTri = ContinuousClock.now
        let lignes = lignesConso().sorted(using: ordre)
        let _ = vigie.ajouteTriProcessus(µs: Int(débutTri.duration(to: .now) / .microseconds(1)))
        let parId = Dictionary(lignes.map { ($0.id, $0.processus) }, uniquingKeysWith: { a, _ in a })
        VStack(spacing: 0) {
            if onglet == .processeur { BandeauCPU(processus: tous.count) }
            Group {
                if onglet == .processeur {
                    Table(lignes, selection: $sélection, sortOrder: $ordre) {
                        TableColumn(String(localized: "Processus", comment: "Colonne des onglets de consommation"), value: \.nom) { l in nomDe(l.processus) }
                            .width(min: 180, ideal: 260)
                        TableColumn(String(localized: "% CPU", comment: "Colonne des onglets de consommation"), value: \.cpu, comparator: PlusGrandDabord()) { l in
                            cellule(l.processus) { c in c.cpu.map { $0.formatted(.number.precision(.fractionLength(1)).locale(Langue.locale)) } }
                        }
                        .width(min: 70, ideal: 80)
                        TableColumn(String(localized: "Temps CPU", comment: "Colonne des onglets de consommation"), value: \.tempsCPU, comparator: PlusGrandDabord()) { l in
                            cellule(l.processus) { c in c.tempsCPU.map(Consommation.durée) }
                        }
                        .width(min: 90, ideal: 110)
                        TableColumn(String(localized: "Threads", comment: "Colonne des onglets de consommation"), value: \.threads, comparator: PlusGrandDabord()) { l in
                            cellule(l.processus) { c in c.threads.map { "\($0)" } }
                        }
                        .width(min: 60, ideal: 70)
                        TableColumn(String(localized: "Réveils/s", comment: "Colonne des onglets de consommation : réveils du processeur au repos, par seconde"), value: \.réveils, comparator: PlusGrandDabord()) { l in
                            cellule(l.processus) { c in c.réveils.map { $0.formatted(.number.precision(.fractionLength(0)).locale(Langue.locale)) } }
                        }
                        .width(min: 70, ideal: 90)
                        TableColumn(String(localized: "PID", comment: "Colonne des onglets de consommation"), value: \.pid, comparator: PlusGrandDabord()) { l in
                            Text(verbatim: "\(l.processus.pid)").monospacedDigit().foregroundStyle(.secondary)
                        }
                        .width(min: 55, ideal: 65)
                        TableColumn(String(localized: "Compte", comment: "Colonne des onglets de consommation"), value: \.compte) { l in
                            Text(verbatim: l.compte).foregroundStyle(.secondary)
                        }
                        .width(min: 60, ideal: 80)
                    }
                } else if onglet == .énergie {
                    Table(lignes, selection: $sélection, sortOrder: $ordre) {
                        TableColumn(String(localized: "Processus", comment: "Colonne des onglets de consommation"), value: \.nom) { l in nomDe(l.processus) }
                            .width(min: 180, ideal: 260)
                        TableColumn(String(localized: "Puissance", comment: "Colonne des onglets de consommation"), value: \.puissance, comparator: PlusGrandDabord()) { l in
                            cellule(l.processus) { c in c.puissance.map(Self.watts) }
                        }
                        .width(min: 80, ideal: 100)
                        TableColumn(String(localized: "Énergie depuis le lancement", comment: "Colonne des onglets de consommation"), value: \.énergieTotale, comparator: PlusGrandDabord()) { l in
                            cellule(l.processus) { c in c.énergieTotale.map(Self.joules) }
                        }
                        .width(min: 110, ideal: 150)
                        TableColumn(String(localized: "Réveils/s", comment: "Colonne des onglets de consommation : réveils du processeur au repos, par seconde"), value: \.réveils, comparator: PlusGrandDabord()) { l in
                            cellule(l.processus) { c in c.réveils.map { $0.formatted(.number.precision(.fractionLength(0)).locale(Langue.locale)) } }
                        }
                        .width(min: 70, ideal: 90)
                        TableColumn(String(localized: "% CPU", comment: "Colonne des onglets de consommation"), value: \.cpu, comparator: PlusGrandDabord()) { l in
                            cellule(l.processus) { c in c.cpu.map { $0.formatted(.number.precision(.fractionLength(1)).locale(Langue.locale)) } }
                        }
                        .width(min: 70, ideal: 80)
                        TableColumn(String(localized: "PID", comment: "Colonne des onglets de consommation"), value: \.pid, comparator: PlusGrandDabord()) { l in
                            Text(verbatim: "\(l.processus.pid)").monospacedDigit().foregroundStyle(.secondary)
                        }
                        .width(min: 55, ideal: 65)
                    }
                } else if onglet == .disque {
                    Table(lignes, selection: $sélection, sortOrder: $ordre) {
                        TableColumn(String(localized: "Processus", comment: "Colonne des onglets de consommation"), value: \.nom) { l in nomDe(l.processus) }
                            .width(min: 180, ideal: 260)
                        TableColumn(String(localized: "Écrit/s", comment: "Colonne des onglets de consommation"), value: \.écritParSeconde, comparator: PlusGrandDabord()) { l in
                            cellule(l.processus) { c in c.écritParSeconde.map(Octets.débit) }
                        }
                        .width(min: 80, ideal: 100)
                        TableColumn(String(localized: "Lu/s", comment: "Colonne des onglets de consommation"), value: \.luParSeconde, comparator: PlusGrandDabord()) { l in
                            cellule(l.processus) { c in c.luParSeconde.map(Octets.débit) }
                        }
                        .width(min: 80, ideal: 100)
                        TableColumn(String(localized: "Écrit au total", comment: "Colonne des onglets de consommation"), value: \.écritTotal, comparator: PlusGrandDabord()) { l in
                            cellule(l.processus) { c in c.écritTotal.map { Octets.lisible(Int(clamping: $0)) } }
                        }
                        .width(min: 90, ideal: 110)
                        TableColumn(String(localized: "Lu au total", comment: "Colonne des onglets de consommation"), value: \.luTotal, comparator: PlusGrandDabord()) { l in
                            cellule(l.processus) { c in c.luTotal.map { Octets.lisible(Int(clamping: $0)) } }
                        }
                        .width(min: 90, ideal: 110)
                        TableColumn(String(localized: "PID", comment: "Colonne des onglets de consommation"), value: \.pid, comparator: PlusGrandDabord()) { l in
                            Text(verbatim: "\(l.processus.pid)").monospacedDigit().foregroundStyle(.secondary)
                        }
                        .width(min: 55, ideal: 65)
                    }
                } else {
                    Table(lignes, selection: $sélection, sortOrder: $ordre) {
                        TableColumn(String(localized: "Processus", comment: "Colonne des onglets de consommation"), value: \.nom) { l in nomDe(l.processus) }
                            .width(min: 180, ideal: 260)
                        TableColumn(String(localized: "Mémoire", comment: "Colonne des onglets de consommation"), value: \.mémoire, comparator: PlusGrandDabord()) { l in
                            cellule(l.processus) { c in c.mémoire.map { Octets.mémoire(Int(clamping: $0)) } }
                        }
                        .width(min: 90, ideal: 110)
                        TableColumn(String(localized: "Threads", comment: "Colonne des onglets de consommation"), value: \.threads, comparator: PlusGrandDabord()) { l in
                            cellule(l.processus) { c in c.threads.map { "\($0)" } }
                        }
                        .width(min: 60, ideal: 70)
                        TableColumn(String(localized: "PID", comment: "Colonne des onglets de consommation"), value: \.pid, comparator: PlusGrandDabord()) { l in
                            Text(verbatim: "\(l.processus.pid)").monospacedDigit().foregroundStyle(.secondary)
                        }
                        .width(min: 55, ideal: 65)
                        TableColumn(String(localized: "Compte", comment: "Colonne des onglets de consommation"), value: \.compte) { l in
                            Text(verbatim: l.compte).foregroundStyle(.secondary)
                        }
                        .width(min: 60, ideal: 80)
                    }
                }
            }
            // « Expliquer » sur une ligne, comme partout ailleurs : c'est TOUTE la raison de ces
            // onglets. Le même sujet que la liste, donc la même explication et la même conversation.
            .contextMenu(forSelectionType: ProcessusVu.ID.self) { ids in
                if ids.count == 1, let id = ids.first, let p = parId[id] {
                    Button { assistant.explique(.processus(pid: p.pid, naissance: p.naissance.timeIntervalSince1970), vigie: vigie) } label: {
                        Label("Expliquer", systemImage: "sparkles")
                    }
                }
            }
        }
        .safeAreaBar(edge: .bottom, spacing: 0) { avertissementConso }
    }

    private func nomDe(_ p: ProcessusVu) -> some View {
        HStack(spacing: 8) {
            Circle()
                .fill(p.uid == getuid() ? Color.secondary.opacity(0.35) : Color.orange.opacity(0.5))
                .frame(width: 6, height: 6)
            Text(p.arguments == nil ? Self.nomSansArguments(p.pid) : p.nom).lineLimit(1)
        }
    }

    /// Le nom d'un processus dont les arguments sont refusés : `proc_name` le donne quand même
    /// (M14 a nommé WindowServer, launchd et coreaudiod ainsi).
    private static func nomSansArguments(_ pid: pid_t) -> String {
        var tampon = [CChar](repeating: 0, count: 256)   // 256 : MAXCOMLEN vaut 16, la marge est pour les noms longs
        proc_name(pid, &tampon, UInt32(tampon.count))
        let nom = String(cString: tampon)
        return nom.isEmpty ? String(localized: "pid \(pid)", comment: "Processus sans nom lisible") : nom
    }

    /// Une valeur, avec sa source quand ce n'est pas la mesure directe, ou « non lisible ». Jamais
    /// un zéro à la place d'une absence (D5).
    @ViewBuilder
    private func cellule(_ p: ProcessusVu, _ extrait: (ConsoProcessus) -> String?) -> some View {
        if let c = conso[p.pid], let texte = extrait(c) {
            HStack(spacing: 3) {
                Text(texte).monospacedDigit()
                if c.source == .ps {
                    Text("ps").font(.caption2).foregroundStyle(.tertiary)
                }
            }
            .help(c.source == .ps
                  ? String(localized: "Lu par ps : le système refuse cette mesure à Vigyl pour un processus d'un autre compte. Le % CPU est une moyenne amortie, la mémoire est la taille résidente.", comment: "Texte de Vigyl")
                  : String(localized: "Mesuré par Vigyl entre ses deux dernières lectures, à 5 secondes l'une de l'autre.", comment: "Texte de Vigyl"))
        } else if conso[p.pid] != nil || conso.isEmpty {
            Text(verbatim: "…").foregroundStyle(.tertiary)
        } else {
            Text("non lisible").foregroundStyle(.tertiary)
        }
    }


    /// Des watts en milliwatts sous 1 W : un programme au repos consomme quelques milliwatts.
    nonisolated static func watts(_ w: Double) -> String {
        w < 1 ? "\((w * 1000).formatted(.number.precision(.fractionLength(0)).locale(Langue.locale))) mW"
              : "\(w.formatted(.number.precision(.fractionLength(2)).locale(Langue.locale))) W"
    }

    /// Des joules, en kilojoules au delà de 10 000 : un programme ouvert depuis des jours en cumule.
    nonisolated static func joules(_ j: Double) -> String {
        j < 10_000 ? "\(j.formatted(.number.precision(.fractionLength(0)).locale(Langue.locale))) J"
                   : "\((j / 1000).formatted(.number.precision(.fractionLength(1)).locale(Langue.locale))) kJ"
    }

    private var avertissementConso: some View {
        HStack(spacing: 6) {
            Image(systemName: "info.circle").font(.caption)
            Text(onglet == .énergie || onglet == .disque
                 ? String(localized: "Énergie et disque ne se lisent que pour tes processus : macOS les refuse pour root et les autres comptes, et ps ne les donne pas. L'énergie est celle que macOS facture à chaque processus, pas l'« impact énergétique » du Moniteur d'activité, dont Apple ne publie pas la formule.", comment: "Texte de Vigyl")
                 : String(localized: "Tes processus sont mesurés par Vigyl toutes les 2 secondes. Ceux de root et des autres comptes, que le système lui refuse, sont lus par ps, marqués « ps » : une autre mesure, pas la même.", comment: "Texte de Vigyl"))
                .font(.caption)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .foregroundStyle(.secondary)
        .padding(.horizontal, 14).padding(.vertical, 8)
        .background(.bar)
    }

    // MARK: La liste

    private var liste: some View {
        let indexée = table
        return List {
            if !tous.isEmpty { Section { réponse } }
            if tous.isEmpty {
                Text("Lecture…").font(.callout).foregroundStyle(.tertiary)
            } else if filtrés.isEmpty {
                Text("Aucun processus ne correspond").font(.callout).foregroundStyle(.tertiary)
            } else if groupé {
                ForEach(groupes, id: \.nom) { groupe in
                    DisclosureGroup(isExpanded: Binding(
                        get: { chercheEnCours || groupesOuverts.contains(groupe.nom) },
                        set: { ouvert in
                            if ouvert { groupesOuverts.insert(groupe.nom) } else { groupesOuverts.remove(groupe.nom) }
                        })) {
                        // LES LIGNES D'UN GROUPE FERMÉ NE SONT PAS CONSTRUITES. Une `List` doit connaître
                        // le nombre de ses lignes : un `ForEach` dans chaque groupe lui faisait
                        // construire les 1 210 lignes et leurs modificateurs à chaque lecture, même
                        // repliées. `hypothèse` sur la part de ce coût dans les 38 % mesurés ; la
                        // ligne de coût le dira.
                        if chercheEnCours || groupesOuverts.contains(groupe.nom) {
                            ForEach(groupe.membres.prefix(Self.plafondAffiché)) { p in
                                ligne(p, indexée)
                            }
                        }
                    } label: {
                        HStack {
                            Text(groupe.nom).font(.body.weight(.medium)).lineLimit(1)
                            Spacer()
                            Text("\(groupe.membres.count)")
                                .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                        }
                    }
                }
            } else {
                Section {
                    ForEach(filtrés.prefix(Self.plafondAffiché)) { p in
                        ligne(p, indexée)
                    }
                } header: {
                    Text(filtrés.count > Self.plafondAffiché
                         ? String(localized: "\(Self.plafondAffiché) premiers sur \(filtrés.count)", comment: "Texte de Vigyl")
                         : String(localized: "\(filtrés.count) processus", comment: "En-tête de la liste des processus"))
                }
            }
            Section { piedDePage }
        }
    }

    @ViewBuilder
    private var barre: some View {
            Picker("Trier par", selection: classement) {
                ForEach(Classement.allCases, id: \.self) { Text($0.titre).tag($0) }
            }
            .fixedSize()
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").font(.caption).foregroundStyle(.secondary)
                TextField("Nom, chemin ou PID", text: $recherche)
                    .textFieldStyle(.plain)
                    .frame(width: 220)
                if !recherche.isEmpty {
                    Button { recherche = "" } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(.tertiary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 8).padding(.vertical, 4)
            .background(Color.primary.opacity(0.06), in: .capsule)
            Toggle(isOn: $groupé) { Label("Grouper", systemImage: "square.stack.3d.up") }
                .toggleStyle(.button)
                .help("Regrouper par application, d'après le chemin de l'exécutable")
                .disabled(onglet != .liste)
            Toggle(isOn: $seulementMoi) { Label("Mon compte", systemImage: "person") }
                .toggleStyle(.button)
            Picker("D'où ça vient", selection: $origine) {
                Text("Tout").tag(OrigineProcessus?.none)
                ForEach(OrigineProcessus.allCases) { o in
                    Label(o.titre, systemImage: o.symbole).tag(OrigineProcessus?.some(o))
                }
            }
            .labelsHidden()
            .fixedSize()
            .help("Filtrer par l'origine du programme, déduite du chemin de son exécutable")
            Button {
                if groupesOuverts.isEmpty { groupesOuverts = Set(groupes.map(\.nom)) }
                else { groupesOuverts.removeAll() }
            } label: {
                Label(groupesOuverts.isEmpty ? String(localized: "Tout déplier", comment: "Texte de Vigyl") : String(localized: "Tout replier", comment: "Texte de Vigyl"),
                      systemImage: groupesOuverts.isEmpty ? "chevron.down.square" : "chevron.right.square")
            }
            .disabled(!groupé || chercheEnCours || onglet != .liste)
    }

    @ViewBuilder
    private func ligne(_ p: ProcessusVu, _ indexée: [pid_t: ProcessusVu]) -> some View {
        LigneProcessus(processus: p,
                       lignée: Processus.lignée(de: p.pid, dans: indexée),
                       maintenant: lu ?? Date(),
                       déplié: déplié.contains(p.id)) {
            withAnimation(.snappy) {
                if déplié.contains(p.id) { déplié.remove(p.id) } else { déplié.insert(p.id) }
            }
        }
        .explicable(.processus(pid: p.pid, naissance: p.naissance.timeIntervalSince1970))
    }

    /// LA RÉPONSE AVANT LA LISTE. Une rubrique s'ouvrait sur quatre cents lignes ; elle s'ouvre
    /// maintenant sur la phrase qu'on venait chercher, et la liste est en dessous.
    ///
    /// Les comptes portent sur TOUT ce qui tourne, jamais sur ce que le filtre laisse voir : une
    /// phrase de tête qui bougerait avec le filtre dirait autre chose que ce qu'elle a l'air de dire.
    private var réponse: some View {
        let parOrigine = vue.parOrigine
        // Les deux familles à regarder, comptées ensemble : « Droits élevés » est sorti
        // d'« Ailleurs » le 19 septembre, la phrase de tête doit suivre, sinon elle annonce
        // un chiffre plus petit que la somme des pastilles orange juste en dessous.
        let ailleurs = OrigineProcessus.allCases
            .filter(\.àRegarder)
            .reduce(0) { $0 + (parOrigine[$1] ?? 0) }
        return VStack(alignment: .leading, spacing: 8) {
            Text("\(tous.count) programmes tournent en ce moment.")
                .font(.title3.weight(.semibold))
            Text(ailleurs == 0
                 ? String(localized: "Tous viennent de macOS, de tes applications ou de ton dossier personnel. Rien qui sorte de ces trois familles.", comment: "Texte de Vigyl")
                 : (ailleurs == 1
                    ? String(localized: "Un seul est d'un tiers et hors de tes applications. C'est celui à regarder.", comment: "Texte de Vigyl")
                    : String(localized: "\(ailleurs) sont d'un tiers et hors de tes applications. Ce sont ceux à regarder.", comment: "Texte de Vigyl")))
                .font(.callout)
                .foregroundStyle(ailleurs == 0 ? Color.secondary : Color.orange)
                .fixedSize(horizontal: false, vertical: true)

            // Une pastille par famille, cliquable : le chiffre qu'on lit est le filtre qu'on veut.
            // Le compte est écrit à côté du nom, donc la couleur ne porte jamais l'information seule.
            HStack(spacing: 8) {
                ForEach(OrigineProcessus.allCases) { o in
                    let n = parOrigine[o] ?? 0
                    if n > 0 {
                        Button {
                            origine = (origine == o) ? nil : o
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: o.symbole).font(.caption2)
                                Text(o.titre).font(.caption)
                                Text("\(n)").font(.caption.monospacedDigit().weight(.semibold))
                            }
                            .padding(.horizontal, 9).padding(.vertical, 5)
                            .background(origine == o ? Color.accentColor.opacity(0.18) : Color.secondary.opacity(0.10),
                                        in: .capsule)
                            .foregroundStyle(o.àRegarder ? Color.orange : Color.primary)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(.vertical, 4)
    }

    private var sousTitre: String {
        let moi = vue.sousMonCompte
        let g = groupé ? String(localized: "\(groupes.count) groupes, ", comment: "Début du sous titre des processus, accordé au pluriel par le catalogue") : ""
        return String(localized: "\(g)\(tous.count) processus au total, \(moi) sous ton compte, relu en \(duréeMs) ms", comment: "Texte de Vigyl")
    }

    /// L'aveu, obligatoire : ce que Vigyl ne lit pas doit se voir, sinon un vide passe pour un « rien
    /// à signaler » (D5).
    private var piedDePage: some View {
        let illisibles = vue.illisibles
        return VStack(alignment: .leading, spacing: 4) {
            Text("Lu par sysctl, sans aucun privilège, toutes les \(Int(Self.cadence.components.seconds)) secondes, et rien du tout quand tu n'es pas sur cette page.")
            if illisibles > 0 {
                Label("\(illisibles) processus dont Vigyl ne peut PAS lire la ligne de commande : ils tournent sous un autre compte, souvent root. Leur place dans l'arbre, elle, reste visible.",
                      systemImage: "eye.slash")
            }
            Text("La durée à droite est l'âge du processus, depuis quand il tourne sans interruption. Le processeur et la mémoire sont dans les onglets du même nom.")
            Text("Un processus n'est pas dangereux en soi. La question est qui l'a lancé : déplie une ligne pour voir sa lignée, ou clic droit pour demander une explication.")
        }
        .font(.caption).foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
    }
}

private struct LigneProcessus: View {
    let processus: ProcessusVu
    let lignée: [ProcessusVu]
    let maintenant: Date
    let déplié: Bool
    let bascule: () -> Void

    private var lisible: Bool { processus.arguments != nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Circle()
                    .fill(processus.uid == getuid() ? Color.secondary.opacity(0.35) : Color.orange.opacity(0.5))
                    .frame(width: 6, height: 6)
                VStack(alignment: .leading, spacing: 2) {
                    Text(processus.nom).font(.body.weight(.medium)).lineLimit(1)
                    // D71 : le nom d'abord, une phrase ensuite, l'identifiant en dernier. Le PID
                    // était le deuxième mot de chaque ligne, et c'était la chose la moins parlante
                    // de l'écran. Il est descendu d'un cran, il n'a pas disparu : il sert à coller
                    // dans un terminal.
                    Text(OrigineProcessus.de(processus.chemin).phraseCourte)
                        .font(.caption)
                        .foregroundStyle(OrigineProcessus.de(processus.chemin).àRegarder ? Color.orange : Color.secondary)
                        .lineLimit(1)
                    if lisible {
                        LienFichier(chemin: processus.chemin)
                    } else {
                        Text("ligne de commande non lisible, autre compte")
                            .font(.caption2).foregroundStyle(.tertiary)
                    }
                    Text("PID \(processus.pid)")
                        .font(.caption2.monospacedDigit()).foregroundStyle(.tertiary)
                }
                Spacer(minLength: 8)
                Text("lancé \(Relatif.texte(processus.naissance, depuis: maintenant))")
                    .font(.caption).foregroundStyle(.secondary)
                    .help("Depuis quand ce processus tourne sans interruption. Ce n'est PAS sa dernière activité : son temps processeur est dans l'onglet Processeur.")
                Button(action: bascule) {
                    Image(systemName: "chevron.right")
                        .rotationEffect(.degrees(déplié ? 90 : 0))
                        .font(.caption.weight(.semibold))
                }
                .buttonStyle(.plain).foregroundStyle(.tertiary)
                .accessibilityLabel(déplié ? String(localized: "Masquer la lignée", comment: "Texte de Vigyl") : String(localized: "Afficher la lignée", comment: "Texte de Vigyl"))
            }
            if déplié {
                VStack(alignment: .leading, spacing: 6) {
                    if lignée.isEmpty {
                        Text("Aucun parent vivant : celui qui l'a lancé est déjà mort.")
                            .font(.caption).foregroundStyle(.secondary)
                    } else {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Lancé par").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                            ForEach(Array(lignée.enumerated()), id: \.element.id) { rang, parent in
                                HStack(spacing: 6) {
                                    Text(String(repeating: "  ", count: rang) + "↳")
                                        .font(.caption.monospaced()).foregroundStyle(.tertiary)
                                    if parent.arguments == nil {
                                        Text("pid \(parent.pid), nom non lisible")
                                            .font(.caption).foregroundStyle(.tertiary)
                                    } else {
                                        LienFichier(chemin: parent.chemin, texte: "\(parent.nom) (\(parent.pid))",
                                                    police: .caption, couleur: .secondary)
                                    }
                                }
                            }
                        }
                    }
                    if let a = processus.arguments, a.count > 1 {
                        Text(a.joined(separator: " "))
                            .font(.system(.caption2, design: .monospaced))
                            .textSelection(.enabled)
                            .foregroundStyle(.secondary)
                            .lineLimit(6)
                    }
                    Text("uid \(processus.uid) · né \(processus.naissance.formatted(date: .omitted, time: .standard))")
                        .font(.caption2).foregroundStyle(.tertiary)
                }
                .padding(.leading, 16)
            }
        }
        .padding(.vertical, 3)
    }
}

/// LA COURBE DU BANDEAU CPU. Deux aires empilées, système en bas, utilisateur au dessus, comme le
/// Moniteur d'activité, sur une échelle fixe de 0 à 100 % : une échelle qui suivrait le maximum
/// ferait d'un creux à 3 % une montagne. Dessinée d'un seul `Canvas` : 120 points toutes les 2
/// secondes ne justifient pas une vue par point.
struct CourbeCharge: View {
    let points: [ChargeGlobale]
    let capacité: Int
    let système: Color
    let utilisateur: Color

    var body: some View {
        Canvas { ctx, taille in
            // Le fond : un trait à 50 %, repère discret, et le cadre.
            var repère = Path()
            repère.move(to: CGPoint(x: 0, y: taille.height / 2))
            repère.addLine(to: CGPoint(x: taille.width, y: taille.height / 2))
            ctx.stroke(repère, with: .color(.secondary.opacity(0.15)), lineWidth: 1)
            guard points.count >= 2 else { return }
            // Les points s'alignent à DROITE : le plus récent est toujours au bord, et la courbe
            // entre par la droite au fil des relevés, au lieu de s'étirer.
            let pas = taille.width / CGFloat(max(capacité - 1, 1))
            let départ = taille.width - pas * CGFloat(points.count - 1)
            func y(_ v: Double) -> CGFloat { taille.height * (1 - CGFloat(min(max(v, 0), 100)) / 100) }
            func aire(_ haut: (ChargeGlobale) -> Double, _ bas: (ChargeGlobale) -> Double) -> Path {
                var p = Path()
                for (i, c) in points.enumerated() {
                    let pt = CGPoint(x: départ + pas * CGFloat(i), y: y(haut(c)))
                    i == 0 ? p.move(to: pt) : p.addLine(to: pt)
                }
                for (i, c) in points.enumerated().reversed() {
                    p.addLine(to: CGPoint(x: départ + pas * CGFloat(i), y: y(bas(c))))
                }
                p.closeSubpath()
                return p
            }
            ctx.fill(aire({ $0.système }, { _ in 0 }), with: .color(système.opacity(0.55)))
            ctx.fill(aire({ $0.système + $0.utilisateur }, { $0.système }), with: .color(utilisateur.opacity(0.55)))
        }
        .accessibilityLabel(Text("Courbe de charge du processeur"))
    }
}

/// Le bandeau du haut de l'onglet CPU, dans sa propre vue depuis le 25 septembre 2026 (voir
/// `VueProcessus.cadenceTableaux`).
struct BandeauCPU: View {
    let processus: Int
    @State private var historiqueCharge: [ChargeGlobale] = []
    @State private var compteursAvant: CompteursCPU?
    @State private var vigylAvant: ÉchantillonConso?
    @State private var vigylCPU: Double?


    /// Les chiffres de gauche sont ceux du bas du Moniteur d'activité ; Vigyl s'y ajoute elle même,
    /// mesurée comme les autres, parce qu'un moniteur doit dire ce qu'il coûte.
    var body: some View {
        let dernière = historiqueCharge.last
        let vigyl = vigylCPU
        return HStack(alignment: .center, spacing: 20) {
            VStack(alignment: .leading, spacing: 5) {
                ligneChiffre(String(localized: "Système", comment: "Bandeau CPU"), dernière.map { Self.pourcent($0.système) }, Self.couleurSystème)
                ligneChiffre(String(localized: "Utilisateur", comment: "Bandeau CPU"), dernière.map { Self.pourcent($0.utilisateur) }, Self.couleurUtilisateur)
                ligneChiffre(String(localized: "Repos", comment: "Bandeau CPU"), dernière.map { Self.pourcent($0.repos) }, .secondary)
            }
            .frame(width: 150)
            VStack(alignment: .leading, spacing: 5) {
                ligneChiffre(String(localized: "Processus", comment: "Bandeau CPU"), "\(processus)", .secondary)
                ligneChiffre(String(localized: "Vigyl lui-même", comment: "Bandeau CPU"), vigyl.map { Self.pourcent($0) }, .secondary)
            }
            .frame(width: 170)
            VStack(alignment: .leading, spacing: 4) {
                CourbeCharge(points: historiqueCharge, capacité: Self.pointsDHistorique,
                             système: Self.couleurSystème, utilisateur: Self.couleurUtilisateur)
                    .frame(height: 56)
                Text(historiqueCharge.isEmpty
                     ? String(localized: "Charge du processeur : premier relevé dans 2 secondes.", comment: "Bandeau CPU")
                     : String(localized: "Charge du processeur, 4 dernières minutes, un point toutes les 2 secondes.", comment: "Bandeau CPU"))
                    .font(.caption2).foregroundStyle(.tertiary)
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
        .surfaceDeCarte()
        .padding(.horizontal, 14).padding(.top, 10).padding(.bottom, 8)
        .explicableEnFond(.élémentInterface(clé: "capteur.processus"))
        // SA PROPRE BOUCLE, toutes les 2 secondes : deux lectures qui ne coûtent presque rien
        // (`host_statistics` et une passe sur le seul processus de Vigyl), et un redessin qui ne
        // touche que le bandeau, jamais les 1 100 lignes du tableau en dessous.
        .task {
            while !Task.isCancelled {
                let moi = getpid()
                let avant = vigylAvant
                let (compteurs, é) = await Task.detached(priority: .utility) {
                    (Consommation.compteursGlobaux(), Consommation.passeDirecte([moi], avant: avant))
                }.value
                guard !Task.isCancelled else { return }
                if let maintenant = compteurs {
                    if let a = compteursAvant, let c = Consommation.charge(avant: a, après: maintenant) {
                        var h = historiqueCharge
                        h.append(c)
                        if h.count > Self.pointsDHistorique { h.removeFirst(h.count - Self.pointsDHistorique) }
                        historiqueCharge = h
                    }
                    compteursAvant = maintenant
                }
                vigylAvant = é
                vigylCPU = é.valeurs[moi]?.cpu
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    private func ligneChiffre(_ nom: String, _ valeur: String?, _ teinte: Color) -> some View {
        HStack(spacing: 6) {
            Circle().fill(teinte).frame(width: 6, height: 6)
            Text(nom).font(.caption).foregroundStyle(.secondary)
            Spacer(minLength: 6)
            Text(verbatim: valeur ?? "…").font(.caption.monospacedDigit().weight(.medium))
        }
    }

    nonisolated private static func pourcent(_ v: Double) -> String {
        v.formatted(.number.precision(.fractionLength(1)).locale(Langue.locale)) + " %"
    }

    static let couleurSystème = Color.red.opacity(0.75)
    static let couleurUtilisateur = Color.blue.opacity(0.8)
    /// 120 points toutes les 2 secondes : 4 minutes, assez pour voir un pic passer et revenir.
    static let pointsDHistorique = 120
}
