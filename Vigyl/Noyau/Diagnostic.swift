//  Diagnostic.swift
//  Vigyl
//
//  « QUE SE PASSE-T-IL SUR MON MAC ? », EN UN BOUTON SUR L'ACCUEIL.
//
//  Ce fichier rassemble ce que Vigyl mesure DÉJÀ (alertes, mémoire, processeur, affichage,
//  chaleur), en tire un verdict en mots simples, et calcule les boutons possibles. Tout est
//  déterministe : le verdict et les boutons existent sans modèle (D13). Le modèle, s'il est
//  demandé, reçoit ces faits et explique ; il ne crée aucun bouton et n'en change aucun (D75).

import AppKit
import Foundation

/// Un bouton que Vigyl propose sous la fiche du diagnostic, calculé ici, jamais par un modèle.
nonisolated enum GesteDiagnostic: Sendable, Hashable {
    /// Quitter une application comme ⌘Q : elle demande d'enregistrer si besoin, et se rouvre.
    case quitter(pid: Int32, nom: String, octets: UInt64)
    /// Éteindre les iPhone simulés (Simulateur et aperçus d'Xcode), qui restent allumés quand on
    /// ferme l'app Simulateur. Mesuré le 14 octobre 2026 : 10,14 Go rendus.
    case éteindreSimulateurs(octets: UInt64)
}

nonisolated struct Diagnostic: Sendable {
    let date: Date
    /// Les titres des alertes graves pas encore marquées vues, déjà écrits pour l'accueil.
    let alertes: [String]
    let àDécider: Int
    let composition: CompositionMémoire?
    /// 1 normal, 2 avertissement, 4 critique : le niveau que macOS donne lui même.
    let pressionNiveau: Int32?
    let pressionPourCent: Int?
    let swap: UInt64?
    /// Les groupes de la rubrique Mémoire, le plus lourd d'abord.
    let groupes: [GroupeMémoire]
    let relevé: RelevéPerformance?
    /// La médiane de WindowServer sur l'heure, ce qui est HABITUEL sur ce Mac.
    let médianeWindowServer: Double?
    let parProcesseur: [ProcessusLourd]
    /// Ce que le dernier bouton a changé, mesuré après coup. Nil s'il n'y en a pas eu.
    let effetDuDernierGeste: String?

    /// La même mesure, avec ce que le dernier bouton a changé.
    func avecEffet(_ effet: String?) -> Diagnostic {
        Diagnostic(date: date, alertes: alertes, àDécider: àDécider, composition: composition,
                   pressionNiveau: pressionNiveau, pressionPourCent: pressionPourCent, swap: swap,
                   groupes: groupes, relevé: relevé, médianeWindowServer: médianeWindowServer,
                   parProcesseur: parProcesseur, effetDuDernierGeste: effet)
    }

    // MARK: Les seuils, chacun avec sa raison

    /// 60 % : `hypothèse`. Le « 19 % » mesuré le 14 octobre à 14:00 allait avec un Mac fluide et
    /// 21 Go disponibles ; on ne dit « la mémoire manque » que bien au dessus, ou quand macOS
    /// lui même passe au niveau 2 (avertissement), ce qui est une mesure et non un seuil à nous.
    static let pressionTendue = 60
    /// 1 Go de swap : en dessous, c'est du bruit ; au dessus, de la mémoire a vraiment débordé sur
    /// le disque et y reste jusqu'au redémarrage (2,7 Go mesurés le 14 octobre).
    static let swapNotable: UInt64 = 1 << 30
    /// 80 % : un programme qui prend un cœur entier en continu. Le Mac en a plusieurs, mais un seul
    /// programme à ce niveau est presque toujours la cause qu'on cherche.
    static let processeurPris: Double = 80
    static let windowServerSature: Double = 60
    /// 1 Go de simulateurs : en dessous, le bouton n'en vaut pas la peine.
    static let simulateursNotables: UInt64 = 1 << 30
    /// État thermique 2 (sérieux) : macOS ralentit lui même le processeur pour refroidir.
    static let chaleurSérieuse = 2

    // MARK: Ce qui est mesuré, en verdicts

    var disponible: UInt64? { composition.map { $0.libre + $0.cache } }
    var mémoireManque: Bool {
        (pressionNiveau ?? 1) >= 2 || (pressionPourCent ?? 0) >= Self.pressionTendue
    }
    var swapImportant: Bool { (swap ?? 0) >= Self.swapNotable }
    /// Le programme qui prend un cœur entier, hors WindowServer (traité à part) et le noyau.
    var programmeQuiPrendLeProcesseur: ProcessusLourd? {
        parProcesseur.first { $0.cpu >= Self.processeurPris && $0.nom != "WindowServer" && $0.nom != "kernel_task" }
    }
    var affichageSature: Bool {
        guard let ws = relevé?.windowServerCPU, ws >= Self.windowServerSature else { return false }
        guard let m = médianeWindowServer, m > 0 else { return true }
        return ws >= 2 * m
    }
    var chaud: Bool { (relevé?.thermique ?? 0) >= Self.chaleurSérieuse }
    var simulateurs: GroupeMémoire? { groupes.first { $0.simulateurs && $0.octets >= Self.simulateursNotables } }
    var rienNeCloche: Bool {
        alertes.isEmpty && !mémoireManque && programmeQuiPrendLeProcesseur == nil && !affichageSature && !chaud
    }

    /// Le groupe qui contient un processus, pour retrouver l'application à quitter.
    func groupe(de pid: Int32) -> GroupeMémoire? {
        groupes.first { g in g.membres.contains { $0.pid == pid } }
    }

    /// Une application qu'on peut proposer de quitter : elle a une app derrière elle, ce n'est ni
    /// Vigyl, ni le Finder, ni macOS, ni les pages web.
    private func quittable(_ g: GroupeMémoire) -> Bool {
        guard let pid = g.pidApplication, pid != getpid(), !g.simulateurs else { return false }
        return g.cheminPaquet != "/System/Library/CoreServices/Finder.app" && g.famille != .macOS
    }

    // MARK: Les boutons, calculés ici (D75)

    var gestes: [GesteDiagnostic] {
        var l: [GesteDiagnostic] = []
        var déjà = Set<Int32>()
        func ajoute(_ g: GroupeMémoire) {
            guard quittable(g), let pid = g.pidApplication, déjà.insert(pid).inserted else { return }
            l.append(.quitter(pid: pid, nom: g.nom, octets: g.octets))
        }
        // Le programme qui prend le processeur, d'abord : c'est la cause la plus nette.
        if let p = programmeQuiPrendLeProcesseur, let g = groupe(de: p.pid) { ajoute(g) }
        // La mémoire : les deux plus lourdes, seulement quand elle manque vraiment. Proposer de
        // quitter Xcode sur un Mac qui a 21 Go libres serait un conseil inutile. Le swap seul ne
        // suffit pas : quitter une app ne le vide pas, seul un redémarrage le fait.
        if mémoireManque {
            for g in groupes where l.count < 3 { ajoute(g) }
        }
        if let s = simulateurs { l.append(.éteindreSimulateurs(octets: s.octets)) }
        return l
    }
}

/// ÉTEINDRE LES IPHONE SIMULÉS, écrit une fois pour la rubrique Mémoire et pour le diagnostic.
/// Les deux ensembles : celui du Simulateur, et celui des aperçus d'Xcode (`--set previews`).
/// Mesuré le 14 octobre 2026 : les deux commandes rendent le code 0, et 10,14 Go sont revenus.
@MainActor enum Simulateurs {
    /// Rend une ligne de trace par commande, que l'appelant écrit dans son log.
    static func éteins() async -> [String] {
        var lignes: [String] = []
        for arguments in [["simctl", "shutdown", "all"], ["simctl", "--set", "previews", "shutdown", "all"]] {
            do {
                let r = try await Commande.lance("/usr/bin/xcrun", arguments, délaiMaximal: 60)
                lignes.append(String(localized: "mémoire : xcrun \(arguments.joined(separator: " ")), demandé par toi : code \(r.code)\(r.sortieNettoyée.isEmpty ? "" : ", " + r.sortieNettoyée)", comment: "Texte de Vigyl : trace, constat ou notification"))
            } catch {
                lignes.append(String(localized: "mémoire : ÉCHEC de xcrun \(arguments.joined(separator: " ")) : \(String(describing: error))", comment: "Texte de Vigyl : trace, constat ou notification"))
            }
        }
        for app in NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.iphonesimulator") { app.terminate() }
        return lignes
    }
}
