//  VerificationEnLigne.swift
//  Vigyl

import Foundation

/// Une vérification faite, gardée sur le disque : c'est l'historique de la rubrique Bases
/// antivirus, et le détail d'une ligne du journal de bord.
nonisolated struct VérificationFaite: Codable, Sendable, Identifiable, Equatable {
    let id: UUID
    let nom: String
    let chemin: String
    let empreinte: String
    let date: Date
    let réponses: [RéponseService]
    /// Les services sautés et pourquoi (quota en pause, clé refusée).
    let sautés: [String]
    /// Le fichier tel qu'il était à la vérification : il peut avoir été jeté depuis, et le
    /// détail doit rester lisible. nil quand Vigyl ne l'a pas mesuré (fichier déposé à la main).
    let taille: Int?
    let nature: String?
    let téléchargéPar: String?
    let signature: String?
    let teamID: String?
    let venuDuRéseau: Bool
    let àLaDemande: Bool
    /// Les règles d'Apple qui ont réagi : vide, aucune ; nil, le fichier n'est pas passé dessous (une archive,
    /// ou une vérification d'avant le 23 décembre 2026).
    var règles: [String]? = nil

    /// Un service en ligne ou une règle d'Apple : pour la personne, c'est la même réponse, ne l'ouvre pas.
    var dangereux: Bool { reconnu || !(règles ?? []).isEmpty }

    /// Un service au moins le reconnaît, ou le trouve suspect.
    var reconnu: Bool {
        réponses.contains { r in
            switch r.verdict {
            case .reconnu, .suspect: true
            default: false
            }
        }
    }
}

actor VérificationEnLigne {
    /// 24 heures sans redemander la même empreinte : un fichier ne change pas d'empreinte, et une
    /// base n'apprend pas un nouveau verdict en quelques minutes.
    static let mémoire: TimeInterval = 24 * 3600
    /// 15 secondes entre deux demandes à VirusTotal : 60 / 4, sa limite gratuite par minute.
    static let espacementVirusTotal: TimeInterval = 15
    /// La pénalité après un « quota atteint ». abuse.ch annonce jusqu'à 72 heures de blocage pour
    /// les comptes trop gourmands (bandeau du 19 octobre 2026) ; les autres remettent leur compteur
    /// à zéro en 24 heures au plus (OPSWAT, VirusTotal), d'où 1 heure, puis un nouvel essai.
    static func pénalité(_ s: ServiceAntivirus) -> TimeInterval {
        s == .malwareBazaar ? 72 * 3600 : 3600
    }

    private var déjàDemandées: [String: (date: Date, réponses: [RéponseService])] = [:]
    private var enPauseJusquÀ: [ServiceAntivirus: Date] = [:]
    /// L'espacement se mesure à l'horloge monotone : c'est une durée réelle entre deux requêtes.
    private var dernièreDemandeVirusTotal: ContinuousClock.Instant?

    /// `services` : chaque service avec sa clé (vide pour ClamAV). `maintenant` vient de l'horloge
    /// de Vigie, jamais de Date() ici.
    func vérifie(chemin: String, empreinte: String, services: [(ServiceAntivirus, String)],
                 maintenant: Date) async -> (réponses: [RéponseService], sautés: [String], déjàVue: Bool) {
        // La mémoire ne vaut que si elle couvre tous les services branchés : un service ajouté depuis n'a rien dit encore.
        if let d = déjàDemandées[empreinte], maintenant.timeIntervalSince(d.date) < Self.mémoire,
           Set(services.map(\.0)).isSubset(of: d.réponses.map(\.service)) {
            return (d.réponses, [], true)
        }
        var réponses: [RéponseService] = []
        var sautés: [String] = []
        for (s, clé) in services {
            if let fin = enPauseJusquÀ[s], fin > maintenant {
                sautés.append(String(localized: "\(s.nom) en pause jusqu'à \(fin.formatted(date: .omitted, time: .shortened)), quota atteint", comment: "Vérification en ligne"))
                continue
            }
            if s == .clamAV {
                réponses.append(await InterrogationAntivirus.scanneAvecClamAV(chemin))
                continue
            }
            // La place se RÉSERVE avant d'attendre : deux fichiers arrivés ensemble attendaient la même échéance et
            // partaient au même instant, au delà des 4 demandes par minute.
            if s == .virusTotal {
                let place = max(ContinuousClock.now, (dernièreDemandeVirusTotal ?? .now - .seconds(Self.espacementVirusTotal)) + .seconds(Self.espacementVirusTotal))
                dernièreDemandeVirusTotal = place
                try? await Task.sleep(until: place, clock: .continuous)
            }
            let r = await InterrogationAntivirus.interroge(s, empreinte: empreinte, clé: clé)
            if r.verdict == .quotaAtteint { enPauseJusquÀ[s] = maintenant.addingTimeInterval(Self.pénalité(s)) }
            réponses.append(r)
        }
        // Une réponse en erreur, une clé refusée ou un service sauté ne se garde pas : la prochaine arrivée réessaie.
        if sautés.isEmpty, !réponses.contains(where: { if case .erreur = $0.verdict { true } else { $0.verdict == .quotaAtteint || $0.verdict == .cléRefusée } }) {
            déjàDemandées[empreinte] = (maintenant, réponses)
        }
        return (réponses, sautés, false)
    }
}

// MARK: Ce que la vérification veut dire, en mots de tous les jours

/// Une famille de menace reconnue dans le NOM que donne un antivirus. Les éditeurs suivent à peu
/// près la même convention (« MacOS:TNT-A [PUP] », « Trojan.OSX.Adload »). `hypothèse` : une
/// lecture de mots, pas une classification ; elle dit « selon le nom donné », jamais plus.
nonisolated enum FamilleDeMenace: String, CaseIterable, Sendable {
    case indésirable, publicité, chevalDeTroie, porteDérobée, rançon, vol, minage, essai

    /// Les mots du nom qui la désignent, en minuscules.
    var mots: [String] {
        switch self {
        case .indésirable: ["pup", "pua", "riskware", "unwanted", "hacktool", "crack", "keygen"]
        case .publicité: ["adware", "adload"]
        case .chevalDeTroie: ["trojan", "dropper", "downloader"]
        case .porteDérobée: ["backdoor", "rat."]
        case .rançon: ["ransom"]
        case .vol: ["stealer", "spy", "keylog", "amos", "atomic"]
        case .minage: ["miner", "coinmine"]
        case .essai: ["eicar"]
        }
    }

    var explication: String {
        switch self {
        case .indésirable: String(localized: "programme potentiellement indésirable : pas un virus au sens strict, mais un logiciel que ces antivirus déconseillent, souvent une application crackée, un outil de piratage ou un installeur qui modifie le système", comment: "Famille de menace")
        case .publicité: String(localized: "logiciel publicitaire : il affiche des publicités ou détourne le navigateur", comment: "Famille de menace")
        case .chevalDeTroie: String(localized: "cheval de Troie : un programme qui se fait passer pour un autre et installe autre chose en douce", comment: "Famille de menace")
        case .porteDérobée: String(localized: "porte dérobée : il permet à quelqu'un de prendre la main sur le Mac à distance", comment: "Famille de menace")
        case .rançon: String(localized: "rançongiciel : il chiffre les fichiers pour réclamer une rançon", comment: "Famille de menace")
        case .vol: String(localized: "voleur de données : il cherche mots de passe, cookies, portefeuilles", comment: "Famille de menace")
        case .minage: String(localized: "mineur de cryptomonnaie : il se sert du processeur du Mac à l'insu de son propriétaire", comment: "Famille de menace")
        case .essai: String(localized: "fichier d'essai EICAR : un faux virus inoffensif, fait pour tester les antivirus", comment: "Famille de menace")
        }
    }

    static func lues(dans noms: [String]) -> [FamilleDeMenace] {
        let bas = noms.map { $0.lowercased() }
        return allCases.filter { f in bas.contains { nom in f.mots.contains { nom.contains($0) } } }
    }
}

extension VérificationFaite {
    /// Tous les noms de menace donnés, tous services confondus.
    var nomsDeMenace: [String] {
        réponses.flatMap { r in r.détails.filter { $0.genre == .détection }.map(\.valeur) }
            + réponses.compactMap { r in if case .reconnu(_, _, let n) = r.verdict { n } else { nil } }
    }

    /// LE RÉSUMÉ ÉCRIT PAR VIGYL, sans modèle (D13), phrase par phrase, à partir des seules
    /// réponses gardées. Jamais « sain » (D5).
    var résumé: [String] {
        var p: [String] = []
        let reconnus = réponses.filter { if case .reconnu = $0.verdict { true } else if case .suspect = $0.verdict { true } else { false } }
        for r in reconnus {
            if case .reconnu(let m?, let sur?, _) = r.verdict {
                p.append(m == 1 ? String(localized: "\(r.service.nom) : un seul antivirus sur les \(sur) qui ont lu ce fichier le reconnaît.", comment: "Résumé d'une vérification")
                    : String(localized: "\(r.service.nom) : \(m) antivirus sur les \(sur) qui ont lu ce fichier le reconnaissent.", comment: "Résumé d'une vérification"))
            } else {
                p.append(String(localized: "\(r.service.nom) le reconnaît.", comment: "Résumé d'une vérification"))
            }
        }
        if let règles, !règles.isEmpty {
            p.append(String(localized: "Une règle écrite par Apple contre les logiciels malveillants le reconnaît : \(règles.joined(separator: ", ")).", comment: "Résumé d'une vérification"))
        }
        let familles = FamilleDeMenace.lues(dans: nomsDeMenace)
        if let première = familles.first {
            let liste = familles.map(\.explication)
            _ = première
            p.append(String(localized: "D'après les noms donnés : \(liste.joined(separator: " ; ")).", comment: "Résumé d'une vérification"))
        }
        let règles = réponses.flatMap { $0.détails.filter { $0.genre == .règle } }
        if let r = règles.first {
            p.append(règles.count == 1
                ? String(localized: "Pendant son analyse dans un bac à sable, il a déclenché une règle de comportement : « \(r.valeur) ».", comment: "Résumé d'une vérification")
                : String(localized: "Pendant son analyse dans un bac à sable, il a déclenché \(règles.count) règles de comportement, dont « \(r.valeur) ».", comment: "Résumé d'une vérification"))
        }
        let inconnus = réponses.filter { $0.verdict == .inconnu }.map(\.service.nom)
        if !inconnus.isEmpty {
            p.append(String(localized: "\(inconnus.joined(separator: " et ")) ne connaissent pas ce fichier : ces bases ne savent que ce qu'on leur a envoyé, et personne ne le leur a envoyé. Ça ne dit rien, ni en bien ni en mal.", comment: "Résumé d'une vérification"))
        }
        if let c = réponses.first(where: { $0.service == .clamAV }), case .rienTrouvé = c.verdict {
            p.append(reconnu
                ? String(localized: "ClamAV l'a lu sur ton Mac sans le reconnaître : ses signatures ne couvrent pas ce que les autres ont trouvé.", comment: "Résumé d'une vérification")
                : String(localized: "ClamAV l'a lu sur ton Mac sans le reconnaître.", comment: "Résumé d'une vérification"))
        }
        p.append(dangereux
            ? String(localized: "Ne l'ouvre pas et ne l'installe pas. Le mettre à la corbeille est sans risque.", comment: "Résumé d'une vérification")
            : String(localized: "Aucun service ne le reconnaît. Ce n'est pas une preuve qu'il est sûr : un fichier tout neuf n'est connu de personne.", comment: "Résumé d'une vérification"))
        return p
    }
}
