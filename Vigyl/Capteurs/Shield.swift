//  Shield.swift
//  Vigyl

import Foundation
import CryptoKit

/// Ce qu'une source de persistance rend : ce qu'elle a VU, ou le fait qu'elle n'a rien pu voir.
///
/// D5, la décision qui fonde Vigyl : « un capteur aveugle n'est jamais vert, parce qu'une absence
/// de mesure n'est pas une absence de problème. » Avant l'audit du 18 septembre 2026, les trois
/// sources qui lancent une commande rendaient une liste VIDE quand la commande échouait. Deux
/// conséquences, aucune acceptable : l'inventaire annonçait « 0 service de session » comme s'il
/// avait regardé, et les éléments déjà connus de cette source étaient comptés DISPARUS, donc
/// Vigyl annonçait de fausses disparitions sur un simple échec de `launchctl`.
nonisolated enum LecturePersistance: Sendable {
    /// La source a répondu. La liste peut être vide, et ce vide là est une mesure.
    case mesuré([ÉlémentPersistance])
    /// La source n'a pas pu être lue. Ce n'est PAS une liste vide.
    case aveugle(raison: String)
}

nonisolated enum EmplacementPersistance: String, Codable, Sendable, CaseIterable, Identifiable {
    case agentsUtilisateur      // ~/Library/LaunchAgents, neutralisable en un clic
    case agentsSystème          // /Library/LaunchAgents, racine requise
    case démons                 // /Library/LaunchDaemons, racine requise
    case élémentsOuverture      // launchctl print gui/$UID : les services tiers enregistrés dans ta session
    case élémentsOuvertureDétaillés
    case cron                   // crontab -l
    case profilsShell           // ~/.zshrc, ~/.zprofile, ~/.zshenv, ~/.bash_profile, ~/.bashrc
    case extensionsSystème      // systemextensionsctl list

    var id: String { rawValue }

    var nom: String {
        switch self {
        case .agentsUtilisateur: String(localized: "Agents de ta session", comment: "Texte affiché")
        case .agentsSystème: String(localized: "Agents système", comment: "Texte affiché")
        case .démons: String(localized: "Démons", comment: "Texte affiché")
        case .élémentsOuverture: String(localized: "Services de ta session", comment: "Texte affiché")
        case .élémentsOuvertureDétaillés: String(localized: "Éléments d'ouverture, lecture détaillée", comment: "Texte affiché")
        case .cron: String(localized: "Cron", comment: "Texte affiché")
        case .profilsShell: String(localized: "Profils de shell", comment: "Texte affiché")
        case .extensionsSystème: String(localized: "Extensions système", comment: "Texte affiché")
        }
    }

    /// Ce que Vigyl peut faire dessus, dit en face.
    var neutralisation: String {
        switch self {
        case .agentsUtilisateur: String(localized: "Désactiver en un clic, réversible", comment: "Texte de Vigyl")
        case .agentsSystème, .démons: String(localized: "Racine requise : Vigyl montre le chemin et les étapes", comment: "Texte de Vigyl")
        case .élémentsOuverture: String(localized: "Réglages Système, Ouverture. Lus par launchctl, les services Apple exclus", comment: "Texte de Vigyl")
        case .élémentsOuvertureDétaillés: String(localized: "Réglages Système, Ouverture. Lus par sfltool sur ta demande, avec autorisation d'administrateur", comment: "Texte de Vigyl")
        case .cron: String(localized: "Retirer une ligne en un clic, après une sauvegarde de la crontab entière", comment: "Texte de Vigyl")
        case .profilsShell: String(localized: "Ce qui a changé depuis le passage précédent, ligne par ligne", comment: "Texte de Vigyl")
        case .extensionsSystème: String(localized: "Réglages Système, Extensions", comment: "Texte de Vigyl")
        }
    }

    var peutNeutraliser: Bool { self == .agentsUtilisateur }

    /// CE QUI TOURNE EN ROOT, OU POUR TOUS LES COMPTES DE LA MACHINE. Voir D70.
    var àHautsDroits: Bool {
        switch self {
        case .démons, .agentsSystème, .extensionsSystème: true
        case .agentsUtilisateur, .élémentsOuverture, .élémentsOuvertureDétaillés, .cron, .profilsShell: false
        }
    }
}

// MARK: La revue de la ligne de base, D70

/// UN ÉLÉMENT À HAUTS DROITS, AVEC CE QU'IL FAUT POUR EN JUGER.
///
/// Shield dit ce qui a CHANGÉ. Il ne dit jamais ce qui était DÉJÀ LÀ et qui ne devrait pas y être :
/// tout ce qui existait le jour de la ligne de base est entré dans « connu » sans un mot, et y
/// reste pour toujours. Un Mac qui avait déjà un problème le jour de l'installation de Vigyl garde
/// ce problème en silence.
nonisolated struct ÉlémentRevu: Sendable, Identifiable {
    let élément: ÉlémentPersistance
    /// Le programme que le plist lance, premier argument seul. VIDE pour une extension système,
    /// qui n'en déclare pas : la revue montre alors le détail tel que `systemextensionsctl` l'a
    /// rendu, au lieu de prétendre vérifier un chemin qui n'existe pas.
    let programme: String
    /// Vrai quand ce programme existe encore sur le disque. Faux veut dire une entrée de démarrage
    /// qui pointe dans le vide, ce qui est au mieux un reste, au pire un emplacement réservé pour
    /// plus tard. Toujours vrai quand `programme` est vide : on n'affirme rien sur ce qu'on n'a
    /// pas mesuré (D5).
    let programmeExiste: Bool
    /// Ce que `codesign` dit du programme, tel quel. Nil quand la lecture a échoué : une signature
    /// illisible n'est pas une absence de signature, et les deux ne se confondent pas (D5).
    let signataire: String?
    /// La VRAIE date de pose, lue sur le fichier. Surtout pas `premièreVue`, qui vaut la date de la
    /// ligne de base pour tout ce qui préexistait : elle aurait dit « 5 septembre » pour un fichier
    /// posé le 10 août, et cette erreur est exactement celle qui a caché Muse.
    let déposéLe: Date?

    var id: String { élément.id }

    // MARK: Ce que la ligne VEUT DIRE, D71

    /// L'ÉDITEUR, EN CLAIR, ET IL EST MESURÉ. `codesign` rend
    /// « Developer ID Application: Docker Inc (9BNSXJN65R) » : le nom humain est DEDANS, il suffit
    /// de le sortir. Aucun dictionnaire de marques codé en dur, aucune devinette : ce nom vient de
    /// la signature du binaire, c'est-à-dire de la seule chose qu'un imposteur ne peut pas écrire
    /// lui même.
    ///
    /// Nil quand rien n'a pu être lu, et « non lue » ne vaut pas « aucune » (D5).
    var éditeur: String? {
        guard let s = signataire else { return nil }
        guard let deuxPoints = s.range(of: ": ") else { return nil }
        var nom = String(s[deuxPoints.upperBound...])
        // La parenthèse finale porte l'identifiant d'équipe, qui est du code, pas un nom.
        if let p = nom.range(of: " (", options: .backwards) { nom = String(nom[..<p.lowerBound]) }
        return nom.isEmpty ? nil : nom
    }

    /// CE QUE CETTE ENTRÉE FAIT, EN UNE PHRASE. C'est la phrase qui manquait : « démons » est un
    /// mot de système d'exploitation, « lancé en root au démarrage de ton Mac » est une phrase que
    /// n'importe qui comprend et sur laquelle on peut décider.
    var cequeÇaFait: String {
        switch élément.emplacement {
        case .démons: String(localized: "Lancé en root au démarrage de ton Mac", comment: "Texte de Vigyl")
        case .agentsSystème: String(localized: "Lancé dans la session de chaque compte de ce Mac", comment: "Texte de Vigyl")
        case .extensionsSystème: String(localized: "Extension du système, chargée par macOS", comment: "Texte de Vigyl")
        default: String(localized: "Se relance sans toi", comment: "Texte de Vigyl")
        }
    }

    /// L'ÉTAT, EN UNE PHRASE, ET SEULEMENT QUAND IL Y A QUELQUE CHOSE À DIRE. Nil veut dire « rien
    /// d'inhabituel », et une ligne sans cette phrase se lit donc comme ordinaire.
    var ceQuiCloche: String? {
        if !programme.isEmpty && !programmeExiste {
            return String(localized: "L'entrée pointe vers un programme qui n'existe plus : c'est le reste d'une désinstallation", comment: "Texte de Vigyl")
        }
        guard let signataire else {
            return programme.isEmpty ? nil : String(localized: "Signature non lue : Vigyl n'a pas pu vérifier qui a produit ce programme", comment: "Texte de Vigyl")
        }
        let code = CodeDonnée.code(signataire)
        if code == CodeDonnée.signatureAdHoc {
            return String(localized: "Signé localement, sans compte développeur Apple derrière lui", comment: "Texte de Vigyl")
        }
        if code == CodeDonnée.nonSigné || code == CodeDonnée.aucuneAutorité {
            return String(localized: "Aucune signature : rien ne dit qui a produit ce programme", comment: "Texte de Vigyl")
        }
        if code == CodeDonnée.sansÉquipe {
            return String(localized: "Aucune équipe déclarée dans la signature", comment: "Texte de Vigyl")
        }
        return nil
    }

    /// Signé par Apple, donc livré avec macOS. Ce n'est pas une garantie, c'est un classement : il
    /// n'y a rien à décider sur un démon d'Apple, et les mélanger aux autres noierait la liste.
    var estDApple: Bool {
        guard let signataire else { return false }
        return signataire.contains("Apple Mac OS Application Signing")
            || signataire.contains("Software Signing")
            || signataire.contains("Apple Code Signing Certification Authority")
    }
}

/// Un élément qui peut se relancer sans toi. La clé est son chemin ou son identifiant.
nonisolated struct ÉlémentPersistance: Codable, Sendable, Identifiable, Equatable, Hashable {
    let id: String                     // chemin du plist, identifiant BTM, ligne cron, bundle d'extension
    let emplacement: EmplacementPersistance
    let nom: String                    // label ou nom lisible
    let détail: String                 // programme, exécutable ou ligne, affiché tel quel, jamais interprété
    let empreinte: String              // SHA-256 du contenu ou de la description
    let premièreVue: Date
    var dernièreModification: Date
}

/// Ce que le scan a vu changer. Le capteur décrit, Vigyl journalise et prévient.
nonisolated struct ChangementPersistance: Sendable, Equatable {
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
    let élément: ÉlémentPersistance
    var revenu = false

    var niveau: Niveau {
        switch genre {
        case .apparu, .modifié: revenu ? .journal : .interruption   // une persistance nouvelle ou changée est nouvelle ou elle ne l'est pas (D18)
        case .disparu: .journal
        }
    }
}

/// L'inventaire persisté. Un échec de lecture n'est jamais un inventaire vide (règle 1).
nonisolated struct InventairePersistance: Codable, Sendable {
    /// VERSION DU SCHÉMA DES SOURCES. À INCRÉMENTER À CHAQUE FOIS QUE LA FORME D'UN IDENTIFIANT
    /// CHANGE, ET PAS SEULEMENT QUAND UNE SOURCE CHANGE.
    ///
    /// 2 : les éléments d'ouverture viennent de launchctl et plus de sfltool (5 septembre 2026).
    /// Un inventaire d'une version antérieure est refait en ligne de base, sinon 88 disparitions et
    /// autant d'apparitions de niveau 3 sonneraient pour un changement de source.
    ///
    /// La règle : un identifiant qui change de FORME fait disparaître tout l'ancien et apparaître
    /// tout le nouveau. C'est une migration, pas un événement, et ce champ est là pour la dire.
    /// 3 : la forme de l'identifiant des extensions système a changé le 19 septembre 2026.
    /// Incrémenté APRÈS coup, donc il n'évite pas la tempête de ce jour là ; il garantit qu'un
    /// inventaire d'avant ce changement, s'il en traîne un, soit refait en ligne de base et non
    /// comparé.
    static let versionCourante = 3
    /// La raison de la version courante, écrite au journal quand une ligne de base est refaite.
    /// À CHANGER EN MÊME TEMPS QUE `versionCourante` : le 19 septembre, le journal a annoncé
    /// « changement de source, sfltool → launchctl », qui était la raison de la version 2, pour
    /// une migration qui n'avait rien à voir. Une raison périmée est pire que pas de raison.
    static let raisonDeLaVersionCourante =
        String(localized: "Version 3 : la forme de l'identifiant des extensions système a changé (la version n'en fait plus partie).", comment: "Texte de Vigyl")
    var version: Int?
    var crééLe: Date
    var éléments: [ÉlémentPersistance]
    /// Les services de session déjà vus puis partis. Optionnel : un inventaire écrit avant le
    /// 7 octobre 2026 n'a pas cette clé, et il doit se relire tel quel.
    var déjàVus: [String]? = nil
}

actor Shield {
    static let id: CapteurID = .persistance
    static let banc = Banc(
        geste: String(localized: "Écrire un plist dans ~/Library/LaunchAgents pendant que Vigyl tourne, clavier au repos", comment: "Texte de Vigyl"),
        traceAttendue: String(localized: "Relevé de niveau 3 en moins d'une seconde, avec le label et le programme, puis un clic « désactiver » qui le met en quarantaine", comment: "Texte de Vigyl")
    )

    /// Cadence du scan complet, qui couvre les sources sans FSEvents (BTM, cron, profils, extensions).
    /// 120 secondes : sfltool et systemextensionsctl coûtent quelques dizaines de millisecondes,
    /// et une persistance qui ne passe pas par un plist est rare, deux minutes la datent assez.
    static let cadenceScan: TimeInterval = 120

    let dossier: URL
    private let horloge: any Horloge
    private let fichierInventaire: URL
    private(set) var inventaire: InventairePersistance?
    private var surveillant: SurveillantFichiers?

    static let dossiersSurveillés = [
        NSHomeDirectory() + "/Library/LaunchAgents",
        "/Library/LaunchAgents",
        "/Library/LaunchDaemons",
    ]
    static let profils = [".zshrc", ".zprofile", ".zshenv", ".bash_profile", ".bashrc"].map { NSHomeDirectory() + "/" + $0 }

    init(dossier: URL, horloge: any Horloge) {
        self.dossier = dossier
        self.horloge = horloge
        fichierInventaire = dossier.appendingPathComponent("inventaire.json")
    }

    // MARK: Cycle de vie

    /// Charge l'inventaire. Premier lancement : tout ce qui existe est la ligne de base, aucun changement.
    /// Fichier présent mais illisible : on jette, Shield est aveugle, on n'écrase rien.
    func charge() throws {
        try FileManager.default.createDirectory(at: dossier, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        chargeLesReconnues()
        guard FileManager.default.fileExists(atPath: fichierInventaire.path) else {
            inventaire = nil
            return
        }
        let d = JSONDecoder(); d.dateDecodingStrategy = .millisecondsSince1970
        do { inventaire = try d.decode(InventairePersistance.self, from: Data(contentsOf: fichierInventaire)) }
        catch { throw ErreurJournal.lecture(chemin: fichierInventaire.lastPathComponent, détail: String(describing: error)) }
        if (inventaire?.version ?? 1) < InventairePersistance.versionCourante {
            inventaireRefait = true
            inventaire = nil
        }
    }

    // MARK: La revue, D70

    private(set) var reconnues: Set<String> = []
    private var fichierReconnues: URL { dossier.appendingPathComponent("reconnues.json") }

    func chargeLesReconnues() {
        guard let d = try? Data(contentsOf: fichierReconnues),
              let l = try? JSONDecoder().decode([String].self, from: d) else { return }
        reconnues = Set(l)
    }

    /// « C'est moi » : l'élément sort de la revue. Il RESTE dans l'inventaire et dans le journal,
    /// et un changement futur le fera sonner comme n'importe quel autre. Reconnaître n'est pas
    /// ignorer.
    func reconnaît(_ id: String) {
        reconnues.insert(id)
        do { try Coffre.remplacer(try JSONEncoder().encode(Array(reconnues).sorted()), à: fichierReconnues) }
        catch { échecsDeRevue.append(String(localized: "revue : \(error.localizedDescription)", comment: "Texte de Vigyl")) }
    }

    private(set) var échecsDeRevue: [String] = []

    /// La revue des éléments à hauts droits pas encore reconnus. Lit la vraie date du fichier et
    /// la signature du programme lancé.
    func revue() async -> [ÉlémentRevu] {
        guard let inv = inventaire else { return [] }
        var résultat: [ÉlémentRevu] = []
        for e in inv.éléments where e.emplacement.àHautsDroits && !reconnues.contains(e.id) {
            // Une fonctionnalité écrite pour éviter des angles morts n'a pas le droit de fabriquer
            // des alarmes fausses : elles coûtent la confiance dans toutes les autres.
            var programme = ""
            var existe = true
            var signataire: String?
            switch e.emplacement {
            case .démons, .agentsSystème:
                let codeDuDétail = CodeDonnée.code(e.détail)
                let sansChemin = codeDuDétail == CodeDonnée.sansProgramme || codeDuDétail == CodeDonnée.plistIndécodable
                // Le premier argument seul : `ProgramArguments` porte souvent des options derrière.
                // Le programme, espaces compris : voir `ProgrammeDéclaré`.
                let déclaré = sansChemin ? nil : ProgrammeDéclaré.chemin(dans: e.détail)
                programme = déclaré?.chemin ?? (sansChemin ? "" : String(e.détail.split(separator: " ").first ?? ""))
                existe = programme.isEmpty || (déclaré?.existe ?? FileManager.default.fileExists(atPath: programme))
                if existe, let cs = try? await Commande.lance("/usr/bin/codesign",
                                                              ["-dv", "--verbose=2", programme], délaiMaximal: 10) {
                    signataire = cs.sortie.split(separator: "\n")
                        .first { $0.hasPrefix("Authority=") }
                        .map { String($0.replacingOccurrences(of: "Authority=", with: "")) }
                    // Pas d'autorité du tout : signature ad hoc, ou binaire non signé. Les deux se
                    // disent, et ils ne se confondent pas avec « je n'ai pas su lire ».
                    if signataire == nil {
                        signataire = cs.sortie.contains("adhoc") ? CodeDonnée.signatureAdHoc
                            : (cs.code == 0 ? CodeDonnée.aucuneAutorité : CodeDonnée.nonSigné)
                    }
                }
            case .extensionsSystème:
                // AUCUN `codesign` ICI, ET C'EST MIEUX QUE ÇA. `systemextensionsctl` a DÉJÀ rendu
                // l'identifiant d'équipe, premier champ du détail : la mesure existe, il suffit de
                // ne pas la jeter. Une extension système n'a pas de chemin de programme déclaré, et
                // prétendre en vérifier un serait inventer.
                let champs = e.détail.split(separator: "·").map { $0.trimmingCharacters(in: .whitespaces) }
                signataire = champs.first.map { $0.isEmpty ? CodeDonnée.sansÉquipe : "équipe \($0)" }
            default:
                break
            }
            let attributs = try? FileManager.default.attributesOfItem(atPath: e.id)
            résultat.append(ÉlémentRevu(élément: e, programme: programme, programmeExiste: existe,
                                        signataire: signataire,
                                        déposéLe: attributs?[.creationDate] as? Date
                                            ?? attributs?[.modificationDate] as? Date))
        }
        return résultat.sorted { a, b in
            if a.estDApple != b.estDApple { return !a.estDApple }
            return (a.déposéLe ?? .distantPast) > (b.déposéLe ?? .distantPast)
        }
    }

    /// Vrai quand l'inventaire chargé était d'une version antérieure et a été refait en ligne de base.
    private(set) var inventaireRefait = false
    /// Les sources qui n'ont pas pu être lues lors du DERNIER scan, avec leur raison. Vide quand
    /// tout a été mesuré. C'est ce que D5 exige de dire plutôt que de peindre en vert.
    private(set) var aveugles: [String] = []
    /// Les mêmes, par emplacement : la rubrique n'écrit pas « Rien » pour une source qu'elle n'a pas lue.
    private(set) var emplacementsNonLus: Set<EmplacementPersistance> = []
    var détaillésLus: Bool { lectureDétaillée != nil }

    func surveille(_ gestionnaire: @escaping @Sendable ([String]) -> Void) throws {
        let s = SurveillantFichiers(chemins: Self.dossiersSurveillés, gestionnaire: gestionnaire)
        try s.démarre()
        surveillant = s
    }

    // MARK: Scan et comparaison

    /// Scanne tout, compare à l'inventaire, persiste le nouvel inventaire, rend les changements.
    /// Préfixe des identifiants de la source détaillée, pour la reconnaître dans l'inventaire.
    static let préfixeDétaillé = "btm:"

    /// La dernière lecture détaillée de la session, gardée pour ne pas relancer sfltool (une boîte par appel).
    private var lectureDétaillée: [ÉlémentPersistance]?

    /// Lance sfltool une fois, macOS demandera l'autorisation d'administrateur. Rend ce qu'il a vu, ou jette.
    func litLesÉlémentsDétaillés() async throws -> Int {
        let éléments = try await élémentsOuvertureDétaillés()
        lectureDétaillée = éléments
        return éléments.count
    }

    /// UN SCAN À LA FOIS. `scanneSeul` attend launchctl, crontab et systemextensionsctl : un acteur
    /// laisse entrer un second appel pendant ces attentes. Deux scans croisés (la cadence et un
    /// fichier touché) comparaient alors au même inventaire, et annonçaient deux fois la même chose
    /// ou un « disparu » suivi d'un « apparu ».
    func scanne() async throws -> [ChangementPersistance] {
        let précédent = dernierScan
        let ceScan = Task { _ = try? await précédent?.value; return try await scanneSeul() }
        dernierScan = ceScan
        return try await ceScan.value
    }
    private var dernierScan: Task<[ChangementPersistance], Error>?

    private func scanneSeul() async throws -> [ChangementPersistance] {
        let maintenant = horloge.maintenant()
        var courant: [String: ÉlémentPersistance] = [:]
        // D5 : une source qui n'a pas pu lire ne rend pas une liste vide, elle se déclare aveugle.
        // Ses anciens éléments sont alors CONSERVÉS tels quels, ni comparés ni annoncés disparus,
        // exactement comme la lecture détaillée quand elle est inactive. Sans cette garde, un
        // échec de launchctl aurait fait annoncer la disparition de tous les services de session.
        var aveuglesVus: [(emplacement: EmplacementPersistance, raison: String)] = []
        func encaisse(_ lecture: LecturePersistance, _ emplacement: EmplacementPersistance) -> [ÉlémentPersistance] {
            switch lecture {
            case .mesuré(let éléments):
                return éléments
            case .aveugle(let raison):
                aveuglesVus.append((emplacement, raison))
                return []
            }
        }
        let sources = try plists()
            + encaisse(await élémentsOuverture(), .élémentsOuverture)
            + encaisse(await cron(), .cron)
            + profilsShell()
            + encaisse(await extensionsSystème(), .extensionsSystème)
        for e in sources { courant[e.id] = e }
        aveugles = aveuglesVus.map { "\($0.emplacement.nom) : \($0.raison)" }
        let emplacementsAveugles = Set(aveuglesVus.map(\.emplacement))
        emplacementsNonLus = emplacementsAveugles
        // La source détaillée n'entre que si une lecture existe dans cette session. Sinon ses anciens
        // éléments sont gardés tels quels dans l'inventaire, ni disparus ni comparés.
        let détailléeActive = lectureDétaillée != nil
        for e in lectureDétaillée ?? [] { courant[e.id] = e }

        guard var inv = inventaire else {
            // Ligne de base : ce qui est là aujourd'hui est connu, daté d'aujourd'hui.
            let base = InventairePersistance(version: InventairePersistance.versionCourante, crééLe: maintenant, éléments: courant.values.map {
                ÉlémentPersistance(id: $0.id, emplacement: $0.emplacement, nom: $0.nom, détail: $0.détail, empreinte: $0.empreinte, premièreVue: maintenant, dernièreModification: maintenant)
            }.sorted { $0.id < $1.id })
            try persiste(base)
            return []
        }

        var changements: [ChangementPersistance] = []
        var ancien = Dictionary(inv.éléments.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        var déjàVus = Set(inv.déjàVus ?? [])
        // Première lecture détaillée de l'histoire de cet inventaire : ses éléments sont une ligne de base, pas des apparitions.
        let détailléeInédite = détailléeActive && !ancien.keys.contains { $0.hasPrefix(Self.préfixeDétaillé) }
        var conservés: [ÉlémentPersistance] = []
        if !détailléeActive {
            for (id, e) in ancien where id.hasPrefix(Self.préfixeDétaillé) { conservés.append(e); ancien.removeValue(forKey: id) }
        }
        // Même traitement pour une source aveugle : ce qu'elle connaissait reste dans l'inventaire,
        // et n'est pas annoncé disparu.
        for (id, e) in ancien where emplacementsAveugles.contains(e.emplacement) {
            conservés.append(e)
            ancien.removeValue(forKey: id)
        }
        for (id, e) in courant {
            if let vieux = ancien.removeValue(forKey: id) {
                if vieux.empreinte != e.empreinte, !Self.estÀVigyl(e) {
                    let m = ÉlémentPersistance(id: id, emplacement: e.emplacement, nom: e.nom, détail: e.détail, empreinte: e.empreinte, premièreVue: vieux.premièreVue, dernièreModification: maintenant)
                    changements.append(.init(genre: .modifié, élément: m))
                    courant[id] = m
                } else {
                    courant[id] = ÉlémentPersistance(id: id, emplacement: vieux.emplacement, nom: Self.estÀVigyl(e) ? e.nom : vieux.nom, détail: e.détail, empreinte: Self.estÀVigyl(e) ? e.empreinte : vieux.empreinte, premièreVue: vieux.premièreVue, dernièreModification: vieux.dernièreModification)
                }
            } else {
                let n = ÉlémentPersistance(id: id, emplacement: e.emplacement, nom: e.nom, détail: e.détail, empreinte: e.empreinte, premièreVue: maintenant, dernièreModification: maintenant)
                let revenu = n.emplacement == .élémentsOuverture && déjàVus.contains(id)
                if !(détailléeInédite && id.hasPrefix(Self.préfixeDétaillé)) { changements.append(.init(genre: .apparu, élément: n, revenu: revenu)) }
                courant[id] = n
            }
        }
        for (_, disparu) in ancien {
            changements.append(.init(genre: .disparu, élément: disparu))
            if disparu.emplacement == .élémentsOuverture { déjàVus.insert(disparu.id) }
        }

        inv.éléments = (courant.values + conservés).sorted { $0.id < $1.id }
        inv.déjàVus = déjàVus.isEmpty ? nil : déjàVus.sorted()
        try persiste(inv)
        return changements
    }

    private static func estÀVigyl(_ e: ÉlémentPersistance) -> Bool {
        e.emplacement == .extensionsSystème && e.id.hasPrefix("sysext:com.emm.Vigyl.") && e.détail.hasPrefix("4YP5DUU8MU · ")
    }

    private func persiste(_ inv: InventairePersistance) throws {
        let e = JSONEncoder(); e.outputFormatting = [.prettyPrinted, .sortedKeys]; e.dateEncodingStrategy = .millisecondsSince1970
        try Coffre.remplacer(try e.encode(inv), à: fichierInventaire)
        inventaire = inv
    }

    // MARK: Les sources

    private func plists() throws -> [ÉlémentPersistance] {
        var résultat: [ÉlémentPersistance] = []
        let maintenant = horloge.maintenant()
        for (dossier, emplacement) in zip(Self.dossiersSurveillés, [EmplacementPersistance.agentsUtilisateur, .agentsSystème, .démons]) {
            guard let noms = try? FileManager.default.contentsOfDirectory(atPath: dossier) else { continue }  // dossier absent : rien à lister, ce n'est pas un échec
            for nom in noms where nom.hasSuffix(".plist") {
                let chemin = dossier + "/" + nom
                let données: Data
                do { données = try Data(contentsOf: URL(fileURLWithPath: chemin)) }
                catch { résultat.append(.init(id: chemin, emplacement: emplacement, nom: nom, détail: String(localized: "illisible : \(error.localizedDescription)", comment: "Texte de Vigyl"), empreinte: "illisible", premièreVue: maintenant, dernièreModification: maintenant)); continue }
                let (label, programme) = Self.décrit(plist: données)
                résultat.append(.init(id: chemin, emplacement: emplacement, nom: label ?? nom, détail: programme,
                                      empreinte: Journal.empreinte(données), premièreVue: maintenant, dernièreModification: maintenant))
            }
        }
        return résultat
    }

    /// Décodeur système, affiché tel quel, jamais interprété.
    static func décrit(plist données: Data) -> (label: String?, programme: String) {
        guard let dict = (try? PropertyListSerialization.propertyList(from: données, format: nil)) as? [String: Any] else {
            return (nil, CodeDonnée.plistIndécodable)
        }
        let label = dict["Label"] as? String
        if let args = dict["ProgramArguments"] as? [String] { return (label, args.joined(separator: " ")) }
        if let prog = dict["Program"] as? String { return (label, prog) }
        return (label, CodeDonnée.sansProgramme)
    }

    /// M2 : launchctl print gui/$UID liste tout ce que launchd tient dans ta session, quel que soit
    /// l'emplacement du plist, sans sudo et sans boîte. On garde les labels tiers : les services Apple
    /// sont exclus (ils sont des centaines et appartiennent au système), et les entrées « application.* »
    /// aussi, ce sont les apps ouvertes à l'instant, pas des persistances.
    private func élémentsOuverture() async -> LecturePersistance {
        guard let r = try? await Commande.lance("/bin/launchctl", ["print", "gui/\(getuid())"]) else {
            return .aveugle(raison: String(localized: "launchctl n'a pas pu être lancé", comment: "Texte de Vigyl"))
        }
        guard r.code == 0 else {
            return .aveugle(raison: String(localized: "launchctl print gui/\(getuid()) a rendu le code \(r.code)", comment: "Texte de Vigyl"))
        }
        let maintenant = horloge.maintenant()
        // La section « services = { ... } » : une ligne par service, « pid  état  label ».
        guard let début = r.sortie.range(of: "services = {"), let fin = r.sortie.range(of: "}", range: début.upperBound..<r.sortie.endIndex) else {
            // launchctl a répondu mais sa sortie n'a pas la forme attendue : c'est un désaccord de
            // format avec le système, pas une absence de service. Il doit se voir.
            return .aveugle(raison: String(localized: "la sortie de launchctl ne contient pas de section « services = { } »", comment: "Texte de Vigyl"))
        }
        var résultat: [ÉlémentPersistance] = []
        for ligne in r.sortie[début.upperBound..<fin.lowerBound].split(separator: "\n") {
            let colonnes = ligne.split(separator: /\s+/).map(String.init)
            guard colonnes.count >= 3, let label = colonnes.last else { continue }
            guard !label.hasPrefix("com.apple."), !label.hasPrefix("application.") else { continue }
            let description = String(localized: "pid \(colonnes[0]), état \(colonnes[1])", comment: "Texte de Vigyl")
            résultat.append(.init(id: "launchd:" + label, emplacement: .élémentsOuverture, nom: label, détail: description,
                                  // L'empreinte porte le label seul : un pid qui change au redémarrage n'est pas une modification.
                                  empreinte: Journal.empreinte(Data(label.utf8)), premièreVue: maintenant, dernièreModification: maintenant))
        }
        return .mesuré(résultat)
    }

    /// sfltool dumpbtm : la disposition (autorisé, désactivé), le développeur, les éléments pas encore chargés.
    /// Chaque appel déclenche une autorisation d'administrateur : jamais appelé par le scan périodique.
    private func élémentsOuvertureDétaillés() async throws -> [ÉlémentPersistance] {
        let r = try await Commande.lance("/usr/bin/sfltool", ["dumpbtm"])
        guard r.code == 0 else { throw ErreurJournal.lecture(chemin: String(localized: "sfltool dumpbtm", comment: "Texte de Vigyl"), détail: String(localized: "code \(r.code), sans doute autorisation refusée", comment: "Texte de Vigyl")) }
        let maintenant = horloge.maintenant()
        var résultat: [ÉlémentPersistance] = []
        for bloc in r.sortie.components(separatedBy: "\n #") {
            func champ(_ clé: String) -> String? {
                bloc.split(separator: "\n").first { $0.trimmingCharacters(in: .whitespaces).hasPrefix(clé + ":") }
                    .map { String($0.split(separator: ":", maxSplits: 1).last ?? "").trimmingCharacters(in: .whitespaces) }
            }
            guard let identifiant = champ("Identifier"), identifiant != "Unknown Developer" else { continue }
            let exécutable = champ("Executable Path") ?? champ("URL") ?? ""
            guard !exécutable.isEmpty, exécutable != "(null)" else { continue }
            let nom = champ("Name").flatMap { $0 == "(null)" ? nil : $0 } ?? identifiant
            let description = "\(champ("Type") ?? "") · \(champ("Disposition") ?? "") · \(exécutable)"
            résultat.append(.init(id: Self.préfixeDétaillé + identifiant, emplacement: .élémentsOuvertureDétaillés, nom: nom, détail: description,
                                  empreinte: Journal.empreinte(Data(description.utf8)), premièreVue: maintenant, dernièreModification: maintenant))
        }
        return résultat
    }

    private func cron() async -> LecturePersistance {
        guard let r = try? await Commande.lance("/usr/bin/crontab", ["-l"]) else {
            return .aveugle(raison: String(localized: "crontab n'a pas pu être lancé", comment: "Texte de Vigyl"))
        }
        // Une crontab VIDE fait sortir crontab avec un code non nul et le message « no crontab
        // for … ». C'est une mesure, pas un échec, et les confondre rendait Vigyl aveugle sur le
        // cas le plus courant. `hypothèse` sur le texte exact du message, qui peut varier avec la
        // langue du système : la garde porte sur « crontab » ET sur l'absence de toute ligne utile.
        if r.code != 0 {
            let sortie = r.sortieNettoyée.lowercased()
            guard sortie.contains("no crontab") || sortie.isEmpty else {
                return .aveugle(raison: String(localized: "crontab -l a rendu le code \(r.code) : \(r.sortieNettoyée)", comment: "Texte de Vigyl"))
            }
            return .mesuré([])
        }
        let maintenant = horloge.maintenant()
        let lignes: [ÉlémentPersistance] = r.sortie.split(separator: "\n").map(String.init)
            .filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty && !$0.hasPrefix("#") }
            .map { ligne in
                ÉlémentPersistance(id: "cron:" + Journal.empreinte(Data(ligne.utf8)).prefix(16), emplacement: .cron,
                                   nom: String(localized: "Ligne cron", comment: "Texte de Vigyl"), détail: ligne, empreinte: Journal.empreinte(Data(ligne.utf8)),
                                   premièreVue: maintenant, dernièreModification: maintenant)
            }
        return .mesuré(lignes)
    }

    private func profilsShell() -> [ÉlémentPersistance] {
        let maintenant = horloge.maintenant()
        return Self.profils.compactMap { chemin in
            guard let d = try? Data(contentsOf: URL(fileURLWithPath: chemin)) else { return nil }   // absent : pas de profil, pas un échec
            retiensLaDifférence(chemin, d, maintenant)
            return .init(id: chemin, emplacement: .profilsShell, nom: (chemin as NSString).lastPathComponent, détail: String(localized: "\(d.count) octets", comment: "Taille d'un profil de shell"),
                         empreinte: Journal.empreinte(d), premièreVue: maintenant, dernièreModification: maintenant)
        }
    }

    // MARK: Profils de shell : ce qui a changé

    private var dossierProfils: URL { dossier.appendingPathComponent("profils", isDirectory: true) }

    private func retiensLaDifférence(_ chemin: String, _ d: Data, _ maintenant: Date) {
        let nom = (chemin as NSString).lastPathComponent
        let copie = dossierProfils.appendingPathComponent(nom + ".copie")
        let fichierDifférence = dossierProfils.appendingPathComponent(nom + ".difference")
        do {
            try FileManager.default.createDirectory(at: dossierProfils, withIntermediateDirectories: true)
            guard let avant = try? Data(contentsOf: copie) else {
                try écrisPrivé(d, copie)   // premier passage : la copie devient la référence
                return
            }
            guard avant != d else { return }
            let texte = DifférenceDeLignes.texte(avant: String(decoding: avant, as: UTF8.self),
                                                 après: String(decoding: d, as: UTF8.self))
            let entête = String(localized: "Changé entre deux passages de Vigyl, vu le \(maintenant.formatted(date: .abbreviated, time: .standard))\n", comment: "Texte de Vigyl")
            try écrisPrivé(Data((entête + texte).utf8), fichierDifférence)
            try écrisPrivé(d, copie)
        } catch {
            // Une copie qui ne s'écrit pas ne rend pas Shield aveugle : le changement reste vu par
            // son empreinte, seul le détail manquera.
        }
    }

    private func écrisPrivé(_ d: Data, _ url: URL) throws {
        try d.write(to: url, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }

    /// La dernière différence retenue pour un profil, ou nil s'il n'a pas changé depuis que Vigyl
    /// en garde une copie.
    func différence(duProfil chemin: String) -> String? {
        let url = dossierProfils.appendingPathComponent((chemin as NSString).lastPathComponent + ".difference")
        return (try? Data(contentsOf: url)).map { String(decoding: $0, as: UTF8.self) }
    }

    // MARK: Cron : retirer une ligne

    nonisolated enum ErreurCron: Error, LocalizedError {
        case ligneIntrouvable
        case lecture(String)
        case écriture(String)
        var errorDescription: String? {
            switch self {
            case .ligneIntrouvable: String(localized: "la ligne n'est plus dans la crontab, elle a changé depuis la lecture", comment: "Texte de Vigyl")
            case .lecture(let s): String(localized: "crontab -l a échoué : \(s)", comment: "Texte de Vigyl")
            case .écriture(let s): String(localized: "crontab a refusé la nouvelle table : \(s)", comment: "Texte de Vigyl")
            }
        }
    }

    private var dossierCron: URL { dossier.appendingPathComponent("cron", isDirectory: true) }

    func retireLigneCron(_ ligne: String) async throws -> URL {
        let r = try await Commande.lance("/usr/bin/crontab", ["-l"])
        guard r.code == 0 else { throw ErreurCron.lecture(r.sortieNettoyée) }
        var lignes = r.sortie.components(separatedBy: "\n")
        guard let i = lignes.firstIndex(of: ligne) else { throw ErreurCron.ligneIntrouvable }
        try FileManager.default.createDirectory(at: dossierCron, withIntermediateDirectories: true)
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd-HHmmss"; f.locale = Locale(identifier: "en_US_POSIX")
        let sauvegarde = dossierCron.appendingPathComponent("crontab-\(f.string(from: horloge.maintenant())).txt")
        try écrisPrivé(Data(r.sortie.utf8), sauvegarde)
        lignes.remove(at: i)
        var texte = lignes.joined(separator: "\n")
        if !texte.hasSuffix("\n") { texte += "\n" }
        let neuve = dossierCron.appendingPathComponent("crontab-neuve.txt")
        try écrisPrivé(Data(texte.utf8), neuve)
        defer { try? FileManager.default.removeItem(at: neuve) }
        let w = try await Commande.lance("/usr/bin/crontab", [neuve.path])
        guard w.code == 0 else { throw ErreurCron.écriture(w.sortieNettoyée) }
        return sauvegarde
    }

    /// Remet une crontab sauvegardée par `retireLigneCron`, telle quelle.
    func remetLaCrontab(_ sauvegarde: URL) async throws {
        let w = try await Commande.lance("/usr/bin/crontab", [sauvegarde.path])
        guard w.code == 0 else { throw ErreurCron.écriture(w.sortieNettoyée) }
    }

    private func extensionsSystème() async -> LecturePersistance {
        guard let r = try? await Commande.lance("/usr/bin/systemextensionsctl", ["list"]) else {
            return .aveugle(raison: String(localized: "systemextensionsctl n'a pas pu être lancé", comment: "Texte de Vigyl"))
        }
        guard r.code == 0 else {
            return .aveugle(raison: String(localized: "systemextensionsctl list a rendu le code \(r.code)", comment: "Texte de Vigyl"))
        }
        let maintenant = horloge.maintenant()

        // DÉFAUT 2 : les versions en attente de désinstallation étaient comptées comme des
        // persistances vivantes. Elles ne tournent pas, macOS les a déjà marquées, et elles
        // partent au prochain redémarrage. Elles sont écartées de l'inventaire, mais PAS CACHÉES :
        // leur nombre est écrit dans le détail de l'extension active, parce qu'un fait retiré de
        // l'écran sans être dit est un fait perdu.
        //
        // Forme : « *\t*\tTEAMID\tbundle (version)\tnom\t[état] »
        struct LigneSysext { let équipe: String; let paquet: String; let nom: String; let état: String }
        let lignes: [LigneSysext] = r.sortie.split(separator: "\n").compactMap { ligne in
            let colonnes = ligne.split(separator: "\t", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
            guard colonnes.count >= 5, colonnes[0] == "*" || colonnes[0].isEmpty, colonnes[2].count >= 8, !colonnes[2].contains(" ") else { return nil }
            let paquet = String(colonnes[3].split(separator: " ").first ?? Substring(colonnes[3]))
            return LigneSysext(équipe: colonnes[2], paquet: paquet, nom: colonnes[4],
                               état: colonnes.count > 5 ? colonnes[5] : "")
        }

        /// Une version qui part au prochain redémarrage n'est pas une persistance : elle ne tourne
        /// pas, et l'état le dit en toutes lettres.
        func partAuRedémarrage(_ état: String) -> Bool {
            état.localizedCaseInsensitiveContains("waiting to uninstall")
        }

        var restantesPar: [String: Int] = [:]
        for l in lignes where partAuRedémarrage(l.état) { restantesPar[l.paquet, default: 0] += 1 }

        var vues = Set<String>()
        var éléments: [ÉlémentPersistance] = []
        for l in lignes where !partAuRedémarrage(l.état) {
            // Un paquet peut apparaître deux fois en état vivant pendant un remplacement : une
            // seule ligne, sinon le dédoublonnage de l'inventaire s'en chargerait en silence.
            guard vues.insert(l.paquet).inserted else { continue }
            // PENDANT UN REMPLACEMENT, macOS écrit « - » à la place du nom et « validating by category » : un passage d'une
            // seconde, pas un état. Le nom vient alors de la version d'avant, et l'état attendu est celui d'une extension en marche.
            let enPassage = l.état.localizedCaseInsensitiveContains("validating") || l.état.localizedCaseInsensitiveContains("activating") || l.état.localizedCaseInsensitiveContains("realizing")
            let nom = l.nom == "-" || l.nom.isEmpty ? lignes.first { $0.paquet == l.paquet && $0.nom != "-" && !$0.nom.isEmpty }?.nom ?? l.paquet : l.nom
            var description = "\(l.équipe) · \(l.paquet) · \(nom) \(enPassage ? "[activated enabled]" : l.état)"
            // L'EMPREINTE PORTE SUR L'EXTENSION, PAS SUR SES RESTES. Journal du 23 septembre 2026,
            // 11:17 : « Changed: Narc in System extensions … 10 old versions waiting for the next
            // restart ». Chaque installation de Vigyl ajoute une ancienne version en attente, donc
            // le compte bougeait, donc l'empreinte, donc Défenses criait « modifié » à chaque
            // lancement pour l'extension de Vigyl elle même. Et la phrase étant traduite, changer
            // de langue aurait suffi à « modifier » l'élément. Le compte reste AFFICHÉ, il ne
            // décide plus rien.
            let empreinte = Journal.empreinte(Data(description.utf8))
            if let n = restantesPar[l.paquet], n > 0 {
                description += String(localized: " · \(n) anciennes versions en attente du prochain redémarrage", comment: "Accordé au pluriel par le catalogue")
            }
            éléments.append(ÉlémentPersistance(
                id: "sysext:" + l.paquet, emplacement: .extensionsSystème, nom: nom,
                détail: description, empreinte: empreinte,
                premièreVue: maintenant, dernièreModification: maintenant))
        }

        // Shield n'a pas de canal de trace : le fait est donc porté par le DÉTAIL de l'élément
        // actif, ci dessus, qui est affiché dans la rubrique et part au journal chaîné avec lui.
        // Un fait retiré de l'écran sans être dit ailleurs est un fait perdu.
        return .mesuré(éléments)
    }
}

/// LE PROGRAMME D'UNE LIGNE `ProgramArguments`, QUAND SON CHEMIN CONTIENT DES ESPACES.
///
/// Le détail n'est pas redécoupé à la source : il sert d'empreinte à l'inventaire, et le changer
/// ferait sonner les cinquante éléments de démarrage comme modifiés. On cherche donc le plus
/// long préfixe, coupé à un espace, qui est un FICHIER sur le disque (un dossier ne compte pas :
/// « /Library/Application Support » existe, et n'est pas un programme).
nonisolated enum ProgrammeDéclaré {
    /// `existe` faux : aucun préfixe n'est un fichier. Le chemin rendu est alors le premier mot,
    /// seul repère possible, puisque rien ne dit où finit un chemin absent.
    static func chemin(dans détail: String) -> (chemin: String, existe: Bool)? {
        guard détail.hasPrefix("/") else { return nil }
        let mots = détail.split(separator: " ", omittingEmptySubsequences: false).map(String.init)
        var candidat = ""
        var trouvé: String?
        for (i, mot) in mots.enumerated() {
            candidat = i == 0 ? mot : candidat + " " + mot
            var dossier: ObjCBool = false
            if FileManager.default.fileExists(atPath: candidat, isDirectory: &dossier), !dossier.boolValue {
                trouvé = candidat
            }
        }
        if let trouvé { return (trouvé, true) }
        return (mots.first ?? détail, false)
    }
}



/// UNE DIFFÉRENCE LIGNE À LIGNE, par la plus longue sous suite commune. Les profils de shell font
/// quelques centaines de lignes : le tableau de 2 000 × 2 000 cases, 4 millions d'entiers, est la
/// borne au delà de laquelle on ne compare plus que ce qui est apparu et disparu, sans l'ordre.
nonisolated enum DifférenceDeLignes {
    static let cellulesMaximum = 4_000_000

    static func texte(avant: String, après: String) -> String {
        let a = avant.components(separatedBy: "\n"), b = après.components(separatedBy: "\n")
        guard a.count * b.count <= cellulesMaximum else {
            let ensembleA = Set(a), ensembleB = Set(b)
            return (a.filter { !ensembleB.contains($0) }.map { "- " + $0 }
                    + b.filter { !ensembleA.contains($0) }.map { "+ " + $0 }).joined(separator: "\n")
        }
        // Longueurs de la plus longue sous suite commune, de la fin vers le début.
        var t = Array(repeating: Array(repeating: 0, count: b.count + 1), count: a.count + 1)
        for i in stride(from: a.count - 1, through: 0, by: -1) {
            for j in stride(from: b.count - 1, through: 0, by: -1) {
                t[i][j] = a[i] == b[j] ? t[i + 1][j + 1] + 1 : max(t[i + 1][j], t[i][j + 1])
            }
        }
        // Seules les lignes qui changent sont écrites, avec leur numéro dans la nouvelle version :
        // un profil entier recopié noierait la ligne ajoutée.
        var lignes: [String] = []
        var i = 0, j = 0
        while i < a.count || j < b.count {
            if i < a.count, j < b.count, a[i] == b[j] { i += 1; j += 1 }
            else if j < b.count, i == a.count || t[i][j + 1] >= t[i + 1][j] { lignes.append("+ \(j + 1)  " + b[j]); j += 1 }
            else { lignes.append("- \(i + 1)  " + a[i]); i += 1 }
        }
        return lignes.joined(separator: "\n")
    }
}
