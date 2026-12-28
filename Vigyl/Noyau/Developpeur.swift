//  Developpeur.swift
//  Vigyl
//
//  La clé n'est ni lue ni utilisée : Vigyl demande seulement si elle existe. Aucune fenêtre du
//  trousseau, donc D4 tient aussi chez les autres (`hypothèse` jusqu'à l'essai sur un autre Mac).

import Foundation
import Security

@MainActor @Observable final class Développeur {
    static let partagé = Développeur()

    struct Signature: Sendable {
        let certificat: String
        let finDuCertificat: Date?
        /// Le profil de l'app et ceux de ses extensions : le nom du paquet et sa date de fin.
        let profils: [Profil]
        struct Profil: Sendable, Identifiable { let paquet: String; let fin: Date; var id: String { paquet } }
    }

    private(set) var signature: Signature?
    /// « Voir Vigyl comme les autres » : cache l'onglet jusqu'au prochain lancement.
    var cachéJusquAuLancement = false
    var visible: Bool { signature != nil && !cachéJusquAuLancement }

    /// Une seule fois, au lancement, hors de l'acteur principal.
    func cherche(trace: @escaping @MainActor (String) -> Void) {
        let paquet = Bundle.main.bundleURL
        Task {
            let s = await Task.detached(priority: .utility) { Self.lis(paquet) }.value
            signature = s
            if s != nil { trace(String(localized: "ce Mac a signé cette copie de Vigyl : onglet Développeur visible", comment: "Texte de Vigyl : trace, constat ou notification")) }
        }
    }

    nonisolated private static func lis(_ paquet: URL) -> Signature? {
        var code: SecStaticCode?
        guard SecStaticCodeCreateWithPath(paquet as CFURL, [], &code) == errSecSuccess, let code else { return nil }
        var info: CFDictionary?
        guard SecCodeCopySigningInformation(code, SecCSFlags(rawValue: kSecCSSigningInformation), &info) == errSecSuccess,
              let certificats = (info as? [String: Any])?[kSecCodeInfoCertificates as String] as? [SecCertificate],
              let premier = certificats.first else { return nil }
        // `SecIdentityCreateWithCertificate` ne rend une identité que si la clé privée est sur ce Mac.
        var identité: SecIdentity?
        guard SecIdentityCreateWithCertificate(nil, premier, &identité) == errSecSuccess, identité != nil else { return nil }
        let extensions = (try? FileManager.default.contentsOfDirectory(at: paquet.appending(path: "Contents/Library/SystemExtensions"), includingPropertiesForKeys: nil)) ?? []
        let résumé = SecCertificateCopySubjectSummary(premier) as String? ?? "?"
        let genre = résumé.split(separator: ":").first.map(String.init) ?? "?"
        let équipe = résumé.split(separator: "(").last.map { $0.replacingOccurrences(of: ")", with: "") } ?? "?"
        return Signature(certificat: "\(genre), \(équipe)",
                         finDuCertificat: SecCertificateCopyNotValidAfterDate(premier) as Date?,
                         profils: ([paquet] + extensions.sorted { $0.path < $1.path }).compactMap(profil))
    }

    /// Le profil est un message signé dont le contenu est un plist lisible : on lit ce qui est entre
    /// ses deux balises, sans rien vérifier, puisque ce n'est qu'une date à afficher.
    nonisolated private static func profil(_ paquet: URL) -> Signature.Profil? {
        guard let d = try? Data(contentsOf: paquet.appending(path: "Contents/embedded.provisionprofile")),
              let début = d.range(of: Data("<?xml".utf8)), let fin = d.range(of: Data("</plist>".utf8)),
              début.lowerBound < fin.upperBound,
              let p = try? PropertyListSerialization.propertyList(from: d[début.lowerBound..<fin.upperBound], format: nil) as? [String: Any],
              let date = p["ExpirationDate"] as? Date else { return nil }
        return Signature.Profil(paquet: paquet.deletingPathExtension().lastPathComponent, fin: date)
    }
}

/// CE QUE GITHUB COMPTE, lu à la demande seulement. GitHub donne un nombre de téléchargements par
/// fichier, jamais qui : c'est tout ce qu'il y a à savoir, et Vigyl n'a rien à envoyer pour ça.
struct ComptesGitHub: Sendable {
    struct Version: Sendable, Identifiable { let nom: String; let téléchargements: Int; var id: String { nom } }
    let étoiles: Int
    let versions: [Version]
    nonisolated static let dépôt = "emmgr23/vigyl"

    enum Erreur: Error { case introuvable, réponse(Int) }

    static func lis() async throws -> ComptesGitHub {
        struct Dépôt: Decodable { let stargazers_count: Int }
        struct Sortie: Decodable { struct Fichier: Decodable { let download_count: Int }; let tag_name: String; let assets: [Fichier] }
        let d = try JSONDecoder().decode(Dépôt.self, from: try await demande(""))
        let s = try JSONDecoder().decode([Sortie].self, from: try await demande("/releases"))
        return ComptesGitHub(étoiles: d.stargazers_count,
                             versions: s.map { Version(nom: $0.tag_name, téléchargements: $0.assets.reduce(0) { $0 + $1.download_count }) })
    }

    private static func demande(_ suite: String) async throws -> Data {
        // 15 s : au delà, mieux vaut le dire que laisser tourner la roue.
        var r = URLRequest(url: URL(string: "https://api.github.com/repos/\(dépôt)\(suite)")!, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        r.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        let (d, réponse) = try await URLSession.shared.data(for: r)
        let c = (réponse as? HTTPURLResponse)?.statusCode ?? 0
        if c == 404 { throw Erreur.introuvable }
        guard c == 200 else { throw Erreur.réponse(c) }
        return d
    }
}
