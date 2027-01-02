//  JournalDuDisque.swift
//  Vigyl
//
//  COMMENT, SANS COÛTER : macOS dit quels DOSSIERS ont changé (FSEvents, sans aucun privilège), même pendant
//  que Vigyl était fermé. Vigyl note leurs noms et ne pèse rien tant que la place libre n'a pas bougé.
//  Quand elle bouge, elle pèse ces dossiers là, et eux seuls, et compare à la pesée d'avant.
//
//  Il n'ouvre aucun fichier : des tailles, des dates, des noms. Tout reste sur ce Mac.

import AppKit
import CoreServices
import Foundation
import Observation

/// Le nom d'une app d'après son identifiant, gardé : LaunchServices lit le disque.
nonisolated enum NSWorkspaceNoms {
    private static let verrou = NSLock()
    nonisolated(unsafe) private static var connus: [String: String?] = [:]
    static func nom(de id: String) -> String? {
        verrou.lock(); defer { verrou.unlock() }
        if let n = connus[id] { return n }
        let n = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id).map { ($0.lastPathComponent as NSString).deletingPathExtension }
        connus[id] = n
        return n
    }
}

nonisolated struct PointDuDisque: Codable, Sendable, Hashable, Identifiable {
    let date: Date
    let libre: Int64
    var brut: Int64? = nil
    var id: Date { date }
}

nonisolated struct ÉcritureDuDisque: Codable, Sendable, Identifiable, Hashable {
    enum Origine: String, Codable, Sendable {
        /// Vue pendant que Vigyl tournait.
        case vue
        /// Vigyl était fermé : l'heure exacte n'est pas connue, seulement l'intervalle.
        case absence
        /// Avant le premier relevé : racontée d'après la date de naissance des fichiers encore là.
        case dates
    }
    var id = UUID()
    let lieu: String
    var début: Date
    var fin: Date
    /// Négatif : de la place rendue.
    var octets: Int64
    var nouveaux: [LieuxDuDisque.Nouveau] = []
    let origine: Origine
}

// MARK: - Les dossiers qui changent

/// FSEvents par dossier, sans le détail des fichiers : une compilation en annonçait des dizaines de milliers.
nonisolated final class DossiersChangés: @unchecked Sendable {
    private var flux: FSEventStreamRef?
    private let file = DispatchQueue(label: "com.emm.Vigyl.disque", qos: .utility)
    private let règles: [(dossier: String, niveaux: Int)]
    private let verrou = NSLock()
    private var lieux = Set<String>()
    private var entiers = Set<String>()
    private var toutRelire = false

    init(_ r: [(dossier: String, niveaux: Int)]) { règles = r }

    /// 15 s de regroupement : la pesée attend de toute façon que la place se stabilise.
    func démarre(_ racines: [String], depuis: UInt64?) -> Bool {
        var contexte = FSEventStreamContext(version: 0, info: Unmanaged.passUnretained(self).toOpaque(), retain: nil, release: nil, copyDescription: nil)
        let rappel: FSEventStreamCallback = { _, info, nombre, bruts, drapeaux, _ in
            guard let info, nombre > 0 else { return }
            let moi = Unmanaged<DossiersChangés>.fromOpaque(info).takeUnretainedValue()
            let chemins = Unmanaged<CFArray>.fromOpaque(bruts).takeUnretainedValue() as NSArray
            moi.reçois(chemins, Array(UnsafeBufferPointer(start: drapeaux, count: nombre)))
        }
        guard let f = FSEventStreamCreate(nil, rappel, &contexte, racines as CFArray, depuis ?? FSEventStreamEventId(kFSEventStreamEventIdSinceNow), 15,
                                          FSEventStreamCreateFlags(kFSEventStreamCreateFlagUseCFTypes)) else { return false }
        FSEventStreamSetDispatchQueue(f, file)
        guard FSEventStreamStart(f) else { FSEventStreamInvalidate(f); FSEventStreamRelease(f); return false }
        flux = f
        return true
    }

    private func reçois(_ chemins: NSArray, _ drapeaux: [FSEventStreamEventFlags]) {
        verrou.lock(); defer { verrou.unlock() }
        var dernier = "", dernierLieu: String?
        for (i, c) in chemins.enumerated() {
            guard let c = c as? String, i < drapeaux.count else { continue }
            let d = Int(drapeaux[i])
            if d & kFSEventStreamEventFlagEventIdsWrapped != 0 { toutRelire = true }
            if d & kFSEventStreamEventFlagHistoryDone != 0 { continue }
            // Des milliers de dossiers voisins de suite : le même lieu ne se cherche qu'une fois.
            if dernier.isEmpty || !c.hasPrefix(dernier) {
                dernierLieu = LieuxDuDisque.lieu(de: c, règles)
                dernier = dernierLieu.map { $0.hasSuffix(LieuxDuDisque.posés) ? "" : $0 + "/" } ?? ""
            }
            guard let l = dernierLieu else { continue }
            // macOS a perdu le détail : tout ce qui est sous ce dossier se relit.
            if d & kFSEventStreamEventFlagMustScanSubDirs != 0, l.hasSuffix(LieuxDuDisque.posés) { entiers.insert(String(l.dropLast(LieuxDuDisque.posés.count))) }
            lieux.insert(l)
        }
    }

    /// Ce qui a changé depuis la dernière fois, et le repère où reprendre après une fermeture.
    func prends() -> (lieux: Set<String>, entiers: Set<String>, tout: Bool, repère: UInt64) {
        if let flux { FSEventStreamFlushSync(flux) }
        let repère = FSEventsGetCurrentEventId()
        verrou.lock(); defer { verrou.unlock() }
        let r = (lieux, entiers, toutRelire, repère)
        lieux = []; entiers = []; toutRelire = false
        return r
    }
    func rends(_ l: Set<String>) { verrou.lock(); lieux.formUnion(l); verrou.unlock() }
    var enAttente: Int { verrou.lock(); defer { verrou.unlock() }; return lieux.count }

    func arrête() {
        guard let f = flux else { return }
        FSEventStreamStop(f); FSEventStreamInvalidate(f); FSEventStreamRelease(f)
        flux = nil
    }
    deinit { arrête() }
}

// MARK: - Le suivi

actor SuiviDuDisque {
    struct Poids: Codable, Sendable { var repère: UInt64; var volume: String; var date: Date; var swap: UInt64; var poids: [String: UInt64]; var seuls: [String: UInt64]? = nil }
    struct Compte: Sendable { var lieux = 0; var fichiers = 0; var ms = 0; var écritures: [ÉcritureDuDisque] = [] }

    private let dossier: URL
    private let accès: Bool
    private let règles: [(dossier: String, niveaux: Int)]
    private let changés: DossiersChangés
    private(set) var poids: Poids?
    private(set) var points: [PointDuDisque] = []
    private(set) var écritures: [ÉcritureDuDisque] = []

    /// 50 Mo : en dessous, l'écart reste en réserve et s'ajoute au suivant, rien n'est perdu.
    static let seuil: Int64 = 50 * 1_000_000
    /// 90 jours : une saison, comme l'âge d'un fichier oublié.
    static let mémoire: TimeInterval = 90 * 86_400
    /// 7 jours racontés d'après les dates au premier relevé : plus loin, trop de fichiers sont déjà repartis.
    static let passé = 7

    init(dossier: URL) {
        self.dossier = dossier
        accès = AnalyseDeNettoyage.accèsCompletAuDisque()
        règles = LieuxDuDisque.règles(NSHomeDirectory(), accèsComplet: accès)
        changés = DossiersChangés(règles)
    }

    private func url(_ n: String) -> URL { dossier.appendingPathComponent(n) }

    func charge() throws {
        try FileManager.default.createDirectory(at: dossier, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let d = JSONDecoder(); d.dateDecodingStrategy = .millisecondsSince1970
        func lis<T: Decodable>(_ n: String, _ t: T.Type) throws -> T? {
            FileManager.default.fileExists(atPath: url(n).path) ? try d.decode(t, from: Data(contentsOf: url(n))) : nil
        }
        points = try lis("points.json", [PointDuDisque].self) ?? []
        écritures = try lis("ecritures.json", [ÉcritureDuDisque].self) ?? []
        poids = try lis("poids.json", Poids.self)
    }

    private func écris<T: Encodable>(_ n: String, _ v: T) throws {
        let e = JSONEncoder(); e.dateEncodingStrategy = .millisecondsSince1970
        try e.encode(v).write(to: url(n), options: .atomic)
    }

    /// Reprend où Vigyl s'était arrêté. Faux : macOS n'a pas gardé l'histoire, tout se repèse.
    func écoute() -> Bool {
        let repris = poids.map { $0.volume == Self.volume() } ?? false
        _ = changés.démarre(LieuxDuDisque.racines(règles), depuis: repris ? poids?.repère : nil)
        return repris
    }

    /// L'histoire des changements est propre à un disque : un autre disque, une autre histoire.
    private static func volume() -> String {
        var s = stat()
        guard stat(NSHomeDirectory(), &s) == 0, let u = FSEventsCopyUUIDForDevice(s.st_dev) else { return "" }
        return CFUUIDCreateString(nil, u) as String
    }

    static func libreBrut() -> Int64 {
        var s = statfs()
        return statfs(NSHomeDirectory(), &s) == 0 ? Int64(s.f_bavail) * Int64(s.f_bsize) : 0
    }
    /// Les fichiers de mémoire que macOS a créés sur le disque, pleins ou non.
    static func swap() -> UInt64 {
        var s = xsw_usage(), t = MemoryLayout<xsw_usage>.size
        return sysctlbyname("vm.swapusage", &s, &t, nil, 0) == 0 ? s.xsu_total : 0
    }

    // MARK: La courbe

    func note(_ libre: Int64, _ date: Date) throws {
        points.append(PointDuDisque(date: date, libre: libre, brut: Self.libreBrut()))
        // Au delà de 2 jours, un point par heure : 90 jours tiennent alors en 2 500 points.
        let récent = date.addingTimeInterval(-2 * 86_400), vieux = date.addingTimeInterval(-Self.mémoire)
        var heure = -1
        points = points.filter { p in
            guard p.date > vieux else { return false }
            guard p.date < récent else { return true }
            let h = Int(p.date.timeIntervalSince1970 / 3_600)
            defer { heure = h }
            return h != heure
        }
        try écris("points.json", points)
    }

    // MARK: Le premier relevé

    /// Pèse tout, une fois, et raconte les jours d'avant d'après la naissance des fichiers.
    func premierRelevé(_ avance: @escaping @Sendable (Int, Int) -> Void) async throws -> Compte {
        let h = ContinuousClock(), t = h.now, maintenant = Date()
        let repère = changés.prends().repère
        let tous = LieuxDuDisque.racines(règles).flatMap { LieuxDuDisque.tous(sous: $0, règles, accèsComplet: accès) }
        let depuis = Int(maintenant.timeIntervalSince1970) - Self.passé * 86_400
        let neuf = poids == nil && écritures.isEmpty
        var c = Compte(), p: [String: UInt64] = [:]
        for (l, m) in await Self.pèseTout(tous, depuis: depuis, avance) {
            guard let m else { continue }
            p[l] = m.octets
            c.lieux += 1; c.fichiers += m.fichiers
            guard neuf else { continue }
            let jours = Dictionary(grouping: m.parHeure) { Calendar.current.startOfDay(for: Date(timeIntervalSince1970: Double($0.key) * 3_600)) }
            for (jour, heures) in jours {
                let o = heures.reduce(UInt64(0)) { $0 + $1.value }
                // 300 Mo : le passé se raconte à grands traits, seules les vraies prises de place comptent.
                guard o >= 300 * 1_000_000, let a = heures.map(\.key).min(), let z = heures.map(\.key).max() else { continue }
                let nés = m.nouveaux.filter { n in
                    var s = stat()
                    return lstat(n.chemin, &s) == 0 && Calendar.current.startOfDay(for: Date(timeIntervalSince1970: Double(s.st_birthtimespec.tv_sec))) == jour
                }
                c.écritures.append(ÉcritureDuDisque(lieu: l, début: Date(timeIntervalSince1970: Double(a) * 3_600), fin: min(maintenant, Date(timeIntervalSince1970: Double(z + 1) * 3_600)),
                                                    octets: Int64(o), nouveaux: nés, origine: .dates))
            }
        }
        guard !Task.isCancelled else { return c }
        if neuf, Self.swap() >= UInt64(300 * 1_000_000) {
            // Le swap repart de zéro à chaque démarrage : tout ce qu'il occupe date de là.
            var b = timeval(), n = MemoryLayout<timeval>.size
            let démarrage = sysctlbyname("kern.boottime", &b, &n, nil, 0) == 0 ? Date(timeIntervalSince1970: Double(b.tv_sec)) : maintenant
            c.écritures.append(ÉcritureDuDisque(lieu: LieuxDuDisque.swap, début: démarrage, fin: maintenant, octets: Int64(Self.swap()), origine: .dates))
        }
        écritures += c.écritures
        poids = Poids(repère: repère, volume: Self.volume(), date: maintenant, swap: Self.swap(), poids: p, seuls: poids?.seuls)
        c.ms = Vigie.ms(h.now - t)
        try garde(maintenant)
        return c
    }

    // MARK: Une pesée

    func pèse(absence: Bool) async throws -> Compte {
        guard var connu = poids else { return Compte() }
        let h = ContinuousClock(), t = h.now, maintenant = Date()
        let pris = changés.prends()
        var à = pris.lieux
        if pris.tout { à.formUnion(connu.poids.keys) }
        for e in pris.entiers { à.formUnion(connu.poids.keys.filter { $0.hasPrefix(e + "/") }) }
        // UN DOSSIER QUI APPARAÎT OU DISPARAÎT se lit dans celui qui le contient.
        for l in à where l.hasSuffix(LieuxDuDisque.posés) {
            let d = String(l.dropLast(LieuxDuDisque.posés.count))
            à.formUnion(connu.poids.keys.filter { $0.hasPrefix(d + "/") && !FileManager.default.fileExists(atPath: $0) && $0 != l })
            for s in LieuxDuDisque.sousDossiers(d) {
                for n in LieuxDuDisque.tous(sous: s, règles, accèsComplet: accès) where connu.poids[n] == nil { à.insert(n) }
            }
        }
        if !accès { à = à.filter { !LieuxDuDisque.réservé($0, NSHomeDirectory()) } }
        var c = Compte()
        let depuis = Int(connu.date.timeIntervalSince1970)
        for (l, m) in await Self.pèseTout(Array(à), depuis: depuis, { _, _ in }) {
            c.lieux += 1; c.fichiers += m?.fichiers ?? 0
            let avant = Int64(connu.poids[l] ?? 0), après = Int64(m?.octets ?? 0), écart = après - avant
            if m == nil, connu.poids[l] == nil { continue }
            guard abs(écart) >= Self.seuil else {
                if connu.poids[l] == nil { connu.poids[l] = 0 }
                if m == nil { connu.poids[l] = nil }
                continue
            }
            connu.poids[l] = m == nil ? nil : UInt64(après)
            c.écritures.append(ÉcritureDuDisque(lieu: l, début: connu.date, fin: maintenant, octets: écart, nouveaux: écart > 0 ? m?.nouveaux ?? [] : [], origine: absence ? .absence : .vue))
        }
        if Task.isCancelled { changés.rends(pris.lieux); return Compte() }
        let swap = Self.swap(), s = Int64(swap) - Int64(connu.swap)
        if abs(s) >= Self.seuil {
            connu.swap = swap
            c.écritures.append(ÉcritureDuDisque(lieu: LieuxDuDisque.swap, début: connu.date, fin: maintenant, octets: s, origine: absence ? .absence : .vue))
        }
        for e in c.écritures { ajoute(e) }
        connu.repère = pris.repère
        connu.date = maintenant
        poids = connu
        c.ms = Vigie.ms(h.now - t)
        // Un gros dossier vient de changer : sa vraie taille d'avant ne vaut plus rien.
        for e in c.écritures where abs(e.octets) >= Self.grosse { poids?.seuls?[e.lieu] = nil }
        try garde(maintenant)
        return c
    }

    /// 5 Go : mesurer la vraie place coûte une question par fichier, seules les grosses lignes la méritent.
    static let grosse: Int64 = 5 * 1_000_000_000

    /// Disparus ou fermés à la lecture : pas redemandés chaque minute, seulement au prochain lancement.
    private var illisibles: Set<String> = []

    /// UN gros dossier dont la vraie place n'est pas connue, un par minute au plus. Faux : il n'en reste pas.
    func mesureUnSeul() async throws -> Bool {
        guard let p = poids else { return false }
        let récent = Date().addingTimeInterval(-30 * 86_400)
        guard let l = écritures.first(where: { $0.octets >= Self.grosse && $0.fin >= récent && $0.lieu != LieuxDuDisque.swap && p.seuls?[$0.lieu] == nil && !illisibles.contains($0.lieu) && (p.poids[$0.lieu] ?? 0) >= UInt64(Self.grosse) })?.lieu else { return false }
        guard let s = await Task.detached(priority: .utility, operation: { LieuxDuDisque.seul(l) }).value else { illisibles.insert(l); return false }
        var seuls = poids?.seuls ?? [:]
        seuls[l] = s
        poids?.seuls = seuls
        try garde(Date())
        return true
    }

    /// Une compilation d'une heure est UNE ligne : le même lieu, dans le même sens, à moins d'une heure.
    private func ajoute(_ e: ÉcritureDuDisque) {
        if e.origine == .vue, let i = écritures.lastIndex(where: { $0.lieu == e.lieu && $0.origine == .vue }),
           (écritures[i].octets > 0) == (e.octets > 0), e.début.timeIntervalSince(écritures[i].fin) < 3_600,
           Calendar.current.isDate(écritures[i].début, inSameDayAs: e.fin) {
            écritures[i].octets += e.octets
            écritures[i].fin = e.fin
            let tous = Dictionary((écritures[i].nouveaux + e.nouveaux).map { ($0.chemin, $0) }, uniquingKeysWith: { $1 }).values
            écritures[i].nouveaux = Array(tous.sorted { $0.octets > $1.octets }.prefix(3))
        } else { écritures.append(e) }
    }

    private func garde(_ maintenant: Date) throws {
        écritures.removeAll { $0.fin < maintenant.addingTimeInterval(-Self.mémoire) }
        try écris("ecritures.json", écritures)
        if let poids { try écris("poids.json", poids) }
    }

    private static func pèseTout(_ lieux: [String], depuis: Int, _ avance: @escaping @Sendable (Int, Int) -> Void) async -> [(String, LieuxDuDisque.Pesée?)] {
        await withTaskGroup(of: (String, LieuxDuDisque.Pesée?).self) { g in
            var reste = lieux[...], faits: [(String, LieuxDuDisque.Pesée?)] = []
            for _ in 0..<3 { if let l = reste.popFirst() { g.addTask(priority: .utility) { (l, LieuxDuDisque.pèse(l, depuis: depuis)) } } }
            while let r = await g.next() {
                faits.append(r)
                if faits.count % 20 == 0 { avance(faits.count, lieux.count) }
                if !Task.isCancelled, let l = reste.popFirst() { g.addTask(priority: .utility) { (l, LieuxDuDisque.pèse(l, depuis: depuis)) } }
            }
            return faits
        }
    }

    var enAttente: Int { changés.enAttente }
}

// MARK: - L'état montré

@MainActor @Observable
final class JournalDuDisque {
    static let partagé = JournalDuDisque()

    private(set) var points: [PointDuDisque] = []
    private(set) var écritures: [ÉcritureDuDisque] = []
    /// Le poids de chaque dossier suivi, à la dernière pesée, et la vraie place des plus gros.
    private(set) var poids: [String: UInt64] = [:]
    private(set) var seuls: [String: UInt64] = [:]
    /// Le premier relevé en cours : faits et à faire.
    private(set) var avance: (Int, Int)?
    private(set) var panne: String?
    /// La date du premier relevé : avant, tout est raconté d'après les dates.
    var suiviDepuis: Date? { points.first?.date }

    var seuilDAlerte: Int { didSet { UserDefaults.standard.set(seuilDAlerte, forKey: "disqueSeuilDAlerte") } }
    static let seuils = [0, 10, 20, 50]
    private var dernièreAlerte: Date? { didSet { UserDefaults.standard.set(dernièreAlerte, forKey: "disqueDernièreAlerte") } }

    @ObservationIgnored private var tâche: Task<Void, Never>?
    #if DEBUG
    /// Le Mac des captures : ses fichiers n'existent pas, leur état se donne au lieu de se lire.
    fileprivate(set) var étatsFictifs: [UUID: LieuxDuDisque.État]?
    #endif

    init() {
        seuilDAlerte = UserDefaults.standard.object(forKey: "disqueSeuilDAlerte") as? Int ?? 20
        dernièreAlerte = UserDefaults.standard.object(forKey: "disqueDernièreAlerte") as? Date
    }

    /// La place perdue depuis un moment ; nil tant que la courbe ne remonte pas jusque là.
    func perdu(depuis s: TimeInterval, libre: Int64) -> Int64? {
        let t = Date().addingTimeInterval(-s)
        guard let premier = points.first, premier.date <= t.addingTimeInterval(1_800), let p = points.last(where: { $0.date <= t }) ?? points.first else { return nil }
        return p.libre - libre
    }

    // MARK: Le bilan pour l'assistant

    static let attente: Duration = .seconds(15)

    func bilan(jours: Int) async -> String {
        let corbeille = NSHomeDirectory() + "/.Trash"
        let (p, e, k) = (points, écritures, poids)
        var s = seuls
        #if DEBUG
        let fictif = étatsFictifs != nil
        #else
        let fictif = false
        #endif
        if !fictif, s[corbeille] == nil, (k[corbeille] ?? 0) >= 100_000_000 {
            s[corbeille] = await Task.detached(priority: .userInitiated) { LieuxDuDisque.seul(corbeille, jusque: .now + Self.attente) }.value
            if let v = s[corbeille] { seuls[corbeille] = v }
        }
        return await Task.detached(priority: .userInitiated) { [s] in
            let d = CatalogueMénage.disques().first(where: \.interne)
            return BilanDuDisque.écris(.init(points: p, écritures: e, poids: k, seuls: s, libre: fictif ? p.last?.libre ?? 0 : d?.libre ?? p.last?.libre ?? 0, total: d?.total ?? 0,
                                             brut: fictif ? p.last?.libre ?? 0 : SuiviDuDisque.libreBrut(), swap: fictif ? 0 : SuiviDuDisque.swap()), jours: jours)
        }.value
    }

    // MARK: La boucle

    /// Une minute entre deux regards sur la place libre : une seule question au système de fichiers.
    static let regard: Duration = .seconds(60)
    /// 500 Mo d'écart déclenchent une pesée ; sinon une par heure, pour ce qui s'écrit et s'efface à la fois.
    static let écart: Int64 = 500 * 1_000_000
    static func repos(_ ms: Int) -> TimeInterval { max(300, Double(ms) * 0.06) }

    func démarre(dossier: URL, trace: @escaping @MainActor (String) -> Void, prévient: @escaping @MainActor (Int64, [ÉcritureDuDisque]) -> Void) {
        guard tâche == nil else { return }
        let suivi = SuiviDuDisque(dossier: dossier)
        tâche = Task(priority: .utility) { [weak self] in
            do { try await suivi.charge() } catch {
                // Illisible : rien n'est écrit par dessus, et la page le dit.
                self?.panne = String(describing: error)
                trace(String(localized: "journal du disque illisible, laissé intact : \(String(describing: error))", comment: "Trace de la rubrique Ménage"))
                return
            }
            await self?.relis(suivi)
            let repris = await suivi.écoute()
            var premier = await suivi.poids == nil || !repris
            var absence = !premier
            var brut = SuiviDuDisque.libreBrut(), minute = brut, pesée = await suivi.poids?.date ?? .distantPast, attente: Date?
            var coût = UserDefaults.standard.integer(forKey: "disqueCoûtDeLaPesée") { didSet { UserDefaults.standard.set(coût, forKey: "disqueCoûtDeLaPesée") } }
            // 90 s après le lancement : le démarrage des capteurs passe d'abord.
            try? await Task.sleep(for: .seconds(90))
            while !Task.isCancelled {
                guard let self else { return }
                let ici = SuiviDuDisque.libreBrut(), maintenant = Date()
                do {
                    if let d = await Task.detached(priority: .utility, operation: { CatalogueMénage.disques().first(where: \.interne) }).value,
                       self.points.last.map({ abs($0.libre - d.libre) >= Self.écart / 5 && maintenant.timeIntervalSince($0.date) >= 600 || maintenant.timeIntervalSince($0.date) >= 3_600 }) ?? true {
                        try await suivi.note(d.libre, maintenant)
                    }
                    if premier {
                        self.avance = (0, 0)
                        let c = try await suivi.premierRelevé { a, b in Task { @MainActor in if self.avance != nil { self.avance = (a, b) } } }
                        self.avance = nil
                        premier = false; absence = false; pesée = Date(); brut = SuiviDuDisque.libreBrut()
                        trace(String(localized: "journal du disque, premier relevé : \(c.lieux) dossiers, \(c.fichiers) fichiers, \(c.écritures.count) écritures racontées d'après les dates, en \(c.ms) ms", comment: "Trace de la rubrique Ménage"))
                    } else if await suivi.enAttente > 0 || absence {
                        let bouge = abs(ici - brut) >= Self.écart, assez = maintenant.timeIntervalSince(pesée) >= Self.repos(coût)
                        let calme = abs(ici - minute) < Self.écart / 5
                        if bouge, assez, attente == nil { attente = maintenant }
                        // La place bouge encore : on attend qu'elle se pose, 10 minutes au plus.
                        let mûr = attente.map { calme || maintenant.timeIntervalSince($0) >= 600 } ?? false
                        if mûr || maintenant.timeIntervalSince(pesée) >= 3_600 {
                            let c = try await suivi.pèse(absence: absence)
                            absence = false; attente = nil; pesée = Date(); coût = c.ms; brut = SuiviDuDisque.libreBrut()
                            let pris = c.écritures.filter { $0.octets > 0 }.reduce(0) { $0 + $1.octets }, rendu = c.écritures.filter { $0.octets < 0 }.reduce(0) { $0 - $1.octets }
                            trace(String(localized: "journal du disque : \(c.lieux) dossiers repesés, \(c.fichiers) fichiers, \(Octets.lisible(Int(clamping: pris))) pris, \(Octets.lisible(Int(clamping: rendu))) rendus, en \(c.ms) ms", comment: "Trace de la rubrique Ménage"))
                        }
                    }
                    self.panne = nil
                } catch {
                    self.avance = nil
                    self.panne = String(describing: error)
                    trace(String(localized: "journal du disque, ÉCHEC : \(String(describing: error))", comment: "Trace de la rubrique Ménage"))
                }
                if !premier {
                    do { if try await suivi.mesureUnSeul() { trace(String(localized: "journal du disque : vraie place d'un gros dossier mesurée", comment: "Trace de la rubrique Ménage")) } }
                    catch { self.panne = String(describing: error) }
                }
                minute = ici
                await self.relis(suivi)
                self.alerte(prévient)
                try? await Task.sleep(for: Self.regard)
            }
        }
    }

    private func relis(_ s: SuiviDuDisque) async {
        let (p, e, k) = await (s.points, s.écritures, s.poids)
        if let k, k.poids != poids { poids = k.poids }
        if let k, (k.seuls ?? [:]) != seuls { seuls = k.seuls ?? [:] }
        if p != points { points = p }
        if e != écritures { écritures = e }
    }

    private func alerte(_ prévient: (Int64, [ÉcritureDuDisque]) -> Void) {
        guard seuilDAlerte > 0, let libre = points.last?.libre, let perdu = perdu(depuis: 86_400, libre: libre), perdu >= Int64(seuilDAlerte) * 1_000_000_000,
              dernièreAlerte.map({ Date().timeIntervalSince($0) >= 86_400 }) ?? true else { return }
        dernièreAlerte = Date()
        let hier = Date().addingTimeInterval(-86_400)
        prévient(perdu, Array(écritures.filter { $0.fin >= hier && $0.octets > 0 }.sorted { $0.octets > $1.octets }.prefix(2)))
    }
}

#if DEBUG
extension JournalDuDisque {
    func montreLeMacFictif(_ p: [PointDuDisque], _ e: [ÉcritureDuDisque], états: [UUID: LieuxDuDisque.État]? = nil) { (points, écritures, étatsFictifs) = (p, e, états) }
}
#endif
