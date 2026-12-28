//  main.swift
//  Veille, l'extension Endpoint Security de Vigyl
//
//  RÈGLE TENUE, ÉCRITE DANS LA DEMANDE À APPLE : événements NOTIFY seulement. Aucun AUTH, aucune
//  opération refusée. Veille constate, elle n'empêche rien.
//
//  Ce qu'elle écrit : un relevé texte, SEULEMENT QUAND IL CHANGE et toutes les 30 s au plus pour de simples comptes, dans
//  /Library/Application Support/Vigyl/Veille/banc.txt, que le banc M23 de l'app relit. Jamais le
//  contenu d'un fichier : un chemin, le programme qui l'a ouvert, et des comptes.

import Foundation
import EndpointSecurity
import OSLog

let journal = Logger(subsystem: "com.emm.Vigyl", category: "Veille")

let dossier = "/Library/Application Support/Vigyl/Veille"
let fichier = dossier + "/banc.txt"

// MARK: - Le relevé

/// Tout ce que le banc a vu, protégé par un verrou : les deux clients Endpoint Security
/// rappellent chacun sur sa propre file.
final class Relevé: @unchecked Sendable {
    private let verrou = NSLock()
    private var comptes: [String: Int] = [:]
    private var lignes: [String] = []
    private var vus: Set<String> = []
    private var états: [String] = []
    let départ = Date()

    /// 60 lignes remarquables au plus : le relevé reste lisible et la mémoire bornée.
    static let lignesMax = 60
    /// 20 états et 5 000 couples déjà vus. Mesuré le 27 décembre 2026 : sans borne, les états répétés avaient fait un relevé de 1,9 Mo
    /// réécrit toutes les 5 s (8,6 Go en 16 h, signalé par macOS), et chaque compilation ajoute des chemins qu'on ne reverra jamais.
    static let étatsMax = 20, vusMax = 5_000
    /// Vrai quand un état ou une ligne attend d'être écrit ; les comptes seuls attendent la passe des 30 s.
    private var àÉcrire = true
    func prendsÀÉcrire() -> Bool { verrou.lock(); defer { àÉcrire = false; verrou.unlock() }; return àÉcrire }

    func compte(_ type: String) {
        verrou.lock(); comptes[type, default: 0] += 1; verrou.unlock()
    }

    func note(_ ligne: String) {
        let horodatée = "\(Relevé.heure.string(from: Date()))  \(ligne)"
        verrou.lock()
        lignes.append(horodatée)
        àÉcrire = true
        if lignes.count > Self.lignesMax { lignes.removeFirst(lignes.count - Self.lignesMax) }
        verrou.unlock()
        journal.log("\(horodatée, privacy: .public)")
    }

    /// Vrai la première fois qu'on voit cette clé : un couple programme et fichier n'est noté
    /// qu'une fois, les suivants ne font que compter.
    func premièreFois(_ clé: String) -> Bool {
        verrou.lock(); defer { verrou.unlock() }
        if vus.count >= Self.vusMax { vus.removeAll() }
        return vus.insert(clé).inserted
    }

    /// Le même état répété (un client refusé, retenté toutes les 10 s) ne prend qu'une ligne,
    /// avec l'heure de la dernière tentative et leur nombre : le relevé du 19 décembre à 10:08
    /// répétait 18 fois la même ligne.
    private var dernierÉtat = ""
    private var répétitions = 1

    func état(_ texte: String) {
        let heure = Relevé.heure.string(from: Date())
        verrou.lock()
        if texte == dernierÉtat, !états.isEmpty {
            répétitions += 1
            états[états.count - 1] = "\(heure)  \(texte) (\(répétitions) tentatives)"
        } else {
            dernierÉtat = texte
            répétitions = 1
            états.append("\(heure)  \(texte)")
            if états.count > Self.étatsMax { états.removeFirst(états.count - Self.étatsMax) }
            àÉcrire = true
        }
        verrou.unlock()
        journal.log("\(texte, privacy: .public)")
    }

    func texte() -> String {
        verrou.lock(); defer { verrou.unlock() }
        var t = "Veille, banc M23\n"
        t += "Démarrée : \(Relevé.heure.string(from: départ)), pid \(getpid()), uid \(getuid())\n"
        t += "Relevé écrit : \(Relevé.heure.string(from: Date()))\n\n"
        t += "## États\n" + états.map { "    \($0)" }.joined(separator: "\n") + "\n\n"
        t += "## Événements comptés\n"
        for (type, n) in comptes.sorted(by: { $0.key < $1.key }) { t += "    \(type) : \(n)\n" }
        if comptes.isEmpty { t += "    aucun\n" }
        t += "\n## Lignes remarquables (les \(Self.lignesMax) dernières)\n"
        t += lignes.map { "    \($0)" }.joined(separator: "\n")
        if lignes.isEmpty { t += "    aucune" }
        return t + "\n"
    }

    static let heure: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        f.locale = Locale(identifier: "en_US_POSIX")
        return f
    }()
}

let relevé = Relevé()

// MARK: - Lecture des messages

func texte(_ t: es_string_token_t) -> String {
    guard t.length > 0, let d = t.data else { return "" }
    return String(decoding: UnsafeRawBufferPointer(start: d, count: t.length), as: UTF8.self)
}

/// Le programme qui a provoqué l'événement : son chemin, et son équipe s'il en a une.
func auteur(_ m: UnsafePointer<es_message_t>) -> String {
    let p = m.pointee.process.pointee
    let chemin = texte(p.executable.pointee.path)
    let équipe = texte(p.team_id)
    if p.is_platform_binary { return "\(chemin) (Apple)" }
    return équipe.isEmpty ? "\(chemin) (sans équipe)" : "\(chemin) (équipe \(équipe))"
}

func pidDe(_ m: UnsafePointer<es_message_t>) -> pid_t {
    audit_token_to_pid(m.pointee.process.pointee.audit_token)
}

func nomDu(_ type: es_event_type_t) -> String {
    switch type {
    case ES_EVENT_TYPE_NOTIFY_EXEC: "EXEC"
    case ES_EVENT_TYPE_NOTIFY_OPEN: "OPEN"
    case ES_EVENT_TYPE_NOTIFY_OPENSSH_LOGIN: "OPENSSH_LOGIN"
    case ES_EVENT_TYPE_NOTIFY_OPENSSH_LOGOUT: "OPENSSH_LOGOUT"
    case ES_EVENT_TYPE_NOTIFY_SCREENSHARING_ATTACH: "SCREENSHARING_ATTACH"
    case ES_EVENT_TYPE_NOTIFY_SCREENSHARING_DETACH: "SCREENSHARING_DETACH"
    case ES_EVENT_TYPE_NOTIFY_LOGIN_LOGIN: "LOGIN_LOGIN"
    case ES_EVENT_TYPE_NOTIFY_OD_CREATE_USER: "OD_CREATE_USER"
    case ES_EVENT_TYPE_NOTIFY_OD_GROUP_ADD: "OD_GROUP_ADD"
    case ES_EVENT_TYPE_NOTIFY_OD_MODIFY_PASSWORD: "OD_MODIFY_PASSWORD"
    case ES_EVENT_TYPE_NOTIFY_BTM_LAUNCH_ITEM_ADD: "BTM_LAUNCH_ITEM_ADD"
    case ES_EVENT_TYPE_NOTIFY_XP_MALWARE_DETECTED: "XP_MALWARE_DETECTED"
    default: "type \(type.rawValue)"
    }
}

// MARK: - Le client général : lancements, accès, comptes, démarrage, XProtect

let événementsGénéraux: [es_event_type_t] = [
    ES_EVENT_TYPE_NOTIFY_EXEC,
    ES_EVENT_TYPE_NOTIFY_OPENSSH_LOGIN, ES_EVENT_TYPE_NOTIFY_OPENSSH_LOGOUT,
    ES_EVENT_TYPE_NOTIFY_SCREENSHARING_ATTACH, ES_EVENT_TYPE_NOTIFY_SCREENSHARING_DETACH,
    ES_EVENT_TYPE_NOTIFY_LOGIN_LOGIN,
    ES_EVENT_TYPE_NOTIFY_OD_CREATE_USER, ES_EVENT_TYPE_NOTIFY_OD_GROUP_ADD, ES_EVENT_TYPE_NOTIFY_OD_MODIFY_PASSWORD,
    ES_EVENT_TYPE_NOTIFY_BTM_LAUNCH_ITEM_ADD,
    ES_EVENT_TYPE_NOTIFY_XP_MALWARE_DETECTED,
]

func reçoitGénéral(_ m: UnsafePointer<es_message_t>) {
    let type = m.pointee.event_type
    relevé.compte(nomDu(type))
    switch type {
    case ES_EVENT_TYPE_NOTIFY_EXEC:
        // Un lancement : noté la première fois pour chaque programme qui n'est pas d'Apple.
        let cible = m.pointee.event.exec.target.pointee
        guard !cible.is_platform_binary else { return }
        let chemin = texte(cible.executable.pointee.path)
        if relevé.premièreFois("exec " + chemin) {
            let équipe = texte(cible.team_id)
            relevé.note("1er lancement : \(chemin) (\(équipe.isEmpty ? "sans équipe" : "équipe " + équipe)), lancé par \(auteur(m))")
        }
    case ES_EVENT_TYPE_NOTIFY_OPENSSH_LOGIN:
        let e = m.pointee.event.openssh_login.pointee
        relevé.note("CONNEXION SSH \(e.success ? "réussie" : "RATÉE") : utilisateur « \(texte(e.username)) » depuis \(texte(e.source_address))")
    case ES_EVENT_TYPE_NOTIFY_SCREENSHARING_ATTACH:
        let e = m.pointee.event.screensharing_attach.pointee
        relevé.note("PARTAGE D'ÉCRAN \(e.success ? "ouvert" : "REFUSÉ") depuis \(texte(e.source_address))")
    case ES_EVENT_TYPE_NOTIFY_LOGIN_LOGIN:
        let e = m.pointee.event.login_login.pointee
        relevé.note("OUVERTURE DE SESSION \(e.success ? "réussie" : "RATÉE") : « \(texte(e.username)) »")
    case ES_EVENT_TYPE_NOTIFY_BTM_LAUNCH_ITEM_ADD:
        let e = m.pointee.event.btm_launch_item_add.pointee
        relevé.note("DÉMARRAGE, élément ajouté : \(texte(e.item.pointee.item_url)), par \(auteur(m))")
    case ES_EVENT_TYPE_NOTIFY_XP_MALWARE_DETECTED:
        let e = m.pointee.event.xp_malware_detected.pointee
        relevé.note("XPROTECT a détecté \(texte(e.malware_identifier)) dans \(texte(e.detected_path))")
    case ES_EVENT_TYPE_NOTIFY_OPENSSH_LOGOUT, ES_EVENT_TYPE_NOTIFY_SCREENSHARING_DETACH,
         ES_EVENT_TYPE_NOTIFY_OD_CREATE_USER, ES_EVENT_TYPE_NOTIFY_OD_GROUP_ADD, ES_EVENT_TYPE_NOTIFY_OD_MODIFY_PASSWORD:
        relevé.note("\(nomDu(type)), par \(auteur(m))")
    default:
        break
    }
}

// MARK: - Le client des fichiers sensibles

/// Les dossiers que lisent les voleurs de portefeuilles et de mots de passe, relatifs au
/// dossier de chaque compte de /Users. Ce client ne reçoit QUE les ouvertures sous ces
/// préfixes (muting inversé sur le chemin cible) : sans ça, ES_EVENT_TYPE_NOTIFY_OPEN arrive
/// des milliers de fois par seconde.
let dossiersSensibles: [(String, String)] = [
    ("trousseaux", "Library/Keychains/"),
    ("extensions de Brave", "Library/Application Support/BraveSoftware/Brave-Browser/Default/Local Extension Settings/"),
    ("extensions de Chrome", "Library/Application Support/Google/Chrome/Default/Local Extension Settings/"),
    ("profils de Firefox", "Library/Application Support/Firefox/Profiles/"),
    ("Ledger Live", "Library/Application Support/Ledger Live/"),
    ("Ledger Wallet", "Library/Application Support/Ledger Wallet/"),
    ("Exodus", "Library/Application Support/Exodus/"),
    ("Electrum", ".electrum/"),
    ("clés SSH", ".ssh/"),
]

/// Les préfixes absolus, un par compte et par dossier sensible.
func préfixesSensibles() -> [(String, String)] {
    let comptes = (try? FileManager.default.contentsOfDirectory(atPath: "/Users")) ?? []
    var r: [(String, String)] = []
    for c in comptes where !c.hasPrefix(".") && c != "Shared" && c != "Guest" {
        for (nom, relatif) in dossiersSensibles { r.append((nom, "/Users/\(c)/\(relatif)")) }
    }
    return r
}

func reçoitFichier(_ m: UnsafePointer<es_message_t>, préfixes: [(String, String)]) {
    guard m.pointee.event_type == ES_EVENT_TYPE_NOTIFY_OPEN else { return }
    relevé.compte("OPEN (fichiers sensibles)")
    let chemin = texte(m.pointee.event.open.file.pointee.path)
    let dossier = préfixes.first { chemin.hasPrefix($0.1) }?.0 ?? "?"
    let programme = texte(m.pointee.process.pointee.executable.pointee.path)
    // Noté une fois par couple programme et dossier sensible ; les suivants ne font que compter.
    if relevé.premièreFois("open " + programme + " " + dossier) {
        relevé.note("1re ouverture dans \(dossier) : \(chemin), par \(auteur(m))")
    }
}

// MARK: - Les clients

var clientGénéral: OpaquePointer?
var clientFichiers: OpaquePointer?

func motDu(_ r: es_new_client_result_t) -> String {
    switch r {
    case ES_NEW_CLIENT_RESULT_SUCCESS: "réussi"
    case ES_NEW_CLIENT_RESULT_ERR_NOT_ENTITLED: "refusé : l'autorisation Endpoint Security manque dans la signature"
    case ES_NEW_CLIENT_RESULT_ERR_NOT_PERMITTED: "refusé : l'Accès complet au disque n'est pas donné à l'extension"
    case ES_NEW_CLIENT_RESULT_ERR_NOT_PRIVILEGED: "refusé : l'extension ne tourne pas en root"
    case ES_NEW_CLIENT_RESULT_ERR_TOO_MANY_CLIENTS: "refusé : trop de clients Endpoint Security sur ce Mac"
    case ES_NEW_CLIENT_RESULT_ERR_INVALID_ARGUMENT: "refusé : argument invalide"
    case ES_NEW_CLIENT_RESULT_ERR_INTERNAL: "refusé : erreur interne"
    default: "résultat \(r.rawValue)"
    }
}

/// Crée les deux clients. Faux si l'un est refusé : on réessaie plus tard, pour qu'un Accès
/// complet au disque donné après coup prenne sans redémarrer le Mac.
func démarreLesClients() -> Bool {
    if clientGénéral == nil {
        let r = es_new_client(&clientGénéral) { _, m in
            guard pidDe(m) != getpid() else { return }
            reçoitGénéral(m)
        }
        relevé.état("client général : \(motDu(r))")
        guard r == ES_NEW_CLIENT_RESULT_SUCCESS, let c = clientGénéral else { clientGénéral = nil; return false }
        var e = événementsGénéraux
        let s = es_subscribe(c, &e, UInt32(e.count))
        relevé.état("abonnement à \(e.count) types : \(s == ES_RETURN_SUCCESS ? "réussi" : "REFUSÉ")")
    }
    if clientFichiers == nil {
        let préfixes = préfixesSensibles()
        let r = es_new_client(&clientFichiers) { _, m in
            guard pidDe(m) != getpid() else { return }
            reçoitFichier(m, préfixes: préfixes)
        }
        relevé.état("client des fichiers sensibles : \(motDu(r))")
        guard r == ES_NEW_CLIENT_RESULT_SUCCESS, let c = clientFichiers else { clientFichiers = nil; return false }
        let inversé = es_invert_muting(c, ES_MUTE_INVERSION_TYPE_TARGET_PATH)
        var posés = 0
        for (_, p) in préfixes where es_mute_path(c, p, ES_MUTE_PATH_TYPE_TARGET_PREFIX) == ES_RETURN_SUCCESS { posés += 1 }
        var e: [es_event_type_t] = [ES_EVENT_TYPE_NOTIFY_OPEN]
        let s = es_subscribe(c, &e, 1)
        relevé.état("tri inversé \(inversé == ES_RETURN_SUCCESS ? "posé" : "REFUSÉ"), \(posés) préfixes sur \(préfixes.count), abonnement OPEN \(s == ES_RETURN_SUCCESS ? "réussi" : "REFUSÉ")")
    }
    return true
}

// MARK: - L'écriture du relevé

func écritLeRelevé() {
    let fm = FileManager.default
    try? fm.createDirectory(atPath: dossier, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o755])
    let ok = fm.createFile(atPath: fichier, contents: Data(relevé.texte().utf8), attributes: [.posixPermissions: 0o644])
    if !ok { journal.error("relevé impossible à écrire dans \(fichier, privacy: .public)") }
}

let file = DispatchQueue(label: "com.emm.Vigyl.Veille.relevé", qos: .utility)

relevé.état("extension démarrée")
var prêts = démarreLesClients()

/// Toutes les 5 s : écrit le relevé s'il a changé, ou une passe sur six pour les comptes ; et retente les clients refusés, toutes les
/// 10 s pendant 10 minutes (le temps de donner l'Accès complet au disque), puis toutes les 5 minutes.
var passe = 0
let minuterie = DispatchSource.makeTimerSource(queue: file)
minuterie.schedule(deadline: .now(), repeating: 5)
minuterie.setEventHandler {
    passe += 1
    // Les clients se créent toujours sur la file principale : `prêts` n'est lu et écrit que là.
    if passe % (passe < 120 ? 2 : 60) == 0 {
        DispatchQueue.main.async { if !prêts { prêts = démarreLesClients() } }
    }
    if relevé.prendsÀÉcrire() || passe % 6 == 0 { écritLeRelevé() }
}
minuterie.resume()

dispatchMain()
