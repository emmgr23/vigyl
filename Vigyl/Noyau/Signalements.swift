//  Signalements.swift
//  Vigyl

import CloudKit
import Foundation
import UniformTypeIdentifiers

nonisolated enum ÉtatDeSignalement: String, CaseIterable, Identifiable, Sendable {
    case ouvert, enCours = "encours", corrigé = "corrige", fermé = "ferme"
    var id: String { rawValue }
    var titre: String {
        switch self {
        case .ouvert: String(localized: "Ouvert", comment: "Signalement, état")
        case .enCours: String(localized: "En cours", comment: "Signalement ou demande, état")
        case .corrigé: String(localized: "Corrigé", comment: "Signalement, état")
        case .fermé: String(localized: "Fermé", comment: "Signalement, état")
        }
    }
    var symbole: String {
        switch self { case .ouvert: "exclamationmark.bubble"; case .enCours: "hammer"; case .corrigé: "checkmark.seal"; case .fermé: "archivebox" }
    }
    func titre(dans version: String) -> String { self == .corrigé && !version.isEmpty ? String(localized: "Corrigé dans \(version)", comment: "Signalement, état ; un numéro de version") : titre }
}

nonisolated struct MessageDeSignalement: Codable, Hashable, Identifiable, Sendable {
    var id = UUID().uuidString
    var dev: Bool, texte: String, date: Date
    /// Le rang de son log et de ses pièces dans la fiche.
    var log: Int?, pièces: [Int]?
    /// Un changement d'état, ou le lien vers un problème connu.
    var état: String?, version: String?, connu: String?
}

nonisolated struct Signalement: Identifiable, Hashable, Sendable {
    let id: String
    var titre: String, état: ÉtatDeSignalement, version: String, appareil: String, auteur: String
    var fil: [MessageDeSignalement]
    var lignes: Int, alertes: Int
    var dernierDuDev: Bool, dernier: Date
    var connu: String
    var genres: [String], vues: [Int: Date]
    var deMoi: Bool
}

nonisolated struct ProblèmeConnu: Identifiable, Hashable, Sendable {
    let id: String
    var titre: String, texte: String, état: ÉtatDeSignalement, version: String, date: Date
}

@MainActor @Observable final class Signalements {
    static let partagé = Signalements()

    private(set) var miens: [Signalement] = []
    private(set) var reçus: [Signalement] = []
    @ObservationIgnored private var reçusDits = -1
    private(set) var connus: [ProblèmeConnu] = []
    private(set) var moiAussi: [String: Int] = [:]
    private(set) var mesMoiAussi: Set<String> = []
    private(set) var lecture = false
    private(set) var envoi = false
    private(set) var problème: String?
    /// Demandé par le menu de l'œil : la page ouvre la fenêtre d'écriture.
    var àÉcrire = false
    private var lus = Nuage.garde.dictionary(forKey: cléLus) as? [String: Double] ?? [:]
    @ObservationIgnored private var écrits: [String: (fiche: Signalement, date: Date)] = [:]
    @ObservationIgnored private var votesÉcrits: [String: (oui: Bool, date: Date)] = [:]
    @ObservationIgnored var trace: (String) -> Void = { _ in }
    @ObservationIgnored var notifie: (String, String, CheminDesRetours.Cible) -> Void = { _, _, _ in }

    private static let cléLus = "signalementsLus", cléEnvoyé = "signalementsEnvoyé", cléNotifiés = "signalementsNotifiés"
    private var compte: CompteDesRetours { .partagé }

    func fiche(_ id: String) -> Signalement? { miens.first { $0.id == id } ?? reçus.first { $0.id == id } }
    func nonLu(_ s: Signalement) -> Bool { s.dernier.timeIntervalSince1970 > (lus[s.id] ?? 0) + 0.5 && s.dernierDuDev == s.deMoi }
    /// Combien de messages de l'autre depuis la dernière ouverture : le petit chiffre de la ligne.
    func nouveaux(_ s: Signalement) -> Int {
        guard nonLu(s) else { return 0 }
        let vu = (lus[s.id] ?? 0) + 0.5
        return max(1, s.fil.count { $0.dev == s.deMoi && $0.date.timeIntervalSince1970 > vu })
    }
    var nonLus: Int { Set((miens + (compte.admin ? reçus : [])).filter(nonLu).map(\.id)).count }
    func marqueLu(_ s: Signalement) { lus[s.id] = s.dernier.timeIntervalSince1970; Nuage.garde.set(lus, forKey: Self.cléLus) }

    func annonce(_ s: Signalement) -> String {
        s.deMoi ? String(localized: "Réponse à ton signalement", comment: "Notification")
            : s.fil.count > 1 ? String(localized: "Nouveau message", comment: "Notification") : String(localized: "Nouveau signalement", comment: "Notification")
    }
    func oublieLesEssais() async { écrits = écrits.filter { !EssaiDesRetours.est($0.key) }; miens.removeAll { EssaiDesRetours.est($0.id) }; reçus.removeAll { EssaiDesRetours.est($0.id) } }

    // MARK: Lire

    func vérifieEnSilence() async {
        guard Nuage.disponible, compte.admin || Nuage.garde.bool(forKey: Self.cléEnvoyé) else { return }
        await relis()
        let neufs = (miens + (compte.admin ? reçus : [])).filter(nonLu)
        var dits = Nuage.garde.stringArray(forKey: Self.cléNotifiés) ?? []   // dans l'ordre : un Set coupé à 300 en perdait au hasard
        for s in neufs where !dits.contains("\(s.id).\(Int(s.dernier.timeIntervalSince1970))") {
            dits.append("\(s.id).\(Int(s.dernier.timeIntervalSince1970))")
            notifie(annonce(s), s.titre, .signalement(s.id))
        }
        Nuage.garde.set(Array(dits.suffix(300)), forKey: Self.cléNotifiés)
    }

    private static let clés = ["titre", "fil", "etat", "corrige", "appareil", "auteur", "lignes", "erreurs", "dernier", "derniere", "connu", "genresDesPieces", "piecesVues"]

    func relis() async {
        #if DEBUG
        if MacFictif.actif { return }
        #endif
        guard Nuage.disponible, !lecture else { return }
        lecture = true
        defer { lecture = false }
        await compte.lis()
        _ = await SemisDesRetours.publie(trace: trace)
        await lisLesConnus()
        guard compte.connecté, let moi = compte.moi else {
            problème = compte.connecté ? Self.injoignable : String(localized: "Connecte ce Mac à iCloud pour envoyer un signalement.", comment: "Signalements")
            return
        }
        do {
            let p = NSPredicate(format: "creatorUserRecordID == %@", CKRecord.Reference(recordID: .init(recordName: moi), action: .none))
            miens = réunis(try await Nuage.lis("Rapport", où: p, clés: Self.clés).filter { !EssaiDesRetours.est($0.recordID.recordName) }.map { Self.lis($0, deMoi: true) }, deMoi: true)
            problème = nil
            for s in miens where !s.connu.isEmpty { await rejoins(s.connu) }
            if compte.admin {
                reçus = réunis(try await Nuage.lis("Rapport", clés: Self.clés).map { f in Self.lis(f, deMoi: deMoi(f)) }, deMoi: false)
                // Une ligne quand le compte change, pas toutes les cinq minutes.
                if reçus.count != reçusDits { reçusDits = reçus.count; trace(String(localized: "\(reçus.count) signalements reçus", comment: "Texte de Vigyl : trace, constat ou notification")) }
                await effaceLesVidéosVues()
            }
        } catch {
            problème = Self.injoignable
            trace(String(localized: "ÉCHEC de la lecture des signalements, \(Nuage.décris(error))", comment: "Texte de Vigyl : trace, constat ou notification"))
        }
    }
    static var injoignable: String { String(localized: "iCloud ne répond pas. Réessaie dans un moment.", comment: "Signalements et demandes") }

    private func réunis(_ l: [Signalement], deMoi: Bool) -> [Signalement] {
        écrits = écrits.filter { $0.value.date.timeIntervalSinceNow > -300 }
        var d = Dictionary(l.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        for (id, e) in écrits where (!deMoi || e.fiche.deMoi) && (d[id].map { $0.dernier < e.fiche.dernier } ?? true) { d[id] = e.fiche }
        return d.values.sorted { $0.dernier > $1.dernier }
    }

    private func deMoi(_ f: CKRecord) -> Bool { !EssaiDesRetours.est(f.recordID.recordName) && compte.estMoi(f.creatorUserRecordID?.recordName ?? "") }
    private static func lis(_ r: CKRecord, deMoi: Bool) -> Signalement {
        let vues = (r["piecesVues"] as? String).flatMap { try? JSONDecoder().decode([Int: Double].self, from: Data($0.utf8)) } ?? [:]
        return Signalement(id: r.recordID.recordName, titre: r["titre"] as? String ?? "", état: ÉtatDeSignalement(rawValue: r["etat"] as? String ?? "") ?? .ouvert,
                           version: r["corrige"] as? String ?? "", appareil: r["appareil"] as? String ?? "", auteur: r["auteur"] as? String ?? "",
                           fil: décode(r["fil"] as? String ?? ""), lignes: r["lignes"] as? Int ?? 0, alertes: r["erreurs"] as? Int ?? 0,
                           dernierDuDev: (r["dernier"] as? Int ?? 0) == 1, dernier: r["derniere"] as? Date ?? r.modificationDate ?? Date(),
                           connu: r["connu"] as? String ?? "", genres: r["genresDesPieces"] as? [String] ?? [], vues: vues.mapValues(Date.init(timeIntervalSince1970:)), deMoi: deMoi)
    }
    private static func décode(_ t: String) -> [MessageDeSignalement] {
        let d = JSONDecoder(); d.dateDecodingStrategy = .secondsSince1970
        return (try? d.decode([MessageDeSignalement].self, from: Data(t.utf8))) ?? []
    }
    static func encode(_ l: [MessageDeSignalement]) -> String {
        let e = JSONEncoder(); e.dateEncodingStrategy = .secondsSince1970
        return (try? e.encode(l)).map { String(decoding: $0, as: UTF8.self) } ?? "[]"
    }

    // MARK: Écrire

    /// 25 Mo par pièce, 6 au plus : une capture fait quelques Mo, une minute d'écran 20 à 30.
    static let octetsParPièce = 25_000_000, piècesMaximum = 6

    /// Rend l'identifiant, nil si iCloud a refusé.
    func envoie(_ texte: String, log: LogDeSignalement.Prêt?, pièces: [URL]) async -> String? {
        let t = texte.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !envoi, !t.isEmpty else { return nil }
        envoi = true
        defer { envoi = false }
        let r = CKRecord(recordType: "Rapport", recordID: .init(recordName: "rapport-" + UUID().uuidString))
        var m = MessageDeSignalement(dev: false, texte: t, date: Date())
        joins(log, pièces, à: r, &m)
        // 70 signes : la première phrase, sur deux lignes de liste.
        let phrase = t.split(whereSeparator: \.isNewline).first.map(String.init) ?? t
        r["titre"] = phrase.count > 70 ? phrase.prefix(69) + "…" : phrase
        r["fil"] = Self.encode([m]); r["etat"] = ÉtatDeSignalement.ouvert.rawValue; r["corrige"] = ""
        r["appareil"] = Self.appareil; r["auteur"] = compte.nom
        r["lignes"] = log?.lignes ?? 0; r["erreurs"] = log?.alertes ?? 0
        r["dernier"] = 0; r["derniere"] = m.date
        do {
            let f = try await Nuage.base.save(r)
            retiens(Self.lis(f, deMoi: true))
            Nuage.garde.set(true, forKey: Self.cléEnvoyé)
            problème = nil
            trace(String(localized: "signalement envoyé, log de \(log?.lignes ?? 0) lignes, \((log?.données.count ?? 0) / 1024) Ko compressé, \(pièces.count) pièces", comment: "Texte de Vigyl : trace, constat ou notification"))
            return f.recordID.recordName
        } catch { refusé(error); return nil }
    }

    func réponds(à id: String, _ texte: String, log: LogDeSignalement.Prêt?, pièces: [URL]) async -> Bool {
        let t = texte.trimmingCharacters(in: .whitespacesAndNewlines), dev = compte.admin && !(fiche(id)?.deMoi ?? false)
        guard !t.isEmpty || !pièces.isEmpty || log != nil else { return false }
        return await change(id) { r, fil in
            var m = MessageDeSignalement(dev: dev, texte: t, date: Date())
            self.joins(log, pièces, à: r, &m)
            fil.append(m)
        }
    }
    func passe(_ id: String, à é: ÉtatDeSignalement, version: String = "") async {
        _ = await change(id) { r, fil in
            r["etat"] = é.rawValue; r["corrige"] = version
            fil.append(MessageDeSignalement(dev: true, texte: "", date: Date(), état: é.rawValue, version: version.isEmpty ? nil : version))
        }
    }
    func relie(_ id: String, à c: ProblèmeConnu) async {
        _ = await change(id) { r, fil in
            r["connu"] = c.id
            fil.append(MessageDeSignalement(dev: true, texte: c.titre, date: Date(), connu: c.id))
        }
    }
    /// La fiche entière part : son log et ses pièces avec elle.
    func supprime(_ id: String) async {
        do {
            _ = try await Nuage.écris(retire: [.init(recordName: id)])
            écrits[id] = nil
            miens.removeAll { $0.id == id }; reçus.removeAll { $0.id == id }
        } catch { refusé(error) }
    }

    /// Relit la fiche, la change, l'écrit si personne n'y a touché entre temps ; sinon recommence. 3 essais.
    private func change(_ id: String, _ fais: (CKRecord, inout [MessageDeSignalement]) -> Void) async -> Bool {
        guard !envoi else { return false }
        envoi = true
        defer { envoi = false }
        for essai in 1...3 {
            do {
                let r = try await Nuage.base.record(for: .init(recordName: id))
                var fil = Self.décode(r["fil"] as? String ?? "")
                fais(r, &fil)
                r["fil"] = Self.encode(fil); r["dernier"] = fil.last?.dev == true ? 1 : 0; r["derniere"] = fil.last?.date ?? Date()
                guard let f = try await Nuage.écris([r], si: .ifServerRecordUnchanged).first else { return false }
                retiens(Self.lis(f, deMoi: deMoi(f)))
                problème = nil
                return true
            } catch let e as CKError where e.code == .serverRecordChanged && essai < 3 { continue
            } catch { refusé(error); return false }
        }
        return false
    }
    private func retiens(_ s: Signalement) {
        écrits[s.id] = (s, Date())
        if s.deMoi { miens.removeAll { $0.id == s.id }; miens.insert(s, at: 0) }
        if compte.admin { reçus.removeAll { $0.id == s.id }; reçus.insert(s, at: 0) }
        if s.dernierDuDev != s.deMoi { marqueLu(s) }
    }
    private func refusé(_ e: any Error) {
        problème = (e as? CKError)?.code == .permissionFailure ? String(localized: "iCloud a refusé : ce compte n'a pas le droit de faire ça.", comment: "Signalements et demandes") : Self.injoignable
        trace(String(localized: "ÉCHEC de l'écriture, \(Nuage.décris(e))", comment: "Texte de Vigyl : trace, constat ou notification"))
    }

    private func joins(_ log: LogDeSignalement.Prêt?, _ pièces: [URL], à r: CKRecord, _ m: inout MessageDeSignalement) {
        let d = FileManager.default.temporaryDirectory.appending(path: "Vigyl-retours")
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        if let log {
            let u = d.appending(path: UUID().uuidString + ".lzfse")
            if (try? log.données.write(to: u)) != nil {
                var l = r["journaux"] as? [CKAsset] ?? []
                m.log = l.count; l.append(CKAsset(fileURL: u)); r["journaux"] = l
            }
        }
        if !pièces.isEmpty {
            var l = r["pieces"] as? [CKAsset] ?? [], g = r["genresDesPieces"] as? [String] ?? []
            m.pièces = Array(l.count..<(l.count + pièces.count))
            l += pièces.map(CKAsset.init(fileURL:))
            g += pièces.map { UTType(filenameExtension: $0.pathExtension)?.conforms(to: .movie) == true ? "video" : "image" }
            r["pieces"] = l; r["genresDesPieces"] = g
        }
    }

    /// Le modèle, macOS et Vigyl : ce qu'il faut pour refaire le défaut, rien qui nomme le Mac.
    static let appareil: String = {
        var n = 0
        sysctlbyname("hw.model", nil, &n, nil, 0)
        var m = [CChar](repeating: 0, count: max(n, 1))
        sysctlbyname("hw.model", &m, &n, nil, 0)
        let v = ProcessInfo.processInfo.operatingSystemVersion, i = Bundle.main.infoDictionary
        return "\(String(decoding: m.prefix { $0 != 0 }.map(UInt8.init(bitPattern:)), as: UTF8.self)), macOS \(v.majorVersion).\(v.minorVersion).\(v.patchVersion), Vigyl \(i?["CFBundleShortVersionString"] as? String ?? "?") (\(i?["CFBundleVersion"] as? String ?? "?")), \(Locale.current.language.languageCode?.identifier ?? "?")"
    }()

    // MARK: Les fichiers, à la demande

    func log(_ id: String, _ rang: Int) async -> URL? {
        guard compte.admin, let u = await fichier(id, "journaux", rang), let d = try? Data(contentsOf: u) else { return nil }
        let f = FileManager.default.temporaryDirectory.appending(path: "Vigyl-\(id.suffix(6))-\(rang + 1).log")
        return (try? Data(LogDeSignalement.lis(d).utf8).write(to: f)) == nil ? nil : f
    }
    func pièce(_ s: Signalement, _ rang: Int) async -> URL? {
        let vidéo = s.genres.indices.contains(rang) && s.genres[rang] == "video"
        guard let u = await fichier(s.id, "pieces", rang) else { return nil }
        // CloudKit rend le fichier sans extension : Coup d'œil a besoin d'elle.
        let f = FileManager.default.temporaryDirectory.appending(path: "Vigyl-\(s.id.suffix(6))-\(rang + 1).\(vidéo ? "mov" : "png")")
        try? FileManager.default.removeItem(at: f)
        guard (try? FileManager.default.copyItem(at: u, to: f)) != nil else { return nil }
        if vidéo, compte.admin, !s.deMoi, s.vues[rang] == nil { await noteVue(s, rang) }
        return f
    }
    private func fichier(_ id: String, _ clé: String, _ rang: Int) async -> URL? {
        do {
            let r = try await Nuage.base.record(for: .init(recordName: id))
            guard let l = r[clé] as? [CKAsset], l.indices.contains(rang) else { return nil }
            return l[rang].fileURL
        } catch { refusé(error); return nil }
    }
    private func noteVue(_ s: Signalement, _ rang: Int) async {
        guard let r = try? await Nuage.base.record(for: .init(recordName: s.id)) else { return }
        var v = s.vues.mapValues(\.timeIntervalSince1970); v[rang] = Date().timeIntervalSince1970
        r["piecesVues"] = (try? JSONEncoder().encode(v)).map { String(decoding: $0, as: UTF8.self) }
        _ = try? await Nuage.écris([r], si: .ifServerRecordUnchanged)
    }
    private func effaceLesVidéosVues() async {
        for s in reçus {
            let à = s.vues.filter { $0.value.timeIntervalSinceNow < -2 * 86_400 && s.genres.indices.contains($0.key) && s.genres[$0.key] == "video" }.keys
            guard !à.isEmpty, let r = try? await Nuage.base.record(for: .init(recordName: s.id)), var l = r["pieces"] as? [CKAsset], var g = r["genresDesPieces"] as? [String] else { continue }
            let vide = FileManager.default.temporaryDirectory.appending(path: "Vigyl-vide")
            try? Data([0]).write(to: vide)
            for i in à where l.indices.contains(i) { l[i] = CKAsset(fileURL: vide); g[i] = "effacee" }
            r["pieces"] = l; r["genresDesPieces"] = g
            _ = try? await Nuage.écris([r], si: .ifServerRecordUnchanged)
        }
    }

    // MARK: Les problèmes connus

    private func lisLesConnus() async {
        guard let l = try? await Nuage.lis("Connu"), let v = try? await Nuage.lis("MoiAussi") else { return }
        connus = l.map { r in
            ProblèmeConnu(id: r.recordID.recordName, titre: r["titre"] as? String ?? "", texte: r["texte"] as? String ?? "", état: ÉtatDeSignalement(rawValue: r["etat"] as? String ?? "") ?? .ouvert,
                          version: r["corrige"] as? String ?? "", date: r.modificationDate ?? Date())
        }.sorted { $0.date > $1.date }
        var qui: [String: Set<String>] = [:]
        for r in v { if let c = r["connu"] as? String { let q = r.creatorUserRecordID?.recordName ?? ""; qui[c, default: []].insert(compte.estMoi(q) ? "moi" : q) } }
        votesÉcrits = votesÉcrits.filter { $0.value.date.timeIntervalSinceNow > -300 }
        for (c, e) in votesÉcrits { if e.oui { qui[c, default: []].insert("moi") } else { qui[c]?.remove("moi") } }
        moiAussi = qui.mapValues(\.count)
        mesMoiAussi = Set(qui.filter { $0.value.contains("moi") }.keys)
    }
    func bascule(moiAussi c: String) async {
        guard let moi = compte.moi else { return problème = String(localized: "Connecte ce Mac à iCloud pour envoyer un signalement.", comment: "Signalements") }
        let oui = !mesMoiAussi.contains(c), id = CKRecord.ID(recordName: "moiaussi-\(c)-\(moi)")
        func montre(_ o: Bool) { if o { mesMoiAussi.insert(c) } else { mesMoiAussi.remove(c) }; moiAussi[c] = max(0, (moiAussi[c] ?? 0) + (o ? 1 : -1)) }
        montre(oui)
        votesÉcrits[c] = (oui, Date())
        do {
            let r = CKRecord(recordType: "MoiAussi", recordID: id); r["connu"] = c
            _ = try await Nuage.écris(oui ? [r] : [], retire: oui ? [] : [id])
        } catch { votesÉcrits[c] = nil; montre(!oui); refusé(error) }
    }
    private func rejoins(_ c: String) async {
        let clé = "signalementsRejoints", faits = Nuage.garde.stringArray(forKey: clé) ?? []
        guard !faits.contains(c), connus.contains(where: { $0.id == c }) else { return }
        Nuage.garde.set(faits + [c], forKey: clé)
        if !mesMoiAussi.contains(c) { await bascule(moiAussi: c) }
    }
    func publie(_ c: ProblèmeConnu) async {
        let r = CKRecord(recordType: "Connu", recordID: .init(recordName: c.id))
        r["titre"] = c.titre; r["texte"] = c.texte; r["etat"] = c.état.rawValue; r["corrige"] = c.version
        do {
            _ = try await Nuage.écris([r])
            connus.removeAll { $0.id == c.id }; connus.insert(c, at: 0)
        } catch { refusé(error) }
    }
    func retire(_ c: ProblèmeConnu) async {
        do { _ = try await Nuage.écris(retire: [.init(recordName: c.id)]); connus.removeAll { $0.id == c.id } } catch { refusé(error) }
    }

    #if DEBUG
    func montreLeMacFictif(miens m: [Signalement], reçus r: [Signalement], connus c: [ProblèmeConnu], moiAussi a: [String: Int]) { (miens, reçus, connus, moiAussi, mesMoiAussi) = (m, r, c, a, []) }
    #endif
}
