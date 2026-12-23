//  CapteurIntention.swift
//  Vigyl
//
//  Capteur 1, la fonction phare du document : alerter au moment du COPIER, pas du dégât.
//  La chaîne ClickFix tient en trois gestes, copier, coller, Entrée. Rien ne s'exécute avant le
//  troisième, et la commande est visible entre le premier et le troisième. La cible est avant Entrée.
//
//  Tout ce que ce fichier utilise est mesuré, le 7 septembre 2026 :
//  M4  sonder changeCount à 10 Hz n'alerte pas ; lire les TYPES n'alerte pas et prend 1 ms ;
//      les types portent la source (org.chromium.* pour un navigateur Chromium) ;
//      lire le contenu a rendu en 0 ms sur cette machine, donc sans boîte.
//  M1  le signal d'inactivité est falsifiable par un processus qui détient l'Accessibilité :
//      il sert de contexte, jamais de preuve.

import AppKit
import Foundation

/// Ce qui rend une commande suspecte au delà du simple motif. Un motif seul sonnerait sur la commande
/// d'installation de Homebrew, qui contient curl et vient d'un navigateur.
nonisolated enum Discriminant: String, Codable, Sendable, CaseIterable {
    case obfusqué           // base64 -d, hexadécimal, chaînes découpées : une installation légitime n'a rien à cacher
    case enchaîné           // récupérer, décoder, exécuter, effacer : une installation normale ne se nettoie pas derrière elle
    case écritTmpPuisExécute // motif direct des campagnes mesurées
    case élévation          // sudo ou chmod +x dans la même commande

    var texte: String {
        switch self {
        case .obfusqué: String(localized: "obfusqué (base64 ou hexadécimal)", comment: "Texte affiché")
        case .enchaîné: String(localized: "enchaîné (plusieurs étapes en une ligne, ou passé à un interpréteur)", comment: "Texte affiché")
        case .écritTmpPuisExécute: String(localized: "écrit dans un dossier temporaire puis exécute", comment: "Texte affiché")
        case .élévation: String(localized: "demande une élévation ou rend exécutable", comment: "Texte affiché")
        }
    }
}

/// D'où vient le contenu du presse-papiers, déduit des TYPES, sans jamais lire le texte (M4).
nonisolated enum SourcePressePapiers: String, Codable, Sendable {
    case navigateur         // les types portent une marque de navigateur
    case terminalOuÉditeur
    case inconnue

    var texte: String {
        switch self {
        case .navigateur: String(localized: "un navigateur ou une app web", comment: "Texte affiché")
        case .terminalOuÉditeur: String(localized: "ton terminal ou ton éditeur", comment: "Texte affiché")
        case .inconnue: String(localized: "une source inconnue", comment: "Texte affiché")
        }
    }
}

nonisolated struct AnalysePressePapiers: Sendable, Equatable {
    let motifs: [String]
    let discriminants: [Discriminant]
    let source: SourcePressePapiers
    let formeDeCommande: Bool
    /// LE VERBE DE SHELL, QUAND IL Y EN A UN ET QU'AUCUN MOTIF N'A RÉPONDU. Il ne déclenche RIEN :
    /// il sert à mesurer l'angle mort du capteur, relevé le 20 septembre 2026. Les motifs sont une
    /// liste de treize mots (curl, wget, sudo…) ; une commande dangereuse peut n'en contenir aucun,
    /// et le journal écrit alors « aucun motif d'interpréteur », ce qui est vrai et ne dit rien.
    /// Nil dans tous les autres cas.
    var verbeDeShell: String? = nil

    var suspect: Bool { formeDeCommande && !motifs.isEmpty && !discriminants.isEmpty && source != .terminalOuÉditeur }
    var niveau: Niveau { suspect ? .interruption : .journal }
}

nonisolated enum RèglePressePapiers {
    /// Motifs d'interpréteur. Ce n'est PAS la règle, c'est sa première condition sur trois.
    static let motifs = [
        "curl", "wget", "osascript", "bash -c", "sh -c", "| bash", "| sh",
        "base64 -d", "base64 --decode", "eval", "sudo ", "chmod +x", "/dev/tcp/", "iwr ", "irm ",
    ]

    static let terminauxEtÉditeurs: Set<String> = [
        "com.apple.Terminal", "com.googlecode.iterm2", "dev.warp.Warp-Stable",
        "com.apple.dt.Xcode", "com.microsoft.VSCode", "com.todesktop.230313mzl4w4u92",
        "com.sublimetext.4", "com.jetbrains.intellij", "com.figma.Desktop",
    ]

    /// Les marques de type qui trahissent un navigateur, mesurées le 7 septembre 2026 sur Brave.
    static let typesDeNavigateur = ["org.chromium.", "com.apple.Safari", "public.html", "com.mozilla."]

    /// Ce compteur existe pour MESURER l'angle mort des treize motifs. Une liste trop courte ne le
    /// mesure pas, elle le sous-estime, et un compteur d'angle mort qui a son propre angle mort
    /// donne un chiffre rassurant qui ne veut rien dire. Ce nombre reste un MINORANT et le restera :
    /// la liste est fermée exprès, parce qu'un verbe inconnu doit être compté comme non reconnu,
    /// jamais deviné.
    static let verbesDeShell: Set<String> = [
        // Déplacement et fabrication de fichiers
        "cd", "mv", "cp", "ln", "mkdir", "rm", "rmdir", "touch", "chmod", "chown", "echo", "printf",
        "cat", "tee", "find", "xargs", "sed", "awk", "grep",
        // Interpréteurs et élévation
        "sudo", "bash", "sh", "zsh", "env", "eval", "exec", "nohup", "osascript", "perl", "ruby",
        // Réseau
        "curl", "wget", "nc", "ssh", "scp", "rsync", "ftp",
        // Développement
        "git", "brew", "npm", "npx", "pnpm", "yarn", "pip", "pip3", "gem", "cargo", "rustup",
        "go", "clang", "gcc", "swift", "swiftc", "xcrun", "python", "python3", "node", "make", "cmake",
        "docker",
        // macOS
        "open", "defaults", "launchctl", "killall", "xattr", "codesign", "spctl", "csrutil",
        "softwareupdate", "ditto", "hdiutil", "installer", "pkgutil", "tar", "unzip", "base64",
        "sleep", "plutil",
    ]

    /// Longueur au delà de laquelle un contenu n'est plus une commande mais un document. 1 000 caractères :
    /// une ligne de ClickFix en fait rarement plus de 300, et une page de documentation en fait des milliers.
    static let longueurMaximaleCommande = 1_000
    /// Longueur maximale de la LIGNE qui porte le motif. 400 : au delà, c'est de la prose, pas une commande.
    static let longueurMaximaleLigne = 400

    static func analyse(contenu: String, types: [String], appAuPremierPlan: String?) -> AnalysePressePapiers {
        let bas = contenu.lowercased()
        let motifsTrouvés = motifs.filter { bas.contains($0) }

        var d: [Discriminant] = []
        if bas.contains("base64 -d") || bas.contains("base64 --decode") || bas.contains("\\x") || bas.contains("xxd -r") {
            d.append(.obfusqué)
        }
        // Enchaîné : au moins deux étapes séparées, et un effacement ou une redirection vers un interpréteur.
        let séparateurs = bas.components(separatedBy: CharacterSet(charactersIn: ";&|")).count - 1
        if séparateurs >= 2 || (séparateurs >= 1 && (bas.contains("rm ") || bas.contains("| bash") || bas.contains("| sh"))) {
            d.append(.enchaîné)
        }
        if (bas.contains("/tmp/") || bas.contains("/var/folders/")) && (bas.contains("chmod") || bas.contains("| sh") || bas.contains("| bash") || bas.contains("./")) {
            d.append(.écritTmpPuisExécute)
        }
        if bas.contains("sudo ") || bas.contains("chmod +x") { d.append(.élévation) }

        // La source vient des TYPES d'abord, mesurés sans lire le contenu, puis de l'app au premier plan.
        var source = SourcePressePapiers.inconnue
        if let app = appAuPremierPlan, terminauxEtÉditeurs.contains(app) {
            source = .terminalOuÉditeur
        } else if types.contains(where: { type in typesDeNavigateur.contains { type.hasPrefix($0) || type == $0 } }) {
            source = .navigateur
        }

        // La forme d'une commande : un contenu court, et une ligne porteuse qui n'est pas un paragraphe.
        let lignes = contenu.split(separator: "\n", omittingEmptySubsequences: false)
        let lignePorteuse = lignes.first { ligne in
            let l = ligne.lowercased()
            return motifsTrouvés.contains { l.contains($0) }
        }
        let forme = contenu.count <= longueurMaximaleCommande
            && (lignePorteuse.map { $0.count <= longueurMaximaleLigne } ?? false)

        // Le verbe n'est cherché QUE si aucun motif n'a répondu : sinon la ligne de journal existe
        // déjà et porte mieux. Le premier mot de la première ligne non vide, et seulement s'il est
        // dans la liste fermée ci dessus.
        var verbe: String? = nil
        if motifsTrouvés.isEmpty,
           let première = lignes.first(where: { !$0.trimmingCharacters(in: .whitespaces).isEmpty }) {
            let mot = première.trimmingCharacters(in: .whitespaces)
                .split(separator: " ").first.map { String($0).lowercased() } ?? ""
            if verbesDeShell.contains(mot) { verbe = mot }
        }

        return AnalysePressePapiers(motifs: motifsTrouvés, discriminants: d, source: source,
                                    formeDeCommande: forme, verbeDeShell: verbe)
    }

    static func résumé(_ a: AnalysePressePapiers, longueur: Int) -> String {
        guard !a.motifs.isEmpty else {
            if let v = a.verbeDeShell {
                return String(localized: "Copie de \(longueur) caractères, forme de commande shell (\(v)), aucun motif d'interpréteur", comment: "Texte de Vigyl")
            }
            return String(localized: "Copie de \(longueur) caractères, aucun motif d'interpréteur", comment: "Texte de Vigyl")
        }
        guard a.formeDeCommande else {
            return String(localized: "Texte de \(longueur) caractères qui MENTIONNE \(a.motifs.joined(separator: ", ")), sans avoir la forme d'une commande", comment: "Texte de Vigyl")
        }
        let d = a.discriminants.isEmpty ? String(localized: "aucun discriminant", comment: "Texte de Vigyl") : a.discriminants.map(\.texte).joined(separator: ", ")
        return String(localized: "Commande copiée depuis \(a.source.texte) : motifs \(a.motifs.joined(separator: ", ")) ; \(d)", comment: "Texte de Vigyl")
    }
}
