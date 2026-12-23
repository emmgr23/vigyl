//  CapteurIntrusion.swift
//  Vigyl
//
//  CAPTEUR 9 : QUI PEUT ENTRER DANS CE MAC, ET QUI Y EST ENTRÉ.
//
//  `mesuré`, M18 du 14 octobre 2026 (Bancs/M18_2026-10-14.md), sans mot de passe (D4) :
//  - les sessions ouvertes, par utmpx, en 1 ms ; un hôte non vide dit une session venue d'ailleurs ;
//  - les portes à distance, par netstat, en 71 ms ;
//  - les comptes de personnes et les administrateurs, par dscl, en 92 + 19 ms.
//  `last` (199 ms) et `log show` (8,7 s) coûtent trop pour une passe : ils n'y sont pas.
//  Lecture seule : rien n'est changé sur le Mac (D24).

import Darwin
import Foundation

/// Une session ouverte, telle qu'utmpx la tient (ce que `who` affiche).
nonisolated struct SessionOuverte: Codable, Sendable, Hashable, Identifiable {
    let utilisateur: String
    let ligne: String
    /// Vide pour une session ouverte sur ce Mac ; sinon la machine d'où elle vient.
    let hôte: String
    let depuis: Date
    var id: String { "\(utilisateur)|\(ligne)|\(Int(depuis.timeIntervalSince1970))" }
    var àDistance: Bool { !hôte.isEmpty }
}

/// Quelqu'un est connecté, en ce moment, à une porte à distance de ce Mac.
nonisolated struct ConnexionÀDistance: Sendable, Hashable, Identifiable {
    let port: Int
    /// L'adresse et le port de la machine d'en face, tels que netstat les écrit.
    let distante: String
    var id: String { "\(port)|\(distante)" }
}

nonisolated struct PortesÀDistance: Sendable, Equatable {
    /// Les ports à distance ouverts à l'écoute, triés.
    let àLÉcoute: [Int]
    let connexions: [ConnexionÀDistance]
}

nonisolated struct ComptesDuMac: Codable, Sendable, Equatable {
    /// Les comptes de personnes, nom vers UID.
    let personnes: [String: Int]
    let administrateurs: [String]
}

nonisolated struct AccèsNouveau: Sendable, Identifiable, Equatable {
    let id: String
    let date: Date
    let titre: String
    /// Ce qui a été lu, tel quel : la ligne de terminal, l'adresse d'en face, l'UID.
    let détail: String
}

nonisolated struct ÉchecIntrusion: Error, Sendable, CustomStringConvertible {
    let description: String
}

nonisolated enum CapteurIntrusion {
    /// Les portes à distance de macOS : 22 session à distance (SSH), 5900 partage d'écran,
    /// 3283 Apple Remote Desktop, 445 partage de fichiers SMB, 548 AFP.
    static let ports: [Int] = [22, 5900, 3283, 445, 548]

    static func nom(du port: Int) -> String {
        switch port {
        case 22: String(localized: "Session à distance (SSH)", comment: "Porte à distance de macOS")
        case 5900: String(localized: "Partage d'écran", comment: "Porte à distance de macOS")
        case 3283: String(localized: "Apple Remote Desktop", comment: "Porte à distance de macOS")
        case 445: String(localized: "Partage de fichiers (SMB)", comment: "Porte à distance de macOS")
        case 548: String(localized: "Partage de fichiers (AFP)", comment: "Porte à distance de macOS")
        default: String(localized: "Port \(port)", comment: "Porte à distance de macOS")
        }
    }

    /// Le nom court, pour la carte de l'accueil où la place manque.
    static func nomCourt(du port: Int) -> String {
        switch port {
        case 22: "SSH"
        case 5900: String(localized: "écran", comment: "Nom court du partage d'écran, sur la carte de l'accueil")
        case 3283: "ARD"
        case 445: "SMB"
        case 548: "AFP"
        default: "\(port)"
        }
    }

    static func machine(_ distante: String) -> String {
        guard let r = distante.range(of: ".", options: .backwards) else { return distante }
        return String(distante[..<r.lowerBound])
    }

    /// Les sessions ouvertes. utmpx n'est pas sûr entre fils : un seul appelant à la fois, la
    /// boucle du capteur, qui ne se chevauche pas elle même.
    static func sessions() -> [SessionOuverte] {
        func texte<T>(_ t: T) -> String { withUnsafeBytes(of: t) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) } }
        var r: [SessionOuverte] = []
        setutxent()
        while let e = getutxent() {
            guard e.pointee.ut_type == USER_PROCESS else { continue }
            r.append(SessionOuverte(utilisateur: texte(e.pointee.ut_user), ligne: texte(e.pointee.ut_line),
                                    hôte: texte(e.pointee.ut_host),
                                    depuis: Date(timeIntervalSince1970: Double(e.pointee.ut_tv.tv_sec))))
        }
        endutxent()
        return r
    }

    static let délaiNetstat: TimeInterval = 3
    static let délaiNetstatSecondEssai: TimeInterval = 30

    @concurrent static func portes(délai: TimeInterval = délaiNetstat) async throws -> PortesÀDistance {
        let r = try await Commande.lance("/usr/sbin/netstat", ["-an", "-p", "tcp"], délaiMaximal: délai)
        guard r.code == 0 else { throw ÉchecIntrusion(description: "netstat : code \(r.code)") }
        var écoute = Set<Int>(), connexions = Set<ConnexionÀDistance>()
        for ligne in r.sortie.split(separator: "\n") {
            // tcp4  0  0  *.22  *.*  LISTEN : la quatrième colonne est l'adresse locale.
            let c = ligne.split(separator: " ", omittingEmptySubsequences: true)
            guard c.count >= 6, let port = c[3].split(separator: ".").last.flatMap({ Int($0) }), ports.contains(port) else { continue }
            if c[5] == "LISTEN" { écoute.insert(port) }
            let distante = String(c[4])
            if c[5] == "ESTABLISHED", !distante.hasPrefix("127."), !distante.hasPrefix("::1."), !distante.hasPrefix("localhost") {
                connexions.insert(ConnexionÀDistance(port: port, distante: distante))
            }
        }
        return PortesÀDistance(àLÉcoute: écoute.sorted(), connexions: connexions.sorted { $0.id < $1.id })
    }

    /// Les comptes de personnes et les membres du groupe admin.
    @concurrent static func comptes() async throws -> ComptesDuMac {
        let liste = try await Commande.lance("/usr/bin/dscl", [".", "-list", "/Users", "UniqueID"], délaiMaximal: 10)
        guard liste.code == 0 else { throw ÉchecIntrusion(description: "dscl -list /Users : code \(liste.code)") }
        var personnes: [String: Int] = [:]
        for ligne in liste.sortie.split(separator: "\n") {
            let c = ligne.split(separator: " ", omittingEmptySubsequences: true)
            // 500 : macOS donne aux comptes de personnes un UID à partir de 501 ; en dessous, et
            // pour les noms qui commencent par « _ », ce sont des comptes de service (M18 : 134
            // comptes, 1 de personne).
            guard c.count >= 2, let uid = Int(c[1]), uid >= 500, !c[0].hasPrefix("_") else { continue }
            personnes[String(c[0])] = uid
        }
        let admin = try await Commande.lance("/usr/bin/dscl", [".", "-read", "/Groups/admin", "GroupMembership"], délaiMaximal: 10)
        guard admin.code == 0 else { throw ÉchecIntrusion(description: "dscl -read /Groups/admin : code \(admin.code)") }
        let membres = admin.sortieNettoyée.split(separator: ":", maxSplits: 1).last
            .map { $0.split(whereSeparator: \.isWhitespace).map(String.init) } ?? []
        guard !personnes.isEmpty else { throw ÉchecIntrusion(description: "dscl : aucun compte de personne lu") }
        return ComptesDuMac(personnes: personnes, administrateurs: membres.sorted())
    }
}
