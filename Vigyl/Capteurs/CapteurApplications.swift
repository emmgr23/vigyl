//  CapteurApplications.swift
//  Vigyl
//
//  Capteur 8 : les identités partagées entre applications.

import Foundation

nonisolated enum ErreurApplications: Error, Sendable {
    case rechercheÉchouée(code: Int32, sortie: String)
    case aucuneApplicationTrouvée
}

nonisolated struct ApplicationVue: Sendable, Identifiable, Equatable {
    var id: String { chemin }
    let chemin: String
    let identifiant: String
    let nom: String
    let version: String
    /// La ligne d'autorité de codesign, telle quelle. Nil tant que la signature n'a pas été lue :
    /// on ne signe que les doublons, signer 437 applications coûterait des minutes pour rien.
    var signataire: String?
    var teamID: String?

    var dansLaCorbeille: Bool { chemin.contains("/.Trash/") }
    var estUneSauvegarde: Bool {
        let c = chemin.lowercased()
        return c.contains("/rollback") || c.contains("/backups/") || c.contains("/.backup")
    }
}

/// Un identifiant porté par plusieurs chemins.
nonisolated struct IdentitéPartagée: Sendable, Identifiable, Equatable {
    var id: String { identifiant }
    let identifiant: String
    let copies: [ApplicationVue]

    /// Les signataires distincts, en ignorant ceux qu'on n'a pas su lire : une signature illisible
    /// n'est pas une signature différente, c'est une absence de mesure, et les deux ne se confondent pas.
    var signataires: Set<String> {
        Set(copies.compactMap { $0.teamID ?? $0.signataire }.filter { !$0.isEmpty })
    }

    var signatairesDiffèrent: Bool {
        if signataires.count > 1 { return true }
        let sansÉquipe = copies.filter { ($0.teamID ?? "").isEmpty }.count
        return sansÉquipe > 0 && sansÉquipe < copies.count
    }

    /// Ce qui explique le doublon sans le juger. Affiché tel quel à côté de chaque copie.
    static func contexte(_ a: ApplicationVue) -> String {
        if a.dansLaCorbeille { return String(localized: "dans la Corbeille", comment: "Texte de Vigyl") }
        if a.estUneSauvegarde { return String(localized: "sauvegarde de retour arrière", comment: "Texte de Vigyl") }
        if a.chemin.hasPrefix("/Applications/") { return String(localized: "installée", comment: "Emplacement d'une copie d'application") }
        if a.chemin.hasPrefix("/System/") { return String(localized: "livrée par macOS", comment: "Emplacement d'une copie d'application") }
        if a.chemin.hasPrefix(NSHomeDirectory() + "/Library/") { return String(localized: "données de ton compte", comment: "Texte de Vigyl") }
        if a.chemin.hasPrefix("/Library/") { return String(localized: "données de la machine entière", comment: "Emplacement d'une copie d'application") }
        if a.chemin.hasPrefix(NSHomeDirectory()) { return String(localized: "dans ton dossier personnel", comment: "Emplacement d'une copie d'application") }
        return String(localized: "hors des emplacements d'installation", comment: "Texte de Vigyl")
    }
}

actor CapteurApplications {
    private let horloge: any Horloge
    private(set) var applications: [ApplicationVue] = []
    private(set) var partagées: [IdentitéPartagée] = []
    private(set) var duréeMs = 0
    private(set) var reconnues: Set<String> = []
    private let fichierReconnues: URL

    init(dossier: URL, horloge: any Horloge) {
        self.horloge = horloge
        fichierReconnues = dossier.appendingPathComponent("reconnues.json")
        if let d = try? Data(contentsOf: fichierReconnues),
           let l = try? JSONDecoder().decode([String].self, from: d) {
            reconnues = Set(l)
        }
    }

    private(set) var échecsDÉcriture: [String] = []

    func reconnaît(_ identifiant: String) {
        reconnues.insert(identifiant)
        do {
            try Coffre.remplacer(try JSONEncoder().encode(Array(reconnues).sorted()), à: fichierReconnues)
        } catch {
            échecsDÉcriture.append(String(localized: "applications reconnues : \(error.localizedDescription)", comment: "Texte de Vigyl"))
        }
    }

    /// L'inventaire complet. Mesuré par M13 : 437 applications en 1 seconde, signature lue uniquement
    /// pour les doublons.
    // Trois étapes SÉPARÉES, appelées une par une par Vigie, qui trace entre chacune. Une seule
    // fonction qui trace à la fin ne dit rien quand elle bloque : c'est ce qui s'est produit le
    // 8 septembre 2026, la lecture ne rendait pas la main et le log était muet.

    /// 1. Les chemins, par Spotlight.
    func chercheLesChemins() async throws -> [String] {
        let r = try await Commande.lance("/usr/bin/mdfind",
                                         [String(localized: "kMDItemContentType == 'com.apple.application-bundle'", comment: "Texte de Vigyl")],
                                         délaiMaximal: 20)
        guard r.code == 0 else {
            throw ErreurApplications.rechercheÉchouée(code: r.code, sortie: String(r.sortieNettoyée.prefix(300)))
        }
        return r.sortieNettoyée.split(separator: "\n").map(String.init)
            // Un paquet DANS un autre paquet est un composant, pas une application installée.
            .filter { !$0.contains(".app/Contents/") && !$0.contains("/Library/Developer/") }
    }

    /// 2. Les identifiants, lus dans les Info.plist. Aucun appel système, aucun réseau.
    func litLesIdentifiants(_ chemins: [String]) -> Int {
        var toutes: [ApplicationVue] = []
        for chemin in chemins {
            guard let paquet = Bundle(path: chemin), let ident = paquet.bundleIdentifier else { continue }
            let info = paquet.infoDictionary
            toutes.append(ApplicationVue(chemin: chemin, identifiant: ident,
                                         nom: (info?["CFBundleName"] as? String)
                                              ?? (chemin as NSString).lastPathComponent.replacingOccurrences(of: ".app", with: ""),
                                         version: (info?["CFBundleShortVersionString"] as? String) ?? "?"))
        }
        applications = toutes.sorted { $0.nom.localizedCaseInsensitiveCompare($1.nom) == .orderedAscending }
        return toutes.count
    }

    /// 3. Les signatures, UNIQUEMENT pour les identifiants partagés. 437 appels à codesign coûteraient
    /// des minutes pour répondre à une question qui n'est posée que sur les doublons.
    /// `progrès` est appelé avant chaque signature : c'est ce qui permettra de nommer le paquet qui
    /// bloque, s'il y en a un.
    func litLesSignatures(progrès: @MainActor @Sendable (String) -> Void) async -> [IdentitéPartagée] {
        var parIdentifiant: [String: [ApplicationVue]] = [:]
        for a in applications { parIdentifiant[a.identifiant, default: []].append(a) }

        var résultat: [IdentitéPartagée] = []
        for (ident, copies) in parIdentifiant where copies.count > 1 {
            var signées: [ApplicationVue] = []
            for var c in copies {
                await progrès(c.chemin)
                // 10 secondes : codesign sur un paquet posé dans un dossier synchronisé peut demander
                // au service de le télécharger d'abord. On préfère une signature manquante et dite,
                // à un capteur qui ne revient jamais.
                if let cs = try? await Commande.lance("/usr/bin/codesign", ["-dv", "--verbose=2", c.chemin],
                                                      délaiMaximal: 10) {
                    let lignes = cs.sortie.split(separator: "\n").map(String.init)
                    c.teamID = lignes.first { $0.hasPrefix("TeamIdentifier=") }?
                        .replacingOccurrences(of: "TeamIdentifier=", with: "")
                        .replacingOccurrences(of: "not set", with: "")
                    c.signataire = lignes.first { $0.hasPrefix("Authority=") }?
                        .replacingOccurrences(of: "Authority=", with: "")
                }
                signées.append(c)
            }
            résultat.append(IdentitéPartagée(identifiant: ident, copies: signées.sorted { $0.chemin < $1.chemin }))
        }
        partagées = résultat.sorted { $0.identifiant < $1.identifiant }
        return partagées
    }

    func noteLaDurée(depuis début: Date) { duréeMs = Int(horloge.maintenant().timeIntervalSince(début) * 1000) }

    var àRegarder: [IdentitéPartagée] {
        partagées.filter { $0.signatairesDiffèrent && !reconnues.contains($0.identifiant) }
    }
}
