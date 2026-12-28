//  IcônesDeLaBarre.swift
//  Vigyl
//
//  UNE ICÔNE NE SE PERD JAMAIS. Quitter Vigyl les ramène toutes. Après un plantage, elles restent dans
//  Réglages Système, et Vigyl les reprend au lancement suivant. Rien ne se masque tant que macOS n'a pas
//  prouvé qu'il obéit (`ListeDeLaBarre.éprouve`).

import AppKit

@MainActor @Observable final class IcônesDeLaBarre {
    static let partagé = IcônesDeLaBarre()

    enum État: Equatable {
        case inconnu, vérifie
        /// L'accès complet au disque manque.
        case sansAccès
        case àAutoriser
        case prêt
        /// La liste n'a plus la forme connue, ou le journal ne répond pas.
        case illisible
    }

    enum Choix: String, CaseIterable { case visible, masquée, jamais }

    struct Ligne: Identifiable, Equatable {
        let id: String, nom: String
        let chemin: String
        let ouverte: Bool
        var choix: Choix
        /// Ce que dit macOS en ce moment.
        var autorisée = false
        /// L'indicateur de macOS, et pas une app.
        var système = false
        /// Un symbole à la place de l'icône d'une app : l'indicateur de macOS, et le micro (`IcôneDuMicro`).
        var symbole: String? { id == IcôneDuMicro.id ? "mic.fill" : système ? VueIcônesDeLaBarre.symbole : nil }
    }

    private(set) var état: État = .inconnu
    private(set) var lignes: [Ligne] = []
    private(set) var contrôleurs: [String] = []
    private(set) var replié = true
    /// Un autre gestionnaire de barre tourne : deux apps qui commandent les mêmes icônes, c'est l'instabilité assurée.
    private(set) var concurrent: String?
    private(set) var masquées: Set<String> = Set(UserDefaults.standard.stringArray(forKey: cléMasquées) ?? [])
    /// Secondes avant de replier toutes seules ; 0, jamais. 10 s : le temps de trouver une icône et de cliquer.
    var délai: Int = UserDefaults.standard.object(forKey: cléDélai) as? Int ?? 10 {
        didSet { UserDefaults.standard.set(délai, forKey: Self.cléDélai); programmeLeRepli() }
    }
    static let délais = [5, 10, 30, 0]

    private static let cléMasquées = "barreIcônesMasquées", cléDélai = "barreDélaiDeRepli", cléDésigné = "barreFichierDésigné"
    @ObservationIgnored private var trace: (String) -> Void = { _ in }
    @ObservationIgnored private var repli: Task<Void, Never>?
    @ObservationIgnored private var écoutes: [NSObjectProtocol] = []
    @ObservationIgnored private var désigné: Bool = UserDefaults.standard.bool(forKey: cléDésigné) || !(UserDefaults.standard.stringArray(forKey: cléMasquées) ?? []).isEmpty {
        didSet { UserDefaults.standard.set(désigné, forKey: Self.cléDésigné) }
    }
    /// Une seule icône est revenue, le temps de son menu : personne ne la range pendant ce temps.
    @ObservationIgnored private var enVisite = false
    @ObservationIgnored private var extinction: Task<Void, Never>?
    /// MenuBarAgent a prouvé, depuis ce lancement, qu'il entend les changements.
    @ObservationIgnored private var entend = false

    /// Les icônes que le panneau de l'œil montre : masquées, et dont l'app tourne.
    /// Le micro n'y est que pendant qu'une app écoute : le reste du temps, macOS n'a pas d'icône.
    var rangées: [Ligne] { lignes.filter { $0.choix == .masquée && $0.ouverte && ($0.id != IcôneDuMicro.id || !micro.écoutent.isEmpty) } }
    private var micro: IcôneDuMicro { .partagé }

    var affichées: [Ligne] { lignes.filter { $0.ouverte && $0.autorisée } }

    /// macOS obéit, et il y a au moins une icône à masquer.
    var active: Bool { état == .prêt && concurrent == nil && (!masquées.isEmpty || (micro.existe && micro.choix == .masquée)) }

    // MARK: Le départ et la fin

    func démarre(trace: @escaping (String) -> Void) {
        self.trace = trace
        guard écoutes.isEmpty else { return }
        écoutes.append(NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { IcônesDeLaBarre.partagé.quitte() }
        })
        for n in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            écoutes.append(NSWorkspace.shared.notificationCenter.addObserver(forName: n, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { IcônesDeLaBarre.partagé.regardeLesApps() }
            })
        }
        // L'INDICATEUR REVIENT après un verrouillage ou une veille, dit QuietAX (`hypothèse`, pas vu ici).
        écoutes.append(DistributedNotificationCenter.default().addObserver(forName: .init("com.apple.screenIsUnlocked"), object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { IcônesDeLaBarre.partagé.éteinsLIndicateur(refais: true) }
        })
        if !masquées.isEmpty { Task { await vérifie() } }
    }

    private func quitte() {
        guard état == .prêt, !masquées.isEmpty else { return }
        _ = try? ListeDeLaBarre.pose(Dictionary(uniqueKeysWithValues: masquées.map { ($0, true) }))
    }

    // MARK: macOS obéit il ?

    func vérifie() async {
#if DEBUG
        guard !figé else { return }
#endif
        guard état != .vérifie else { return }
        état = .vérifie
        do { _ = try ListeDeLaBarre.lis() } catch {
            état = error == .accès ? .sansAccès : .illisible
            trace(String(localized: "barre de menus : liste de macOS illisible (\("\(error)"))", comment: "Texte de Vigyl : trace, constat ou notification"))
            return
        }
        guard désigné else { état = .àAutoriser; regardeLesApps(); return }
        let r = await ListeDeLaBarre.éprouve()
        if r == false { ListeDeLaBarre.relanceLaBarre() }
        état = r == true ? .prêt : .illisible
        trace(String(localized: "barre de menus : macOS \(r == true ? String(localized: "accepte", comment: "Mot d'une trace") : r == false ? String(localized: "refuse, le fichier est à désigner", comment: "Mot d'une trace") : String(localized: "ne répond pas", comment: "Mot d'une trace")) les changements de Vigyl", comment: "Texte de Vigyl : trace, constat ou notification"))
        regardeLesApps()
        applique()
    }

    func demandeLeFichier() {
        let attendu = URL(fileURLWithPath: (ListeDeLaBarre.domaine as String) + ".plist")
        let p = NSOpenPanel()
        p.directoryURL = attendu
        p.nameFieldStringValue = attendu.lastPathComponent
        p.canChooseDirectories = false
        p.allowsMultipleSelection = false
        p.showsHiddenFiles = true
        p.message = String(localized: "Choisis « \(attendu.lastPathComponent) », le fichier où macOS note les icônes de la barre de menus, puis clique Autoriser.", comment: "Fenêtre de choix d'un fichier")
        p.prompt = String(localized: "Autoriser", comment: "Fenêtre de choix d'un fichier, bouton")
        NSApplication.shared.activate()
        p.begin { r in
            guard r == .OK, let u = p.url else { return }
            guard u.standardizedFileURL.path == attendu.standardizedFileURL.path else {
                self.trace(String(localized: "barre de menus : un autre fichier a été choisi, rien n'est fait", comment: "Texte de Vigyl : trace, constat ou notification"))
                return
            }
            self.désigné = true
            Task { await self.vérifie() }
        }
    }

    // MARK: Lire

    private static let gestionnaires = ["com.stonerl.Thaw", "com.HyperartFlow.Barbee", "com.surteesstudios.Bartender", "com.jordanbaird.Ice", "com.dwarvesv.minimalbar"]

    func regardeLesApps() {
#if DEBUG
        guard !figé else { return }
#endif
        let avant = concurrent
        concurrent = NSWorkspace.shared.runningApplications.first { Self.gestionnaires.contains($0.bundleIdentifier ?? "") }?.localizedName
        relis()
        if avant != concurrent || (replié && !enVisite && lignes.contains { $0.choix == .masquée && $0.autorisée }) { applique() }
    }

    func fermeLeConcurrent() {
        guard let a = NSWorkspace.shared.runningApplications.first(where: { Self.gestionnaires.contains($0.bundleIdentifier ?? "") }) else { return regardeLesApps() }
        let accepté = a.terminate()
        trace(String(localized: "barre de menus : fermeture de l'autre gestionnaire demandée, \(accepté ? String(localized: "acceptée", comment: "Mot d'une trace") : String(localized: "refusée", comment: "Mot d'une trace"))", comment: "Texte de Vigyl : trace, constat ou notification"))
    }

    func relis() {
#if DEBUG
        guard !figé else { return }
#endif
        // 2 ms une fois les noms connus, 35 la première fois (mesuré) : assez peu pour suivre chaque app lancée.
        guard état == .prêt || état == .àAutoriser, let l = try? ListeDeLaBarre.lis() else { return }
        let ouvertes = Set(NSWorkspace.shared.runningApplications.flatMap { [$0.bundleIdentifier, $0.executableURL?.path].compactMap { $0 } })
        let moi = Bundle.main.bundleIdentifier
        lignes = l.compactMap { i in
            // Les programmes de macOS lui même ne sont pas des apps à ranger.
            guard i.id != moi, let app = Self.app(i), !app.hasPrefix("/System/"), !app.hasPrefix("/usr/") else { return nil }
            let choix: Choix = masquées.contains(i.id) ? .masquée : i.autorisée ? .visible : .jamais
            return Ligne(id: i.id, nom: Self.nom(app), chemin: app, ouverte: ([i.id] + i.porteurs).contains(where: ouvertes.contains), choix: choix, autorisée: i.autorisée)
        }.sorted { $0.nom.localizedStandardCompare($1.nom) == .orderedAscending }
        // macOS 27.3 et après : le programme de l'indicateur tourne dès l'ouverture de session.
        let id = ListeDeLaBarre.indicateur, connue = l.first { $0.id == id }
        if let a = NSRunningApplication.runningApplications(withBundleIdentifier: id).first {
            let permise = connue?.autorisée ?? true
            lignes.append(Ligne(id: id, nom: String(localized: "Une app contrôle ce Mac", comment: "Barre de menus, indicateur de macOS"), chemin: a.bundleURL?.path ?? "", ouverte: true,
                                choix: masquées.contains(id) ? .masquée : permise ? .visible : .jamais, autorisée: permise, système: true))
            contrôleurs = ListeDeLaBarre.quiContrôle()
        }
        if micro.existe {
            lignes.insert(Ligne(id: IcôneDuMicro.id, nom: micro.nom, chemin: "", ouverte: true, choix: micro.choix, autorisée: !micro.écoutent.isEmpty && !micro.cachée), at: 0)
        }
        Self.prépare(lignes.filter { $0.symbole == nil }.map(\.chemin))
    }

    @ObservationIgnored private static var images: [String: NSImage] = [:]
    private static func prépare(_ chemins: [String]) {
        let manquent = chemins.filter { !$0.isEmpty && images[$0] == nil }
        guard !manquent.isEmpty else { return }
        Task {
            let prêtes = await Task.detached(priority: .utility) {
                manquent.compactMap { p -> (String, CGImage)? in
                    var z = CGRect(x: 0, y: 0, width: 64, height: 64)
                    return NSWorkspace.shared.icon(forFile: p).cgImage(forProposedRect: &z, context: nil, hints: nil).map { (p, $0) }
                }
            }.value
            for (p, g) in prêtes { images[p] = NSImage(cgImage: g, size: NSSize(width: 32, height: 32)) }
        }
    }
    static func image(_ chemin: String) -> NSImage {
        if let i = images[chemin] { return i }
        let i = NSWorkspace.shared.icon(forFile: chemin)
        images[chemin] = i
        return i
    }

    /// Le paquet de l'app, ou nil si elle n'est plus là : macOS garde les noms des apps parties.
    private static func app(_ i: IcôneTierce) -> String? {
        for x in [i.id] + i.porteurs {
            if x.hasPrefix("/") {
                guard FileManager.default.fileExists(atPath: x) else { continue }
                return x.range(of: ".app/").map { String(x[..<x.index(before: $0.upperBound)]) } ?? x
            }
            if let u = NSWorkspace.shared.urlForApplication(withBundleIdentifier: x) { return u.path }
        }
        return nil
    }
    private static func nom(_ app: String) -> String {
        IndexDesApps.nom(Bundle(path: app)?.infoDictionary ?? [:]) ?? ((app as NSString).lastPathComponent as NSString).deletingPathExtension
    }

    // MARK: Les gestes

    func choisis(_ l: Ligne, _ c: Choix) {
        guard état == .prêt, concurrent == nil else { return }
        if l.id == IcôneDuMicro.id { micro.choisis(c); return relis() }
        if c == .masquée { masquées.insert(l.id) } else { masquées.remove(l.id) }
        UserDefaults.standard.set(masquées.sorted(), forKey: Self.cléMasquées)
        pose([l.id: c == .visible || (c == .masquée && !replié)])
        relis()
    }

    func bascule() { if replié { montre() } else { replie() } }
    func montre() {
        guard active else { return }
        enVisite = false
        replié = false
        pose(Dictionary(uniqueKeysWithValues: masquées.map { ($0, true) }))
        Task { await micro.regarde() }
        programmeLeRepli()
    }
    func replie() {
        repli?.cancel()
        enVisite = false
        guard active else { return }
        replié = true
        pose(Dictionary(uniqueKeysWithValues: masquées.map { ($0, false) }))
        Task { await micro.regarde() }
    }

    func remetsTout() {
        let l = Set(lignes.filter { $0.choix != .visible && $0.id != IcôneDuMicro.id }.map(\.id)).union(masquées)
        micro.choisis(.visible)
        masquées = []
        UserDefaults.standard.set([String](), forKey: Self.cléMasquées)
        pose(Dictionary(uniqueKeysWithValues: l.map { ($0, true) }))
        relis()
    }

    private func applique() {
        if active { replie() }
    }

    /// L'interrupteur de l'indicateur doit passer d'allumé à éteint pour que la barre l'entende. Sa ligne manque :
    /// elle est ajoutée allumée, puis éteinte. `refais` : elle est déjà éteinte, mais macOS a pu recréer l'icône.
    private func éteinsLIndicateur(refais: Bool = false) {
        guard état == .prêt, concurrent == nil else { return }
        let id = ListeDeLaBarre.indicateur
        extinction?.cancel()
        extinction = Task { [weak self] in
            do {
                if refais {
                    // 2 s : le temps que la session rouverte redessine sa barre.
                    try await Task.sleep(for: .seconds(2))
                    guard try ListeDeLaBarre.lis().contains(where: { $0.id == id && !$0.autorisée }) else { return }
                    try ListeDeLaBarre.pose([id: true])
                } else {
                    guard try ListeDeLaBarre.inscrisLIndicateur() else { return }
                }
                // 300 ms : la barre entend un changement en 1 à 50 ms (mesuré).
                try await Task.sleep(for: .milliseconds(300))
                guard let self, !self.masquées.contains(id) || (self.replié && !self.enVisite) else { return }
                try ListeDeLaBarre.pose([id: false])
                self.relis()
            } catch is CancellationError {
            } catch { self?.trace(String(localized: "barre de menus : changement refusé (\("\(error)"))", comment: "Texte de Vigyl : trace, constat ou notification")) }
        }
    }

    private func pose(_ voulu: [String: Bool]) {
        if voulu[ListeDeLaBarre.indicateur] == true { extinction?.cancel() }
        defer { if voulu[ListeDeLaBarre.indicateur] == false { éteinsLIndicateur() } }
        do {
            let début = Date()
            let c = try ListeDeLaBarre.pose(voulu)
            if !c.isEmpty { relis() }
            if !c.isEmpty, !entend { Task { await vérifieLOreille(début) } }
            if !c.isEmpty { trace(String(localized: "barre de menus : \(c.count) apps, \(voulu.values.contains(true) ? String(localized: "montrées", comment: "Mot d'une trace") : String(localized: "masquées", comment: "Mot d'une trace"))", comment: "Texte de Vigyl : trace, constat ou notification")) }
        } catch {
            état = error == .accès ? .sansAccès : .illisible
            trace(String(localized: "barre de menus : changement refusé (\("\(error)"))", comment: "Texte de Vigyl : trace, constat ou notification"))
        }
    }

    /// UNE FOIS PAR LANCEMENT : la barre a t elle entendu ? Sinon elle est relancée, une seule fois.
    private func vérifieLOreille(_ début: Date) async {
        entend = true
        let r = await ListeDeLaBarre.entendu(depuis: début)
        trace(String(localized: "barre de menus : MenuBarAgent \(r == true ? String(localized: "a entendu", comment: "Mot d'une trace") : r == false ? String(localized: "n'entend plus, relancé", comment: "Mot d'une trace") : String(localized: "ne répond pas", comment: "Mot d'une trace"))", comment: "Texte de Vigyl : trace, constat ou notification"))
        if r == false { ListeDeLaBarre.relanceLaBarre() }
    }

    // MARK: Ouvrir une icône masquée

    func ouvre(_ l: Ligne) {
        guard état == .prêt, concurrent == nil else { return }
        // Le même délai que les autres, 10 s au moins : le temps de la trouver et de cliquer.
        if l.id == IcôneDuMicro.id { return micro.montreUnMoment(max(délai, 10)) }
        repli?.cancel()
        enVisite = true
        pose([l.id: true])
        let porteurs = Set(((try? ListeDeLaBarre.lis())?.first { $0.id == l.id }?.porteurs ?? []) + [l.id])
        let pids = NSWorkspace.shared.runningApplications.filter { porteurs.contains($0.bundleIdentifier ?? "-") || porteurs.contains($0.executableURL?.path ?? "-") }.map(\.processIdentifier)
        repli = Task { [weak self, délai] in
            var appuyé: String?
            if AXIsProcessTrusted() { appuyé = await AppuiSurIcône.appuie(pids) }
            self?.trace(String(localized: "barre de menus : icône ouverte depuis l'œil, appui \(appuyé ?? String(localized: "impossible, elle attend dans la barre", comment: "Mot d'une trace"))", comment: "Texte de Vigyl : trace, constat ou notification"))
            do {
                // Au moins le délai choisi (10 s si « jamais » : elle seule est revenue), puis tant que son menu est ouvert.
                try await Task.sleep(for: .seconds(appuyé == nil ? max(délai, 10) : 3))
                while Self.sourisDansLaBarre || AppuiSurIcône.menuOuvert(pids) { try await Task.sleep(for: .milliseconds(500)) }
            } catch { return }
            guard let self else { return }
            self.enVisite = false
            guard self.active else { return }
            self.pose(Dictionary(uniqueKeysWithValues: self.masquées.map { ($0, false) }))
            self.replié = true
        }
    }

    private func programmeLeRepli() {
        repli?.cancel()
        guard !replié, délai > 0 else { return }
        repli = Task { [weak self, délai] in
            do {
                try await Task.sleep(for: .seconds(délai))
                // Tant que la souris est dans la barre, un menu est peut être ouvert : on ne lui retire rien.
                while Self.sourisDansLaBarre { try await Task.sleep(for: .seconds(1)) }
            } catch { return }
            self?.replie()
        }
    }
    private static var sourisDansLaBarre: Bool {
        let p = NSEvent.mouseLocation
        return NSScreen.screens.contains { $0.frame.insetBy(dx: 0, dy: -1).contains(p) && p.y > $0.frame.maxY - 60 }
    }

#if DEBUG
    @ObservationIgnored private var figé = false
    func montreLeMacFictif(_ é: État, _ l: [Ligne], concurrent c: String? = nil, masquées m: Set<String> = []) { (état, lignes, concurrent, masquées, figé) = (é, l, c, m, true) }
#endif
}

/// L'appui sur l'icône d'une autre app, hors du fil principal : une app occupée peut mettre une seconde à répondre.
nonisolated enum AppuiSurIcône {
    /// Le résultat, pour la trace ; nil si aucune icône n'a pris l'appui.
    @concurrent
    static func appuie(_ pids: [pid_t]) async -> String? {
        // 25 essais de 100 ms : l'icône glisse dans la barre pendant 0,7 s (mesuré), et une barre pleine tarde plus.
        for n in 0..<25 {
            try? await Task.sleep(for: .milliseconds(100))
            // 7 premiers dixièmes : le temps du glissement. Un appui pendant l'animation ouvre le menu au mauvais endroit.
            guard n >= 7, !Task.isCancelled else { continue }
            for pid in pids {
                let app = AXUIElementCreateApplication(pid)
                AXUIElementSetMessagingTimeout(app, 1)
                var barre: CFTypeRef?
                guard AXUIElementCopyAttributeValue(app, "AXExtrasMenuBar" as CFString, &barre) == .success, let barre, CFGetTypeID(barre) == AXUIElementGetTypeID() else { continue }
                var enfants: CFTypeRef?
                guard AXUIElementCopyAttributeValue(barre as! AXUIElement, kAXChildrenAttribute as CFString, &enfants) == .success, let icône = (enfants as? [AXUIElement])?.first else { continue }
                AXUIElementSetMessagingTimeout(icône, 1)
                let r = AXUIElementPerformAction(icône, kAXPressAction as CFString)
                // `cannotComplete` : l'app est déjà dans son menu, qui bloque la réponse. C'est un appui réussi.
                if r == .success || r == .cannotComplete { return r == .success ? "OK" : "OK (\(r.rawValue))" }
            }
        }
        return nil
    }

    /// Une fenêtre de l'app au dessus des autres, plus haute que la barre : son menu ou son panneau.
    static func menuOuvert(_ pids: [pid_t]) -> Bool {
        let l = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
        return l.contains { f in
            guard let p = f[kCGWindowOwnerPID as String] as? pid_t, pids.contains(p), (f[kCGWindowLayer as String] as? Int ?? 0) >= 25 else { return false }
            return ((f[kCGWindowBounds as String] as? [String: CGFloat])?["Height"] ?? 0) > 60
        }
    }
}
