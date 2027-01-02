//  Guide.swift
//  Vigyl
//
//  Trois morceaux : ce qui est écrit (`ArticlesDuGuide`), la page qui le montre (`VueGuide`), et « Montre-moi », qui éclaire le
//  bon endroit sur la vraie page (`MontreMoi`). Ici, l'état que les trois partagent.
//
//  UN SEUL TEXTE POUR LE GUIDE ET LE CLIC DROIT. Un article déplie les fiches du dictionnaire de « Expliquer » (`détails`), et
//  les pages sans fiche à elles la tirent de leur chapitre : rien n'est écrit deux fois, donc rien ne se contredit.

import Foundation
import Observation

/// Une étape : ce qu'on fait, sur quelle page, et ce que la lumière entoure.
struct ÉtapeDuGuide {
    let texte: String
    let rubrique: Rubrique?
    let repère: String?
    let onglet: OngletDuGuide?

    init(_ texte: String, rubrique: Rubrique?, repère: String?, onglet: OngletDuGuide?) {
        (self.texte, self.rubrique, self.repère, self.onglet) = (texte, rubrique, repère, onglet)
    }
}

/// Ce qu'il faut ouvrir DANS la page avant de chercher le repère. Sans accents : ils sont écrits par `gen.py`.
enum OngletDuGuide {
    case vue, memoire                                       // Performance
    case resume, apps, dev, restes, fichiers, place         // Ménage
    case confirmer, alertes, technique                      // Alertes
    case signaler, idees                                    // Aide
    case assistant, oeil                                    // le panneau ; l'œil de la barre de menus
}

struct ArticleDuGuide: Identifiable {
    /// Où la réponse se passe : dans une page, sans geste, avec une fenêtre de macOS, ou dans la barre de menus.
    enum Genre { case page, seul, macOS, barre }
    let id: String
    let genre: Genre
    let titre: String
    let réponse: String
    let étapes: [ÉtapeDuGuide]
    let note: String?
    /// Les fiches du clic droit à déplier sous l'article.
    let détails: [String]

    /// « Montre-moi » n'est proposé que s'il y a quelque chose à montrer.
    var seMontre: Bool { étapes.contains { $0.repère != nil || $0.onglet == .oeil } }
}

struct ChapitreDuGuide: Identifiable {
    let id: String
    let titre: String
    let symbole: String
    let articles: [ArticleDuGuide]
}

@MainActor @Observable final class GuideDeVigyl {
    static let partagé = GuideDeVigyl()

    enum Page: Equatable { case accueil, chapitre(String), article(String) }
    var page = Page.accueil
    /// Ce qu'on cherche. Jamais écrit dans le log.
    var recherche = ""

    // MARK: Les articles

    static let articles: [ArticleDuGuide] = ChapitreDuGuide.tous.flatMap(\.articles)
    /// Les chapitres qu'on montre : celui de Garde crypto part avec sa page.
    static var chapitres: [ChapitreDuGuide] { ChapitreDuGuide.tous.filter { $0.id != "crypto" || PagesMontrées.partagé.crypto } }
    static var gestesMontrés: [String] { gestes.filter { $0 != "portefeuilles" || PagesMontrées.partagé.crypto } }
    static func article(_ id: String) -> ArticleDuGuide? { articles.first { $0.id == id } }
    static func chapitre(de id: String) -> ChapitreDuGuide? { ChapitreDuGuide.tous.first { $0.articles.contains { $0.id == id } } }
    /// L'article qui déplie cette fiche du clic droit.
    static func article(pourLaFiche clé: String) -> ArticleDuGuide? { articles.first { $0.détails.contains(clé) } }

    /// Le chapitre d'une page. Sur l'accueil, pas de chapitre : « Que veux-tu faire ? » répond mieux.
    static func chapitre(de r: Rubrique) -> String? {
        switch r {
        case .bases, .arrivées, .analyse: "virus"
        case .crypto: "crypto"
        case .narc: "réseau"
        case .sécurité, .posture, .shield, .surface, .applications: "sécurité"
        case .performance, .processus: "performance"
        case .ménage: "ménage"
        case .widgets: "barre"
        case .historique, .intégrité: "alertes"
        case .connexions: "assistant"
        case .réglages, .log, .retours: "aide"
        case .ensemble, .guide, .bancs, .développeur: nil
        }
    }

    /// Le clic sur Aide ouvre le chapitre de la page qu'on quitte : c'est d'elle qu'on a une question.
    func ouvreDepuis(_ r: Rubrique) {
        recherche = ""
        page = Self.chapitre(de: r).map(Page.chapitre) ?? .accueil
    }

    // MARK: Chercher

    /// Sans accents ni majuscules, chaque mot doit être quelque part ; le titre compte cinq fois plus que le reste.
    static func trouve(_ q: String) -> [ArticleDuGuide] {
        func plat(_ s: String) -> String { s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil).replacingOccurrences(of: "’", with: "'") }
        // Les mots vides feraient échouer « comment couper une app » : aucun article n'écrit « comment ».
        let mots = plat(q).split { !$0.isLetter && !$0.isNumber }.map(String.init).filter { !vides.contains($0) }
        guard !mots.isEmpty else { return [] }
        var notes: [(ArticleDuGuide, Int)] = []
        for c in chapitres {
            for a in c.articles {
                let titre = plat(a.titre), corps = plat(([a.réponse, a.note ?? "", c.titre] + a.étapes.map(\.texte)).joined(separator: " "))
                var total = 0
                for m in mots {
                    let formes = [m] + (voisins[m] ?? [])
                    if formes.contains(where: titre.contains) { total += 5 } else if formes.contains(where: corps.contains) { total += 1 } else { total = 0; break }
                }
                if total > 0 { notes.append((a, total)) }
            }
        }
        return notes.enumerated().sorted { ($1.element.1, $0.offset) < ($0.element.1, $1.offset) }.map(\.element.0)
    }

    private static let vides: Set<String> = ["comment", "faire", "pour", "mon", "ma", "mes", "le", "la", "les", "un", "une", "des", "de", "du", "je", "veux", "est", "ce", "que", "quoi", "a", "l", "d", "j", "c", "s", "qu", "qui", "quel", "quelle", "ton", "ta", "tes", "sur", "et", "en", "y", "il", "me",
                                             "how", "to", "do", "i", "my", "the", "an", "is", "what", "can", "in", "of", "it", "who", "which", "on", "and", "me", "your"]
    /// Les mots des gens, vers ceux de Vigyl. Dans les deux langues : la recherche ne lit que la langue affichée.
    private static let voisins: [String: [String]] = [
        "lent": ["ralentit", "rame"], "lente": ["ralentit", "rame"], "lag": ["rame", "slow"], "bug": ["bloquee", "probleme", "stuck", "problem"], "plante": ["bloquee"], "ram": ["memoire", "memory"], "cpu": ["processeur", "processor"],
        "bloquer": ["couper"], "bloque": ["bloquee", "coupe"], "internet": ["reseau", "network"], "wifi": ["reseau", "network"], "supprimer": ["desinstaller", "effacer", "corbeille"], "effacer": ["corbeille", "place"],
        "nettoyer": ["place", "restes"], "espace": ["place"], "disque": ["place"], "cacher": ["ranger"], "masquer": ["ranger"], "icone": ["icones"], "bouton": ["clique"], "cle": ["modele"], "ia": ["modele", "assistant"], "ai": ["model"],
        "api": ["cle", "key"], "mise": ["mettre"], "connexion": ["reseau", "serveur"], "connection": ["network", "server"], "update": ["version"], "restart": ["reopen"], "undo": ["back", "restore"], "annuler": ["remettre", "rallumer"], "alarme": ["alerte"], "son": ["notification", "alerte"], "bitcoin": ["portefeuille", "wallet"], "ecouteurs": ["batterie"], "airpods": ["batterie", "battery"], "camera": ["micro"], "pirate": ["entre", "distance"], "hacker": ["got in", "remote"],
        "slow": ["slows", "lagging"], "block": ["cut"], "remove": ["uninstall", "trash"], "delete": ["trash", "uninstall"], "clean": ["free up", "leftovers"], "space": ["disk"], "hide": ["tuck"], "mic": ["microphone"], "sound": ["notif", "alert"],
        "key": ["model"], "virus": ["antivirus", "menaces", "threats"], "launch": ["start"], "login": ["start", "open"], "headphones": ["battery"], "quitter": ["fermer"], "close": ["quit"],
    ]

    // MARK: Montre-moi

    private(set) var enCours: ArticleDuGuide?
    private(set) var pas = 0
    /// L'onglet que la page ouverte doit choisir. Elle l'efface quand c'est fait.
    var onglet: OngletDuGuide?
    /// L'œil de la barre clignote pour se montrer, sans alarme ni alerte.
    private(set) var œilClignote = false

    #if DEBUG
    /// Ce que la lumière entoure vraiment, pour la sonde qui suit chaque guide pas à pas.
    @ObservationIgnored var témoin = ""
    #endif

    var étape: ÉtapeDuGuide? { enCours.flatMap { $0.étapes.indices.contains(pas) ? $0.étapes[pas] : nil } }

    func montre(_ a: ArticleDuGuide) {
        guard a.seMontre else { return }
        pas = 0
        enCours = a
    }

    func avance(_ vigie: Vigie) {
        guard let a = enCours else { return }
        if pas + 1 < a.étapes.count { pas += 1 } else { termine(vigie, fini: true) }
    }

    /// Retour à l'article, là où le geste a commencé.
    func termine(_ vigie: Vigie, fini: Bool = false) {
        guard let a = enCours else { return }
        enCours = nil
        onglet = nil
        if fini, !faits.contains(a.id) { faits.append(a.id) }
        page = .article(a.id)
        recherche = ""
        vigie.rubriqueDemandée = Rubrique.guide.rawValue
    }

    /// 5 secondes : quatre clignotements, le temps de lever les yeux vers la barre.
    func faisClignoterLŒil() {
        guard !œilClignote else { return }
        œilClignote = true
        Task { try? await Task.sleep(for: .seconds(5)); œilClignote = false }
    }

    /// Les guides suivis jusqu'au bout : une coche sur leur carte.
    private(set) var faits: [String] = UserDefaults.standard.stringArray(forKey: "guide.faits") ?? [] {
        didSet { UserDefaults.standard.set(faits, forKey: "guide.faits") }
    }

    /// Les neuf gestes de « Que veux-tu faire ? ».
    static let gestes = ["expliquer", "couper", "verifier", "place", "desinstaller", "lent", "demarrage", "ranger", "portefeuilles"]
}

// MARK: - Le contrôle

/// UN GUIDE PÉRIMÉ EST PIRE QUE PAS DE GUIDE. Le parcours de l'app du 29 décembre 2026 a trouvé trois pages sans aucune
/// explication et un texte devenu faux. Ce contrôle liste ce qui manque ; la sonde du guide échoue si la liste n'est pas vide.
enum ContrôleDuGuide {
    @MainActor static var trous: [String] {
        var t: [String] = []
        let ids = GuideDeVigyl.articles.map(\.id)
        for (id, n) in Dictionary(ids.map { ($0, 1) }, uniquingKeysWith: +) where n > 1 { t.append("article en double : \(id)") }
        for r in Rubrique.allCases where ![.ensemble, .guide, .bancs, .développeur].contains(r) {
            guard let c = GuideDeVigyl.chapitre(de: r), ChapitreDuGuide.tous.contains(where: { $0.id == c }) else { t.append("page sans chapitre : \(r.rawValue)"); continue }
        }
        // Chaque page de la barre a un clic droit, et chaque fiche citée existe.
        for r in Rubrique.barre where r != .développeur {
            guard let clé = r.cléExplication, DictionnaireInterface.entrée(clé) != nil else { t.append("page sans explication au clic droit : \(r.rawValue)"); continue }
        }
        for a in GuideDeVigyl.articles { for d in a.détails where DictionnaireInterface.entrée(d) == nil { t.append("\(a.id) : fiche inconnue \(d)") } }
        for g in GuideDeVigyl.gestes where GuideDeVigyl.article(g) == nil { t.append("geste sans article : \(g)") }
        for w in WidgetDeBarre.allCases where w.phrase.isEmpty { t.append("widget sans phrase : \(w.rawValue)") }
        for g in GenreNotification.allCases where g.explication.isEmpty { t.append("notification sans explication : \(g.rawValue)") }
        return t
    }
}
