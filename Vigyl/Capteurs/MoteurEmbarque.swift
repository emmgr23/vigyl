//  MoteurEmbarque.swift
//  Vigyl
//
//  LE MOTEUR DU CAPTEUR 7, DANS VIGYL (D100).
//
//  Jusqu'au 23 septembre 2026, les règles d'Apple passaient par le binaire `yr` de Homebrew : un
//  programme que Vigyl ne signait pas, n'embarquait pas et ne mettait pas à jour, et sans lequel le
//  capteur devenait aveugle. YARA-X est maintenant lié en statique (`Dependances/YaraX`), construit
//  avec la feature `pulley`.
//
//  CE QUI CHANGE POUR LE CAPTEUR : plus de processus lancé, plus de sortie texte à découper. Les
//  noms de règles viennent de `yrx_rule_identifier`, donc ce sont des noms de règles par
//  construction, et les deux pièges payés le 20 septembre avec `yr` (une ligne « error: » lue comme
//  une règle, un échec rendu avec le code 0) n'ont plus de chemin pour exister.

import Foundation
import YaraX

/// `@unchecked Sendable` : le seul état mutable est le pointeur vers les règles compilées, et il ne
/// se lit ou ne se remplace que sous `verrou`. La documentation de YARA-X autorise plusieurs
/// scanners sur les mêmes règles depuis plusieurs fils ; ce qui est interdit, c'est de détruire les
/// règles pendant un scan, et le verrou tenu pendant tout le scan l'empêche.
nonisolated final class MoteurEmbarqué: MoteurRègles, @unchecked Sendable {
    /// 30 secondes par fichier : trente fois le pire cas mesuré (909 ms pour 121 Mo, M12). YARA-X
    /// rend alors `YRX_SCAN_TIMEOUT`, que Vigyl dit, au lieu de rester bloqué.
    static let secondesMaximales: UInt64 = 30
    /// 2000 caractères d'un message d'erreur de compilation : YARA-X y met le rapport complet, avec
    /// le morceau de règle en cause, et un rapport sur une règle d'Apple de 2 000 lignes n'a rien à
    /// faire en entier dans le journal.
    static let caractèresDErreurGardés = 2000
    /// Écrit dans l'état, et donc dans le journal : d'où vient le moteur qui a rendu ce verdict.
    /// Traduite : le journal du 23 septembre 2026 à 11:17 écrivait « engine in use: YARA-X 1.20.0
    /// (02a0ddd), embarqué, Pulley », un mot français dans une ligne anglaise.
    static var description: String { String(localized: "YARA-X 1.20.0 (02a0ddd), embarqué, Pulley", comment: "Provenance du moteur de règles") }

    private let horloge: any Horloge
    private let verrou = NSLock()
    private var règles: OpaquePointer?

    init(horloge: any Horloge) {
        self.horloge = horloge
    }

    deinit {
        if let règles { yrx_rules_destroy(règles) }
    }

    private static func dernièreErreur() -> String {
        guard let c = yrx_last_error() else { return String(localized: "aucun message", comment: "Erreur de YARA-X sans texte") }
        return String(String(cString: c).prefix(caractèresDErreurGardés))
    }

    func prépare() async throws -> ÉtatRègles {
        let sources = MoteurYr.fichiersRègles.map { MoteurYr.dossierRègles + "/" + $0 }
        var contenus: [(chemin: String, texte: String)] = []
        for chemin in sources {
            do { contenus.append((chemin, try String(contentsOfFile: chemin, encoding: .utf8))) }
            catch { throw ErreurAnalyse.règlesIntrouvables(chemin) }
        }
        let début = Date()
        var séparés = false
        let nouvelles: OpaquePointer
        do {
            nouvelles = try Self.compile(contenus, unEspaceParFichier: false)
        } catch {
            nouvelles = try Self.compile(contenus, unEspaceParFichier: true)
            séparés = true
        }
        let ms = Int(Date().timeIntervalSince(début) * 1000)

        // La taille compilée, mesurée en sérialisant : c'est le même chiffre que le fichier que
        // `yr compile` écrivait (1,6 Mo avec XProtect 5360, M12), donc la carte reste comparable.
        var tampon: UnsafeMutablePointer<YRX_BUFFER>?
        var taille = 0
        if yrx_rules_serialize(nouvelles, &tampon) == YRX_SUCCESS, let tampon {
            taille = tampon.pointee.length
            yrx_buffer_destroy(tampon)
        }

        remplace(par: nouvelles)

        let sortieVersion = (try? await Commande.lance("/usr/bin/xprotect", ["version"]))?.sortieNettoyée ?? ""
        let (comptes, noms) = MoteurYr.compte(sources)
        let total = comptes.reduce(0) { $0 + ($1.règles ?? 0) }
        return ÉtatRègles(versionXProtect: VersionXProtect(sortie: sortieVersion), fichiers: sources,
                          octetsCompilés: taille, règlesParFichier: comptes,
                          compiléLe: horloge.maintenant(), duréeCompilationMs: ms,
                          moteur: Self.description + (séparés ? String(localized: ", un espace de noms par fichier (une règle est déclarée deux fois)", comment: "Mode de compilation des règles d'Apple") : ""),
                          familles: MoteurYr.familles(dansLesNoms: noms, total: total))
    }

    /// Compile les sources, toutes dans un même espace de noms ou chacune dans le sien.
    private static func compile(_ contenus: [(chemin: String, texte: String)], unEspaceParFichier: Bool) throws -> OpaquePointer {
        var compilateur: OpaquePointer?
        let créé = yrx_compiler_create(0, &compilateur)
        guard créé == YRX_SUCCESS, let compilateur else {
            throw ErreurAnalyse.compilationÉchouée(code: Int32(bitPattern: créé.rawValue), sortie: dernièreErreur())
        }
        defer { yrx_compiler_destroy(compilateur) }
        for (chemin, texte) in contenus {
            if unEspaceParFichier {
                let espace = (chemin as NSString).lastPathComponent
                let r = yrx_compiler_new_namespace(compilateur, espace)
                guard r == YRX_SUCCESS else {
                    throw ErreurAnalyse.compilationÉchouée(code: Int32(bitPattern: r.rawValue), sortie: dernièreErreur())
                }
            }
            let r = yrx_compiler_add_source_with_origin(compilateur, texte, chemin)
            guard r == YRX_SUCCESS else {
                throw ErreurAnalyse.compilationÉchouée(code: Int32(bitPattern: r.rawValue), sortie: dernièreErreur())
            }
        }
        guard let règles = yrx_compiler_build(compilateur) else {
            throw ErreurAnalyse.compilationÉchouée(code: -1, sortie: dernièreErreur())
        }
        return règles
    }

    /// Synchrone EXPRÈS : un verrou ne se prend pas dans une fonction `async` (Swift 6 le refuse, un
    /// `await` pourrait reprendre sur un autre fil que celui qui l'a pris). Les anciennes règles
    /// sont détruites APRÈS l'échange, donc jamais pendant un scan, qui tient le même verrou.
    private func remplace(par nouvelles: OpaquePointer) {
        verrou.lock()
        let anciennes = règles
        règles = nouvelles
        verrou.unlock()
        if let anciennes { yrx_rules_destroy(anciennes) }
    }

    /// Ce que le rappel de YARA-X remplit. Une classe, pour passer par `user_data` sous forme de
    /// pointeur opaque ; elle ne vit que le temps d'un scan.
    private final class Collecteur {
        var noms: [String] = []
    }

    func analyse(_ chemin: String) async throws -> [String] {
        // Hors de l'acteur appelant : un scan de 121 Mo dure presque une seconde, et rien ne
        // justifie de tenir un acteur de Vigyl pendant ce temps.
        try await Task.detached(priority: .utility) { [self] in try scanne(chemin) }.value
    }

    private func scanne(_ chemin: String) throws -> [String] {
        verrou.lock()
        defer { verrou.unlock() }
        guard let règles else { throw ErreurAnalyse.règlesIntrouvables(String(localized: "règles pas encore compilées", comment: "Erreur du capteur 7")) }
        return try Self.scanne(chemin, avec: règles)
    }

    // MARK: Autotest

    /// LE CHEMIN DE LA DÉTECTION, PROUVÉ À CHAQUE LANCEMENT. Le 23 septembre 2026, les seuls scans
    /// vus depuis l'intégration rendaient tous « aucune règle n'a réagi », fichier EICAR compris :
    /// les règles d'Apple n'en ont pas pour lui. Un capteur dont on n'a jamais vu la branche
    /// positive n'est pas un capteur vérifié, et une erreur dans le rappel C rendrait exactement le
    /// même silence qu'un fichier propre.
    ///
    /// Deux règles d'essai, compilées à part des règles d'Apple, passées par la MÊME fonction de
    /// scan : la première doit réagir (un compte, une boucle sur les positions, de l'arithmétique sur
    /// la taille, c'est à dire ce que Pulley interprète), la seconde ne doit pas. Vérifiée avec le
    /// paquet Python yara-x le 23 septembre 2026 (banc M12, étape 3 bis).
    static let sourceDEssai = """
    rule vigyl_autotest_boucle {
      strings: $a = "VIGYL-AUTOTEST-M12"
      condition: #a == 3 and for all i in (1 .. #a) : (@a[i] < filesize) and filesize % 2 == 0
    }
    rule vigyl_autotest_temoin {
      strings: $a = "VIGYL-AUTOTEST-M12"
      condition: #a == 4
    }
    """
    static let attenduDEssai = ["vigyl_autotest_boucle"]

    /// Rend les noms de règles qui ont réagi sur le fichier d'essai. Jette si le moteur échoue.
    func autotest() async throws -> [String] {
        try await Task.detached(priority: .utility) { try Self.essai() }.value
    }

    private static func essai() throws -> [String] {
        var règles: OpaquePointer?
        let r = yrx_compile(sourceDEssai, &règles)
        guard r == YRX_SUCCESS, let règles else {
            throw ErreurAnalyse.compilationÉchouée(code: Int32(bitPattern: r.rawValue), sortie: dernièreErreur())
        }
        defer { yrx_rules_destroy(règles) }
        var contenu = "VIGYL-AUTOTEST-M12 x VIGYL-AUTOTEST-M12 y VIGYL-AUTOTEST-M12 z\n"
        if contenu.utf8.count % 2 == 1 { contenu += "z" }   // la règle exige une taille paire
        let fichier = FileManager.default.temporaryDirectory.appendingPathComponent("vigyl-autotest-\(UUID().uuidString)")
        do { try Data(contenu.utf8).write(to: fichier) }
        catch { throw ErreurAnalyse.analyseÉchouée(code: -1, sortie: error.localizedDescription) }
        defer { try? FileManager.default.removeItem(at: fichier) }   // fichier jetable dans le dossier temporaire
        return try scanne(fichier.path, avec: règles)
    }

    /// LE scan, partagé par les règles d'Apple et par l'autotest : un autotest qui passerait par un
    /// autre chemin ne prouverait rien sur celui qu'on utilise vraiment.
    private static func scanne(_ chemin: String, avec règles: OpaquePointer) throws -> [String] {
        var scanner: OpaquePointer?
        let créé = yrx_scanner_create(règles, &scanner)
        guard créé == YRX_SUCCESS, let scanner else {
            throw ErreurAnalyse.analyseÉchouée(code: Int32(bitPattern: créé.rawValue), sortie: dernièreErreur())
        }
        defer { yrx_scanner_destroy(scanner) }
        _ = yrx_scanner_set_timeout(scanner, secondesMaximales)

        let collecteur = Collecteur()
        let boîte = Unmanaged.passRetained(collecteur)
        defer { boîte.release() }
        _ = yrx_scanner_on_matching_rule(scanner, { règle, donnée in
            guard let règle, let donnée else { return }
            let c = Unmanaged<Collecteur>.fromOpaque(donnée).takeUnretainedValue()
            var octets: UnsafePointer<UInt8>?
            var longueur = 0
            guard yrx_rule_identifier(règle, &octets, &longueur) == YRX_SUCCESS, let octets else { return }
            c.noms.append(String(decoding: UnsafeBufferPointer(start: octets, count: longueur), as: UTF8.self))
        }, boîte.toOpaque())

        let r = yrx_scanner_scan_file(scanner, chemin)
        if r == YRX_SCAN_TIMEOUT {
            throw ErreurAnalyse.analyseÉchouée(code: Int32(bitPattern: r.rawValue),
                                               sortie: String(localized: "délai de \(secondesMaximales) s dépassé", comment: "Erreur du capteur 7"))
        }
        guard r == YRX_SUCCESS else {
            throw ErreurAnalyse.analyseÉchouée(code: Int32(bitPattern: r.rawValue), sortie: dernièreErreur())
        }
        return collecteur.noms
    }
}
