//  Demandes.swift
//  Vigyl
//
//  Un vote est une fiche `voix-<demande>-<compte>`, comptée par créateur distinct selon CloudKit : personne ne vote deux fois.
//  Le statut et la réponse vivent dans `Suite`, que seul le rôle Admin peut créer.

import CloudKit
import Foundation

nonisolated enum StatutDeDemande: String, CaseIterable, Identifiable, Sendable {
    case idée = "idea", enCours = "inProgress", faite = "done", refusée = "declined"
    var id: String { rawValue }
    var titre: String {
        switch self {
        case .idée: String(localized: "Idées", comment: "Demandes, onglet")
        case .enCours: String(localized: "En cours", comment: "Signalement ou demande, état")
        case .faite: String(localized: "Faites", comment: "Demandes, onglet")
        case .refusée: String(localized: "Pas possible", comment: "Demandes, onglet")
        }
    }
    var symbole: String {
        switch self { case .idée: "lightbulb"; case .enCours: "hammer"; case .faite: "checkmark.seal"; case .refusée: "xmark.circle" }
    }
}

nonisolated struct Demande: Identifiable, Hashable, Sendable {
    let id: String
    var titre: String, détail: String, auteur: String, créateur: String, date: Date
    var statut = StatutDeDemande.idée, réponse = "", version = "", fusion = ""
    var voix = 0, commentaires = 0, épinglée = 0
    var votée = false, deMoi = false, officielle = false
}
nonisolated struct CommentaireDeDemande: Identifiable, Hashable, Sendable {
    let id: String, demande: String
    var texte: String, auteur: String, créateur: String, date: Date
    var deMoi = false, officiel = false
}
nonisolated struct AbusSignalé: Identifiable, Hashable, Sendable { let id: String, demande: String, commentaire: String, raison: String }

@MainActor @Observable final class Demandes {
    static let partagé = Demandes()

    private(set) var toutes: [Demande] = []
    private(set) var commentaires: [String: [CommentaireDeDemande]] = [:]
    private(set) var abus: [AbusSignalé] = []
    private(set) var lecture = false
    private(set) var problème: String?
    /// Ce qui a été vu de chaque demande : son statut, sa réponse, son nombre de commentaires.
    private var vues = Nuage.garde.dictionary(forKey: cléVues) as? [String: String]
    @ObservationIgnored private var votes: [CKRecord] = []
    @ObservationIgnored private var masqués = Set(Nuage.garde.stringArray(forKey: cléMasqués) ?? [])
    @ObservationIgnored private var neufs: [String: (CommentaireDeDemande, Date)] = [:]
    @ObservationIgnored private var demandesNeuves: [String: (Demande, Date)] = [:]
    @ObservationIgnored private var retirés: [String: Date] = [:]
    @ObservationIgnored var trace: (String) -> Void = { _ in }
    @ObservationIgnored var notifie: (String, String, CheminDesRetours.Cible) -> Void = { _, _, _ in }

    private static let cléVues = "demandesVues", cléMasqués = "demandesMasquées", cléPosées = "demandesPosées", cléCommentées = "demandesCommentées", cléRègles = "demandesRègles", cléNotifiées = "demandesNotifiées"
    private var compte: CompteDesRetours { .partagé }

    var règlesAcceptées: Bool { Nuage.garde.bool(forKey: Self.cléRègles) }
    func accepteLesRègles() { Nuage.garde.set(true, forKey: Self.cléRègles) }

    func annonce(_ d: Demande) -> String {
        d.deMoi ? String(localized: "Ton idée a avancé", comment: "Notification")
            : vues?[d.id] == nil ? String(localized: "Nouvelle idée", comment: "Notification") : String(localized: "Du nouveau dans les idées", comment: "Notification")
    }
    func oublieLesEssais() async { toutes.removeAll { EssaiDesRetours.est($0.id) } }

    // MARK: Lire

    func vérifieEnSilence() async {
        guard Nuage.disponible, compte.admin || Nuage.garde.array(forKey: Self.cléPosées)?.isEmpty == false else { return }
        await relis()
        var dites = Nuage.garde.stringArray(forKey: Self.cléNotifiées) ?? []   // dans l'ordre : un Set coupé à 300 en perdait au hasard
        for d in toutes where nouvelle(d) && !dites.contains("\(d.id).\(signature(d))") {
            dites.append("\(d.id).\(signature(d))")
            notifie(annonce(d), d.titre, .idée(d.id))
        }
        Nuage.garde.set(Array(dites.suffix(300)), forKey: Self.cléNotifiées)
    }

    func relis() async {
        #if DEBUG
        if MacFictif.actif { return }
        #endif
        guard Nuage.disponible, !lecture else { return }
        lecture = true
        defer { lecture = false }
        await compte.lis()
        _ = await SemisDesRetours.publie(trace: trace)
        do {
            let d = try await Nuage.lis("Demande"), s = try await Nuage.lis("Suite"), c = try await Nuage.lis("Commentaire")
            votes = try await Nuage.lis("Voix")
            range(d, votes, s, c)
            abus = compte.admin ? ((try? await Nuage.lis("Signalement")) ?? []).map { AbusSignalé(id: $0.recordID.recordName, demande: $0["demande"] as? String ?? "", commentaire: $0["commentaire"] as? String ?? "", raison: $0["raison"] as? String ?? "") } : []
            problème = nil
            // Première lecture : tout ce qui existe déjà est vu, l'orange ne marque que la suite.
            if vues == nil { vues = Dictionary(toutes.map { ($0.id, signature($0)) }, uniquingKeysWith: { a, _ in a }); gardeLesVues() }
        } catch {
            problème = Signalements.injoignable
            trace(String(localized: "ÉCHEC de la lecture des demandes, \(Nuage.décris(error))", comment: "Texte de Vigyl : trace, constat ou notification"))
        }
    }

    private func range(_ d: [CKRecord], _ v: [CKRecord], _ s: [CKRecord], _ c: [CKRecord]) {
        func qui(_ r: CKRecord) -> String { r.creatorUserRecordID?.recordName ?? "" }
        func texte(_ r: CKRecord, _ k: String) -> String { r[k] as? String ?? "" }
        var votants: [String: Set<String>] = [:]
        for r in v { votants[texte(r, "demande"), default: []].insert(compte.estMoi(qui(r)) ? "moi" : qui(r)) }
        let suites = Dictionary(s.map { (texte($0, "demande"), $0) }, uniquingKeysWith: { a, _ in a })
        var l = d.map { r in
            var x = Demande(id: r.recordID.recordName, titre: texte(r, "titre"), détail: texte(r, "detail"), auteur: texte(r, "auteur"), créateur: qui(r), date: r.creationDate ?? Date())
            let essai = EssaiDesRetours.est(x.id)
            x.deMoi = !essai && compte.estMoi(qui(r)); x.officielle = !essai && compte.estOfficiel(qui(r))
            if let s = suites[x.id] {
                x.statut = StatutDeDemande(rawValue: texte(s, "statut")) ?? .idée
                (x.réponse, x.version, x.fusion) = (texte(s, "reponse"), texte(s, "version"), texte(s, "fusion"))
                x.épinglée = s["epingle"] as? Int ?? 0
            }
            return x
        }
        demandesNeuves = demandesNeuves.filter { $0.value.1.timeIntervalSinceNow > -60 }
        retirés = retirés.filter { $0.value.timeIntervalSinceNow > -60 }
        neufs = neufs.filter { $0.value.1.timeIntervalSinceNow > -60 }
        for (id, x) in demandesNeuves where !l.contains(where: { $0.id == id }) { l.append(x.0); votants[id, default: []].insert("moi") }
        // Une demande fusionnée donne ses votants à l'autre, comptés une fois.
        for x in l where !x.fusion.isEmpty { votants[x.fusion, default: []].formUnion(votants[x.id] ?? []) }

        var dits = c.map { r in
            var x = CommentaireDeDemande(id: r.recordID.recordName, demande: texte(r, "demande"), texte: texte(r, "texte"), auteur: texte(r, "auteur"), créateur: qui(r), date: r.creationDate ?? Date())
            x.deMoi = compte.estMoi(qui(r)); x.officiel = compte.estOfficiel(qui(r))
            return x
        }
        for (id, x) in neufs { dits.removeAll { $0.id == id }; dits.append(x.0) }
        commentaires = Dictionary(grouping: dits.filter { retirés[$0.id] == nil && montré($0.id, $0.créateur, $0.deMoi) }.sorted { $0.date < $1.date }, by: \.demande)
        toutes = l.filter { $0.fusion.isEmpty && !$0.titre.isEmpty && retirés[$0.id] == nil && montré($0.id, $0.créateur, $0.deMoi) }.map {
            var x = $0
            x.voix = votants[x.id]?.count ?? 0; x.votée = votants[x.id]?.contains("moi") == true; x.commentaires = commentaires[x.id]?.count ?? 0
            return x
        }
    }
    private func montré(_ id: String, _ créateur: String, _ deMoi: Bool) -> Bool { EssaiDesRetours.est(id) ? compte.admin : deMoi || !(masqués.contains(id) || masqués.contains(créateur)) }

    func liste(_ s: StatutDeDemande, récentes: Bool, miennes: Bool) -> [Demande] {
        toutes.filter { $0.statut == s && (!miennes || $0.deMoi || $0.votée) }.sorted { (a: Demande, b: Demande) -> Bool in
            if a.épinglée != b.épinglée { return a.épinglée > b.épinglée }
            if récentes || a.voix == b.voix { return a.date > b.date }
            return a.voix > b.voix
        }
    }
    func nombre(_ s: StatutDeDemande) -> Int { toutes.count { $0.statut == s } }
    func nouvelles(dans s: StatutDeDemande) -> Int { toutes.count { $0.statut == s && nouvelle($0) } }

    /// Déjà demandé ? Des mots en commun avec le titre, trois demandes au plus.
    func semblables(à t: String) -> [Demande] {
        func mots(_ t: String) -> Set<String> {
            Set(t.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil).components(separatedBy: .alphanumerics.inverted).filter { $0.count >= 3 })
                .subtracting(["the", "and", "for", "with", "that", "this", "les", "des", "pour", "avec", "une", "dans", "qui", "que", "sur", "pas", "plus", "est", "add", "ajouter", "vigyl", "mac"])
        }
        let m = mots(t)
        guard !m.isEmpty else { return [] }
        let communs: [(d: Demande, n: Int)] = toutes.map { ($0, mots($0.titre).intersection(m).count) }
        let rangés = communs.filter { $0.n >= min(2, m.count) }.sorted { (a, b) -> Bool in a.n == b.n ? a.d.voix > b.d.voix : a.n > b.n }
        return rangés.prefix(3).map(\.d)
    }

    // MARK: Le nouveau

    private func signature(_ d: Demande) -> String { "\(d.statut.rawValue)|\(d.réponse.count)|\(d.commentaires)" }
    func nouvelle(_ d: Demande) -> Bool {
        guard let vues, compte.admin || d.deMoi, vues[d.id] != signature(d) else { return false }
        return !(vues[d.id] == nil && d.deMoi) && commentaires[d.id]?.last?.deMoi != true
    }
    var nouvelles: Int { toutes.count(where: nouvelle) }
    /// Le petit chiffre de la ligne : les commentaires arrivés depuis, ou 1 pour une idée neuve, un statut ou une réponse.
    func nouveaux(_ d: Demande) -> Int {
        guard nouvelle(d) else { return 0 }
        let avant = vues?[d.id].flatMap { $0.split(separator: "|").last }.flatMap { Int($0) }
        return max(1, avant.map { d.commentaires - $0 } ?? 1)
    }
    func marqueVue(_ d: Demande) {
        guard vues?[d.id] != signature(d) else { return }
        vues?[d.id] = signature(d); gardeLesVues()
    }
    private func gardeLesVues() { Nuage.garde.set(vues, forKey: Self.cléVues) }

    // MARK: Proposer, voter, commenter

    static let titreMaximum = 90, texteMaximum = 2_000
    private func reste(_ clé: String, sur n: Int) -> Bool { ((Nuage.garde.array(forKey: clé) as? [Double]) ?? []).count { Date().timeIntervalSince1970 - $0 < 86_400 } < n }
    private func compteUn(_ clé: String) { Nuage.garde.set(Array(((Nuage.garde.array(forKey: clé) as? [Double]) ?? []).suffix(30)) + [Date().timeIntervalSince1970], forKey: clé) }

    private func refus(_ textes: [String]) -> String? {
        guard compte.connecté else { return String(localized: "Connecte ce Mac à iCloud pour proposer, voter et commenter. Lire ne demande rien.", comment: "Demandes") }
        guard textes.allSatisfy(FiltreDeTexte.accepte) else { return String(localized: "Impossible de publier ça. Reste courtois, et sans lien.", comment: "Demandes") }
        return textes.contains { $0.count > Self.texteMaximum } ? String(localized: "\(Self.texteMaximum) signes au plus.", comment: "Demandes ; un nombre") : nil
    }

    /// Nil quand c'est publié ; sinon pourquoi pas.
    func propose(_ titre: String, _ détail: String) async -> String? {
        let t = String(titre.trimmingCharacters(in: .whitespacesAndNewlines).prefix(Self.titreMaximum)), x = détail.trimmingCharacters(in: .whitespacesAndNewlines)
        if let r = refus([t, x, compte.nom]) { return r }
        guard t.count >= 4 else { return String(localized: "Quelques mots de plus dans le titre.", comment: "Demandes") }
        guard compte.admin || reste(Self.cléPosées, sur: 3) else { return String(localized: "Trois demandes par jour au plus. Reviens demain.", comment: "Demandes") }
        let r = CKRecord(recordType: "Demande", recordID: .init(recordName: "demande-" + UUID().uuidString))
        r["titre"] = t; r["detail"] = x; r["auteur"] = compte.nom; r["langue"] = Langue.locale.language.languageCode?.identifier ?? "en"
        guard await écris([r]) else { return problème }
        compteUn(Self.cléPosées)
        var d = Demande(id: r.recordID.recordName, titre: t, détail: x, auteur: compte.nom, créateur: CKCurrentUserDefaultName, date: Date())
        d.deMoi = true; d.officielle = compte.estOfficiel(CKCurrentUserDefaultName)
        toutes.insert(d, at: 0)
        await vote(d)
        d.voix = 1; d.votée = true
        demandesNeuves[d.id] = (d, Date())
        marqueVue(d)
        return nil
    }

    func vote(_ d: Demande) async {
        guard let moi = compte.moi, let i = toutes.firstIndex(where: { $0.id == d.id }) else {
            return problème = refus([])
        }
        let oui = !toutes[i].votée, id = CKRecord.ID(recordName: "voix-\(d.id)-\(moi)")
        // À l'écran tout de suite, repris si iCloud refuse.
        func montre(_ o: Bool) { if let i = toutes.firstIndex(where: { $0.id == d.id }) { toutes[i].votée = o; toutes[i].voix += o ? 1 : -1 } }
        montre(oui)
        let r = CKRecord(recordType: "Voix", recordID: id); r["demande"] = d.id
        if await !écris(oui ? [r] : [], retire: oui ? [] : [id]) { montre(!oui) }
    }

    func commente(_ d: Demande, _ texte: String) async -> String? {
        let t = texte.trimmingCharacters(in: .whitespacesAndNewlines)
        if let r = refus([t, compte.nom]) { return r }
        guard t.count >= 2 else { return nil }
        guard compte.admin || reste(Self.cléCommentées, sur: 20) else { return String(localized: "Vingt commentaires par jour au plus. Reviens demain.", comment: "Demandes") }
        let r = CKRecord(recordType: "Commentaire", recordID: .init(recordName: "commentaire-" + UUID().uuidString))
        r["demande"] = d.id; r["texte"] = t; r["auteur"] = compte.nom
        guard await écris([r]) else { return problème }
        compteUn(Self.cléCommentées)
        var c = CommentaireDeDemande(id: r.recordID.recordName, demande: d.id, texte: t, auteur: compte.nom, créateur: CKCurrentUserDefaultName, date: Date())
        c.deMoi = true; c.officiel = compte.estOfficiel(CKCurrentUserDefaultName)
        neufs[c.id] = (c, Date())
        commentaires[d.id, default: []].append(c)
        recompte(d.id)
        return nil
    }
    func modifie(_ c: CommentaireDeDemande, _ texte: String) async -> String? {
        let t = texte.trimmingCharacters(in: .whitespacesAndNewlines)
        if let r = refus([t]) { return r }
        guard t.count >= 2, let r = try? await Nuage.base.record(for: .init(recordName: c.id)) else { return Signalements.injoignable }
        r["texte"] = t
        guard await écris([r]) else { return problème }
        var n = c; n.texte = t
        neufs[c.id] = (n, Date())
        if let i = commentaires[c.demande]?.firstIndex(where: { $0.id == c.id }) { commentaires[c.demande]?[i] = n }
        return nil
    }
    private func recompte(_ id: String) {
        guard let i = toutes.firstIndex(where: { $0.id == id }) else { return }
        toutes[i].commentaires = commentaires[id]?.count ?? 0
        marqueVue(toutes[i])
    }

    // MARK: Retirer, masquer, signaler un abus

    func supprime(_ c: CommentaireDeDemande) async {
        guard await écris(retire: [.init(recordName: c.id)] + abus.filter { $0.commentaire == c.id }.map { .init(recordName: $0.id) }) else { return }
        neufs[c.id] = nil; retirés[c.id] = Date()
        commentaires[c.demande]?.removeAll { $0.id == c.id }; abus.removeAll { $0.commentaire == c.id }
        recompte(c.demande)
    }
    func peutSupprimer(_ d: Demande) -> Bool { compte.admin || (d.deMoi && d.statut == .idée && d.réponse.isEmpty && d.voix <= (d.votée ? 1 : 0) && d.commentaires == 0) }
    func supprime(_ d: Demande) async {
        var ids = [CKRecord.ID(recordName: d.id)]
        // Mon propre vote à part : tout juste posé, il n'est pas encore dans `votes` (resté seul à l'essai du 27 décembre 2026).
        if let moi = compte.moi { ids.append(.init(recordName: "voix-\(d.id)-\(moi)")) }
        if compte.admin {
            ids += votes.filter { $0["demande"] as? String == d.id }.map(\.recordID).filter { !ids.contains($0) } + (commentaires[d.id] ?? []).map { .init(recordName: $0.id) }
                + abus.filter { $0.demande == d.id }.map { .init(recordName: $0.id) } + [.init(recordName: "suite-\(d.id)")]
        }
        guard await écris(retire: ids) else { return }
        demandesNeuves[d.id] = nil; retirés[d.id] = Date()
        toutes.removeAll { $0.id == d.id }; abus.removeAll { $0.demande == d.id }
    }
    /// Masque pour soi : une fiche, ou tout ce qu'écrit un compte.
    func masque(_ clé: String) {
        guard !clé.isEmpty else { return }
        masqués.insert(clé)
        Nuage.garde.set(Array(masqués), forKey: Self.cléMasqués)
        toutes.removeAll { !$0.deMoi && ($0.id == clé || $0.créateur == clé) }
        for k in commentaires.keys { commentaires[k]?.removeAll { !$0.deMoi && ($0.id == clé || $0.créateur == clé) } }
    }
    func signale(demande: String, commentaire: String? = nil, créateur: String, raison: String) async {
        masque(commentaire ?? demande)
        guard let moi = compte.moi else { return }
        let r = CKRecord(recordType: "Signalement", recordID: .init(recordName: "signal-\(commentaire ?? demande)-\(moi)"))
        r["demande"] = demande; r["commentaire"] = commentaire ?? ""; r["raison"] = raison; r["vise"] = créateur
        _ = await écris([r])
    }

    // MARK: Le côté d'emm

    func décide(_ d: Demande, statut: StatutDeDemande? = nil, réponse: String? = nil, version: String? = nil, fusion: String? = nil, épingle: Bool? = nil) async {
        var x = toutes.first { $0.id == d.id } ?? d
        if let statut { x.statut = statut }
        if let réponse { x.réponse = réponse }
        if let version { x.version = version }
        if let fusion { x.fusion = fusion }
        if let épingle { x.épinglée = épingle ? Int(Date().timeIntervalSince1970) : 0 }
        let r = CKRecord(recordType: "Suite", recordID: .init(recordName: "suite-\(d.id)"))
        r["demande"] = d.id; r["statut"] = x.statut.rawValue; r["reponse"] = x.réponse; r["version"] = x.version; r["fusion"] = x.fusion; r["epingle"] = x.épinglée
        guard await écris([r]) else { return }
        if let i = toutes.firstIndex(where: { $0.id == d.id }) { toutes[i] = x; marqueVue(x) }
        if fusion != nil { await relis() }
    }
    func écarte(_ a: AbusSignalé) async { if await écris(retire: [.init(recordName: a.id)]) { abus.removeAll { $0.id == a.id } } }

    private func écris(_ l: [CKRecord] = [], retire: [CKRecord.ID] = []) async -> Bool {
        do { _ = try await Nuage.écris(l, retire: retire); problème = nil; return true } catch {
            problème = (error as? CKError)?.code == .permissionFailure ? String(localized: "iCloud a refusé : ce compte n'a pas le droit de faire ça.", comment: "Signalements et demandes") : Signalements.injoignable
            trace(String(localized: "ÉCHEC de l'écriture, \(Nuage.décris(error))", comment: "Texte de Vigyl : trace, constat ou notification"))
            return false
        }
    }

    #if DEBUG
    func montreLeMacFictif(_ l: [Demande], _ c: [String: [CommentaireDeDemande]], vues v: [String: String]) { (toutes, commentaires, vues) = (l, c, v) }
    #endif
}
