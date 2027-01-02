//  BilanDuDisque.swift
//  Vigyl

import Foundation

nonisolated enum QuestionSurLeDisque {
    /// Ces mots suffisent, sur n'importe quelle page.
    private static let sûrs = ["disque", "stockage", "espace libre", "espace disque", "place libre", "de la place", "de place", "ma place", "giga",
                               "disk", "storage", "free space", "my space", "up space", "taking space", "takes space", "taking up"]
    /// Ceux là parlent aussi d'autre chose : ils ne comptent que sur la page Nettoyer.
    private static let selonLaPage = ["telecharg", "corbeille", "effacer", "supprimer", "liberer", "prend", "grossi", "download", "trash", "delete", "remove", "clean", "grew", "space", "place"]

    private static func plat(_ q: String) -> String { q.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil) }

    static func enEstUne(_ question: String, surNettoyer: Bool) -> Bool {
        let q = plat(question)
        if sûrs.contains(where: q.contains) { return true }
        if q.range(of: #"\d\s?(go|gb|to|tb)\b"#, options: .regularExpression) != nil { return true }
        return surNettoyer && selonLaPage.contains(where: q.contains)
    }

    /// « 3 jours », « a week », « un mois ». 7 jours quand rien n'est dit : ce que la courbe montre en premier. Le plus long gagne.
    static func jours(_ question: String) -> Int {
        let q = plat(question)
        var l: [Int] = []
        for (motif, unité) in [(#"(\d+)\s*(?:jours?|days?)"#, 1), (#"(\d+)\s*(?:semaines?|weeks?)"#, 7), (#"(\d+)\s*(?:mois|months?)"#, 30)] {
            guard let r = try? NSRegularExpression(pattern: motif) else { continue }
            for m in r.matches(in: q, range: NSRange(q.startIndex..., in: q)) { if let g = Range(m.range(at: 1), in: q), let n = Int(q[g]) { l.append(n * unité) } }
        }
        if l.isEmpty, q.contains("mois") || q.contains("month") { l.append(30) }
        // 90 : l'historique ne remonte pas plus loin.
        return min(90, max(1, l.max() ?? 7))
    }
}

nonisolated enum BilanDuDisque {
    struct Matière: Sendable {
        var points: [PointDuDisque]
        var écritures: [ÉcritureDuDisque]
        var poids: [String: UInt64]
        var seuls: [String: UInt64]
        var libre: Int64
        var total: Int64
        var brut: Int64
        var swap: UInt64
        var maintenant = Date()
    }

    enum Groupe: Hashable, Sendable { case compilations, caches, simulateurs, appareils, dossier(String), lieu(String) }

    static func groupe(_ lieu: String) -> Groupe {
        let m = NSHomeDirectory(), b = m + "/Library"
        func sous(_ p: String) -> Bool { lieu.hasPrefix(p + "/") }
        if sous(b + "/Developer/Xcode/DerivedData") { return .compilations }
        if sous(b + "/Developer/CoreSimulator") || lieu == b + "/Developer/Xcode/UserData/Previews" { return .simulateurs }
        if sous(b + "/Developer/Xcode"), lieu.contains(" DeviceSupport/") { return .appareils }
        if sous(b + "/Caches") || sous(m + "/.cache") { return .caches }
        for d in [m + "/Desktop", m + "/Documents"] where sous(d) {
            // « Bureau/torrent/Film/. » compte dans « Bureau/torrent » ; « Bureau/. » reste le Bureau.
            let premier = lieu.dropFirst(d.count + 1).split(separator: "/").first.map(String.init) ?? "."
            return .dossier(premier == "." ? d : d + "/" + premier)
        }
        return .lieu(lieu)
    }

    static func titre(_ g: Groupe) -> String {
        switch g {
        case .compilations: String(localized: "Compilations d'Xcode", comment: "Bilan du disque, un groupe")
        case .caches: String(localized: "Caches des apps", comment: "Bilan du disque, un groupe")
        case .simulateurs: String(localized: "Simulateurs et aperçus d'Xcode", comment: "Bilan du disque, un groupe")
        case .appareils: String(localized: "Fichiers d'iPhone et d'iPad copiés par Xcode", comment: "Bilan du disque, un groupe")
        case .dossier(let d): "`\(LieuxDuDisque.court(d))`"
        // Un chemin entre accents graves se clique dans l'assistant ; un nom reste un nom.
        case .lieu(let l): { let n = LieuxDuDisque.nom(l).titre; return n.hasPrefix("~") || n.hasPrefix("/") ? "`\(n)`" : n }()
        }
    }
    private static func ligne(_ g: Groupe, _ v: String) -> String { "- " + String(localized: "\(titre(g)) : \(v)", comment: "Bilan du disque, une ligne : un nom, puis sa taille") }

    /// Ni portefeuille, ni clé, ni mot de passe : ces dossiers ne sont jamais proposés, et leur nom ne part pas non plus.
    static func àTaire(_ chemin: String) -> Bool {
        RèglesDeNettoyage.cheminSensible(chemin, maison: NSHomeDirectory()) || RèglesDeNettoyage.estSensible((chemin as NSString).lastPathComponent)
    }

    private static func o(_ n: some BinaryInteger) -> String { Octets.lisible(Int(clamping: n)) }

    /// 10 Go : en dessous, une heure de compilation suffit à l'expliquer.
    static let chute: Int64 = 10 * 1_000_000_000

    static func chutes(_ m: Matière, depuis: Date) -> [(début: Date, fin: Date, octets: Int64, revenue: Bool, brutStable: Bool?)] {
        // Le moment présent compte : une chute déjà revenue depuis le dernier point n'en est plus une. Vu le 2 janvier 2027, 127 Go au dernier
        // point, 206 à l'instant de la question, et la place vraiment vide à 119 dans les deux cas.
        let p = m.points.filter { $0.date >= depuis } + [PointDuDisque(date: m.maintenant, libre: m.libre, brut: m.brut)]
        guard p.count > 1 else { return [] }
        var l: [(Date, Date, Int64, Bool, Bool?)] = []
        for (a, b) in zip(p, p.dropFirst()) where a.libre - b.libre >= chute {
            let perdu = a.libre - b.libre
            let écrit = m.écritures.filter { $0.début <= b.date && $0.fin >= a.date }.reduce(Int64(0)) { $0 + réel($1, m.seuls) }
            guard écrit * 2 < perdu else { continue }
            let revenue = p.contains { $0.date > b.date && $0.date <= b.date.addingTimeInterval(10_800) && $0.libre >= a.libre - perdu / 3 }
            let stable: Bool? = if let x = a.brut, let y = b.brut { x - y < perdu / 2 } else { nil }
            l.append((a.date, b.date, perdu, revenue, stable))
        }
        return l
    }

    /// Ce qu'une écriture a vraiment pris : une copie APFS affiche toute sa taille et n'en occupe presque rien.
    static func réel(_ e: ÉcritureDuDisque, _ seuls: [String: UInt64]) -> Int64 {
        guard e.octets > 0, let s = seuls[e.lieu] else { return e.octets }
        return min(e.octets, Int64(clamping: s))
    }

    static func écris(_ m: Matière, jours: Int) -> String {
        let depuis = m.maintenant.addingTimeInterval(-Double(jours) * 86_400)
        let jourEtHeure = Date.FormatStyle.dateTime.day().month().hour().minute().locale(Langue.locale), heure = Date.FormatStyle.dateTime.hour().minute().locale(Langue.locale)
        var t: [String] = []

        // 1. LA PLACE
        t.append("**" + String(localized: "La place aujourd'hui", comment: "Bilan du disque, titre") + "**")
        t.append("- " + String(localized: "\(o(m.libre)) libres sur \(o(m.total)), le chiffre du Finder.", comment: "Bilan du disque ; deux tailles"))
        if m.libre - m.brut >= 1_000_000_000 {
            t.append("- " + String(localized: "Vraiment vides : \(o(m.brut)). Le reste est ce que macOS pense pouvoir effacer tout seul.", comment: "Bilan du disque ; une taille"))
        }
        if let avant = m.points.first(where: { $0.date >= depuis }), m.maintenant.timeIntervalSince(avant.date) > 3_600 {
            let é = m.libre - avant.libre
            t.append("- " + (é < 0 ? String(localized: "Le \(avant.date.formatted(jourEtHeure)) : \(o(avant.libre)) libres. Tu as \(o(-é)) de moins.", comment: "Bilan du disque ; une date, deux tailles")
                                  : String(localized: "Le \(avant.date.formatted(jourEtHeure)) : \(o(avant.libre)) libres. Tu as \(o(é)) de plus.", comment: "Bilan du disque ; une date, deux tailles")))
        }
        let c = chutes(m, depuis: depuis), restées = c.filter { !$0.revenue }, revenues = c.filter(\.revenue)
        for x in restées.suffix(3) {
            t.append("- " + String(localized: "Le \(x.début.formatted(jourEtHeure)), \(o(x.octets)) de moins d'un coup, avant \(x.fin.formatted(heure)), et aucun fichier ajouté ne l'explique.", comment: "Bilan du disque ; une date, une taille, une heure")
                     + (x.brutStable == true ? " " + String(localized: "La place vraiment vide n'a pas bougé : c'est l'estimation de macOS qui a changé.", comment: "Bilan du disque") : ""))
        }
        if !revenues.isEmpty { t.append("- " + String(localized: "Chutes de plus de 10 Go revenues toutes seules en moins de 3 heures : \(revenues.count). Aucun fichier ne les explique non plus.", comment: "Bilan du disque ; un nombre")) }

        // 2. CE QUI S'EST AJOUTÉ
        var ajouts: [Groupe: (net: Int64, fichiers: [LieuxDuDisque.Nouveau])] = [:]
        var copies: [(String, Int64, UInt64)] = []
        var parLieu: [String: Int64] = [:]
        for e in m.écritures where e.fin >= depuis && e.lieu != LieuxDuDisque.swap && !àTaire(e.lieu) {
            let g = groupe(e.lieu), r = réel(e, m.seuls)
            parLieu[e.lieu, default: 0] += r
            if ajouts[g] == nil { ajouts[g] = (0, []) }
            if e.octets > 0 { ajouts[g]?.fichiers += e.nouveaux.filter { !àTaire($0.chemin) } }
            if let s = m.seuls[e.lieu], e.octets >= 5_000_000_000, r * 2 < e.octets { copies.append((e.lieu, e.octets, s)) }
        }
        // Plusieurs pesées du même dossier de copies : jamais plus, au total, que ce qu'il occupe vraiment.
        for (l, n) in parLieu { ajouts[groupe(l)]?.net += m.seuls[l].map { min(n, Int64(clamping: $0)) } ?? n }
        let triés = ajouts.filter { $0.value.net >= 300_000_000 }.sorted { $0.value.net > $1.value.net }
        if !triés.isEmpty {
            t.append("")
            t.append("**" + String(localized: "Ajouté en \(jours) jours, moins ce qui a été effacé", comment: "Bilan du disque, titre ; un nombre de jours") + "**")
            for (g, v) in triés.prefix(10) {
                // Le même fichier revient dans plusieurs pesées : une fois suffit. Seulement ceux qui sont encore là.
                var vus = Set<String>()
                let f = v.fichiers.sorted { $0.octets > $1.octets }.filter { $0.octets >= 300_000_000 && vus.insert($0.chemin).inserted && FileManager.default.fileExists(atPath: $0.chemin) }.prefix(3)
                t.append(ligne(g, "+\(o(v.net))") + (f.isEmpty ? "" : " (" + f.map { "\(($0.chemin as NSString).lastPathComponent), \(o($0.octets))" }.joined(separator: " ; ") + ")"))
            }
        }
        for (l, affiché, vrai) in copies.sorted(by: { $0.1 > $1.1 }).prefix(2) {
            t.append("- " + String(localized: "\(titre(.lieu(l))) a grossi de \(o(affiché)), mais ce sont surtout des copies qui partagent la place des originaux : il n'occupe que \(o(vrai)).", comment: "Bilan du disque ; un nom, deux tailles"))
        }

        // 3. CE QUI PREND LE PLUS
        var lourds: [Groupe: UInt64] = [:]
        let corbeille = NSHomeDirectory() + "/.Trash"
        for (l, n) in m.poids where l != corbeille && !àTaire(l) { lourds[groupe(l), default: 0] += n }
        let gros = lourds.filter { $0.value >= 5_000_000_000 }.sorted { $0.value > $1.value }
        if !gros.isEmpty {
            t.append("")
            t.append("**" + String(localized: "Ce qui prend le plus de place", comment: "Bilan du disque, titre") + "**")
            for (g, n) in gros.prefix(12) {
                var fin = ""
                if case .lieu(let l) = g, l.hasSuffix(".app"), let d = AnalyseDeNettoyage.dernièreOuverture(l) {
                    let j = Int(m.maintenant.timeIntervalSince(d) / 86_400)
                    if j >= 30 { fin = ", " + String(localized: "pas ouverte depuis \(j) jours", comment: "Bilan du disque, une app ; un nombre de jours") }
                }
                t.append(ligne(g, "\(o(n))\(fin)"))
            }
        }

        // 4. CE QUI PEUT PARTIR, et ce que ça rendrait
        t.append("")
        let titreDuReste = "**" + String(localized: "Ce que tu peux récupérer", comment: "Bilan du disque, titre") + "**"
        t.append(titreDuReste)
        if m.swap >= 1_000_000_000 { t.append("- " + String(localized: "Redémarrer le Mac : \(o(m.swap)). C'est la mémoire débordée sur le disque, rien n'est perdu.", comment: "Bilan du disque ; une taille")) }
        if let affiché = m.poids[corbeille], affiché >= 100_000_000 {
            if let vrai = m.seuls[corbeille] {
                t.append("- " + String(localized: "Vider la corbeille : \(o(min(vrai, affiché))) environ, pour \(o(affiché)) affichés.", comment: "Bilan du disque ; deux tailles"))
            } else {
                t.append("- " + String(localized: "Vider la corbeille : \(o(affiché)) au plus. Vigyl n'a pas encore mesuré ce que ça rendrait vraiment.", comment: "Bilan du disque ; une taille"))
            }
        }
        func refait(_ g: Groupe, _ texte: (String) -> String) { if let n = lourds[g], n >= 1_000_000_000 { t.append("- " + texte(o(n))) } }
        refait(.compilations) { String(localized: "Compilations d'Xcode : \($0) au plus, dans Nettoyer, Développement. Xcode les refait, la prochaine compilation sera plus longue.", comment: "Bilan du disque ; une taille") }
        refait(.simulateurs) { String(localized: "Simulateurs et aperçus : \($0) au plus, au même endroit. Les apps et les données d'essai dedans sont perdues.", comment: "Bilan du disque ; une taille") }
        refait(.appareils) { String(localized: "Fichiers d'iPhone et d'iPad : \($0) au plus. Xcode les recopie quand tu rebranches l'appareil.", comment: "Bilan du disque ; une taille") }
        refait(.caches) { String(localized: "Caches des apps : \($0) au plus, dans Nettoyer, Restes et caches. Les apps les refont.", comment: "Bilan du disque ; une taille") }
        // Ce qui est à lui : montré, jamais conseillé.
        let àLui = gros.filter { g, _ in
            switch g {
            case .dossier: true
            case .lieu(let l): l.hasPrefix("/Applications/") || LieuxDuDisque.nom(l).genre == .àEmm
            default: false
            }
        }.prefix(4)
        if !àLui.isEmpty {
            t.append("- " + String(localized: "À toi de voir, Vigyl ne sait pas si tu en as besoin : \(àLui.map { "\(titre($0.key)) (\(o($0.value)))" }.joined(separator: ", ")).", comment: "Bilan du disque ; une liste de dossiers et de tailles"))
        }
        if t.last == titreDuReste { t.removeLast(2) }   // rien à proposer : pas de titre sur du vide
        return t.joined(separator: "\n")
    }
}

// MARK: - L'état du Mac, pour les autres questions

@MainActor enum ÉtatDuMac {
    /// Une douzaine de lignes, environ 250 jetons : assez pour « est-ce que mon Mac va bien ? », trop peu pour peser sur les autres questions.
    static func fiche(_ vigie: Vigie) async -> String? {
        await vigie.diagnostique(alertes: vigie.alertesGraves.map(\.titre), àDécider: vigie.nombreÀTrancher)
        guard let d = vigie.dernierDiagnostic else { return nil }
        func g(_ n: UInt64) -> String { Octets.mémoire(Int(clamping: n)) }
        var l = [String(localized: "État de ce Mac, mesuré par Vigyl à l'instant. Sers t'en seulement si la question s'y rapporte :", comment: "Fiche envoyée au modèle")]
        func fait(_ c: String, _ v: String?) { if let v { l.append("- \(c) : \(v)") } }
        fait(String(localized: "Alertes graves", comment: "Fiche envoyée au modèle"), d.alertes.isEmpty ? String(localized: "aucune", comment: "Fiche envoyée au modèle, alertes") : d.alertes.prefix(3).joined(separator: " ; "))
        fait(String(localized: "Changements qui attendent ton avis", comment: "Fiche envoyée au modèle"), "\(d.àDécider)")
        fait(String(localized: "Mémoire disponible", comment: "Fiche envoyée au modèle"), d.disponible.map(g))
        fait(String(localized: "Pression de la mémoire", comment: "Fiche envoyée au modèle"), d.pressionPourCent.map { "\($0) %" })
        fait(String(localized: "Mémoire débordée sur le disque", comment: "Fiche envoyée au modèle"), d.swap.map(g))
        fait(String(localized: "Ce qui prend le plus de mémoire", comment: "Fiche envoyée au modèle"), d.groupes.isEmpty ? nil : d.groupes.prefix(4).map { "\($0.nom) \(g($0.octets))" }.joined(separator: ", "))
        fait(String(localized: "Ce qui prend le plus de processeur", comment: "Fiche envoyée au modèle"), d.parProcesseur.isEmpty ? nil : d.parProcesseur.prefix(4).map { "\($0.nom) \(Int($0.cpu.rounded())) %" }.joined(separator: ", "))
        fait(String(localized: "Chaleur", comment: "Fiche envoyée au modèle"), d.chaud ? String(localized: "macOS ralentit le Mac pour le refroidir", comment: "Fiche envoyée au modèle") : String(localized: "normale", comment: "Fiche envoyée au modèle, chaleur"))
        fait(String(localized: "Place libre sur le disque", comment: "Fiche envoyée au modèle"), JournalDuDisque.partagé.points.last.map { Octets.lisible(Int(clamping: $0.libre)) })
        fait(String(localized: "Page ouverte dans Vigyl", comment: "Fiche envoyée au modèle"), vigie.rubriqueAffichée.isEmpty ? nil : vigie.rubriqueAffichée)
        return l.joined(separator: "\n")
    }
}
