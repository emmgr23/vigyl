//  CapteurArrivees.swift
//  Vigyl
//
//  Ce que macOS pose lui même sur un fichier venu du réseau : l'attribut étendu com.apple.quarantine.
//  Il contient les drapeaux, la date, le NOM DE L'APP qui l'a téléchargé, et souvent l'identifiant de
//  l'événement. Il se lit sans aucun privilège, par getxattr. Aucune boîte, aucune autorisation.
//
//  Rappel mesuré, M2 du 5 septembre : plus de la moitié des Mach-O malveillants sont signés, un cinquième
//  avec un certificat Apple valide. La signature est donc AFFICHÉE, elle ne conclut jamais rien seule.

import Foundation

nonisolated enum NatureArrivée: String, Codable, Sendable {
    case machO          // un exécutable natif
    case objet          // un fichier objet Mach-O (.o), sorti d'un compilateur, qui NE S'EXÉCUTE PAS
    case application    // un paquet .app
    case image          // .dmg
    case paquet         // .pkg, .mpkg
    case archive        // .zip, .tar, .gz
    case script         // .sh, .command, .scpt, .py
    case autre

    var texte: String {
        switch self {
        case .machO: String(localized: "exécutable natif", comment: "Texte affiché")
        case .objet: String(localized: "fichier objet de compilation", comment: "Texte affiché")
        case .application: String(localized: "application", comment: "Texte affiché")
        case .image: String(localized: "image disque", comment: "Texte affiché")
        case .paquet: String(localized: "paquet d'installation", comment: "Texte affiché")
        case .archive: String(localized: "archive", comment: "Texte affiché")
        case .script: String(localized: "script", comment: "Texte affiché")
        case .autre: String(localized: "fichier", comment: "Texte affiché")
        }
    }

    /// Ce qui peut s'exécuter mérite l'examen de la signature. Le reste est seulement daté.
    var exécutable: Bool {
        switch self {
        case .machO, .application, .image, .paquet, .script: true
        case .objet, .archive, .autre: false
        }
    }
}

nonisolated struct Arrivée: Codable, Sendable, Identifiable, Equatable {
    var id: String { chemin }
    let chemin: String
    let nom: String
    let nature: NatureArrivée
    let taille: Int
    let dateFichier: Date
    /// L'attribut com.apple.quarantine, tel quel. Vide quand le fichier n'est pas venu du réseau.
    let quarantaine: String
    /// Le nom de l'agent qui a téléchargé, extrait du troisième champ de l'attribut.
    let téléchargéPar: String?
    /// Sortie de codesign, affichée telle quelle. Jamais interprétée en verdict.
    var signature: String?
    var teamID: String?
    let vueLe: Date

    var venuDuRéseau: Bool { !quarantaine.isEmpty }
}

actor CapteurArrivées {
    static let id: CapteurID = .arrivées
    static let banc = Banc(
        geste: String(localized: "Télécharger un fichier, ou en déposer un dans ~/Downloads pendant que Vigyl tourne", comment: "Texte de Vigyl"),
        traceAttendue: String(localized: "Un relevé avec la nature du fichier, l'app qui l'a téléchargé lue dans com.apple.quarantine, et sa signature affichée telle quelle", comment: "Texte de Vigyl")
    )

    /// Les dossiers d'entrée. Ce sont les trois portes par lesquelles un fichier arrive vraiment.
    static func dossiers(_ maison: String) -> [String] {
        [maison + "/Downloads", maison + "/Desktop", maison + "/Documents"]
    }

    /// Ancienneté maximale d'un fichier relevé au premier inventaire. 30 jours : de quoi voir ce qui est
    /// entré le mois passé sans remonter des années d'archives.
    static let inventaireJours = 30
    /// Profondeur du parcours dans ces dossiers. 2 : un fichier téléchargé est à la racine ou dans un
    /// sous dossier immédiat, au delà c'est du travail rangé, pas une arrivée.
    static let profondeur = 2

    let dossierÉtat: URL
    private let horloge: any Horloge
    private let dossierPersonnel: String
    private var fichierConnues: URL { dossierÉtat.appendingPathComponent("arrivées.json") }
    private(set) var connues: [String: Arrivée] = [:]
    private var surveillant: SurveillantFichiers?

    init(dossier: URL, horloge: any Horloge, dossierPersonnel: String = NSHomeDirectory()) {
        dossierÉtat = dossier
        self.horloge = horloge
        self.dossierPersonnel = dossierPersonnel
    }

    func charge() throws {
        try FileManager.default.createDirectory(at: dossierÉtat, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        guard FileManager.default.fileExists(atPath: fichierConnues.path) else { return }
        let d = JSONDecoder(); d.dateDecodingStrategy = .millisecondsSince1970
        do {
            let liste = try d.decode([Arrivée].self, from: Data(contentsOf: fichierConnues))
            // Un fichier parti depuis plus de 30 jours n'apprend plus rien : l'inventaire du 27 décembre 2026 pesait 5 Mo.
            let limite = horloge.maintenant().addingTimeInterval(-Double(Self.inventaireJours) * 86_400)
            connues = Dictionary(liste.filter { $0.vueLe > limite || FileManager.default.fileExists(atPath: $0.chemin) }.map { ($0.chemin, $0) }, uniquingKeysWith: { a, _ in a })
        } catch { throw ErreurJournal.lecture(chemin: fichierConnues.lastPathComponent, détail: String(describing: error)) }
    }

    func surveille(_ gestionnaire: @escaping @Sendable ([String]) -> Void) throws {
        let s = SurveillantFichiers(chemins: Self.dossiers(dossierPersonnel), gestionnaire: gestionnaire)
        try s.démarre()
        surveillant = s
    }

    // MARK: Lecture, sans aucun privilège

    /// L'attribut com.apple.quarantine, lu par getxattr. Vide si absent.
    nonisolated static func quarantaine(de chemin: String) -> String {
        let clé = "com.apple.quarantine"
        let taille = getxattr(chemin, clé, nil, 0, 0, 0)
        guard taille > 0 else { return "" }
        var tampon = [UInt8](repeating: 0, count: taille)
        guard getxattr(chemin, clé, &tampon, taille, 0, 0) == taille else { return "" }
        return String(decoding: tampon, as: UTF8.self)
    }

    /// La nature d'un fichier, par son extension et par ses quatre premiers octets.
    nonisolated static func nature(de url: URL) -> NatureArrivée {
        switch url.pathExtension.lowercased() {
        case "app": return .application
        // ISO ET IMG AUSSI. Mesuré le 19 octobre 2026 à 12:39:00 : « Sketch_2026_3_1_TNT.iso,
        // fichier, 106,1 MB, téléchargé par Brave », classé « fichier », donc jamais passé aux bases
        // antivirus, alors que VirusTotal connaît la même image disque sous le nom .dmg (2 moteurs
        // sur 60). macOS monte un .iso ou un .img d'un double clic, comme un .dmg.
        case "dmg", "iso", "img", "cdr", "toast", "sparseimage": return .image
        case "pkg", "mpkg": return .paquet
        case "zip", "tar", "gz", "tgz", "bz2", "xz", "7z", "rar": return .archive
        case "sh", "command", "scpt", "py", "rb", "pl": return .script
        default: break
        }
        guard let poignée = try? FileHandle(forReadingFrom: url) else { return .autre }
        defer { try? poignée.close() }
        // 16 octets : les 4 de la magie, plus les 12 qui mènent au champ `filetype` lu plus bas.
        // Un en-tête Mach-O en fait 28 au minimum, donc en lire 16 ne coupe jamais un vrai en-tête.
        guard let entête = try? poignée.read(upToCount: 16), entête.count >= 4 else { return .autre }
        let magie = entête.prefix(4).withUnsafeBytes { $0.loadUnaligned(as: UInt32.self) }
        // UN NOM QUI MENT NE CACHE PLUS LA NATURE. Un fichier renommé (image disque en .iso, archive
        // en .dat) se reconnaît à ses premiers octets, ou au bloc « koly » d'une image disque. Les
        // documents bureautiques sont des zip : ils gardent leur nature de fichier, sinon chaque .docx
        // reçu partirait vers VirusTotal et userait son quota de 500 par jour.
        let documentsZip: Set<String> = ["docx", "xlsx", "pptx", "pages", "numbers", "key", "epub", "odt", "ods", "odp", "sketch"]
        if !documentsZip.contains(url.pathExtension.lowercased()) {
            let o = [UInt8](entête)
            // zip « PK\3\4 », 7z « 7z\xBC\xAF », rar « Rar! », gzip 1F 8B, bzip2 « BZh », xz FD 37 7A 58 5A.
            if o.starts(with: [0x50, 0x4B, 0x03, 0x04]) || o.starts(with: [0x37, 0x7A, 0xBC, 0xAF])
                || o.starts(with: [0x52, 0x61, 0x72, 0x21]) || o.starts(with: [0x1F, 0x8B])
                || o.starts(with: [0x42, 0x5A, 0x68]) || o.starts(with: [0xFD, 0x37, 0x7A, 0x58, 0x5A]) {
                return .archive
            }
            // « xar! » : l'enveloppe d'un paquet d'installation .pkg.
            if o.starts(with: [0x78, 0x61, 0x72, 0x21]) { return .paquet }
            if estUneImageDisque(poignée) { return .image }
        }
        // Les binaires universels : l'en-tête gras n'a pas de champ `filetype`, il faudrait entrer
        // dans chaque tranche. Ils restent donc exécutables par défaut, ce qui est le choix prudent.
        if magie == 0xCAFEBABE || magie == 0xBEBAFECA { return .machO }
        // Mach-O 64 bits et 32 bits, dans les deux ordres d'octets.
        let magies: Set<UInt32> = [0xFEEDFACF, 0xCFFAEDFE, 0xFEEDFACE, 0xCEFAEDFE]
        guard magies.contains(magie) else { return .autre }
        guard entête.count >= 16 else { return .autre }
        let brut = entête.dropFirst(12).prefix(4).withUnsafeBytes { $0.loadUnaligned(as: UInt32.self) }
        // L'ordre des octets du champ suit celui de la magie : 0xCFFAEDFE et 0xCEFAEDFE sont inversés.
        let type = (magie == 0xCFFAEDFE || magie == 0xCEFAEDFE) ? brut.byteSwapped : brut
        let mhObject: UInt32 = 1
        return type == mhObject ? .objet : .machO
    }

    /// UNE IMAGE DISQUE, QUEL QUE SOIT SON NOM. Deux marques, lues sans monter l'image :
    /// « CD001 » à l'octet 32 769 pour l'ISO 9660 (secteur 16 de 2 048 octets, plus 1), et « koly »
    /// au début des 512 derniers octets pour l'image disque d'Apple (UDIF). Huit octets lus en tout.
    /// `hypothèse` : jamais exécuté ici sur un vrai fichier ; le .iso de 12:39 sera le banc.
    nonisolated static func estUneImageDisque(_ poignée: FileHandle) -> Bool {
        let iso: UInt64 = 32_769
        let fin: UInt64 = 512
        do {
            try poignée.seek(toOffset: iso)
            if let d = try poignée.read(upToCount: 5), d == Data("CD001".utf8) { return true }
            let taille = try poignée.seekToEnd()
            guard taille > fin else { return false }
            try poignée.seek(toOffset: taille - fin)
            if let d = try poignée.read(upToCount: 4), d == Data("koly".utf8) { return true }
        } catch {
            return false
        }
        return false
    }

    /// Le nom de l'app qui a téléchargé, troisième champ de l'attribut, séparé par des points-virgules.
    nonisolated static func agent(de quarantaine: String) -> String? {
        let champs = quarantaine.split(separator: ";", omittingEmptySubsequences: false).map(String.init)
        guard champs.count >= 3, !champs[2].isEmpty else { return nil }
        return champs[2]
    }

    /// Ce qu'un navigateur écrit PENDANT le téléchargement, et qui n'existera plus dans dix secondes.
    /// Mesuré le 7 septembre 2026 sur un seul téléchargement Brave : cinq lignes d'inventaire pour
    /// `.com.brave.Browser.oqR0Ek`, `Unconfirmed 629715.crdownload` et leurs tailles intermédiaires,
    /// avant la seule qui compte, le fichier final. Les ignorer ne rend PAS Vigyl aveugle : le fichier
    /// définitif est vu juste après, avec son vrai nom et son attribut de quarantaine complet.
    static func estUnFichierEnCoursDeTéléchargement(_ nom: String) -> Bool {
        let suffixes = [".crdownload", ".download", ".part", ".partial", ".opdownload", ".tmp"]
        if suffixes.contains(where: { nom.lowercased().hasSuffix($0) }) { return true }
        // Les fichiers cachés que Chromium et Safari écrivent à côté de leur cible.
        return nom.hasPrefix(".com.brave.") || nom.hasPrefix(".com.google.Chrome.")
            || nom.hasPrefix(".com.apple.Safari.") || nom.hasPrefix(".com.microsoft.edgemac.")
    }

    private func décrit(_ url: URL) -> Arrivée? {
        guard !Self.estUnFichierEnCoursDeTéléchargement(url.lastPathComponent) else { return nil }
        let chemin = url.path
        guard let attributs = try? FileManager.default.attributesOfItem(atPath: chemin) else { return nil }
        let taille = (attributs[.size] as? Int) ?? 0
        let date = (attributs[.modificationDate] as? Date) ?? horloge.maintenant()
        let q = Self.quarantaine(de: chemin)
        let n = Self.nature(de: url)
        // Un fichier ordinaire et local n'est pas une arrivée : on ne garde que ce qui vient du réseau
        // ou ce qui peut s'exécuter. Sinon l'inventaire serait le contenu entier du Bureau.
        guard !q.isEmpty || n.exécutable else { return nil }
        return Arrivée(chemin: chemin, nom: url.lastPathComponent, nature: n, taille: taille, dateFichier: date,
                       quarantaine: q, téléchargéPar: Self.agent(de: q), signature: nil, teamID: nil,
                       vueLe: horloge.maintenant())
    }

    /// La signature, affichée telle quelle. Elle ne conclut jamais rien seule (M2 : la moitié des
    /// Mach-O malveillants sont signés).
    private func signe(_ a: Arrivée) async -> Arrivée {
        guard a.nature.exécutable else { return a }
        var copie = a
        if let r = try? await Commande.lance("/usr/bin/codesign", ["-dv", "--verbose=2", a.chemin]) {
            let lignes = r.sortie.split(separator: "\n").map(String.init)
            // `not set` est ce que codesign écrit pour un binaire de la PLATEFORME Apple, qui n'a
            // pas d'équipe. Vidé ici, comme le fait déjà le capteur 3 : sinon la ligne du journal
            // affiche « Team ID not set », ce qui se lit comme un défaut de signature alors que
            // c'est le cas normal de tous les binaires d'Apple. Relevé le 20 septembre 2026 sur
            // une copie de /bin/echo : « Arrivée : zz-exe, exécutable natif, local, Team ID not set ».
            copie.teamID = lignes.first { $0.hasPrefix("TeamIdentifier=") }?
                .replacingOccurrences(of: "TeamIdentifier=", with: "")
                .replacingOccurrences(of: "not set", with: "")
            copie.signature = lignes.first { $0.hasPrefix("Authority=") } ?? (r.code == 0 ? CodeDonnée.signaturePrésente : CodeDonnée.signatureIllisible)
        }
        return copie
    }

    // MARK: Inventaire et examen

    /// Premier passage : ce qui est entré ces trente derniers jours. Renvoie tout, c'est l'appelant qui
    /// décide d'en faire une ligne de base ou des relevés.
    func inventaire() -> [Arrivée] {
        var résultat: [Arrivée] = []
        let limite = horloge.maintenant().addingTimeInterval(-Double(Self.inventaireJours) * 86_400)
        for dossier in Self.dossiers(dossierPersonnel) {
            let racine = URL(fileURLWithPath: dossier)
            guard let é = FileManager.default.enumerator(at: racine, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles, .skipsPackageDescendants]) else { continue }
            let base = racine.pathComponents.count
            // Parcours synchrone : l'énumérateur de FileManager n'est pas utilisable depuis un contexte
            // asynchrone en Swift 6. Il tourne sur l'acteur du capteur, jamais sur l'acteur principal.
            while let cas = é.nextObject() {
                guard let url = cas as? URL else { continue }
                if url.pathComponents.count - base > Self.profondeur { é.skipDescendants(); continue }
                guard let a = décrit(url), a.dateFichier > limite else { continue }
                résultat.append(a)
            }
        }
        return résultat.sorted { $0.dateFichier > $1.dateFichier }
    }

    /// Un chemin touché : rend l'arrivée si elle est nouvelle ou si son attribut a changé, et dit
    /// si c'est une ARRIVÉE (`nouvelle`) ou un fichier déjà connu qui a bougé.
    static let fenêtreMêmeTéléchargement: TimeInterval = 300

    /// `réécrite` porte l'ancienne quarantaine quand l'examen a conclu au même téléchargement
    /// malgré un événement différent : l'appelant l'écrit au log, pour que la règle se vérifie.
    func examine(_ chemin: String) async -> (arrivée: Arrivée, nouvelle: Bool, réécrite: String?)? {
        guard Self.dossiers(dossierPersonnel).contains(where: { chemin.hasPrefix($0 + "/") }) else { return nil }
        guard FileManager.default.fileExists(atPath: chemin) else { return nil }
        guard var a = décrit(URL(fileURLWithPath: chemin)) else { return nil }
        let ancienne = connues[chemin]
        if let ancienne, ancienne.quarantaine == a.quarantaine, ancienne.taille == a.taille { return nil }
        var nouvelle: Bool
        var réécrite: String? = nil
        if let ancienne {
            nouvelle = !a.quarantaine.isEmpty
                && Self.événement(de: ancienne.quarantaine) != Self.événement(de: a.quarantaine)
            if nouvelle, !ancienne.quarantaine.isEmpty,
               ancienne.téléchargéPar == a.téléchargéPar, ancienne.taille == a.taille,
               a.vueLe.timeIntervalSince(ancienne.vueLe) < Self.fenêtreMêmeTéléchargement {
                nouvelle = false
                réécrite = ancienne.quarantaine
            }
        } else {
            nouvelle = true
        }
        a = await signe(a)
        connues[chemin] = a
        persisteEnDisantLesÉchecs()
        return (a, nouvelle, réécrite)
    }

    /// L'attribut de quarantaine sans son premier champ. Il s'écrit « drapeaux;horodatage;agent;
    /// identifiant » : les drapeaux changent quand Gatekeeper a vu le fichier ouvert, le reste
    /// désigne LE téléchargement et ne change qu'avec un autre.
    nonisolated static func événement(de quarantaine: String) -> String {
        guard let pointVirgule = quarantaine.firstIndex(of: ";") else { return quarantaine }
        return String(quarantaine[quarantaine.index(after: pointVirgule)...])
    }

    /// Signe après coup ce que l'inventaire a laissé sans signature. L'inventaire ne signe pas : il
    /// parcourt 226 fichiers et un codesign par fichier le rendrait interminable. Mais un dossier
    /// d'incident sans signature ne sert à rien, donc on paye la lecture là, une fois, et seulement
    /// pour ce qui peut s'exécuter. Plafond 60 : au delà, une signature de plus n'apprend plus rien
    /// et le gel de la scène doit rester en dessous de quelques secondes.
    static let signaturesParIncident = 60

    func signeCeQuiPeutSExécuter() async -> Int {
        var signées = 0
        for (chemin, a) in connues where a.nature.exécutable && a.signature == nil {
            guard signées < Self.signaturesParIncident else { break }
            guard FileManager.default.fileExists(atPath: chemin) else { continue }
            connues[chemin] = await signe(a)
            signées += 1
        }
        if signées > 0 { persisteEnDisantLesÉchecs() }
        return signées
    }

    /// Les échecs d'écriture depuis le lancement, avec leur raison. Vide en temps normal.
    /// Audit du 18 septembre 2026 : ces deux écritures étaient en `try?`, donc muettes. Si elles
    /// échouaient, l'inventaire des arrivées repartait de zéro au prochain lancement et des
    /// fichiers déjà vus réapparaissaient comme neufs, sans explication.
    private(set) var échecsDÉcriture: [String] = []

    /// Persiste, et garde la raison quand ça rate. Ne jette pas : ces deux appels sont sur des
    /// chemins où l'échec ne doit pas faire perdre la mesure en cours, mais il doit se VOIR.
    ///
    /// REGROUPÉE, AU PLUS UNE FOIS TOUTES LES 2 MINUTES. Rapport de macOS du 24 décembre 2026 : 2,1 Go écrits en 11 minutes et 89 % d'un
    /// cœur, l'inventaire entier réécrit à chaque script d'une compilation. Un plantage perd 2 minutes : au lancement suivant,
    /// `rattrape` reprend ces fichiers comme arrivés pendant l'absence. En quittant, tout est écrit (`écrisMaintenant`).
    ///
    /// PLUS L'INVENTAIRE EST GROS, PLUS ELLE ATTEND. Rapport du 30 décembre 2026 : encore 2,1 Go en 2 h 35 ; l'inventaire en faisait
    /// 55 échantillons sur 200, soit environ 7 Mo à chaque écriture. 10 000 octets par seconde en moyenne : sous la moitié
    /// de la limite de macOS, 24 860 octets par seconde sur une journée. 7 Mo attendent donc 12 minutes, et 1 Mo toujours 2.
    nonisolated static func délaiDÉcriture(octets: Int) -> Duration { .seconds(max(120, octets / 10_000)) }
    private var tailleÉcrite = 0
    private var écritureEnAttente = false

    private func persisteEnDisantLesÉchecs() {
        guard !écritureEnAttente else { return }
        écritureEnAttente = true
        let délai = Self.délaiDÉcriture(octets: tailleÉcrite)
        Task { try? await Task.sleep(for: délai); écrisMaintenant() }
    }

    func écrisMaintenant() {
        guard écritureEnAttente else { return }
        écritureEnAttente = false
        do { try persiste() }
        catch { échecsDÉcriture.append(String(localized: "inventaire des arrivées : \(error.localizedDescription)", comment: "Texte de Vigyl")) }
    }

    func mémorise(_ arrivées: [Arrivée]) throws {
        for a in arrivées { connues[a.chemin] = a }
        try persiste()
    }

    private func persiste() throws {
        let e = JSONEncoder(); e.dateEncodingStrategy = .millisecondsSince1970
        let données = try e.encode(connues.values.sorted { $0.dateFichier > $1.dateFichier })
        try Coffre.remplacer(données, à: fichierConnues)
        tailleÉcrite = données.count
    }
}
