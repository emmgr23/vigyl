//  CapteurAnalyse.swift
//  Vigyl
//
//  Capteur 7 : les règles d'Apple passées sur ce qui peut s'exécuter.
//
//  LE MOTEUR EST DANS VIGYL depuis le 23 septembre 2026 (D100, voir MoteurEmbarque.swift) : YARA-X
//  lié en statique, construit en Pulley, sans aucun entitlement de mémoire exécutable. Le binaire
//  `yr` de Homebrew, instrument des mesures M10 et M11, n'est plus utilisé par le capteur.
//
//  CE QUE « AVEUGLE » VEUT DIRE ICI : les règles d'Apple illisibles, ou leur compilation en échec.
//  Plus jamais « un programme tiers absent de la machine », puisqu'il n'y en a plus.

import Foundation

/// Ce qu'un moteur de règles doit savoir faire. Le protocole existe pour que le remplacement du
/// binaire par la bibliothèque statique ne touche RIEN d'autre que la classe qui l'implémente.
nonisolated protocol MoteurRègles: Sendable {
    /// Compile les règles et rend leur état. Jette si le moteur n'est pas disponible.
    func prépare() async throws -> ÉtatRègles
    /// Rend les NOMS des règles déclenchées. Une liste vide veut dire « aucune règle n'a réagi »,
    /// jamais « ce fichier est sain » : ce sont deux phrases différentes et Vigyl dit la première.
    func analyse(_ chemin: String) async throws -> [String]
    /// Passe des règles d'essai sur un fichier d'essai et rend les noms qui ont réagi. Prouve la
    /// branche positive du moteur, que les fichiers ordinaires ne montrent jamais.
    func autotest() async throws -> [String]
}

extension MoteurRègles {
    /// Un moteur qui ne sait pas se tester le DIT : rendre une liste vide passerait pour « la
    /// règle d'essai n'a pas réagi », ce qui serait un autre résultat.
    func autotest() async throws -> [String] {
        throw ErreurAnalyse.analyseÉchouée(code: -1, sortie: String(localized: "autotest non disponible pour ce moteur", comment: "Erreur du capteur 7"))
    }
}

/// Une famille de règles d'Apple, telle qu'elle se lit dans le NOM des règles. Apple ne publie
/// aucune liste de familles : le nom de chaque règle est la seule source, et il est sur le disque.
nonisolated struct FamilleRègles: Sendable, Equatable, Identifiable {
    var id: String { nom }
    let nom: String       // « Adload », lisible, tiré du nom de la règle et jamais traduit
    let règles: Int
}

nonisolated struct ÉtatRègles: Sendable, Equatable {
    static func == (a: ÉtatRègles, b: ÉtatRègles) -> Bool {
        a.versionXProtect == b.versionXProtect && a.octetsCompilés == b.octetsCompilés
            && a.compiléLe == b.compiléLe
    }

    /// nil quand la commande n'a pas rendu une version reconnaissable. Le capteur le DIT alors,
    /// il n'invente pas un numéro.
    let versionXProtect: VersionXProtect?
    let fichiers: [String]
    let octetsCompilés: Int
    /// Comptées dans les fichiers d'Apple à chaque compilation, JAMAIS figées dans le code : Apple
    /// change ce nombre à chaque mise à jour, et un chiffre en dur finirait par mentir.
    ///
    /// `règles` vaut nil quand le fichier n'a PAS PU être relu pour compter. D5, audit du
    /// 18 septembre 2026 : jusque là un fichier illisible comptait zéro règle, et le total
    /// affiché baissait sans un mot. Un capteur qui ne peut pas mesurer le dit.
    let règlesParFichier: [(fichier: String, règles: Int?)]
    /// La somme de ce qui a PU être compté. À lire avec `fichiersNonComptés`, qui dit ce qui
    /// manque : ce total est un minimum, jamais une vérité complète quand la liste n'est pas vide.
    var règlesTotales: Int { règlesParFichier.reduce(0) { $0 + ($1.règles ?? 0) } }
    /// Les fichiers de règles qu'on n'a pas pu relire. Vide en temps normal.
    var fichiersNonComptés: [String] { règlesParFichier.filter { $0.règles == nil }.map(\.fichier) }
    let compiléLe: Date
    let duréeCompilationMs: Int
    /// D'OÙ VIENT LE MOTEUR. Aujourd'hui un chemin Homebrew, demain « embarqué ». Écrit dans l'état
    /// pour qu'un capteur vert dise de quoi il dépend, au lieu de laisser croire qu'il est autonome.
    var moteur: String = String(localized: "inconnu", comment: "Provenance du moteur de règles non lue")
    /// Les familles les plus représentées, comptées dans les noms de règles d'Apple. Vide quand
    /// les noms n'ont pas la forme attendue : mieux vaut ne rien montrer qu'inventer une famille.
    var familles: [FamilleRègles] = []
}

nonisolated enum ErreurAnalyse: Error, Sendable {
    case moteurIntrouvable(cherchéDans: [String])
    case règlesIntrouvables(String)
    case compilationÉchouée(code: Int32, sortie: String)
    case analyseÉchouée(code: Int32, sortie: String)
    /// `yr` a écrit une ligne d'erreur sur sa sortie ET rendu 0. Mesuré le 20 septembre 2026.
    case erreurDansLaSortie(String)
    /// Une ligne que ce code ne sait pas lire. Elle n'est SURTOUT PAS prise pour un nom de règle.
    case ligneIncomprise(String)

    var texte: String {
        switch self {
        // La liste est jointe AVANT d'entrer dans la phrase : une chaîne littérale à l'intérieur
        // d'une interpolation, `joined(separator: ", ")`, casse tout découpage automatique, et
        // c'est exactement ce qui s'est produit le 20 septembre 2026.
        case .moteurIntrouvable(let où):
            let liste = où.joined(separator: ", ")
            return String(localized: "moteur introuvable, cherché dans \(liste)", comment: "Texte affiché")
        case .règlesIntrouvables(let f): return String(localized: "règles illisibles : \(f)", comment: "Texte affiché")
        case .compilationÉchouée(let c, let s): return String(localized: "compilation échouée (code \(c)) : \(s)", comment: "Texte affiché")
        case .analyseÉchouée(let c, let s): return String(localized: "analyse échouée (code \(c)) : \(s)", comment: "Texte affiché")
        case .erreurDansLaSortie(let l): return String(localized: "le moteur a écrit une erreur : \(l)", comment: "Texte affiché")
        case .ligneIncomprise(let l): return String(localized: "sortie du moteur non reconnue : \(l)", comment: "Texte affiché")
        }
    }
}

/// L'ancien moteur, jusqu'au 23 septembre 2026 : le binaire `yr` de YARA-X, installé par Homebrew.
/// Remplacé par `MoteurEmbarqué` (D100). Gardé pour ses outils statiques, que les deux partagent.
nonisolated struct MoteurYr: MoteurRègles {
    /// Là où Apple met ses règles. Le second chemin est protégé (`Operation not permitted`, mesuré
    /// par M10), le premier est lisible par tous : c'est celui qu'on utilise.
    static let dossierRègles = "/Library/Apple/System/Library/CoreServices/XProtect.bundle/Contents/Resources"
    static let fichiersRègles = ["XProtect.yara", "XPScripts.yr"]
    static let cheminsPossibles = ["/opt/homebrew/bin/yr", "/usr/local/bin/yr"]
    /// Garde fou d'un scan. 30 secondes : trente fois le pire cas mesuré (948 ms pour 121 Mo).
    /// Un fichier qui dépasse ça est un résultat en soi, pas une raison de bloquer Vigyl.
    static let secondesMaximales = 30
    /// L'horloge, pour DATER la compilation. Audit du 18 septembre 2026 : `compiléLe` appelait
    /// `Date()` en direct, ce qui rendait cette date insimulable par un banc. La durée en
    /// millisecondes, elle, reste mesurée par `Date()` : une durée ne date rien.
    let horloge: any Horloge

    let compilées: URL

    private var binaire: String? {
        Self.cheminsPossibles.first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    func prépare() async throws -> ÉtatRègles {
        guard let yr = binaire else { throw ErreurAnalyse.moteurIntrouvable(cherchéDans: Self.cheminsPossibles) }
        let sources = Self.fichiersRègles.map { Self.dossierRègles + "/" + $0 }
        for f in sources where !FileManager.default.isReadableFile(atPath: f) {
            throw ErreurAnalyse.règlesIntrouvables(f)
        }
        try FileManager.default.createDirectory(at: compilées.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        let début = Date()
        let r = try await Commande.lance(yr, ["compile", "--output", compilées.path] + sources)
        guard r.code == 0 else {
            throw ErreurAnalyse.compilationÉchouée(code: r.code, sortie: Self.erreursSeules(r.sortieNettoyée))
        }
        let ms = Int(Date().timeIntervalSince(début) * 1000)
        let taille = ((try? FileManager.default.attributesOfItem(atPath: compilées.path)[.size]) as? Int) ?? 0
        let sortieVersion = (try? await Commande.lance("/usr/bin/xprotect", ["version"]))?.sortieNettoyée ?? ""
        let version = VersionXProtect(sortie: sortieVersion)
        let (comptes, nomsDeRègles) = Self.compte(sources)
        let total = comptes.reduce(0) { $0 + ($1.règles ?? 0) }
        return ÉtatRègles(versionXProtect: version, fichiers: sources, octetsCompilés: taille,
                          règlesParFichier: comptes, compiléLe: horloge.maintenant(), duréeCompilationMs: ms,
                          moteur: yr,
                          familles: Self.familles(dansLesNoms: nomsDeRègles, total: total))
    }

    /// Les règles se comptent dans le source d'Apple. Le moteur ne rend pas ce nombre par fichier,
    /// et le figer dans le code serait un mensonge dès la prochaine mise à jour d'Apple. Partagé
    /// par les deux moteurs depuis le 23 septembre 2026 (D100).
    static func compte(_ sources: [String]) -> (comptes: [(fichier: String, règles: Int?)], noms: [String]) {
        var nomsDeRègles: [String] = []
        let comptes = sources.map { chemin -> (fichier: String, règles: Int?) in
            let nom = (chemin as NSString).lastPathComponent
            // nil, et surtout PAS zéro : le fichier vient d'être compilé avec succès par yr, donc
            // ne plus pouvoir le relire est un désaccord avec le système, pas une absence de règle.
            guard let contenu = try? String(contentsOfFile: chemin, encoding: .utf8) else { return (nom, nil) }
            let déclarations = contenu.split(separator: "\n", omittingEmptySubsequences: false)
                .filter { $0.hasPrefix("rule ") || $0.hasPrefix("private rule ") }
            // Le nom est le mot qui suit « rule ». Il est lu ici, dans la boucle qui comptait déjà,
            // donc les familles ne coûtent pas une seconde lecture du fichier.
            nomsDeRègles += déclarations.compactMap { ligne in
                ligne.split(separator: " ").drop { $0 == "private" || $0 == "rule" }.first
                    .map { String($0.prefix(while: { $0.isLetter || $0.isNumber || $0 == "_" })) }
            }
            return (nom, déclarations.count)
        }
        return (comptes, nomsDeRègles)
    }

    /// LA FAMILLE D'UNE RÈGLE, LUE DANS SON NOM. Les règles d'Apple s'appellent
    /// `XProtect_MACOS_ADLOAD_A` ou `XProtect_EICAR_TEST` : la famille est ce qui reste une fois
    /// retirés les segments qui ne disent rien de la menace, et avant le suffixe de variante.
    /// Rend nil quand il ne reste rien de lisible, et ce nil est un refus d'inventer.
    static func famille(deNomDeRègle nom: String) -> String? {
        /// Les segments qui nomment la plateforme ou le fichier, jamais la famille.
        let vides: Set<String> = ["XPROTECT", "MACOS", "OSX", "MAC", "MACOSX", "XP", "RULE", "PRIVATE"]
        var morceaux = nom.split(separator: "_").map(String.init)
        while let p = morceaux.first, vides.contains(p.uppercased()) { morceaux.removeFirst() }
        // 3 caractères : « A » ou « XY » sont des suffixes de variante, pas des noms de famille.
        guard let brut = morceaux.first, brut.count >= 3 else { return nil }
        if brut.allSatisfy(\.isNumber) { return nil }
        // 6 caractères hexadécimaux : une empreinte courte, que certaines règles portent en nom.
        if brut.count >= 6 && brut.allSatisfy(\.isHexDigit) { return nil }
        // LA CASSE EST NORMALISÉE DANS TOUS LES CAS. Mesuré le 20 septembre 2026 : les trois familles
        // rendues étaient « Osascript 61, Soma 49, adload 48 ». Le troisième nom est en minuscules
        // dans le fichier d'Apple, et il s'affichait tel quel à côté de deux noms capitalisés. Une
        // puce qui change de casse selon la source se lit comme une erreur, et c'en est une.
        if brut == brut.uppercased() && brut.count > 3 {
            return brut.prefix(1).uppercased() + brut.dropFirst().lowercased()
        }
        return brut.prefix(1).uppercased() + brut.dropFirst()
    }

    static let famillesAffichées = 3

    static func familles(dansLesNoms noms: [String], total: Int) -> [FamilleRègles] {
        var comptes: [String: Int] = [:]
        for n in noms { if let f = famille(deNomDeRègle: n) { comptes[f, default: 0] += 1 } }
        // Le tri se fait sur le compte, puis sur le nom : deux familles à égalité ne doivent pas
        // changer de place d'un lancement à l'autre, sinon la carte bouge pour rien.
        let triées = comptes.sorted { $0.value == $1.value ? $0.key < $1.key : $0.value > $1.value }
        // 5 règles au minimum pour la TROISIÈME famille affichée. En dessous, ce ne sont plus des
        // familles mais des variantes isolées, et trois noms au hasard sous un total de 540 se
        // lisent comme une information alors qu'ils n'en sont pas une. Rien vaut mieux.
        guard triées.count >= famillesAffichées, triées[famillesAffichées - 1].value >= 5 else { return [] }
        var sortie = triées.prefix(famillesAffichées).map { FamilleRègles(nom: $0.key, règles: $0.value) }
        let reste = total - sortie.reduce(0) { $0 + $1.règles }
        if reste > 0 { sortie.append(FamilleRègles(nom: String(localized: "+ \(reste) autres", comment: "Texte de Vigyl"), règles: 0)) }
        return sortie
    }

    /// Lignes gardées d'une sortie de compilation en échec. 40 : `yr compile` écrit des CENTAINES
    /// d'avertissements sur les règles d'Apple elles mêmes (`text_as_hex`, `duplicate_pattern_value`,
    /// `potentially_slow_loop`, relevés le 20 septembre 2026 sur XProtect 5360), dans le MÊME tube
    /// que les erreurs. Sans ce tri, une vraie erreur serait noyée dedans et le journal recevrait
    /// des centaines de kilo-octets d'avertissements qui ne parlent pas de Vigyl.
    static let lignesDErreurGardées = 40
    /// 2000 caractères : de quoi lire en entier une sortie inattendue, sans déverser 300 Ko au journal.
    static let caractèresGardésSiRienNEstReconnu = 2000

    static func erreursSeules(_ sortie: String) -> String {
        let erreurs = sortie.split(separator: "\n", omittingEmptySubsequences: true)
            .filter { $0.hasPrefix("error") }
        // Rien qui ressemble à une erreur : on ne jette RIEN, on tronque. Ne pas reconnaître une
        // sortie n'autorise pas à la faire disparaître.
        guard !erreurs.isEmpty else { return String(sortie.prefix(caractèresGardésSiRienNEstReconnu)) }
        return erreurs.prefix(lignesDErreurGardées).joined(separator: "\n")
    }

    /// Ce que `yr` écrit quand il a un problème, et non quand une règle réagit. Les crochets couvrent
    /// la forme longue du compilateur, « warning[text_as_hex]: ... ».
    static let préfixesDErreur = ["error:", "error[", "warning:", "warning[", "note:"]

    /// UN NOM DE RÈGLE YARA, ET RIEN D'AUTRE. La grammaire de YARA n'autorise dans un identifiant que
    /// des lettres ASCII, des chiffres et le tiret bas, et le premier caractère ne peut pas être un
    /// chiffre. Un « nom » qui contient autre chose n'est pas une règle : c'est une ligne que ce code
    /// a mal découpée, et la faire passer pour une règle d'Apple est exactement le mensonge que Vigyl
    /// ne doit jamais dire.
    static func estUnNomDeRègle(_ mot: Substring) -> Bool {
        guard let premier = mot.first, premier.isASCII, premier.isLetter || premier == "_" else { return false }
        return mot.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "_") }
    }

    func analyse(_ chemin: String) async throws -> [String] {
        guard let yr = binaire else { throw ErreurAnalyse.moteurIntrouvable(cherchéDans: Self.cheminsPossibles) }
        let r = try await Commande.lance(yr, ["scan", "--compiled-rules",
                                              "--timeout", String(Self.secondesMaximales),
                                              compilées.path, chemin])
        // yr rend 0 même quand une règle se déclenche : le déclenchement est dans la sortie, pas dans
        // le code. Un code non nul est donc une VRAIE erreur, et elle ne doit pas passer pour un
        // « rien trouvé ». Piège classique d'un scanner qui se tait quand il échoue.
        guard r.code == 0 else { throw ErreurAnalyse.analyseÉchouée(code: r.code, sortie: r.sortieNettoyée) }
        var noms: [String] = []
        for brute in r.sortieNettoyée.split(separator: "\n") {
            let ligne = brute.trimmingCharacters(in: .whitespaces)
            guard !ligne.isEmpty else { continue }
            if Self.préfixesDErreur.contains(where: { ligne.hasPrefix($0) }) {
                throw ErreurAnalyse.erreurDansLaSortie(ligne)
            }
            // Format attendu d'une correspondance : « NomDeLaRègle /chemin/du/fichier ».
            guard let mot = ligne.split(separator: " ").first, Self.estUnNomDeRègle(mot) else {
                // On JETTE au lieu d'ignorer : une ligne que ce code ne comprend pas doit se voir
                // dans le journal, pas disparaître en silence.
                throw ErreurAnalyse.ligneIncomprise(ligne)
            }
            noms.append(String(mot))
        }
        return noms
    }
}

/// Ce qu'une analyse a donné sur un fichier. Gardé pour l'afficher et le journaliser, jamais pour en
/// tirer un verdict : un nom de règle se lit, il ne se croit pas.
nonisolated struct Analyse: Codable, Sendable, Identifiable, Equatable {
    var id: String { chemin }
    let chemin: String
    let nom: String
    let règles: [String]
    let duréeMs: Int
    let taille: Int
    let date: Date
    let versionRègles: String

    var aRéagi: Bool { !règles.isEmpty }
}

actor CapteurAnalyse {
    private let moteur: any MoteurRègles
    private let horloge: any Horloge
    private let fichierHistorique: URL
    private(set) var état: ÉtatRègles?
    /// La croissance des règles d'Apple, un relevé par version. Lu du disque au démarrage, donc
    /// le graphique de l'accueil a un avant dès le premier lancement.
    private(set) var historique = HistoriqueRègles()
    private(set) var dernières: [Analyse] = []
    static let analysesGardées = 200

    init(dossier: URL, horloge: any Horloge) {
        self.horloge = horloge
        fichierHistorique = dossier.appendingPathComponent("historique.json")
        // D100 : le moteur est DANS Vigyl. `MoteurYr` reste dans le code pour ses outils partagés
        // (familles, comptage) et comme instrument de banc, plus comme moteur du capteur.
        moteur = MoteurEmbarqué(horloge: horloge)
        historique = HistoriqueRègles.lis(fichierHistorique)
    }

    /// Compile les règles. Jette si le moteur n'est pas là : l'appelant en fait un état aveugle.
    @discardableResult
    func prépare() async throws -> ÉtatRègles {
        let e = try await moteur.prépare()
        // Nouvelles règles : ce qui a déjà été lu doit pouvoir l'être à nouveau. Sans ça, un fichier
        // inchangé resterait « déjà analysé » par les règles d'une version qui n'est plus la bonne.
        if état?.versionXProtect?.numéro != e.versionXProtect?.numéro { déjàAnalysés = [:] }
        état = e
        // Le relevé s'écrit seulement quand la version n'avait jamais été comptée : compiler à
        // chaque lancement ne doit pas réécrire le fichier vingt fois par jour.
        if historique.note(e, maintenant: horloge.maintenant()) {
            do { try historique.écris(à: fichierHistorique) }
            catch { erreurHistorique = "\(error)" }
        }
        return e
    }

    func autotest() async throws -> [String] {
        try await moteur.autotest()
    }

    /// Non nil quand le relevé n'a PAS pu être écrit. L'appelant le journalise : un historique qui
    /// ne se garde pas est un graphique qui mentira demain, et ça se dit au lieu de se taire.
    private(set) var erreurHistorique: String?

    /// Analyse un fichier. Ne jette pas quand le moteur est absent, rend nil : une arrivée ne doit
    /// jamais échouer parce que l'analyse n'est pas disponible, elle est seulement moins renseignée.
    /// Empreinte légère d'un fichier : sa taille et sa date de modification. Pas une empreinte
    /// cryptographique : lire 108 Mo pour décider s'il faut relire 108 Mo n'aurait aucun sens.
    private var déjàAnalysés: [String: String] = [:]

    /// Non nil quand le MOTEUR a échoué sur le dernier fichier, au lieu de n'avoir rien trouvé.
    /// « Le moteur n'a pas pu lire ce fichier » et « aucune règle d'Apple n'a réagi » sont deux
    /// phrases différentes, et jusqu'au 20 septembre 2026 la première était muette : le `catch`
    /// rendait nil sans un mot. Un capteur qui échoue en silence est un capteur qui ment.
    private(set) var dernièreErreurAnalyse: String?

    func analyse(_ chemin: String, nom: String) async -> Analyse? {
        guard état != nil else { return nil }
        let attributs = try? FileManager.default.attributesOfItem(atPath: chemin)
        let taille = (attributs?[.size] as? Int) ?? 0
        let modifié = (attributs?[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0
        // Un même fichier peut arriver DEUX fois : le navigateur écrit le fichier, puis met à jour son
        // attribut de quarantaine, et FSEvents rend deux événements. Le capteur 6 a raison de voir les
        // deux, ce sont deux changements réels. L'analyse, elle, n'a aucune raison de relire 108 Mo
        // pour un attribut qui a bougé. Mesuré le 7 septembre 2026 : un .dmg analysé deux fois de
        // suite, 759 ms puis 747 ms, pour rien.
        let empreinte = "\(taille)-\(Int(modifié))"
        if déjàAnalysés[chemin] == empreinte, let précédente = dernières.first(where: { $0.chemin == chemin }) {
            return précédente
        }
        déjàAnalysés[chemin] = empreinte
        let début = horloge.maintenant()
        do {
            let règles = try await moteur.analyse(chemin)
            let a = Analyse(chemin: chemin, nom: nom, règles: règles,
                            duréeMs: Int(horloge.maintenant().timeIntervalSince(début) * 1000),
                            taille: taille, date: horloge.maintenant(),
                            versionRègles: état?.versionXProtect?.numéro ?? String(localized: "inconnue", comment: "Version des règles d'Apple non lue"))
            dernières.removeAll { $0.chemin == chemin }
            dernières.insert(a, at: 0)
            if dernières.count > Self.analysesGardées { dernières.removeLast(dernières.count - Self.analysesGardées) }
            dernièreErreurAnalyse = nil
            return a
        } catch {
            // L'empreinte est RETIRÉE : un échec ne doit pas faire passer le fichier pour « déjà vu ».
            // Le fichier n'a pas été analysé, donc rien n'a été appris sur lui, donc rien à garder.
            déjàAnalysés.removeValue(forKey: chemin)
            dernièreErreurAnalyse = (error as? ErreurAnalyse)?.texte ?? String(describing: error)
            return nil
        }
    }
}
