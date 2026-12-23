//  CatalogueModèles.swift
//  Vigyl
//
//  Charge la liste des modèles d'une connexion. C'est le PREMIER appel réseau de Vigyl, et il
//  mérite d'être dit en face :

import Foundation

nonisolated enum ChargeurModèles {
    static let délai: TimeInterval = 15

    enum Erreur: Error, LocalizedError {
        case adresseInvalide(String)
        case http(Int, String)
        case réponseIllisible(String)
        case aucunModèle

        var errorDescription: String? {
            switch self {
            case .adresseInvalide(let u): String(localized: "Adresse inutilisable : « \(u) ».", comment: "Texte de Vigyl")
            case .http(let code, let corps):
                String(localized: "Le service a répondu \(code).", comment: "Texte de Vigyl") + (corps.isEmpty ? "" : " " + String(corps.prefix(300)))
            case .réponseIllisible(let détail): String(localized: "Réponse illisible : \(détail)", comment: "Texte de Vigyl")
            case .aucunModèle: String(localized: "Le service a répondu, mais sa liste est vide.", comment: "Texte de Vigyl")
            }
        }
    }

    /// L'URL de la liste. Presque tout le monde expose `/models` à la façon d'OpenAI, y compris
    /// LM Studio, Ollama et l'API compatible de Gemini.
    private static func adresse(_ base: String) throws -> URL {
        var b = base.trimmingCharacters(in: .whitespaces)
        while b.hasSuffix("/") { b.removeLast() }
        guard let u = URL(string: b + "/models"), u.scheme != nil, u.host != nil else {
            throw Erreur.adresseInvalide(base)
        }
        return u
    }

    /// Demande la liste. Rend les identifiants de modèles, triés.
    static func liste(base: String, fournisseur: FournisseurIA, clé: String) async throws -> [String] {
        var requête = URLRequest(url: try adresse(base), timeoutInterval: délai)
        requête.httpMethod = "GET"
        if !clé.isEmpty {
            switch fournisseur {
            case .claude:
                // Anthropic n'utilise pas Bearer, et exige une version d'API.
                requête.setValue(clé, forHTTPHeaderField: "x-api-key")
                requête.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
            default:
                requête.setValue("Bearer " + clé, forHTTPHeaderField: "Authorization")
            }
        }

        let (données, réponse) = try await URLSession.shared.data(for: requête)
        if let http = réponse as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw Erreur.http(http.statusCode, String(data: données, encoding: .utf8) ?? "")
        }

        let modèles = try analyse(données)
        guard !modèles.isEmpty else { throw Erreur.aucunModèle }
        return modèles.sorted()
    }

    private static func analyse(_ données: Data) throws -> [String] {
        guard let racine = try? JSONSerialization.jsonObject(with: données) as? [String: Any] else {
            throw Erreur.réponseIllisible(String(data: données, encoding: .utf8).map { String($0.prefix(200)) } ?? String(localized: "réponse non textuelle", comment: "Texte de Vigyl"))
        }
        if let liste = racine["data"] as? [[String: Any]] {
            return liste.compactMap { $0["id"] as? String }
        }
        if let liste = racine["models"] as? [[String: Any]] {
            return liste.compactMap { ($0["name"] as? String) ?? ($0["id"] as? String) }
        }
        throw Erreur.réponseIllisible(String(localized: "ni « data » ni « models » dans la réponse", comment: "Texte de Vigyl"))
    }
}
