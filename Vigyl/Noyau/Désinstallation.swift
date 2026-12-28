//  Désinstallation.swift
//  Vigyl
//
//  RETIRER UNE APP ET TOUT CE QU'ELLE A LAISSÉ, PAS SEULEMENT SON PAQUET.
//
//  COMMENT UNE TRACE EST ATTRIBUÉE À UNE APP, du plus sûr au moins sûr (méthode décrite par les
//  désinstalleurs publics, AppCleaner, Pearcleaner, Mole, relue le 12 novembre 2026) :
//  1. son identifiant de paquet et ceux des paquets qu'elle embarque (aides, extensions,
//     éléments de connexion) : `com.electron.pinokio`, `com.electron.pinokio.ShipIt`, etc. ;
//  2. son équipe de signature, pour les conteneurs de groupe `ÉQUIPE.identifiant` ;
//  3. un agent de lancement dont le programme est DANS le paquet de l'app ;
//  4. son nom, quand un dossier porte exactement le même nom (`~/pinokio`, `Application
//     Support/Pinokio`). Moins sûr : un nom se partage, d'où le libellé « par son nom ».
//  Une trace ne se cherche JAMAIS par morceau de nom : plus de candidats veut dire une
//  attribution plus faible, et un dossier d'une autre app jeté par erreur.

import Foundation

nonisolated struct TraceDApp: Sendable, Identifiable, Hashable {
    enum Lieu: Int, Sendable, Hashable, CaseIterable, Comparable {
        case application, bibliothèque, personnel, système
        static func < (a: Lieu, b: Lieu) -> Bool { a.rawValue < b.rawValue }
    }
    /// Le chemin absolu.
    let id: String
    let lieu: Lieu
    /// Ce que c'est, en deux ou trois mots : « Caches », « Réglages », « Agent de lancement ».
    let genre: String
    /// Pourquoi Vigyl l'attribue à l'app : « porte son identifiant com.electron.pinokio ».
    let raison: String
    /// Vrai quand le lien est l'identifiant, l'équipe ou le programme ; faux quand c'est le nom.
    let sûr: Bool
    /// Taille sur le disque ; nil quand macOS refuse de la lire.
    let octets: UInt64?
    let fichiers: Int
    let àToi: Bool
    /// Agent de lancement du compte : à arrêter par `launchctl bootout` avant d'être jeté, sinon
    /// launchd relance un programme absent (cause 5 de Mole, « Login items and launchd »).
    let agent: Bool

    var cheminCourt: String { id.replacingOccurrences(of: NSHomeDirectory(), with: "~") }
    var nom: String { (id as NSString).lastPathComponent }
    var sensible: Bool { lieu != .application && RèglesDeNettoyage.estSensible(nom) }
}

nonisolated struct RapportDeTraces: Sendable {
    let app: String
    let nom: String
    let identifiant: String?
    let version: String?
    let équipe: String?
    let traces: [TraceDApp]
    /// Les paquets d'installation (.pkg) dont le reçu porte l'identifiant de l'app : leurs
    /// fichiers hors du paquet appartiennent au système. Montrés, jamais retirés.
    let reçus: [String]
    /// Le jeton Homebrew quand l'app a été installée par `brew install --cask`.
    let cask: String?
    /// Les extensions système que l'app embarque. Jeter des fichiers ne les désactive pas de
    /// façon fiable (cause 4 de Mole) : l'app doit les retirer elle même avant.
    let extensionsSystème: [String]
    /// Les endroits que macOS a refusé de lire : un compte bas veut alors dire « pas le droit de
    /// regarder », pas « rien à retirer ».
    let refusés: [String]
    let durée: Duration
}

nonisolated enum RésultatDeJet: Sendable, Hashable {
    case jeté
    case refusé(String)
}

nonisolated enum Désinstallation {

    // MARK: Ce qui ne se désinstalle pas

    /// Une app d'Apple, une app du système, ou Vigyl lui même : refusé avant toute recherche.
    static func refus(pour chemin: String) -> String? {
        let id = Bundle(path: chemin)?.bundleIdentifier ?? ""
        if chemin.hasPrefix("/System/") || id.hasPrefix("com.apple.") {
            return String(localized: "C'est une app d'Apple. macOS la protège, et certaines lui sont nécessaires.", comment: "Désinstallation refusée")
        }
        if id == Bundle.main.bundleIdentifier || chemin == Bundle.main.bundlePath {
            return String(localized: "Vigyl ne se désinstalle pas lui-même : quitte-le, puis jette-le dans le Finder.", comment: "Désinstallation refusée")
        }
        return nil
    }

    /// Les chemins que Vigyl ne jette JAMAIS, même cochés : le dossier personnel, ses dossiers
    /// standard, ~/Library et chacun de ses dossiers de premier niveau, /Applications, /Library.
    /// Une recherche fausse ne doit pas pouvoir emporter tout un dossier commun.
    static func interdit(_ chemin: String) -> Bool {
        let maison = NSHomeDirectory()
        let communs = ["", "/Library", "/Applications", "/Desktop", "/Documents", "/Downloads", "/Movies",
                       "/Music", "/Pictures", "/Public", "/.Trash", "/.config", "/.cache", "/.local", "/.local/share"]
        if communs.contains(where: { chemin == maison + $0 }) { return true }
        if ["/", "/Applications", "/Library", "/Users", "/Users/Shared", "/System"].contains(chemin) { return true }
        let parent = (chemin as NSString).deletingLastPathComponent
        // Un dossier de premier niveau de ~/Library ou /Library : « Caches », « Preferences ».
        if parent == maison + "/Library" || parent == "/Library" { return true }
        // 3 composants au moins : /Applications/X.app en a 2 après la racine, il passe ;
        // « /Users » ou « /tmp » non.
        return (chemin as NSString).pathComponents.count < 3
    }

    // MARK: Les noms

    /// Minuscules, sans accents, sans espaces ni ponctuation : « Pinokio », « pinokio » et
    /// « .pinokio » donnent tous « pinokio ».
    static func normalise(_ s: String) -> String {
        s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil).filter { $0.isLetter || $0.isNumber }
    }

    /// Des noms que trop d'apps partagent pour lier un dossier à une seule. « Code » est le nom
    /// interne de Visual Studio Code ; « Electron », celui de toute app Electron non renommée.
    static let nomsCommuns: Set<String> = [
        "app", "apps", "application", "applications", "electron", "helper", "update", "updater", "updates",
        "launcher", "data", "cache", "caches", "logs", "log", "library", "support", "default", "shared",
        "user", "users", "config", "local", "share", "temp", "tmp", "node", "python", "java", "code",
        "google", "apple", "microsoft", "adobe", "mozilla", "chrome", "plugins", "settings",
    ]
    /// 4 caractères au moins : en dessous, un nom de dossier coïncide trop souvent.
    static let longueurMinimale = 4

    /// Des identifiants que plusieurs apps portent : une app Electron non renommée s'appelle
    /// `com.github.Electron`, et ses traces seraient celles de toutes les autres.
    static let identifiantsCommuns: Set<String> = ["com.github.electron", "org.python.python", "com.electron.app"]

    private struct Signes {
        var identifiants: [String] = []   // en minuscules, le principal d'abord
        var noms: Set<String> = []        // normalisés
        /// Les noms que l'app DÉCLARE elle même dans son package.json (apps Electron) : Electron
        /// range ses données sous ce nom, pas sous celui du paquet. Normalisés.
        var nomsDéclarés: Set<String> = []
        var équipe: String?
        var exécutable: String?
        let app: String
    }

    // MARK: Recherche

    /// Cherche tout ce que l'app a laissé, sans rien modifier. `progrès` reçoit l'endroit en cours.
    @concurrent
    static func cherche(_ app: String, progrès: @escaping @MainActor @Sendable (String) -> Void) async -> RapportDeTraces {
        let horloge = ContinuousClock()
        let début = horloge.now
        let fm = FileManager.default
        let maison = NSHomeDirectory()
        let paquet = Bundle(path: app)
        let info = paquet?.infoDictionary ?? [:]
        let nomFichier = ((app as NSString).lastPathComponent as NSString).deletingPathExtension

        var s = Signes(app: app)
        if let id = paquet?.bundleIdentifier?.lowercased(), !identifiantsCommuns.contains(id) { s.identifiants.append(id) }
        s.équipe = RegroupementMémoire.équipe(app)
        s.exécutable = info["CFBundleExecutable"] as? String
        for n in [nomFichier, info["CFBundleName"] as? String, info["CFBundleDisplayName"] as? String, s.exécutable].compactMap({ $0 }) {
            let k = normalise(n)
            if k.count >= longueurMinimale, !nomsCommuns.contains(k) { s.noms.insert(k) }
        }
        for n in nomsElectron(app) {
            let k = normalise(n)
            guard k.count >= longueurMinimale, !nomsCommuns.contains(k) else { continue }
            s.nomsDéclarés.insert(k)
            s.nomsDéclarés.insert(k + "updater")
        }
        await progrès(String(localized: "Ce que l'app embarque", comment: "Étape de la recherche d'une désinstallation"))
        var extensionsSystème: [String] = []
        // Les paquets embarqués : aides, éléments de connexion, extensions. Leurs identifiants
        // nomment leurs propres conteneurs (une extension a le sien, distinct de celui de l'app).
        for sous in ["Contents/Library/LoginItems", "Contents/Library/SystemExtensions", "Contents/PlugIns",
                     "Contents/XPCServices", "Contents/Library/LaunchServices", "Contents/Frameworks"] {
            guard let noms = try? fm.contentsOfDirectory(atPath: app + "/" + sous) else { continue }
            for n in noms {
                let chemin = app + "/" + sous + "/" + n
                if sous == "Contents/Library/LaunchServices" {
                    // Un outil d'aide privilégié porte son identifiant comme nom de fichier.
                    let id = n.lowercased()
                    if id.contains("."), !s.identifiants.contains(id) { s.identifiants.append(id) }
                    continue
                }
                guard let id = Bundle(path: chemin)?.bundleIdentifier?.lowercased(), !identifiantsCommuns.contains(id) else { continue }
                if !s.identifiants.contains(id) { s.identifiants.append(id) }
                if sous == "Contents/Library/SystemExtensions" { extensionsSystème.append(id) }
            }
        }

        var traces: [TraceDApp] = []
        var vus = Set<String>()
        var refusés: [String] = []

        func ajoute(_ chemin: String, lieu: TraceDApp.Lieu, genre: String, raison: String, sûr: Bool, agent: Bool = false) async {
            guard !vus.contains(chemin), !interdit(chemin) else { return }
            vus.insert(chemin)
            await progrès(chemin.replacingOccurrences(of: maison, with: "~"))
            let (octets, fichiers) = taille(chemin)
            traces.append(TraceDApp(id: chemin, lieu: lieu, genre: genre, raison: raison, sûr: sûr,
                                    octets: octets, fichiers: fichiers, àToi: àToi(chemin), agent: agent))
        }

        // 1. Le paquet lui même.
        await ajoute(app, lieu: .application, genre: String(localized: "L'application", comment: "Genre d'une trace d'app"),
                     raison: String(localized: "le paquet de l'app", comment: "Raison d'une trace d'app"), sûr: true)

        // 2. ~/Library, endroit par endroit.
        let biblio = maison + "/Library"
        let endroits: [(String, String)] = [
            ("Application Support", String(localized: "Données", comment: "Genre d'une trace d'app")),
            ("Caches", String(localized: "Caches", comment: "Genre d'une trace d'app")),
            ("Preferences", String(localized: "Réglages", comment: "Genre d'une trace d'app")),
            ("Preferences/ByHost", String(localized: "Réglages de ce Mac", comment: "Genre d'une trace d'app")),
            ("Saved Application State", String(localized: "État des fenêtres", comment: "Genre d'une trace d'app")),
            ("HTTPStorages", String(localized: "Stockage web", comment: "Genre d'une trace d'app")),
            ("WebKit", String(localized: "Stockage web", comment: "Genre d'une trace d'app")),
            ("Cookies", String(localized: "Cookies", comment: "Genre d'une trace d'app")),
            ("Logs", String(localized: "Journaux", comment: "Genre d'une trace d'app")),
            ("Application Scripts", String(localized: "Scripts", comment: "Genre d'une trace d'app")),
        ]
        for (dossier, genre) in endroits {
            await progrès("~/Library/" + dossier)
            let racine = biblio + "/" + dossier
            let noms: [String]
            do { noms = try fm.contentsOfDirectory(atPath: racine) } catch {
                if fm.fileExists(atPath: racine) { refusés.append("~/Library/" + dossier) }
                continue
            }
            for n in noms.sorted() {
                if let raison = lienParIdentifiant(n, s) {
                    await ajoute(racine + "/" + n, lieu: .bibliothèque, genre: genre, raison: raison, sûr: true)
                } else if let raison = lienParNom(n, s) {
                    await ajoute(racine + "/" + n, lieu: .bibliothèque, genre: genre, raison: raison, sûr: nomDéclaré(n, s))
                } else if dossier == "Application Support" || dossier == "Caches" || dossier == "Logs" {
                    // Un niveau plus bas, le dossier d'un éditeur : « Application Support/Google/Chrome ».
                    // Seul le sous dossier qui porte le nom est attribué, jamais celui de l'éditeur.
                    guard let sous = try? fm.contentsOfDirectory(atPath: racine + "/" + n) else { continue }
                    for m in sous.sorted() {
                        if let raison = lienParIdentifiant(m, s) {
                            await ajoute(racine + "/" + n + "/" + m, lieu: .bibliothèque, genre: genre, raison: raison, sûr: true)
                        } else if let raison = lienParNom(m, s) {
                            await ajoute(racine + "/" + n + "/" + m, lieu: .bibliothèque, genre: genre, raison: raison, sûr: nomDéclaré(m, s))
                        }
                    }
                }
            }
        }

        // 3. Les conteneurs. macOS 27 refuse de lire ceux des autres apps, et en lister le
        // dossier peut l'être aussi : chaque identifiant se vérifie par son chemin exact.
        await progrès("~/Library/Containers")
        for id in s.identifiants {
            if let n = nomRéel(id, dans: biblio + "/Containers") {
                await ajoute(biblio + "/Containers/" + n, lieu: .bibliothèque,
                             genre: String(localized: "Conteneur", comment: "Genre d'une trace d'app"),
                             raison: String(localized: "porte son identifiant \(id)", comment: "Raison d'une trace d'app"), sûr: true)
            }
        }
        await progrès("~/Library/Group Containers")
        let groupes = biblio + "/Group Containers"
        if let noms = try? fm.contentsOfDirectory(atPath: groupes) {
            var équipeSeule: Bool?
            for n in noms.sorted() {
                let k = n.lowercased()
                if let raison = lienParIdentifiant(n, s) {
                    await ajoute(groupes + "/" + n, lieu: .bibliothèque, genre: String(localized: "Conteneur de groupe", comment: "Genre d'une trace d'app"),
                                 raison: raison, sûr: true)
                } else if let équipe = s.équipe, k.hasPrefix(équipe.lowercased() + ".") {
                    // `ÉQUIPE.quelque.chose` : partagé par TOUTES les apps de cet éditeur. Attribué
                    // seulement si aucune autre de ses apps n'est installée, mesuré une fois.
                    if équipeSeule == nil { équipeSeule = !autreAppDeLÉquipe(équipe, sauf: app) }
                    if équipeSeule == true {
                        await ajoute(groupes + "/" + n, lieu: .bibliothèque, genre: String(localized: "Conteneur de groupe", comment: "Genre d'une trace d'app"),
                                     raison: String(localized: "de son éditeur (équipe \(équipe)), qui n'a aucune autre app installée", comment: "Raison d'une trace d'app"), sûr: false)
                    }
                }
            }
        } else if fm.fileExists(atPath: groupes) {
            refusés.append("~/Library/Group Containers")
        }

        // 4. Les agents de lancement du compte : par nom de fichier, ou par le programme qu'ils lancent.
        await progrès("~/Library/LaunchAgents")
        await agents(dans: biblio + "/LaunchAgents", lieu: .bibliothèque, s, ajoute)

        // 5. Les rapports de plantage, nommés par l'exécutable : « Pinokio-2026-11-10-101112.ips ».
        if let exé = s.exécutable, exé.count >= longueurMinimale {
            await progrès("~/Library/Logs/DiagnosticReports")
            let rapports = biblio + "/Logs/DiagnosticReports"
            for n in ((try? fm.contentsOfDirectory(atPath: rapports)) ?? []).sorted()
                where n.hasPrefix(exé + "-") || n.hasPrefix(exé + "_") {
                await ajoute(rapports + "/" + n, lieu: .bibliothèque, genre: String(localized: "Rapport de plantage", comment: "Genre d'une trace d'app"),
                             raison: String(localized: "nommé par son programme \(exé)", comment: "Raison d'une trace d'app"), sûr: true)
            }
        }

        await progrès("~")
        for racine in [maison, maison + "/.config", maison + "/.cache", maison + "/.local/share"] {
            for n in ((try? fm.contentsOfDirectory(atPath: racine)) ?? []).sorted() where n != "Library" {
                if let raison = lienParNom(n, s) {
                    await ajoute(racine + "/" + n, lieu: .personnel, genre: String(localized: "Dossier personnel", comment: "Genre d'une trace d'app"),
                                 raison: raison, sûr: false)
                }
            }
        }

        for (dossier, genre) in [("/Library/Application Support", String(localized: "Données du système", comment: "Genre d'une trace d'app")),
                                 ("/Library/Caches", String(localized: "Caches du système", comment: "Genre d'une trace d'app")),
                                 ("/Library/Preferences", String(localized: "Réglages du système", comment: "Genre d'une trace d'app")),
                                 ("/Library/Logs", String(localized: "Journaux du système", comment: "Genre d'une trace d'app")),
                                 ("/Library/PrivilegedHelperTools", String(localized: "Outil d'aide privilégié", comment: "Genre d'une trace d'app")),
                                 ("/Users/Shared", String(localized: "Dossier partagé", comment: "Genre d'une trace d'app"))] {
            await progrès(dossier)
            for n in ((try? fm.contentsOfDirectory(atPath: dossier)) ?? []).sorted() {
                if let raison = lienParIdentifiant(n, s) {
                    await ajoute(dossier + "/" + n, lieu: .système, genre: genre, raison: raison, sûr: true)
                } else if let raison = lienParNom(n, s) {
                    await ajoute(dossier + "/" + n, lieu: .système, genre: genre, raison: raison, sûr: nomDéclaré(n, s))
                }
            }
        }
        for dossier in ["/Library/LaunchAgents", "/Library/LaunchDaemons"] {
            await progrès(dossier)
            await agents(dans: dossier, lieu: .système, s, ajoute)
        }

        // 8. Les reçus d'installation et Homebrew : montrés, jamais retirés par Vigyl.
        await progrès(String(localized: "Reçus d'installation", comment: "Étape de la recherche d'une désinstallation"))
        var reçus: [String] = []
        if !s.identifiants.isEmpty, let r = try? await Commande.lance("/usr/sbin/pkgutil", ["--pkgs"]) {
            for ligne in r.sortie.split(separator: "\n").map(String.init) {
                let k = ligne.lowercased()
                if s.identifiants.contains(where: { k == $0 || k.hasPrefix($0 + ".") }) || s.noms.contains(normalise(ligne)) {
                    reçus.append(ligne)
                }
            }
        }
        var cask: String?
        for caskroom in ["/opt/homebrew/Caskroom", "/usr/local/Caskroom"] {
            for jeton in (try? fm.contentsOfDirectory(atPath: caskroom)) ?? [] where s.noms.contains(normalise(jeton)) {
                cask = jeton
            }
        }

        let triées = traces.sorted { a, b in
            a.lieu != b.lieu ? a.lieu < b.lieu : (a.octets ?? 0) > (b.octets ?? 0)
        }
        return RapportDeTraces(app: app, nom: IndexDesApps.nom(info) ?? nomFichier,
                               identifiant: paquet?.bundleIdentifier, version: info["CFBundleShortVersionString"] as? String,
                               équipe: s.équipe, traces: triées, reçus: reçus, cask: cask,
                               extensionsSystème: extensionsSystème, refusés: refusés, durée: horloge.now - début)
    }

    /// Le lien le plus sûr : le nom de l'entrée EST un identifiant de l'app, ou commence par lui
    /// suivi d'un point (`id.plist`, `id.savedState`, `id.ShipIt`, `id.binarycookies`).
    private static func lienParIdentifiant(_ nom: String, _ s: Signes) -> String? {
        let k = nom.lowercased()
        for id in s.identifiants {
            // « group.net.whatsapp.WhatsApp.shared » : le groupe de l'app, avec un nom à elle derrière.
            if k == id || k.hasPrefix(id + ".") || k == "group." + id || k.hasPrefix("group." + id + ".")
                || (s.équipe.map { k == $0.lowercased() + "." + id } ?? false) {
                return String(localized: "porte son identifiant \(id)", comment: "Raison d'une trace d'app")
            }
        }
        return nil
    }

    /// Le nom exact, extension retirée : `Pinokio`, `pinokio`, `.pinokio`, `Pinokio.plist`.
    private static func lienParNom(_ nom: String, _ s: Signes) -> String? {
        let entier = normalise(nom)
        let sansExtension = normalise((nom as NSString).deletingPathExtension)
        if s.nomsDéclarés.contains(entier) || s.nomsDéclarés.contains(sansExtension) {
            return String(localized: "porte le nom que l'app déclare dans son package.json", comment: "Raison d'une trace d'app")
        }
        guard s.noms.contains(entier) || s.noms.contains(sansExtension) else { return nil }
        return String(localized: "porte son nom, sans son identifiant : vérifie que c'est bien elle", comment: "Raison d'une trace d'app")
    }

    /// Vrai quand le nom est un nom déclaré par l'app : attribution sûre, l'app l'a écrit elle même.
    private static func nomDéclaré(_ nom: String, _ s: Signes) -> Bool {
        s.nomsDéclarés.contains(normalise(nom)) || s.nomsDéclarés.contains(normalise((nom as NSString).deletingPathExtension))
    }

    /// Le `name` et le `productName` du package.json d'une app Electron, lus dans
    /// Contents/Resources/app/package.json ou dans l'archive app.asar, sans rien décompresser :
    /// l'archive commence par deux entiers de 4 octets (le second, la taille de l'en tête), puis
    /// l'en tête, un JSON précédé de sa taille, qui donne la position de chaque fichier.
    static func nomsElectron(_ app: String) -> [String] {
        let ressources = app + "/Contents/Resources"
        var données: Data?
        if let d = FileManager.default.contents(atPath: ressources + "/app/package.json") { données = d }
        else if let h = FileHandle(forReadingAtPath: ressources + "/app.asar") {
            defer { try? h.close() }
            données = paquetDansAsar(h)
        }
        guard let données, let json = try? JSONSerialization.jsonObject(with: données) as? [String: Any] else { return [] }
        return [json["name"] as? String, json["productName"] as? String].compactMap { $0 }
    }

    /// 16 Mo : au delà, l'en tête n'est pas celui d'une archive asar (le plus gros vu dans les
    /// apps Electron courantes fait quelques Mo).
    private static let enTêteAsarMaximal = 16 * 1_048_576
    /// 1 Mo : un package.json plus gros n'est pas un package.json.
    private static let packageMaximal = 1_048_576

    private static func paquetDansAsar(_ h: FileHandle) -> Data? {
        func entier(_ d: Data, _ i: Int) -> Int {
            guard d.count >= i + 4 else { return -1 }
            return d.subdata(in: i..<(i + 4)).withUnsafeBytes { Int(UInt32(littleEndian: $0.loadUnaligned(as: UInt32.self))) }
        }
        guard let tête = try? h.read(upToCount: 8), tête.count == 8 else { return nil }
        let tailleEnTête = entier(tête, 4)
        guard tailleEnTête > 8, tailleEnTête < enTêteAsarMaximal,
              let enTête = try? h.read(upToCount: tailleEnTête), enTête.count == tailleEnTête else { return nil }
        let longueurJSON = entier(enTête, 4)
        guard longueurJSON > 0, 8 + longueurJSON <= enTête.count,
              let arbre = try? JSONSerialization.jsonObject(with: enTête.subdata(in: 8..<(8 + longueurJSON))) as? [String: Any],
              let fichiers = arbre["files"] as? [String: Any],
              let paquet = fichiers["package.json"] as? [String: Any],
              let taille = paquet["size"] as? Int, taille > 0, taille < packageMaximal,
              let décalage = Int((paquet["offset"] as? String) ?? "") else { return nil }
        do {
            try h.seek(toOffset: UInt64(8 + tailleEnTête + décalage))
            return try h.read(upToCount: taille)
        } catch { return nil }
    }

    /// Le nom réel d'un conteneur, dont la casse peut différer de l'identifiant mis en minuscules.
    /// SANS LIRE LE DOSSIER DES CONTENEURS : le parcourir peut faire demander une autorisation par
    /// macOS (même raison que ~/Library dans Ménage). APFS est insensible à la casse par défaut,
    /// donc l'identifiant en minuscules trouve le dossier, et `.nameKey` rend son nom réel.
    private static func nomRéel(_ id: String, dans racine: String) -> String? {
        let url = URL(fileURLWithPath: racine + "/" + id)
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        return (try? url.resourceValues(forKeys: [.nameKey]))?.name ?? id
    }

    private static func agents(dans dossier: String, lieu: TraceDApp.Lieu, _ s: Signes,
                               _ ajoute: (String, TraceDApp.Lieu, String, String, Bool, Bool) async -> Void) async {
        let genre = lieu == .système ? String(localized: "Service du système", comment: "Genre d'une trace d'app")
                                     : String(localized: "Agent de lancement", comment: "Genre d'une trace d'app")
        for n in ((try? FileManager.default.contentsOfDirectory(atPath: dossier)) ?? []).sorted() where n.hasSuffix(".plist") {
            let chemin = dossier + "/" + n
            if let raison = lienParIdentifiant(n, s) {
                await ajoute(chemin, lieu, genre, raison, true, lieu == .bibliothèque)
                continue
            }
            // Le programme lancé, lu dans le plist : s'il est DANS le paquet de l'app, l'agent est à elle.
            guard let d = NSDictionary(contentsOfFile: chemin) else { continue }
            let programme = (d["Program"] as? String) ?? ((d["ProgramArguments"] as? [String])?.first)
            if let p = programme, p.hasPrefix(s.app + "/") {
                await ajoute(chemin, lieu, genre, String(localized: "lance un programme de l'app", comment: "Raison d'une trace d'app"), true, lieu == .bibliothèque)
            }
        }
    }

    /// Vrai si une autre app installée est signée par la même équipe.
    private static func autreAppDeLÉquipe(_ équipe: String, sauf app: String) -> Bool {
        for racine in ["/Applications", NSHomeDirectory() + "/Applications"] {
            for n in (try? FileManager.default.contentsOfDirectory(atPath: racine)) ?? [] where n.hasSuffix(".app") {
                let chemin = racine + "/" + n
                if chemin != app, RegroupementMémoire.équipe(chemin) == équipe { return true }
            }
        }
        return false
    }

    /// Taille allouée et nombre de fichiers ; taille nil quand macOS refuse la lecture.
    static func taille(_ chemin: String) -> (UInt64?, Int) {
        let url = URL(fileURLWithPath: chemin)
        let clés: Set<URLResourceKey> = [.isRegularFileKey, .isDirectoryKey, .totalFileAllocatedSizeKey, .fileAllocatedSizeKey, .isSymbolicLinkKey]
        guard let v = try? url.resourceValues(forKeys: clés) else { return (nil, 0) }
        if v.isSymbolicLink == true { return (0, 1) }
        if v.isDirectory != true { return (UInt64(v.totalFileAllocatedSize ?? v.fileAllocatedSize ?? 0), 1) }
        guard (try? FileManager.default.contentsOfDirectory(atPath: chemin)) != nil else { return (nil, 0) }
        var octets: UInt64 = 0
        var fichiers = 0
        let énum = FileManager.default.enumerator(at: url, includingPropertiesForKeys: Array(clés), options: [])
        while let u = énum?.nextObject() as? URL {
            if fichiers % 4_096 == 0, Task.isCancelled { break }
            guard let w = try? u.resourceValues(forKeys: clés), w.isRegularFile == true else { continue }
            fichiers += 1
            octets += UInt64(w.totalFileAllocatedSize ?? w.fileAllocatedSize ?? 0)
        }
        return (octets, fichiers)
    }

    private static func àToi(_ chemin: String) -> Bool {
        let fm = FileManager.default
        guard let a = try? fm.attributesOfItem(atPath: chemin),
              (a[.ownerAccountID] as? NSNumber)?.uint32Value == getuid() else { return false }
        return fm.isWritableFile(atPath: (chemin as NSString).deletingLastPathComponent)
    }

    // MARK: Ce qui tourne

    /// Les programmes en cours dont l'exécutable est DANS le paquet de l'app : l'app, ses aides
    /// (« Pinokio Helper (Renderer) »), ses agents. Jeter le paquet pendant qu'ils tournent les
    /// laisse vivre jusqu'à leur fin, et certains se relancent.
    /// Une seule lecture des programmes pour toutes les apps.
    static func enCours(_ apps: [String]) -> [String: [ProcessusVu]] {
        let tous = Processus.tous(avecArguments: true).filter { $0.uid == getuid() }
        var d: [String: [ProcessusVu]] = [:]
        for a in apps { let l = tous.filter { $0.chemin.hasPrefix(a + "/") }; if !l.isEmpty { d[a] = l } }
        return d
    }

    // MARK: Le jet

    /// Ce qu'il advient de chaque chemin, et la réponse du Finder s'il a fallu passer par lui.
    struct Bilan: Sendable { var résultats: [String: RésultatDeJet] = [:]; var finder: CorbeilleDuFinder.Issue? }

    @concurrent
    static func jette(_ parApp: [(app: String, traces: [TraceDApp])],
                      finder: @Sendable ([String]) async -> CorbeilleDuFinder.Issue = CorbeilleDuFinder.jette) async -> Bilan {
        var b = Bilan()
        let fm = FileManager.default
        /// Vrai si macOS a refusé pour une question de droit : le Finder, lui, peut le demander.
        func essaie(_ t: TraceDApp) -> Bool {
            do {
                try fm.trashItem(at: URL(fileURLWithPath: t.id), resultingItemURL: nil)
                b.résultats[t.id] = fm.fileExists(atPath: t.id)
                    ? .refusé(String(localized: "Toujours là après la corbeille.", comment: "Refus d'une trace")) : .jeté
                return false
            } catch {
                b.résultats[t.id] = .refusé(explication(error, t))
                return refusDeDroit(error)
            }
        }

        // 1. Les paquets des apps, et tout ce qui est au système.
        var auFinder: [String] = []
        for t in parApp.flatMap(\.traces) where b.résultats[t.id] == nil {
            if interdit(t.id) {
                b.résultats[t.id] = .refusé(String(localized: "Vigyl ne jette pas ce chemin.", comment: "Refus d'une trace"))
            } else if !t.àToi {
                if !auFinder.contains(t.id) { auFinder.append(t.id) }
            } else if t.lieu == .application, essaie(t) { auFinder.append(t.id) }
        }
        if !auFinder.isEmpty {
            let issue = await finder(auFinder)
            b.finder = issue
            // Le Finder peut n'en avoir fait qu'une partie : c'est le disque qui répond, pas son code.
            for c in auFinder { b.résultats[c] = fm.fileExists(atPath: c) ? .refusé(pourquoi(issue)) : .jeté }
        }

        // 2. Le reste, app par app : les agents d'abord, arrêtés avant d'être jetés, sinon launchd relance
        // un programme absent.
        for (app, traces) in parApp {
            let reste = traces.filter { $0.àToi && $0.lieu != .application && b.résultats[$0.id] == nil }
            if let r = b.résultats[app], r != .jeté {
                for t in reste { b.résultats[t.id] = .refusé(String(localized: "Laissé en place : l'app est toujours là.", comment: "Refus d'une trace")) }
                continue
            }
            for t in reste.filter(\.agent) + reste.filter({ !$0.agent }) {
                // `try?` : un agent déjà arrêté rend une erreur sans conséquence.
                if t.agent { _ = try? await Commande.lance("/bin/launchctl", ["bootout", "gui/\(getuid())", t.id]) }
                _ = essaie(t)
            }
        }
        return b
    }

    private static func pourquoi(_ i: CorbeilleDuFinder.Issue) -> String {
        switch i {
        case .annulé: String(localized: "Tu as annulé dans la fenêtre du Finder.", comment: "Refus d'une trace")
        case .interdit: String(localized: "macOS n'autorise pas Vigyl à demander au Finder. Autorise le dans Réglages Système, Confidentialité et sécurité, Automatisation, ou jette l'app dans le Finder.", comment: "Refus d'une trace")
        case .fait: String(localized: "Toujours là après la corbeille.", comment: "Refus d'une trace")
        case .échec(let n): String(localized: "Le Finder a refusé, erreur \(n). Jette-le dans le Finder.", comment: "Refus d'une trace ; un numéro d'erreur")
        }
    }

    private static func refusDeDroit(_ erreur: Error) -> Bool {
        let e = erreur as NSError
        let sousJacente = e.userInfo[NSUnderlyingErrorKey] as? NSError
        return e.code == NSFileWriteNoPermissionError || sousJacente?.code == Int(EPERM) || sousJacente?.code == Int(EACCES)
    }

    private static func explication(_ erreur: Error, _ t: TraceDApp) -> String {
        guard refusDeDroit(erreur) else { return erreur.localizedDescription }
        if t.lieu == .application {
            return String(localized: "macOS a refusé. Autorise Vigyl dans Réglages Système, Confidentialité et sécurité, Gestion des apps, ou jette l'app dans le Finder.", comment: "Refus d'une trace")
        }
        if t.id.contains("/Library/Containers/") || t.id.contains("/Library/Group Containers/") {
            return String(localized: "macOS protège les données de cette app contre les autres apps. Jette ce dossier dans le Finder.", comment: "Refus d'une trace")
        }
        return String(localized: "macOS a refusé. Jette-le dans le Finder.", comment: "Refus d'une trace")
    }
}
