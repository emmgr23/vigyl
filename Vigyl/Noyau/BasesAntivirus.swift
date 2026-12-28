//  BasesAntivirus.swift
//  Vigyl
//
//  CE QUI PART DU MAC : l'EMPREINTE SHA-256 d'un fichier, 64 caractères. Jamais le fichier.
//
//  `hypothèse` sur chaque format de réponse : les adresses et les en-têtes viennent de la
//  documentation des éditeurs, lue le 19 octobre 2026 (VirusTotal : GET /api/v3/files/{id}, en-tête
//  x-apikey ; MalwareBazaar : POST mb-api.abuse.ch/api/v1, query=get_info, en-tête Auth-Key ;
//  MetaDefender : GET /hash/{hash}, en-tête apikey ; Kaspersky : GET opentip /search/hash, en-tête
//  non confirmé). Le bouton « Tester » de chaque carte est le banc : il interroge l'empreinte du
//  fichier de test EICAR, que tous les antivirus reconnaissent, et montre la réponse brute.

import Foundation

nonisolated enum ServiceAntivirus: String, CaseIterable, Identifiable, Codable, Sendable {
    case virusTotal, malwareBazaar, metaDefender, kaspersky, clamAV

    var id: String { rawValue }

    var nom: String {
        switch self {
        case .virusTotal: "VirusTotal"
        case .malwareBazaar: "MalwareBazaar"
        case .metaDefender: "MetaDefender"
        case .kaspersky: "Kaspersky OpenTIP"
        case .clamAV: "ClamAV"
        }
    }

    var éditeur: String {
        switch self {
        case .virusTotal: "Google"
        case .malwareBazaar: "abuse.ch"
        case .metaDefender: "OPSWAT"
        case .kaspersky: "Kaspersky"
        case .clamAV: "Cisco Talos"
        }
    }

    var symbole: String {
        switch self {
        case .virusTotal: "square.stack.3d.up"
        case .malwareBazaar: "ladybug"
        case .metaDefender: "shield.lefthalf.filled"
        case .kaspersky: "magnifyingglass"
        case .clamAV: "desktopcomputer"
        }
    }

    /// Ce que le service apporte, en une ligne.
    var apport: String {
        switch self {
        case .virusTotal: String(localized: "Environ 70 antivirus d'un coup, la référence. Connaît la plupart des fichiers déjà vus dans le monde.", comment: "Bases antivirus")
        case .malwareBazaar: String(localized: "Les logiciels malveillants repérés ces derniers jours par des chercheurs, souvent avant les antivirus.", comment: "Bases antivirus")
        case .metaDefender: String(localized: "Une vingtaine d'antivirus, un second avis indépendant de VirusTotal.", comment: "Bases antivirus")
        case .kaspersky: String(localized: "La réputation d'un fichier selon Kaspersky : dangereux, douteux, connu ou inconnu.", comment: "Bases antivirus")
        case .clamAV: String(localized: "Un antivirus libre qui tourne sur ton Mac, sans internet ni clé. Lourd : environ 1 Go de mémoire.", comment: "Bases antivirus")
        }
    }

    /// Les conditions telles qu'elles ont été lues, à relire chez l'éditeur.
    var conditions: String {
        switch self {
        case .virusTotal: String(localized: "Gratuit : 4 demandes par minute, 500 par jour, usage personnel. Interdit dans un produit commercial.", comment: "Bases antivirus")
        case .malwareBazaar: String(localized: "Gratuit pour un usage non lucratif. Un usage commercial passe par Spamhaus.", comment: "Bases antivirus")
        case .metaDefender: String(localized: "Compte gratuit avec un quota quotidien, à lire dans ton compte OPSWAT.", comment: "Bases antivirus")
        case .kaspersky: String(localized: "Compte gratuit avec un quota, à lire sur le portail de Kaspersky.", comment: "Bases antivirus")
        case .clamAV: String(localized: "Logiciel libre (GPL), installé par Homebrew quand tu cliques sur Installer, et retiré de la même façon.", comment: "Bases antivirus")
        }
    }

    var besoinDeClé: Bool { self != .clamAV }

    /// Les étapes pour obtenir la clé, chacune avec son lien quand il y en a un.
    var étapes: [(texte: String, lien: URL?)] {
        switch self {
        case .virusTotal: [
            (String(localized: "Crée un compte gratuit sur VirusTotal.", comment: "Étape d'une base antivirus"), URL(string: "https://www.virustotal.com/gui/join-us")),
            (String(localized: "Ouvre ta page de clé : ton avatar en haut à droite, puis API key.", comment: "Étape d'une base antivirus"), URL(string: "https://www.virustotal.com/gui/my-apikey")),
            (String(localized: "Copie la clé et colle-la ci-dessous.", comment: "Étape d'une base antivirus"), nil)]
        case .malwareBazaar: [
            (String(localized: "Connecte toi au portail d'abuse.ch (avec un compte GitHub, Google ou autre).", comment: "Étape d'une base antivirus"), URL(string: "https://auth.abuse.ch/")),
            (String(localized: "Dans ton profil, crée une « Auth-Key ». La même sert à MalwareBazaar, URLhaus et ThreatFox.", comment: "Étape d'une base antivirus"), nil),
            (String(localized: "Copie la clé et colle-la ci-dessous.", comment: "Étape d'une base antivirus"), nil)]
        case .metaDefender: [
            (String(localized: "Crée un compte gratuit sur MetaDefender Cloud.", comment: "Étape d'une base antivirus"), URL(string: "https://metadefender.opswat.com/")),
            (String(localized: "Ouvre ton compte : la clé d'API y est affichée.", comment: "Étape d'une base antivirus"), nil),
            (String(localized: "Copie la clé et colle-la ci-dessous.", comment: "Étape d'une base antivirus"), nil)]
        case .kaspersky: [
            (String(localized: "Crée un compte sur le portail Kaspersky Threat Intelligence.", comment: "Étape d'une base antivirus"), URL(string: "https://opentip.kaspersky.com/")),
            (String(localized: "Dans ton profil, onglet API, demande un jeton.", comment: "Étape d'une base antivirus"), nil),
            (String(localized: "Copie le jeton et colle-le ci-dessous.", comment: "Étape d'une base antivirus"), nil)]
        case .clamAV: [
            (String(localized: "Il faut Homebrew. S'il manque, installe-le depuis son site : c'est lui qui demande ton mot de passe, jamais Vigyl.", comment: "Étape d'une base antivirus"), URL(string: "https://brew.sh/")),
            (String(localized: "Clique sur Installer ClamAV : Vigyl lance Homebrew, prépare la configuration et télécharge la base de signatures.", comment: "Étape d'une base antivirus"), nil),
            (String(localized: "Compte quelques minutes et environ 400 Mo. La documentation de ClamAV est ici.", comment: "Étape d'une base antivirus"), URL(string: "https://docs.clamav.net/manual/Installing.html"))]
        }
    }

    /// L'identifiant de rangement dans le trousseau, fixe par service : la clé survit aux versions.
    var identifiantTrousseau: UUID {
        let n: Int = switch self {
        case .virusTotal: 1
        case .malwareBazaar: 2
        case .metaDefender: 3
        case .kaspersky: 4
        case .clamAV: 5
        }
        return UUID(uuidString: "5649474C-4241-5345-0000-00000000000\(n)")!
    }
}

nonisolated struct DernierTest: Codable, Sendable, Equatable {
    let date: Date
    /// Le service a répondu avec cette clé : reconnu, inconnu ou rien trouvé, peu importe.
    let actif: Bool
    let refusée: Bool
    let texte: String

    /// 24 heures : au delà, la clé est retestée à l'ouverture de la rubrique. Une requête par jour
    /// et par service, sur 500 chez VirusTotal, la plus petite limite publiée.
    static let validité: TimeInterval = 24 * 3600

    private static func clé(_ s: ServiceAntivirus) -> String { "basesAntivirus.dernierTest.\(s.rawValue)" }

    /// Une lecture ratée rend nil, et nil veut dire « jamais testé » : la seule conséquence est un
    /// nouveau test, qui coûte une requête. Ce n'est pas un fichier de travail.
    static func lis(_ s: ServiceAntivirus) -> DernierTest? {
        guard let d = UserDefaults.standard.data(forKey: clé(s)) else { return nil }
        do { return try JSONDecoder().decode(DernierTest.self, from: d) } catch { return nil }
    }

    static func écris(_ t: DernierTest?, pour s: ServiceAntivirus) throws {
        guard let t else { UserDefaults.standard.removeObject(forKey: clé(s)); return }
        UserDefaults.standard.set(try JSONEncoder().encode(t), forKey: clé(s))
    }
}

/// Ce qu'un service dit d'une empreinte, déjà traduit.
nonisolated enum VerdictService: Codable, Sendable, Equatable {
    /// Reconnu dangereux : le nombre de moteurs (quand le service en a) et le nom de la menace.
    case reconnu(moteurs: Int?, sur: Int?, nom: String?)
    case suspect(String?)
    /// Connu, et aucun moteur ne le reconnaît. Ce n'est PAS « sain » (D5).
    case rienTrouvé(sur: Int?)
    /// Le service ne connaît pas ce fichier.
    case inconnu
    case cléRefusée
    case quotaAtteint
    case erreur(String)
}

/// Une ligne de ce qu'un service a trouvé : un moteur et le nom qu'il donne, ou un renseignement
/// sur le fichier (type, première vue, étiquettes). Lu tel quel dans la réponse, jamais déduit.
nonisolated struct DétailService: Codable, Sendable, Equatable, Hashable {
    enum Genre: String, Codable, Sendable { case détection, renseignement, règle, sansDétection }
    let genre: Genre
    let clé: String
    let valeur: String
}

nonisolated struct RéponseService: Codable, Sendable, Equatable {
    let service: ServiceAntivirus
    let verdict: VerdictService
    let codeHTTP: Int?
    let ms: Int
    /// Le début de la réponse brute, pour le banc. Jamais de clé dedans : la clé part en en-tête.
    let brut: String
    var détails: [DétailService] = []
}

nonisolated enum InterrogationAntivirus {
    /// Le fichier de test EICAR, 68 octets, que tous les antivirus reconnaissent par convention.
    static let empreinteEICAR = "275a021bbfb6489e54d471899f7db9d1663fc695ec2fe2a2c4538aabf651fd0f"
    /// 15 secondes : un service lent ne doit pas tenir une analyse en otage.
    static let délai: TimeInterval = 15
    /// 400 caractères de réponse brute gardés pour le banc.
    static let brutGardé = 400

    @concurrent static func interroge(_ service: ServiceAntivirus, empreinte: String, clé: String) async -> RéponseService {
        let chrono = ContinuousClock.now
        func ms() -> Int { Int(chrono.duration(to: .now) / .milliseconds(1)) }
        if service == .clamAV {
            return RéponseService(service: service, verdict: .erreur(String(localized: "ClamAV ne s'interroge pas par empreinte : il lit le fichier sur ton Mac.", comment: "Bases antivirus")),
                                  codeHTTP: nil, ms: 0, brut: "")
        }
        var requête: URLRequest
        switch service {
        case .virusTotal:
            requête = URLRequest(url: URL(string: "https://www.virustotal.com/api/v3/files/\(empreinte)")!, timeoutInterval: délai)
            requête.setValue(clé, forHTTPHeaderField: "x-apikey")
        case .malwareBazaar:
            requête = URLRequest(url: URL(string: "https://mb-api.abuse.ch/api/v1/")!, timeoutInterval: délai)
            requête.httpMethod = "POST"
            requête.setValue(clé, forHTTPHeaderField: "Auth-Key")
            requête.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
            requête.httpBody = Data("query=get_info&hash=\(empreinte)".utf8)
        case .metaDefender:
            requête = URLRequest(url: URL(string: "https://api.metadefender.com/v4/hash/\(empreinte)")!, timeoutInterval: délai)
            requête.setValue(clé, forHTTPHeaderField: "apikey")
        case .kaspersky:
            requête = URLRequest(url: URL(string: "https://opentip.kaspersky.com/api/v1/search/hash?request=\(empreinte)")!, timeoutInterval: délai)
            requête.setValue(clé, forHTTPHeaderField: "x-api-key")
        case .clamAV:
            return RéponseService(service: service, verdict: .erreur(""), codeHTTP: nil, ms: 0, brut: "")
        }
        requête.setValue("Vigyl", forHTTPHeaderField: "User-Agent")
        do {
            let (données, réponse) = try await URLSession.shared.data(for: requête)
            let code = (réponse as? HTTPURLResponse)?.statusCode ?? 0
            let brut = String(decoding: données.prefix(brutGardé), as: UTF8.self)
            // `try?` admis ici : une réponse qui n'est pas du JSON n'est pas un fichier de travail,
            // et `lis` en fait une erreur avec le code HTTP, jamais un « rien trouvé ».
            let objet = try? JSONSerialization.jsonObject(with: données) as? [String: Any]
            return RéponseService(service: service, verdict: lis(service, code: code, objet: objet), codeHTTP: code, ms: ms(), brut: brut,
                                  détails: code == 200 ? détails(service, objet: objet) : [])
        } catch {
            return RéponseService(service: service, verdict: .erreur(error.localizedDescription), codeHTTP: nil, ms: ms(), brut: "")
        }
    }

    /// LA LECTURE DE CHAQUE RÉPONSE, tolérante : un champ absent ne fait jamais un « rien trouvé ».
    static func lis(_ service: ServiceAntivirus, code: Int, objet: [String: Any]?) -> VerdictService {
        if code == 401 || code == 403 { return .cléRefusée }
        if code == 429 { return .quotaAtteint }
        switch service {
        case .virusTotal:
            if code == 404 { return .inconnu }
            guard code == 200, let a = (objet?["data"] as? [String: Any])?["attributes"] as? [String: Any],
                  let s = a["last_analysis_stats"] as? [String: Int] else { return .erreur("HTTP \(code)") }
            // LE TOTAL EST CELUI DES MOTEURS QUI ONT LU LE FICHIER. Mesuré le 19 octobre 2026 : Vigyl
            // affichait « 2 sur 75 » quand la page de VirusTotal disait « 2/60 » pour la même empreinte.
            // Les 15 d'écart sont les moteurs qui ne lisent pas ce type de fichier (type-unsupported)
            // ou n'ont pas répondu à temps : ils n'ont rien dit, ils ne comptent pas.
            let total = ["malicious", "suspicious", "undetected", "harmless"].reduce(0) { $0 + (s[$1] ?? 0) }
            let nom = (a["popular_threat_classification"] as? [String: Any])?["suggested_threat_label"] as? String
            let mal = s["malicious"] ?? 0
            if mal > 0 { return .reconnu(moteurs: mal, sur: total, nom: nom) }
            if (s["suspicious"] ?? 0) > 0 { return .suspect(nom) }
            return .rienTrouvé(sur: total)
        case .malwareBazaar:
            guard code == 200, let statut = objet?["query_status"] as? String else { return .erreur("HTTP \(code)") }
            switch statut {
            case "ok":
                let d = (objet?["data"] as? [[String: Any]])?.first
                return .reconnu(moteurs: nil, sur: nil, nom: d?["signature"] as? String)
            case "hash_not_found", "no_results": return .inconnu
            case "unknown_auth_key", "invalid_auth_key", "missing_auth_key": return .cléRefusée
            default: return .erreur(statut)
            }
        case .metaDefender:
            if code == 404 { return .inconnu }
            guard code == 200, let r = objet?["scan_results"] as? [String: Any] else { return .erreur("HTTP \(code)") }
            let détectés = r["total_detected_avs"] as? Int ?? 0
            let total = r["total_avs"] as? Int
            if détectés > 0 { return .reconnu(moteurs: détectés, sur: total, nom: (objet?["threat_name"] as? String)) }
            return .rienTrouvé(sur: total)
        case .kaspersky:
            if code == 404 || code == 400 { return .inconnu }
            guard code == 200, let zone = objet?["Zone"] as? String else { return .erreur("HTTP \(code)") }
            let statut = (objet?["FileGeneralInfo"] as? [String: Any])?["FileStatus"] as? String
            switch zone.lowercased() {
            case "red": return .reconnu(moteurs: nil, sur: nil, nom: statut)
            case "yellow", "orange": return .suspect(statut)
            case "green": return .rienTrouvé(sur: nil)
            default: return .inconnu
            }
        case .clamAV:
            return .erreur("")
        }
    }

    /// 80 détections gardées au plus : VirusTotal en compte 75 moteurs pour EICAR (mesuré le 19
    /// octobre 2026), donc toutes tiennent, et une réponse anormale ne remplit pas l'historique.
    static let détectionsGardées = 80

    /// CE QUE CHAQUE SERVICE A TROUVÉ, lu dans sa réponse. `hypothèse` sur les champs autres que
    /// ceux du verdict : tirés de la documentation de chaque éditeur (19 octobre 2026), jamais vus
    /// ici sur un fichier reconnu, sauf VirusTotal et MetaDefender sur EICAR. Un champ absent
    /// n'ajoute simplement pas de ligne.
    static func détails(_ service: ServiceAntivirus, objet: [String: Any]?) -> [DétailService] {
        guard let objet else { return [] }
        var d: [DétailService] = []
        func info(_ clé: String, _ valeur: Any?) {
            guard let valeur else { return }
            let texte: String
            switch valeur {
            case let s as String: texte = s
            case let n as Int: texte = String(n)
            case let t as [String]: texte = t.joined(separator: ", ")
            default: return
            }
            if !texte.isEmpty { d.append(DétailService(genre: .renseignement, clé: clé, valeur: texte)) }
        }
        func date(_ secondes: Any?) -> String? {
            (secondes as? Int).map { Date(timeIntervalSince1970: TimeInterval($0)).formatted(date: .abbreviated, time: .shortened) }
        }
        switch service {
        case .virusTotal:
            guard let a = (objet["data"] as? [String: Any])?["attributes"] as? [String: Any] else { return [] }
            info(String(localized: "Nom le plus courant", comment: "Détail d'une base antivirus"), a["meaningful_name"])
            info(String(localized: "Type", comment: "Détail d'une base antivirus"), a["type_description"])
            info(String(localized: "Première soumission", comment: "Détail d'une base antivirus"), date(a["first_submission_date"]))
            info(String(localized: "Dernière analyse", comment: "Détail d'une base antivirus"), date(a["last_analysis_date"]))
            info(String(localized: "Soumis", comment: "Détail d'une base antivirus"), (a["times_submitted"] as? Int).map { String(localized: "\($0) fois", comment: "Détail d'une base antivirus") })
            info(String(localized: "Réputation", comment: "Détail d'une base antivirus"), a["reputation"])
            info(String(localized: "Étiquettes", comment: "Détail d'une base antivirus"), a["tags"])
            if let s = a["last_analysis_stats"] as? [String: Int] {
                let n = { (c: String) in s[c] ?? 0 }
                info(String(localized: "Verdicts des moteurs", comment: "Détail d'une base antivirus"),
                     String(localized: "\(n("malicious")) dangereux, \(n("suspicious")) suspects, \(n("undetected") + n("harmless")) rien trouvé, \(n("type-unsupported")) ne lisent pas ce type de fichier, \(n("timeout") + n("confirmed-timeout") + n("failure")) sans réponse", comment: "Détail d'une base antivirus"))
            }
            if let c = a["popular_threat_classification"] as? [String: Any] {
                let cat = (c["popular_threat_category"] as? [[String: Any]])?.compactMap { $0["value"] as? String }
                info(String(localized: "Catégorie de menace", comment: "Détail d'une base antivirus"), cat)
            }
            if let v = a["total_votes"] as? [String: Int] {
                info(String(localized: "Votes de la communauté", comment: "Détail d'une base antivirus"),
                     String(localized: "\(v["malicious"] ?? 0) dangereux, \(v["harmless"] ?? 0) inoffensif", comment: "Détail d'une base antivirus"))
            }
            // 5 noms : les autres noms sous lesquels ce même fichier a circulé.
            info(String(localized: "Autres noms connus", comment: "Détail d'une base antivirus"), (a["names"] as? [String]).map { Array($0.prefix(5)) })
            info("MD5", a["md5"])
            info("SHA-1", a["sha1"])
            if let bacs = a["sandbox_verdicts"] as? [String: [String: Any]] {
                for (bac, v) in bacs.sorted(by: { $0.key < $1.key }) {
                    let noms = (v["malware_names"] as? [String] ?? []) + (v["malware_classification"] as? [String] ?? [])
                    let texte = ([(v["category"] as? String) ?? ""] + noms).filter { !$0.isEmpty }.joined(separator: ", ")
                    info(String(localized: "Bac à sable \(bac)", comment: "Détail d'une base antivirus"), texte)
                }
            }
            for r in (a["sigma_analysis_results"] as? [[String: Any]]) ?? [] {
                guard let titre = r["rule_title"] as? String else { continue }
                let description = (r["rule_description"] as? String).map { " : " + $0 } ?? ""
                d.append(DétailService(genre: .règle, clé: (r["rule_level"] as? String) ?? "?", valeur: titre + description))
            }
            for r in (a["crowdsourced_ids_results"] as? [[String: Any]]) ?? [] {
                guard let message = r["rule_msg"] as? String else { continue }
                d.append(DétailService(genre: .règle, clé: (r["alert_severity"] as? String) ?? "?", valeur: message))
            }
            if let r = a["last_analysis_results"] as? [String: [String: Any]] {
                for (moteur, v) in r.sorted(by: { $0.key.lowercased() < $1.key.lowercased() }) {
                    guard let catégorie = v["category"] as? String else { continue }
                    if catégorie == "malicious" || catégorie == "suspicious" {
                        d.append(DétailService(genre: .détection, clé: moteur, valeur: (v["result"] as? String) ?? catégorie))
                    } else if catégorie == "undetected" || catégorie == "harmless" {
                        d.append(DétailService(genre: .sansDétection, clé: moteur, valeur: catégorie))
                    }
                }
            }
        case .malwareBazaar:
            guard let e = (objet["data"] as? [[String: Any]])?.first else { return [] }
            info(String(localized: "Nom du fichier", comment: "Détail d'une base antivirus"), e["file_name"])
            info(String(localized: "Type", comment: "Détail d'une base antivirus"), e["file_type"])
            info(String(localized: "Famille", comment: "Détail d'une base antivirus"), e["signature"])
            info(String(localized: "Première vue", comment: "Détail d'une base antivirus"), e["first_seen"])
            info(String(localized: "Étiquettes", comment: "Détail d'une base antivirus"), e["tags"])
            info(String(localized: "Livré par", comment: "Détail d'une base antivirus"), e["delivery_method"])
            info(String(localized: "Signalé par", comment: "Détail d'une base antivirus"), e["reporter"])
        case .metaDefender:
            let fichier = objet["file_info"] as? [String: Any]
            info(String(localized: "Nom", comment: "Détail d'une base antivirus"), fichier?["display_name"])
            info(String(localized: "Type", comment: "Détail d'une base antivirus"), fichier?["file_type_description"])
            info(String(localized: "Famille", comment: "Détail d'une base antivirus"), objet["malware_family"])
            if let r = (objet["scan_results"] as? [String: Any])?["scan_details"] as? [String: [String: Any]] {
                for (moteur, v) in r.sorted(by: { $0.key.lowercased() < $1.key.lowercased() }) {
                    if let menace = v["threat_found"] as? String, !menace.isEmpty {
                        d.append(DétailService(genre: .détection, clé: moteur, valeur: menace))
                    } else {
                        d.append(DétailService(genre: .sansDétection, clé: moteur, valeur: "undetected"))
                    }
                }
            }
        case .kaspersky:
            let g = objet["FileGeneralInfo"] as? [String: Any]
            info(String(localized: "Zone", comment: "Détail d'une base antivirus"), objet["Zone"])
            info(String(localized: "Statut", comment: "Détail d'une base antivirus"), g?["FileStatus"])
            info(String(localized: "Type", comment: "Détail d'une base antivirus"), g?["Type"])
            info(String(localized: "Première vue", comment: "Détail d'une base antivirus"), g?["FirstSeen"])
        case .clamAV:
            break
        }
        let détections = d.filter { $0.genre == .détection }
        if détections.count > détectionsGardées {
            d = d.filter { $0.genre != .détection } + détections.prefix(détectionsGardées)
        }
        return d
    }

    /// ClamAV, s'il est installé : le chemin de clamscan, cherché aux deux préfixes de Homebrew.
    static var cheminClamscan: String? {
        ["/opt/homebrew/bin/clamscan", "/usr/local/bin/clamscan"].first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    @concurrent static func versionClamAV() async -> RéponseService {
        let chrono = ContinuousClock.now
        guard let c = cheminClamscan else {
            return RéponseService(service: .clamAV, verdict: .erreur(String(localized: "ClamAV n'est pas installé (clamscan introuvable dans /opt/homebrew/bin ni /usr/local/bin).", comment: "Bases antivirus")), codeHTTP: nil, ms: 0, brut: "")
        }
        do {
            let r = try await Commande.lance(c, ["--version"], délaiMaximal: 10)
            return RéponseService(service: .clamAV, verdict: r.code == 0 ? .rienTrouvé(sur: nil) : .erreur("code \(r.code)"),
                                  codeHTTP: nil, ms: Int(chrono.duration(to: .now) / .milliseconds(1)), brut: r.sortieNettoyée)
        } catch {
            return RéponseService(service: .clamAV, verdict: .erreur(String(describing: error)), codeHTTP: nil, ms: 0, brut: "")
        }
    }
}

extension InterrogationAntivirus {
    static let délaiClamscan: TimeInterval = 180

    /// ClamAV lit le fichier SUR LE MAC : rien ne part. Code 0, rien trouvé ; code 1, reconnu ;
    /// tout autre code, une erreur. `hypothèse` sur la forme « chemin: Nom FOUND » de la sortie,
    /// documentée par ClamAV et jamais exécutée ici sur un vrai fichier reconnu.
    @concurrent static func scanneAvecClamAV(_ chemin: String) async -> RéponseService {
        let chrono = ContinuousClock.now
        func ms() -> Int { Int(chrono.duration(to: .now) / .milliseconds(1)) }
        guard let c = cheminClamscan else {
            return RéponseService(service: .clamAV, verdict: .erreur(String(localized: "ClamAV n'est pas installé.", comment: "Bases antivirus")), codeHTTP: nil, ms: 0, brut: "")
        }
        do {
            let r = try await Commande.lance(c, ["--no-summary", "--infected", "-r", chemin], délaiMaximal: délaiClamscan)
            let brut = String(r.sortieNettoyée.prefix(brutGardé))
            switch r.code {
            case 0: return RéponseService(service: .clamAV, verdict: .rienTrouvé(sur: nil), codeHTTP: nil, ms: ms(), brut: brut)
            case 1:
                let nom = r.sortieNettoyée.split(separator: "\n").first { $0.hasSuffix(" FOUND") }
                    .flatMap { $0.split(separator: ":").last }
                    .map { $0.replacingOccurrences(of: " FOUND", with: "").trimmingCharacters(in: .whitespaces) }
                return RéponseService(service: .clamAV, verdict: .reconnu(moteurs: nil, sur: nil, nom: nom), codeHTTP: nil, ms: ms(), brut: brut,
                                      détails: nom.map { [DétailService(genre: .détection, clé: "ClamAV", valeur: $0)] } ?? [])
            default:
                return RéponseService(service: .clamAV, verdict: .erreur("clamscan, code \(r.code)"), codeHTTP: nil, ms: ms(), brut: brut)
            }
        } catch {
            return RéponseService(service: .clamAV, verdict: .erreur(String(describing: error)), codeHTTP: nil, ms: ms(), brut: "")
        }
    }
}

extension ServiceAntivirus {
    /// Les cas restent dans l'énumération : l'historique sur le disque porte leurs réponses passées, et
    /// les retirer rendrait ce fichier illisible.
    static let proposés: [ServiceAntivirus] = [.virusTotal, .malwareBazaar]
}
