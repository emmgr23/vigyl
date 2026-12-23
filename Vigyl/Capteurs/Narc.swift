//  Narc.swift
//  Vigyl, capteur 5 : le réseau sortant, côté APPLICATION
//
//  L'extension elle même vit dans la cible Narc (Narc/FiltreNarc.swift). Ce fichier est
//  la moitié qui vit dans l'app : elle demande au système d'activer l'extension, puis
//  elle configure le filtre. Rien ici ne voit un flux, et rien ici ne bloque quoi que ce soit.

import Foundation
import NetworkExtension
import SystemExtensions

nonisolated enum ErreurNarc: Error, LocalizedError {
    /// Les préférences de filtre désignent un AUTRE fournisseur que Narc.
    case configurationÉtrangère(fournisseur: String)
    /// Aucune configuration de filtre : les règles n'ont nulle part où aller.
    case filtreNonConfiguré

    var errorDescription: String? {
        switch self {
        case .configurationÉtrangère(let f):
            String(localized: "Les préférences de filtre de contenu désignent \(f), pas l'extension de Vigyl. Vigyl ne touche pas à la configuration d'un autre outil.", comment: "Texte de Vigyl")
        case .filtreNonConfiguré:
            String(localized: "Le filtre n'est pas configuré, la règle ne peut pas être remise à l'extension. Allume le filtre d'abord.", comment: "Texte de Vigyl")
        }
    }
}

/// Où en est Narc, du point de vue de l'app. Chaque étape est un fait observable,
/// aucune n'est une supposition sur ce que le système « devrait » avoir fait.
nonisolated enum ÉtapeNarc: Sendable, Equatable {
    case pasDemandé                                   // état initial, rien n'a été tenté
    case horsApplications(chemin: String)             // bloquant, mesuré par M7
    case demandeEnvoyée
    case remplacement(ancienne: String, nouvelle: String)
    case attenteApprobation
    case activée
    case redémarrageNécessaire
    case filtreConfiguré
    case échec(String)

    var texte: String {
        switch self {
        case .pasDemandé: String(localized: "Pas encore demandée", comment: "Texte affiché")
        case .horsApplications(let chemin): String(localized: "Vigyl doit être dans /Applications, elle est dans \(chemin)", comment: "Texte affiché")
        case .demandeEnvoyée: String(localized: "Demande d'activation envoyée au système", comment: "Texte affiché")
        case .remplacement(let a, let n): String(localized: "Remplacement de la version \(a) par la \(n)", comment: "Texte affiché")
        case .attenteApprobation: String(localized: "macOS attend ton approbation dans Réglages Système", comment: "Texte affiché")
        case .activée: String(localized: "Extension activée", comment: "Texte affiché")
        case .redémarrageNécessaire: String(localized: "Activée, effective après un redémarrage", comment: "Texte affiché")
        case .filtreConfiguré: String(localized: "Filtre configuré, Vigyl voit les flux", comment: "Texte affiché")
        case .échec(let quoi): quoi
        }
    }

    var estBloquante: Bool {
        switch self {
        case .horsApplications, .échec: true
        default: false
        }
    }
}

/// Le délégué que le système rappelle. `nonisolated` parce que ce n'est pas un objet
/// d'interface : il est rappelé sur la file qu'on lui donne, et il ne fait que transmettre.
nonisolated final class DéléguéNarc: NSObject, OSSystemExtensionRequestDelegate, @unchecked Sendable {
    private let rapporte: @Sendable (ÉtapeNarc) -> Void

    init(rapporte: @escaping @Sendable (ÉtapeNarc) -> Void) {
        self.rapporte = rapporte
    }

    func request(_ request: OSSystemExtensionRequest,
                 actionForReplacingExtension existante: OSSystemExtensionProperties,
                 withExtension nouvelle: OSSystemExtensionProperties) -> OSSystemExtensionRequest.ReplacementAction {
        rapporte(.remplacement(ancienne: existante.bundleVersion, nouvelle: nouvelle.bundleVersion))
        // On remplace toujours : en développement, la version qu'on vient de compiler
        // est celle qu'on veut mesurer, jamais celle d'hier.
        return .replace
    }

    func requestNeedsUserApproval(_ request: OSSystemExtensionRequest) {
        rapporte(.attenteApprobation)
    }

    func request(_ request: OSSystemExtensionRequest, didFinishWithResult résultat: OSSystemExtensionRequest.Result) {
        rapporte(résultat == .willCompleteAfterReboot ? .redémarrageNécessaire : .activée)
    }

    func request(_ request: OSSystemExtensionRequest, didFailWithError erreur: Error) {
        // On rend le domaine et le code bruts en plus du texte : le texte d'Apple est souvent
        // vague, le code est ce qui permet de chercher. On n'INTERPRÈTE pas le code ici,
        // on ne devine pas ce qu'il veut dire.
        let e = erreur as NSError
        rapporte(.échec("\(e.localizedDescription) [\(e.domain) \(e.code)]"))
    }
}

/// Le délégué d'une demande de propriétés : il ne fait que transmettre la liste, ou une liste
/// vide si le système répond par une erreur (pas d'extension enregistrée, par exemple).
nonisolated final class DéléguéPropriétés: NSObject, OSSystemExtensionRequestDelegate, @unchecked Sendable {
    private let rend: @Sendable ([OSSystemExtensionProperties]) -> Void
    private var rendu = false
    init(rend: @escaping @Sendable ([OSSystemExtensionProperties]) -> Void) { self.rend = rend }

    private func termine(_ p: [OSSystemExtensionProperties]) {
        // Une continuation ne se reprend qu'une fois : le système peut appeler foundProperties
        // puis didFinish, on ne rend que la première réponse.
        guard !rendu else { return }
        rendu = true
        rend(p)
    }
    func request(_ request: OSSystemExtensionRequest, foundProperties properties: [OSSystemExtensionProperties]) { termine(properties) }
    func request(_ request: OSSystemExtensionRequest, didFinishWithResult result: OSSystemExtensionRequest.Result) { termine([]) }
    func request(_ request: OSSystemExtensionRequest, didFailWithError error: Error) { termine([]) }
    func requestNeedsUserApproval(_ request: OSSystemExtensionRequest) {}
    func request(_ request: OSSystemExtensionRequest, actionForReplacingExtension existing: OSSystemExtensionProperties,
                 withExtension ext: OSSystemExtensionProperties) -> OSSystemExtensionRequest.ReplacementAction { .cancel }
}

/// Capteur 5, côté app.
@MainActor
final class Narc {
    /// L'identifiant de la cible Narc. Il doit être un enfant du bundle de l'app,
    /// sinon le système refuse de charger l'extension.
    /// `nonisolated` : c'est une constante de texte, lue aussi depuis la structure de
    /// lecture qui, elle, n'est pas sur l'acteur principal.
    nonisolated static let identifiant = "com.emm.Vigyl.Narc"

    private var délégué: DéléguéNarc?

    static var dansApplications: Bool {
        Bundle.main.bundlePath.hasPrefix("/Applications/")
    }

    // MARK: Les versions, celle qui tourne et celle qu'on embarque

    nonisolated struct Versions: Sendable, Equatable {
        /// Version de l'extension enregistrée par le système et active, nil si aucune.
        let installée: String?
        /// Version de l'extension contenue dans cette copie de Vigyl, nil si le paquet manque.
        let embarquée: String?
        var rechargementNécessaire: Bool {
            guard let e = embarquée else { return false }
            return installée != e
        }
    }

    private var déléguéPropriétés: DéléguéPropriétés?

    func versions() async -> Versions {
        let plist = Bundle.main.bundleURL
            .appendingPathComponent("Contents/Library/SystemExtensions/\(Self.identifiant).systemextension/Contents/Info.plist")
        let embarquée = (NSDictionary(contentsOf: plist)?["CFBundleVersion"] as? String)

        let installée: String? = await withCheckedContinuation { suite in
            let délégué = DéléguéPropriétés { propriétés in
                // Plusieurs versions peuvent être enregistrées, les anciennes en attente de
                // désinstallation : seule celle qui est active compte.
                let active = propriétés.first { $0.isEnabled && !$0.isUninstalling }
                suite.resume(returning: active?.bundleVersion)
            }
            self.déléguéPropriétés = délégué
            let demande = OSSystemExtensionRequest.propertiesRequest(forExtensionWithIdentifier: Self.identifiant, queue: .main)
            demande.delegate = délégué
            OSSystemExtensionManager.shared.submitRequest(demande)
        }
        return Versions(installée: installée, embarquée: embarquée)
    }

    // MARK: Morceau 1, activer l'extension système

    func active(rapporte: @escaping @Sendable (ÉtapeNarc) -> Void) {
        guard Self.dansApplications else {
            rapporte(.horsApplications(chemin: Bundle.main.bundlePath))
            return
        }
        let délégué = DéléguéNarc(rapporte: rapporte)
        self.délégué = délégué          // le système ne le retient pas, nous si
        let demande = OSSystemExtensionRequest.activationRequest(
            forExtensionWithIdentifier: Self.identifiant,
            queue: .main)
        demande.delegate = délégué
        OSSystemExtensionManager.shared.submitRequest(demande)
        rapporte(.demandeEnvoyée)
    }

    // MARK: Morceau 2, configurer le filtre

    /// Ce qu'on a trouvé dans les préférences de filtre, tel quel.
    nonisolated struct ConfigurationLue: Sendable {
        let configuré: Bool
        let actif: Bool
        /// Le fournisseur que la configuration désigne. S'il n'est pas le nôtre, on ne
        /// touche à RIEN : ce serait la configuration de quelqu'un d'autre.
        let fournisseur: String?
        let description: String?
        var estÀNous: Bool { fournisseur == nil || fournisseur == Narc.identifiant }
    }

    /// Lit la configuration existante SANS rien demander ni rien écrire.
    /// À appeler au démarrage : aucune boîte de dialogue ne peut en sortir.
    func litLaConfiguration() async -> ConfigurationLue? {
        do {
            try await NEFilterManager.shared().loadFromPreferences()
            let g = NEFilterManager.shared()
            return ConfigurationLue(configuré: g.providerConfiguration != nil,
                                    actif: g.isEnabled,
                                    fournisseur: g.providerConfiguration?.filterDataProviderBundleIdentifier,
                                    description: g.localizedDescription)
        } catch {
            return nil
        }
    }

    func configureLeFiltre() async throws {
        let gestionnaire = NEFilterManager.shared()
        try await gestionnaire.loadFromPreferences()

        // Une configuration peut déjà exister sans qu'elle soit la nôtre. Dans ce cas on
        // s'ARRÊTE : écraser la configuration de filtre d'un autre outil, ou l'allumer,
        // serait agir sur quelque chose qui ne nous appartient pas.
        if let existante = gestionnaire.providerConfiguration,
           let fournisseur = existante.filterDataProviderBundleIdentifier,
           fournisseur != Self.identifiant {
            throw ErreurNarc.configurationÉtrangère(fournisseur: fournisseur)
        }

        // On réécrit TOUJOURS nos valeurs, même si une configuration à nous existe déjà :
        // une configuration à moitié à jour serait le pire des trois cas.
        let config = gestionnaire.providerConfiguration ?? NEFilterProviderConfiguration()
        // Les flux de sockets : c'est tout ce que Narc regarde en version 1.
        config.filterSockets = true
        // Pas de `filterBrowsers` : le compilateur le dit déprécié depuis 10.15 et
        // « not supported on macOS ». Les flux d'un navigateur arrivent donc par les
        // sockets comme les autres, ce qui simplifie : une seule source, pas de doublon.
        // Explicite plutôt qu'implicite : le système saurait le déduire du paquet, mais une
        // valeur écrite est une valeur qu'on peut relire dans un rapport.
        config.filterDataProviderBundleIdentifier = Self.identifiant
        gestionnaire.providerConfiguration = config

        gestionnaire.localizedDescription = Self.nomAffiché
        gestionnaire.isEnabled = true
        try await gestionnaire.saveToPreferences()
    }

    // MARK: Morceau 3, les règles de emm (D58)

    /// La clé de `vendorConfiguration` sous laquelle voyage la liste. Recopiée dans
    /// l'extension (`FiltreNarc.cléBloquées`) ; les deux doivent rester identiques.
    nonisolated static let cléBloquées = "bloquées"
    /// Le nom du filtre dans Réglages Système. Réécrit à chaque remise des règles : une
    /// configuration posée avant le 3 novembre 2026 s'appelait encore « Narc ».
    nonisolated static let nomAffiché = "Vigyl"

    /// Remet la liste des applications bloquées à l'extension, par la configuration du filtre.
    /// C'est le système qui la porte : rien n'est lu par l'extension, rien ne transite en
    /// texte libre. Refuse si la configuration n'est pas la nôtre, comme `configureLeFiltre`.
    /// `hypothèse` à mesurer : que l'extension voie la nouvelle liste sans redémarrage.
    func écritLesRègles(bloquées: [String]) async throws {
        let gestionnaire = NEFilterManager.shared()
        try await gestionnaire.loadFromPreferences()
        guard let config = gestionnaire.providerConfiguration else {
            throw ErreurNarc.filtreNonConfiguré
        }
        if let fournisseur = config.filterDataProviderBundleIdentifier, fournisseur != Self.identifiant {
            throw ErreurNarc.configurationÉtrangère(fournisseur: fournisseur)
        }
        // Triée : une liste stable donne une configuration stable, et une configuration qui
        // ne change pas ne fait rien redémarrer pour rien.
        config.vendorConfiguration = [Self.cléBloquées: bloquées.sorted()]
        gestionnaire.providerConfiguration = config
        gestionnaire.localizedDescription = Self.nomAffiché
        try await gestionnaire.saveToPreferences()
    }
}
