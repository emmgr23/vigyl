//  AvisDeNettoyage.swift
//  Vigyl
//
//  DANS LE DOUTE, L'AVIS EST « REGARDE AVANT ». Un avis trop prudent coûte un clic ; un avis trop sûr
//  coûte un fichier. Et tout passe par la corbeille (D107), quel que soit l'avis.

import Darwin
import Foundation

nonisolated enum AvisDeNettoyage: Int, Sendable, Hashable, CaseIterable, Identifiable {
    case effaçable
    /// Se refait tout seul, au prix d'un délai ou d'un téléchargement.
    case seRefait
    case àRegarder
    /// Un programme s'en sert en ce moment.
    case pasMaintenant

    var id: Int { rawValue }

    var titre: String {
        switch self {
        case .effaçable: String(localized: "Tu peux l'effacer", comment: "Nettoyage, avis de Vigyl")
        case .seRefait: String(localized: "Se refait tout seul", comment: "Nettoyage, avis de Vigyl")
        case .àRegarder: String(localized: "Regarde avant", comment: "Nettoyage, avis de Vigyl")
        case .pasMaintenant: String(localized: "Sert en ce moment", comment: "Nettoyage, avis de Vigyl")
        }
    }
    var symbole: String {
        switch self {
        case .effaçable: "checkmark.circle.fill"
        case .seRefait: "arrow.triangle.2.circlepath"
        case .àRegarder: "eye"
        case .pasMaintenant: "bolt.fill"
        }
    }
    var explication: String {
        switch self {
        case .effaçable: String(localized: "Rien ne s'en sert plus et Vigyl n'y a rien trouvé à toi.", comment: "Nettoyage, avis de Vigyl")
        case .seRefait: String(localized: "Tu ne perds rien : un délai ou un téléchargement au prochain usage.", comment: "Nettoyage, avis de Vigyl")
        case .àRegarder: String(localized: "Il peut y avoir quelque chose à toi, ou Vigyl ne sait pas.", comment: "Nettoyage, avis de Vigyl")
        case .pasMaintenant: String(localized: "Un programme a un fichier ouvert dedans.", comment: "Nettoyage, avis de Vigyl")
        }
    }
}

// MARK: - Ce que contient un dossier

/// Les fichiers qu'une personne crée, reconnus à leur extension. Les images et les textes n'y sont pas :
/// toutes les apps en embarquent, et chaque dossier aurait l'air précieux.
nonisolated enum ContenuPersonnel {
    static let documents: Set<String> = [
        "pdf", "doc", "docx", "pages", "key", "numbers", "xls", "xlsx", "ppt", "pptx", "rtf", "odt", "csv",
        "psd", "ai", "sketch", "fig", "afdesign", "afphoto", "afpub", "blend", "stl", "3mf", "step", "f3d", "gcode", "dwg",
        "mov", "mp4", "m4v", "mkv", "wav", "aif", "aiff", "flac", "m4a", "mp3", "mid", "logicx", "band", "als", "aup3",
        "zip", "7z", "rar", "dmg", "heic", "dng", "cr2", "nef", "sav", "save",
    ]
    static let bases: Set<String> = ["sqlite", "sqlite3", "db", "store", "realm", "ldb", "mdb"]
    /// Les poids d'un modèle d'IA.
    static let modèles: Set<String> = ["gguf", "safetensors", "onnx", "mil", "pt", "pth", "ckpt", "mlmodel"]
    static let clés: Set<String> = ["pem", "p12", "pfx", "jks", "keystore", "ppk", "kdbx"]
    /// Un fichier de ces dossiers est livré avec un programme, ou refait par lui.
    static let écartés = ["cache", "/node_modules/", "/site-packages/", ".app/", "/extensions/", "/resources/", "/logs/", "/crashpad/"]

    static func estUneCléSansSecret(_ chemin: String) -> Bool {
        let k = chemin.lowercased(), nom = (k as NSString).lastPathComponent
        return nom == "cacert.pem" || nom.hasSuffix("ca-bundle.pem") || nom.hasSuffix("-pub.pem") || nom == "public.pem"
            || k.hasSuffix("/anythingllm-desktop/storage/comkey/ipc-priv.pem")
    }

    static func estÀUnePersonne(_ chemin: String) -> Bool {
        let k = chemin.lowercased()
        return !écartés.contains { k.contains($0) }
    }
}

// MARK: - Qui s'en sert en ce moment

/// Les fichiers ouverts par les programmes du compte, lus une fois. macOS ne montre que ceux du même
/// utilisateur, et un fichier projeté en mémoire puis refermé n'y est pas : « personne ne s'en sert »
/// ne se déduit donc jamais de cette liste, seulement « quelqu'un s'en sert ».
nonisolated struct FichiersOuverts: Sendable {
    private var parDossier: [String: String] = [:]
    private(set) var nombre = 0

    static func lis(sous racine: String) -> FichiersOuverts {
        var résultat = FichiersOuverts()
        var pids = [pid_t](repeating: 0, count: 4_096)
        let n = proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.stride))
        guard n > 0 else { return résultat }
        let moi = getpid()
        let taille = MemoryLayout<proc_fdinfo>.stride
        for pid in pids.prefix(Int(n)) where pid > 0 && pid != moi {
            let octets = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, nil, 0)
            guard octets > 0 else { continue }
            var fds = [proc_fdinfo](repeating: proc_fdinfo(), count: Int(octets) / taille + 16)
            let lus = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, &fds, Int32(fds.count * taille))
            guard lus > 0 else { continue }
            var programme: (nom: String, app: Bool)?
            for fd in fds.prefix(Int(lus) / taille) where fd.proc_fdtype == UInt32(PROX_FDTYPE_VNODE) {
                var v = vnode_fdinfowithpath()
                guard proc_pidfdinfo(pid, fd.proc_fd, PROC_PIDFDVNODEPATHINFO, &v, Int32(MemoryLayout<vnode_fdinfowithpath>.size)) > 0 else { continue }
                let chemin = withUnsafeBytes(of: &v.pvip.vip_path) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
                guard chemin.hasPrefix(racine + "/") else { continue }
                if programme == nil {
                    var nom = [UInt8](repeating: 0, count: 4 * Int(MAXPATHLEN))
                    let l = proc_pidpath(pid, &nom, UInt32(nom.count))
                    programme = l > 0 ? nomLisible(String(decoding: nom.prefix(Int(l)), as: UTF8.self)) : ("?", false)
                }
                guard let programme else { continue }
                résultat.nombre += 1
                var ici = Substring(chemin)
                while ici.count > racine.count {
                    let clé = String(ici)
                    if let déjà = résultat.parDossier[clé] {
                        if !programme.app || résultat.apps.contains(déjà) { break }
                    }
                    résultat.parDossier[clé] = programme.nom
                    guard let barre = ici.lastIndex(of: "/") else { break }
                    ici = ici[..<barre]
                }
                if programme.app { résultat.apps.insert(programme.nom) }
            }
        }
        return résultat
    }
    private var apps: Set<String> = []

    /// « /Applications/Xcode.app/Contents/… » se dit Xcode ; les programmes d'un iPhone simulé se disent
    /// d'un mot ; un outil seul garde son nom.
    private static func nomLisible(_ chemin: String) -> (String, Bool) {
        if chemin.contains("/CoreSimulator/") { return (String(localized: "Un appareil simulé", comment: "Nettoyage, le programme qui a un fichier ouvert"), true) }
        if chemin.contains("Virtualization.framework") { return (String(localized: "Une machine virtuelle", comment: "Nettoyage, le programme qui a un fichier ouvert"), false) }
        if let r = chemin.range(of: ".app/") { return (((String(chemin[..<r.lowerBound])) as NSString).lastPathComponent, true) }
        return ((chemin as NSString).lastPathComponent, false)
    }

    /// Le programme qui a un fichier ouvert dans ce dossier, ou ce fichier même.
    func utilisateur(de chemin: String) -> String? { parDossier[chemin] }
}
