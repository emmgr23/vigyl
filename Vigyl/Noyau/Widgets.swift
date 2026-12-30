//  Widgets.swift
//  Vigyl
//
//  L'icône est une image rendue par SwiftUI et marquée « modèle » : macOS la peint dans la couleur
//  de la barre (blanc sur fond sombre, noir sur fond clair), comme les icônes du système.

import AppKit
import SwiftUI

// MARK: - Le catalogue

enum WidgetDeBarre: String, CaseIterable, Identifiable, Codable, Sendable {
    case processeur, gpu, mémoire, disque, réseau, chaleur, ventilateurs, énergie, batterie, accessoires, uptime, micro, coupés, premièresParoles, portefeuilles
    var id: String { rawValue }

    var titre: String {
        switch self {
        case .processeur: String(localized: "Processeur", comment: "Panneau de la barre, cellule")
        case .gpu: String(localized: "GPU", comment: "Widget de la barre de menus")
        case .mémoire: String(localized: "Mémoire", comment: "Tuile Performance")
        case .disque: String(localized: "Disque", comment: "Widget de la barre de menus")
        case .réseau: String(localized: "Réseau", comment: "Nom d'une rubrique, dans la barre du haut et le titre de la fenetre")
        case .chaleur: String(localized: "Température", comment: "Widget de la barre de menus")
        case .ventilateurs: String(localized: "Ventilateurs", comment: "Widget de la barre de menus")
        case .énergie: String(localized: "Consommation", comment: "Widget de la barre de menus")
        case .micro: String(localized: "Micro", comment: "Widget de la barre de menus")
        case .batterie: String(localized: "Batterie", comment: "Widget de la barre de menus")
        case .accessoires: String(localized: "Accessoires", comment: "Widget de la barre de menus")
        case .uptime: String(localized: "Allumé depuis", comment: "Widget de la barre de menus")
        case .coupés: String(localized: "Coupés aujourd'hui", comment: "Widget de la barre de menus")
        case .premièresParoles: String(localized: "Premières paroles", comment: "Texte de Vigyl")
        case .portefeuilles: String(localized: "Portefeuilles", comment: "Widget de la barre de menus")
        }
    }

    var phrase: String {
        switch self {
        case .processeur: String(localized: "Le processeur occupé, chaque cœur, et les apps qui le prennent.", comment: "Widget de la barre de menus")
        case .gpu: String(localized: "Le processeur graphique occupé, et sa courbe.", comment: "Widget de la barre de menus")
        case .mémoire: String(localized: "La mémoire utilisée, la pression, et les apps qui la tiennent, avec Quitter.", comment: "Widget de la barre de menus")
        case .disque: String(localized: "La place utilisée et libre, les lectures et écritures, et qui écrit.", comment: "Widget de la barre de menus")
        case .réseau: String(localized: "L'envoi et la réception maintenant, les apps derrière, tes adresses.", comment: "Widget de la barre de menus")
        case .chaleur: String(localized: "Les degrés du processeur, du GPU, du stockage et de la batterie.", comment: "Widget de la barre de menus")
        case .ventilateurs: String(localized: "Les tours par minute de chaque ventilateur.", comment: "Widget de la barre de menus")
        case .énergie: String(localized: "Les watts que tout le Mac consomme.", comment: "Widget de la barre de menus")
        case .micro: String(localized: "Si une app écoute le micro, et laquelle.", comment: "Widget de la barre de menus")
        case .batterie: String(localized: "La charge, le temps restant et le nombre de cycles.", comment: "Widget de la barre de menus")
        case .accessoires: String(localized: "La batterie de ta souris, de tes écouteurs et de leur boîtier.", comment: "Widget de la barre de menus")
        case .uptime: String(localized: "Le temps depuis le démarrage du Mac.", comment: "Widget de la barre de menus")
        case .coupés: String(localized: "Les flux réseau coupés par tes règles depuis minuit.", comment: "Widget de la barre de menus")
        case .premièresParoles: String(localized: "Les apps qui ont parlé à internet pour la première fois aujourd'hui.", comment: "Widget de la barre de menus")
        case .portefeuilles: String(localized: "Les apps de portefeuille sous garde, les extensions à vérifier.", comment: "Widget de la barre de menus")
        }
    }

    var symbole: String {
        switch self {
        case .processeur: "cpu"
        case .gpu: "rectangle.3.group"
        case .mémoire: "memorychip"
        case .disque: "internaldrive"
        case .réseau: "arrow.up.arrow.down"
        case .chaleur: "thermometer.medium"
        case .ventilateurs: "fan"
        case .énergie: "bolt"
        case .micro: "mic"
        case .batterie: "battery.75percent"
        case .accessoires: "computermouse"
        case .uptime: "power"
        case .coupés: "hand.raised.fill"
        case .premièresParoles: "quote.bubble"
        case .portefeuilles: "bitcoinsign.circle"
        }
    }

    /// La rubrique que « Ouvrir dans Vigyl » ouvre depuis le panneau.
    var rubrique: String {
        switch self {
        case .processeur, .gpu, .mémoire, .chaleur, .ventilateurs, .énergie, .batterie, .accessoires, .uptime: "performance"
        case .micro: "ensemble"
        case .disque: "ménage"
        case .réseau, .coupés, .premièresParoles: "narc"
        case .portefeuilles: "crypto"
        }
    }

    var parties: [String] {
        switch self {
        case .disque: [String(localized: "Utilisé (U)", comment: "Widget, partie à colorer"), String(localized: "Libre (F)", comment: "Widget, partie à colorer")]
        case .réseau: [String(localized: "Envoi (↑)", comment: "Widget, partie à colorer"), String(localized: "Réception (↓)", comment: "Widget, partie à colorer")]
        case .processeur, .gpu, .mémoire: [String(localized: "Étiquette", comment: "Widget, partie à colorer"), String(localized: "Valeur", comment: "Widget, partie à colorer")]
        default: [String(localized: "Icône", comment: "Widget, partie à colorer"), String(localized: "Texte", comment: "Widget, partie à colorer")]
        }
    }

    static let parDéfaut: [WidgetDeBarre] = [.disque, .réseau, .processeur, .mémoire, .gpu]
}

// MARK: - Les couleurs

/// Les couleurs d'une partie de widget. `barre` laisse la couleur de la barre de menus (blanc en
/// sombre, noir en clair), et c'est le défaut. Les autres sont les couleurs système de macOS, qui
/// restent lisibles sur une barre claire comme sombre.
enum CouleurDeWidget: String, CaseIterable, Identifiable {
    case barre, rouge, orange, jaune, vert, menthe, cyan, bleu, violet, rose
    var id: String { rawValue }

    var couleur: Color? {
        switch self {
        case .barre: nil
        case .rouge: Color(nsColor: .systemRed)
        case .orange: Color(nsColor: .systemOrange)
        case .jaune: Color(nsColor: .systemYellow)
        case .vert: Color(nsColor: .systemGreen)
        case .menthe: Color(nsColor: .systemMint)
        case .cyan: Color(nsColor: .systemCyan)
        case .bleu: Color(nsColor: .systemBlue)
        case .violet: Color(nsColor: .systemPurple)
        case .rose: Color(nsColor: .systemPink)
        }
    }

    var nom: String {
        switch self {
        case .barre: String(localized: "Comme la barre", comment: "Couleur d'un widget")
        case .rouge: String(localized: "Rouge", comment: "Couleur d'un widget")
        case .orange: String(localized: "Orange", comment: "Couleur d'un widget")
        case .jaune: String(localized: "Jaune", comment: "Couleur d'un widget")
        case .vert: String(localized: "Vert", comment: "Couleur d'un widget")
        case .menthe: String(localized: "Menthe", comment: "Couleur d'un widget")
        case .cyan: String(localized: "Cyan", comment: "Couleur d'un widget")
        case .bleu: String(localized: "Bleu", comment: "Couleur d'un widget")
        case .violet: String(localized: "Violet", comment: "Couleur d'un widget")
        case .rose: String(localized: "Rose", comment: "Couleur d'un widget")
        }
    }
}

// MARK: - La personnalisation

/// Ce qu'un widget montre dans la barre.
enum FormeDeWidget: String, CaseIterable, Identifiable {
    case chiffre, courbe, lesDeux
    var id: String { rawValue }
    var nom: String {
        switch self {
        case .chiffre: String(localized: "Chiffre", comment: "Widget, ce qu'il montre")
        case .courbe: String(localized: "Courbe", comment: "Widget, ce qu'il montre")
        case .lesDeux: String(localized: "Les deux", comment: "Widget, ce qu'il montre")
        }
    }
}

/// Le capteur que montre le widget Température.
enum SondeDeWidget: String, CaseIterable, Identifiable {
    case processeur, gpu, stockage, batterie
    var id: String { rawValue }
    var nom: String {
        switch self {
        case .processeur: String(localized: "Processeur", comment: "Panneau de la barre, cellule")
        case .gpu: "GPU"
        case .stockage: String(localized: "Stockage", comment: "Widget Température")
        case .batterie: String(localized: "Batterie", comment: "Widget de la barre de menus")
        }
    }
}

extension WidgetDeBarre {
    /// Une mesure qui se dessine sur une échelle fixe.
    var aUneCourbe: Bool { [.processeur, .gpu, .mémoire, .chaleur, .énergie].contains(self) }
    /// Le disque et le réseau ont deux lignes, « U » et « F », « ↑ » et « ↓ » : sans elles, on ne sait plus laquelle est laquelle.
    var étiquetteSeCache: Bool { self != .disque && self != .réseau }
    /// Ceux qui ont une icône, et peuvent porter un mot à la place.
    var aUneIcône: Bool { étiquetteSeCache && ![.processeur, .gpu, .mémoire].contains(self) }
    /// Le mot au-dessus de la valeur. Celui des accessoires dépend de l'appareil montré (`Accessoire.sigle`).
    var sigle: String {
        switch self {
        case .processeur: "CPU"
        case .gpu: "GPU"
        case .mémoire: "MEM"
        case .chaleur: String(localized: "TEMP", comment: "Barre de menus, étiquette en capitales au-dessus d'une valeur, 7 lettres au plus")
        case .ventilateurs: String(localized: "VENTIL", comment: "Barre de menus, étiquette en capitales au-dessus d'une valeur, 7 lettres au plus")
        case .énergie: String(localized: "WATTS", comment: "Barre de menus, étiquette en capitales au-dessus d'une valeur, 7 lettres au plus")
        case .batterie: String(localized: "BATTERIE", comment: "Barre de menus, étiquette en capitales au-dessus d'une valeur, 7 lettres au plus")
        case .uptime: String(localized: "ALLUMÉ", comment: "Barre de menus, étiquette en capitales au-dessus d'une valeur, 7 lettres au plus")
        case .micro: String(localized: "MICRO", comment: "Barre de menus, étiquette en capitales au-dessus d'une valeur, 7 lettres au plus")
        case .coupés: String(localized: "COUPÉS", comment: "Barre de menus, étiquette en capitales au-dessus d'une valeur, 7 lettres au plus")
        case .premièresParoles: String(localized: "NOUVEAU", comment: "Barre de menus, étiquette en capitales au-dessus d'une valeur, 7 lettres au plus")
        case .portefeuilles: String(localized: "CRYPTO", comment: "Barre de menus, étiquette en capitales au-dessus d'une valeur, 7 lettres au plus")
        case .accessoires, .disque, .réseau: ""
        }
    }
    var seuils: String? {
        switch self {
        case .processeur, .gpu: String(localized: "orange à 80 %, rouge à 95 %, pendant quelques secondes", comment: "Widget, seuils de l'alerte de couleur")
        case .mémoire: String(localized: "orange puis rouge selon la pression que donne macOS", comment: "Widget, seuils de l'alerte de couleur")
        case .disque: String(localized: "orange sous 10 % libres, rouge sous 5 %", comment: "Widget, seuils de l'alerte de couleur")
        case .chaleur: String(localized: "orange puis rouge quand le capteur choisi chauffe", comment: "Widget, seuils de l'alerte de couleur")
        case .batterie: String(localized: "orange à 20 %, rouge à 10 %, sur batterie", comment: "Widget, seuils de l'alerte de couleur")
        case .accessoires: String(localized: "orange à 20 %, rouge à 10 %, sauf en charge", comment: "Widget, seuils de l'alerte de couleur")
        case .micro: String(localized: "orange quand une app écoute", comment: "Widget, seuils de l'alerte de couleur")
        default: nil
        }
    }
}

// MARK: - Les mesures et la barre

@MainActor @Observable final class Widgets {
    /// Les widgets dans la barre, de gauche à droite.
    private(set) var placés: [WidgetDeBarre]
    /// La couleur de chaque partie colorée, clé « widget.partie » (« disque.0 » pour le U).
    /// Absente : la couleur de la barre.
    private(set) var couleurs: [String: String]
    /// Vrai : tous les widgets dans UN SEUL élément de la barre, et l'écart entre eux se règle.
    /// Faux (défaut) : un élément par widget, que ⌘ glisser déplace un par un, mais séparés par
    /// l'écart que macOS met entre deux éléments, qu'une app ne règle pas.
    private(set) var regroupés: Bool
    private(set) var œilGroupé: Bool
    /// L'œil et les widgets dans un seul élément, quand `avecLŒil`.
    let groupe = GroupeDeLŒil()
    /// En points, ce que le curseur montre. Regroupés : l'écart VU entre deux widgets, 0 les fait se
    /// toucher. Séparés : ce qui s'ajoute à l'écart de macOS. Gardé à part pour chaque mode.
    private(set) var espacement: Double
    /// 0 à 20 points : 20, c'est plus large que l'écart de macOS lui même (16 au plus).
    static let espacements: ClosedRange<Double> = 0...20
    var espacementParDéfaut: Double { regroupés ? 6 : 0 }
    static let airDesLettres: Double = 2
    var écartDesImages: Double { espacement - Self.airDesLettres }

    private(set) var réglages: [String: String] = UserDefaults.standard.dictionary(forKey: cléDesRéglages) as? [String: String] ?? [:]
    private static let cléDesRéglages = "réglagesDesWidgets"
    /// Secondes entre deux lectures. 2 : le rythme d'iStat Menus par défaut, et assez pour qu'un débit se lise.
    private(set) var cadence: Int = cadences.contains(UserDefaults.standard.integer(forKey: cléDeLaCadence)) ? UserDefaults.standard.integer(forKey: cléDeLaCadence) : 2
    static let cadences = [1, 2, 5]
    private static let cléDeLaCadence = "cadenceDesWidgets"

    // Les mesures, relues à cette cadence.
    private(set) var processeur: Double?
    private(set) var cœurs: [Double] = []
    private(set) var gpu: Double?
    /// Les processus qui occupent le GPU, en % du temps du processeur graphique sur l'intervalle,
    /// comme la colonne « % GPU » du Moniteur d'activité. Nil : macOS ne donne pas le temps par app.
    private(set) var appsGPU: [(pid: pid_t, nom: String, pourCent: Double)]?
    /// Vrai dès qu'un intervalle a été mesuré : `appsGPU` nil veut alors dire « illisible ».
    private(set) var gpuParAppMesuré = false
    private(set) var mémoireUtilisée: UInt64?
    private(set) var pression: Int32?
    private(set) var disqueLibre: Int64?
    private(set) var disqueTotal: Int64?
    /// Octets par seconde.
    private(set) var lecture: Double?
    private(set) var écriture: Double?
    private(set) var envoi: Double?
    private(set) var réception: Double?
    private(set) var batterie: MesuresDeBarre.Batterie?
    private(set) var chaleur: ProcessInfo.ThermalState = .nominal
    private(set) var capteurs = RelevéDesCapteurs()
    /// Faux tant que les capteurs n'ont pas répondu une première fois.
    private(set) var capteursLus = false
    /// Vrai après la première lecture du micro : « au repos » se mesure, avant c'est « … ».
    private(set) var microLu = false
    /// La rubrique est à l'écran : elle montre tous les widgets, donc tous les capteurs.
    @ObservationIgnored var pageOuverte = false { didSet { if pageOuverte { symbolesDeMacOS = MesuresDeBarre.symbolesDeMacOS(); relèveLesCapteurs() } } }
    fileprivate(set) var courbeTempérature: [Double] = []
    fileprivate(set) var courbeWatts: [Double] = []
    private(set) var adresses: [String] = []
    /// Les symboles de macOS dans la vraie barre, pour la barre virtuelle.
    private(set) var symbolesDeMacOS: [String] = []
    /// Les apps qui parlent au réseau maintenant (octets par seconde, d'après le filtre réseau).
    private(set) var appsRéseau: [(nom: String, envoi: Double, réception: Double)] = []

    // Les 60 dernières lectures, pour les courbes : deux minutes à la cadence de départ.
    static let historique = 60
    private(set) var courbeProcesseur: [Double] = []
    private(set) var courbeGPU: [Double] = []
    private(set) var courbeMémoire: [Double] = []
    /// Le capteur choisi pour le widget Température, dans sa petite courbe.
    fileprivate(set) var courbeSonde: [Double] = []
    private(set) var courbeEnvoi: [Double] = []
    private(set) var courbeRéception: [Double] = []
    private(set) var courbeLecture: [Double] = []
    private(set) var courbeÉcriture: [Double] = []

    @ObservationIgnored weak var vigie: Vigie?
    @ObservationIgnored private var ticksAvant: [[UInt32]] = []
    @ObservationIgnored private var réseauAvant: [String: (reçus: UInt32, envoyés: UInt32)] = [:]
    @ObservationIgnored private var disqueAvant: (lus: UInt64, écrits: UInt64)?
    @ObservationIgnored private var appsAvant: [String: (entrants: Int, sortants: Int)] = [:]
    @ObservationIgnored private var tempsGPUAvant: [pid_t: UInt64] = [:]
    @ObservationIgnored private var gpuParAppTracé = false
    @ObservationIgnored private var instantAvant: ContinuousClock.Instant?
    @ObservationIgnored private var éléments: [ÉlémentDeBarreDeMenus] = []
    @ObservationIgnored private var regroupésCréé: Bool?
    @ObservationIgnored private var avecLŒilCréé = false
    /// Vrai quand l'ordre vient d'être changé DANS VIGYL : les positions que macOS a gardées sont
    /// oubliées avant de recréer les éléments, sinon il les remettrait à l'ancienne place.
    @ObservationIgnored private var oublieLesPositions = false
    /// Une passe sans relire l'ordre réel après une création : macOS n'a pas encore posé les éléments.
    @ObservationIgnored private var attenteAprèsCréation = 0
    /// L'ordre dans lequel les icônes ont été créées : s'il diffère de `placés`, tout est recréé.
    @ObservationIgnored private var ordreCréé: [WidgetDeBarre] = []
    @ObservationIgnored private var premièreLecture = true
    @ObservationIgnored private let lecteurDesCapteurs = CapteursDuMac()
    @ObservationIgnored private var lectureDesCapteurs = false
    @ObservationIgnored private var lectureDeLaPlace: ContinuousClock.Instant?

    private static let cléDesPlacés = "widgetsDeLaBarre"
    private static let cléDesCouleurs = "couleursDesWidgets"
    private static let cléRegroupés = "widgetsRegroupés"
    private static let cléŒilGroupé = "œilAvecLesWidgets"
    private static let ancienneCléEspacement = "espacementDesWidgets"
    private static func cléEspacement(_ regroupés: Bool) -> String { regroupés ? "écartDesWidgets.regroupés" : "écartDesWidgets.séparés" }
    static func nomDeSauvegarde(_ w: WidgetDeBarre) -> String { "vigyl.widget.\(w.rawValue)" }
    static let nomDuGroupe = "vigyl.widgets"

    init() {
        if let brut = UserDefaults.standard.array(forKey: Self.cléDesPlacés) as? [String] {
            placés = brut.compactMap(WidgetDeBarre.init(rawValue:))
        } else {
            placés = WidgetDeBarre.parDéfaut
        }
        couleurs = UserDefaults.standard.dictionary(forKey: Self.cléDesCouleurs) as? [String: String] ?? [:]
        regroupés = UserDefaults.standard.bool(forKey: Self.cléRegroupés)
        œilGroupé = UserDefaults.standard.bool(forKey: Self.cléŒilGroupé)
        espacement = 0
        espacement = litLEspacement()
    }

    // MARK: L'espacement

    /// L'espacement gardé pour le mode en cours ; à défaut, l'ancien réglage converti, qui donne le
    /// même écart à l'écran.
    private func litLEspacement() -> Double {
        let d = UserDefaults.standard
        let lu = d.object(forKey: Self.cléEspacement(regroupés)) as? Double
            ?? (d.object(forKey: Self.ancienneCléEspacement) as? Double).map { regroupés ? $0 + Self.airDesLettres : max(0, $0) }
            ?? espacementParDéfaut
        return min(max(lu, Self.espacements.lowerBound), Self.espacements.upperBound)
    }

    func regroupe(_ oui: Bool) {
        regroupés = oui
        UserDefaults.standard.set(oui, forKey: Self.cléRegroupés)
        espacement = litLEspacement()
        vigie?.trace("widgets", oui ? String(localized: "widgets regroupés en un seul élément", comment: "Texte de Vigyl : trace, constat ou notification")
                                    : String(localized: "widgets séparés, un élément chacun", comment: "Texte de Vigyl : trace, constat ou notification"))
        rafraîchitLaBarre()
    }

    func espace(_ points: Double) {
        // Au demi point : sur un écran Retina, un demi point est un pixel.
        let v = min(max((points * 2).rounded() / 2, Self.espacements.lowerBound), Self.espacements.upperBound)
        guard v != espacement else { return }
        espacement = v
        UserDefaults.standard.set(v, forKey: Self.cléEspacement(regroupés))
        rafraîchitLaBarre()
    }


    // MARK: Les couleurs

    func couleur(_ w: WidgetDeBarre, _ partie: Int) -> CouleurDeWidget {
        couleurs["\(w.rawValue).\(partie)"].flatMap(CouleurDeWidget.init(rawValue:)) ?? .barre
    }

    /// Vrai si une partie au moins a une couleur : l'icône de la barre n'est plus une image modèle.
    func estColoré(_ w: WidgetDeBarre) -> Bool {
        couleur(w, 0) != .barre || couleur(w, 1) != .barre || niveau(w) != nil
    }

    // MARK: La personnalisation

    func forme(_ w: WidgetDeBarre) -> FormeDeWidget { w.aUneCourbe ? réglages["\(w.rawValue).forme"].flatMap(FormeDeWidget.init) ?? .chiffre : .chiffre }
    func sansÉtiquette(_ w: WidgetDeBarre) -> Bool { w.étiquetteSeCache && réglages["\(w.rawValue).étiquette"] == "non" }
    func enTexte(_ w: WidgetDeBarre) -> Bool { w.aUneIcône && (réglages["\(w.rawValue).style"] ?? (w == .accessoires ? "texte" : "icône")) == "texte" }
    func écris(_ texte: Bool, pour w: WidgetDeBarre) { règle(w, "style", texte ? "texte" : "icône") }
    func parties(_ w: WidgetDeBarre) -> [String] { enTexte(w) ? WidgetDeBarre.processeur.parties : w.parties }
    func alerte(_ w: WidgetDeBarre) -> Bool { w.seuils != nil && réglages["\(w.rawValue).alerte"] == "oui" }
    var sonde: SondeDeWidget { réglages["chaleur.sonde"].flatMap(SondeDeWidget.init) ?? .processeur }

    func choisis(_ f: FormeDeWidget, pour w: WidgetDeBarre) { règle(w, "forme", f == .chiffre ? nil : f.rawValue) }
    func montreLÉtiquette(_ oui: Bool, de w: WidgetDeBarre) { règle(w, "étiquette", oui ? nil : "non") }
    func alerte(_ oui: Bool, sur w: WidgetDeBarre) { règle(w, "alerte", oui ? "oui" : nil) }
    func choisis(_ s: SondeDeWidget) { courbeSonde = []; règle(.chaleur, "sonde", s == .processeur ? nil : s.rawValue) }
    private func règle(_ w: WidgetDeBarre, _ quoi: String, _ v: String?) {
        réglages["\(w.rawValue).\(quoi)"] = v
        UserDefaults.standard.set(réglages, forKey: Self.cléDesRéglages)
        vigie?.trace("widgets", String(localized: "réglage de \(w.titre) : \(quoi) \(v ?? String(localized: "par défaut", comment: "Mot d'une trace"))", comment: "Texte de Vigyl : trace, constat ou notification"))
        rafraîchitLaBarre()
    }
    func change(cadence s: Int) {
        guard Self.cadences.contains(s), s != cadence else { return }
        cadence = s
        UserDefaults.standard.set(s, forKey: Self.cléDeLaCadence)
        vigie?.trace("widgets", String(localized: "une lecture toutes les \(s) s", comment: "Texte de Vigyl : trace, constat ou notification"))
    }
    /// Les couleurs d'avant « Mêmes couleurs pour tous » : un clic ne doit pas perdre un choix fait widget par widget.
    private(set) var couleursAvant: [String: String]?
    func reprendsLesCouleurs() {
        guard let c = couleursAvant else { return }
        (couleurs, couleursAvant) = (c, nil)
        UserDefaults.standard.set(couleurs, forKey: Self.cléDesCouleurs)
        rafraîchitLaBarre()
    }
    /// Les deux couleurs de ce widget, données à tous les autres.
    func donneSesCouleurs(_ modèle: WidgetDeBarre) {
        if couleursAvant == nil { couleursAvant = couleurs }
        for w in WidgetDeBarre.allCases { for p in 0...1 { let c = couleur(modèle, p); couleurs["\(w.rawValue).\(p)"] = c == .barre ? nil : c.rawValue } }
        UserDefaults.standard.set(couleurs, forKey: Self.cléDesCouleurs)
        rafraîchitLaBarre()
    }

    /// Les degrés du capteur choisi.
    var degrés: Double? {
        switch sonde {
        case .processeur: capteurs.processeur
        case .gpu: capteurs.gpu
        case .stockage: capteurs.stockage
        case .batterie: capteurs.batterie
        }
    }
    /// 20 dernières lectures : plus, elles se confondent dans 26 points de large.
    func petiteCourbe(_ w: WidgetDeBarre) -> (valeurs: [Double], plafond: Double) {
        switch w {
        case .processeur: (courbeProcesseur.suffix(20), 100)
        case .gpu: (courbeGPU.suffix(20), 100)
        case .mémoire: (courbeMémoire.suffix(20), 100)
        // 110 °C : au dessus, la puce s'éteint. Les watts, à leur plus haut récent, et 60 au moins.
        case .chaleur: (courbeSonde.suffix(20), 110)
        case .énergie: (courbeWatts.suffix(20), max(60, courbeWatts.max() ?? 0))
        default: ([], 1)
        }
    }

    func niveau(_ w: WidgetDeBarre) -> CouleurDeWidget? {
        guard alerte(w) else { return nil }
        func haut(_ v: Double?, _ orange: Double, _ rouge: Double) -> CouleurDeWidget? { v.flatMap { $0 >= rouge ? .rouge : $0 >= orange ? .orange : nil } }
        // UNE CHARGE QUI DURE, PAS UN PIC : la moyenne des 6 dernières secondes (deux lectures au moins). Mesuré le
        // 24 décembre 2026 : une seule seconde à 95 % sur un Mac au calme mettait le widget au rouge.
        func tenue(_ c: [Double]) -> Double? {
            let n = max(2, 6 / cadence)
            return c.count >= n ? c.suffix(n).reduce(0, +) / Double(n) : nil
        }
        switch w {
        case .processeur: return haut(tenue(courbeProcesseur), 80, 95)
        case .gpu: return haut(tenue(courbeGPU), 80, 95)
        // 1 normal, 2 élevée, 4 critique : les valeurs de macOS.
        case .mémoire: return haut(pression.map(Double.init), 2, 4)
        case .disque:
            guard let l = disqueLibre, let t = disqueTotal, t > 0 else { return nil }
            return haut(100 - Double(l) / Double(t) * 100, 90, 95)
        case .chaleur:
            return switch sonde {
            case .processeur, .gpu: haut(degrés, 95, 105)
            case .stockage: haut(degrés, 60, 70)
            case .batterie: haut(degrés, 40, 45)
            }
        case .batterie: return batterie.flatMap { $0.surSecteur ? nil : haut(100 - Double($0.pourCent), 80, 90) }
        case .accessoires: return Accessoires.partagé.principal.flatMap { $0.enCharge ? nil : haut(100 - Double($0.pourCent), 80, 90) }
        case .micro: return capteurs.micro.isEmpty ? nil : .orange
        default: return nil
        }
    }

    func colore(_ w: WidgetDeBarre, _ partie: Int, en c: CouleurDeWidget) {
        let clé = "\(w.rawValue).\(partie)"
        couleursAvant = nil
        if c == .barre { couleurs[clé] = nil } else { couleurs[clé] = c.rawValue }
        UserDefaults.standard.set(couleurs, forKey: Self.cléDesCouleurs)
        vigie?.trace("widgets", String(localized: "couleur de \(w.titre), \(w.parties[partie]) : \(c.nom)", comment: "Texte de Vigyl : trace, constat ou notification"))
        rafraîchitLaBarre()
    }

    func démarre(vigie: Vigie) {
        self.vigie = vigie
        let positions = UserDefaults.standard.dictionaryRepresentation()
            .filter { $0.key.hasPrefix("NSStatusItem") }
            .map { "\($0.key) = \($0.value)" }.sorted()
        vigie.trace("widgets", String(localized: "positions gardées par macOS : \(positions.isEmpty ? "aucune" : positions.joined(separator: " ; "))", comment: "Texte de Vigyl : trace, constat ou notification"))
        MenuDeLaBarre.partagé.écouteLŒil(vigie: vigie, widgets: self)
        RaisonDArrêt.démarre { vigie.trace("vigyl", $0) }
        MiseÀJour.partagé.démarre { [weak vigie] in vigie?.trace("vigyl", $0) }
        IcônesDeLaBarre.partagé.démarre { [weak vigie] in vigie?.trace("barre", $0) }
        IcôneDuMicro.partagé.démarre { [weak vigie] in vigie?.trace("barre", $0) }
        vigie.brancheLesRetours()
        PhotoDeLaBarre.partagé.trace = { [weak vigie] in vigie?.trace("barre", $0) }
        Task { await boucle() }
    }

    // MARK: Les gestes de la rubrique

    func place(_ w: WidgetDeBarre, avant cible: WidgetDeBarre? = nil) {
        placés.removeAll { $0 == w }
        if let cible, let i = placés.firstIndex(of: cible) { placés.insert(w, at: i) } else { placés.append(w) }
        if cible != nil { oublieLesPositions = true }
        enregistre()
    }

    func retire(_ w: WidgetDeBarre) {
        placés.removeAll { $0 == w }
        enregistre()
    }

    func remetParDéfaut() {
        placés = WidgetDeBarre.parDéfaut
        oublieLesPositions = true
        enregistre()
    }

    private func enregistre() {
        UserDefaults.standard.set(placés.map(\.rawValue), forKey: Self.cléDesPlacés)
        vigie?.trace("widgets", String(localized: "barre de menus : \(placés.map(\.titre).joined(separator: ", "))", comment: "Texte de Vigyl : trace, constat ou notification"))
        rafraîchitLaBarre()
    }

    /// Vrai pour une fenêtre de la barre de menus qui n'est à aucun widget : celle de l'œil. Il peut
    /// y en avoir une par écran, d'où le test plutôt qu'une comparaison avec la première.
    func porteLŒil(_ f: NSWindow) -> Bool { f.className.contains("StatusBar") && !groupe.possède(f) && !éléments.contains { $0.possède(f) } }

    /// Le réglage « Avec l'œil de Vigyl » : sans effet tant que les widgets ne sont pas regroupés.
    func groupeLŒil(_ oui: Bool) {
        œilGroupé = oui
        UserDefaults.standard.set(oui, forKey: Self.cléŒilGroupé)
        vigie?.trace("widgets", oui ? String(localized: "œil groupé avec les widgets", comment: "Texte de Vigyl : trace, constat ou notification")
                                    : String(localized: "œil séparé des widgets", comment: "Texte de Vigyl : trace, constat ou notification"))
        rafraîchitLaBarre()
    }
    var avecLŒil: Bool { regroupés && œilGroupé && !placés.isEmpty }

    // MARK: La boucle

    private func boucle() async {
        while !Task.isCancelled {
            mesure()
            rafraîchitLaBarre()
            do { try await Task.sleep(for: .seconds(cadence)) } catch { return }
        }
    }

    private func mesure() {
        let maintenant = ContinuousClock.now
        let secondes = instantAvant.map { Double($0.duration(to: maintenant).components.seconds) + Double($0.duration(to: maintenant).components.attoseconds) / 1e18 } ?? 0
        instantAvant = maintenant

        let ticks = MesuresDeBarre.ticksDesCœurs()
        if !ticksAvant.isEmpty {
            cœurs = MesuresDeBarre.occupation(avant: ticksAvant, après: ticks)
            processeur = cœurs.isEmpty ? nil : cœurs.reduce(0, +) / Double(cœurs.count)
        }
        ticksAvant = ticks

        gpu = MesuresDeBarre.occupationDuGPU()

        // Qui occupe le GPU : la différence du temps GPU de chaque processus, sur l'intervalle.
        let tempsGPU = MesuresDeBarre.tempsGPUParProcessus()
        if !tempsGPUAvant.isEmpty, secondes > 0 {
            var liste: [(pid: pid_t, nom: String, pourCent: Double)] = []
            for (pid, t) in tempsGPU.temps {
                guard let a = tempsGPUAvant[pid], t.ns > a else { continue }
                let pc = Double(t.ns - a) / (secondes * 1_000_000_000) * 100
                // Le nom de l'app quand c'en est une (« Brave Browser »), sinon celui du processus.
                let nom = NSRunningApplication(processIdentifier: pid)?.localizedName ?? t.nom
                if pc >= 0.1 { liste.append((pid, nom, min(pc, 100))) }
            }
            appsGPU = tempsGPU.avecTemps == 0 ? nil : Array(liste.sorted { $0.pourCent > $1.pourCent }.prefix(8))
            gpuParAppMesuré = true
            if !gpuParAppTracé {
                gpuParAppTracé = true
                vigie?.trace("widgets", String(localized: "GPU par app : \(tempsGPU.clients) clients du processeur graphique, \(tempsGPU.avecTemps) avec un temps GPU, \(liste.count) processus actifs", comment: "Texte de Vigyl : trace, constat ou notification"))
            }
        }
        tempsGPUAvant = tempsGPU.temps.mapValues(\.ns)

        if let c = CompositionMémoire(vm: SignauxPerformance.mémoire(), taillePage: SignauxPerformance.taillePage, total: SignauxPerformance.mémoireTotale) {
            mémoireUtilisée = c.programmes + c.système + c.compressée
        }
        pression = SignauxPerformance.pression()

        // LA PLACE DU DISQUE, HORS DU FIL PRINCIPAL : macOS met 18 à 64 ms à la calculer (mesuré le 24 décembre
        // 2026), et Vigyl se figeait d'autant toutes les 2 secondes. 10 s : elle bouge lentement.
        if lectureDeLaPlace.map({ $0.duration(to: maintenant) >= .seconds(10) }) ?? true {
            lectureDeLaPlace = maintenant
            Task { [weak self] in
                guard let p = await Task.detached(operation: { MesuresDeBarre.placeDuDisque() }).value, let self else { return }
                if self.disqueLibre != p.libre { self.disqueLibre = p.libre }
                if self.disqueTotal != p.total { self.disqueTotal = p.total }
            }
        }

        if let d = MesuresDeBarre.octetsDuDisque() {
            if let a = disqueAvant, secondes > 0 {
                lecture = Double(d.lus &- a.lus) / secondes
                écriture = Double(d.écrits &- a.écrits) / secondes
            }
            disqueAvant = d
        }

        let compteurs = MesuresDeBarre.compteursRéseau()
        if !réseauAvant.isEmpty, secondes > 0 {
            var reçus: UInt64 = 0, envoyés: UInt64 = 0
            for (nom, c) in compteurs {
                guard let a = réseauAvant[nom] else { continue }
                reçus += UInt64(c.reçus &- a.reçus)
                envoyés += UInt64(c.envoyés &- a.envoyés)
            }
            réception = Double(reçus) / secondes
            envoi = Double(envoyés) / secondes
        }
        réseauAvant = compteurs

        // LES APPS QUI PARLENT, D'APRÈS LE FILTRE RÉSEAU DE VIGYL : la différence de leurs octets
        // depuis la lecture précédente. iStat Menus ne voit pas ça par app ; Vigyl, si.
        if let agrégat = vigie?.agrégatFlux.applications {
            var parApp: [(nom: String, envoi: Double, réception: Double)] = []
            var nouveaux: [String: (entrants: Int, sortants: Int)] = [:]
            for (id, e) in agrégat {
                nouveaux[id] = (e.octetsEntrants, e.octetsSortants)
                if let a = appsAvant[id], secondes > 0 {
                    let r = Double(max(0, e.octetsEntrants - a.entrants)) / secondes
                    let s = Double(max(0, e.octetsSortants - a.sortants)) / secondes
                    if r + s > 0 { parApp.append((NomApplication.nom(pour: e.identifiantDePaquet), s, r)) }
                }
            }
            appsAvant = nouveaux
            appsRéseau = Array(parApp.sorted { $0.envoi + $0.réception > $1.envoi + $1.réception }.prefix(5))
        }

        relèveLesCapteurs()
        if pageOuverte {
            let s = MesuresDeBarre.symbolesDeMacOS()
            if s != symbolesDeMacOS { symbolesDeMacOS = s }
        }
        batterie = MesuresDeBarre.batterie()
        if pageOuverte || placés.contains(.accessoires) { Accessoires.partagé.relève { [weak vigie] in vigie?.trace("widgets", $0) } }
        chaleur = ProcessInfo.processInfo.thermalState
        adresses = MesuresDeBarre.adressesLocales()

        func ajoute(_ v: Double?, à courbe: inout [Double]) {
            guard let v else { return }
            courbe.append(v)
            if courbe.count > Self.historique { courbe.removeFirst(courbe.count - Self.historique) }
        }
        ajoute(processeur, à: &courbeProcesseur)
        ajoute(gpu, à: &courbeGPU)
        ajoute(ÉtiquetteDeWidget.partMémoire(self).map(Double.init), à: &courbeMémoire)
        ajoute(envoi, à: &courbeEnvoi)
        ajoute(réception, à: &courbeRéception)
        ajoute(lecture, à: &courbeLecture)
        ajoute(écriture, à: &courbeÉcriture)

        // LA PREMIÈRE LECTURE AU LOG : ce que chaque source a rendu, pour mesurer ce qui marche
        // sur CE Mac (GPU et disque sont des `hypothèse` tant que ce n'est pas vu).
        if premièreLecture {
            premièreLecture = false
            let gpuLu = gpu.map { "\(Int($0)) %" } ?? String(localized: "illisible", comment: "Mot d'une trace")
            let disqueLu = disqueAvant != nil ? String(localized: "lisibles", comment: "Mot d'une trace") : String(localized: "illisibles", comment: "Mot d'une trace")
            vigie?.trace("widgets", String(localized: "première lecture : \(ticks.count) cœurs, GPU \(gpuLu), octets du disque \(disqueLu), \(compteurs.count) interfaces réseau, batterie \(batterie.map { "\($0.pourCent) %" } ?? String(localized: "absente", comment: "Mot d'une trace")) ; barre : \(placés.map(\.titre).joined(separator: ", "))", comment: "Texte de Vigyl : trace, constat ou notification"))
        }
    }

    /// Hors du fil principal : le premier relevé parcourt les clés du Mac, 153 ms (mesuré). Un relevé à la fois.
    private func relèveLesCapteurs() {
        let degrés = pageOuverte || placés.contains { [.chaleur, .ventilateurs, .énergie].contains($0) }, micro = pageOuverte || placés.contains(.micro)
        guard !lectureDesCapteurs, degrés || micro else { return }
        lectureDesCapteurs = true
        Task { [weak self, lecteurDesCapteurs] in
            let r = await lecteurDesCapteurs.relève(degrés: degrés, micro: micro)
            guard let self else { return }
            self.lectureDesCapteurs = false
            if self.capteurs != r { self.capteurs = r }
            for (v, c) in [(r.processeur, \Widgets.courbeTempérature), (self.degrés, \Widgets.courbeSonde), (r.watts, \Widgets.courbeWatts)] {
                guard let v else { continue }
                self[keyPath: c].append(v)
                if self[keyPath: c].count > Self.historique { self[keyPath: c].removeFirst() }
            }
            if micro, !self.microLu { self.microLu = true }
            guard degrés, !self.capteursLus else { return }
            self.capteursLus = true
            func d(_ x: Double?) -> String { x.map { "\(Int($0.rounded()))" } ?? "?" }
            self.vigie?.trace("widgets", String(localized: "capteurs : processeur \(d(r.processeur)) °C, GPU \(d(r.gpu)) °C, stockage \(d(r.stockage)) °C, batterie \(d(r.batterie)) °C, \(r.ventilateurs.count) ventilateurs, \(d(r.watts)) W", comment: "Texte de Vigyl : trace, constat ou notification"))
        }
    }

    /// Les apps qui tiennent le micro, par leur nom.
    var quiÉcoute: [String] {
        Array(Set(capteurs.micro.map { NSRunningApplication(processIdentifier: $0)?.localizedName ?? "pid \($0)" })).sorted()
    }

    // MARK: La vraie barre de menus

    /// Crée, met à jour et retire les éléments de la barre, dans l'ordre de `placés`. macOS place un
    /// nouvel élément à GAUCHE des précédents : on les crée donc de droite à gauche.
    private func rafraîchitLaBarre() {
        guard let vigie else { return }
        if placés != ordreCréé || regroupés != regroupésCréé || avecLŒil != avecLŒilCréé {
            for é in éléments { é.retire() }
            éléments = []
            if oublieLesPositions {
                // L'ordre vient d'être choisi dans Vigyl : il prime sur les places gardées par macOS.
                for w in WidgetDeBarre.allCases {
                    UserDefaults.standard.removeObject(forKey: "NSStatusItem Preferred Position \(Self.nomDeSauvegarde(w))")
                }
                UserDefaults.standard.removeObject(forKey: "NSStatusItem Preferred Position \(Self.nomDuGroupe)")
                oublieLesPositions = false
            }
            if avecLŒil {
                // Aucun élément à créer ici : le groupe a le sien, avec l'œil dedans.
            } else if regroupés {
                if !placés.isEmpty {
                    éléments = [ÉlémentDeBarreDeMenus(membres: placés, nom: Self.nomDuGroupe, widgets: self, vigie: vigie)]
                }
            } else {
                for w in placés.reversed() {
                    éléments.append(ÉlémentDeBarreDeMenus(membres: [w], nom: Self.nomDeSauvegarde(w), widgets: self, vigie: vigie))
                }
            }
            ordreCréé = placés
            regroupésCréé = regroupés
            avecLŒilCréé = avecLŒil
            attenteAprèsCréation = 2
        }
        if avecLŒil {
            groupe.dessine(placés, écart: CGFloat(écartDesImages), widgets: self, vigie: vigie)
        } else {
            groupe.éteins()
        }
        for é in éléments {
            é.dessine(écart: regroupés ? CGFloat(écartDesImages) : 0, marge: regroupés ? 0 : CGFloat(espacement), modèle: !é.membres.contains(where: estColoré))
        }
        relisLOrdreRéel()
    }

    private func relisLOrdreRéel() {
        guard !regroupés, éléments.count > 1 else { return }
        if attenteAprèsCréation > 0 { attenteAprèsCréation -= 1; return }
        var positions: [(WidgetDeBarre, CGFloat)] = []
        for é in éléments {
            guard let x = é.positionÀLÉcran, x > 0, let w = é.membres.first else { return }
            positions.append((w, x))
        }
        let réel = positions.sorted { $0.1 < $1.1 }.map(\.0)
        guard réel != placés, Set(réel) == Set(placés) else { return }
        placés = réel
        ordreCréé = réel
        UserDefaults.standard.set(placés.map(\.rawValue), forKey: Self.cléDesPlacés)
        vigie?.trace("widgets", String(localized: "ordre relu dans la barre de menus : \(placés.map(\.titre).joined(separator: ", "))", comment: "Texte de Vigyl : trace, constat ou notification"))
    }
}

// MARK: - Le dessin

/// Le dessin des étiquettes, commun aux éléments des widgets et au groupe de l'œil.
@MainActor enum DessinDeBarre {
    /// Les bornes d'une étiquette dans la planche, en points depuis son bord gauche.
    typealias Borne = (début: CGFloat, fin: CGFloat)

    static var échelle: CGFloat { NSScreen.main?.backingScaleFactor ?? 2 }

    static func image<V: View>(_ vue: V, _ schéma: ColorScheme) -> NSImage? {
        let rendu = ImageRenderer(content: vue.environment(\.colorScheme, schéma))
        rendu.scale = échelle
        return rendu.nsImage
    }

    /// Les étiquettes posées côte à côte dans une seule image, à la résolution de l'écran.
    static func planche(_ images: [NSImage], écart: CGFloat) -> (NSImage, [Borne])? {
        var x: CGFloat = 0
        var bornes: [Borne] = []
        for (k, i) in images.enumerated() {
            if k > 0 { x += écart }
            bornes.append((x, x + i.size.width))
            x += i.size.width
        }
        if images.count == 1 { return (images[0], bornes) }
        let h = images.map(\.size.height).max() ?? 22
        guard x > 0, let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int((x * échelle).rounded(.up)), pixelsHigh: Int((h * échelle).rounded(.up)),
                                                bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                                colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return nil }
        rep.size = NSSize(width: x, height: h)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        for (k, i) in images.enumerated() {
            i.draw(in: NSRect(x: bornes[k].début, y: (h - i.size.height) / 2, width: i.size.width, height: i.size.height))
        }
        NSGraphicsContext.restoreGraphicsState()
        let image = NSImage(size: rep.size)
        image.addRepresentation(rep)
        return (image, bornes)
    }

    /// L'étiquette la plus proche de `x` : la souris dans l'écart entre deux compte pour le plus près.
    static func plusProche(_ x: CGFloat, _ bornes: [Borne]) -> Int? {
        bornes.indices.min { distance(x, bornes[$0]) < distance(x, bornes[$1]) }
    }
    private static func distance(_ x: CGFloat, _ b: Borne) -> CGFloat { x < b.début ? b.début - x : (x > b.fin ? x - b.fin : 0) }
}

// MARK: - Le panneau

/// Le panneau d'un widget, en verre, sous son icône.
@MainActor final class PanneauDeWidget {
    /// Le détail d'un widget, ou le panneau de l'œil quand il est groupé avec eux. Une seule fenêtre
    /// pour les deux : ouvrir l'un ferme l'autre par construction.
    enum Contenu: Equatable { case widget(WidgetDeBarre), œil }
    private let fenêtre = FenêtreDeVerre()
    private let hôte = NSHostingController(rootView: AnyView(EmptyView()))
    private unowned let widgets: Widgets
    private unowned let vigie: Vigie
    /// La fenêtre de la barre qui porte l'icône : ses clics sont laissés à qui la dessine.
    private let icône: () -> NSWindow?
    private var montré: Contenu?
    /// Le milieu du bord haut du panneau, à l'écran : fixe quand son contenu change de hauteur.
    private var ancre = NSPoint.zero
    private var écoutes: [Any] = []
    private var observations: [NSObjectProtocol] = []
    /// 6 points sous la barre de menus, 8 au moins du bord de l'écran : l'air des modules du
    /// Centre de contrôle.
    static let écartSousLaBarre: CGFloat = 6
    static let écartDuBord: CGFloat = 8

    init(widgets: Widgets, vigie: Vigie, icône: @escaping () -> NSWindow?) {
        self.widgets = widgets
        self.vigie = vigie
        self.icône = icône
        fenêtre.contentViewController = hôte
        fenêtre.échap = { [weak self] in self?.ferme() }
    }

    /// Un clic sur l'icône : ouvre, passe à un autre widget, ou ferme si c'est le même. `zone` est à
    /// l'écran.
    func bascule(_ w: Contenu, sous zone: NSRect) {
        if fenêtre.isVisible && w == montré { ferme(); return }
        montré = w
        let forme = RoundedRectangle(cornerRadius: FenêtreDeVerre.rayon, style: .continuous)
        hôte.rootView = switch w {
        case .widget(let w): AnyView(DétailDeWidget(widget: w).environment(widgets).environment(vigie).glassEffect(.regular, in: forme))
        case .œil: AnyView(Console(fermeLeGroupe: { [weak self] in self?.ferme() }).environment(vigie).glassEffect(.regular, in: forme))
        }
        ancre = NSPoint(x: zone.midX, y: zone.minY - Self.écartSousLaBarre)
        fenêtre.setContentSize(hôte.sizeThatFits(in: NSSize(width: 1_000, height: 2_000)))
        replace()
        fenêtre.makeKeyAndOrderFront(nil)
        guard écoutes.isEmpty else { return }
        // UN CLIC AILLEURS FERME, où qu'il tombe : dans une autre app (écoute globale, qui ne demande
        // aucune autorisation pour la souris), dans Vigyl (écoute locale), ou un passage à une
        // autre fenêtre au clavier (la fenêtre n'est plus la clé). Un clic sur l'icône elle même est
        // laissé à son propre geste : sinon ceci fermerait, et lui rouvrirait aussitôt.
        let boutons: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        if let g = NSEvent.addGlobalMonitorForEvents(matching: boutons, handler: { [weak self] _ in
            self?.clicAilleurs(nil)
        }) { écoutes.append(g) }
        if let l = NSEvent.addLocalMonitorForEvents(matching: boutons, handler: { [weak self] e in
            self?.clicAilleurs(e.window)
            return e
        }) { écoutes.append(l) }
        let centre = NotificationCenter.default
        observations = [
            centre.addObserver(forName: NSWindow.didResignKeyNotification, object: fenêtre, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.clicAilleurs(nil) }
            },
            // Le contenu a changé de hauteur : le bord haut reste sous la barre.
            centre.addObserver(forName: NSWindow.didResizeNotification, object: fenêtre, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.replace() }
            },
        ]
    }

    private func clicAilleurs(_ f: NSWindow?) {
        guard fenêtre.isVisible, f !== fenêtre else { return }
        if icône()?.frame.contains(NSEvent.mouseLocation) ?? false { return }
        ferme()
    }

    /// Centre le panneau sous l'icône, sans le laisser sortir de l'écran où elle est.
    private func replace() {
        let t = fenêtre.frame.size
        let écran = (NSScreen.screens.first { $0.frame.contains(ancre) } ?? NSScreen.main)?.visibleFrame ?? .infinite
        let x = min(max(ancre.x - t.width / 2, écran.minX + Self.écartDuBord), écran.maxX - t.width - Self.écartDuBord)
        let coin = NSPoint(x: x.rounded(), y: ancre.y.rounded())
        if fenêtre.frame.minX != coin.x || fenêtre.frame.maxY != coin.y { fenêtre.setFrameTopLeftPoint(coin) }
    }

    func ferme() {
        for é in écoutes { NSEvent.removeMonitor(é) }
        écoutes = []
        for o in observations { NotificationCenter.default.removeObserver(o) }
        observations = []
        guard fenêtre.isVisible else { return }
        fenêtre.orderOut(nil)
        montré = nil
        // LA VUE PART AVEC LE PANNEAU. Mémoire, CPU et Disque relisent chaque processus toutes les
        // 3 s tant que leur vue existe : une vue gardée derrière une fenêtre cachée continuerait.
        hôte.rootView = AnyView(EmptyView())
    }
}

// MARK: - Un élément de la barre

/// Un élément de la vraie barre de menus. Il porte un widget, ou tous quand ils sont regroupés : le
/// clic ouvre alors le panneau du widget sous la souris. Un clic droit ouvre le menu de Vigyl.
@MainActor final class ÉlémentDeBarreDeMenus: NSObject {
    private let élément: NSStatusItem
    private var panneau: PanneauDeWidget!
    let membres: [WidgetDeBarre]
    private unowned let widgets: Widgets
    private unowned let vigie: Vigie
    private var bornes: [DessinDeBarre.Borne] = []
    private var dernièreImage: Data?
    private var largeurTracée = false

    init(membres: [WidgetDeBarre], nom: String, widgets: Widgets, vigie: Vigie) {
        self.membres = membres
        self.widgets = widgets
        self.vigie = vigie
        élément = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        super.init()
        panneau = PanneauDeWidget(widgets: widgets, vigie: vigie) { [weak self] in self?.élément.button?.window }
        élément.autosaveName = nom
        élément.button?.target = self
        élément.button?.action = #selector(clic)
        élément.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        élément.button?.imagePosition = .imageOnly
        élément.button?.toolTip = membres.count == 1 ? membres[0].titre : nil
    }

    /// Vrai si cette fenêtre de la barre est celle de ce widget (le menu de l'œil les écarte).
    func possède(_ f: NSWindow) -> Bool { élément.button?.window === f }

    /// Le bord gauche de l'élément à l'écran, pour relire l'ordre réel de la barre.
    var positionÀLÉcran: CGFloat? { élément.button?.window?.frame.minX }

    /// `modèle` vrai : une image modèle, que macOS teinte comme les autres icônes de la barre.
    /// Faux (un widget coloré) : les couleurs restent, et le reste du texte prend la couleur de la
    /// barre lue sur son apparence, blanc sur une barre sombre, noir sur une claire ; relue à
    /// chaque passe de 2 s, donc un changement de fond d'écran se rattrape en 2 s au plus.
    func dessine(écart: CGFloat, marge: CGFloat, modèle: Bool) {
        let sombre = élément.button?.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let schéma: ColorScheme = modèle || !sombre ? .light : .dark
        let images = membres.compactMap { DessinDeBarre.image(ÉtiquetteDeWidget(widget: $0, widgets: widgets, vigie: vigie), schéma) }
        guard images.count == membres.count else { return }
        var empreinte = Data("\(modèle) \(écart) \(marge)".utf8)
        for i in images { empreinte.append(i.tiffRepresentation ?? Data()) }
        // Une image identique n'est pas reposée : la barre ne se redessine pas pour rien.
        guard empreinte != dernièreImage, let (image, b) = DessinDeBarre.planche(images, écart: écart) else { return }
        dernièreImage = empreinte
        bornes = b
        image.isTemplate = modèle
        élément.button?.imageScaling = .scaleNone
        élément.button?.image = image
        let avant = élément.button?.intrinsicContentSize.width ?? 0
        élément.length = (image.size.width + marge).rounded(.up)
        if !largeurTracée {
            largeurTracée = true
            vigie.trace("widgets", String(localized: "\(membres.map(\.titre).joined(separator: ", ")) : image \(Int(image.size.width)) pt, bouton \(Int(avant)) pt de lui-même, \(Int(élément.length)) pt fixés", comment: "Texte de Vigyl : trace, constat ou notification"))
        }
    }

    func retire() {
        panneau.ferme()
        NSStatusBar.system.removeStatusItem(élément)
    }

    @objc private func clic() {
        guard let bouton = élément.button, let barre = bouton.window else { return }
        if NSApplication.shared.currentEvent?.type == .rightMouseUp {
            panneau.ferme()
            MenuDeLaBarre.partagé.montre(sous: bouton)
            return
        }
        let p = bouton.convert(barre.convertPoint(fromScreen: NSEvent.mouseLocation), from: nil)
        let décalage = (bouton.bounds.width - (bornes.last?.fin ?? 0)) / 2
        guard let k = DessinDeBarre.plusProche(p.x - décalage, bornes), membres.indices.contains(k) else { return }
        let zone = NSRect(x: décalage + bornes[k].début, y: 0, width: bornes[k].fin - bornes[k].début, height: bouton.bounds.height)
        panneau.bascule(.widget(membres[k]), sous: barre.convertToScreen(bouton.convert(zone, to: nil)))
    }
}

// MARK: - L'œil avec les widgets

/// Pendant ce temps l'œil de SwiftUI est retiré de la barre (`isInserted`, voir VigylApp) ; il
/// revient dès que le groupe s'éteint. `actif` ne devient vrai qu'une fois l'image posée : il y a
/// toujours un œil dans la barre.
@MainActor @Observable final class GroupeDeLŒil {
    private(set) var actif = false
    /// Vrai un instant, quand ⌘ glisser a sorti l'œil seul de la barre. Un `MenuBarExtra` qui se retire
    /// (`isInserted`) se laisse aussi sortir à la souris, et sans œil on ne peut plus ouvrir Vigyl :
    /// il revient aussitôt.
    private(set) var œilSorti = false
    func ramèneLŒil(_ vigie: Vigie) {
        guard !actif, !œilSorti else { return }
        œilSorti = true
        vigie.trace("widgets", String(localized: "œil sorti de la barre à la souris : remis", comment: "Texte de Vigyl : trace, constat ou notification"))
        // 300 ms : le temps que macOS finisse son geste avant de reposer l'icône.
        Task { try? await Task.sleep(for: .milliseconds(300)); œilSorti = false }
    }
    @ObservationIgnored private var élément: NSStatusItem?
    @ObservationIgnored private var cible: CibleDuGroupe?
    @ObservationIgnored private var bornes: [DessinDeBarre.Borne] = []
    @ObservationIgnored private var membres: [WidgetDeBarre] = []
    @ObservationIgnored private var étiquettes: [NSImage] = []
    @ObservationIgnored private var œil: NSImage?
    private enum Signal { case calme, alerte, miseÀJour }
    @ObservationIgnored private var signal = Signal.calme
    @ObservationIgnored private var signalSombre = true
    @ObservationIgnored private var écart: CGFloat = 0
    @ObservationIgnored private var modèle = true
    @ObservationIgnored private var empreinte: Data?
    @ObservationIgnored private var panneau: PanneauDeWidget?
    @ObservationIgnored private var clignote: Task<Void, Never>?
    @ObservationIgnored private var tracés: Set<Int> = []
    @ObservationIgnored private weak var vigie: Vigie?
    static let nom = "vigyl.oeil.groupe"

    private func crée(widgets: Widgets, vigie: Vigie) {
        self.vigie = vigie
        // À LA PLACE DE L'ŒIL. macOS garde la position d'un élément sous son nom, et celui de SwiftUI
        // s'appelle « Item-0 » : la première fois, le groupe la reprend. `hypothèse` : que macOS 27
        // la lise encore ; sinon l'élément arrive à gauche des autres, et ⌘ glisser le range.
        let place = "NSStatusItem Preferred Position "
        if UserDefaults.standard.object(forKey: place + Self.nom) == nil, let p = UserDefaults.standard.object(forKey: place + "Item-0") {
            UserDefaults.standard.set(p, forKey: place + Self.nom)
        }
        let é = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        let c = CibleDuGroupe { [weak self] in self?.clic() }
        é.autosaveName = Self.nom
        é.button?.target = c
        é.button?.action = #selector(CibleDuGroupe.clic)
        é.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        é.button?.imagePosition = .imageOnly
        é.button?.imageScaling = .scaleNone
        é.button?.setAccessibilityLabel(String(localized: "Vigyl et ses widgets", comment: "Étiquette d'accessibilité de l'icône de la barre de menus"))
        élément = é
        cible = c
        panneau = PanneauDeWidget(widgets: widgets, vigie: vigie) { [weak self] in self?.élément?.button?.window }
    }

    /// Vrai si cette fenêtre de la barre est celle du groupe.
    func possède(_ f: NSWindow) -> Bool { élément?.button?.window === f }

    func dessine(_ membres: [WidgetDeBarre], écart: CGFloat, widgets: Widgets, vigie: Vigie) {
        if élément == nil { crée(widgets: widgets, vigie: vigie) }
        let alerte = vigie.nombreDAlertesGraves > 0 || GuideDeVigyl.partagé.œilClignote
        let nouveau: Signal = alerte ? .alerte : (MiseÀJour.partagé.disponible ? .miseÀJour : .calme)
        // Une couleur serait repeinte sur une image modèle : pendant une alerte ou une mise à jour, l'image garde les siennes.
        let modèle = nouveau == .calme && !membres.contains(where: widgets.estColoré)
        let sombre = élément?.button?.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let schéma: ColorScheme = modèle || !sombre ? .light : .dark
        let étiquettes = membres.compactMap { DessinDeBarre.image(ÉtiquetteDeWidget(widget: $0, widgets: widgets, vigie: vigie), schéma) }
        // 15 points, la taille de l'œil de l'alerte et des symboles de la barre.
        func œil(_ symbole: String, _ couleur: Color) -> NSImage? {
            DessinDeBarre.image(Image(systemName: symbole).font(.system(size: 15, weight: alerte ? .semibold : .regular)).foregroundStyle(couleur).frame(width: 22, height: 22), schéma)
        }
        guard étiquettes.count == membres.count, let ordinaire = œil("eye", .primary), let rouge = œil("eye.fill", Color(nsColor: .systemRed)) else { return }
        var e = Data("\(modèle) \(écart) \(nouveau) \(sombre) \(membres.map(\.rawValue))".utf8)
        for i in étiquettes { e.append(i.tiffRepresentation ?? Data()) }
        guard e != empreinte else { return }
        empreinte = e
        (self.membres, self.étiquettes, self.écart, self.modèle) = (membres, étiquettes, écart, modèle)
        // Le même signal continue son cycle : seules les étiquettes ont changé.
        let continue_ = nouveau == signal && sombre == signalSombre && nouveau != .calme && self.œil != nil
        if !continue_ { self.œil = nouveau == .alerte ? rouge : (nouveau == .miseÀJour ? LueurDeMiseÀJour.images(sombre: sombre).first ?? ordinaire : ordinaire) }
        pose()
        guard !continue_ else { return }
        (signal, signalSombre) = (nouveau, sombre)
        clignote?.cancel(); clignote = nil
        // Le clignotement de l'œil seul, à la même cadence (`IcôneDeLaBarre.demiPériode`), et seulement
        // pendant une alerte. Les étiquettes ne sont pas redessinées : seul l'œil change.
        switch nouveau {
        case .calme: break
        case .miseÀJour: clignote = Task { [weak self] in await LueurDeMiseÀJour.déroule(sombre: sombre) { self?.pose($0) } }
        case .alerte:
            clignote = Task { [weak self] in
                var allumé = true
                while !Task.isCancelled {
                    do { try await Task.sleep(for: IcôneDeLaBarre.demiPériode) } catch { return }
                    allumé.toggle()
                    self?.pose(allumé ? rouge : ordinaire)
                }
            }
        }
    }

    private func pose(_ image: NSImage? = nil) {
        if let image { œil = image }
        guard let élément, let œil, let (planche, b) = DessinDeBarre.planche([œil] + étiquettes, écart: écart) else { return }
        planche.isTemplate = modèle
        bornes = b
        élément.button?.image = planche
        // La largeur de l'image, sans la marge du bouton : comme les widgets groupés sans l'œil.
        élément.length = planche.size.width.rounded(.up)
        if !actif { actif = true }
    }

    func éteins() {
        guard élément != nil else { return }
        clignote?.cancel()
        clignote = nil
        (signal, œil) = (.calme, nil)
        panneau?.ferme()
        panneau = nil
        empreinte = nil
        actif = false
        if let élément { NSStatusBar.system.removeStatusItem(élément) }
        élément = nil
        cible = nil
    }

    private func clic() {
        guard let bouton = élément?.button, let barre = bouton.window else { return }
        if NSApplication.shared.currentEvent?.type == .rightMouseUp {
            panneau?.ferme()
            MenuDeLaBarre.partagé.montre(sous: bouton)
            return
        }
        clic(à: bouton.convert(barre.convertPoint(fromScreen: NSEvent.mouseLocation), from: nil).x)
    }

    /// `x` dans le bouton, en points. La première zone est l'œil, les suivantes les widgets.
    func clic(à x: CGFloat) {
        guard let bouton = élément?.button, let barre = bouton.window else { return }
        let décalage = (bouton.bounds.width - (bornes.last?.fin ?? 0)) / 2
        guard let k = DessinDeBarre.plusProche(x - décalage, bornes), k <= membres.count else { return }
        let zone = NSRect(x: décalage + bornes[k].début, y: 0, width: bornes[k].fin - bornes[k].début, height: bouton.bounds.height)
        if tracés.insert(k).inserted {
            vigie?.trace("widgets", String(localized: "premier clic sur une zone du groupe : \(k == 0 ? String(localized: "œil", comment: "Mot d'une trace : l'icône de Vigyl") : membres[k - 1].titre)", comment: "Texte de Vigyl : trace, constat ou notification"))
        }
        panneau?.bascule(k == 0 ? .œil : .widget(membres[k - 1]), sous: barre.convertToScreen(bouton.convert(zone, to: nil)))
    }
}

/// La cible du bouton du groupe : une classe d'Objective C, ce que `GroupeDeLŒil` ne peut pas être
/// en restant observée par SwiftUI.
@MainActor private final class CibleDuGroupe: NSObject {
    private let geste: () -> Void
    init(_ geste: @escaping () -> Void) { self.geste = geste }
    @objc func clic() { geste() }
}

private final class FenêtreDeVerre: NSPanel {
    /// 20 points : le rayon des panneaux du système sous la barre de menus, à l'œil (`hypothèse`).
    static let rayon: CGFloat = 20
    var échap: (() -> Void)?

    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        level = .popUpMenu
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        animationBehavior = .utilityWindow
    }
    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ sender: Any?) { échap?() }
}

// MARK: - Le menu du clic droit

@MainActor final class MenuDeLaBarre: NSObject {
    static let partagé = MenuDeLaBarre()
    private var écoute: Any?
    private weak var vigie: Vigie?
    private weak var widgets: Widgets?

    func écouteLŒil(vigie: Vigie, widgets: Widgets) {
        self.vigie = vigie
        self.widgets = widgets
        guard écoute == nil else { return }
        écoute = NSEvent.addLocalMonitorForEvents(matching: .rightMouseDown) { e in
            MenuDeLaBarre.partagé.clicDroitSurLŒil(e) ? nil : e
        }
    }

    private func clicDroitSurLŒil(_ e: NSEvent) -> Bool {
        guard let f = e.window, let widgets, widgets.porteLŒil(f), let vue = f.contentView else { return false }
        vigie?.trace("widgets", String(localized: "clic droit sur l'œil de la barre", comment: "Texte de Vigyl : trace, constat ou notification"))
        montre(sous: vue)
        return true
    }

    func montre(sous vue: NSView) {
        let menu = NSMenu()
        func ajoute(_ titre: String, _ symbole: String, _ geste: Selector) {
            let i = NSMenuItem(title: titre, action: geste, keyEquivalent: "")
            i.target = self
            i.image = NSImage(systemSymbolName: symbole, accessibilityDescription: nil)
            menu.addItem(i)
        }
        ajoute(String(localized: "Nettoyer…", comment: "Menu du clic droit de la barre de menus"), "bubbles.and.sparkles", #selector(nettoie))
        menu.addItem(.separator())
        ajoute(String(localized: "Ouvrir Vigyl", comment: "Menu du clic droit de la barre de menus"), "macwindow", #selector(ouvre))
        let icônes = IcônesDeLaBarre.partagé
        if icônes.active {
            ajoute(icônes.replié ? String(localized: "Montrer les icônes masquées", comment: "Menu du clic droit de la barre de menus") : String(localized: "Masquer les icônes", comment: "Menu du clic droit de la barre de menus"),
                   icônes.replié ? "eye" : "eye.slash", #selector(bascule))
        }
        ajoute(String(localized: "Régler la barre de menus", comment: "Menu du clic droit de la barre de menus"), "menubar.rectangle", #selector(règle))
        menu.addItem(.separator())
        ajoute(String(localized: "Signaler un problème…", comment: "Menu du clic droit de la barre de menus"), Rubrique.retours.symbole, #selector(signale))
        switch MiseÀJour.partagé.état {
        case .prête: ajoute(String(localized: "Mettre à jour Vigyl…", comment: "Menu du clic droit de la barre de menus"), "arrow.down.circle.fill", #selector(voisLaMiseÀJour))
        case .échec: ajoute(String(localized: "Réessayer la mise à jour", comment: "Menu du clic droit de la barre de menus"), "arrow.clockwise.circle", #selector(voisLaMiseÀJour))
        case .rien: ajoute(String(localized: "Chercher une mise à jour…", comment: "Menu du clic droit de la barre de menus"), "arrow.down.circle", #selector(chercheUneMiseÀJour))
        case .enCours:
            ajoute(String(localized: "Mise à jour en cours…", comment: "Menu du clic droit de la barre de menus"), "arrow.down.circle.dotted", #selector(voisLaMiseÀJour))
        }
        ajoute(String(localized: "Quitter Vigyl", comment: "Menu du clic droit de la barre de menus"), "power", #selector(quitte))
        // 4 points sous l'icône, comme les menus de la barre.
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: vue.isFlipped ? vue.bounds.maxY + 4 : vue.bounds.minY - 4), in: vue)
    }

    @objc private func nettoie() { NotificationCenter.default.post(name: .vigylOuvreLeNettoyage, object: nil) }
    @objc private func ouvre() { vigie?.rubriqueDemandée = Rubrique.ensemble.rawValue; NotificationCenter.default.post(name: .vigylOuvreLAccueil, object: nil) }
    @objc private func règle() {
        NotificationCenter.default.post(name: .vigylOuvreLAccueil, object: nil)
        vigie?.rubriqueDemandée = Rubrique.widgets.rawValue
    }
    @objc private func signale() { Signalements.partagé.àÉcrire = true; NotificationCenter.default.post(name: .vigylOuvreLesRetours, object: nil) }
    @objc private func bascule() { IcônesDeLaBarre.partagé.bascule() }
    @objc private func voisLaMiseÀJour() { FenêtreDeMiseÀJour.partagé.ouvre() }
    @objc private func chercheUneMiseÀJour() { MiseÀJour.partagé.chercheMaintenant(); FenêtreDeMiseÀJour.partagé.ouvre() }
    @objc private func quitte() { NSApplication.shared.terminate(nil) }
}

#if DEBUG
/// Les valeurs des widgets sur les captures (voir `Interface/Vitrine.swift`). La boucle n'est pas
/// lancée : rien ne se pose dans la vraie barre.
extension Widgets {
    /// Pour les captures : des réglages d'exemple, jamais gardés.
    func montreLesRéglages(_ r: [String: String]) { réglages = r }
    func montreLeMacFictif(placés p: [WidgetDeBarre], courbe: (Int, Double, Double) -> [Double]) {
        placés = p
        couleurs = [:]
        réglages = [:]
        processeur = 23; cœurs = [41, 36, 28, 22, 19, 12, 34, 18, 9, 7]
        gpu = 17
        mémoireUtilisée = 30 * 1_073_741_824; pression = 1
        disqueLibre = 412_000_000_000; disqueTotal = 994_000_000_000
        lecture = 3_100_000; écriture = 1_250_000; envoi = 86_000; réception = 2_450_000
        adresses = ["192.0.2.24"]
        appsRéseau = [("Safari", 24_000, 1_620_000), ("Music", 6_200, 540_000), ("Mail", 41_000, 212_000), ("Photos", 12_800, 61_000), ("Calendar", 2_000, 17_000)]
        appsGPU = [(1, "Safari", 7.4), (2, "Final Cut Pro", 5.1), (3, "Photos", 2.2), (4, "Music", 1.1), (5, "Finder", 0.4)]
        gpuParAppMesuré = true
        capteurs = RelevéDesCapteurs(processeur: 54, gpu: 49, stockage: 36, batterie: 31, ventilateurs: [.init(tours: 1_510, maximum: 5_300), .init(tours: 1_640, maximum: 5_700)], watts: 18)
        capteursLus = true; microLu = true
        Accessoires.partagé.montreLeMacFictif(MacFictif.accessoires, présents: Set(MacFictif.accessoires.prefix(7).map(\.id)), choisi: "case")
        courbeMémoire = courbe(9, 44, 52); courbeSonde = courbe(7, 48, 60)
        courbeTempérature = courbe(7, 48, 60); courbeWatts = courbe(8, 11, 32)
        courbeProcesseur = courbe(1, 14, 46); courbeGPU = courbe(2, 8, 38)
        courbeEnvoi = courbe(3, 20_000, 160_000); courbeRéception = courbe(4, 200_000, 3_200_000)
        courbeLecture = courbe(5, 300_000, 5_000_000); courbeÉcriture = courbe(6, 200_000, 2_400_000)
    }
}
#endif
