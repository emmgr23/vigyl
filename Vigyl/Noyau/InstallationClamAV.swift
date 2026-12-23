//  InstallationClamAV.swift
//  Vigyl

import Foundation

nonisolated enum InstallationClamAV {
    enum Erreur: Error, LocalizedError, Sendable {
        case homebrewAbsent
        case échec(étape: String, code: Int32, fin: String)
        case modèleAbsent(String)

        var errorDescription: String? {
            switch self {
            case .homebrewAbsent:
                String(localized: "Homebrew n'est pas installé.", comment: "Installation de ClamAV")
            case .échec(let étape, let code, let fin):
                String(localized: "\(étape) a échoué (code \(code)) : \(fin)", comment: "Installation de ClamAV")
            case .modèleAbsent(let chemin):
                String(localized: "Modèle de configuration introuvable : \(chemin)", comment: "Installation de ClamAV")
            }
        }
    }

    /// Les deux préfixes de Homebrew : Apple Silicon, puis Intel.
    static var cheminBrew: String? {
        ["/opt/homebrew/bin/brew", "/usr/local/bin/brew"].first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    /// Le préfixe déduit de brew : /opt/homebrew/bin/brew donne /opt/homebrew.
    static func préfixe(_ brew: String) -> URL {
        URL(fileURLWithPath: brew).deletingLastPathComponent().deletingLastPathComponent()
    }

    /// 15 minutes : brew télécharge ClamAV et ses dépendances, puis freshclam environ 400 Mo de
    /// signatures. Sur une connexion à 10 Mbit/s, la base seule prend déjà plus de 5 minutes.
    static let délaiLong: TimeInterval = 15 * 60
    /// 5 minutes pour retirer : brew uninstall ne télécharge rien.
    static let délaiCourt: TimeInterval = 5 * 60
    /// 600 caractères de sortie gardés au journal par étape : la fin de la sortie dit pourquoi.
    static let finGardée = 600

    /// Les variables passées à brew : pas de conseils d'environnement dans la sortie, et pas de
    /// statistiques envoyées à Homebrew depuis un geste de Vigyl.
    private static let environnement = ["HOMEBREW_NO_ENV_HINTS=1", "HOMEBREW_NO_ANALYTICS=1", "HOMEBREW_NO_INSTALL_CLEANUP=1"]

    private static func brew(_ arguments: [String], délai: TimeInterval, étape: String) async throws -> Commande.Résultat {
        guard let b = cheminBrew else { throw Erreur.homebrewAbsent }
        let r = try await Commande.lance("/usr/bin/env", environnement + [b] + arguments, délaiMaximal: délai)
        guard r.code == 0 else { throw Erreur.échec(étape: étape, code: r.code, fin: String(r.sortieNettoyée.suffix(finGardée))) }
        return r
    }

    /// Étape 1 : brew install clamav.
    @concurrent static func installeLePaquet() async throws -> String {
        let r = try await brew(["install", "clamav"], délai: délaiLong, étape: "brew install clamav")
        return String(r.sortieNettoyée.suffix(finGardée))
    }

    @concurrent static func prépareLaConfiguration() async throws -> String {
        guard let b = cheminBrew else { throw Erreur.homebrewAbsent }
        let dossier = préfixe(b).appending(path: "etc/clamav")
        let conf = dossier.appending(path: "freshclam.conf")
        if FileManager.default.fileExists(atPath: conf.path) {
            return String(localized: "freshclam.conf déjà présent, laissé tel quel", comment: "Installation de ClamAV")
        }
        let modèle = dossier.appending(path: "freshclam.conf.sample")
        guard FileManager.default.fileExists(atPath: modèle.path) else { throw Erreur.modèleAbsent(modèle.path) }
        let texte = try String(contentsOf: modèle, encoding: .utf8)
        // La ligne « Example » seule, en début de ligne : tant qu'elle est là, freshclam refuse de démarrer.
        let lignes = texte.components(separatedBy: "\n").map { $0.hasPrefix("Example") ? "#" + $0 : $0 }
        try lignes.joined(separator: "\n").write(to: conf, atomically: true, encoding: .utf8)
        return String(localized: "freshclam.conf écrit à partir du modèle", comment: "Installation de ClamAV")
    }

    /// Étape 3 : freshclam, la base de signatures.
    @concurrent static func téléchargeLaBase() async throws -> String {
        guard let b = cheminBrew else { throw Erreur.homebrewAbsent }
        let freshclam = préfixe(b).appending(path: "bin/freshclam").path
        let r = try await Commande.lance(freshclam, [], délaiMaximal: délaiLong)
        guard r.code == 0 else { throw Erreur.échec(étape: "freshclam", code: r.code, fin: String(r.sortieNettoyée.suffix(finGardée))) }
        return String(r.sortieNettoyée.suffix(finGardée))
    }

    @concurrent static func retire() async throws -> String {
        guard let b = cheminBrew else { throw Erreur.homebrewAbsent }
        let r = try await brew(["uninstall", "clamav"], délai: délaiCourt, étape: "brew uninstall clamav")
        let base = préfixe(b).appending(path: "var/lib/clamav")
        var fin = String(r.sortieNettoyée.suffix(finGardée))
        if FileManager.default.fileExists(atPath: base.path) {
            try FileManager.default.removeItem(at: base)
            fin += "\n" + String(localized: "base retirée : \(base.path)", comment: "Installation de ClamAV")
        }
        return fin
    }
}
