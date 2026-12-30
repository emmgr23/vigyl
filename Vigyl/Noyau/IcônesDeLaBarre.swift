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
        /// La fusée n'en a pas : `SigneDIcône` la dessine, le symbole d'Apple n'est pas ouvert aux autres apps.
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
    @ObservationIgnored private var regards: Task<Void, Never>?
    @ObservationIgnored private var dossier: (any DispatchSourceFileSystemObject)?
    /// Une seule icône est revenue, le temps de son menu : personne ne la range pendant ce temps.
    @ObservationIgnored private var enVisite = false
    /// Une par icône de macOS (`ListeDeLaBarre.deMacOS`).
    @ObservationIgnored private var extinctions: [String: Task<Void, Never>] = [:]
    /// Les jeux ouverts au dernier regard, et la dernière fois que la fusée a été éteinte (voir `guetteLaFusée`).
    @ObservationIgnored private var jeuxVus: Set<pid_t> = []
    @ObservationIgnored private var fuséeÉteinte: Date?
    @ObservationIgnored private var guet: Task<Void, Never>?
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
        SuiviDesApps.démarre()
        écoutes.append(NotificationCenter.default.addObserver(forName: SuiviDesApps.changement, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { IcônesDeLaBarre.partagé.regardeBientôt() }
        })
        // L'INDICATEUR REVIENT après un verrouillage ou une veille, dit QuietAX (`hypothèse`, pas vu ici).
        écoutes.append(DistributedNotificationCenter.default().addObserver(forName: .init("com.apple.screenIsUnlocked"), object: nil, queue: .main) { _ in
            MainActor.assumeIsolated {
                IcônesDeLaBarre.partagé.éteinsUneIcôneDeMacOS(ListeDeLaBarre.indicateur, refais: true)
                if !IcônesDeLaBarre.partagé.jeuxVus.isEmpty { IcônesDeLaBarre.partagé.guetteLaFusée() }
            }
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
        surveilleLaListe()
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

    /// L'ICÔNE ARRIVE APRÈS L'APP : 1,5 s après le lancement dans la liste de macOS (mesuré, app d'essai), plus tard pour une
    /// app lente. D'où quatre regards, à 0,2, 1,5, 4 et 10 s ; 2 à 5 ms chacun. Celles qui viennent encore après, une icône
    /// qu'on allume dans les réglages d'une app par exemple, passent par `surveilleLaListe`.
    func regardeBientôt() {
        regards?.cancel()
        regards = Task { [weak self] in
            for d in [0.2, 1.3, 2.5, 6] {
                do { try await Task.sleep(for: .seconds(d)) } catch { return }
                self?.regardeLesApps()
            }
        }
    }

    /// Le dossier où macOS écrit sa liste. Il l'écrit 5 s environ après l'avoir changée (mesuré) : c'est le filet, pas la règle.
    private func surveilleLaListe() {
        guard dossier == nil else { return }
        let fd = open((ListeDeLaBarre.domaine as String as NSString).deletingLastPathComponent, O_EVTONLY)
        guard fd >= 0 else { return }
        let s = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: .write, queue: .main)
        s.setEventHandler { MainActor.assumeIsolated { IcônesDeLaBarre.partagé.regardeLesApps() } }
        s.setCancelHandler { close(fd) }
        s.resume()
        dossier = s
    }

    func regardeLesApps() {
#if DEBUG
        guard !figé else { return }
#endif
        let avant = concurrent
        concurrent = NSWorkspace.shared.runningApplications.first { Self.gestionnaires.contains($0.bundleIdentifier ?? "") }?.localizedName
        relis()
        if avant != concurrent || (replié && !enVisite && lignes.contains { $0.choix == .masquée && $0.autorisée }) { applique() }
        guard état == .prêt else { return }
        let jeux = Self.jeuxOuverts()
        if !jeux.isSubset(of: jeuxVus) { guetteLaFusée() }
        jeuxVus = jeux
    }

    /// UN JEU VIENT DE S'OUVRIR : macOS crée une fusée neuve, visible même si sa ligne est éteinte. Elle est rangée de nouveau, et
    /// seulement si le journal dit qu'elle est revenue : sinon elle clignoterait pour rien.
    /// 1,5 s, puis 5 et 11 s : elle arrive 1 s après le jeu (mesuré avec Galactic), un gros jeu peut tarder.
    private func guetteLaFusée() {
        let id = ListeDeLaBarre.modeJeu
        guet?.cancel()
        guet = Task { [weak self] in
            for d in [1.5, 3.5, 6] {
                do { try await Task.sleep(for: .seconds(d)) } catch { return }
                guard let self, self.état == .prêt, self.concurrent == nil, self.lignes.contains(where: { $0.id == id && !$0.autorisée }) else { return }
                // Éteinte avant ce lancement de Vigyl : rien ne dit depuis quand, elle est rangée sans demander.
                if let t = self.fuséeÉteinte, await ListeDeLaBarre.fuséeRecréée(depuis: t) == false { continue }
                guard !Task.isCancelled else { return }
                self.éteinsUneIcôneDeMacOS(id, refais: true, après: 0)
                self.trace(String(localized: "barre de menus : la fusée du mode Jeu est revenue avec un jeu, rangée de nouveau", comment: "Texte de Vigyl : trace, constat ou notification"))
                return
            }
        }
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
        let enMarche = NSWorkspace.shared.runningApplications
        let ouvertes = Set(enMarche.flatMap { [$0.bundleIdentifier, $0.executableURL?.path].compactMap { $0 } })
        let moi = Bundle.main.bundleIdentifier
        var lues: [Ligne] = l.compactMap { i in
            guard i.id != moi, !ListeDeLaBarre.deMacOS.contains(i.id) else { return nil }
            // Une app toute neuve peut tourner avant que macOS sache dire où elle est : elle même le sait.
            guard let app = Self.app(i) ?? enMarche.first(where: { $0.bundleIdentifier == i.id })?.bundleURL?.path, !app.hasPrefix("/usr/") else { return nil }
            let choix: Choix = masquées.contains(i.id) ? .masquée : i.autorisée ? .visible : .jamais
            let ouverte = ([i.id] + i.porteurs).contains(where: ouvertes.contains)
            guard !app.hasPrefix("/System/") || ouverte || choix != .visible else { return nil }
            return Ligne(id: i.id, nom: Self.nom(app), chemin: app, ouverte: ouverte, choix: choix, autorisée: i.autorisée)
        }.sorted { $0.nom.localizedStandardCompare($1.nom) == .orderedAscending }
        // macOS 27.3 et après : le programme de l'indicateur tourne dès l'ouverture de session.
        let id = ListeDeLaBarre.indicateur, connue = l.first { $0.id == id }
        if let a = NSRunningApplication.runningApplications(withBundleIdentifier: id).first {
            let permise = connue?.autorisée ?? true
            lues.append(Ligne(id: id, nom: String(localized: "Une app contrôle ce Mac", comment: "Barre de menus, indicateur de macOS"), chemin: a.bundleURL?.path ?? "", ouverte: true,
                                choix: masquées.contains(id) ? .masquée : permise ? .visible : .jamais, autorisée: permise, système: true))
            contrôleurs = ListeDeLaBarre.quiContrôle()
        }
        let jeu = ListeDeLaBarre.modeJeu, fusée = l.first { $0.id == jeu }, enJeu = !Self.jeuxOuverts().isEmpty
        if enJeu || masquées.contains(jeu) || fusée?.autorisée == false {
            let permise = fusée?.autorisée ?? true
            lues.append(Ligne(id: jeu, nom: String(localized: "Mode Jeu", comment: "Barre de menus, icône de macOS"), chemin: "", ouverte: enJeu,
                                choix: masquées.contains(jeu) ? .masquée : permise ? .visible : .jamais, autorisée: permise, système: true))
        }
        if micro.existe {
            lues.insert(Ligne(id: IcôneDuMicro.id, nom: micro.nom, chemin: "", ouverte: true, choix: micro.choix, autorisée: !micro.écoutent.isEmpty && !micro.cachée), at: 0)
        }
        // Les icônes d'abord : la page se redessine juste après, et seulement si quelque chose a changé.
        Self.prépare(lues.filter { $0.symbole == nil }.map(\.chemin))
        if lues != lignes { lignes = lues }
    }

    /// Une app qui se déclare jeu à macOS : sa catégorie (« card-games », « games »...) ou son mode Jeu. Lu une fois par app.
    @ObservationIgnored private static var jeux: [String: Bool] = [:]
    private static func jeuxOuverts() -> Set<pid_t> {
        Set(NSWorkspace.shared.runningApplications.filter { a in
            guard a.activationPolicy == .regular, let u = a.bundleURL else { return false }
            if let j = jeux[u.path] { return j }
            let i = Bundle(url: u)?.infoDictionary ?? [:]
            let j = (i["LSApplicationCategoryType"] as? String)?.hasSuffix("games") == true || ["LSSupportsGameMode", "GCSupportsGameMode"].contains { i[$0] as? Bool == true }
            jeux[u.path] = j
            return j
        }.map(\.processIdentifier))
    }

    @ObservationIgnored private static var images: [String: NSImage] = [:]
    /// Une app mise à jour peut avoir changé d'icône : sa fiche a une nouvelle date, son icône est relue.
    @ObservationIgnored private static var fiches: [String: Date] = [:]
    private static func prépare(_ chemins: [String]) {
        for p in chemins {
            let d = try? FileManager.default.attributesOfItem(atPath: p + "/Contents/Info.plist")[.modificationDate] as? Date
            if fiches[p] != d { images[p] = nil; fiches[p] = d }
        }
        let manquent = chemins.filter { !$0.isEmpty && images[$0] == nil }
        guard !manquent.isEmpty else { return }
        Task {
            let prêtes = await Task.detached(priority: .utility) {
                manquent.compactMap { p in IcôneDUneApp.cherche(p).map { (p, $0) } }
            }.value
            for (p, g) in prêtes { images[p] = NSImage(cgImage: g, size: NSSize(width: 32, height: 32)) }
        }
    }
    static func image(_ chemin: String) -> NSImage {
        if let i = images[chemin] { return i }
        let i = IcôneDUneApp.cherche(chemin).map { NSImage(cgImage: $0, size: NSSize(width: 32, height: 32)) } ?? NSWorkspace.shared.icon(forFile: chemin)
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

    /// L'interrupteur d'une icône de macOS doit passer d'allumé à éteint pour que la barre l'entende. Sa ligne manque :
    /// elle est ajoutée allumée, puis éteinte. `refais` : elle est déjà éteinte, mais macOS a pu recréer l'icône.
    private func éteinsUneIcôneDeMacOS(_ id: String, refais: Bool = false, après délai: Double = 2) {
        guard état == .prêt, concurrent == nil else { return }
        extinctions[id]?.cancel()
        extinctions[id] = Task { [weak self] in
            do {
                if refais {
                    // 2 s après un déverrouillage : le temps que la session rouverte redessine sa barre.
                    try await Task.sleep(for: .seconds(délai))
                    guard try ListeDeLaBarre.lis().contains(where: { $0.id == id && !$0.autorisée }) else { return }
                    try ListeDeLaBarre.pose([id: true])
                } else {
                    guard try ListeDeLaBarre.inscris(id) else { return }
                }
                // 300 ms : la barre entend un changement en 1 à 50 ms (mesuré).
                try await Task.sleep(for: .milliseconds(300))
                guard let self, !self.masquées.contains(id) || (self.replié && !self.enVisite) else { return }
                try ListeDeLaBarre.pose([id: false])
                if id == ListeDeLaBarre.modeJeu { self.fuséeÉteinte = Date() }
                self.relis()
            } catch is CancellationError {
            } catch { self?.trace(String(localized: "barre de menus : changement refusé (\("\(error)"))", comment: "Texte de Vigyl : trace, constat ou notification")) }
        }
    }

    private func pose(_ voulu: [String: Bool]) {
        for id in ListeDeLaBarre.deMacOS where voulu[id] == true { extinctions[id]?.cancel() }
        defer { for id in ListeDeLaBarre.deMacOS where voulu[id] == false { éteinsUneIcôneDeMacOS(id) } }
        do {
            let début = Date()
            let c = try ListeDeLaBarre.pose(voulu)
            if voulu[ListeDeLaBarre.modeJeu] == false, c.contains(ListeDeLaBarre.modeJeu) { fuséeÉteinte = début }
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
            let pids = l.id == ListeDeLaBarre.modeJeu ? await ListeDeLaBarre.processusDuModeJeu() : pids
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
