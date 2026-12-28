//  LecteurFlux.swift
//  Vigyl, le bout du canal qui vit dans l'APP : il lit ce que la racine a écrit.
//
//  Il ne fait qu'une chose : lire les lignes ajoutées depuis sa dernière lecture, dans le
//  fichier du jour, et les rendre. Il n'écrit jamais dans ce dossier, et il ne fait confiance
//  à une ligne que si elle a exactement le nombre de champs attendu.

import Foundation

/// Un flux tel que l'extension l'a vu. Type valeur `nonisolated` : il traverse une tâche
/// détachée puis l'acteur principal, et une conformance Sendable qui ne voyage pas est le
/// piège numéro un de ce projet sous SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor.
nonisolated struct FluxVu: Sendable, Hashable {
    let application: String
    let adresse: String
    let port: Int
    let protocole: Int
    let sortant: Bool
    let horodatage: Date
    let bloqué: Bool
    /// Vrai pour un relevé d'octets sur un flux déjà annoncé (genre O), faux pour un flux
    /// nouveau. Un relevé ne compte pas comme un flux de plus.
    let estRelevéOctets: Bool
    let genre: String
    /// Vrai pour une ligne de diagnostic : elle ne compte ni comme flux ni comme octets.
    var estDiagnostic: Bool { !(estRelevéOctets || genre == "S" || genre == "E") }

    /// D : le filtre démarre, octets entrants = applications bloquées dans sa configuration.
    /// F : le filtre s'arrête, octets entrants = code de raison d'Apple, brut.
    /// R : règle nouvelle appliquée aux flux vivants, application = celle qui vient d'être
    ///     bloquée, octets entrants = flux vivants qui reçoivent drop, octets sortants = flux
    ///     suivis au total par l'extension à cet instant.
    /// P : flux d'une application déjà bloquée revenus dans un rapport, coupés à leur tour (version 10),
    ///     octets entrants = flux coupés, octets sortants = flux suivis au total.
    /// I : identité d'un flux, écrite une fois par paire nouvelle (17 septembre 2026).
    ///     application = l'identifiant vu par la règle, adresse = le chemin du processus qui a
    ///     ouvert la connexion, suivi de « POUR » et du chemin de l'application quand les deux
    ///     diffèrent, octets entrants = 1 dans ce cas, 0 sinon.
    /// G : appartenance, écrite une fois par paire nouvelle (17 septembre 2026) :
    ///     application = l'émetteur, adresse = l'application qui l'englobe. Sert à compter les
    ///     flux d'un assistant sous l'application que la règle nomme.
    /// N : nom d'hôte donné par le système pour un flux (17 septembre 2026), application =
    ///     l'émetteur, adresse = « nom POUR adresse », octets entrants = flux nommés depuis le
    ///     démarrage du filtre, octets sortants = flux vus. Observation seule.
    /// T : temps passé dans `handleNewFlow`, en microsecondes, sur les 500 derniers flux
    ///     (17 septembre 2026). Octets entrants = moyenne, sortants = maximum.
    /// C : une connexion déjà vivante que la règle vient de tuer (18 septembre 2026). Diagnostic
    ///     et non flux : elle a déjà été annoncée à son ouverture, la compter comme un flux neuf
    ///     doublerait les totaux de l'application. application = l'émetteur, adresse et port =
    ///     l'extrémité coupée, verdict B.
    /// Tous les genres admis. Une ligne d'un autre genre est illisible : avant le 10 septembre
    /// 2026, un genre inconnu était lu comme un flux entrant, donc compté à tort.
    static let genresConnus: Set<String> = ["S", "E", "O", "D", "F", "R", "P", "I", "G", "N", "T", "C"]
    let octetsEntrants: Int
    let octetsSortants: Int

    static func extrémité(adresse: String, port: Int) -> String {
        adresse.contains(":") ? "[\(adresse)]:\(port)" : "\(adresse):\(port)"
    }

    var extrémité: String { Self.extrémité(adresse: adresse, port: port) }

    /// LA CLÉ QUI DÉCIDE SI UN FLUX S'ÉCRIT AU LOG, SANS LE PORT QUAND IL EST ÉPHÉMÈRE.
    static let débutPlageDynamique = 49152
    var cléDeTrace: String {
        if !sortant { return "\(application)|\(adresse)|E" }
        if port >= Self.débutPlageDynamique { return "\(application)|\(adresse)|S-dyn" }
        return "\(application)|\(adresse)|\(port)|S"
    }

    /// 6 et 17 sont les numéros IANA de TCP et UDP. Tout le reste est rendu brut,
    /// on n'invente pas un nom pour un numéro qu'on ne connaît pas.
    var nomProtocole: String {
        switch protocole {
        case 6: "TCP"
        case 17: "UDP"
        default: String(localized: "protocole \(protocole)", comment: "Numéro de protocole IP sans nom")
        }
    }

    /// Une ligne du fichier, neuf champs séparés par des tabulations, dans l'ordre écrit par
    /// l'extension : horodatage, genre (S, E ou O), application, adresse, port, protocole,
    /// verdict, octets entrants, octets sortants. Une ligne qui n'a pas neuf champs, ou dont
    /// un nombre ne se lit pas, est ignorée et comptée : on ne devine jamais ce qu'une ligne
    /// tronquée voulait dire.
    init?(ligne: Substring) {
        let champs = ligne.split(separator: "\t", omittingEmptySubsequences: false)
        guard champs.count == 9,
              let t = Double(champs[0]),
              let port = Int(champs[4]),
              let protocole = Int(champs[5]),
              let entrants = Int(champs[7]),
              let sortants = Int(champs[8]),
              Self.genresConnus.contains(String(champs[1])) else { return nil }
        horodatage = Date(timeIntervalSince1970: t)
        genre = String(champs[1])
        estRelevéOctets = champs[1] == "O"
        sortant = champs[1] == "S"
        octetsEntrants = entrants
        octetsSortants = sortants
        // Les binaires d'Apple arrivent avec un préfixe d'équipe vide, donc un point en tête :
        // « .com.apple.apsd ». Mesuré le 9 septembre 2026. On retire ce point, et seulement lui.
        // Depuis la version 11 l'extension le retire elle même ; ce retrait reste pour les lignes
        // écrites avant, relues depuis le fichier du jour.
        let brut = champs[2]
        let sansPoint = brut.hasPrefix(".") ? String(brut.dropFirst()) : String(brut)
        application = ÉmetteurVu.paquet(de: sansPoint)
        // Genre G : le champ d'adresse porte l'application ENGLOBANTE, un identifiant lui aussi.
        // Sans cette ligne, une appartenance écrite par une ancienne version pointerait vers un
        // nom qui n'existe plus, et le regroupement se ferait sous une application fantôme.
        adresse = champs[1] == "G" ? ÉmetteurVu.paquet(de: String(champs[3])) : String(champs[3])
        self.port = port
        self.protocole = protocole
        bloqué = champs[6] == "B"
    }

    /// Une ligne S, E ou O déjà lue par `LecteurRapide`.
    init(application: String, adresse: String, port: Int, protocole: Int, sortant: Bool, horodatage: Date, bloqué: Bool,
         genre: String, octetsEntrants: Int, octetsSortants: Int) {
        self.application = application; self.adresse = adresse; self.port = port; self.protocole = protocole
        self.sortant = sortant; self.horodatage = horodatage; self.bloqué = bloqué; self.genre = genre
        estRelevéOctets = genre == "O"
        self.octetsEntrants = octetsEntrants; self.octetsSortants = octetsSortants
    }
}

nonisolated struct LecteurRapide {
    /// 100 000 noms : une journée de torrent en voit 60 000. Au delà la table repart à vide.
    private static let nomsMaximum = 100_000
    private var applications: [Int: String] = [:]
    private var adresses: [Int: String] = [:]

    mutating func flux(_ l: UnsafeRawBufferPointer) -> FluxVu? {
        // Les huit tabulations. Une neuvième, ou moins de huit : une autre règle décide.
        var bornes: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0), n = 0
        for i in 0..<l.count where l[i] == 0x09 {
            switch n { case 0: bornes.0 = i; case 1: bornes.1 = i; case 2: bornes.2 = i; case 3: bornes.3 = i
                       case 4: bornes.4 = i; case 5: bornes.5 = i; case 6: bornes.6 = i; case 7: bornes.7 = i; default: return nil }
            n += 1
        }
        guard n == 8, bornes.1 == bornes.0 + 2 else { return nil }
        let g = l[bornes.0 + 1]
        guard g == 0x4F || g == 0x53 || g == 0x45,                                  // O, S, E
              let t = Self.instant(l, 0, bornes.0),
              let port = Self.entier(l, bornes.3 + 1, bornes.4), let protocole = Self.entier(l, bornes.4 + 1, bornes.5),
              let entrants = Self.entier(l, bornes.6 + 1, bornes.7), let sortants = Self.entier(l, bornes.7 + 1, l.count) else { return nil }
        let a = Self.nom(UnsafeRawBufferPointer(rebasing: l[(bornes.1 + 1)..<bornes.2]), &applications) { s in
            ÉmetteurVu.paquet(de: s.hasPrefix(".") ? String(s.dropFirst()) : s)
        }
        let d = Self.nom(UnsafeRawBufferPointer(rebasing: l[(bornes.2 + 1)..<bornes.3]), &adresses) { $0 }
        return FluxVu(application: a, adresse: d, port: port, protocole: protocole, sortant: g == 0x53,
                      horodatage: Date(timeIntervalSince1970: t), bloqué: bornes.6 == bornes.5 + 2 && l[bornes.5 + 1] == 0x42,
                      genre: g == 0x4F ? "O" : g == 0x53 ? "S" : "E", octetsEntrants: entrants, octetsSortants: sortants)
    }

    private static func nom(_ o: UnsafeRawBufferPointer, _ table: inout [Int: String], _ fabrique: (String) -> String) -> String {
        var h = Hasher(); h.combine(bytes: o); let clé = h.finalize()
        if let s = table[clé] { return s }
        if table.count >= nomsMaximum { table.removeAll(keepingCapacity: true) }
        let s = fabrique(String(decoding: o, as: UTF8.self))
        table[clé] = s
        return s
    }
    /// 18 chiffres au plus : au delà, l'autre chemin décide.
    private static func entier(_ l: UnsafeRawBufferPointer, _ a: Int, _ z: Int) -> Int? {
        guard z > a, z - a <= 18 else { return nil }
        var v = 0
        for i in a..<z { let c = l[i]; guard c >= 0x30, c <= 0x39 else { return nil }; v = v * 10 + Int(c - 0x30) }
        return v
    }
    /// « 1798398465.918 » : trois décimales, écrites par « %.3f ».
    private static func instant(_ l: UnsafeRawBufferPointer, _ a: Int, _ z: Int) -> Double? {
        guard z - a > 4, l[z - 4] == 0x2E, let s = entier(l, a, z - 4), let ms = entier(l, z - 3, z) else { return nil }
        return Double(s * 1000 + ms) / 1000
    }
}

nonisolated struct LectureFlux: Sendable {
    let flux: [FluxVu]
    let lignesIllisibles: Int
    let fichier: String
    /// Vrai pour la toute première lecture de la session : ces lignes ont été écrites avant que
    /// l'app démarre, parfois des heures avant. Elles comptent dans l'agrégat, elles ne se
    /// tracent pas dans le journal chaîné, qui les horodaterait toutes à l'instant du lancement.
    /// Mesuré le 17 septembre 2026 à 14:42:46 : des centaines de lignes « écrit à 11:33… »
    /// injectées d'un coup, et un journal à 23464 lignes.
    let rattrapage: Bool
    /// Octets consommés dans cette lecture. Au rattrapage, c'est la taille du fichier du jour :
    /// la seule mesure du volume que Narc écrit, et elle ne coûte rien puisqu'on vient de le lire.
    let octetsLus: Int
    /// Le fichier de jour que l'extension a quitté pendant cette lecture, lu jusqu'au bout avant
    /// de passer au suivant. Nil le reste du temps.
    var basculeDepuis: String? = nil
    var msDisque = 0
}

nonisolated final class LecteurFlux: @unchecked Sendable {

    /// Recopie de JournalFlux.dossier, côté extension. Le chemin est fixe et se relit d'un
    /// coup d'œil ; le partager par un dossier commun aux deux cibles coûterait plus qu'il
    /// ne rapporte pour une constante.
    static let dossier = "/Library/Application Support/Vigyl/Narc"

    /// Position déjà lue dans le fichier courant, et son nom. Quand le jour change,
    /// on repart de zéro sur le nouveau fichier ; l'ancien a été lu jusqu'au bout au
    /// battement précédent, à dix secondes près.
    private var fichierCourant = ""
    private var position: UInt64 = 0
    /// Vrai tant qu'aucune lecture n'a abouti dans cette session. La première lecture rend le
    /// fichier du jour déjà écrit, donc du passé ; tout ce qui suit est du direct, y compris au
    /// changement de jour, où le fichier neuf ne contient que des lignes postérieures.
    private var premièreLecture = true
    private var msDisque = 0
    private var rapide = LecteurRapide()

    private static let formatJour: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = .current
        return f
    }()

    /// Les noms de fichiers de jour présents dans le dossier de l'extension, triés : la forme
    /// yyyy-MM-dd se trie comme une date. Vide si le dossier ne se liste pas.
    static func fichiersDeJour() -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: dossier)) ?? [])
            .filter { $0.hasSuffix(".tsv") && $0.count == "yyyy-MM-dd.tsv".count }
            .sorted()
    }

    /// Lit ce qui a été ajouté depuis la dernière fois. Jette si le fichier existe et ne se
    /// lit pas : un échec de lecture n'est jamais une donnée vide. Rend une lecture vide,
    /// sans jeter, si le fichier du jour n'existe pas encore : avant le premier flux du jour,
    /// il n'y a rien à lire, et ce n'est pas une panne.
    var prochaineEstUnRattrapage: Bool { premièreLecture }

    /// `consommateur` : chaque ligne lue lui est passée au lieu d'être gardée dans `flux`. Voir
    /// `Vigie.ajoute(_:à:seuilSonde:)` : le rattrapage du 9 octobre 2026 a gardé 3,3 millions de
    /// lignes en mémoire avant de les compter.
    func litLesNouveautés(maintenant: Date, consommateur: ((FluxVu) -> Void)? = nil) throws -> LectureFlux {
        let présents = Self.fichiersDeJour()
        let rattrapage = premièreLecture
        // Premier passage : le plus récent, ou à défaut celui que nomme l'horloge.
        if fichierCourant.isEmpty {
            fichierCourant = présents.last ?? Self.formatJour.string(from: maintenant) + ".tsv"
            position = 0
        }
        msDisque = 0
        var lu = try lis(fichierCourant, consommateur)
        var basculeDepuis: String?
        // Un fichier plus récent, ou un fichier nommé par l'horloge qui n'existe pas alors qu'un
        // autre existe : dans les deux cas, c'est l'autre que l'extension écrit.
        if let plusRécent = présents.last, plusRécent != fichierCourant,
           plusRécent > fichierCourant || !présents.contains(fichierCourant) {
            basculeDepuis = fichierCourant
            fichierCourant = plusRécent
            position = 0
            let suite = try lis(plusRécent, consommateur)
            lu = (lu.flux + suite.flux, lu.illisibles + suite.illisibles, lu.octets + suite.octets)
        }
        premièreLecture = false
        return LectureFlux(flux: lu.flux, lignesIllisibles: lu.illisibles,
                           fichier: "\(Self.dossier)/\(fichierCourant)",
                           rattrapage: rattrapage, octetsLus: lu.octets, basculeDepuis: basculeDepuis,
                           msDisque: msDisque)
    }

    /// Lit les lignes COMPLÈTES ajoutées à `nom` depuis `position`, et avance la position.
    private static let tailleDUnMorceau = 8 << 20

    private func lis(_ nom: String, _ consommateur: ((FluxVu) -> Void)?) throws -> (flux: [FluxVu], illisibles: Int, octets: Int) {
        let chemin = "\(Self.dossier)/\(nom)"
        // Pas de fichier, donc rien à lire : ce qui apparaîtra ensuite sera du direct.
        guard FileManager.default.fileExists(atPath: chemin) else { return ([], 0, 0) }
        let poignée = try FileHandle(forReadingFrom: URL(fileURLWithPath: chemin))
        defer { try? poignée.close() }     // fermeture de poignée : le seul try? admis
        try poignée.seek(toOffset: position)
        // PAR MORCEAUX DE 8 Mo. Le fichier du jour atteint 400 Mo un jour de torrent, et tout était lu
        // d'un coup : 543 Mo d'empreinte mémoire au lancement, le 26 décembre 2026. Les lignes lues sont
        // confiées au consommateur puis oubliées, un morceau suffit donc en mémoire. 8 Mo : 60 000
        // lignes environ, et cinquante lectures pour le plus gros fichier vu.
        //
        // LIGNE PAR LIGNE, SUR LES OCTETS. Avant le 14 octobre 2026, tout le fichier devenait UNE
        // chaîne (220,4 Mo le 9 octobre), puis un tableau de 3,3 millions de morceaux, puis autant
        // de `FluxVu` : trois copies de la journée en mémoire à la fois. Le rapport de macOS du
        // 10 octobre à 23:31 (JetsamEvent) montre Vigyl à 1,81 Go résidents.
        var flux: [FluxVu] = []
        var illisibles = 0
        var consommés = 0
        var reste = Data()
        while true {
            // Chaque morceau relâché avant le suivant : FileHandle rend des objets d'Objective C.
            let fini: Bool = try autoreleasepool {
                let avantDisque = ContinuousClock.now
                let morceau = try poignée.read(upToCount: Self.tailleDUnMorceau) ?? Data()
                let d = avantDisque.duration(to: .now)
                msDisque += Int(d.components.seconds * 1000 + d.components.attoseconds / 1_000_000_000_000_000)
                guard !morceau.isEmpty else { return true }
                reste.append(morceau)
                // On ne consomme que les lignes COMPLÈTES. Une ligne sans saut de ligne final est en
                // cours d'écriture par la racine : on la laisse pour le prochain passage.
                guard let dernierSaut = reste.lastIndex(of: 0x0A) else { return false }
                let complet = reste[reste.startIndex...dernierSaut]
                complet.withUnsafeBytes { octets in
                    var début = 0
                    while début < octets.count {
                        let saut = memchr(octets.baseAddress! + début, 0x0A, octets.count - début).map { octets.baseAddress!.distance(to: UnsafeRawPointer($0)) } ?? octets.count
                        if saut > début {
                            let ligne = UnsafeRawBufferPointer(rebasing: octets[début..<saut])
                            if let f = rapide.flux(ligne) ?? FluxVu(ligne: String(decoding: ligne, as: UTF8.self)[...]) {
                                if let consommateur { consommateur(f) } else { flux.append(f) }
                            } else {
                                illisibles += 1
                            }
                        }
                        début = saut + 1
                    }
                }
                consommés += complet.count
                position += UInt64(complet.count)
                reste = Data(reste[(dernierSaut + 1)...])
                return morceau.count < Self.tailleDUnMorceau
            }
            if fini { break }
        }
        return (flux, illisibles, consommés)
    }
}
