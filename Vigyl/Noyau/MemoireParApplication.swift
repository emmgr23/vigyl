//  MemoireParApplication.swift
//  Vigyl
//
//  POURQUOI REGROUPER. Le même matin, la photo « Mon Mac rame » citait « plugin-container 4,44 Go »,
//  « SpringBoard 502,9 Mo », « HealthMentalHealthWidgetExtension 76 % » : des noms de processus
//  qu'aucun utilisateur ne relie à Firefox ni au Simulateur iOS. Ici chaque processus est rangé
//  sous ce qui l'a mis là :
//  1. le Simulateur iOS, reconnu au chemin de son runtime (« /CoreSimulator/ », mesuré le
//     14 octobre 2026 à 09:29:15 sur com.apple.news.tag) ;
//  2. l'application dont il habite le paquet : le chemin le plus extérieur en « .app »,
//     « /Applications/Firefox.app » pour plugin-container ;
//  3. l'application ouverte dont il descend (parent, grand-parent…) ;
//  4. les pages web de WebKit, qui vivent dans le système mais appartiennent à Safari ou Mail ;
//  5. macOS, pour root et les chemins du système ;
//  6. le reste, un programme d'arrière-plan, sous son nom.

import Darwin
import Foundation
import Security

/// Une application ouverte au premier plan, lue dans NSWorkspace sur l'acteur principal.
nonisolated struct AppOuverte: Sendable {
    let pid: pid_t
    let nom: String
    let identifiant: String?
    let cheminPaquet: String?
    var aDesFenêtres = true
    /// L'équipe qui a signé le paquet, lue par `RegroupementMémoire.équipe`. Nil si non signé,
    /// signé par Apple (pas d'équipe) ou pas encore lu.
    var équipe: String? = nil
    /// `LSApplicationCategoryType` de son Info.plist, lu avec l'équipe.
    var catégorie: String? = nil
}

/// Ce qu'on lit une fois par paquet ouvert, puis qu'on garde : son équipe et sa catégorie.
nonisolated struct InfoPaquet: Sendable {
    let équipe: String?
    let catégorie: String?
}

/// Les quatre familles, et la couleur de chacune est une identité, jamais une alerte.
nonisolated enum FamilleMémoire: String, Sendable, CaseIterable, Identifiable {
    case application, développement, arrièrePlan, macOS
    var id: String { rawValue }
}

nonisolated struct MembreMémoire: Sendable, Identifiable {
    let pid: pid_t
    let nom: String
    let octets: UInt64
    let approximatif: Bool
    var id: pid_t { pid }
}

nonisolated struct GroupeMémoire: Sendable, Identifiable {
    let id: String
    let nom: String
    let famille: FamilleMémoire
    /// Le paquet .app du groupe, pour son icône. Nil pour macOS, le Simulateur et les pages web.
    let cheminPaquet: String?
    /// L'application ouverte qui porte ce groupe, pour pouvoir la quitter.
    let pidApplication: pid_t?
    /// Les simulateurs iOS allumés : ils s'éteignent par `simctl`, pas en quittant une app.
    var simulateurs: Bool { id == "simulateur" }
    var octets: UInt64 = 0
    /// Vrai si au moins un membre a été lu par `ps` (taille résidente et non empreinte).
    var approximatif = false
    var membres: [MembreMémoire] = []
}

/// Ce que macOS dit de toute sa mémoire, à la façon du bas du Moniteur d'activité.
nonisolated struct CompositionMémoire: Sendable, Equatable {
    let total: UInt64
    /// La mémoire des programmes : pages anonymes moins celles que les programmes ont déclarées
    /// jetables (`internal_page_count - purgeable_count`).
    let programmes: UInt64
    /// Réservée au noyau et aux pilotes, qui ne peut pas être déplacée (`wire_count`).
    let système: UInt64
    /// Comprimée par macOS pour faire de la place (`compressor_page_count`).
    let compressée: UInt64
    /// Des copies de fichiers gardées pour aller vite, rendues dès qu'il faut de la place
    /// (`external_page_count + purgeable_count`).
    let cache: UInt64
    /// Le reste du total, donc toujours cohérent avec la barre.
    let libre: UInt64

    init?(vm: vm_statistics64?, taillePage: UInt64, total: UInt64) {
        guard let vm, taillePage > 0, total > 0 else { return nil }
        let p = taillePage
        let programmes = UInt64(vm.internal_page_count &- vm.purgeable_count) * p
        let système = UInt64(vm.wire_count) * p
        let compressée = UInt64(vm.compressor_page_count) * p
        let cache = (UInt64(vm.external_page_count) + UInt64(vm.purgeable_count)) * p
        let pris = programmes + système + compressée + cache
        self.total = total
        self.programmes = programmes
        self.système = système
        self.compressée = compressée
        self.cache = cache
        self.libre = total > pris ? total - pris : 0
    }
}

nonisolated enum RegroupementMémoire {
    /// Les paquets qui sont des outils de développement : leur famille dit « tu peux le fermer
    /// quand tu ne codes pas », ce qui n'est pas vrai d'un navigateur.
    static let outilsDeDéveloppement: Set<String> = [
        "com.apple.dt.Xcode", "com.apple.iphonesimulator", "com.apple.dt.Instruments",
        "com.microsoft.VSCode", "com.todesktop.230313mzl4w4u92", "com.jetbrains.intellij",
    ]

    /// Le chemin le plus extérieur qui finit en « .app » : « /Applications/Firefox.app » pour
    /// « /Applications/Firefox.app/Contents/MacOS/plugin-container.app/Contents/MacOS/plugin-container ».
    static func paquetExtérieur(_ chemin: String) -> String? {
        guard let r = chemin.range(of: ".app/") else { return chemin.hasSuffix(".app") ? chemin : nil }
        return String(chemin[..<r.upperBound].dropLast())
    }

    static func équipe(_ chemin: String) -> String? {
        var code: SecStaticCode?
        guard SecStaticCodeCreateWithPath(URL(fileURLWithPath: chemin) as CFURL, [], &code) == errSecSuccess, let code else { return nil }
        var info: CFDictionary?
        guard SecCodeCopySigningInformation(code, SecCSFlags(rawValue: kSecCSSigningInformation), &info) == errSecSuccess,
              let d = info as? [String: Any] else { return nil }
        return d[kSecCodeInfoTeamIdentifier as String] as? String
    }

    static func info(_ chemin: String) -> InfoPaquet {
        InfoPaquet(équipe: équipe(chemin),
                   catégorie: Bundle(path: chemin)?.infoDictionary?["LSApplicationCategoryType"] as? String)
    }

    /// La catégorie qu'un éditeur donne à un outil de développement dans son Info.plist.
    static let catégorieDéveloppement = "public.app-category.developer-tools"

    static func appNommée(dans nom: String, parmi principales: [AppOuverte]) -> AppOuverte? {
        guard let r = nom.range(of: " for ", options: [.backwards, .caseInsensitive]) else { return nil }
        let cible = nom[r.upperBound...].trimmingCharacters(in: .whitespaces)
        return principales.first { $0.nom.caseInsensitiveCompare(cible) == .orderedSame }
    }

    static func estDuSystème(_ chemin: String) -> Bool {
        ["/System/", "/usr/", "/sbin/", "/bin/", "/Library/Apple/", "/private/", "/Library/Developer/CommandLineTools/"]
            .contains { chemin.hasPrefix($0) }
    }

    static func regroupe(_ processus: [ProcessusVu],
                         direct: [pid_t: ConsoProcessus],
                         ps: [pid_t: ConsoProcessus],
                         ouvertes: [AppOuverte]) -> [GroupeMémoire] {
        var parChemin: [String: AppOuverte] = [:]
        var parPid: [pid_t: AppOuverte] = [:]
        let principales = ouvertes.filter(\.aDesFenêtres)
        func porteuse(_ a: AppOuverte) -> AppOuverte? {
            guard !a.aDesFenêtres else { return nil }
            if let id = a.identifiant, let p = principales.first(where: { p in p.identifiant.map { id.hasPrefix($0 + ".") } ?? false }) {
                return p
            }
            if let équipe = a.équipe, !équipe.isEmpty {
                let mêmeÉquipe = principales.filter { $0.équipe == équipe }
                if mêmeÉquipe.count == 1 { return mêmeÉquipe[0] }
                if let p = mêmeÉquipe.first(where: { a.nom.localizedCaseInsensitiveContains($0.nom) }) { return p }
            }
            return appNommée(dans: a.nom, parmi: principales)
        }
        for a in ouvertes {
            let cible = porteuse(a) ?? a
            if let c = a.cheminPaquet { parChemin[c] = cible }
            parPid[a.pid] = cible
        }
        let parent = Dictionary(processus.map { ($0.pid, $0.ppid) }, uniquingKeysWith: { a, _ in a })
        let simulateur = ouvertes.first { $0.identifiant == "com.apple.iphonesimulator" }
        var groupes: [String: GroupeMémoire] = [:]

        func groupe(pour p: ProcessusVu) -> GroupeMémoire {
            let chemin = p.arguments?.first
            func application(_ a: AppOuverte) -> GroupeMémoire {
                let dév = (a.identifiant.map { outilsDeDéveloppement.contains($0) } ?? false)
                    || a.catégorie == catégorieDéveloppement
                return GroupeMémoire(id: "app:\(a.cheminPaquet ?? "\(a.pid)")", nom: a.nom,
                                     famille: dév ? .développement : (a.aDesFenêtres ? .application : .arrièrePlan),
                                     cheminPaquet: a.cheminPaquet, pidApplication: a.pid)
            }
            if let c = chemin, c.contains("CoreSimulator") {
                return GroupeMémoire(id: "simulateur", nom: String(localized: "Simulateur iOS", comment: "Groupe de la rubrique Mémoire"),
                                     famille: .développement, cheminPaquet: nil, pidApplication: simulateur?.pid)
            }
            if let c = chemin, let paquet = paquetExtérieur(c) {
                if let a = parChemin[paquet] { return application(a) }
                if !estDuSystème(c) {
                    let nom = ((paquet as NSString).lastPathComponent as NSString).deletingPathExtension
                    return GroupeMémoire(id: "paquet:\(paquet)", nom: nom, famille: .arrièrePlan,
                                         cheminPaquet: paquet, pidApplication: nil)
                }
            }
            if let a = parPid[p.pid] { return application(a) }
            // Les ancêtres : 16 générations au plus, une lignée réelle en fait 3 ou 4 ; la borne
            // empêche seulement de tourner en rond sur un parent qui se réemploie.
            var courant = parent[p.pid]
            for _ in 0..<16 {
                guard let pid = courant, pid > 1 else { break }
                if let a = parPid[pid] { return application(a) }
                courant = parent[pid]
            }
            if p.commande.hasPrefix("com.apple.WebKi") || (chemin?.contains("/WebKit.framework/") ?? false) {
                return GroupeMémoire(id: "webkit", nom: String(localized: "Pages web de Safari et d'autres apps", comment: "Groupe de la rubrique Mémoire"),
                                     famille: .application, cheminPaquet: nil, pidApplication: nil)
            }
            if p.uid == 0 || chemin == nil || estDuSystème(chemin ?? "") {
                return GroupeMémoire(id: "macos", nom: "macOS", famille: .macOS, cheminPaquet: nil, pidApplication: nil)
            }
            return GroupeMémoire(id: "nom:\(p.nom)", nom: p.nom, famille: .arrièrePlan, cheminPaquet: nil, pidApplication: nil)
        }

        for p in processus {
            let mesure: (UInt64, Bool)? = direct[p.pid]?.mémoire.map { ($0, false) } ?? ps[p.pid]?.mémoire.map { ($0, true) }
            guard let (octets, approx) = mesure, octets > 0 else { continue }
            let g = groupe(pour: p)
            groupes[g.id, default: g].octets += octets
            if approx { groupes[g.id]?.approximatif = true }
            groupes[g.id]?.membres.append(MembreMémoire(pid: p.pid, nom: p.nom, octets: octets, approximatif: approx))
        }
        return groupes.values
            .map { g in var g = g; g.membres.sort { $0.octets > $1.octets }; return g }
            .sorted { $0.octets > $1.octets }
    }
}

#if DEBUG
extension CompositionMémoire {
    /// Pour les captures (voir `Interface/Vitrine.swift`), sans rien lire du Mac.
    init(total: UInt64, programmes: UInt64, système: UInt64, compressée: UInt64, cache: UInt64) {
        self.total = total; self.programmes = programmes; self.système = système
        self.compressée = compressée; self.cache = cache
        libre = total - programmes - système - compressée - cache
    }
}
#endif
