//  ListeDeLaBarre.swift
//  Vigyl
//
//  LA LISTE « AUTORISER DANS LA BARRE DES MENUS » DE MACOS 27, celle de Réglages Système.
//
//  LE FORMAT N'EST PAS DOCUMENTÉ, donc rien n'est supposé : la moindre forme inattendue rend nil, et la
//  page dit qu'elle ne sait pas faire sur cette version. Vigyl ne change que `isAllowed` des lignes
//  demandées, relit la liste juste avant d'écrire, et relit après pour vérifier.

import AppKit

/// Une app qui a posé une icône dans la barre, telle que macOS la connaît.
nonisolated struct IcôneTierce: Identifiable, Sendable, Hashable {
    /// « com.exemple.app », ou le chemin du programme pour une app hors des dossiers habituels.
    let id: String
    let autorisée: Bool
    /// Les identifiants et chemins des programmes qui portent ses icônes.
    let porteurs: [String]
}

nonisolated enum ListeDeLaBarre {
    enum Refus: Error, Sendable, Equatable {
        /// Sans l'accès complet au disque, macOS demanderait une autorisation à chaque lecture.
        case accès
        /// La liste n'a pas la forme connue : macOS a changé, on n'y touche pas.
        case format
        /// L'écriture n'a pas été gardée.
        case écriture
    }

    static let clé = "trackedApplications"
    static var domaine: CFString {
        (NSHomeDirectory() + "/Library/Group Containers/group.com.apple.controlcenter/Library/Preferences/group.com.apple.controlcenter") as CFString
    }

    // MARK: Lire

    static func lis() throws(Refus) -> [IcôneTierce] { try décode(brute()) }

    static func brute() throws(Refus) -> Data {
        guard AnalyseDeNettoyage.accèsCompletAuDisque() else { throw .accès }
        CFPreferencesSynchronize(domaine, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
        guard let d = CFPreferencesCopyValue(clé as CFString, domaine, kCFPreferencesCurrentUser, kCFPreferencesAnyHost) as? Data else { throw .format }
        return d
    }

    /// Une table écrite à plat par Swift : clé, valeur, clé, valeur.
    static func décode(_ d: Data) throws(Refus) -> [IcôneTierce] {
        try paires(d).map { IcôneTierce(id: $0.id, autorisée: $0.fiche["isAllowed"] as? Bool ?? true, porteurs: ($0.fiche["menuItemLocations"] as? [Any] ?? []).compactMap(nom)) }
    }

    private static func paires(_ d: Data) throws(Refus) -> [(id: String, fiche: NSMutableDictionary)] {
        guard let l = (try? PropertyListSerialization.propertyList(from: d, options: .mutableContainers, format: nil)) as? [Any], l.count % 2 == 0 else { throw .format }
        return try deux(l)
    }
    private static func deux(_ l: [Any]) throws(Refus) -> [(id: String, fiche: NSMutableDictionary)] {
        var r: [(id: String, fiche: NSMutableDictionary)] = []
        for i in stride(from: 0, to: l.count, by: 2) {
            guard let id = nom(l[i]), let f = l[i + 1] as? NSMutableDictionary, f["isAllowed"] is Bool, let dedans = f["location"], nom(dedans) == id else { throw .format }
            r.append((id, f))
        }
        return r
    }

    /// `{bundle: {_0: id}}` ou `{adhocBinary: {_0: {relative: "file:///…"}}}`.
    private static func nom(_ x: Any) -> String? {
        guard let d = x as? [String: Any], d.count == 1, let (genre, v) = d.first, let c = (v as? [String: Any])?["_0"] else { return nil }
        switch genre {
        case "bundle": return c as? String
        case "adhocBinary": return ((c as? [String: Any])?["relative"] as? String).flatMap { URL(string: $0)?.path(percentEncoded: false) }
        default: return nil
        }
    }

    // MARK: Le droit d'écrire

    @concurrent
    static func éprouve() async -> Bool? {
        guard (try? brute()) != nil else { return nil }
        let début = Date()
        for v in [UUID().uuidString as CFString, nil] {
            CFPreferencesSetValue("com.emm.Vigyl.essai" as CFString, v, domaine, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
            CFPreferencesSynchronize(domaine, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
        }
        // 1 s : le journal reçoit la ligne quelques dixièmes après le refus.
        try? await Task.sleep(for: .seconds(1))
        return await journal(depuis: début, "process == \"cfprefsd\" AND eventMessage CONTAINS \"rejecting write\" AND eventMessage CONTAINS \"group.com.apple.controlcenter\"").map { !$0.contains("[\(getpid())]") }
    }

    /// MenuBarAgent a t il entendu un changement depuis cette date ? Il l'écrit lui même : « Preferences: changed
    /// 'trackedApplications' », moins de 50 ms après l'écriture (mesuré quatre fois sur quatre).
    @concurrent
    static func entendu(depuis d: Date) async -> Bool? {
        try? await Task.sleep(for: .seconds(1))
        return await journal(depuis: d, "process == \"MenuBarAgent\" AND eventMessage CONTAINS \"changed 'trackedApplications'\"").map { $0.contains("MenuBarAgent[") }
    }

    @concurrent
    static func fuséeRecréée(depuis d: Date) async -> Bool? {
        await journal(depuis: d, "process == \"GamePolicyAgent\" AND eventMessage BEGINSWITH \"Requesting scene\" AND eventMessage CONTAINS \"com.apple.appkit.status-items\"").map { $0.contains("GamePolicyAgent[") }
    }

    private static func journal(depuis d: Date, _ filtre: String) async -> String? {
        let s = Int(Date().timeIntervalSince(d).rounded(.up)) + 1
        guard let r = try? await Commande.lance("/usr/bin/log", ["show", "--last", "\(s)s", "--style", "compact", "--predicate", filtre], délaiMaximal: 30), r.code == 0 else { return nil }
        return r.sortie
    }

    /// Relance le programme de macOS qui dessine la barre : elle s'efface environ une seconde, et il relit la
    /// liste. launchd le rouvre tout seul.
    static func relanceLaBarre() {
        guard let a = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.MenuBarAgent").first else { return }
        kill(a.processIdentifier, SIGTERM)
    }

    // MARK: Écrire

    /// Change l'interrupteur des apps demandées, et d'elles seules. Rend celles qui ont changé.
    @discardableResult
    static func pose(_ voulu: [String: Bool]) throws(Refus) -> Set<String> {
        guard !voulu.isEmpty else { return [] }
        let avant = try brute()
        let (après, changées, soignées) = try change(avant, voulu, copies: copiesOuvertes(Set(voulu.keys)))
        guard !changées.isEmpty || !soignées.isEmpty else { return [] }
        CFPreferencesSetValue(clé as CFString, après as CFData, domaine, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
        guard CFPreferencesSynchronize(domaine, kCFPreferencesCurrentUser, kCFPreferencesAnyHost) else { throw .écriture }
        let lu = Dictionary(try lis().map { ($0.id, $0.autorisée) }) { a, _ in a }
        guard changées.allSatisfy({ lu[$0] == voulu[$0] }) else { throw .écriture }
        return changées
    }

    // MARK: La copie qui tourne

    /// L'exécutable de chaque copie ouverte, par identifiant.
    static func copiesOuvertes(_ ids: Set<String>) -> [String: Set<String>] {
        var r: [String: Set<String>] = [:]
        for a in NSWorkspace.shared.runningApplications {
            guard let id = a.bundleIdentifier, ids.contains(id), let p = a.executableURL?.path(percentEncoded: false) else { continue }
            r[id, default: []].insert(p)
        }
        return r
    }

    static func porteursManquants(_ id: String, _ connus: Set<String>, _ copies: Set<String>) -> [[String: Any]] {
        var r: [[String: Any]] = [], identifiant = false
        for c in copies.sorted() {
            let rangée = c.hasPrefix("/Applications/") || c.hasPrefix("/System/")
            guard !connus.contains(rangée ? id : c) else { continue }
            if !connus.contains(id) { identifiant = true }
            if !connus.contains(c) { r.append(["adhocBinary": ["_0": ["relative": URL(fileURLWithPath: c).absoluteString]]]) }
        }
        return (identifiant ? [["bundle": ["_0": id]]] : []) + r
    }

    // MARK: L'indicateur « une app contrôle les autres »

    /// L'icône de macOS 27.3 : deux carrés et un pointeur, tant qu'une app voit ou commande les autres. Elle est
    /// à ce programme d'Apple, absent de la liste tant que personne ne l'y met.
    static let indicateur = "com.apple.accessibility.AXVisualSupportAgent"

    static let modeJeu = "com.apple.GamePolicyAgent"
    static let cheminDuModeJeu = "/usr/libexec/GamePolicyAgent"
    /// Les icônes de macOS que Vigyl doit inscrire lui même avant de les ranger.
    static let deMacOS = [indicateur, modeJeu]

    /// Ajoute la ligne d'une icône de macOS, permise. Rend faux si elle y est déjà. Une ligne posée d'emblée éteinte n'a
    /// pas été essayée : la barre retire l'icône quand l'interrupteur PASSE d'allumé à éteint (mesuré, 27.3.1).
    static func inscris(_ id: String) throws(Refus) -> Bool {
        let d = try brute()
        guard try !décode(d).contains(where: { $0.id == id }) else { return false }
        guard var l = (try? PropertyListSerialization.propertyList(from: d, format: nil)) as? [Any] else { throw .format }
        let lieu: [String: Any] = ["bundle": ["_0": id]]
        let porteur: [String: Any] = id == modeJeu ? ["adhocBinary": ["_0": ["relative": URL(fileURLWithPath: cheminDuModeJeu).absoluteString]]] : lieu
        l += [lieu, ["isAllowed": true, "location": lieu, "menuItemLocations": [porteur]] as [String: Any]]
        guard let r = try? PropertyListSerialization.data(fromPropertyList: l, format: .binary, options: 0) else { throw .format }
        CFPreferencesSetValue(clé as CFString, r as CFData, domaine, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
        guard CFPreferencesSynchronize(domaine, kCFPreferencesCurrentUser, kCFPreferencesAnyHost), try lis().contains(where: { $0.id == id }) else { throw .écriture }
        return true
    }

    /// Les apps qui ont vu ou commandé les autres depuis une heure, la plus récente d'abord : la liste que macOS
    /// tient pour ce même indicateur (`DisplayInUseState`, non documentée). Vide si elle change de forme.
    static func quiContrôle() -> [String] {
        guard let d = NSDictionary(contentsOfFile: NSHomeDirectory() + "/Library/Preferences/com.apple.universalaccess.plist")?["DisplayInUseState"] as? Data,
              let p = (try? PropertyListSerialization.propertyList(from: d, format: nil)) as? [String: Any], let u = p["usage"] as? [[String: Any]] else { return [] }
        // Les dates sont en secondes depuis le démarrage (mesuré : 23 s d'écart avec `systemUptime`).
        let limite = ProcessInfo.processInfo.systemUptime - 3600
        var dernier: [String: Double] = [:]
        for x in u {
            guard let nom = (x["source"] as? [String: Any])?["displayName"] as? String, let t = ((x["usage"] as? [String: Any])?["lastUsageTime"] as? NSNumber)?.doubleValue, t > limite else { continue }
            dernier[nom] = max(dernier[nom] ?? 0, t)
        }
        return dernier.sorted { $0.value > $1.value }.map(\.key)
    }

    /// Le programme du mode Jeu n'est pas une app : macOS ne le donne pas avec les autres. 9 ms pour 1 058 programmes (mesuré),
    /// donc au clic seulement, et hors du fil principal.
    @concurrent
    static func processusDuModeJeu() async -> [pid_t] {
        var pids = [pid_t](repeating: 0, count: 8_192)
        let n = Int(proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.stride)))
        return pids.prefix(max(0, n)).filter { pid in
            var c = [CChar](repeating: 0, count: Int(MAXPATHLEN))
            return proc_pidpath(pid, &c, UInt32(c.count)) > 0 && String(cString: c) == cheminDuModeJeu
        }
    }

    /// La même liste, avec les seuls interrupteurs demandés changés, et leurs porteurs complétés s'ils désignent une autre copie.
    /// Séparé de l'écriture pour se vérifier.
    static func change(_ d: Data, _ voulu: [String: Bool], copies: [String: Set<String>] = [:]) throws(Refus) -> (Data, changées: Set<String>, soignées: Set<String>) {
        guard let l = (try? PropertyListSerialization.propertyList(from: d, options: .mutableContainers, format: nil)) as? [Any], l.count % 2 == 0 else { throw .format }
        var changées = Set<String>(), soignées = Set<String>()
        for (id, fiche) in try deux(l) {
            guard let v = voulu[id] else { continue }
            if let c = copies[id] {
                let porteurs = fiche["menuItemLocations"] as? [Any] ?? []
                let manquants = porteursManquants(id, Set(porteurs.compactMap(nom)), c)
                if !manquants.isEmpty {
                    // Un chemin dont le fichier n'existe plus ne porte rien. Sans ce tri, une app qui change de dossier à chaque
                    // version (Discord) allongerait la ligne à chaque mise à jour.
                    let vivants = porteurs.filter { p in nom(p).map { !$0.hasPrefix("/") || FileManager.default.fileExists(atPath: $0) } ?? true }
                    fiche["menuItemLocations"] = vivants + manquants
                    soignées.insert(id)
                }
            }
            guard fiche["isAllowed"] as? Bool != v else { continue }
            fiche["isAllowed"] = v
            changées.insert(id)
        }
        guard let r = try? PropertyListSerialization.data(fromPropertyList: l, format: .binary, options: 0) else { throw .format }
        return (r, changées, soignées)
    }
}
