//  Langue.swift
//  Vigyl
//
//  LE CHOIX DE LA LANGUE (D95).
//
//  Il a raison, et la dette est de moi. Elle se rembourse ici.

import Foundation

nonisolated enum Langue: String, CaseIterable, Codable, Sendable, Identifiable {
    /// Celle du système. C'est le défaut, et ce doit rester le défaut : une application qui décide
    /// seule de parler une autre langue que le reste du Mac a tort, sauf si on le lui a demandé.
    case système
    case français
    case anglais

    var id: String { rawValue }

    /// « Vendredi 25 décembre » : la majuscule au premier mot seulement. `localizedCapitalized` en mettait une à chaque mot.
    static func jour(_ d: Date) -> String {
        let t = d.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(locale))
        return t.prefix(1).uppercased() + t.dropFirst()
    }

    /// Le code de langue que macOS attend dans `AppleLanguages`. `nil` pour le système : on n'écrit
    /// alors PAS la clé, on l'efface, ce qui rend le choix au système au lieu de figer sa valeur
    /// du jour.
    var code: String? {
        switch self {
        case .système: nil
        case .français: "fr"
        case .anglais: "en"
        }
    }

    /// Le nom de la langue DANS CETTE LANGUE. « Français » et « English », jamais « Anglais » :
    /// quelqu'un qui cherche sa langue dans un menu cherche le mot qu'il connaît, pas sa traduction.
    var nom: String {
        switch self {
        case .système: String(localized: "Langue du système", comment: "Choix de langue : suivre le réglage de macOS")
        // PAS de `String(localized:)` sur ces deux là, et c'est tout l'intérêt : le nom d'une
        // langue reste écrit DANS cette langue. Quelqu'un qui cherche la sienne dans un menu
        // cherche le mot qu'il connaît, pas sa traduction. Un balayage automatique les avait
        // enveloppées le 20 septembre 2026 ; les voilà ressorties.
        case .français: "Français"
        case .anglais: "English"
        }
    }

    // MARK: Lecture et écriture

    static let clé = "AppleLanguages"
    static let cléDuChoix = "vigyl.langue"

    static var choisie: Langue {
        guard let brut = UserDefaults.standard.string(forKey: cléDuChoix),
              let l = Langue(rawValue: brut) else { return .système }
        return l
    }

    @discardableResult
    static func choisis(_ langue: Langue) -> Bool {
        guard langue != choisie else { return false }
        let d = UserDefaults.standard
        d.set(langue.rawValue, forKey: cléDuChoix)
        if let code = langue.code {
            d.set([code], forKey: clé)
        } else {
            d.removeObject(forKey: clé)
        }
        return true
    }

    /// La langue RÉELLEMENT servie par le paquet à ce lancement. Elle peut différer du choix :
    /// demander une langue que le paquet ne contient pas ne la fait pas apparaître. Affichée à
    /// côté du menu, parce qu'un réglage qui n'a pas pris doit se voir.
    static var serviePasLeBundle: String {
        Bundle.main.preferredLocalizations.first ?? String(localized: "inconnue", comment: "Langue servie par le paquet, illisible")
    }

    /// LA LOCALE DES NOMBRES, DES DATES ET DES DURÉES : la LANGUE servie, la RÉGION du Mac.
    ///
    /// Première correction, le même jour : la langue servie seule (`en`). Le journal de 09:57 l'a
    /// démentie : les nombres formatés par le système y sortaient « 294 923 » et « 20,6 MB », ceux
    /// formatés par cette locale « 61,957 », deux conventions dans la même application. Le système
    /// a raison : sur macOS, la langue choisit les MOTS, la région choisit les CHIFFRES (Réglages
    /// Système, Langue et région). Anglais avec région France donne donc des mots anglais et des
    /// espaces entre les milliers, partout.
    ///
    /// `Locale.current` fait exactement ça, et le journal de 09:57 le prouve : « 20,6 MB » est sorti
    /// d'un formateur réglé sur `Locale.current`, avec l'unité en anglais (la langue) et la virgule
    /// décimale française (la région). Fabriquer une locale « en_FR » à la main aurait été une
    /// hypothèse de plus sur ce que macOS en fait ; prendre la sienne n'en est pas une.
    static var locale: Locale { Locale.current }
}
