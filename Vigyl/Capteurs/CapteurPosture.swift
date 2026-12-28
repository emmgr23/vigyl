//  CapteurPosture.swift
//  Vigyl
//
//  Capteur 3. Le terrain qui rend une attaque possible, et l'état de tes propres défenses.
//  Chaque contrôle est une commande d'Apple lancée depuis l'app, sa sortie est la trace.
//  M2 du 5 septembre 2026 : les commandes répondent sans privilège hors bac à sable ;
//  une clé absente n'est pas « désactivé », elle est un état à part.

import Foundation

/// Ce qu'un contrôle a vu. Quatre cas, chacun distinguable des autres.
nonisolated enum VerdictContrôle: Sendable, Equatable {
    case bon(String)            // la valeur mesurée est celle attendue
    case àRegarder(String)      // la valeur mesurée n'est pas celle attendue
    case cléAbsente(String)     // le réglage n'existe pas sur cette machine, on ne conclut rien
    case aveugle(RaisonAveugle) // la commande n'a pas répondu, on ne conclut rien

    var texte: String {
        switch self {
        case .bon(let v), .àRegarder(let v), .cléAbsente(let v): v
        case .aveugle(let r): r.texte
        }
    }
}

extension VerdictContrôle {
    /// Forme sérialisée, « genre|texte », pour persister les derniers verdicts sans en faire un type Codable de plus.
    var texteSérialisé: String {
        switch self {
        case .bon(let v): "bon|\(v)"
        case .àRegarder(let v): "àRegarder|\(v)"
        case .cléAbsente(let v): "cléAbsente|\(v)"
        case .aveugle(let r): "aveugle|\(r.texte)"
        }
    }

    init?(texteSérialisé: String) {
        let parts = texteSérialisé.split(separator: "|", maxSplits: 1).map(String.init)
        guard parts.count == 2 else { return nil }
        switch parts[0] {
        case "bon": self = .bon(parts[1])
        case "àRegarder": self = .àRegarder(parts[1])
        case "cléAbsente": self = .cléAbsente(parts[1])
        case "aveugle": self = .aveugle(.erreur(parts[1]))
        default: return nil
        }
    }
}

nonisolated struct Contrôle: Identifiable, Sendable, Equatable {
    let id: String
    let nom: String
    let pourquoi: String          // ce que ce contrôle protège, en une phrase
    let commande: String
    let verdict: VerdictContrôle
    let trace: String             // la sortie brute
    let lienRéglages: URL?        // le panneau des Réglages Système qui corrige, s'il existe
    /// Temps de la commande Mac éveillé, en millisecondes. Sert à nommer le contrôle lent quand un
    /// passage dépasse 5 s ÉVEILLÉ (journal du 24 septembre 2026, passages jusqu'à 500 239 ms).
    var duréeÉveilléeMs: Int = 0
}

nonisolated struct CapteurPosture: Capteur {
    static let id: CapteurID = .posture

    static let banc = Banc(
        geste: String(localized: "csrutil status; fdesetup status; spctl --status; xprotect version; socketfilterfw --getglobalstate, depuis l'app", comment: "Le geste qui declenche ce banc"),
        traceAttendue: String(localized: "enabled, On, assessments enabled, une version datée de moins de 30 jours, enabled", comment: "Ce que le banc doit produire")
    )

    /// Âge de XProtect au delà duquel le contrôle passe à « à regarder ».
    /// 30 parce qu'Apple publie une mise à jour toutes les deux à trois semaines en 2026 :
    /// un mois sans mise à jour veut dire que le mécanisme de mise à jour est cassé, pas qu'Apple se repose.
    static let âgeMaximalXProtectJours = 30

    let horloge: any Horloge

    func passe() async throws -> [Constat] {
        let contrôles = await mesure()
        let intention = await MesureIntention.maintenant()
        return contrôles.map { c in
            let niveau: Niveau
            switch c.verdict {
            case .bon, .cléAbsente: niveau = .journal
            case .àRegarder, .aveugle: niveau = .indicateur
            }
            return Constat(capteur: .posture, sujet: .contrôle(nom: c.id), trace: String(localized: "\(c.nom) : \(c.verdict.texte)", comment: "Texte de Vigyl : trace, constat ou notification"), intention: intention, niveau: niveau)
        }
    }

    /// Les neuf contrôles, dans l'ordre d'affichage. Chacun rend toujours un Contrôle, même quand il échoue.
    func mesure() async -> [Contrôle] {
        async let sip = sip()
        async let fileVault = fileVault()
        async let gatekeeper = gatekeeper()
        async let xprotect = xprotect()
        async let pareFeu = pareFeu()
        async let ssh = sessionDistante()
        async let admin = compteAdministrateur()
        async let isolement = modeIsolement()
        async let màj = misesÀJourAutomatiques()
        return await [sip, fileVault, gatekeeper, xprotect, pareFeu, ssh, admin, isolement, màj]
    }

    // MARK: Les contrôles

    private func sip() async -> Contrôle {
        await contrôle(id: "sip", nom: String(localized: "Intégrité du système (SIP)", comment: "Nom d'un controle de securite de macOS"),
                       pourquoi: String(localized: "Empêche même un administrateur de modifier macOS.", comment: "Pourquoi ce controle compte, en une phrase"),
                       exécutable: "/usr/bin/csrutil", arguments: ["status"], lien: nil) { sortie in
            // Une configuration partielle liste ses morceaux, « Kext Signing: enabled » compris :
            // chercher « enabled » n'importe où la prenait pour une protection entière.
            if sortie.contains("Custom Configuration") { return .àRegarder(String(localized: "Partielle", comment: "Verdict d'un controle : protection en partie désactivée")) }
            return sortie.contains("status: enabled") ? .bon(String(localized: "Activée", comment: "Verdict d'un controle : etat attendu")) : .àRegarder(String(localized: "Désactivée", comment: "Verdict d'un controle : etat a regarder"))
        }
    }

    private func fileVault() async -> Contrôle {
        await contrôle(id: "filevault", nom: String(localized: "Chiffrement du disque (FileVault)", comment: "Nom d'un controle de securite de macOS"),
                       pourquoi: String(localized: "Sans lui, un Mac volé livre ton disque en clair, clés d'API comprises.", comment: "Pourquoi ce controle compte, en une phrase"),
                       exécutable: "/usr/bin/fdesetup", arguments: ["status"],
                       lien: URL(string: "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?FileVault")) { sortie in
            sortie.contains("FileVault is On") ? .bon(String(localized: "Activé", comment: "Verdict d'un controle : etat attendu")) : .àRegarder(String(localized: "Désactivé", comment: "Verdict d'un controle : etat a regarder"))
        }
    }

    private func gatekeeper() async -> Contrôle {
        await contrôle(id: "gatekeeper", nom: String(localized: "Gatekeeper", comment: "Nom d'un controle de securite de macOS"),
                       pourquoi: String(localized: "Vérifie la signature et la notarisation de ce que tu ouvres.", comment: "Pourquoi ce controle compte, en une phrase"),
                       exécutable: "/usr/sbin/spctl", arguments: ["--status"], lien: nil) { sortie in
            sortie.contains("assessments enabled") ? .bon(String(localized: "Évaluations activées", comment: "Verdict d'un controle : etat attendu")) : .àRegarder(String(localized: "Évaluations désactivées", comment: "Verdict d'un controle : etat a regarder"))
        }
    }

    private func xprotect() async -> Contrôle {
        await contrôle(id: "xprotect", nom: String(localized: "Règles XProtect", comment: "Nom d'un controle de securite de macOS"),
                       pourquoi: String(localized: "Les règles d'Apple sur ton disque. Leur âge dit si la mise à jour silencieuse fonctionne.", comment: "Pourquoi ce controle compte, en une phrase"),
                       exécutable: "/usr/bin/xprotect", arguments: ["version"], lien: nil) { sortie in
            // Le décodage vit dans VersionXProtect, partagé avec le capteur 7 (règle 7).
            guard let v = VersionXProtect(sortie: sortie) else {
                return .aveugle(.erreur(String(localized: "Sortie non reconnue, ou version 0, la réponse d'une app enfermée : \(sortie)", comment: "Texte de Vigyl")))
            }
            let maintenant = horloge.maintenant()
            return v.jours(depuis: maintenant) <= Self.âgeMaximalXProtectJours
                ? .bon(v.texte(depuis: maintenant))
                : .àRegarder(v.texte(depuis: maintenant))
        }
    }

    private func pareFeu() async -> Contrôle {
        await contrôle(id: "parefeu", nom: String(localized: "Pare-feu Apple", comment: "Nom d'un controle de securite de macOS"),
                       pourquoi: String(localized: "Refuse les connexions entrantes avant qu'elles n'atteignent une application. L'extension réseau de Vigyl les voit passer, elle ne remplace pas ce pare-feu.", comment: "Pourquoi ce controle compte, en une phrase"),
                       exécutable: "/usr/libexec/ApplicationFirewall/socketfilterfw", arguments: ["--getglobalstate"],
                       lien: URL(string: "x-apple.systempreferences:com.apple.Network-Settings.extension?Firewall")) { sortie in
            // State = 2 : « Firewall is blocking all non-essential incoming connections », le réglage le
            // plus strict, sans le mot « enabled ». Il s'affichait « sortie non reconnue ».
            if sortie.contains("enabled") || sortie.contains("State = 2") { return .bon(String(localized: "Activé", comment: "Verdict d'un controle : etat attendu")) }
            if sortie.contains("disabled") { return .àRegarder(String(localized: "Désactivé", comment: "Verdict d'un controle : etat a regarder")) }
            return .aveugle(.erreur(String(localized: "Sortie non reconnue : \(sortie)", comment: "Texte de Vigyl")))
        }
    }

    private func sessionDistante() async -> Contrôle {
        // systemsetup -getremotelogin demande sudo : on observe le port 22 en écoute à la place (M2).
        await contrôle(id: "ssh", nom: String(localized: "Session à distance (port 22)", comment: "Nom d'un controle de securite de macOS"),
                       pourquoi: String(localized: "Un port 22 en écoute est une porte d'entrée ; sans besoin, il doit être fermé.", comment: "Pourquoi ce controle compte, en une phrase"),
                       exécutable: "/bin/sh", arguments: ["-c", "netstat -an -p tcp | grep '\\.22 .*LISTEN' ; exit 0"],
                       lien: URL(string: "x-apple.systempreferences:com.apple.Sharing-Settings.extension")) { sortie in
            sortie.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? .bon(String(localized: "Aucune écoute", comment: "Verdict d'un controle : etat attendu")) : .àRegarder(String(localized: "Port 22 en écoute", comment: "Verdict d'un controle : etat a regarder"))
        }
    }

    private func compteAdministrateur() async -> Contrôle {
        await contrôle(id: "admin", nom: String(localized: "Compte quotidien administrateur", comment: "Nom d'un controle de securite de macOS"),
                       pourquoi: String(localized: "Le premier facteur d'escalade, et la raison d'être des fausses invites de mot de passe.", comment: "Pourquoi ce controle compte, en une phrase"),
                       exécutable: "/usr/bin/dsmemberutil", arguments: ["checkmembership", "-U", NSUserName(), "-G", "admin"],
                       lien: URL(string: "x-apple.systempreferences:com.apple.Users-Groups-Settings.extension")) { sortie in
            sortie.contains("is a member") ? .àRegarder(String(localized: "Administrateur", comment: "Verdict d'un controle : etat a regarder")) : .bon(String(localized: "Utilisateur standard", comment: "Verdict d'un controle : etat attendu"))
        }
    }

    private func modeIsolement() async -> Contrôle {
        await contrôle(id: "isolement", nom: String(localized: "Mode Isolement", comment: "Nom d'un controle de securite de macOS"),
                       pourquoi: String(localized: "Réduit la surface d'attaque des messages, du web et des connexions filaires.", comment: "Pourquoi ce controle compte, en une phrase"),
                       exécutable: "/usr/bin/defaults", arguments: ["read", ".GlobalPreferences", "LDMGlobalEnabled"],
                       lien: URL(string: "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?LockdownMode"),
                       codeAcceptés: [0, 1]) { sortie in
            if sortie.contains("does not exist") || sortie.contains("Could not find key") { return .cléAbsente(String(localized: "Jamais activé", comment: "Verdict d'un controle : reglage jamais ecrit")) }
            return sortie.trimmingCharacters(in: .whitespacesAndNewlines) == "1" ? .bon(String(localized: "Activé", comment: "Verdict d'un controle : etat attendu"))
                // Essayé puis coupé : le même état que jamais activé, donc le même verdict neutre.
                : .cléAbsente(String(localized: "Désactivé", comment: "Verdict d'un controle : etat a regarder"))
        }
    }

    private func misesÀJourAutomatiques() async -> Contrôle {
        await contrôle(id: "maj", nom: String(localized: "Recherche automatique des mises à jour", comment: "Nom d'un controle de securite de macOS"),
                       pourquoi: String(localized: "XProtect et les correctifs arrivent par là.", comment: "Pourquoi ce controle compte, en une phrase"),
                       exécutable: "/usr/bin/defaults", arguments: ["read", "/Library/Preferences/com.apple.SoftwareUpdate", "AutomaticCheckEnabled"],
                       lien: URL(string: "x-apple.systempreferences:com.apple.Software-Update-Settings.extension"),
                       codeAcceptés: [0, 1]) { sortie in
            if sortie.contains("does not exist") || sortie.contains("Could not find key") || sortie.contains("not found") {
                return .cléAbsente(String(localized: "Réglage par défaut de macOS", comment: "Verdict d'un controle : reglage jamais ecrit"))
            }
            return sortie.trimmingCharacters(in: .whitespacesAndNewlines) == "1" ? .bon(String(localized: "Activée", comment: "Verdict d'un controle : etat attendu")) : .àRegarder(String(localized: "Désactivée", comment: "Verdict d'un controle : etat a regarder"))
        }
    }

    // MARK: Mécanique commune

    /// Lance la commande et rend toujours un Contrôle. Un lancement impossible ou un code
    /// de retour hors des codes acceptés donne un verdict aveugle nommé, jamais une valeur plausible.
    private func contrôle(id: String, nom: String, pourquoi: String,
                          exécutable: String, arguments: [String], lien: URL?,
                          codeAcceptés: Set<Int32> = [0],
                          interprète: (String) -> VerdictContrôle) async -> Contrôle {
        let commande = ([exécutable] + arguments).joined(separator: " ")
        let chrono = SuspendingClock.now
        func ms() -> Int { Int(chrono.duration(to: .now) / .milliseconds(1)) }
        do {
            let résultat = try await Commande.lance(exécutable, arguments)
            let verdict = codeAcceptés.contains(résultat.code)
                ? interprète(résultat.sortie)
                : .aveugle(.commandeÉchouée(exécutable, résultat.code))
            return Contrôle(id: id, nom: nom, pourquoi: pourquoi, commande: commande, verdict: verdict, trace: résultat.sortieNettoyée, lienRéglages: lien, duréeÉveilléeMs: ms())
        } catch {
            return Contrôle(id: id, nom: nom, pourquoi: pourquoi, commande: commande,
                            verdict: .aveugle(.erreur(String(describing: error))), trace: "", lienRéglages: lien, duréeÉveilléeMs: ms())
        }
    }

    private static func capture(_ motif: String, dans texte: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: motif),
              let m = regex.firstMatch(in: texte, range: NSRange(texte.startIndex..., in: texte)),
              let r = Range(m.range(at: 1), in: texte) else { return nil }
        return String(texte[r])
    }
}
