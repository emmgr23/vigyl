//  Processus.swift
//  Vigyl

import Foundation

nonisolated struct ProcessusVu: Sendable, Identifiable, Equatable {
    /// CALCULÉS UNE FOIS, À LA LECTURE, ET PLUS À CHAQUE ACCÈS.
    let id: String   // un PID se réemploie, la date le distingue
    let pid: pid_t
    let ppid: pid_t
    let uid: uid_t
    let naissance: Date
    /// Les arguments, dont le premier est le chemin de l'exécutable. nil quand ils ne sont pas lisibles.
    let arguments: [String]?
    let commande: String
    let chemin: String
    let nom: String

    /// Lu une fois par lancement : le catalogue ne change pas pendant que Vigyl tourne.
    static let motNonLisible = String(localized: "(non lisible)", comment: "Texte de Vigyl")

    init(pid: pid_t, ppid: pid_t, uid: uid_t, naissance: Date, arguments: [String]?, commande: String = "") {
        self.id = "\(pid)-\(Int(naissance.timeIntervalSince1970))"
        self.pid = pid
        self.ppid = ppid
        self.uid = uid
        self.naissance = naissance
        self.arguments = arguments
        self.commande = commande
        self.chemin = arguments?.first ?? Self.motNonLisible
        if let premier = arguments?.first { self.nom = (premier as NSString).lastPathComponent }
        else { self.nom = commande.isEmpty ? Self.motNonLisible : commande }
    }

    var ligne: String { arguments?.joined(separator: " ") ?? Self.motNonLisible }
}

nonisolated enum OrigineProcessus: String, CaseIterable, Identifiable, Sendable {
    case système, application, dossierPersonnel, droitsÉlevés, ailleurs, nonLisible

    var id: String { rawValue }

    var titre: String {
        switch self {
        case .système: String(localized: "macOS", comment: "Texte affiché")
        case .application: String(localized: "Tes applications", comment: "Texte affiché")
        case .dossierPersonnel: String(localized: "Ton dossier", comment: "Texte affiché")
        case .droitsÉlevés: String(localized: "Droits élevés", comment: "Texte affiché")
        case .ailleurs: String(localized: "Ailleurs", comment: "Texte affiché")
        case .nonLisible: String(localized: "Non lisible", comment: "Texte affiché")
        }
    }

    /// Ce qui s'écrit sous le nom, dans la liste. Une phrase, jamais un mot à décoder.
    var phraseCourte: String {
        switch self {
        case .système: String(localized: "Fait partie de macOS", comment: "Texte de Vigyl")
        case .application: String(localized: "Vient d'une de tes applications", comment: "Texte de Vigyl")
        case .dossierPersonnel: String(localized: "Lancé depuis ton dossier personnel", comment: "Texte de Vigyl")
        case .droitsÉlevés: String(localized: "Programme d'un tiers installé avec les droits du système", comment: "Texte de Vigyl")
        case .ailleurs: String(localized: "Ni macOS, ni une de tes applications, ni ton dossier", comment: "Texte de Vigyl")
        case .nonLisible: String(localized: "Chemin non lisible, ce programme tourne sous un autre compte", comment: "Texte de Vigyl")
        }
    }

    /// Ce qui s'écrit dans le bandeau et dans l'assistant, quand il y a la place d'expliquer.
    var explication: String {
        switch self {
        case .système: String(localized: "Installé et mis à jour par Apple avec le système. C'est la majorité de ce qui tourne sur un Mac, en permanence, et c'est normal.", comment: "Texte affiché")
        case .application: String(localized: "Le programme est dans une application de ton dossier Applications. Si tu reconnais l'application, tu reconnais le programme.", comment: "Texte affiché")
        case .dossierPersonnel: String(localized: "Le programme vit dans ton dossier personnel. C'est le cas de beaucoup d'outils de développement, et de tout ce que tu installes sans passer par Applications.", comment: "Texte affiché")
        case .droitsÉlevés: String(localized: "Ce programme n'est pas d'Apple, et il a été posé dans un emplacement qui tourne avec les droits du système, souvent root. C'est le cas des assistants de VPN, de Docker, des outils de clavier, des extensions réseau. Ce n'est pas un verdict : c'est la famille la plus courte et la plus lourde de conséquences, donc celle qui mérite ton regard.", comment: "Texte affiché")
        case .ailleurs: String(localized: "Le chemin ne tombe dans aucune des familles connues. Ce n'est pas un verdict, c'est là qu'il y a quelque chose à regarder.", comment: "Texte affiché")
        case .nonLisible: String(localized: "Vigyl ne peut pas lire le chemin : ce programme tourne sous un autre compte, souvent root. Ce n'est pas une anomalie, c'est la limite de ce que macOS accorde à une app sans privilège.", comment: "Texte affiché")
        }
    }

    var symbole: String {
        switch self {
        case .système: "apple.logo"
        case .application: "app.badge"
        case .dossierPersonnel: "house"
        case .droitsÉlevés: "key.fill"
        case .ailleurs: "questionmark.folder"
        case .nonLisible: "eye.slash"
        }
    }

    /// Les familles qui méritent qu'on s'arrête. La couleur ne porte jamais seule cette
    /// information : le nom de la famille est écrit à côté.
    var àRegarder: Bool { self == .ailleurs || self == .droitsÉlevés }

    /// **357 sur 370 étaient du système Apple. Treize seulement étaient des tiers**, et ces treize
    /// sont exactement les plus intéressants : des assistants à hauts droits. D'où la famille
    /// `droitsÉlevés`, qui sort de « Ailleurs » ce qu'il avait de plus utile.
    ///
    /// `/private/var/run/` N'EST PAS classé système en entier, seulement le sous dossier des
    /// cryptex d'Apple. Ce qui s'y trouverait sans être un cryptex resterait « Ailleurs », et ce
    /// serait une bonne chose : ranger tout un dossier d'exécution par confort ouvrirait un angle
    /// mort exactement là où on cherche.
    static let préfixesSystème = [
        "/System/", "/usr/", "/bin/", "/sbin/", "/Library/Apple/",
        "/private/var/run/com.apple.security.cryptexd/",
        "/var/run/com.apple.security.cryptexd/",           // 4 : le même dossier sans /private
        "/private/var/db/", "/var/db/",                    // 4 : bases du système
        "/Library/Developer/",                             // 18 : cadriciels privés d'Xcode, écriture root
    ]

    /// Les emplacements où un programme tiers tourne avec les droits du système. Ils sont tous
    /// inscriptibles par root seulement, donc y être est déjà un fait : quelqu'un a saisi un mot
    /// de passe pour poser ce programme là. C'est la même famille que celle de Shield.
    static let préfixesDroitsÉlevés = [
        "/Library/PrivilegedHelperTools/",
        "/Library/SystemExtensions/",
    ]

    /// Lu une fois : `NSHomeDirectory()` était rappelé pour chaque processus, à chaque redessin.
    static let cheminDossierPersonnel = NSHomeDirectory() + "/"

    static func de(_ chemin: String) -> OrigineProcessus {
        guard chemin.hasPrefix("/") else { return .nonLisible }
        // Les droits élevés se testent AVANT le système : `/Library/Apple/` est d'Apple, mais
        // `/Library/PrivilegedHelperTools/` ne l'est pas, et l'ordre décide.
        if préfixesDroitsÉlevés.contains(where: { chemin.hasPrefix($0) }) { return .droitsÉlevés }
        if préfixesSystème.contains(where: { chemin.hasPrefix($0) }) { return .système }
        if chemin.hasPrefix("/Applications/") { return .application }
        if chemin.hasPrefix(Self.cheminDossierPersonnel) { return .dossierPersonnel }
        return .ailleurs
    }
}

nonisolated enum Processus {
    /// Tous les processus, par sysctl KERN_PROC_ALL. Lecture seule, sans privilège.
    /// `avecArguments` coûte un appel sysctl de plus par processus : vrai pour le dossier d'incident,
    /// faux quand seule la structure de l'arbre est utile.
    static func tous(avecArguments: Bool = true, connus: [String: [String]?] = [:]) -> [ProcessusVu] {
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_ALL, 0]
        var taille = 0
        guard sysctl(&mib, 4, nil, &taille, nil, 0) == 0, taille > 0 else { return [] }
        let nombre = taille / MemoryLayout<kinfo_proc>.stride
        var tampon = [kinfo_proc](repeating: kinfo_proc(), count: nombre)
        guard sysctl(&mib, 4, &tampon, &taille, nil, 0) == 0 else { return [] }
        let réel = taille / MemoryLayout<kinfo_proc>.stride
        return tampon.prefix(réel).map { p in
            let t = p.kp_proc.p_un.__p_starttime
            let pid = p.kp_proc.p_pid
            let naissance = Date(timeIntervalSince1970: Double(t.tv_sec) + Double(t.tv_usec) / 1_000_000)
            let clé = "\(pid)-\(Int(naissance.timeIntervalSince1970))"   // la forme de `ProcessusVu.id`
            let args: [String]?
            if !avecArguments { args = nil }
            else if let déjà = connus[clé] { args = déjà }
            else { args = arguments(de: pid) }
            // p_comm : 17 octets, zéro final compris (MAXCOMLEN 16 + 1).
            let commande = withUnsafeBytes(of: p.kp_proc.p_comm) { octets in
                String(decoding: octets.prefix { $0 != 0 }, as: UTF8.self)
            }
            return ProcessusVu(pid: pid,
                               ppid: p.kp_eproc.e_ppid,
                               uid: p.kp_eproc.e_ucred.cr_uid,
                               naissance: naissance,
                               arguments: args,
                               commande: commande)
        }
    }

    /// Les arguments d'un processus par sysctl KERN_PROCARGS2 (M1, mesuré).
    static func arguments(de pid: pid_t) -> [String]? {
        var mib: [Int32] = [CTL_KERN, KERN_PROCARGS2, pid]
        var taille = 0
        guard sysctl(&mib, 3, nil, &taille, nil, 0) == 0, taille > 4 else { return nil }
        var tampon = [UInt8](repeating: 0, count: taille)
        guard sysctl(&mib, 3, &tampon, &taille, nil, 0) == 0 else { return nil }
        // Format : argc sur 4 octets, le chemin de l'exécutable, des zéros de remplissage, puis argc chaînes.
        var argc: Int32 = 0
        memcpy(&argc, tampon, 4)
        var i = 4
        while i < taille, tampon[i] != 0 { i += 1 }
        while i < taille, tampon[i] == 0 { i += 1 }
        var résultat: [String] = []
        var courant: [UInt8] = []
        while i < taille, résultat.count < Int(argc) {
            if tampon[i] == 0 { résultat.append(String(decoding: courant, as: UTF8.self)); courant = [] }
            else { courant.append(tampon[i]) }
            i += 1
        }
        return résultat.isEmpty ? nil : résultat
    }

    /// Le paquet qui contient cet exécutable, tiré du chemin et de rien d'autre. Le PREMIER `.app` ou
    /// `.framework` du chemin est le paquet englobant : dans
    /// `/Applications/Brave Browser.app/Contents/.../Brave Browser Helper (Renderer).app/Contents/MacOS/...`
    /// c'est bien « Brave Browser », pas le helper. C'est un FAIT lu dans le chemin, pas une déduction
    /// de parenté : les services XPC d'un Xcode sont lancés par launchd, jamais par Xcode, donc regrouper
    /// par la lignée les éparpillerait alors que le chemin les rassemble.
    static func paquet(de chemin: String) -> String? {
        for extension_ in [".app/", ".framework/"] {
            guard let borne = chemin.range(of: extension_) else { continue }
            let racine = String(chemin[chemin.startIndex..<borne.lowerBound])
            let nom = (racine as NSString).lastPathComponent
            return extension_ == ".app/" ? nom : nom + ".framework"
        }
        return nil
    }

    static func groupe(de processus: ProcessusVu) -> String {
        let chemin = processus.chemin
        guard chemin.hasPrefix("/") else { return String(localized: "Chemin non lisible", comment: "Groupe d'un processus dont le chemin est illisible") }
        if let r = chemin.range(of: "/Profiles/Runtimes/"), let fin = chemin.range(of: ".simruntime", range: r.upperBound..<chemin.endIndex) {
            return String(localized: "Simulateur \(String(chemin[r.upperBound..<fin.lowerBound]))", comment: "Groupe de processus ; le système d'un simulateur, « iOS 27.2 »")
        }
        if let p = paquet(de: chemin) { return p }
        return (chemin as NSString).deletingLastPathComponent
            .replacingOccurrences(of: NSHomeDirectory(), with: "~")
    }

    /// La chaîne des parents d'un processus, du plus proche au plus lointain. Bornée à 12 : au delà,
    /// c'est une boucle, et une boucle de parents n'existe pas dans un système sain.
    static func lignée(de pid: pid_t, dans table: [pid_t: ProcessusVu]) -> [ProcessusVu] {
        var résultat: [ProcessusVu] = []
        var courant = table[pid]?.ppid ?? 0
        var garde = 0
        while courant > 0, garde < 12, let p = table[courant] {
            résultat.append(p)
            courant = p.ppid
            garde += 1
        }
        return résultat
    }
}
