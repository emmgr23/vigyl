//  TrousseauIA.swift
//  Vigyl
//
//  Vigyl ne demande JAMAIS de mot de passe (D3). Écrire dans le trousseau de l'app ne déclenche
//  aucune invite : l'élément appartient à Vigyl, macOS ne demande rien.

import Foundation
import Security

nonisolated enum TrousseauIA {
    /// Le service sous lequel les clés sont rangées. Un seul, pour qu'un utilisateur curieux
    /// retrouve tout dans Trousseau d'accès en une recherche.
    static let service = "com.emm.Vigyl.connexions"

    enum Erreur: Error, LocalizedError {
        case échec(OSStatus)

        var errorDescription: String? {
            switch self {
            case .échec(let code):
                let texte = SecCopyErrorMessageString(code, nil) as String? ?? String(localized: "code \(code)", comment: "Code d'erreur du trousseau")
                return String(localized: "Trousseau : \(texte)", comment: "Texte de Vigyl")
            }
        }
    }

    /// Range la clé. Une chaîne vide SUPPRIME l'élément : c'est le geste « je retire ma clé ».
    static func enregistre(_ clé: String, pour identifiant: UUID) throws {
        guard !clé.isEmpty else { try supprime(identifiant); return }
        let compte = identifiant.uuidString
        let données = Data(clé.utf8)

        let recherche: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: compte,
            kSecUseDataProtectionKeychain as String: true,
        ]
        // On tente d'abord la mise à jour : SecItemAdd sur un élément existant rend errSecDuplicateItem.
        let miseÀJour = SecItemUpdate(recherche as CFDictionary,
                                      [kSecValueData as String: données] as CFDictionary)
        if miseÀJour == errSecSuccess { return }
        guard miseÀJour == errSecItemNotFound else { throw Erreur.échec(miseÀJour) }

        var ajout = recherche
        ajout[kSecValueData as String] = données
        // Accessible seulement quand la session est déverrouillée, et jamais synchronisé ailleurs.
        ajout[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlocked
        let code = SecItemAdd(ajout as CFDictionary, nil)
        guard code == errSecSuccess else { throw Erreur.échec(code) }
    }

    /// Rend la clé, ou nil s'il n'y en a pas. N'écrit RIEN dans aucun journal.
    static func clé(pour identifiant: UUID) -> String? {
        let requête: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: identifiant.uuidString,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
            kSecUseDataProtectionKeychain as String: true,
        ]
        var résultat: CFTypeRef?
        guard SecItemCopyMatching(requête as CFDictionary, &résultat) == errSecSuccess,
              let données = résultat as? Data else { return nil }
        return String(data: données, encoding: .utf8)
    }

    /// Dit s'il existe une clé, SANS la lire. C'est ce que l'interface utilise pour afficher
    /// « clé enregistrée » : elle n'a jamais besoin de la valeur.
    static func clePresente(pour identifiant: UUID) -> Bool {
        let requête: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: identifiant.uuidString,
            // Il FAUT demander quelque chose : sans aucun kSecReturn*, SecItemCopyMatching rend
            // errSecParam et on croirait qu'aucune clé n'existe. On demande les attributs, qui ne
            // contiennent pas le secret, jamais la valeur.
            kSecReturnAttributes as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
            kSecUseDataProtectionKeychain as String: true,
        ]
        var trouvé: CFTypeRef?
        return SecItemCopyMatching(requête as CFDictionary, &trouvé) == errSecSuccess
    }

    static func supprime(_ identifiant: UUID) throws {
        let requête: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: identifiant.uuidString,
            kSecUseDataProtectionKeychain as String: true,
        ]
        let code = SecItemDelete(requête as CFDictionary)
        guard code == errSecSuccess || code == errSecItemNotFound else { throw Erreur.échec(code) }
    }
}
