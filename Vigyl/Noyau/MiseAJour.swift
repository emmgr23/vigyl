//  MiseAJour.swift
//  Vigyl
//
//  LE MÊME TOUR QUE `Outils/notariser-et-installer.sh`, sans le Terminal : la version compilée est copiée à part, sa
//  signature vérifiée, Apple la valide (`notarytool`, avec le profil que le script utilise déjà), puis elle prend la place
//  de l'app en un seul geste du disque. Vigyl surveille jusqu'au bout et ne s'arrête que le temps de se rouvrir.
//
//  RIEN NE S'INSTALLE SANS UN CLIC, et jamais autre chose que Vigyl signé par la même équipe que celui qui tourne : le
//  dossier des compilations est ouvert à tous les programmes du compte, et GitHub peut être piraté ; la signature, non. Une
//  version plus ancienne est refusée aussi : la réinstaller remettrait un défaut corrigé. Pas de mot de passe (D3).

import AppKit
import Security

@MainActor @Observable final class MiseÀJour {
    static let partagé = MiseÀJour()

    /// Une version attend d'être installée : l'œil de la barre le montre (LueurDeMiseAJour.swift).
    var disponible: Bool { if case .prête = état { true } else { false } }
    enum État: Equatable {
        case rien
        case prête(Proposition)
        case enCours(Étape)
        case échec(String)
    }
    enum Proposition: Equatable, Sendable {
        /// Compilée sur ce Mac, à cette date.
        case compilée(URL, Date)
        case publiée(Publiée)
    }
    struct Publiée: Equatable, Sendable { let numéro: String, archive: URL, octets: Int, empreinte: String?, page: URL; var notes = "" }
    enum Étape: Equatable { case téléchargement, copie, apple, remplacement }

    private(set) var état: État = .rien
    /// La date de compilation de l'app qui tourne.
    let installée: Date? = MiseÀJour.date(Bundle.main.bundleURL)

    /// La demande quotidienne à GitHub. Allumée au départ : une app de sécurité en retard protège mal.
    var chaqueJour: Bool = UserDefaults.standard.object(forKey: cléChaqueJour) as? Bool ?? true { didSet { UserDefaults.standard.set(chaqueJour, forKey: Self.cléChaqueJour) } }
    /// Ce qu'a répondu la dernière recherche demandée par un clic.
    private(set) var réponse: String?
    private(set) var recherche = false
    /// De 0 à 1, sur tout le tour. Le téléchargement est mesuré ; la validation d'Apple, qui ne dit pas où elle en est, avance
    /// d'après la durée de la fois d'avant et n'atteint jamais la fin toute seule.
    private(set) var avancement = 0.0

    @ObservationIgnored private var source: Proposition?
    @ObservationIgnored private var tâche: Task<Void, Never>?
    @ObservationIgnored private var horloge: Task<Void, Never>?
    @ObservationIgnored private var trace: (String) -> Void = { _ in }
    @ObservationIgnored private var ronde: Task<Void, Never>?
    private static let cléAncienne = "vigylAncienneCopie", cléChaqueJour = "vigylMiseÀJourChaqueJour", cléDemandée = "vigylMiseÀJourDemandée", cléDurée = "vigylDuréeDeLaValidation"
    nonisolated static let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"
    nonisolated static let cible = URL(fileURLWithPath: "/Applications/Vigyl.app", isDirectory: true)
    private nonisolated static let compilations = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Developer/Xcode/DerivedData", isDirectory: true)

    private init() {}

    func démarre(trace: @escaping (String) -> Void) {
        self.trace = trace
        // La copie remplacée est gardée jusqu'ici : si cette ligne s'exécute, la nouvelle sait se lancer.
        if let p = UserDefaults.standard.string(forKey: Self.cléAncienne) {
            UserDefaults.standard.removeObject(forKey: Self.cléAncienne)
            Task.detached(priority: .background) { try? FileManager.default.removeItem(atPath: p) }
            trace(String(localized: "mise à jour : installée depuis Vigyl", comment: "Texte de Vigyl : trace, constat ou notification"))
        }
        // Seulement pour l'app installée : ailleurs (Téléchargements, Xcode), il n'y aurait rien à remplacer.
        guard Bundle.main.bundleURL.standardizedFileURL == Self.cible.standardizedFileURL else { return }
        ronde = Task { [weak self] in
            while !Task.isCancelled {
                await self?.cherche()
                // 60 s : une compilation en prend 110 à 170, et regarder coûte quelques lectures de dates.
                do { try await Task.sleep(for: .seconds(60)) } catch { return }
            }
        }
    }

    // MARK: Chercher

    private var libre: Bool { switch état { case .rien, .prête: true; case .enCours, .échec: false } }

    private func cherche() async {
        guard ronde != nil, let installée, libre else { return }
        // Déjà proposée et inchangée : sa signature n'est pas relue chaque minute (70 Mo à parcourir).
        var connue: Date?
        if case .prête(.compilée(_, let d)) = état { connue = d }
        if let r = await Task.detached(priority: .utility, operation: { [connue] in Self.plusRécente(que: installée, connue: connue) }).value {
            propose(.compilée(r.app, r.date))
        } else if case .prête(.compilée) = état { propose(nil) }
        // 20 h : une fois par jour, sans glisser d'une heure chaque jour.
        let dernière = UserDefaults.standard.object(forKey: Self.cléDemandée) as? Date ?? .distantPast
        guard chaqueJour, état == .rien, -dernière.timeIntervalSinceNow > 72_000 else { return }
        UserDefaults.standard.set(Date(), forKey: Self.cléDemandée)
        if let p = try? await Self.surGitHub(), Self.suit(p.numéro, Self.version), libre, état == .rien { propose(.publiée(p)) }
    }

    /// Le bouton des Réglages : la même recherche, tout de suite, avec une réponse dans tous les cas.
    func chercheMaintenant() {
        guard !recherche else { return }
        if case .échec = état { état = .rien }
        (recherche, réponse) = (true, nil)
        Task {
            defer { recherche = false }
            await cherche()
            guard état == .rien else { return }
            do {
                UserDefaults.standard.set(Date(), forKey: Self.cléDemandée)
                let p = try await Self.surGitHub()
                if Self.suit(p.numéro, Self.version) { propose(.publiée(p)) }
                else { réponse = String(localized: "Vigyl \(Self.version) est la dernière version.", comment: "Mise à jour ; un numéro de version") }
            } catch { réponse = (error as? Refus)?.texte ?? error.localizedDescription }
        }
    }

    private func propose(_ p: Proposition?) {
        let nouveau = p.map(État.prête) ?? .rien
        guard nouveau != état else { return }
        (source, état) = (p, nouveau)
        switch p {
        case .compilée(_, let d)?: trace(String(localized: "mise à jour : une version compilée le \(d.formatted(.dateTime.day().month(.abbreviated).hour().minute().locale(Langue.locale))) attend", comment: "Texte de Vigyl : trace, constat ou notification"))
        case .publiée(let v)?: trace(String(localized: "mise à jour : la version \(v.numéro) est sur GitHub", comment: "Texte de Vigyl : trace, constat ou notification"))
        case nil: break
        }
    }

    // MARK: GitHub

    /// La dernière version publiée, brouillons et essais exclus : c'est la règle de cette adresse.
    nonisolated static func surGitHub() async throws -> Publiée {
        var r = URLRequest(url: URL(string: "https://api.github.com/repos/\(ComptesGitHub.dépôt)/releases/latest")!, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        r.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        let (d, h) = try await URLSession.shared.data(for: r)
        let c = (h as? HTTPURLResponse)?.statusCode ?? 0
        if c == 404 { throw Refus(texte: String(localized: "Aucune version de Vigyl n'est publiée sur GitHub pour l'instant.", comment: "Mise à jour")) }
        guard c == 200 else { throw Refus(texte: String(localized: "GitHub a répondu \(c).", comment: "Page Développeur ; un code HTTP")) }
        guard let p = lisLaVersion(d) else { throw Refus(texte: String(localized: "La version publiée sur GitHub n'a pas l'archive attendue.", comment: "Mise à jour")) }
        return p
    }
    /// Séparé pour se vérifier. L'archive est un zip nommé Vigyl…, servi par github.com.
    nonisolated static func lisLaVersion(_ d: Data) -> Publiée? {
        struct Sortie: Decodable {
            struct Fichier: Decodable { let name: String, browser_download_url: URL, size: Int, digest: String? }
            let tag_name: String, html_url: URL, assets: [Fichier], body: String?
        }
        guard let s = try? JSONDecoder().decode(Sortie.self, from: d),
              let f = s.assets.first(where: { $0.name.hasPrefix("Vigyl") && $0.name.hasSuffix(".zip") && $0.browser_download_url.scheme == "https" && $0.browser_download_url.host() == "github.com" }) else { return nil }
        let numéro = s.tag_name.hasPrefix("v") ? String(s.tag_name.dropFirst()) : s.tag_name
        guard !numéro.isEmpty, numéro.allSatisfy({ $0.isNumber || $0 == "." }) else { return nil }
        return Publiée(numéro: numéro, archive: f.browser_download_url, octets: f.size, empreinte: f.digest.flatMap { $0.hasPrefix("sha256:") ? String($0.dropFirst(7)) : nil }, page: s.html_url,
                       // 4 000 caractères : au delà, la page de GitHub se lit mieux.
                       notes: String((s.body ?? "").trimmingCharacters(in: .whitespacesAndNewlines).prefix(4_000)))
    }
    /// 1.10 suit 1.9, et 1.0 ne suit pas 1.
    nonisolated static func suit(_ a: String, _ b: String) -> Bool {
        let x = a.split(separator: ".").map { Int($0) ?? 0 }, y = b.split(separator: ".").map { Int($0) ?? 0 }
        for i in 0..<max(x.count, y.count) { let (u, v) = (i < x.count ? x[i] : 0, i < y.count ? y[i] : 0); if u != v { return u > v } }
        return false
    }

    // MARK: Ses compilations

    nonisolated static func date(_ app: URL) -> Date? {
        // Par le binaire et pas par le dossier, qu'une recompilation ne touche pas toujours (mesuré le 30 septembre 2026).
        try? FileManager.default.attributesOfItem(atPath: app.appendingPathComponent("Contents/MacOS/Vigyl").path)[.modificationDate] as? Date
    }

    nonisolated static func plusRécente(que installée: Date, connue: Date? = nil) -> (app: URL, date: Date)? {
        let dossiers = (try? FileManager.default.contentsOfDirectory(at: compilations, includingPropertiesForKeys: nil)) ?? []
        let trouvées = dossiers.filter { $0.lastPathComponent.hasPrefix("Vigyl-") }.compactMap { d -> (app: URL, date: Date)? in
            let app = d.appendingPathComponent("Build/Products/Release/Vigyl.app", isDirectory: true)
            return date(app).map { (app, $0) }
        }
        // 1 s d'écart : la copie garde la date, à l'arrondi du disque près. 20 s d'âge : Xcode signe après avoir écrit le binaire.
        guard let r = trouvées.max(by: { $0.date < $1.date }), r.date.timeIntervalSince(installée) > 1, -r.date.timeIntervalSinceNow > 20, r.date == connue || signéeParNous(r.app) else { return nil }
        return r
    }

    /// Signature intacte, extensions comprises, par la même équipe que l'app qui tourne.
    nonisolated static func signéeParNous(_ app: URL) -> Bool {
        guard let équipe = équipe(Bundle.main.bundleURL), !équipe.isEmpty, équipe.allSatisfy({ $0.isLetter || $0.isNumber }) else { return false }
        var code: SecStaticCode?, règle: SecRequirement?
        guard SecStaticCodeCreateWithPath(app as CFURL, [], &code) == errSecSuccess, let code,
              SecRequirementCreateWithString("anchor apple generic and identifier \"com.emm.Vigyl\" and certificate leaf[subject.OU] = \"\(équipe)\"" as CFString, [], &règle) == errSecSuccess, let règle else { return false }
        let tout = SecCSFlags(rawValue: kSecCSCheckAllArchitectures | kSecCSCheckNestedCode | kSecCSStrictValidate)
        return SecStaticCodeCheckValidity(code, tout, règle) == errSecSuccess
    }
    private nonisolated static func équipe(_ app: URL) -> String? {
        var code: SecStaticCode?, infos: CFDictionary?
        guard SecStaticCodeCreateWithPath(app as CFURL, [], &code) == errSecSuccess, let code,
              SecCodeCopySigningInformation(code, SecCSFlags(rawValue: kSecCSSigningInformation), &infos) == errSecSuccess else { return nil }
        return (infos as? [String: Any])?[kSecCodeInfoTeamIdentifier as String] as? String
    }

    // MARK: Installer

    struct Refus: Error, Sendable { let texte: String }

    func installe() {
        guard let source else { return }
        switch état { case .prête, .échec: break; case .rien, .enCours: return }
        état = .enCours(.copie)
        avancement = 0
        tâche = Task {
            do {
                let début = ContinuousClock.now
                let prête: URL
                switch source {
                case .compilée(let app, _):
                    passe(à: .copie, pour: source)
                    prête = try await Self.prépare(app, pour: Self.cible) { é in self.passe(à: é, pour: source) }
                case .publiée(let v):
                    passe(à: .téléchargement, pour: source)
                    prête = try await Self.télécharge(v, pour: Self.cible, reçu: { p in self.avancement = max(self.avancement, 0.8 * p) }) { é in self.passe(à: é, pour: source) }
                }
                passe(à: .remplacement, pour: source)
                // Annuler vaut jusqu'ici. 700 ms : le temps de lire « Installation » avant que tout se ferme.
                try await Task.sleep(for: .milliseconds(700))
                try Task.checkCancellation()
                try Self.échange(prête, avec: Self.cible)
                avancement = 1
                trace(String(localized: "mise à jour : prête en \(Int((ContinuousClock.now - début).components.seconds)) s, Vigyl se rouvre", comment: "Texte de Vigyl : trace, constat ou notification"))
                // Après l'échange, l'ancienne est à la place de la nouvelle : dans son dossier de travail.
                UserDefaults.standard.set(prête.deletingLastPathComponent().path, forKey: Self.cléAncienne)
                try Self.rouvreAprèsLArrêt(Self.cible)
                try? await Task.sleep(for: .milliseconds(600))
                NSApplication.shared.terminate(nil)
            } catch {
                // Annulée : `annule` a déjà remis l'état.
                guard !Task.isCancelled else { return }
                horloge?.cancel()
                let texte = (error as? Refus)?.texte ?? "\(error)"
                état = .échec(texte)
                trace(String(localized: "mise à jour : arrêtée, \(texte)", comment: "Texte de Vigyl : trace, constat ou notification"))
            }
        }
    }

    func annule() {
        guard case .enCours(let é) = état, é != .remplacement else { return }
        tâche?.cancel(); horloge?.cancel()
        (tâche, horloge) = (nil, nil)
        état = source.map(État.prête) ?? .rien
        trace(String(localized: "mise à jour : annulée", comment: "Texte de Vigyl : trace, constat ou notification"))
    }

    /// Une étape commence, et la barre avance dans sa part : ce qui prend le plus de temps en a le plus.
    private func passe(à é: Étape, pour source: Proposition) {
        guard !Task.isCancelled else { return }
        état = .enCours(é)
        horloge?.cancel()
        let compilée = if case .compilée = source { true } else { false }
        let (de, vers, durée): (Double, Double, Double)
        switch é {
        // Mesurée octet par octet, pas à l'horloge.
        case .téléchargement: return
        // 2 s : copie et signature en local, 1,9 s mesurées.
        case .copie: (de, vers, durée) = compilée ? (0, 0.08, 2) : (0.8, 0.95, 4)
        // 47 s : la première validation mesurée, puis la durée de la dernière.
        case .apple: (de, vers, durée) = (0.08, 0.92, UserDefaults.standard.object(forKey: Self.cléDurée) as? Double ?? 47)
        case .remplacement: (de, vers, durée) = (max(avancement, 0.92), 0.99, 0.6)
        }
        avancement = max(avancement, de)
        let départ = ContinuousClock.now
        horloge = Task { [weak self] in
            while !Task.isCancelled, let self {
                let t = départ.duration(to: .now), x = (Double(t.components.seconds) + Double(t.components.attoseconds) / 1e18) / durée
                // Droite jusqu'à 80 %, puis de plus en plus lente : une étape plus longue que d'habitude ne fige pas la barre.
                self.avancement = max(self.avancement, de + (vers - de) * (x < 0.8 ? x : 0.8 + 0.19 * (1 - exp(-(x - 0.8) * 2))))
                do { try await Task.sleep(for: .milliseconds(100)) } catch { return }
            }
        }
    }

    /// La version de GitHub, à part, vérifiée. Elle est déjà validée par Apple, et le Mac de quelqu'un d'autre n'a pas les
    /// outils de Xcode : c'est macOS (`spctl`) qui dit si elle l'est.
    nonisolated static func télécharge(_ v: Publiée, pour cible: URL, reçu: @escaping @MainActor (Double) -> Void, étape: @escaping @MainActor (Étape) -> Void) async throws -> URL {
        let dossier = try FileManager.default.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: cible, create: true)
        var gardé = false
        defer { if !gardé { try? FileManager.default.removeItem(at: dossier) } }
        let zip = dossier.appendingPathComponent("Vigyl.zip"), déplié = dossier.appendingPathComponent("dossier", isDirectory: true)
        try await reçois(v.archive, dans: zip, octets: v.octets, reçu: reçu)
        await étape(.copie)
        guard try FileManager.default.attributesOfItem(atPath: zip.path)[.size] as? Int == v.octets,
              try v.empreinte.map({ try $0 == Empreinte.sha256(fichier: zip.path) }) ?? true else { throw Refus(texte: String(localized: "le fichier reçu n'est pas celui que GitHub annonce", comment: "Mise à jour, raison d'un arrêt")) }
        try await exige("/usr/bin/ditto", ["-x", "-k", zip.path, déplié.path], délai: 120, sinon: String(localized: "l'archive n'a pas pu être ouverte", comment: "Mise à jour, raison d'un arrêt"))
        try? FileManager.default.removeItem(at: zip)
        let app = dossier.appendingPathComponent("Vigyl.app", isDirectory: true)
        try FileManager.default.moveItem(at: déplié.appendingPathComponent("Vigyl.app"), to: app)
        guard signéeParNous(app) else { throw Refus(texte: String(localized: "la signature de la nouvelle version n'est pas la bonne", comment: "Mise à jour, raison d'un arrêt")) }
        // Le numéro écrit dans l'app signée, pas celui de la page : une ancienne version republiée sous un nouveau nom s'arrête ici.
        let dedans = (NSDictionary(contentsOf: app.appendingPathComponent("Contents/Info.plist"))?["CFBundleShortVersionString"] as? String) ?? "0"
        guard suit(dedans, version) else { throw Refus(texte: String(localized: "l'archive contient la version \(dedans), pas une plus récente", comment: "Mise à jour, raison d'un arrêt ; un numéro de version")) }
        try await exige("/usr/sbin/spctl", ["-a", "-t", "exec", app.path], délai: 60, sinon: String(localized: "macOS refuserait de lancer la nouvelle version", comment: "Mise à jour, raison d'un arrêt"))
        try Task.checkCancellation()
        gardé = true
        return app
    }

    /// Une copie à part, vérifiée et validée par Apple. L'app installée n'est pas touchée.
    nonisolated static func prépare(_ source: URL, pour cible: URL, étape: @escaping @MainActor (Étape) -> Void) async throws -> URL {
        // Sur le même disque que la cible : l'échange final n'est alors qu'un changement de nom.
        let dossier = try FileManager.default.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: cible, create: true)
        var gardé = false
        defer { if !gardé { try? FileManager.default.removeItem(at: dossier) } }
        let app = dossier.appendingPathComponent("Vigyl.app", isDirectory: true)
        try await exige("/usr/bin/ditto", [source.path, app.path], sinon: String(localized: "la copie n'a pas pu se faire", comment: "Mise à jour, raison d'un arrêt"))
        guard signéeParNous(app) else { throw Refus(texte: String(localized: "la signature de la nouvelle version n'est pas la bonne", comment: "Mise à jour, raison d'un arrêt")) }
        for e in ["Narc", "Veille"] where !FileManager.default.fileExists(atPath: app.appendingPathComponent("Contents/Library/SystemExtensions/com.emm.Vigyl.\(e).systemextension").path) {
            throw Refus(texte: String(localized: "il manque l'extension \(e) dans la nouvelle version", comment: "Mise à jour, raison d'un arrêt"))
        }
        // Un ticket déjà agrafé vaut pour ce paquet précis : rien à redemander à Apple.
        if (try? await Commande.lance("/usr/bin/xcrun", ["stapler", "validate", app.path], délaiMaximal: 60).code) != 0 {
            await étape(.apple)
            let zip = dossier.appendingPathComponent("Vigyl.zip")
            try await exige("/usr/bin/ditto", ["-c", "-k", "--keepParent", app.path, zip.path], délai: 120, sinon: String(localized: "la copie n'a pas pu se faire", comment: "Mise à jour, raison d'un arrêt"))
            // 20 minutes : Apple répond d'habitude en quelques minutes, et parfois beaucoup plus tard.
            let départ = Date()
            defer { UserDefaults.standard.set(min(300, max(15, -départ.timeIntervalSinceNow)), forKey: "vigylDuréeDeLaValidation") }
            let r = try await Commande.lance("/usr/bin/xcrun", ["notarytool", "submit", zip.path, "--keychain-profile", "vigyl", "--wait"], délaiMaximal: 1_200)
            try? FileManager.default.removeItem(at: zip)
            try Task.checkCancellation()
            guard r.code == 0, r.sortie.contains("status: Accepted") else {
                throw Refus(texte: String(localized: "Apple n'a pas validé la nouvelle version", comment: "Mise à jour, raison d'un arrêt") + (r.sortie.split(separator: "\n").last.map { " (\($0.trimmingCharacters(in: .whitespaces).prefix(120)))" } ?? ""))
            }
            try await exige("/usr/bin/xcrun", ["stapler", "staple", app.path], délai: 120, sinon: String(localized: "le ticket d'Apple n'a pas pu être attaché", comment: "Mise à jour, raison d'un arrêt"))
        }
        // Le dernier mot à macOS : la même question que lui posera le lancement.
        try await exige("/usr/sbin/spctl", ["-a", "-t", "exec", app.path], délai: 60, sinon: String(localized: "macOS refuserait de lancer la nouvelle version", comment: "Mise à jour, raison d'un arrêt"))
        try Task.checkCancellation()
        gardé = true
        return app
    }
    /// Le téléchargement, et sa part reçue toutes les 100 ms.
    nonisolated static func reçois(_ adresse: URL, dans zip: URL, octets: Int, reçu: @escaping @MainActor (Double) -> Void) async throws {
        let raté = Refus(texte: String(localized: "le téléchargement n'a pas abouti", comment: "Mise à jour, raison d'un arrêt"))
        let suivi = SuiviDeTéléchargement(zip)
        let session = URLSession(configuration: .ephemeral, delegate: suivi, delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        let t = session.downloadTask(with: adresse)
        let regard = Task {
            while !Task.isCancelled {
                await reçu(min(1, Double(t.countOfBytesReceived) / Double(max(octets, 1))))
                try await Task.sleep(for: .milliseconds(100))
            }
        }
        defer { regard.cancel() }
        let bon = await withTaskCancellationHandler {
            await withCheckedContinuation { c in suivi.attends(c); t.resume() }
        } onCancel: { t.cancel() }
        try Task.checkCancellation()
        guard bon else { throw raté }
        await reçu(1)
    }

    private nonisolated static func exige(_ exécutable: String, _ arguments: [String], délai: TimeInterval = 60, sinon texte: String) async throws {
        let r = try await Commande.lance(exécutable, arguments, délaiMaximal: délai)
        guard r.code == 0 else { throw Refus(texte: texte + " (\(r.code))") }
    }

    /// Les deux apps échangent leur place d'un coup : à aucun moment /Applications n'est sans Vigyl, et l'ancienne reste
    /// entière à côté tant que la nouvelle ne s'est pas lancée.
    nonisolated static func échange(_ nouvelle: URL, avec cible: URL) throws {
        guard renamex_np(nouvelle.path, cible.path, UInt32(RENAME_SWAP)) == 0 else {
            throw Refus(texte: String(localized: "macOS ne laisse pas remplacer l'app (\(String(cString: strerror(errno))))", comment: "Mise à jour, raison d'un arrêt"))
        }
    }

    /// Attend la fin de ce Vigyl, 60 s au plus, fait relire l'icône, et ouvre le nouveau.
    nonisolated static func rouvreAprèsLArrêt(_ cible: URL) throws {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        let ls = "/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
        p.arguments = ["-c", "n=0; while /bin/kill -0 \"$1\" 2>/dev/null && [ $n -lt 300 ]; do /bin/sleep 0.2; n=$((n+1)); done; /usr/bin/touch \"$2\"; \"$3\" -f \"$2\"; /usr/bin/open \"$2\"", "sh", "\(ProcessInfo.processInfo.processIdentifier)", cible.path, ls]
        p.standardInput = FileHandle.nullDevice; p.standardOutput = FileHandle.nullDevice; p.standardError = FileHandle.nullDevice
        try p.run()
    }

    #if DEBUG
    func montreLeMacFictif(_ é: État, avancement a: Double = 0, réponse r: String? = nil, recherche q: Bool = false) { (état, avancement, réponse, recherche) = (é, a, r, q) }
    #endif
}

/// Range le fichier reçu à sa place, et rend la main une seule fois.
nonisolated private final class SuiviDeTéléchargement: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    private let place: URL, verrou = NSLock()
    private var suite: CheckedContinuation<Bool, Never>?
    private var rangé = false
    init(_ place: URL) { self.place = place }

    func attends(_ c: CheckedContinuation<Bool, Never>) { verrou.withLock { suite = c } }
    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        // Le fichier temporaire disparaît dès que cette fonction rend la main.
        guard (downloadTask.response as? HTTPURLResponse)?.statusCode == 200, (try? FileManager.default.moveItem(at: location, to: place)) != nil else { return }
        verrou.withLock { rangé = true }
    }
    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: (any Error)?) {
        let (c, bon) = verrou.withLock { () -> (CheckedContinuation<Bool, Never>?, Bool) in defer { suite = nil }; return (suite, rangé && error == nil) }
        c?.resume(returning: bon)
    }
}
