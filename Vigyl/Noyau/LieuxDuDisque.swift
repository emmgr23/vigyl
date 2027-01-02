//  LieuxDuDisque.swift
//  Vigyl

import Darwin
import Foundation
import UniformTypeIdentifiers

nonisolated enum LieuxDuDisque {
    /// Les dossiers suivis, et combien de niveaux dessous font un lieu. Le chemin le plus long gagne.
    static func règles(_ m: String, accèsComplet: Bool) -> [(dossier: String, niveaux: Int)] {
        let b = m + "/Library", x = b + "/Developer/Xcode"
        return [
            (x + "/DerivedData", 1), (x + "/iOS DeviceSupport", 1), (x + "/watchOS DeviceSupport", 1), (x + "/tvOS DeviceSupport", 1), (x + "/visionOS DeviceSupport", 1), (x + "/macOS DeviceSupport", 1),
            (x + "/UserData", 1), (x, 1), (b + "/Developer/CoreSimulator/Devices", 1), (b + "/Developer/CoreSimulator", 1), (b + "/Developer", 1),
            (b + "/Application Support", 1), (b + "/Caches", 1), (b + "/Containers", 1), (b + "/Group Containers", 1), (b, 1),
            (m + "/.cache/huggingface/hub", 1), (m + "/.cache", 1), (m + "/Desktop", 3), (m + "/Documents", 3), (m, 1),
            ("/Applications", 1), ("/Library/Application Support", 1), ("/Library/Developer", 1), ("/Library", 1),
            ("/opt/homebrew", 1), ("/opt", 1), ("/usr/local", 1), ("/Users/Shared", 1), ("/private/var/folders", 0),
        ]
        // Sans l'accès complet au disque, macOS demanderait une autorisation pour chaque app : non suivis.
        .filter { r in accèsComplet || !(r.0 == b + "/Containers" || r.0 == b + "/Group Containers") }
        .sorted { $0.0.count > $1.0.count }
    }

    /// Ce que macOS garde pour les seules apps autorisées.
    static func réservé(_ chemin: String, _ m: String) -> Bool {
        chemin == m + "/.Trash" || chemin == m + "/Library/Containers" || chemin == m + "/Library/Group Containers" || chemin == m + "/Library/Daemon Containers"
    }

    /// Les fichiers posés directement dans un dossier qui contient des lieux : « Bureau/. ».
    static let posés = "/."

    /// Le lieu d'un DOSSIER ; nil hors de ce qui est suivi.
    static func lieu(de dossier: String, _ règles: [(dossier: String, niveaux: Int)]) -> String? {
        var d = Substring(dossier)
        while d.count > 1, d.last == "/" { d = d.dropLast() }
        guard let r = règles.first(where: { d == $0.dossier || (d.hasPrefix($0.dossier) && d.dropFirst($0.dossier.count).first == "/") }) else { return nil }
        if r.niveaux == 0 { return r.dossier }
        let reste = d.dropFirst(r.dossier.count).split(separator: "/")
        guard reste.count >= r.niveaux else { return String(d) + posés }
        return r.dossier + "/" + reste.prefix(r.niveaux).joined(separator: "/")
    }

    /// Tous les lieux qui existent sous un dossier, sans rien peser.
    static func tous(sous dossier: String, _ règles: [(dossier: String, niveaux: Int)], accèsComplet: Bool) -> [String] {
        if !accèsComplet, réservé(dossier, NSHomeDirectory()) { return [] }
        guard let l = lieu(de: dossier, règles) else { return [] }
        guard l.hasSuffix(posés) else { return l == dossier ? [l] : [] }
        var trouvés = [l]
        for s in sousDossiers(dossier) { trouvés += tous(sous: s, règles, accèsComplet: accèsComplet) }
        return trouvés
    }

    /// Les racines qu'on parcourt au premier relevé : celles qu'aucune autre ne contient.
    static func racines(_ règles: [(dossier: String, niveaux: Int)]) -> [String] {
        let d = règles.map(\.dossier).filter { FileManager.default.fileExists(atPath: $0) }
        return d.filter { r in !d.contains { $0 != r && r.hasPrefix($0 + "/") } }.sorted()
    }

    static func sousDossiers(_ dossier: String) -> [String] {
        guard let d = opendir(dossier) else { return [] }
        defer { closedir(d) }
        var l: [String] = []
        while let e = readdir(d) {
            let nom = withUnsafeBytes(of: &e.pointee.d_name) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
            // DT_DIR seulement : un lien symbolique n'est jamais suivi.
            if e.pointee.d_type == DT_DIR, nom != ".", nom != ".." { l.append(dossier + "/" + nom) }
        }
        return l
    }

    // MARK: Peser

    struct Nouveau: Codable, Sendable, Hashable { let chemin: String; let octets: UInt64 }
    struct Pesée: Sendable {
        var octets: UInt64 = 0
        /// Les plus gros fichiers nés depuis la date demandée, 3 au plus : ce sont eux qui disent quoi.
        var nouveaux: [Nouveau] = []
        /// Ce qui est né, par heure : sert à raconter les jours d'avant l'installation.
        var parHeure: [Int: UInt64] = [:]
        var fichiers = 0
    }

    /// 50 Mo : un fichier plus petit n'explique pas une baisse qu'on remarque.
    static let grosNouveau: UInt64 = 50 * 1_000_000

    /// nil : le lieu n'existe plus. `depuis` : la date de la pesée d'avant.
    static func pèse(_ lieu: String, depuis: Int) -> Pesée? {
        let posésSeuls = lieu.hasSuffix(posés)
        let chemin = posésSeuls ? String(lieu.dropLast(posés.count)) : lieu
        var s = stat()
        guard lstat(chemin, &s) == 0, s.st_mode & S_IFMT == S_IFDIR, let c = strdup(chemin) else { return nil }
        defer { free(c) }
        var p = Pesée()
        var racines: [UnsafeMutablePointer<CChar>?] = [c, nil]
        guard let f = fts_open(&racines, FTS_PHYSICAL | FTS_NOCHDIR | FTS_XDEV, nil) else { return p }
        defer { fts_close(f) }
        var liés = Set<UInt64>()
        var vus = 0
        while let e = fts_read(f) {
            vus += 1
            if vus & 4_095 == 0, Task.isCancelled { break }
            let genre = Int32(e.pointee.fts_info)
            if posésSeuls, genre == FTS_D, e.pointee.fts_level > 0 { fts_set(f, e, FTS_SKIP); continue }
            guard genre == FTS_F, let t = e.pointee.fts_statp else { continue }
            if t.pointee.st_nlink > 1, !liés.insert(t.pointee.st_ino).inserted { continue }
            let o = UInt64(max(0, t.pointee.st_blocks)) * 512
            p.octets += o
            p.fichiers += 1
            let né = t.pointee.st_birthtimespec.tv_sec
            guard né >= depuis, o > 0 else { continue }
            p.parHeure[né / 3_600, default: 0] += o
            guard o >= grosNouveau, p.nouveaux.count < 3 || o > (p.nouveaux.last?.octets ?? 0) else { continue }
            p.nouveaux.append(Nouveau(chemin: String(cString: e.pointee.fts_path), octets: o))
            p.nouveaux.sort { $0.octets > $1.octets }
            if p.nouveaux.count > 3 { p.nouveaux.removeLast() }
        }
        return p
    }

    static func seul(_ lieu: String, jusque: ContinuousClock.Instant? = nil) -> UInt64? {
        let posésSeuls = lieu.hasSuffix(posés)
        guard let c = strdup(posésSeuls ? String(lieu.dropLast(posés.count)) : lieu) else { return nil }
        defer { free(c) }
        var racines: [UnsafeMutablePointer<CChar>?] = [c, nil]
        guard access(c, F_OK) == 0, let f = fts_open(&racines, FTS_PHYSICAL | FTS_NOCHDIR | FTS_XDEV | FTS_NOSTAT, nil) else { return nil }
        defer { fts_close(f) }
        var l = attrlist()
        l.bitmapcount = u_short(ATTR_BIT_MAP_COUNT)
        l.forkattr = attrgroup_t(ATTR_CMNEXT_PRIVATESIZE)
        var t = [UInt8](repeating: 0, count: 64), somme: UInt64 = 0, vus = 0
        while let e = fts_read(f) {
            vus += 1
            if vus & 1_023 == 0, Task.isCancelled || jusque.map({ ContinuousClock.now > $0 }) == true { return nil }
            let genre = Int32(e.pointee.fts_info)
            if genre == FTS_D || genre == FTS_DP {
                if posésSeuls, genre == FTS_D, e.pointee.fts_level > 0 { fts_set(f, e, FTS_SKIP) }
                continue
            }
            guard getattrlist(e.pointee.fts_path, &l, &t, t.count, UInt32(FSOPT_NOFOLLOW | FSOPT_ATTR_CMN_EXTENDED)) == 0 else { continue }
            // Les 4 premiers octets sont la longueur de la réponse : 12 quand la taille y est.
            guard t.withUnsafeBytes({ $0.loadUnaligned(as: UInt32.self) }) >= 12 else { continue }
            somme += t.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: 4, as: UInt64.self) }
        }
        return somme
    }

    // MARK: Nommer

    enum Genre: Sendable { case xcode, appareil, simulateur, cache, données, app, corbeille, àEmm, système, mémoire }
    struct Nom: Sendable { let titre: String; let genre: Genre; var précision: String? = nil }

    static let swap = "swap"

    /// Ce que c'est, en clair. L'app se déduit du dossier : macOS dit quel dossier a changé, pas qui
    /// l'a écrit. Un dossier que rien ne nomme garde son chemin.
    static func nom(_ lieu: String) -> Nom {
        let m = NSHomeDirectory(), b = m + "/Library", x = b + "/Developer/Xcode"
        if lieu == swap {
            return Nom(titre: String(localized: "Mémoire débordée sur le disque", comment: "Journal du disque, titre d'une ligne"), genre: .mémoire,
                       précision: String(localized: "Tes apps demandent plus que la mémoire du Mac. Un redémarrage la rend.", comment: "Journal du disque, précision"))
        }
        let n = (lieu as NSString).lastPathComponent
        func sous(_ p: String) -> Bool { lieu.hasPrefix(p + "/") }
        if sous(x + "/DerivedData") {
            let morceaux = n.split(separator: "-")
            if morceaux.count > 1, morceaux.last?.count == 28 {
                return Nom(titre: String(localized: "Compilation de \(morceaux.dropLast().joined(separator: "-"))", comment: "Nettoyage, titre d'une ligne"), genre: .xcode, précision: "Xcode")
            }
            return Nom(titre: String(localized: "Cache commun aux projets Xcode, \(n.replacingOccurrences(of: ".noindex", with: ""))", comment: "Nettoyage, titre d'une ligne"), genre: .xcode, précision: "Xcode")
        }
        if lieu.contains(" DeviceSupport/"), sous(x) {
            let système = (lieu as NSString).deletingLastPathComponent.components(separatedBy: "/").last?.replacingOccurrences(of: " DeviceSupport", with: "") ?? "iOS"
            return Nom(titre: titreDAppareil(n, système), genre: .appareil,
                       précision: String(localized: "Xcode les copie quand tu branches l'appareil, à chaque nouvelle version de son système.", comment: "Journal du disque, précision"))
        }
        if sous(x + "/UserData"), n == "Previews" { return Nom(titre: String(localized: "Aperçus SwiftUI", comment: "Emplacement de la rubrique Ménage"), genre: .simulateur, précision: "Xcode") }
        if sous(x), n == "Archives" { return Nom(titre: String(localized: "Archives d'Xcode", comment: "Nettoyage, catégorie"), genre: .xcode, précision: "Xcode") }
        if sous(b + "/Developer/CoreSimulator/Devices") {
            let app = NSDictionary(contentsOfFile: lieu + "/device.plist")?["name"] as? String
            return Nom(titre: String(localized: "Simulateur \(app ?? n)", comment: "Journal du disque, titre d'une ligne"), genre: .simulateur)
        }
        if lieu == m + "/.Trash" { return Nom(titre: String(localized: "Corbeille", comment: "Emplacement de la rubrique Ménage"), genre: .corbeille) }
        if sous(b + "/Caches") || sous(m + "/.cache") { return Nom(titre: String(localized: "Cache de \(lisible(n))", comment: "Nettoyage, titre d'une ligne"), genre: .cache) }
        if sous(b + "/Application Support") || sous(b + "/Containers") || sous(b + "/Group Containers") || sous("/Library/Application Support") {
            return Nom(titre: String(localized: "\(lisible(n)), ses données", comment: "Nettoyage, titre d'une ligne"), genre: .données)
        }
        if sous("/Applications") {
            return Nom(titre: String(localized: "App \((n as NSString).deletingPathExtension)", comment: "Journal du disque, titre d'une ligne"), genre: .app)
        }
        if lieu == "/private/var/folders" { return Nom(titre: String(localized: "Fichiers temporaires", comment: "Journal du disque, titre d'une ligne"), genre: .système) }
        if sous(b) || lieu.hasPrefix("/Library") || lieu.hasPrefix("/opt") || lieu.hasPrefix("/usr") { return Nom(titre: court(lieu), genre: .système) }
        return Nom(titre: court(lieu), genre: .àEmm)
    }

    static func titreDAppareil(_ dossier: String, _ système: String) -> String {
        let mots = dossier.split(separator: " ", maxSplits: 1).map(String.init)
        guard mots.count == 2, mots[0].contains(",") else {
            return String(localized: "Fichiers système copiés d'un appareil, \(système) \(dossier)", comment: "Titre d'une ligne : système et version")
        }
        return String(localized: "Fichiers système copiés de ton \(modèle(mots[0])), \(système) \(mots[1])", comment: "Titre d'une ligne : appareil, système, version")
    }
    /// Le nom commercial, que macOS connaît pour chaque code de modèle ; le code sinon.
    static func modèle(_ code: String) -> String {
        guard let d = UTType(tag: code, tagClass: UTTagClass(rawValue: "com.apple.device-model-code"), conformingTo: nil)?.localizedDescription, !d.isEmpty else { return code }
        return d
    }

    static func phrase(_ e: ÉcritureDuDisque) -> String {
        let n = nom(e.lieu), dernier = (e.lieu as NSString).lastPathComponent, biblio = NSHomeDirectory() + "/Library"
        if e.octets < 0, e.lieu == swap { return String(localized: "La mémoire débordée a rendu de la place", comment: "Historique du disque, une ligne de place rendue") }
        if e.octets < 0 { return String(localized: "Effacé : \(n.titre)", comment: "Historique du disque, une ligne de place rendue") }
        if n.genre == .àEmm || n.genre == .corbeille, let f = e.nouveaux.first, Double(f.octets) >= Double(e.octets) * 0.8 {
            return String(localized: "Nouveau fichier : \((f.chemin as NSString).lastPathComponent)", comment: "Historique du disque, une ligne")
        }
        switch n.genre {
        case .mémoire: return String(localized: "Tes apps ont débordé de la mémoire sur le disque", comment: "Historique du disque, une ligne")
        case .xcode where e.lieu.contains("/DerivedData/"):
            let m = dernier.split(separator: "-")
            return m.count > 1 && m.last?.count == 28 ? String(localized: "Xcode a compilé \(m.dropLast().joined(separator: "-"))", comment: "Historique du disque, une ligne")
                                                     : String(localized: "Xcode a préparé des fichiers communs à tes projets", comment: "Historique du disque, une ligne")
        case .xcode: return String(localized: "Xcode a archivé une app", comment: "Historique du disque, une ligne")
        case .appareil:
            let mots = dernier.split(separator: " ").map(String.init)
            return mots.count >= 2 && mots[0].contains(",") ? String(localized: "Xcode a copié le système de ton \(modèle(mots[0])), version \(mots[1])", comment: "Historique du disque, une ligne : un appareil et sa version")
                                                            : String(localized: "Xcode a copié le système d'un appareil, \(dernier)", comment: "Historique du disque, une ligne")
        case .simulateur where dernier == "Previews": return String(localized: "Xcode a préparé des aperçus d'écran", comment: "Historique du disque, une ligne")
        case .cache: return String(localized: "Fichiers gardés pour aller plus vite : \(lisible(dernier))", comment: "Historique du disque, une ligne : un cache")
        case .données: return String(localized: "Nouvelles données de \(lisible(dernier))", comment: "Historique du disque, une ligne")
        case .app: return String(localized: "App installée ou mise à jour : \((dernier as NSString).deletingPathExtension)", comment: "Historique du disque, une ligne")
        case .simulateur: return String(localized: "Nouveaux fichiers dans : \(n.titre)", comment: "Historique du disque, une ligne")
        case .corbeille: return String(localized: "Nouveaux fichiers, maintenant dans la corbeille", comment: "Historique du disque, une ligne")
        case .système where e.lieu.hasPrefix("/private/var/folders"): return String(localized: "Fichiers temporaires des apps", comment: "Historique du disque, une ligne")
        case .système where e.lieu.hasPrefix(biblio) || e.lieu.hasPrefix("/Library"): return String(localized: "Fichiers de macOS ou d'une app, dans \(court(e.lieu))", comment: "Historique du disque, une ligne")
        // Le dossier par son nom : le chemin entier noyait la phrase, il reste dans la bulle d'aide.
        case .àEmm, .système: return String(localized: "Nouveaux fichiers dans \((court(e.lieu) as NSString).lastPathComponent)", comment: "Historique du disque, une ligne")
        }
    }

    // MARK: Encore là ?

    /// Un historique parle d'hier : ce qu'il montre a pu partir depuis, et chaque ligne le dit.
    enum État: Sendable { case là, enPartie, corbeille, parti }

    /// `après` : les lignes plus récentes du même lieu.
    static func état(_ e: ÉcritureDuDisque, après: [ÉcritureDuDisque], swap: UInt64) -> État {
        let fm = FileManager.default
        if e.lieu == self.swap { return swap == 0 ? .parti : Int64(clamping: swap) < e.octets * 9 / 10 ? .enPartie : .là }
        if e.lieu.hasSuffix("/.Trash") {
            return e.nouveaux.isEmpty || e.nouveaux.contains { fm.fileExists(atPath: $0.chemin) } ? .corbeille : .parti
        }
        guard fm.fileExists(atPath: e.lieu.hasSuffix(posés) ? String(e.lieu.dropLast(posés.count)) : e.lieu) else { return .parti }
        // Les gros fichiers nommés, quand ils font presque tout, disent la vérité mieux que le dossier.
        if e.nouveaux.reduce(0, { $0 + Double($1.octets) }) >= Double(e.octets) * 0.8 {
            let restent = e.nouveaux.filter { fm.fileExists(atPath: $0.chemin) }.count
            return restent == 0 ? .parti : restent < e.nouveaux.count ? .enPartie : .là
        }
        let rendu = après.filter { $0.octets < 0 }.reduce(0) { $0 - $1.octets }
        // 9 dixièmes rendus : il n'en reste que des miettes. Un dixième : le reste est toujours là.
        return rendu * 10 >= e.octets * 9 ? .parti : rendu * 10 >= e.octets ? .enPartie : .là
    }

    static func court(_ lieu: String) -> String {
        (lieu.hasSuffix(posés) ? String(lieu.dropLast(posés.count)) : lieu).replacingOccurrences(of: NSHomeDirectory(), with: "~")
    }
    /// « com.docker.docker » se dit Docker quand l'app est là ; sinon l'identifiant reste.
    private static func lisible(_ n: String) -> String {
        if let c = ["BraveSoftware": "Brave", "Mozilla": "Firefox", "org.swift.swiftpm": "Swift"][n] { return c }
        if n.hasPrefix("com.apple."), let fin = n.split(separator: ".").last { return "macOS (\(fin))" }
        guard let id = RèglesDeNettoyage.identifiant(dans: RèglesDeNettoyage.sansÉquipe(n)),
              let app = NSWorkspaceNoms.nom(de: id) else { return n }
        return app
    }
}
