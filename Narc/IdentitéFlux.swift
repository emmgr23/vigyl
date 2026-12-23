//  IdentitéFlux.swift
//  Narc, capteur 5 de Vigyl : le réseau sortant
//
//  EN PRODUCTION DEPUIS LE 18 SEPTEMBRE 2026, SUR LE CHEMIN LE PLUS CHAUD DU CAPTEUR 5.
//  `FiltreNarc` l'appelle trois fois, dont `IdentitéFlux.jetons(flow)` à chaque nouveau flux.
//
//  Cet en-tête a dit « sonde de l'étape 1, rien ne l'appelle encore » pendant deux jours après
//  que le branchement a été fait. Relevé le 20 septembre 2026 : un commentaire périmé dans le
//  capteur 5 est un piège pour qui le relira dans trois semaines, exactement comme la raison de
//  migration de Shield qui annonçait « sfltool → launchctl » pour un changement sans rapport.
//
//  Ce qu'il prouve, et qui reste vrai : les deux jetons d'audit d'un flux existent sur macOS 27,
//  et on en tire le chemin du programme, donc l'application qui l'englobe.
//
//  Documentation Apple lue le 17 septembre 2026 :
//  - NEFilterFlow.sourceAppAuditToken, macOS 10.15 et suivants.
//  - NEFilterFlow.sourceProcessAuditToken, macOS 13 et suivants : « In cases where a system
//    process creates the connection on behalf of a source app, this value is different from
//    sourceAppAuditToken. »
//  - SecCodeCopyGuestWithAttributes, SecCodeCopyStaticCode, SecCodeCopyPath, macOS 10.0 et
//    suivants. Pour un paquet, SecCodeCopyPath rend le dossier du paquet entier.

import Foundation
import NetworkExtension
import Security

enum IdentitéFlux {

    /// Les deux identités d'un flux, telles que le système les donne.
    /// `application` : celle pour le compte de qui la connexion est ouverte.
    /// `processus` : celui qui l'a réellement ouverte. Les deux diffèrent quand un service
    /// système travaille pour une application, c'est la famille du cas Messages.
    nonisolated static func jetons(_ flux: NEFilterFlow) -> (application: Data?, processus: Data?) {
        (flux.sourceAppAuditToken, flux.sourceProcessAuditToken)
    }

    /// Chemin du programme désigné par un jeton d'audit, ou `nil` si le système ne répond pas.
    /// Un refus reste un refus : il ne devient jamais une donnée vide.
    nonisolated static func chemin(pourJetonDAudit jeton: Data) -> String? {
        let attributs = [kSecGuestAttributeAudit: jeton as CFData] as CFDictionary
        // 0 : kSecCSDefaultFlags, aucun drapeau particulier demandé.
        let drapeauxParDéfaut = SecCSFlags(rawValue: 0)

        var code: SecCode?
        guard SecCodeCopyGuestWithAttributes(nil, attributs, drapeauxParDéfaut, &code) == errSecSuccess,
              let code else { return nil }

        var statique: SecStaticCode?
        guard SecCodeCopyStaticCode(code, drapeauxParDéfaut, &statique) == errSecSuccess,
              let statique else { return nil }

        var emplacement: CFURL?
        guard SecCodeCopyPath(statique, drapeauxParDéfaut, &emplacement) == errSecSuccess,
              let emplacement = emplacement as URL? else { return nil }

        return emplacement.path
    }

    /// Identifiant d'un paquet, dans le FORMAT que rend `sourceAppIdentifier` : l'équipe, un
    /// point, puis l'identifiant de signature. Une application d'Apple n'a pas d'équipe, elle rend
    /// donc son identifiant seul, comme l'extension le fait déjà pour l'émetteur depuis la
    /// version 11. Sans ce format commun, une règle posée sur « KL8N8XSYF4.com.brave.Browser » ne
    /// reconnaîtrait pas le paquet /Applications/Brave Browser.app.
    nonisolated static func identifiant(dePaquet chemin: String) -> String? {
        let drapeauxParDéfaut = SecCSFlags(rawValue: 0)
        var statique: SecStaticCode?
        guard SecStaticCodeCreateWithPath(URL(fileURLWithPath: chemin) as CFURL,
                                          drapeauxParDéfaut, &statique) == errSecSuccess,
              let statique else { return nil }

        // kSecCSSigningInformation : sans ce drapeau, l'équipe n'est pas dans le dictionnaire.
        var infos: CFDictionary?
        guard SecCodeCopySigningInformation(statique, SecCSFlags(rawValue: kSecCSSigningInformation),
                                            &infos) == errSecSuccess,
              let dictionnaire = infos as? [String: Any],
              let signature = dictionnaire[kSecCodeInfoIdentifier as String] as? String else { return nil }

        // L'identifiant de signature SEUL, sans le préfixe d'équipe. Jusqu'au 18 septembre 2026
        // cette fonction collait l'équipe devant, alors que `sourceAppIdentifier` la donne tantôt
        // avec, tantôt sans, selon le chemin par lequel le flux arrive. Un même programme portait
        // donc deux identifiants, et une règle posée sur l'un ne coupait pas l'autre.
        //
        // C'est exactement le défaut du 10 septembre 2026 avec le point en tête des binaires
        // d'Apple, et c'est la même correction : une seule forme de nom, posée à la SOURCE, pour
        // que la règle, le compteur, le fichier et l'écran parlent du même.
        return signature
    }

    /// Retire un préfixe d'équipe s'il y en a un. Recopiée dans l'app sous le nom
    /// `ÉmetteurVu.paquet(de:)` : les deux doivent rester d'accord, l'extension et l'app ne
    /// partagent aucun code.
    /// 10 : un préfixe d'équipe fait exactement dix caractères, majuscules et chiffres.
    nonisolated static func sansPréfixeDÉquipe(_ identifiant: String) -> String {
        guard let point = identifiant.firstIndex(of: ".") else { return identifiant }
        let préfixe = identifiant[identifiant.startIndex..<point]
        guard préfixe.count == 10, préfixe.allSatisfy({ $0.isUppercase || $0.isNumber }) else { return identifiant }
        return String(identifiant[identifiant.index(after: point)...])
    }

    /// Application englobante d'un chemin : le paquet `.app` le plus haut en remontant.
    /// Le plus haut, et non le premier trouvé, parce qu'un paquet en contient d'autres :
    /// l'assistant de Brave vit sous `Brave Browser.app/Contents/Frameworks/`, et c'est à
    /// `Brave Browser.app` qu'il doit être rattaché.
    nonisolated static func applicationEnglobante(de chemin: String) -> String? {
        var dossier = URL(fileURLWithPath: chemin)
        var plusHaut: String?
        // On remonte jusqu'à la racine « / », soit une vingtaine de niveaux au plus en pratique.
        while dossier.path != "/" {
            if dossier.pathExtension == "app" { plusHaut = dossier.path }
            dossier = dossier.deletingLastPathComponent()
        }
        return plusHaut
    }
}


/// Le cache des identités, partagé par tous les flux. Sans lui, chaque connexion demanderait au
/// système de résoudre un jeton, soit 1 300 demandes par minute (mesuré le 9 septembre 2026).
nonisolated final class RésolveurIdentité: @unchecked Sendable {

    private let verrou = NSLock()
    /// Chemin déjà trouvé pour un jeton d'audit. Un jeton désigne un processus précis : tant que
    /// ce processus vit, la réponse ne change pas.
    private var chemins: [Data: String] = [:]
    /// Paires déjà écrites dans le journal. Une ligne par paire nouvelle, jamais une par flux.
    private var paires: Set<String> = []
    /// Identifiant de l'application englobante par jeton. Une chaîne vide veut dire « résolu, il
    /// n'y en a pas » : c'est une réponse, pas une absence de réponse.
    private var englobants: [Data: String] = [:]
    /// 2 000 : au delà, on repart de zéro plutôt que de grossir sans fin. Un Mac allumé plusieurs
    /// jours voit des milliers de processus courts, et ce cache vit dans une extension système.
    private static let tailleMaximale = 2000

    /// Le chemin du programme désigné par ce jeton, ou `nil` si le système ne répond pas.
    /// À n'appeler que hors du chemin du verdict : la résolution passe par Security.
    func chemin(pour jeton: Data) -> String? {
        verrou.lock()
        let connu = chemins[jeton]
        verrou.unlock()
        if let connu { return connu }

        guard let trouvé = IdentitéFlux.chemin(pourJetonDAudit: jeton) else { return nil }

        verrou.lock()
        if chemins.count >= Self.tailleMaximale { chemins.removeAll(keepingCapacity: true) }
        chemins[jeton] = trouvé
        verrou.unlock()
        return trouvé
    }

    /// Identifiant de l'application englobante déjà trouvé pour ce jeton, une chaîne vide si la
    /// résolution a déjà répondu « aucune », et une chaîne vide aussi tant qu'elle n'a pas
    /// répondu. Lecture de dictionnaire seulement : c'est la SEULE des trois qui a le droit
    /// d'être appelée sur le chemin du verdict.
    func englobantConnu(pour jeton: Data) -> String {
        verrou.lock()
        defer { verrou.unlock() }
        return englobants[jeton] ?? ""
    }

    /// Résout l'application englobante d'un jeton et la retient, y compris quand il n'y en a
    /// aucune : une réponse négative gardée évite de redemander à Security pour chaque flux
    /// d'un démon qui ne vit dans aucun paquet, et il y en a des centaines.
    func englobant(pour jeton: Data) -> String {
        verrou.lock()
        let connu = englobants[jeton]
        verrou.unlock()
        if let connu { return connu }

        var trouvé = ""
        if let chemin = chemin(pour: jeton),
           let paquet = IdentitéFlux.applicationEnglobante(de: chemin),
           let identifiant = IdentitéFlux.identifiant(dePaquet: paquet) {
            trouvé = identifiant
        }

        verrou.lock()
        if englobants.count >= Self.tailleMaximale { englobants.removeAll(keepingCapacity: true) }
        englobants[jeton] = trouvé
        verrou.unlock()
        return trouvé
    }

    /// Les deux jetons d'un flux, dans l'ordre : le processus d'abord, l'application source
    /// ensuite. Le repli n'est pas théorique : une résolution DNS est ouverte par
    /// `/usr/sbin/mDNSResponder`, qui ne vit dans aucun paquet, alors que le jeton d'application
    /// désigne l'assistant de Brave (mesuré le 17 septembre 2026). Sans ce repli, le DNS d'une
    /// application échapperait à une règle posée sur cette application.
    func englobantConnu(pour jetons: (application: Data?, processus: Data?)) -> String {
        let parLeProcessus = jetons.processus.map { englobantConnu(pour: $0) } ?? ""
        if !parLeProcessus.isEmpty { return parLeProcessus }
        return jetons.application.map { englobantConnu(pour: $0) } ?? ""
    }

    func englobant(pour jetons: (application: Data?, processus: Data?)) -> String {
        let parLeProcessus = jetons.processus.map { englobant(pour: $0) } ?? ""
        if !parLeProcessus.isEmpty { return parLeProcessus }
        return jetons.application.map { englobant(pour: $0) } ?? ""
    }

    /// L'instant où les paires retenues cessent de valoir, c'est à dire la prochaine minuit
    /// locale. Calculé une fois par jour, comparé à chaque appel : une comparaison de dates
    /// coûte moins qu'un formatage, et cet appel se fait des milliers de fois par heure.
    private var bascule: Date = .distantPast

    /// Vrai la première fois que cette paire est vue DANS LA JOURNÉE EN COURS, faux ensuite.
    ///
    /// Le découpage par jour n'est pas cosmétique. L'app reconstruit ses tables à partir du SEUL
    /// fichier du jour, relu depuis minuit ; une paire écrite hier ne figure pas dans le fichier
    /// d'aujourd'hui, et sans cet oubli elle ne serait jamais réécrite. Mesuré le 18 septembre
    /// 2026, extension chargée depuis la veille : 2 lignes d'appartenance dans la journée là où
    /// il en fallait des dizaines, et 139 noms d'hôte pour 1174 correspondants. Brave, Discord et
    /// Claude n'avaient donc ni nom ni regroupement, alors que l'extension les connaissait.
    ///
    /// On oublie, on ne réémet pas : les lignes se réécrivent d'elles mêmes au fil des flux
    /// suivants, sans rafale à minuit et sans rien de lourd sur une file.
    func estNouvelle(_ paire: String) -> Bool {
        verrou.lock()
        defer { verrou.unlock() }
        let maintenant = Date()
        if maintenant >= bascule {
            paires.removeAll(keepingCapacity: true)
            let minuit = Calendar.current.startOfDay(for: maintenant)
            // Par le calendrier et non par 86400 : une journée de changement d'heure en fait
            // 82 800 ou 90 000, et la bascule doit tomber avec celle du nom de fichier, qui suit
            // le même calendrier local.
            bascule = Calendar.current.date(byAdding: .day, value: 1, to: minuit) ?? maintenant.addingTimeInterval(3600)
        }
        if paires.count >= Self.tailleMaximale { paires.removeAll(keepingCapacity: true) }
        return paires.insert(paire).inserted
    }
}
