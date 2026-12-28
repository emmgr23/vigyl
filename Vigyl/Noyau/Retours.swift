//  Retours.swift
//  Vigyl
//
//  UNE COPIE COMPILÉE PAR QUELQU'UN D'AUTRE N'A PAS CE CONTENEUR, et y toucher sans le droit fait planter l'app. Le droit est
//  donc lu avant tout ; sans lui, la page mène aux tickets de GitHub.

import CloudKit
import Foundation
import Security

@MainActor enum Nuage {
    static let garde: UserDefaults = {
        #if DEBUG
        if MacFictif.actif { return UserDefaults(suiteName: "com.emm.Vigyl.captures")! }
        #endif
        return .standard
    }()

    static let conteneur = "iCloud.com.emm.Vigyl"

    /// Cette copie est elle signée pour ce conteneur ?
    static let disponible: Bool = {
        #if DEBUG
        if MacFictif.actif { return true }
        #endif
        guard let tâche = SecTaskCreateFromSelf(nil),
              let v = SecTaskCopyValueForEntitlement(tâche, "com.apple.developer.icloud-container-identifiers" as CFString, nil) as? [String] else { return false }
        return v.contains(conteneur)
    }()

    static var boîte: CKContainer { CKContainer(identifier: conteneur) }
    static var base: CKDatabase { boîte.publicCloudDatabase }

    /// Toutes les fiches d'un type. `clés` : sans elles, CloudKit télécharge aussi les logs et les vidéos de chaque fiche.
    static func lis(_ type: String, où: NSPredicate = NSPredicate(value: true), clés: [String]? = nil) async throws -> [CKRecord] {
        var l: [CKRecord] = []
        do {
            var (page, suite) = try await base.records(matching: CKQuery(recordType: type, predicate: où), desiredKeys: clés, resultsLimit: 200)
            while true {
                for (_, r) in page { if case .success(let f) = r { l.append(f) } }
                guard let s = suite else { break }
                (page, suite) = try await base.records(continuingMatchFrom: s, desiredKeys: clés, resultsLimit: 200)
            }
        } catch let e as CKError where e.code == .unknownItem { return [] }
        return l
    }

    static func écris(_ fiches: [CKRecord] = [], retire: [CKRecord.ID] = [], si politique: CKModifyRecordsOperation.RecordSavePolicy = .allKeys) async throws -> [CKRecord] {
        let (posées, retirées) = try await base.modifyRecords(saving: fiches, deleting: retire, savePolicy: politique, atomically: false)
        for (_, r) in retirées { if case .failure(let e) = r, (e as? CKError)?.code != .unknownItem { throw e } }
        return try posées.values.map { try $0.get() }
    }

    static func décris(_ e: any Error) -> String { 
        // La raison du serveur avec le code : le 27 décembre 2026, « 10 » seul cachait « Invalid bundle ID for container ».
        guard let c = e as? CKError else { return e.localizedDescription }
        return "CKError \(c.code.rawValue)" + ((c.userInfo["ServerErrorDescription"] as? String).map { ", \($0)" } ?? "")
    }
}

/// OUVRIR UN RETOUR PRÉCIS : depuis une notification ou depuis le panneau de l'œil. La page le lit, va dessus, puis l'efface.
@MainActor @Observable final class CheminDesRetours {
    enum Cible: Equatable {
        case signalement(String), idée(String)
        var texte: String { switch self { case .signalement(let i): "s:" + i; case .idée(let i): "i:" + i } }
        init?(_ t: String) { if t.hasPrefix("s:") { self = .signalement(String(t.dropFirst(2))) } else if t.hasPrefix("i:") { self = .idée(String(t.dropFirst(2))) } else { return nil } }
    }
    static let partagé = CheminDesRetours()
    var cible: Cible?
}

/// UNE CHOSE NOUVELLE, pour le panneau de l'œil : un signalement ou une idée pas encore ouverts.
struct NouveauRetour: Identifiable {
    let cible: CheminDesRetours.Cible, titre: String, quoi: String, nombre: Int, date: Date
    var id: String { cible.texte }

    @MainActor static var tous: [NouveauRetour] {
        let s = Signalements.partagé, d = Demandes.partagé
        var vus: Set<String> = []
        let l = (s.miens + (CompteDesRetours.partagé.admin ? s.reçus : [])).filter { s.nonLu($0) && vus.insert($0.id).inserted }.map {
            NouveauRetour(cible: .signalement($0.id), titre: $0.titre, quoi: s.annonce($0), nombre: s.nouveaux($0), date: $0.dernier)
        } + d.toutes.filter(d.nouvelle).map {
            NouveauRetour(cible: .idée($0.id), titre: $0.titre, quoi: d.annonce($0), nombre: d.nouveaux($0), date: d.commentaires[$0.id]?.last?.date ?? $0.date)
        }
        return l.sorted { $0.date > $1.date }
    }
}

@MainActor enum EssaiDesRetours {
    nonisolated static let repère = "-essai-"
    nonisolated static func est(_ id: String) -> Bool { id.contains(repère) }

    static func envoie() async -> String? {
        let n = String(UUID().uuidString.prefix(6)), m = Date()
        let r = CKRecord(recordType: "Rapport", recordID: .init(recordName: "rapport\(repère)\(n)"))
        r["titre"] = "Test report \(n)"; r["etat"] = ÉtatDeSignalement.ouvert.rawValue; r["corrige"] = ""; r["appareil"] = Signalements.appareil; r["auteur"] = "Tester"
        r["fil"] = Signalements.encode([MessageDeSignalement(dev: false, texte: "This is a test message, sent from the Developer page.", date: m)])
        r["lignes"] = 0; r["erreurs"] = 0; r["dernier"] = 0; r["derniere"] = m
        let i = CKRecord(recordType: "Demande", recordID: .init(recordName: "demande\(repère)\(n)"))
        i["titre"] = "Test idea \(n)"; i["detail"] = "This is a test idea, only visible on your Mac."; i["auteur"] = "Tester"; i["langue"] = "en"
        do { _ = try await Nuage.écris([r, i]) } catch { return Nuage.décris(error) }
        return nil
    }
    static func efface() async -> Int {
        var ids: [CKRecord.ID] = []
        for t in ["Rapport", "Demande", "Voix", "Suite", "Commentaire"] { ids += ((try? await Nuage.lis(t, clés: [])) ?? []).map(\.recordID).filter { est($0.recordName) } }
        guard !ids.isEmpty, (try? await Nuage.écris(retire: ids)) != nil else { return 0 }
        await Signalements.partagé.oublieLesEssais(); await Demandes.partagé.oublieLesEssais()
        return ids.count
    }
}

/// Qui écrit : le compte iCloud (jamais montré), et le nom choisi dans Vigyl.
@MainActor @Observable final class CompteDesRetours {
    static let partagé = CompteDesRetours()

    private(set) var connecté = false
    private(set) var moi: String?
    private var choisi = CompteDesRetours.nomGardé()
    static let nomOfficiel = "Vigyl Admin"
    var nom: String { verrouillé ? Self.nomOfficiel : choisi }
    var verrouillé: Bool { officiel || admin }
    var officiel: Bool { moi.map(Self.officiels.contains) == true }
    @ObservationIgnored var trace: (String) -> Void = { _ in }

    static let officiels: Set<String> = ["_268a63ff7a1fea364f7e6d5cb4b05fc1"]

    var admin: Bool { Développeur.partagé.visible }
    /// LE NOM À L'ÉCRAN. L'app refuse « Vigyl » et « admin » à qui choisit son nom, mais une app modifiée peut écrire ce qu'elle veut dans
    /// iCloud : le nom officiel ne vient donc que du compte, et un nom qui l'imite est remplacé.
    static func àMontrer(_ nom: String, officiel: Bool) -> String {
        if officiel { return nomOfficiel }
        let p = nom.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil).filter { $0.isLetter || $0.isNumber }
        return p.contains("vigyl") || p.contains("admin") || p.isEmpty ? String(localized: "Anonyme", comment: "Un nom refusé, dans les retours") : String(nom.prefix(24))
    }
    func estOfficiel(_ c: String) -> Bool { Self.officiels.contains(c) || (c == CKCurrentUserDefaultName && officiel) }
    func estMoi(_ c: String) -> Bool { c == CKCurrentUserDefaultName || c == moi }

    func lis() async {
        guard Nuage.disponible else { return }
        connecté = (try? await Nuage.boîte.accountStatus()) == .available
        guard connecté, moi == nil else { return }
        moi = try? await Nuage.boîte.userRecordID().recordName
        if let moi, admin { trace(String(localized: "ce compte iCloud est \(moi)", comment: "Trace des retours, sur le Mac du développeur")) }
    }

    private static let cléNom = "retoursNom"
    private static func nomGardé() -> String {
        if let n = Nuage.garde.string(forKey: cléNom), !n.isEmpty { return n }
        let n = ["Owl", "Ibex", "Otter", "Lynx", "Wren", "Heron", "Marten", "Vireo", "Sable", "Tern"].randomElement()! + String(Int.random(in: 10...99))
        Nuage.garde.set(n, forKey: cléNom)
        return n
    }
    /// Faux si le nom est refusé : grossier, ou qui se ferait passer pour Vigyl.
    @discardableResult func renomme(_ n: String) -> Bool {
        let t = n.trimmingCharacters(in: .whitespacesAndNewlines), plat = t.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
        guard !verrouillé, !t.isEmpty, FiltreDeTexte.accepte(t), !(plat.contains("vigyl") || plat.contains("admin")) else { return false }
        // 24 signes : la ligne d'auteur garde la date sur la même ligne.
        choisi = String(t.prefix(24))
        Nuage.garde.set(choisi, forKey: Self.cléNom)
        return true
    }
}

nonisolated enum FiltreDeTexte {
    private static let mots: Set<String> = ["fuck", "fucking", "fucker", "shit", "bitch", "cunt", "dick", "asshole", "bastard", "whore", "slut", "nigger", "nigga", "faggot", "fag", "retard", "rape", "kys",
                                            "merde", "putain", "pute", "salope", "connard", "connasse", "encule", "enculer", "batard", "nique", "niquer", "pd", "tapette", "negre", "bougnoule", "youpin", "gouine", "fdp"]
    static func accepte(_ t: String) -> Bool {
        let p = t.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
        return !p.contains("http") && !p.contains("www.") && !p.components(separatedBy: .alphanumerics.inverted).contains(where: mots.contains)
    }
}

// MARK: - Le log joint

/// LE LOG D'UN SIGNALEMENT, NETTOYÉ AVANT DE PARTIR.
nonisolated enum LogDeSignalement {
    struct Prêt: Sendable { let données: Data; let lignes: Int; let alertes: Int; let octets: Int }

    static let jours = 3, octetsMaximum = 6_000_000

    /// Les noms français et anglais : le log est écrit dans la langue de l'app.
    private static let gardées: Set<String> = ["vigyl", "vigie", "widgets", "barre", "performance", "capteurs", "battement",
                                               "réglages", "settings", "journal", "log", "posture", "défenses", "defenses", "retours"]
    private static let alertes = ["ÉCHEC", "CASSÉE", "FAILED", "BROKEN", "erreur", "error", "impossible"]

    static func prépare(dossier: URL) async -> Prêt? {
        await Task.detached(priority: .userInitiated) {
            let f = ((try? FileManager.default.contentsOfDirectory(at: dossier, includingPropertiesForKeys: nil)) ?? [])
                .filter { $0.pathExtension == "log" }.sorted { $0.lastPathComponent < $1.lastPathComponent }.suffix(jours)
            let t = f.compactMap { u in (try? String(contentsOf: u, encoding: .utf8)).map { "== \(u.deletingPathExtension().lastPathComponent)\n\(nettoie($0))" } }.joined(separator: "\n")
            let gardé = t.utf8.count > octetsMaximum ? String(decoding: Data(t.utf8).suffix(octetsMaximum), as: UTF8.self) : t
            guard !gardé.isEmpty, let d = try? (Data(gardé.utf8) as NSData).compressed(using: .lzfse) as Data else { return nil }
            let l = gardé.split(separator: "\n")
            return Prêt(données: d, lignes: l.count, alertes: l.count { x in ["ÉCHEC", "CASSÉE", "FAILED", "BROKEN"].contains { x.contains($0) } }, octets: gardé.utf8.count)
        }.value
    }
    static func lis(_ d: Data) -> String { String(decoding: (try? (d as NSData).decompressed(using: .lzfse) as Data) ?? d, as: UTF8.self) }

    static func nettoie(_ texte: String) -> String {
        var l: [Substring] = []
        for x in texte.split(separator: "\n") {
            guard let a = x.firstIndex(of: "["), let b = x[a...].firstIndex(of: "]") else { continue }
            let catégorie = x[x.index(after: a)..<b].lowercased()
            if gardées.contains(catégorie) { l.append(x) } else if alertes.contains(where: { x[b...].contains($0) }) {
                l.append(x[...b] + " … " + x[b...].matches(of: /\((?:code|os error) -?\d+\)/).map { String($0.output) }.joined(separator: " "))
            }
        }
        return caviarde(l.joined(separator: "\n"))
    }

    /// Du plus précis au plus large. Un chemin perd tout ce qui suit le dossier personnel : l'espace fait partie d'un nom de
    /// fichier, donc on coupe jusqu'à une vraie ponctuation, quitte à perdre un mot de trop.
    static func caviarde(_ texte: String) -> String {
        var t = texte.replacingOccurrences(of: NSHomeDirectory(), with: "~")
        func r(_ motif: String, _ par: String, _ o: NSRegularExpression.Options = []) {
            guard let e = try? NSRegularExpression(pattern: motif, options: o) else { return }
            t = e.stringByReplacingMatches(in: t, range: NSRange(t.startIndex..., in: t), withTemplate: par)
        }
        // L'identifiant d'une alerte peut porter le nom d'un fichier.
        r(#"(alerte marquée vue par toi :|alert marked seen by you:).*"#, "$1 …")
        t = t.replacingOccurrences(of: TimeZone.current.identifier, with: "…")
        r(#"/Users/[^/\s]+"#, "~")
        r(#"(?:~|/Volumes)/(?!Library/Application Support/Vigyl)[^;,|()\[\]`"“”«»\n]*"#, "~/…")
        r(#"[\w.+-]+@[\w-]+(?:\.[\w-]+)+"#, "…@…")
        r(#"\w+://\S+"#, "…://…")
        r(#"\b\d{1,3}(?:\.\d{1,3}){3}\b"#, "x.x.x.x")
        r(#"\b(?:[0-9a-f]{1,4}:){3,}[0-9a-f:]*"#, "x:x", [.caseInsensitive])
        // « .app » n'est pas dans la liste : « Vigyl.app » est un nom de paquet.
        r(#"\b(?:[a-z0-9-]+\.)+(?:com|net|org|io|dev|fr|pt|co|ai|me|cloud|tv|eu|uk|de|es|it|info|xyz|gg|local|lan|home)\b(?!\.)"#, "…", [.caseInsensitive])
        // Ce qui est cité ailleurs que dans Vigyl est un nom de fichier ou de fenêtre.
        r(#"`[^`\n]*`"#, "`…`")
        for n in Set([NSUserName(), Host.current().localizedName ?? ""] + NSFullUserName().split(separator: " ").map(String.init)) where n.count >= 3 {
            r("(?<![\\w.])" + NSRegularExpression.escapedPattern(for: n) + "(?![\\w])", "…", [.caseInsensitive])
        }
        return t
    }
}
