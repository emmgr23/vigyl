//  SurfaceExécution.swift
//  Vigyl
//
//  Capteur 2 : les fichiers qu'un outil exécute à l'ouverture ou à l'installation, sans te demander.
//  Le vecteur est la classe, pas le fichier (D8). Il surveille ton dossier personnel par FSEvents,
//  ne garde que les noms de la liste du document, et décrit ce qu'ils lancent avec les décodeurs
//  système, affiché tel quel, jamais interprété.

import Foundation

nonisolated enum FamilleExécution: String, Codable, Sendable, CaseIterable, Identifiable {
    case mcpProjet              // mcp.json, .mcp.json, .cursor/mcp.json, .vscode/mcp.json
    case agentProjet            // .claude/settings.json, .claude/settings.local.json, CLAUDE.md, AGENTS.md
    case tâchesÉditeur          // .vscode/tasks.json
    case environnement          // .envrc, package.json, .npmrc, .yarnrc.yml
    case construction           // Package.swift, project.pbxproj, build.rs, setup.py
    case git                    // .git/config, .gitattributes
    case changementDeDossier    // mise.toml, .mise.toml, devcontainer.json, .pre-commit-config.yaml
    case agentGlobal            // ~/.claude.json, ~/.claude/settings.json, ~/.codex/config.toml, ~/.cursor/mcp.json, ~/.gemini/settings.json, claude_desktop_config.json

    var id: String { rawValue }

    var nom: String {
        switch self {
        case .mcpProjet: String(localized: "Serveurs MCP de projet", comment: "Texte affiché")
        case .agentProjet: String(localized: "Hooks et réglages d'agent de projet", comment: "Texte affiché")
        case .tâchesÉditeur: String(localized: "Tâches d'éditeur", comment: "Texte affiché")
        case .environnement: String(localized: "Environnement et installation", comment: "Texte affiché")
        case .construction: String(localized: "Construction", comment: "Texte affiché")
        case .git: String(localized: "Configuration Git", comment: "Texte affiché")
        case .changementDeDossier: String(localized: "Exécution au changement de dossier", comment: "Texte affiché")
        case .agentGlobal: String(localized: "Configuration globale des agents", comment: "Texte affiché")
        }
    }

    var pourquoi: String {
        switch self {
        case .mcpProjet: String(localized: "Lus et exécutés à l'ouverture du dépôt, sans invite", comment: "Texte affiché")
        case .agentProjet: String(localized: "Les hooks exécutent des commandes shell à chaque événement de l'agent", comment: "Texte affiché")
        case .tâchesÉditeur: String(localized: "runOn: folderOpen exécute à l'ouverture du dossier", comment: "Texte affiché")
        case .environnement: String(localized: "Un script d'installation ou un .npmrc qui détourne le registre", comment: "Texte affiché")
        case .construction: String(localized: "La première construction exécute du code avant que tu aies lu une ligne", comment: "Texte affiché")
        case .git: String(localized: "fsmonitor et hooksPath s'exécutent au premier git status", comment: "Texte affiché")
        case .changementDeDossier: String(localized: "Au cd, à l'ouverture dans un conteneur, au premier commit", comment: "Texte affiché")
        case .agentGlobal: String(localized: "Un serveur MCP global est un outil permanent donné à un agent", comment: "Texte affiché")
        }
    }
}

nonisolated struct FichierExécutable: Codable, Sendable, Identifiable, Equatable, Hashable {
    var id: String { chemin }
    let chemin: String
    let famille: FamilleExécution
    let description: String        // ce que le fichier lance, décodé par le système, affiché tel quel
    let empreinte: String          // SHA-256 du contenu, « absent » si le fichier a disparu
    let premièreVue: Date
    var dernièreModification: Date
    /// SHA-256 de ce qui SE LANCE, quand le fichier le dit en entier : pour les fichiers MCP, le
    /// sous arbre `mcpServers` (commande, arguments, variables d'environnement, adresse). nil pour
    /// les autres, et pour un inventaire écrit avant le 25 septembre 2026 (clé absente, décodée nil).
    var empreinteLancement: String? = nil
}

nonisolated struct ChangementExécution: Sendable, Equatable {
    enum Genre: String, Sendable {
        case apparu, modifié, disparu
        /// Le mot AFFICHÉ. `rawValue` reste le nom de code, écrit sur le disque et comparé ; il
        /// s'affichait tel quel, « Apparu », dans une interface anglaise (D95).
        var texte: String {
            switch self {
            case .apparu: String(localized: "Apparu", comment: "Un element vient d'apparaitre")
            case .modifié: String(localized: "Modifié", comment: "Un element a change")
            case .disparu: String(localized: "Disparu", comment: "Un element a disparu")
            }
        }
    }
    let genre: Genre
    let fichier: FichierExécutable
}

/// Le rapport après clone : ce dépôt contient N fichiers qui s'exécutent à l'ouverture, et voici ce qu'ils lancent.
nonisolated struct RapportClone: Codable, Sendable, Identifiable, Equatable {
    var id: String { dépôt + "@" + String(date.timeIntervalSince1970) }
    let dépôt: String
    let date: Date
    let fichiers: [FichierExécutable]
}

actor SurfaceExécution {
    static let id: CapteurID = .surfaceExécution
    static let banc = Banc(
        geste: String(localized: "Écrire un mcp.json dans un dossier de ~/Desktop pendant que Vigyl tourne, puis le modifier, puis l'effacer", comment: "Texte de Vigyl"),
        traceAttendue: String(localized: "Trois relevés, apparu / modifié / disparu, la commande du serveur affichée telle quelle dans le premier", comment: "Texte de Vigyl")
    )

    /// Taille maximale d'un fichier lu pour être décrit. 256 Ko : un mcp.json ou un package.json en fait quelques Ko,
    /// au delà c'est autre chose et on n'affiche que la taille.
    static let tailleMaximaleLue = 256 * 1024

    let dossierPersonnel: String
    private let dossier: URL
    private let horloge: any Horloge
    private let fichierInventaire: URL
    private(set) var inventaire: [String: FichierExécutable] = [:]
    private var surveillant: SurveillantFichiers?
    /// Les dépôts dont on a déjà vu le .git : un événement sous un .git connu n'est pas un clone.
    private(set) var dépôtsConnus: Set<String> = []
    private(set) var rapports: [RapportClone] = []
    private var fichierDépôts: URL { dossier.appendingPathComponent("dépôts.json") }
    private var fichierRapports: URL { dossier.appendingPathComponent("rapports.json") }

    /// Âge maximal d'un .git pour être un clone. 120 s : un clone lent de gros dépôt tient dedans,
    /// et un .git plus vieux que ça vu pour la première fois est un dépôt qui existait avant Vigyl.
    static let âgeMaximalClone: TimeInterval = 120
    /// Profondeur du parcours d'un dépôt cloné. 5 : les fichiers de la liste vivent à la racine ou
    /// dans un sous dossier de configuration, au delà c'est du code.
    static let profondeurParcours = 5
    /// Rapports conservés. 20 : un mois de clones pour un développeur, au delà c'est dans le journal.
    static let rapportsConservés = 20

    /// Les dossiers exclus de FSEvents, huit au plus (limite de l'API). Ce sont les plus bruyants
    /// et aucun fichier de la liste n'y vit, sauf la configuration de Claude Desktop, surveillée à part.
    static func exclusions(_ maison: String) -> [String] {
        [maison + "/Library/Caches", maison + "/Library/Developer", maison + "/Library/Containers",
         maison + "/Library/Group Containers", maison + "/Library/Logs", maison + "/.Trash",
         maison + "/Library/Application Support/Google", maison + "/Library/Metadata"]
    }

    static func fichiersGlobaux(_ maison: String) -> [String] {
        [maison + "/.claude.json", maison + "/.claude/settings.json", maison + "/.codex/config.toml",
         maison + "/.cursor/mcp.json", maison + "/.gemini/settings.json",
         maison + "/Library/Application Support/Claude/claude_desktop_config.json"]
    }

    init(dossier: URL, horloge: any Horloge, dossierPersonnel: String = NSHomeDirectory()) {
        self.dossier = dossier
        self.horloge = horloge
        self.dossierPersonnel = dossierPersonnel
        fichierInventaire = dossier.appendingPathComponent("inventaire.json")
    }

    // MARK: Classement

    /// La famille d'un chemin, ou nil s'il n'est pas de la liste. Rien d'autre ne passe.
    nonisolated func famille(de chemin: String) -> FamilleExécution? {
        if Self.fichiersGlobaux(dossierPersonnel).contains(chemin) { return .agentGlobal }
        // Les dossiers de dépendances ne sont pas des dépôts que tu ouvres : ils sont tiers et énormes.
        if chemin.contains("/node_modules/") || chemin.contains("/.build/") || chemin.contains("/DerivedData/") { return nil }
        let nom = (chemin as NSString).lastPathComponent
        let parent = ((chemin as NSString).deletingLastPathComponent as NSString).lastPathComponent
        switch nom {
        case "mcp.json", ".mcp.json": return .mcpProjet
        case "settings.json", "settings.local.json": return parent == ".claude" ? .agentProjet : nil
        case "CLAUDE.md", "AGENTS.md": return .agentProjet
        case "tasks.json": return parent == ".vscode" ? .tâchesÉditeur : nil
        case ".envrc", "package.json", ".npmrc", ".yarnrc.yml": return .environnement
        case "Package.swift", "project.pbxproj", "build.rs", "setup.py": return .construction
        case "config": return parent == ".git" ? .git : nil
        case ".gitattributes": return .git
        case "mise.toml", ".mise.toml", ".pre-commit-config.yaml": return .changementDeDossier
        case "devcontainer.json": return parent == ".devcontainer" ? .changementDeDossier : nil
        default: return nil
        }
    }

    // MARK: Cycle de vie

    func charge() throws {
        try FileManager.default.createDirectory(at: dossier, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let d = JSONDecoder(); d.dateDecodingStrategy = .millisecondsSince1970
        if FileManager.default.fileExists(atPath: fichierInventaire.path) {
            do {
                let liste = try d.decode([FichierExécutable].self, from: Data(contentsOf: fichierInventaire))
                inventaire = Dictionary(liste.map { ($0.chemin, $0) }, uniquingKeysWith: { a, _ in a })
            } catch { throw ErreurJournal.lecture(chemin: fichierInventaire.lastPathComponent, détail: String(describing: error)) }
        }
        if FileManager.default.fileExists(atPath: fichierDépôts.path) {
            do { dépôtsConnus = try d.decode(Set<String>.self, from: Data(contentsOf: fichierDépôts)) }
            catch { throw ErreurJournal.lecture(chemin: fichierDépôts.lastPathComponent, détail: String(describing: error)) }
        }
        if FileManager.default.fileExists(atPath: fichierRapports.path) {
            do { rapports = try d.decode([RapportClone].self, from: Data(contentsOf: fichierRapports)) }
            catch { throw ErreurJournal.lecture(chemin: fichierRapports.lastPathComponent, détail: String(describing: error)) }
        }
    }

    // MARK: Le rapport après clone

    /// Un chemin qui touche un .git : rend la racine du dépôt si c'est un clone neuf, nil sinon.
    /// Les événements sous un .git connu sont ignorés, ce sont tes commits.
    nonisolated static func racineDépôt(de chemin: String) -> String? {
        let composants = chemin.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
        guard let i = composants.firstIndex(of: ".git"), i > 0 else { return nil }
        return composants[..<i].joined(separator: "/")
    }

    func signaleGit(_ chemin: String) throws -> String? {
        guard let racine = Self.racineDépôt(de: chemin), !dépôtsConnus.contains(racine) else { return nil }
        let git = racine + "/.git"
        guard let attributs = try? FileManager.default.attributesOfItem(atPath: git),
              let création = attributs[.creationDate] as? Date else { return nil }   // .git disparu : pas un clone
        dépôtsConnus.insert(racine)
        try persisteDépôts()
        // Un .git ancien vu pour la première fois est un dépôt qui existait déjà : connu, pas de rapport.
        return horloge.maintenant().timeIntervalSince(création) <= Self.âgeMaximalClone ? racine : nil
    }

    /// Parcourt le dépôt à profondeur bornée et rend le rapport. Les fichiers entrent dans l'inventaire sans relevé,
    /// le rapport est le relevé (niveau 2) : tu viens de cloner, c'est ton geste, la nouveauté c'est ce que le dépôt contient.
    /// Vrai tant que git écrit encore : un paquet en cours de réception (`tmp_pack_…`) ou la pose des
    /// fichiers (`index.lock`). Un gros dépôt met plus de 2 s à arriver, et le rapport sortait vide,
    /// avant ses fichiers.
    nonisolated static func cloneEnCours(_ dépôt: String) -> Bool {
        let git = dépôt + "/.git"
        if FileManager.default.fileExists(atPath: git + "/index.lock") { return true }
        let paquets = (try? FileManager.default.contentsOfDirectory(atPath: git + "/objects/pack")) ?? []
        return paquets.contains { $0.hasPrefix("tmp_") }
    }

    func rapporte(dépôt: String) throws -> RapportClone {
        let maintenant = horloge.maintenant()
        var fichiers: [FichierExécutable] = []
        let racineURL = URL(fileURLWithPath: dépôt)
        let profondeurRacine = racineURL.pathComponents.count
        if let énumérateur = FileManager.default.enumerator(at: racineURL, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsPackageDescendants]) {
            for cas in énumérateur {
                guard let url = cas as? URL else { continue }
                let nom = url.lastPathComponent
                if url.pathComponents.count - profondeurRacine >= Self.profondeurParcours || nom == "node_modules" || nom == ".build" || nom == "DerivedData" {
                    énumérateur.skipDescendants(); continue
                }
                if nom == ".git" { énumérateur.skipDescendants() }   // seul .git/config compte, lu à part ci-dessous
                guard let famille = famille(de: url.path) else { continue }
                // Un fichier illisible est sauté : il annulait le rapport du dépôt entier.
                guard let données = try? Data(contentsOf: url) else { continue }
                let f = FichierExécutable(chemin: url.path, famille: famille, description: Self.décrit(données, nom: nom),
                                          empreinte: Journal.empreinte(données), premièreVue: maintenant, dernièreModification: maintenant,
                                          empreinteLancement: Self.empreinteLancement(données, nom: nom))
                inventaire[url.path] = f
                fichiers.append(f)
            }
        }
        let config = dépôt + "/.git/config"
        if let données = try? Data(contentsOf: URL(fileURLWithPath: config)) {
            let f = FichierExécutable(chemin: config, famille: .git, description: Self.décrit(données, nom: "config"),
                                      empreinte: Journal.empreinte(données), premièreVue: maintenant, dernièreModification: maintenant)
            inventaire[config] = f
            fichiers.append(f)
        }
        try persiste()
        let rapport = RapportClone(dépôt: dépôt, date: maintenant, fichiers: fichiers.sorted { $0.chemin < $1.chemin })
        rapports.insert(rapport, at: 0)
        if rapports.count > Self.rapportsConservés { rapports.removeLast(rapports.count - Self.rapportsConservés) }
        try persisteRapports()
        return rapport
    }

    private func persisteDépôts() throws {
        let e = JSONEncoder(); e.outputFormatting = [.prettyPrinted, .sortedKeys]
        try Coffre.remplacer(try e.encode(dépôtsConnus.sorted()), à: fichierDépôts)
    }

    private func persisteRapports() throws {
        let e = JSONEncoder(); e.outputFormatting = [.prettyPrinted, .sortedKeys]; e.dateEncodingStrategy = .millisecondsSince1970
        try Coffre.remplacer(try e.encode(rapports), à: fichierRapports)
    }

    func surveille(_ gestionnaire: @escaping @Sendable ([String]) -> Void) throws {
        let s = SurveillantFichiers(chemins: [dossierPersonnel], exclusions: Self.exclusions(dossierPersonnel), gestionnaire: gestionnaire)
        try s.démarre()
        surveillant = s
    }

    /// Au démarrage : les fichiers globaux sont relevés et comparés à l'inventaire. Premier lancement : ligne de base.
    func relèveLesGlobaux() throws -> [ChangementExécution] {
        let premierLancement = inventaire.isEmpty
        var changements: [ChangementExécution] = []
        for chemin in Self.fichiersGlobaux(dossierPersonnel) {
            if let c = try examine(chemin), !premierLancement { changements.append(c) }
        }
        try persiste()
        return changements
    }

    /// Un chemin touché : relu, comparé, inventaire mis à jour. nil si rien n'a changé ou si le chemin n'est pas de la liste.
    func examine(_ chemin: String) throws -> ChangementExécution? {
        guard let famille = famille(de: chemin) else { return nil }
        let maintenant = horloge.maintenant()
        let ancien = inventaire[chemin]
        let existe = FileManager.default.fileExists(atPath: chemin)
        guard existe || ancien != nil else { return nil }

        if !existe {
            guard let ancien, ancien.empreinte != "absent" else { return nil }
            let f = FichierExécutable(chemin: chemin, famille: famille, description: ancien.description, empreinte: "absent", premièreVue: ancien.premièreVue, dernièreModification: maintenant)
            inventaire[chemin] = f
            try persiste()
            return .init(genre: .disparu, fichier: f)
        }

        let données = try Data(contentsOf: URL(fileURLWithPath: chemin))
        let empreinte = Journal.empreinte(données)
        if let ancien, ancien.empreinte == empreinte { return nil }
        let nom = (chemin as NSString).lastPathComponent
        let description = Self.décrit(données, nom: nom)
        let lancement = Self.empreinteLancement(données, nom: nom)
        // CE QUI SE LANCE N'A PAS CHANGÉ : LE FICHIER EST RELU, PAS ANNONCÉ.
        //
        // Journal du 24 septembre 2026 : claude_desktop_config.json annoncé « Changed » avec la même
        // description qu'avant. L'application Claude réécrit ce fichier pour ses propres réglages,
        // hors `mcpServers`. On compare donc le sous arbre entier, variables d'environnement
        // comprises, et pas la description : un NODE_OPTIONS glissé dans `env` ne change pas la
        // description mais change ce qui s'exécute, et il doit sonner.
        //
        // Inventaire d'avant cette version, sans empreinte de lancement : la description décide,
        // une fois, puis l'empreinte est posée. C'est le seul passage où une modification de `env`
        // seul pourrait se taire, et il n'a lieu qu'une fois par fichier.
        if let ancien, ancien.empreinte != "absent", let lancement,
           ancien.empreinteLancement.map({ $0 == lancement }) ?? (ancien.description == description) {
            inventaire[chemin] = FichierExécutable(chemin: chemin, famille: famille, description: description, empreinte: empreinte,
                                                   premièreVue: ancien.premièreVue, dernièreModification: ancien.dernièreModification,
                                                   empreinteLancement: lancement)
            try persiste()
            return nil
        }
        let f = FichierExécutable(chemin: chemin, famille: famille, description: description,
                                  empreinte: empreinte, premièreVue: ancien?.premièreVue ?? maintenant, dernièreModification: maintenant,
                                  empreinteLancement: lancement)
        inventaire[chemin] = f
        try persiste()
        return .init(genre: (ancien == nil || ancien?.empreinte == "absent") ? .apparu : .modifié, fichier: f)
    }

    private func persiste() throws {
        let e = JSONEncoder(); e.outputFormatting = [.prettyPrinted, .sortedKeys]; e.dateEncodingStrategy = .millisecondsSince1970
        try Coffre.remplacer(try e.encode(inventaire.values.sorted { $0.chemin < $1.chemin }), à: fichierInventaire)
    }

    // MARK: Description, par les décodeurs système, jamais interprétée

    /// Les fichiers dont un sous arbre dit TOUT ce qui se lance.
    static let fichiersMCP: Set<String> = ["mcp.json", ".mcp.json", "claude_desktop_config.json", ".claude.json"]

    /// Empreinte du sous arbre `mcpServers`, clés triées pour qu'un simple réordonnancement ne
    /// compte pas. nil hors des fichiers MCP et pour un JSON illisible : sans empreinte, toute
    /// modification s'annonce, comme avant.
    static func empreinteLancement(_ données: Data, nom: String) -> String? {
        guard fichiersMCP.contains(nom), données.count <= tailleMaximaleLue,
              let racine = (try? JSONSerialization.jsonObject(with: données)) as? [String: Any] else { return nil }
        let serveurs = racine["mcpServers"] ?? [String: Any]()
        guard let canon = try? JSONSerialization.data(withJSONObject: serveurs, options: [.sortedKeys, .fragmentsAllowed]) else { return nil }
        return Journal.empreinte(canon)
    }

    static func décrit(_ données: Data, nom: String) -> String {
        guard données.count <= tailleMaximaleLue else { return String(localized: "\(données.count) octets, trop grand pour être décrit", comment: "Texte de Vigyl") }
        switch nom {
        case _ where fichiersMCP.contains(nom):
            guard let racine = (try? JSONSerialization.jsonObject(with: données)) as? [String: Any] else { return String(localized: "JSON non décodable, \(données.count) octets", comment: "Texte de Vigyl") }
            let serveurs = racine["mcpServers"] as? [String: Any] ?? [:]
            if serveurs.isEmpty { return String(localized: "\(données.count) octets, aucun mcpServers", comment: "Texte de Vigyl") }
            return serveurs.sorted { $0.key < $1.key }.map { (clé, valeur) in
                let s = valeur as? [String: Any] ?? [:]
                let commande = ([s["command"] as? String ?? ""] + (s["args"] as? [String] ?? [])).joined(separator: " ")
                return "\(clé) → \(commande.isEmpty ? (s["url"] as? String ?? "?") : commande)"
            }.joined(separator: "\n")
        case "package.json":
            guard let racine = (try? JSONSerialization.jsonObject(with: données)) as? [String: Any] else { return String(localized: "JSON non décodable, \(données.count) octets", comment: "Texte de Vigyl") }
            let scripts = racine["scripts"] as? [String: Any] ?? [:]
            let sensibles = ["preinstall", "install", "postinstall", "prepare"].compactMap { clé in (scripts[clé] as? String).map { "\(clé) → \($0)" } }
            return sensibles.isEmpty ? String(localized: "\(données.count) octets, aucun script d'installation", comment: "Texte de Vigyl") : sensibles.joined(separator: "\n")
        case "settings.json", "settings.local.json":
            guard let racine = (try? JSONSerialization.jsonObject(with: données)) as? [String: Any] else { return String(localized: "JSON non décodable, \(données.count) octets", comment: "Texte de Vigyl") }
            let hooks = racine["hooks"] as? [String: Any] ?? [:]
            return hooks.isEmpty ? String(localized: "\(données.count) octets, aucun hook", comment: "Texte de Vigyl") : String(localized: "hooks : \(hooks.keys.sorted().joined(separator: ", "))", comment: "Texte de Vigyl")
        case "config":
            let texte = String(decoding: données, as: UTF8.self)
            let lignes = texte.split(separator: "\n").filter { $0.contains("fsmonitor") || $0.contains("hooksPath") }
            return lignes.isEmpty ? String(localized: "\(données.count) octets, ni fsmonitor ni hooksPath", comment: "Texte de Vigyl") : lignes.joined(separator: "\n")
        default:
            return String(localized: "\(données.count) octets", comment: "Taille d'un fichier de configuration")
        }
    }
}
