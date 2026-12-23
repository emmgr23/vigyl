//  ContentView.swift
//  Vigyl
//
//  La fenêtre principale. L'historique, la posture et l'intégrité vivent ici, séparés
//  du panneau de la barre de menus. Les faits mesurés se lisent sur fond opaque ;
//  le verre est sur la barre latérale, la barre d'outils et les boutons, que le système pose lui même.

import AppKit
import SwiftUI

enum Rubrique: String, CaseIterable, Identifiable {
    /// L'ORDRE DE CETTE LISTE EST L'ORDRE DE LA BARRE, et c'est celui de l'URGENCE (D92).
    ///
    /// Il avait raison sur tout, et le défaut était plus profond qu'un nom mal choisi : l'accueil
    /// disait déjà « Ce qui démarre tout seul » pendant que la barre disait « Shield », et « Ce qui
    /// parle à internet » pendant que la barre disait « Narc ». **Deux noms pour une même chose,
    /// dans la même fenêtre.** Les noms ci dessous viennent des sous-titres qui existaient déjà et
    /// qui étaient justes : ils ne sont pas inventés, ils sont ramenés en surface.
    case ensemble, posture, narc, shield, arrivées, surface, applications, processus, performance, ménage, analyse,
         historique, intégrité, bancs, connexions, bases, log, réglages, avancé, crypto, widgets

    static let barre: [Rubrique] = [.ensemble, .bases, .crypto, .narc, .performance, .ménage, .widgets, .historique, .avancé, .réglages]

    /// Les rubriques rangées dans Avancé, par groupe, dans l'ordre de la page.
    static let avancéesSécurité: [Rubrique] = [.posture, .shield, .surface, .arrivées, .applications, .analyse]
    static let avancéesOutils: [Rubrique] = [.processus, .connexions, .intégrité, .bancs, .log]
    static var avancées: [Rubrique] { avancéesSécurité + avancéesOutils }

    /// À quoi sert la rubrique, en une phrase, pour la tuile de la page Avancé.
    var àQuoiÇaSert: String {
        switch self {
        case .posture: String(localized: "Les protections intégrées à macOS : chiffrement, Gatekeeper, pare feu, mises à jour.", comment: "Tuile de la page Avancé")
        case .shield: String(localized: "Ce qui se relance tout seul à chaque démarrage du Mac.", comment: "Tuile de la page Avancé")
        case .surface: String(localized: "Les fichiers que ton Mac ou tes outils exécutent sans te demander.", comment: "Tuile de la page Avancé")
        case .arrivées: String(localized: "Tout ce qui est entré sur ton Mac par le réseau, avec l'app qui l'a apporté.", comment: "Tuile de la page Avancé")
        case .applications: String(localized: "Les applications installées, leur signature et leur identité.", comment: "Tuile de la page Avancé")
        case .analyse: String(localized: "Les règles d'Apple contre les logiciels malveillants, et ce qu'elles ont reconnu.", comment: "Tuile de la page Avancé")
        case .processus: String(localized: "Chaque programme qui tourne, sa lignée et ce qu'il consomme.", comment: "Tuile de la page Avancé")
        case .ménage: String(localized: "Ce qui prend de la place sur le disque.", comment: "Tuile de la page Avancé")
        case .widgets: String(localized: "Ce que Vigyl met dans ta barre de menus.", comment: "Tuile de la page Avancé")
        case .connexions: String(localized: "Les modèles d'IA branchés à l'assistant.", comment: "Tuile de la page Avancé")
        case .intégrité: String(localized: "La preuve que le journal de Vigyl n'a pas été modifié.", comment: "Tuile de la page Avancé")
        case .bancs: String(localized: "Les mesures qui vérifient que chaque capteur dit vrai.", comment: "Tuile de la page Avancé")
        case .log: String(localized: "Tout ce que Vigyl fait, ligne par ligne, pour rapporter un défaut.", comment: "Tuile de la page Avancé")
        default: ""
        }
    }

    /// LES TROIS FAMILLES, ET ELLES NE SERVENT QU'À DEUX TRAITS. Voir `BarreDesRubriques` : quinze
    /// icônes identiques à la file forment un mur où l'oeil ne se repère plus. Un trait fin entre
    /// la vue d'ensemble et les capteurs, un autre entre les capteurs et les outils, et la barre
    /// se lit d'un coup. Aucun autre endroit de l'app ne lit cette propriété.
    enum Famille { case ensemble, capteur, outil }

    var famille: Famille {
        switch self {
        case .ensemble: .ensemble
        // Depuis D103, la famille ne sert plus qu'aux traits de la barre courte : les quatre
        // questions au milieu, Avancé et Réglages à droite.
        case .bases, .crypto, .narc, .performance, .ménage, .widgets, .historique: .capteur
        case .posture, .processus, .surface, .shield, .arrivées, .analyse, .applications,
             .intégrité, .connexions, .réglages, .log, .bancs, .avancé: .outil
        }
    }
    var id: String { rawValue }

    var titre: String {
        switch self {
        case .ensemble: String(localized: "Accueil", comment: "Nom d'une rubrique, dans la barre du haut et le titre de la fenetre")
        // « Posture » est un mot de métier. Le sous-titre disait déjà « L'état de tes défenses ».
        case .posture: String(localized: "Défenses", comment: "Nom d'une rubrique, dans la barre du haut et le titre de la fenetre")
        // « Narc » ne disait rien à personne. Le sous-titre disait « Ce qui sort de ton Mac ».
        case .narc: String(localized: "Réseau", comment: "Nom d'une rubrique, dans la barre du haut et le titre de la fenetre")
        // « Shield » était un nom de code. Le sous-titre disait « Ce qui se relance sans toi ».
        case .shield: String(localized: "Démarrage", comment: "Nom d'une rubrique, dans la barre du haut et le titre de la fenetre")
        // « Arrivées » était ambigu avec le réseau entrant : ce sont des FICHIERS.
        case .arrivées: String(localized: "Fichiers entrés", comment: "Nom d'une rubrique, dans la barre du haut et le titre de la fenetre")
        // « Surface d'exécution » était le terme exact et illisible. Le sous-titre disait
        // « Ce qu'un outil exécute sans te demander ».
        case .surface: String(localized: "Exécution auto", comment: "Nom d'une rubrique, dans la barre du haut et le titre de la fenetre")
        case .applications: String(localized: "Applications", comment: "Nom d'une rubrique, dans la barre du haut et le titre de la fenetre")
        case .processus: String(localized: "Programmes", comment: "Nom d'une rubrique, dans la barre du haut et le titre de la fenetre")
        case .performance: String(localized: "Performance", comment: "Nom d'une rubrique, dans la barre du haut et le titre de la fenetre")
        // Ajoutée le 30 septembre 2026 : ce qui prend de la place sur le disque.
        case .ménage: String(localized: "Ménage", comment: "Nom d'une rubrique, dans la barre du haut et le titre de la fenetre")
        case .widgets: String(localized: "Widgets", comment: "Nom d'une rubrique, dans la barre du haut et le titre de la fenetre")
        // « Analyse » ne disait pas ce qui est analysé, ni par quoi.
        case .analyse: String(localized: "Règles d'Apple", comment: "Nom d'une rubrique, dans la barre du haut et le titre de la fenetre")
        case .historique: String(localized: "Journal de bord", comment: "Nom d'une rubrique, dans la barre du haut et le titre de la fenetre")
        case .intégrité: String(localized: "Chaîne", comment: "Nom d'une rubrique, dans la barre du haut et le titre de la fenetre")
        case .bancs: String(localized: "Mesures", comment: "Nom d'une rubrique, dans la barre du haut et le titre de la fenetre")
        case .connexions: String(localized: "Modèles IA", comment: "Nom d'une rubrique, dans la barre du haut et le titre de la fenetre")
        case .bases: String(localized: "Fichiers", comment: "Nom d'une rubrique, dans la barre du haut et le titre de la fenetre")
        case .avancé: String(localized: "Avancé", comment: "Nom d'une rubrique, dans la barre du haut et le titre de la fenetre")
        case .crypto: String(localized: "Crypto", comment: "Nom d'une rubrique, dans la barre du haut et le titre de la fenetre")
        case .log: String(localized: "Traces", comment: "Nom d'une rubrique, dans la barre du haut et le titre de la fenetre")
        case .réglages: String(localized: "Réglages", comment: "Nom d'une rubrique, dans la barre du haut et le titre de la fenetre")
        }
    }

    var symbole: String {
        switch self {
        case .ensemble: "square.grid.2x2"
        // Un bouclier COCHÉ : cette rubrique dit si les défenses sont en place, pas qu'elles
        // protègent. L'ancien `shield.lefthalf.filled` était le même dessin que la persistance.
        case .posture: "checkmark.shield"
        case .narc: "globe"
        // Une prise de courant : ce qui se rallume tout seul. L'ancienne flèche circulaire se
        // lisait « recharger », ce qui est le geste d'un bouton et non le sujet d'une rubrique.
        case .shield: "power"
        case .arrivées: "arrow.down.circle"
        case .surface: "terminal"
        case .applications: "square.stack"
        case .processus: "list.bullet.indent"
        // Un compteur : la vitesse du Mac, pas ses programmes.
        case .performance: "gauge.with.dots.needle.67percent"
        // Un disque : la place, pas le balai d'une suppression que Vigyl ne fait jamais.
        case .ménage: "internaldrive"
        case .widgets: "menubar.rectangle"
        case .analyse: "doc.viewfinder"
        case .historique: "clock.arrow.circlepath"
        case .intégrité: "link"
        case .bancs: "ruler"
        // Des étincelles : c'est le signe de l'IA partout ailleurs dans l'app, y compris sur le
        // bouton du panneau. L'ancien graphe de points ne disait ni IA ni connexion.
        case .connexions: "sparkles"
        case .bases: "doc.text.magnifyingglass"
        // Les outils : tout ce qui sert à creuser, rangé derrière une seule icône (D103).
        case .avancé: "wrench.and.screwdriver"
        // Une pièce marquée : le sujet est l'argent, pas un cadenas qui promettrait une protection.
        case .crypto: "bitcoinsign.circle"
        case .log: "text.alignleft"
        case .réglages: "gearshape"
        }
    }

    /// La clé du dictionnaire d'interface qui explique cette rubrique, quand il y en a une.
    var cléExplication: String? {
        switch self {
        case .posture: "capteur.3"
        case .surface: "capteur.2"
        case .shield: "capteur.4"
        case .narc: "capteur.5"
        case .arrivées: "capteur.6"
        case .intégrité: "chaîne"
        case .historique: "niveau"
        // AJOUTÉES PAR L'AUDIT DU 19 SEPTEMBRE AU SOIR. Quatre rubriques n'avaient AUCUNE
        // explication : un clic droit sur leur icône n'ouvrait pas de menu du tout. « Une rubrique
        // sans entrée n'a pas de menu plutôt qu'un menu qui répond inconnu » est un bon principe,
        // mais il servait ici à masquer quatre trous.
        case .ensemble: "ensemble"
        case .processus: "capteur.processus"
        case .performance: "rubrique.performance"
        case .ménage: "rubrique.ménage"
        case .analyse: "capteur.7"
        case .applications: "capteur.8"
        // Les quatre dernières, 25 septembre 2026 : sans elles, le filet de la rubrique (voir
        // `explicableEnFond`) laissait encore quatre rubriques sans aucun « Expliquer ».
        case .bancs: "rubrique.bancs"
        case .connexions: "rubrique.connexions"
        case .log: "rubrique.log"
        case .réglages: "rubrique.réglages"
        // Pas encore d'entrée au dictionnaire d'interface : pas de menu plutôt qu'un menu « inconnu ».
        case .bases, .avancé, .crypto, .widgets: nil
        }
    }
}

struct FenêtrePrincipale: View {
    static let identifiant = "principale"

    private static let rubriques: [Rubrique] = Rubrique.allCases

    @Environment(Vigie.self) private var vigie
    @Environment(Assistant.self) private var assistant
    @State private var rubrique: Rubrique? = .ensemble
    @State private var fenêtreVisible = true
    /// Lue une fois à la création de la fenêtre, jamais observée : voir `Assistant.largeurMémorisée`.
    @State private var largeurDuPanneau = Assistant.largeurMémorisée()

    /// La rubrique sous la souris dans la pilule. Elle ne nomme que ce qu'on s'apprête à ouvrir ;
    /// elle n'ouvre rien.
    @State private var survolée: Rubrique?

    var body: some View {
        // PLUS DE COLONNE DE GAUCHE, ET C'EST TOUTE LA DEMANDE DU 18 SEPTEMBRE 2026. La navigation
        // est passée en haut, voir `BarreDesRubriques`. Le contenu occupe donc toute la largeur de
        // la fenêtre, 200 points de plus sur une fenêtre de 980.
        // PLUS DE BARRE D'OUTILS DU TOUT, ET C'EST LA CORRECTION DU 18 SEPTEMBRE, 14 h 30.
        //
        // POURQUOI LE TITRE NE S'AFFICHAIT PAS, ET CE N'ÉTAIT PAS UN OUBLI. macOS fixe la hauteur
        // d'une barre d'outils : une pile à deux rangées posée dans un `ToolbarItem` y est
        // écrasée, et le texte du haut coupé. Tant que la barre vit dans la barre d'outils, le
        // problème revient à chaque essai. Elle en sort donc : la fenêtre n'a plus de barre
        // d'outils, plus de titre, et son en tête est une vue ORDINAIRE, en haut du contenu, qui
        // prend la hauteur qu'elle demande.
        //
        // LA ZONE PLUS CLAIRE ÉTAIT LE MATÉRIAU DE LA BARRE D'OUTILS, posé par macOS derrière ses
        // éléments. Sans barre d'outils il n'y a plus de matériau, donc plus de bande : le fond du
        // contenu remonte jusqu'en haut de la fenêtre, derrière les trois boutons.
        VStack(spacing: 0) {
            // PLUS DE TRAIT SOUS L'EN TÊTE. « Est ce que tu peux enlever cette barre horizontale,
            // on en a pas besoin », 18 septembre 2026. Il a raison : l'en tête est déjà séparé du
            // contenu par 10 points de vide et par le changement de rythme, une capsule au dessus
            // d'une grille. Un trait ne séparait rien qui ne l'était pas déjà.
            enTête
            // Une rubrique d'Avancé ouverte : un retour en un clic, sinon on s'y perd.
            if Rubrique.avancées.contains(rubrique ?? .ensemble) {
                HStack {
                    Button { rubrique = .avancé } label: {
                        Label("Avancé", systemImage: "chevron.left").font(.callout.weight(.medium))
                    }
                    .buttonStyle(.borderless)
                    Spacer()
                }
                .padding(.horizontal, 24)
                .padding(.top, 10)
                .padding(.bottom, 4)
            }
            Group {
              if fenêtreVisible {
                let _ = SurveillantPrincipal.partagé.marque(String(localized: "dessin de la rubrique \((rubrique ?? .ensemble).titre)", comment: "Étiquette d'une pause de l'acteur principal"))
                switch rubrique ?? .ensemble {
                case .ensemble: VueEnsemble(ouvreRubrique: { rubrique = $0 })
                case .posture: VuePosture()
                case .processus: VueProcessus()
                case .performance: VuePerformance()
                case .ménage: VueMénage()
                case .widgets: VueWidgets()
                case .surface: VueSurface()
                case .shield: VueShield()
                case .narc: VueNarc()
                case .arrivées: VueArrivées()
                case .analyse: VueAnalyse()
                case .applications: VueApplications()
                case .historique: VueJournalDeBord()
                case .intégrité: VueIntégrité()
                case .connexions: VueConnexions()
                case .bases: VueBasesAntivirus()
                case .crypto: VueCrypto()
                case .avancé: VueAvancé(ouvreRubrique: { rubrique = $0 })
                case .réglages: VueRéglages()
                case .log: VueLog()
                    case .bancs:
                    VueBancs()
            }
              } else {
                Color.clear
              }
        }
        .modifier(FiletExplicable(clé: (rubrique ?? .ensemble).cléExplication))
        }
        // LA MARGE DE SÉCURITÉ DU HAUT EST IGNORÉE, ET C'EST CE QUI REMONTE TOUT.
        //
        // MESURÉ SUR SA CAPTURE DU 18 SEPTEMBRE, en points depuis le haut de la fenêtre : les
        // feux de macOS sont centrés à 15, le nom de la rubrique à 45. Trente points d'écart,
        // alors que la marge posée par le code n'est que de 3. La différence est la MARGE DE
        // SÉCURITÉ : même avec `.hiddenTitleBar`, SwiftUI réserve en haut la hauteur de la barre
        // de titre, environ 28 points, et la rend au contenu sous forme de marge. Augmenter ou
        // diminuer la marge du code ne pouvait donc jamais amener le nom à la hauteur des feux.
        //
        // Ignorée ici, le contenu part du haut RÉEL de la fenêtre et les marges de l'en tête
        // deviennent des positions absolues, ce qu'elles prétendaient déjà être.
        .ignoresSafeArea(.container, edges: .top)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // LE FOND DE NEMEKA, #141518 en sombre (voir Thème). Derrière tout, jusque sous la barre.
        .background(Thème.fenêtre.ignoresSafeArea())
        .frame(minWidth: 820, minHeight: 540)
        // La rubrique affichée accompagne la mesure du coût de Vigyl (voir `Vigie.mesureSonPropreCoût`).
        .onChange(of: rubrique, initial: true) { _, r in vigie.rubriqueAffichée = (r ?? .ensemble).titre }
        // Fenêtre fermée : plus aucune rubrique n'est affichée, et la ligne de coût doit le dire
        // au lieu d'imputer la minute à la dernière page vue.
        .onDisappear { vigie.rubriqueAffichée = ""; fenêtreVisible = false }
        // Un clic sur une notification ramène à l'accueil, là où la carte dit quoi faire.
        .onReceive(NotificationCenter.default.publisher(for: .vigylOuvreLAccueil)) { n in
            if n.userInfo?["vérification"] == nil { rubrique = .ensemble }
        }
        // Le détail d'une vérification demandé par une notification : la rubrique Bases antivirus
        // l'ouvre et l'efface quand elle l'a montré.
        .onChange(of: vigie.vérificationÀMontrer, initial: true) { _, id in
            if id != nil { rubrique = .bases }
        }
        // La rubrique demandée par le panneau de la barre de menus (voir `Vigie.rubriqueDemandée`).
        .onChange(of: vigie.rubriqueDemandée, initial: true) { _, r in
            guard let r else { return }
            if let demandée = Rubrique(rawValue: r) { rubrique = demandée }
            vigie.rubriqueDemandée = nil
        }
        .onAppear {
            fenêtreVisible = true
            // À la réouverture, `onChange(initial:)` ne rejoue pas : la rubrique affichée doit être
            // reposée ici, sinon la ligne de coût continue de dire « fenêtre fermée ».
            vigie.rubriqueAffichée = (rubrique ?? .ensemble).titre
            SurveillantPrincipal.partagé.marque(String(localized: "ouverture de la fenêtre", comment: "Étiquette d'une pause de l'acteur principal"))
        }
        .inspector(isPresented: Binding(get: { assistant.ouvert }, set: { assistant.ouvert = $0 })) {
            VueAssistant()
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { l in
                    if assistant.ouvert { Assistant.mémorise(largeur: l) }
                }
                .inspectorColumnWidth(min: Assistant.largeurMinimale, ideal: largeurDuPanneau, max: Assistant.largeurMaximale)
        }
    }

    /// L'EN TÊTE DE LA FENÊTRE : le nom au centre, la barre d'icônes dessous, l'assistant à droite.
    ///
    /// LE BOUTON DE L'ASSISTANT EST ALIGNÉ SUR LA BARRE D'ICÔNES, pas sur l'en tête entier :
    /// `ZStack(alignment: .bottom)` colle son bas au bas de la pilule, et sa hauteur imposée,
    /// égale à celle de la pilule, aligne du même coup leurs CENTRES. Sans cette hauteur, les bas
    /// coïncideraient et les centres non, ce qui se voit sur un rond à côté d'une capsule.
    private var enTête: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                // 78 points : la place des trois boutons de macOS et de leur marge.
                ÉtatDeLaFenêtre().padding(.leading, 78)
                Spacer(minLength: 12)
            }
            .frame(height: 30)
            // LA PILULE AU CENTRE, L'ASSISTANT À SA DROITE, comme avant la refonte : le bouton du log
            // est revenu dans la pilule (voir `BarreDesRubriques`), l'assistant sur la même ligne
            // qu'elle, à la même hauteur. `ZStack` garde la pilule centrée sur la fenêtre entière.
            ZStack {
                BarreDesRubriques(
                    rubrique: Binding(get: { rubrique ?? .ensemble }, set: { rubrique = $0 }),
                    survolée: $survolée)
                // La place du bouton de l'assistant de chaque côté (38 points et 10 d'air) : la
                // pilule passe aux icônes seules AVANT de glisser sous lui.
                .padding(.horizontal, BarreDesRubriques.hauteur + 10)
                HStack {
                    Spacer()
                    boutonAssistant
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 4)
            .padding(.bottom, 12)
        }
    }

    private var boutonAssistant: some View {
        Button {
            assistant.ouvert.toggle()
        } label: {
            Image(systemName: "sparkles")
                .font(.system(size: 15))
                .foregroundStyle(assistant.ouvert ? Thème.bleu : Thème.texteSecondaire)
                // La hauteur de la pilule : leurs centres tombent sur la même ligne.
                .frame(width: BarreDesRubriques.hauteur, height: BarreDesRubriques.hauteur)
                .background(Circle().fill(assistant.ouvert ? Thème.bleu.opacity(0.15) : Color.primary.opacity(0.03)))
                .overlay(Circle().strokeBorder(Thème.liseré, lineWidth: 1))
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .keyboardShortcut("i", modifiers: [.command, .option])
        .help("Ouvrir ou fermer l'assistant. Clic droit sur une ligne pour l'ouvrir sur un sujet.")
    }

}

/// Applique `.explicable` seulement quand une clé de dictionnaire existe : une rubrique sans entrée
/// n'a pas de menu contextuel plutôt qu'un menu qui répond « inconnu ».
/// Le filet de la rubrique ouverte. Même règle que `ExplicableSiConnue` : sans clé, pas de menu.
struct FiletExplicable: ViewModifier {
    let clé: String?
    func body(content: Content) -> some View {
        if let clé { content.explicableEnFond(.élémentInterface(clé: clé)) } else { content }
    }
}

struct ExplicableSiConnue: ViewModifier {
    let clé: String?
    func body(content: Content) -> some View {
        if let clé { content.explicable(.élémentInterface(clé: clé)) } else { content }
    }
}

// MARK: Vue d'ensemble

struct VueEnsemble: View {
    @Environment(Vigie.self) private var vigie
    @Environment(Assistant.self) private var assistant
    /// Le geste : ouvrir la rubrique d'un capteur depuis sa carte. Nil dans un aperçu ou un banc,
    /// où les cartes ne sont alors pas cliquables.
    var ouvreRubrique: ((Rubrique) -> Void)? = nil

    /// Le compte de programmes vivants, relu à part. `Processus.tous(avecArguments: false)` coûte
    /// 1 ms mesuré sur 1 646 processus le 7 septembre 2026 ; toutes les 2 secondes, c'est 0,05 %
    /// d'un cœur. Il n'est PAS lu dans le corps de la vue, qui bat à la seconde : une lecture
    /// système dans un corps de vue se rejoue à chaque redessin, pas à chaque battement.
    @State private var programmesVivants: Int?
    /// La mémoire de « Ton Mac en ce moment », la même lecture que l'onglet Mémoire, plus lente.
    @State private var mémoire = LectureMémoire()
    /// La section qu'un clic vient d'appeler, le temps de son cadre vert. Nil le reste du temps.
    @State private var sectionAppelée: String?

    @State private var largeur: CGFloat = 0

    /// Mesuré sur sa capture : les entrées d'attention occupaient 1769 points de large pour porter
    /// un texte qui s'arrêtait à 820. Toute la moitié droite était vide, et les sections suivantes
    /// attendaient leur tour en dessous alors qu'elles tenaient à côté.
    ///
    /// Le seuil : la colonne de gauche a besoin d'environ 480 points pour que la phrase la plus
    /// longue, « Porte le même identifiant que IINA, sans être signé par la même équipe... »,
    /// tienne sur deux lignes ; la colonne de droite d'environ 460 pour deux carreaux de 220.
    /// 480 + 460 + 16 d'écart + 48 de marges = 1004, arrondi à 1000. En dessous, tout repasse en
    /// une seule colonne : deux colonnes de 400 points rendraient l'attention illisible, et une
    /// mise en page qui se dégrade quand la fenêtre rétrécit est la même erreur que la frise.
    private static let largeurMinimalePourDeuxColonnes: CGFloat = 1000

    /// La largeur UTILE : celle de la vue moins les 24 points de marge de chaque côté.
    private var largeurUtile: CGFloat { max(largeur - 48, 0) }

    /// Les entrées d'attention : deux colonnes au delà de 1 000 points de fenêtre, le seuil mesuré
    /// ci dessus pour qu'une entrée garde sa phrase la plus longue sur deux lignes.
    private var colonnesAttention: Int { largeur >= Self.largeurMinimalePourDeuxColonnes ? 2 : 1 }

    /// LES NEUF CAPTEURS, écrits une seule fois. Ils servent à la grille du bas ET au compte de la
    /// phrase d'accueil, qui jusqu'au 20 septembre 2026 comptait autre chose : les carreaux. D'où
    /// « Vigyl regarde 7 choses sur ton Mac » au dessus d'une grille qui en montrait 8.
    static let capteursDeLAccueil: [CapteurID] = [
        .intention, .surfaceExécution, .posture, .persistance, .réseau, .arrivées, .analyse, .applications,
        // Le neuvième, en dernier : seul sur sa rangée, il en prend toute la largeur.
        .intrusion,
    ]

    static let cadenceAccueil: TimeInterval = 5

    var body: some View {
        TimelineView(.periodic(from: .now, by: Self.cadenceAccueil)) { _ in
            let maintenant = vigie.horloge.maintenant()
            ScrollViewReader { lecteur in
            ScrollView {
                // 18 points entre sections au lieu de 24 : à 24, les six sections de cette vue
                // coûtaient 120 points d'air, soit une section entière de hauteur perdue.
                // CHAQUE SECTION PREND TOUTE LA LARGEUR, ET C'EST CE QUI SUPPRIME LES TROUS.
                //
                // Le besoin qui avait fait naître les deux colonnes (20 septembre : une entrée
                // d'attention de 1 769 points pour un texte de 820) est tenu AUTREMENT : ce sont
                // les entrées qui passent sur deux colonnes, dans une grille dont les deux cases
                // d'une rangée ont la même hauteur.
                VStack(alignment: .leading, spacing: 18) {
                    enTêteDAccueil(maintenant: maintenant)
                    VStack(alignment: .leading, spacing: 8) {
                        ÉtiquetteDeSection(titre: String(localized: "À traiter", comment: "Section de l'accueil"),
                                           précision: pointsDAttention.isEmpty
                                               ? String(localized: "rien de nouveau n'attend ton avis", comment: "Section de l'accueil")
                                               : String(localized: "ce qui attend ta décision", comment: "Section de l'accueil"))
                        ceQuiMériteUnRegard
                    }
                    .id("attention")
                    .appelée(sectionAppelée == "attention")
                    TonMacEnCeMoment(mémoire: mémoire, colonnes: colonnesAttention,
                                     ouvrePerformance: { ouvreRubrique?(.performance) },
                                     ouvreMémoire: { vigie.ouvrirLOngletMémoire = true; ouvreRubrique?(.performance) })
                    bandeDuJour(lecteur: lecteur)
                    // LES NEUF CAPTEURS EN UNE CARTE DE TROIS COLONNES (19 octobre 2026). Trois rangées de
                    // cartes de 170 points, dont une portait un seul capteur, deviennent trois rangées
                    // de lignes de 50 points.
                    GrilleDesCapteurs(entrées: Self.capteursDeLAccueil.map { c in
                                          .init(capteur: c, état: vigie.états[c] ?? .aveugle(raison: .pasConstruit),
                                                détails: détails(de: c, maintenant: maintenant), ouvre: { ouvre(c) })
                                      },
                                      // 3 colonnes de 300 points au moins ; sinon une : 9 ne se coupe pas en 2.
                                      colonnes: largeurUtile >= 900 ? 3 : 1,
                                      maintenant: maintenant)
                    .id("capteurs")
                    .appelée(sectionAppelée == "capteurs")
                    ceQueVigylNeVoitPas
                    gelDeLaScène
                }
                .padding(24)
            }
            // La mesure est prise sur le ScrollView, pas sur son contenu : la largeur d'une pile
            // dépend de ce qu'elle contient, et la lire pour décider ce qu'elle contient ferait
            // osciller la mise en page à chaque redessin.
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { largeur = $0 }
            }
        }
        // La lecture des processus vit ici, hors du corps de la vue, et s'arrête avec elle.
        .task {
            #if DEBUG
            if MacFictif.actif { programmesVivants = 612; return }
            #endif
            while !Task.isCancelled {
                let n = await Task.detached(priority: .utility) { Processus.tous(avecArguments: false).count }.value
                guard !Task.isCancelled else { return }
                programmesVivants = n
                try? await Task.sleep(for: .seconds(2))
            }
        }
        .task { await mémoire.boucle(cadence: TonMacEnCeMoment.cadenceMémoire) }
    }

    // MARK: L'accueil (D80)

    private var boutonDuGel: some View {
        Button {
            Task { await vigie.déclencheIncident() }
        } label: {
            Label(vigie.incidentEnCours ? String(localized: "Gel en cours…", comment: "Texte de Vigyl") : String(localized: "Geler la scène", comment: "Texte de Vigyl"),
                  systemImage: "snowflake")
        }
        .buttonStyle(.neutre)
        .disabled(vigie.incidentEnCours)
        .help("Tu penses que quelque chose est entré ? Ne ferme rien et ne redémarre pas. Vigyl fige la scène : instantané du disque, processus, journal scellé. Le dossier ne contient aucun secret.")
    }

    private func boutonDiagnostic(graves: [String], àDécider: Int, alerte: Bool) -> some View {
        Button {
            Task {
                await vigie.diagnostique(alertes: graves, àDécider: àDécider)
                // Redemandé : la fiche existante est refaite sur place, pas empilée une deuxième fois.
                if let c = assistant.fil.last, c.sujet == .diagnostic {
                    assistant.rafraîchis(c.id, vigie: vigie)
                } else {
                    assistant.explique(.diagnostic, vigie: vigie)
                }
            }
        } label: {
            HStack(spacing: 8) {
                if vigie.diagnosticEnCours {
                    ProgressView().controlSize(.small)
                } else {
                    Image(systemName: "stethoscope")
                }
                Text("Que se passe-t-il ?")
            }
        }
        .buttonStyle(BoutonPlein(couleur: alerte ? Thème.rouge : Thème.bleu))
        .fixedSize()
        .disabled(vigie.diagnosticEnCours)
        .help(Text("Vigyl rassemble tout ce qu'il mesure, te dit ce qui ne va pas et ce que tu peux faire, bouton par bouton."))
    }

    private func enTêteDAccueil(maintenant: Date) -> some View {
        // Le compte porte sur les CAPTEURS, ceux que la grille du bas montre.
        let actives = Self.capteursDeLAccueil.count - vigie.capteursAveugles
        let dernier = dernierPassageDUnCapteur
        let attention = pointsDAttention
        let gravesTitres = attention.filter { $0.grave && !$0.décidéParEmm }.map(\.titre)
        let àDécidé = attention.filter { !$0.décidéParEmm && !$0.grave }.count
        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .bottom, spacing: 16) {
                Text(Rubrique.ensemble.titre)
                    .font(.system(size: 30, weight: .semibold))
                Spacer(minLength: 12)
                boutonDuGel
                boutonDiagnostic(graves: gravesTitres, àDécider: àDécidé,
                                 alerte: !gravesTitres.isEmpty)
            }
            Text("Vigyl regarde \(actives) choses sur ton Mac.")
                .font(.system(size: 15)).foregroundStyle(Thème.texteSecondaire)
            HStack(spacing: 8) {
                Circle()
                    .fill(dernier.map { maintenant.timeIntervalSince($0) < 10 } == true
                          ? Color.green : Color.secondary.opacity(0.45))
                    .frame(width: 8, height: 8)
                Text(dernier.map { d in
                    maintenant.timeIntervalSince(d) < 2
                    ? String(localized: "Dernier passage à l'instant.", comment: "Texte de Vigyl")
                    : String(localized: "Dernier passage \(Relatif.texte(d, depuis: maintenant)).", comment: "Texte de Vigyl")
                } ?? String(localized: "Aucun capteur n'a encore tourné.", comment: "Texte de Vigyl"))
                    .font(.callout).foregroundStyle(.secondary)
                // Les programmes vivants, relus toutes les 2 secondes. Ce n'est pas un capteur,
                // c'est le contexte dans lequel les capteurs travaillent, et c'est ici sa place.
                if let n = programmesVivants {
                    Text("·").font(.callout).foregroundStyle(.tertiary)
                    Text("\(n) programmes vivants, lus sans aucun privilège")
                        .font(.callout).foregroundStyle(.secondary)
                }
            }
        }
        .explicable(.élémentInterface(clé: "accueil.phrase"))
    }

    /// La date du dernier passage d'un capteur, quel qu'il soit. Elle remplace
    /// `chosesRegardées`, qui construisait six descripteurs complets pour n'en lire qu'une date
    /// depuis que la grille des carreaux a disparu (D93).
    private var dernierPassageDUnCapteur: Date? {
        Self.capteursDeLAccueil.compactMap { c -> Date? in
            if case .actif(let d) = vigie.états[c] ?? .aveugle(raison: .pasConstruit) { return d }
            return nil
        }.max()
    }

    /// « À TRAITER » (19 octobre 2026), voir `CarteÀTraiter`. Le bandeau de vigilance et les
    /// cartes d'attention sont réunis en une carte, une ligne par chose.
    private var ceQuiMériteUnRegard: some View {
        CarteÀTraiter(points: pointsDAttention,
                      réglages: vigie.réglagesÀRevoir,
                      voir: { p in
                          if p.id == "chaîne" { ouvreRubrique?(.intégrité) }
                          else if p.id.hasPrefix("crypto.") { ouvreRubrique?(.crypto) }
                          else { ouvre(p.capteur) } },
                      reconnaît: { p in if let id = p.vu { marqueVu(id) } },
                      ouvreJournal: { id in vigie.relevéÀMontrer = id; ouvreRubrique?(.historique) },
                      toutLeJournal: { ouvreRubrique?(.historique) },
                      ouvreDéfenses: { ouvreRubrique?(.posture) },
                      garde: { c in vigie.reconnaîtSurLAccueil(Vigie.clé(c), quoi: "\(c.nom), \(c.verdict.texte)") })
    }

    /// LA LISTE COURTE, UNE LIGNE PAR OBJET NOMMÉ.
    ///
    /// 3 : au delà de trois objets du même genre, la ligne redevient un total. Trois lignes
    /// nommées tiennent dans un regard, huit ne tiennent plus et redeviennent du bruit.
    private static let détailsMaximum = 3

    private var pointsDAttention: [PointDAttention] {
        SurveillantPrincipal.partagé.chronomètre(String(localized: "points d'attention de l'accueil", comment: "Chrono d'une pause de l'acteur principal")) {
            calculeLesPointsDAttention()
        }
    }

    private func calculeLesPointsDAttention() -> [PointDAttention] {
        var l: [PointDAttention] = []
        // LE FAIT DU JOURNAL DE BORD derrière chaque carte, pour « Journal de bord » : le plus récent
        // de même capteur et de même sujet, lu dans un index (une recherche par carte et par dessin
        // dans 5 000 faits coûterait à chaque battement de l'accueil).
        func fait(_ capteur: CapteurID, _ sujet: Sujet) -> Relevé.ID? { vigie.dernierFait(capteur, sujet) }
        // L'index n'est pas observé : ces deux lectures le sont, et redessinent les cartes quand le
        // journal de bord finit sa lecture ou reçoit un fait.
        _ = vigie.journalDeBordChargé
        _ = vigie.journalDeBord.first?.id

        if vigie.chaîneCassée {
            l.append(PointDAttention(
                id: "chaîne",
                titre: String(localized: "Le journal de Vigyl a été modifié", comment: "Alerte de l'accueil, chaîne cassée"),
                pourquoi: String(localized: "Une ligne du journal ne suit plus celle d'avant elle : quelqu'un ou quelque chose a réécrit ce que Vigyl avait noté.", comment: "Alerte de l'accueil, chaîne cassée"),
                identifiant: vigie.intégrité?.premièreCassée?.fichier,
                étiquette: String(localized: "journal réécrit", comment: "Étiquette d'une alerte de l'accueil"),
                grave: true, capteur: .vigyl,
                conseil: String(localized: "Clique pour voir le fichier et la ligne. Si tu n'as rien touché dans le dossier de Vigyl, ne change rien sur le Mac et utilise « Le jour du doute » en haut de cette page.", comment: "Conseil d'une alerte de l'accueil, chaîne cassée")))
        }
        for a in vigie.analysesÀRegarder.prefix(Self.détailsMaximum) {
            l.append(PointDAttention(
                id: "analyse.\(a.chemin)",
                titre: a.nom,
                pourquoi: TexteDAlerte.règlePourquoi,
                identifiant: a.règles.joined(separator: ", "),
                étiquette: TexteDAlerte.règleÉtiquette,
                grave: true, capteur: .analyse,
                conseil: TexteDAlerte.règleConseil,
                vu: "analyse.\(a.chemin)", relevé: fait(.analyse, .fichier(chemin: a.chemin))))
        }
        if vigie.analysesÀRegarder.count > Self.détailsMaximum {
            l.append(PointDAttention(
                id: "analyses", titre: String(localized: "\(vigie.analysesÀRegarder.count - Self.détailsMaximum) autres fichiers reconnus par une règle d'Apple", comment: "Alerte de l'accueil, règles d'Apple au delà de trois"),
                pourquoi: String(localized: "Une règle d'Apple contre les logiciels malveillants a réagi sur chacun d'eux.", comment: "Alerte de l'accueil, règles d'Apple au delà de trois"),
                identifiant: nil, étiquette: String(localized: "reconnu par Apple", comment: "Étiquette d'une alerte de l'accueil"),
                grave: true, capteur: .analyse,
                conseil: String(localized: "Clique pour les voir tous dans Règles d'Apple.", comment: "Conseil d'une alerte de l'accueil, règles d'Apple au delà de trois")))
        }
        if vigie.versionsNarc.rechargementNécessaire {
            l.append(PointDAttention(
                id: "réseau.recharger",
                titre: String(localized: "L'extension réseau de Vigyl attend d'être rechargée", comment: "Point d'attention de l'accueil"),
                pourquoi: String(localized: "Version \(vigie.versionsNarc.installée ?? "?") en place, \(vigie.versionsNarc.embarquée ?? "?") dans cette copie de Vigyl.", comment: "Point d'attention de l'accueil"),
                identifiant: nil,
                étiquette: String(localized: "mise à jour", comment: "Étiquette d'un point d'attention"),
                grave: false, capteur: .réseau,
                conseil: String(localized: "Clique « Voir », puis « Recharger l'extension » en haut de la rubrique Réseau. macOS peut te demander de l'autoriser.", comment: "Conseil d'un point d'attention")))
        }
        // LES PORTEFEUILLES DONT LA SIGNATURE CLOCHE (section Crypto, 3 novembre 2026). Graves : une
        // copie remplacée est le procédé d'AMOS et d'Odyssey pour voler la phrase de récupération.
        for a in (vigie.coffre?.apps ?? []) where a.alerte && !vigie.alertesVues.contains(a.cléDAlerte) {
            l.append(PointDAttention(
                id: a.cléDAlerte, titre: a.nom, pourquoi: a.résumé,
                identifiant: a.chemin,
                étiquette: String(localized: "portefeuille", comment: "Étiquette d'un point d'attention"),
                grave: true, capteur: .applications,
                conseil: String(localized: "Ne l'ouvre pas et ne tape aucune phrase de récupération. Réinstalle la depuis le site officiel de l'éditeur, que tu tapes toi même dans le navigateur.", comment: "Conseil d'un point d'attention, portefeuille"),
                vu: a.cléDAlerte))
        }
        for c in vigie.copiesÀRegarder.prefix(Self.détailsMaximum) {
            l.append(PointDAttention(
                id: "copie.\(c.id.uuidString)",
                titre: TexteDAlerte.copieTitre,
                pourquoi: TexteDAlerte.copiePourquoi + " " + c.trace + ".",
                identifiant: c.date.formatted(date: .omitted, time: .shortened),
                étiquette: TexteDAlerte.copieÉtiquette,
                grave: true, capteur: .intention,
                conseil: TexteDAlerte.copieConseil,
                vu: "copie.\(c.id.uuidString)", relevé: c.id, extrait: vigie.texteDeLaCopie(c.id)))
        }

        // LES ACCÈS À DISTANCE (capteur 9) : une session venue d'ailleurs, une connexion à une porte
        // à distance, un compte ou un administrateur nouveau.
        for a in vigie.accèsÀRegarder.prefix(Self.détailsMaximum) {
            l.append(PointDAttention(
                id: a.id, titre: a.titre, pourquoi: TexteDAlerte.intrusionPourquoi,
                identifiant: a.détail, étiquette: TexteDAlerte.intrusionÉtiquette,
                grave: true, capteur: .intrusion, conseil: TexteDAlerte.intrusionConseil,
                vu: a.id, relevé: fait(.intrusion, .contrôle(nom: a.id))))
        }

        let arrivées = vigie.nouvellesArrivées.filter { !vigie.estReconnu(Vigie.clé($0)) }
        for a in arrivées.prefix(Self.détailsMaximum) {
            l.append(PointDAttention(
                id: "arrivée.\(a.chemin)",
                titre: a.nom,
                pourquoi: TexteDAlerte.arrivéePourquoi(téléchargéPar: a.téléchargéPar),
                identifiant: a.teamID.flatMap { $0.isEmpty || $0 == "not set" ? nil : String(localized: "équipe \($0)", comment: "Identifiant d'une arrivée sur l'accueil") }
                    ?? String(localized: "aucune équipe signataire lue", comment: "Identifiant d'une arrivée sur l'accueil"),
                étiquette: String(localized: "téléchargé", comment: "Étiquette d'un point d'attention"),
                grave: false, capteur: .arrivées,
                conseil: TexteDAlerte.arrivéeConseil,
                vu: "arrivée.\(a.chemin)", relevé: fait(.arrivées, .fichier(chemin: a.chemin)),
                sujet: .arrivée(chemin: a.chemin)))
        }
        if arrivées.count > Self.détailsMaximum {
            l.append(PointDAttention(
                id: "arrivées", titre: String(localized: "\(arrivées.count - Self.détailsMaximum) autres programmes téléchargés", comment: "Point d'attention de l'accueil, arrivées au delà de trois"),
                pourquoi: String(localized: "Des programmes sont arrivés par le réseau et peuvent s'exécuter.", comment: "Point d'attention de l'accueil, arrivées au delà de trois"),
                identifiant: nil, étiquette: String(localized: "téléchargé", comment: "Étiquette d'un point d'attention"),
                grave: false, capteur: .arrivées,
                conseil: String(localized: "Clique pour les voir dans Fichiers entrés et dire lesquels viennent de toi.", comment: "Conseil d'un point d'attention de l'accueil, arrivées au delà de trois")))
        }


        // LES IDENTITÉS PARTAGÉES. Le titre porte le nom du paquet qui n'a PAS d'équipe déclarée
        // quand il y en a un : c'est celui qui hérite des autorisations données à l'autre.
        let identités = vigie.identitésÀRegarder.filter { !vigie.estReconnu(Vigie.clé($0)) }
        if identités.count <= Self.détailsMaximum {
            for identité in identités {
                let sansÉquipe = identité.copies.first { ($0.teamID ?? "").isEmpty }
                let cible = sansÉquipe ?? identité.copies.first
                let autres = identité.copies.filter { $0.chemin != cible?.chemin }
                let équipes = identité.copies
                    .map { ($0.teamID ?? "").isEmpty ? String(localized: "sans équipe déclarée", comment: "Texte de Vigyl") : ($0.teamID ?? "") }
                    .reduce(into: [String]()) { acc, e in if !acc.contains(e) { acc.append(e) } }
                l.append(PointDAttention(
                    id: "identité.\(identité.identifiant)",
                    titre: cible?.nom ?? identité.identifiant,
                    pourquoi: String(localized: "Porte le même identifiant que \(autres.first?.nom ?? String(localized: "un autre paquet")), sans être signé par la même équipe. macOS accroche tes autorisations à cet identifiant, pas au fichier.", comment: "Texte de Vigyl"),
                    identifiant: "\(identité.identifiant) · \(équipes.joined(separator: " / "))",
                    étiquette: String(localized: "à décider", comment: "Texte de Vigyl"), grave: false, capteur: .applications,
                    conseil: TexteDAlerte.identitéConseil, vu: "identité.\(identité.identifiant)",
                    relevé: fait(.applications, .contrôle(nom: identité.identifiant))))
            }
        } else if !identités.isEmpty {
            l.append(PointDAttention(
                id: "identités", titre: String(localized: "\(identités.count) identités portées par deux paquets", comment: "Texte de Vigyl"),
                pourquoi: String(localized: "Deux paquets portent le même identifiant sans être signés par la même équipe. macOS accroche tes autorisations à cet identifiant.", comment: "Texte de Vigyl"),
                identifiant: identités.prefix(3).map(\.identifiant).joined(separator: " · "),
                étiquette: String(localized: "à décider", comment: "Texte de Vigyl"), grave: false, capteur: .applications))
        }

        // CE QUI S'EST INSCRIT POUR SE RELANCER. Le nom de l'élément d'abord, son emplacement
        // ensuite : « où » est ce qui dit s'il faut un mot de passe pour l'avoir posé là.
        let shield = vigie.nouveautésShield.filter { !vigie.estReconnu(Vigie.clé($0)) }
        if shield.count <= Self.détailsMaximum {
            for c in shield {
                l.append(PointDAttention(
                    id: "shield.\(c.élément.id)",
                    titre: c.élément.nom,
                    pourquoi: (c.genre == .apparu
                               ? String(localized: "S'est inscrit pour se relancer sans toi. \(c.élément.emplacement.nom).", comment: "Texte de Vigyl")
                               : String(localized: "A changé depuis la ligne de base. \(c.élément.emplacement.nom).", comment: "Texte de Vigyl"))
                              + " \(c.élément.emplacement.neutralisation)",
                    identifiant: CodeDonnée.affiché(c.élément.détail),
                    étiquette: c.genre == .apparu ? String(localized: "nouveau", comment: "Étiquette d'un point d'attention") : String(localized: "modifié", comment: "Étiquette d'un point d'attention"), grave: false, capteur: .persistance,
                    conseil: c.genre == .apparu ? TexteDAlerte.démarrageNouveauConseil : TexteDAlerte.démarrageModifiéConseil,
                    vu: "shield.\(c.élément.id)", relevé: fait(.persistance, .fichier(chemin: c.élément.id)),
                    sujet: .persistance(id: c.élément.id)))
            }
        } else {
            l.append(PointDAttention(
                id: "shield", titre: String(localized: "\(shield.count) démarrages nouveaux ou modifiés", comment: "Texte de Vigyl"),
                pourquoi: String(localized: "Quelque chose s'est inscrit pour se relancer sans toi, ou a changé depuis la ligne de base.", comment: "Texte de Vigyl"),
                identifiant: shield.prefix(3).map(\.élément.nom).joined(separator: " · "),
                étiquette: String(localized: "à décider", comment: "Texte de Vigyl"), grave: false, capteur: .persistance))
        }

        // LES PROTECTIONS DU SYSTÈME NE SONT PLUS DES CARTES : ce sont des ÉTATS, vrais tant que
        // le réglage ne change pas, et non des événements. Elles vivent sur la ligne « Réglages de
        // macOS à revoir » de `CarteÀTraiter`, avec « Je le garde ainsi » (19 octobre 2026).

        let surface = vigie.nouveautésSurface.filter { !vigie.estReconnu(Vigie.clé($0)) }
        if surface.count <= Self.détailsMaximum {
            for c in surface {
                l.append(PointDAttention(
                    id: "surface.\(c.fichier.chemin)",
                    titre: (c.fichier.chemin as NSString).lastPathComponent,
                    pourquoi: String(localized: "\(c.genre.texte) sans que tu l'aies touché, dans \(((c.fichier.chemin as NSString).deletingLastPathComponent as NSString).abbreviatingWithTildeInPath).", comment: "Point à traiter, fichier exécuté sans geste"),
                    identifiant: String(c.fichier.description.split(separator: "\n").first ?? ""),
                    étiquette: String(localized: "à décider", comment: "Texte de Vigyl"), grave: false, capteur: .surfaceExécution,
                    conseil: TexteDAlerte.surfaceConseil, vu: "surface.\(c.fichier.chemin)",
                    relevé: fait(.surfaceExécution, .fichier(chemin: c.fichier.chemin)),
                    sujet: .fichierSurface(chemin: c.fichier.chemin)))
            }
        } else {
            l.append(PointDAttention(
                id: "surface",
                titre: String(localized: "\(surface.count) fichiers exécutés sans geste ont changé", comment: "Texte de Vigyl"),
                pourquoi: String(localized: "Un fichier que ton Mac lance tout seul a changé sans que tu l'aies touché.", comment: "Texte de Vigyl"),
                identifiant: nil, étiquette: String(localized: "à décider", comment: "Texte de Vigyl"), grave: false, capteur: .surfaceExécution,
                conseil: TexteDAlerte.surfaceConseil))
        }
        // L'ORDRE DE L'URGENCE : le grave d'abord, puis ce qui attend une décision, puis les rappels
        // de décisions déjà prises. Tri stable : dans un même rang, l'ordre de construction reste.
        func rang(_ p: PointDAttention) -> Int { p.décidéParEmm ? 2 : (p.grave ? 0 : 1) }
        return l.enumerated().sorted { (rang($0.element), $0.offset) < (rang($1.element), $1.offset) }.map(\.element)
    }

    // MARK: La zone statistique, et chaque nombre est mesuré

    /// LES SIX NOMBRES DE TÊTE, ET AUCUN N'EST INVENTÉ.
    ///
    /// PAS UN GRAPHIQUE, ET C'EST LA BONNE FORME. Six nombres sans rapport entre eux, des octets à
    /// côté d'applications, ne se comparent pas : un graphique à barres demanderait au lecteur de
    /// comparer des choses qui ne sont pas comparables. Une rangée de tuiles se lit d'un coup.
    private func appelle(_ section: String, _ lecteur: ScrollViewProxy) {
        withAnimation(.snappy) { lecteur.scrollTo(section, anchor: .top) }
        sectionAppelée = section
        Task {
            do { try await Task.sleep(for: .seconds(1.6)) }
            catch { return }   // annulé : la vue est partie, il n'y a plus de cadre à éteindre
            if sectionAppelée == section { sectionAppelée = nil }
        }
    }

    /// AUJOURD'HUI ET LES RÈGLES D'APPLE, EN UNE BANDE (19 octobre 2026, `BandeDuJour`). Les
    /// quatre tuiles et la carte des règles prenaient deux rangées de 95 et 70 points ; la bande en
    /// prend une de 62. Chaque nombre vient de la même propriété qu'avant, rien n'est recalculé.
    private func bandeDuJour(lecteur: ScrollViewProxy) -> some View {
        let coupés = vigie.coupésAujourdhui
        let premières = vigie.nombreDePremièresParolesAujourdhui
        let aveugles = vigie.capteursAveugles
        let réagi = vigie.analyses.filter(\.aRéagi).count
        let règles = vigie.règles
        let cellules: [CelluleDuJour] = [
            CelluleDuJour(id: "flux", étiquette: String(localized: "Flux réseau", comment: "Texte de Vigyl"),
                          valeur: Self.compact(vigie.agrégatFlux.fluxTotal),
                          contexte: String(localized: "reçu \(Self.octets(vigie.agrégatFlux.octetsEntrants)), envoyé \(Self.octets(vigie.agrégatFlux.octetsSortants))", comment: "Texte de Vigyl"),
                          symbole: "arrow.up.arrow.down", teinte: CapteurID.réseau.teinte, ouvre: { ouvre(.réseau) }),
            CelluleDuJour(id: "bloquées", étiquette: String(localized: "Bloquées par toi", comment: "Texte de Vigyl"),
                          valeur: "\(vigie.règlesNarc.applicationsBloquées.count)",
                          contexte: coupés == 0 ? String(localized: "aucun flux coupé", comment: "Texte de Vigyl") : String(localized: "\(coupés) flux coupés", comment: "Accordé au pluriel par le catalogue"),
                          symbole: "hand.raised.fill", teinte: .red, ouvre: { ouvre(.réseau) }),
            CelluleDuJour(id: "premières", étiquette: String(localized: "Premières paroles", comment: "Texte de Vigyl"),
                          valeur: "\(premières)",
                          contexte: vigie.jourDeLaLigneDeBase ? String(localized: "ligne de base posée aujourd'hui", comment: "Texte de Vigyl") : String(localized: "jamais entendues avant", comment: "Texte de Vigyl"),
                          symbole: "quote.bubble", teinte: .yellow, ouvre: { ouvre(.réseau) }),
            CelluleDuJour(id: "règles", étiquette: String(localized: "Règles d'Apple", comment: "Nom d'une rubrique, dans la barre du haut et le titre de la fenetre"),
                          valeur: règles.map { Nombre.lisible($0.règlesTotales) } ?? "?",
                          contexte: réagi > 0 ? String(localized: "\(réagi) fichiers reconnus", comment: "Bande du jour, règles d'Apple")
                              : (règles == nil ? String(localized: "pas chargées", comment: "Bande du jour, règles d'Apple")
                                 : String(localized: "XProtect \(règles?.versionXProtect?.numéro ?? "?"), aucun fichier reconnu", comment: "Bande du jour, règles d'Apple")),
                          symbole: "doc.viewfinder", teinte: CapteurID.analyse.teinte, àRegarder: réagi > 0 || règles == nil,
                          ouvre: { ouvreRubrique?(.analyse) }),
            CelluleDuJour(id: "aveugles", étiquette: String(localized: "Capteurs aveugles", comment: "Texte de Vigyl"),
                          valeur: "\(aveugles)",
                          contexte: String(localized: "sur les 8 capteurs", comment: "Texte de Vigyl"),
                          symbole: aveugles == 0 ? "eye" : "eye.slash.fill", teinte: .green, àRegarder: aveugles > 0,
                          ouvre: { appelle("capteurs", lecteur) }),
        ]
        return BandeDuJour(titre: String(localized: "Aujourd'hui", comment: "Texte de Vigyl"),
                           phrase: String(localized: "Depuis minuit, pas depuis le lancement.", comment: "Bande du jour"),
                           cellules: cellules,
                           // 5 cellules de 190 points au moins, le contexte le plus long tenant sur une ligne.
                           enRangée: largeurUtile >= 950,
                           enCours: vigie.rattrapageEnCours)
    }

    /// Un compte lisible d'un coup d'oeil. 10 000 devient 10,0 k : à 26 points, six chiffres
    /// débordent d'une tuile de 170 points de large.
    private static func compact(_ n: Int) -> String {
        Nombre.compact(n)
    }

    private static func octets(_ n: Int) -> String {
        Octets.lisible(n)
    }

    // MARK: Ce que chaque capteur a vu

    /// TROIS LIGNES PAR CARTE, ET PAS UNE DE PLUS.
    ///
    /// Chacune vient d'une propriété que la Vigie mesure déjà ; rien n'est calculé ici qui ne
    /// serait pas mesuré ailleurs. Un capteur AVEUGLE ne rend aucune ligne : la carte dit alors
    /// pourquoi il est aveugle, au lieu d'afficher des zéros qui se liraient « rien ne s'est
    /// passé » (D5).
    private func détails(de capteur: CapteurID, maintenant: Date) -> [DétailCapteur] {
        SurveillantPrincipal.partagé.chronomètre(String(localized: "détails des cartes de l'accueil", comment: "Chrono d'une pause de l'acteur principal")) {
            calculeLesDétails(de: capteur, maintenant: maintenant)
        }
    }

    private func calculeLesDétails(de capteur: CapteurID, maintenant: Date) -> [DétailCapteur] {
        if case .aveugle = vigie.états[capteur] ?? .aveugle(raison: .pasConstruit) { return [] }
        switch capteur {
        case .intention:
            let i = MesureIntention.maintenant()
            // « à l'instant » sous la cadence de la page : une valeur en secondes figée 5 secondes serait fausse.
            let frappe = i.secondesDepuisDernièreEntrée.map { $0 < Self.cadenceAccueil ? String(localized: "à l'instant", comment: "Texte de Vigyl") : String(localized: "il y a \(Int($0)) s", comment: "Texte de Vigyl") } ?? String(localized: "inconnue", comment: "Dernière frappe non mesurée")
            let app = i.appAuPremierPlan.map { NomApplication.nom(pour: $0) } ?? String(localized: "aucune", comment: "Aucune application au premier plan")
            let suspectes = vigie.dernièresCopies.filter { $0.niveau == .interruption }.count
            return [.init(clé: String(localized: "Dernière frappe", comment: "Libelle d'un fait mesure"), valeur: frappe),
                    .init(clé: String(localized: "Au premier plan", comment: "Libelle d'un fait mesure"), valeur: app),
                    .init(clé: String(localized: "Copies vues", comment: "Libelle d'un fait mesure"), valeur: suspectes == 0 ? "\(vigie.copiesVues)"
                          : String(localized: "\(vigie.copiesVues), dont \(suspectes) suspectes", comment: "Copies vues ; le second nombre est accordé par le catalogue"), àRegarder: suspectes > 0)]
        case .surfaceExécution:
            return [.init(clé: String(localized: "Fichiers suivis", comment: "Libelle d'un fait mesure"), valeur: "\(vigie.fichiersSurface.count)"),
                    .init(clé: String(localized: "Changements non traités", comment: "Libelle d'un fait mesure"), valeur: "\(vigie.nouveautésSurface.count)",
                          àRegarder: !vigie.nouveautésSurface.isEmpty),
                    .init(clé: String(localized: "Dépôts clonés", comment: "Libelle d'un fait mesure"), valeur: "\(vigie.rapportsClone.count)")]
        case .posture:
            return [.init(clé: String(localized: "Contrôles passés", comment: "Libelle d'un fait mesure"), valeur: "\(vigie.contrôles.count)"),
                    .init(clé: String(localized: "À regarder", comment: "Libelle d'un fait mesure"), valeur: "\(vigie.contrôlesÀRegarder.count)",
                          àRegarder: !vigie.contrôlesÀRegarder.isEmpty),
                    .init(clé: String(localized: "Aveugles", comment: "Libelle d'un fait mesure"), valeur: "\(vigie.contrôlesAveugles.count)",
                          àRegarder: !vigie.contrôlesAveugles.isEmpty)]
        case .persistance:
            return [.init(clé: String(localized: "Éléments suivis", comment: "Libelle d'un fait mesure"), valeur: "\(vigie.élémentsShield.count)"),
                    .init(clé: String(localized: "Apparus ou modifiés", comment: "Libelle d'un fait mesure"), valeur: "\(vigie.nouveautésShield.count)",
                          àRegarder: !vigie.nouveautésShield.isEmpty),
                    .init(clé: String(localized: "En quarantaine", comment: "Libelle d'un fait mesure"), valeur: "\(vigie.quarantaine.count)")]
        case .réseau:
            let coupés = vigie.coupésAujourdhui
            return [.init(clé: String(localized: "Applications entendues", comment: "Libelle d'un fait mesure"), valeur: "\(vigie.agrégatFlux.applications.count)"),
                    .init(clé: String(localized: "Flux depuis minuit", comment: "Libelle d'un fait mesure"), valeur: Self.compact(vigie.agrégatFlux.fluxTotal)),
                    .init(clé: String(localized: "Coupés par ta règle", comment: "Libelle d'un fait mesure"), valeur: "\(coupés)", àRegarder: coupés > 0)]
        case .arrivées:
            let duRéseau = vigie.arrivées.filter { !$0.quarantaine.isEmpty }.count
            return [.init(clé: String(localized: "Fichiers suivis", comment: "Libelle d'un fait mesure"), valeur: "\(vigie.arrivées.count)"),
                    .init(clé: String(localized: "Venus du réseau", comment: "Libelle d'un fait mesure"), valeur: "\(duRéseau)"),
                    .init(clé: String(localized: "Pas encore regardés", comment: "Libelle d'un fait mesure"), valeur: "\(vigie.nouvellesArrivées.count)",
                          àRegarder: !vigie.nouvellesArrivées.isEmpty)]
        case .analyse:
            let réagi = vigie.analyses.filter(\.aRéagi).count
            return [.init(clé: String(localized: "Règles chargées", comment: "Libelle d'un fait mesure"), valeur: Nombre.lisible(vigie.règles?.règlesTotales ?? 0)),
                    .init(clé: String(localized: "XProtect", comment: "Libelle d'un fait mesure"), valeur: vigie.règles?.versionXProtect?.numéro ?? String(localized: "non reconnue", comment: "Texte de Vigyl")),
                    .init(clé: String(localized: "Fichiers qui ont réagi", comment: "Libelle d'un fait mesure"), valeur: String(localized: "\(réagi) sur \(vigie.analyses.count)", comment: "Fichiers qui ont réagi, sur le total analysé"),
                          àRegarder: réagi > 0)]
        case .applications:
            return [.init(clé: String(localized: "Paquets vus", comment: "Libelle d'un fait mesure"), valeur: "\(vigie.applicationsVues)"),
                    .init(clé: String(localized: "Identités partagées", comment: "Libelle d'un fait mesure"), valeur: "\(vigie.identitésPartagées.count)"),
                    .init(clé: String(localized: "À regarder", comment: "Libelle d'un fait mesure"), valeur: "\(vigie.identitésÀRegarder.count)",
                          àRegarder: !vigie.identitésÀRegarder.isEmpty)]
        case .intrusion:
            let àDistance = vigie.sessionsOuvertes.filter(\.àDistance).count
            let connectés = vigie.portesÀDistance?.connexions.count ?? 0
            let ouvertes = vigie.portesÀDistance?.àLÉcoute.map { CapteurIntrusion.nomCourt(du: $0) } ?? []
            // root est toujours du groupe admin sur macOS : on montre les personnes.
            let admins = vigie.comptesDuMac?.administrateurs.filter { $0 != "root" } ?? []
            return [.init(clé: String(localized: "Sessions ouvertes", comment: "Libelle d'un fait mesure"),
                          valeur: àDistance == 0 ? "\(vigie.sessionsOuvertes.count)"
                              : String(localized: "\(vigie.sessionsOuvertes.count), dont \(àDistance) à distance", comment: "Sessions ouvertes sur la carte Accès à distance"),
                          àRegarder: àDistance > 0),
                    .init(clé: String(localized: "Portes ouvertes", comment: "Libelle d'un fait mesure"),
                          valeur: ouvertes.isEmpty ? String(localized: "aucune", comment: "Aucune porte à distance ouverte")
                              : ouvertes.joined(separator: ", ") + (connectés == 0 ? String(localized: ", personne connecté", comment: "Carte Accès à distance")
                                                                     : String(localized: ", \(connectés) connectés", comment: "Carte Accès à distance, accordé au pluriel par le catalogue")),
                          àRegarder: connectés > 0),
                    .init(clé: String(localized: "Administrateurs", comment: "Libelle d'un fait mesure"),
                          valeur: admins.isEmpty ? String(localized: "lecture en cours", comment: "Carte Accès à distance, comptes pas encore lus") : admins.joined(separator: ", "))]
        case .vigyl:
            return []
        }
    }

    /// La rubrique d'un capteur. Une carte cliquable mène à ce qu'elle résume, sinon elle serait
    /// une impasse : on y lit un chiffre inquiétant et il faut aller le chercher ailleurs.
    /// « J'ai vu » : une arrivée passe par le geste qui existait déjà (« C'est moi »), le reste
    /// par la liste des alertes vues.
    /// « C'ÉTAIT MOI » : le geste de la rubrique, plus la reconnaissance gardée sur le disque, pour
    /// que la ligne ne revienne pas au lancement suivant (19 octobre 2026).
    private func marqueVu(_ id: String) {
        if id.hasPrefix("arrivée."), let a = vigie.nouvellesArrivées.first(where: { "arrivée.\($0.chemin)" == id }) {
            vigie.reconnaîtArrivée(a)
            vigie.reconnaîtSurLAccueil(Vigie.clé(a), quoi: a.nom)
        } else if id.hasPrefix("shield."), let c = vigie.nouveautésShield.first(where: { "shield.\($0.élément.id)" == id }) {
            vigie.reconnaît(c)
            vigie.reconnaîtSurLAccueil(Vigie.clé(c), quoi: c.élément.nom)
        } else if id.hasPrefix("surface."), let c = vigie.nouveautésSurface.first(where: { "surface.\($0.fichier.chemin)" == id }) {
            vigie.reconnaîtSurface(c)
            vigie.reconnaîtSurLAccueil(Vigie.clé(c), quoi: c.fichier.chemin)
        } else if id.hasPrefix("identité."), let p = vigie.identitésÀRegarder.first(where: { "identité.\($0.identifiant)" == id }) {
            vigie.reconnaîtSurLAccueil(Vigie.clé(p), quoi: p.identifiant)
            Task { await vigie.reconnaîtIdentité(p) }
        } else {
            vigie.marqueVue(id)
        }
    }

    private func ouvre(_ capteur: CapteurID) {
        let cible: Rubrique? = switch capteur {
        case .intention: .historique
        case .surfaceExécution: .surface
        case .posture: .posture
        case .persistance: .shield
        case .réseau: .narc
        case .arrivées: .arrivées
        case .analyse: .analyse
        case .applications: .applications
        case .intrusion: .posture
        case .vigyl: nil
        }
        if let cible { ouvreRubrique?(cible) }
    }

    /// LE DERNIER GEL DE LA SCÈNE, en bas de page, seulement s'il y en a un : le geste est monté
    /// dans l'en tête (`boutonDuGel`), ce qui reste ici est ce que le dossier a trouvé.
    @ViewBuilder
    private var gelDeLaScène: some View {
        if vigie.dernierIncident != nil { rapportDuDernierGel }
    }

    private var rapportDuDernierGel: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                ÉtiquetteDeSection(titre: String(localized: "Le dernier gel de la scène", comment: "Section de l'accueil"))
                Spacer()
                // Venu de la carte du doute, montée dans l'en tête le 13 novembre 2026.
                if let dernier = vigie.dernierIncident {
                    Button("Rouvrir le dernier dossier") { NSWorkspace.shared.activateFileViewerSelecting([dernier.dossier]) }
                        .buttonStyle(.neutrePetit)
                }
            }
            VStack(alignment: .leading, spacing: 12) {
                // Rouge : c'est la couleur qu'Apple donne à l'appel d'urgence, un geste rare et
                // grave, pas une suppression. Le gel ne détruit rien (instantané local, lecture de
                // l'arbre, scellement), donc pas de confirmation : un clic de trop coûte un dossier.
                // Le rouge est porté par le SEUL bouton, jamais par la carte : au repos, rien ne va
                // mal, et une carte rouge en bas de page crierait une alarme qui n'existe pas.
                //
                // Le texte passe au centre avec le bouton, borné à 620 points : environ 90
                // caractères par ligne en `callout`, la limite de lecture confortable. Au delà, une
                // ligne centrée de 1 900 points (fenêtre de la capture) ne se lit plus.
                if let dernier = vigie.dernierIncident {
                    Text(String(localized: "Dernier dossier : \(dernier.processus) processus, écrit en \(Int(dernier.durée * 1000)) ms", comment: "Dossier d'incident") + (dernier.avertissements.isEmpty ? "." : String(localized: ", \(dernier.avertissements.count) avertissements, lis le résumé.", comment: "Accordé au pluriel par le catalogue")))
                        .font(.caption).foregroundStyle(.secondary)
                }
                if let dernier = vigie.dernierIncident {
                    if !dernier.pointsÀRegarder.isEmpty {
                        Divider()
                        Text("Ce qui mérite un regard").font(.subheadline.weight(.semibold))
                        // PAS de ScrollView ici : la Vue d'ensemble en est déjà un, et une zone de
                        // défilement vertical dans une autre déclenche la récursion de layout d'AppKit
                        // (_NSDetectedLayoutRecursion, vu le 7 septembre 2026). Le texte s'étend, le
                        // parent défile.
                        Text(.init(dernier.pointsÀRegarderLiens))
                            .font(.callout)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .fixedSize(horizontal: false, vertical: true)
                        // Chaque fichier du bloc est un lien. Vigyl l'ouvre elle même dans le Finder,
                        // rien ne part vers le système ni vers le réseau.
                        .environment(\.openURL, OpenURLAction { url in
                            guard let chemin = LiensFichiers.chemin(de: url) else { return .systemAction }
                            RévèleDansFinder.révèle(chemin)
                            return .handled
                        })
                        BoutonCopier(texte: { dernier.pointsÀRegarder }, raccourci: nil)
                    }
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .surfaceDeCarte()
        }
    }

    private var ceQueVigylNeVoitPas: some View {
        VStack(alignment: .leading, spacing: 10) {
            ÉtiquetteDeSection(titre: String(localized: "Ce que Vigyl ne voit pas", comment: "Section de l'accueil"))
            VStack(alignment: .leading, spacing: 6) {
                ForEach(CapteurID.allCases.filter { $0 != .vigyl }) { c in
                    if case .aveugle(let raison) = vigie.états[c] ?? .aveugle(raison: .pasConstruit) {
                        let complet = raison.texte
                        let première = complet.split(whereSeparator: \.isNewline).first.map(String.init) ?? complet
                        Label("\(c.nom) : \(première)", systemImage: "eye.slash")
                            .font(.callout).foregroundStyle(.secondary)
                            .lineLimit(2)
                            .help(complet)
                    }
                }
                ForEach(vigie.contrôlesAveugles) { c in
                    Label("Posture, \(c.nom) : \(c.verdict.texte)", systemImage: "eye.slash")
                        .font(.callout).foregroundStyle(.secondary)
                }
                Label("Le battement que Vigyl copie dans le journal de macOS n'est pas encore relu. Ce second témoin, qu'un intrus sans droits d'administration ne peut pas réécrire, n'est pas encore comparé au journal de Vigyl.", systemImage: "eye.slash")
                    .font(.callout).foregroundStyle(.secondary)
                if vigie.notificationsAutorisées == false, let raison = vigie.raisonNotifications {
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: "bell.slash.fill")
                            .foregroundStyle(.orange).font(.title3).frame(width: 22)
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Une chose que tu peux réparer")
                                .font(.callout.weight(.semibold))
                            Text(raison)
                                .font(.callout).foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                            if let lien = vigie.lienNotifications {
                                Button {
                                    NSWorkspace.shared.open(lien)
                                } label: {
                                    Label("Ouvrir Réglages Système, Notifications", systemImage: "arrow.up.forward.app")
                                }
                                .buttonStyle(.glassProminent)
                                .tint(.orange)
                            }
                        }
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.orange.opacity(0.10), in: .rect(cornerRadius: 12))
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .surfaceDeCarte()
        }
    }
}

// MARK: Posture

struct VuePosture: View {
    @Environment(Vigie.self) private var vigie
    @State private var enCours = false

    var body: some View {
        List {
            if vigie.contrôles.isEmpty {
                ContentUnavailableView("Premier passage en cours", systemImage: "shield.lefthalf.filled",
                                       description: Text("Neuf commandes d'Apple, lancées depuis l'app."))
            } else {
                Section {
                    ForEach(vigie.contrôles) { c in
                        LigneContrôle(contrôle: c).explicable(.contrôlePosture(id: c.id))
                    }
                } header: {
                    Text(résumé)
                } footer: {
                    Text("Chaque ligne est une commande d'Apple lancée depuis Vigyl, jamais depuis ton Terminal. La trace est affichée telle quelle.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            if !vigie.réglagesGardésAinsi.isEmpty {
                Section {
                    ForEach(vigie.réglagesGardésAinsi) { c in
                        LabeledContent {
                            Button("Revenir dessus") {
                                vigie.oublieLaReconnaissance(Vigie.clé(c), quoi: "\(c.nom), \(c.verdict.texte)")
                            }
                            .buttonStyle(.borderless)
                        } label: {
                            Label {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(c.nom)
                                    Text(c.verdict.texte).font(.caption).foregroundStyle(.secondary)
                                }
                            } icon: {
                                Image(systemName: "hand.raised").foregroundStyle(.secondary)
                            }
                        }
                    }
                } header: {
                    Text("Gardés ainsi par toi")
                } footer: {
                    Text("Ils ne s'affichent plus sur l'accueil. Si l'un change d'état, il y revient tout seul.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            // QUI PEUT ENTRER, ET QUI EST ENTRÉ (capteur 9). La carte « Accès à distance » de
            // l'accueil mène ici : la porte SSH du contrôle ci dessus, et qui l'a passée.
            Section {
                ForEach(vigie.sessionsOuvertes) { s in
                    LabeledContent {
                        Text(s.depuis.formatted(date: .abbreviated, time: .shortened))
                    } label: {
                        Label(s.àDistance ? "\(s.utilisateur), depuis \(s.hôte)" : "\(s.utilisateur), sur ce Mac (\(s.ligne))",
                              systemImage: s.àDistance ? "network" : "desktopcomputer")
                            .foregroundStyle(s.àDistance ? Color.red : Color.primary)
                    }
                }
                if let p = vigie.portesÀDistance {
                    LabeledContent("Portes à distance ouvertes",
                                   value: p.àLÉcoute.isEmpty ? String(localized: "aucune", comment: "Aucune porte à distance ouverte")
                                       : p.àLÉcoute.map { CapteurIntrusion.nom(du: $0) }.joined(separator: ", "))
                    if p.connexions.isEmpty {
                        LabeledContent("Connectés en ce moment", value: String(localized: "personne", comment: "Personne connecté à une porte à distance"))
                    }
                    ForEach(p.connexions) { c in
                        Label("\(CapteurIntrusion.nom(du: c.port)) : \(c.distante)", systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.red)
                    }
                }
                if let c = vigie.comptesDuMac {
                    LabeledContent("Comptes de personnes", value: c.personnes.sorted { $0.key < $1.key }.map { "\($0.key) (\($0.value))" }.joined(separator: ", "))
                    LabeledContent("Administrateurs", value: c.administrateurs.joined(separator: ", "))
                }
                if vigie.sessionsOuvertes.isEmpty && vigie.portesÀDistance == nil {
                    Text("Première lecture en cours.").foregroundStyle(.secondary)
                }
            } header: {
                Text("Qui peut entrer dans ce Mac")
            } footer: {
                Text("Relu toutes les 15 secondes, les comptes toutes les 5 minutes, sans mot de passe. Vigyl ne ferme aucune porte : tu le fais toi même dans Réglages Système, Général, Partage.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .scrollEdgeEffectStyle(.hard, for: .top)
        .safeAreaBar(edge: .top, spacing: 0) { ActionsDeRubrique {
            Button {
                enCours = true
                Task { await vigie.passePosture(); enCours = false }
            } label: {
                Label("Mesurer à nouveau", systemImage: "arrow.clockwise")
            }
            .disabled(enCours)
            .help("Relance les neuf contrôles")
        } }
    }

    private var résumé: String {
        let n = vigie.contrôlesÀRegarder.count
        let a = vigie.contrôlesAveugles.count
        var parties: [String] = [String(localized: "\(vigie.contrôles.count) contrôles", comment: "Accordé au pluriel par le catalogue")]
        if n > 0 { parties.append(String(localized: "\(n) à regarder", comment: "Texte de Vigyl")) }
        if a > 0 { parties.append(String(localized: "\(a) aveugles", comment: "Capteurs aveugles, accordé au pluriel par le catalogue")) }
        return parties.joined(separator: ", ")
    }
}

// MARK: Historique

struct VueHistorique: View {
    @Environment(Vigie.self) private var vigie
    /// Le retour au journal de bord, quand ce tableau en est la « Vue technique ».
    var technique: Binding<Bool>? = nil
    @State private var filtre: CapteurID? = nil
    @State private var battements = false
    /// La sélection n'existe que pour le menu contextuel : documentation de SwiftUI, un menu par
    /// sélection « ne s'active jamais » sans conteneur sélectionnable. Sans elle, les lignes de
    /// l'historique, les faits eux mêmes, n'avaient aucun « Expliquer » (25 septembre 2026).
    @State private var sélection = Set<Relevé.ID>()
    @Environment(Assistant.self) private var assistant

    private var relevés: [Relevé] {
        vigie.derniersRelevés.filter { r in
            (filtre == nil || r.capteur == filtre) && (battements || r.trace != "battement")
        }
    }

    var body: some View {
        Table(relevés, selection: $sélection) {
            TableColumn("Date") { r in
                Text(r.date, format: .dateTime.day().month(.abbreviated).hour().minute().second())
                    .monospacedDigit()
            }
            .width(min: 150, ideal: 160)
            TableColumn("Capteur") { r in Text(r.capteur.nom) }.width(min: 90, ideal: 100)
            TableColumn("Niveau") { r in
                Label(r.niveau.nom, systemImage: "circle.fill")
                    .labelStyle(.titleAndIcon)
                    .foregroundStyle(r.niveau.couleur)
                    .imageScale(.small)
            }
            .width(min: 100, ideal: 110)
            TableColumn("Trace") { r in Text(r.trace).lineLimit(1).help(r.trace) }
            TableColumn(String(localized: "Au premier plan", comment: "Texte de Vigyl")) { r in
                Text(r.intention.appAuPremierPlan ?? "").foregroundStyle(.secondary).lineLimit(1)
            }
            .width(min: 120, ideal: 160)
        }
        .contextMenu(forSelectionType: Relevé.ID.self) { ids in
            // Une ligne : ce relevé, avec ses faits. Plusieurs : on n'en explique aucune au hasard.
            // Le vide de la table : ce que veulent dire les niveaux.
            if ids.count == 1, let id = ids.first {
                Button { assistant.explique(.relevé(id: id), vigie: vigie) } label: { Label("Expliquer", systemImage: "sparkles") }
            } else if ids.isEmpty {
                Button { assistant.explique(.élémentInterface(clé: "niveau"), vigie: vigie) } label: { Label("Expliquer", systemImage: "sparkles") }
            }
        }
        .navigationSubtitle(String(localized: "\(relevés.count) relevés affichés sur les \(vigie.derniersRelevés.count) chargés", comment: "Texte de Vigyl"))
        .scrollEdgeEffectStyle(.hard, for: .top)
        .safeAreaBar(edge: .top, spacing: 0) { ActionsDeRubrique {
            BoutonCopier(texte: {
                ([String(localized: "date\tcapteur\tniveau\ttrace\tau premier plan\tinactivité", comment: "Texte de Vigyl")] + relevés.map(\.ligneExport)).joined(separator: "\n")
            })
            Toggle(isOn: $battements) { Label("Battements", systemImage: "waveform.path.ecg") }
                .toggleStyle(.button)
                .help("Afficher aussi les battements toutes les 10 secondes")
            Picker("Capteur", selection: $filtre) {
                Text("Tous").tag(CapteurID?.none)
                ForEach(CapteurID.allCases) { Text($0.nom).tag(CapteurID?.some($0)) }
            }
            .labelsHidden()
            .fixedSize()
            Button {
                Task { await vigie.rafraîchitRelevés() }
            } label: { Label("Recharger", systemImage: "arrow.clockwise") }
            if let technique {
                Toggle(isOn: technique) { Label("Vue technique", systemImage: "tablecells") }
                    .toggleStyle(.button)
            }
        } }
    }
}

// MARK: Intégrité

struct VueIntégrité: View {
    @Environment(Vigie.self) private var vigie

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            let maintenant = vigie.horloge.maintenant()
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("La chaîne du journal").font(.title2.weight(.semibold))
                        Text("Chaque ligne porte l'empreinte de la précédente. Une ligne effacée ou modifiée casse la chaîne, et Vigyl dit laquelle. On vise l'irréfutable, pas l'inviolable.")
                            .font(.callout).foregroundStyle(.secondary)
                    }
                    if let i = vigie.intégrité {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 180), spacing: 14)], spacing: 14) {
                            CarteChiffre(titre: String(localized: "Chaîne", comment: "Carte d'intégrité du journal"), valeur: i.intacte ? String(localized: "Intacte", comment: "État de la chaîne du journal") : String(localized: "Cassée", comment: "État de la chaîne du journal"),
                                         détail: i.premièreCassée.map { String(localized: "\($0.fichier), ligne \($0.numéroLigne)", comment: "Texte de Vigyl") } ?? String(localized: "Vérifiée \(Relatif.texte(i.vérifiéeLe, depuis: maintenant))", comment: "Quand la chaîne du journal a été vérifiée"),
                                         couleur: i.intacte ? .green : .red)
                            CarteChiffre(titre: String(localized: "Lignes", comment: "Carte d'intégrité du journal"), valeur: Nombre.lisible(i.lignes), détail: String(localized: "\(i.fichiers) fichiers, un par jour", comment: "Accordé au pluriel par le catalogue"))
                            CarteChiffre(titre: String(localized: "Battement", comment: "Carte d'intégrité du journal"), valeur: vigie.dernierBattement.map { "\(Int(maintenant.timeIntervalSince($0))) s" } ?? String(localized: "Aucun", comment: "Aucun battement reçu"),
                                         détail: String(localized: "Toutes les \(Int(Vigie.cadenceBattement)) s, aveugle après \(Int(Vigie.silenceAveugle)) s", comment: "Texte de Vigyl"),
                                         couleur: vigie.battementRécent ? .primary : .red)
                            CarteChiffre(titre: String(localized: "En marche depuis", comment: "Texte de Vigyl"), valeur: vigie.démarréeLe.map { Relatif.texte($0, depuis: maintenant) } ?? String(localized: "Non démarrée", comment: "Texte de Vigyl"))
                        }
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Tête de chaîne").font(.caption).foregroundStyle(.secondary)
                            Text(i.tête)
                                .font(.system(.callout, design: .monospaced))
                                .textSelection(.enabled)
                            Text("32 octets. C'est la seule chose qui pourra un jour quitter la machine.")
                                .font(.caption2).foregroundStyle(.tertiary)
                        }
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .surfaceDeCarte()
                    } else {
                        ContentUnavailableView("Chaîne pas encore vérifiée", systemImage: "link")
                    }
                    droitsDétenus
                    HStack(spacing: 12) {
                        Button("Vérifier la chaîne") { Task { await vigie.vérifieLaChaîne() } }
                            .buttonStyle(.glassProminent)
                        Button("Afficher le journal dans le Finder") {
                            NSWorkspace.shared.activateFileViewerSelecting([vigie.dossierJournal])
                        }
                        .buttonStyle(.glass)
                    }
                    if let e = vigie.dernièreErreur {
                        Label(e, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.red).font(.callout)
                    }
                }
                .padding(24)
            }
        }
    }

    /// Ce que Vigyl DÉTIENT, pas ce qu'elle voit. Un droit large qu'elle garde sans usage est une
    /// contradiction, et une prise pour qui voudrait la faire mentir.
    private var droitsDétenus: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Droits détenus par Vigyl").font(.headline)
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Image(systemName: vigie.accessibilitéDétenue ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                    .foregroundStyle(vigie.accessibilitéDétenue ? Color.orange : Color.green)
                    .frame(width: 18)
                VStack(alignment: .leading, spacing: 3) {
                    Text(vigie.accessibilitéDétenue ? String(localized: "Accessibilité : DÉTENUE", comment: "Texte de Vigyl") : String(localized: "Accessibilité : non détenue", comment: "Texte de Vigyl"))
                        .font(.body.weight(.medium))
                    Text(vigie.accessibilitéDétenue
                         ? String(localized: "Aucun capteur de Vigyl n'en a besoin. Ce droit permet de poster des événements clavier, donc de remettre à zéro le signal d'inactivité et de faire croire à Vigyl que tu étais devant ton clavier (mesuré, M1 du 7 septembre 2026). Lancée depuis Xcode, l'app peut hériter du droit de Xcode : compare en ouvrant Vigyl.app directement.", comment: "Texte de Vigyl")
                         : String(localized: "Aucun capteur n'en a besoin, et c'est bien ainsi.", comment: "Texte de Vigyl"))
                        .font(.caption).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .surfaceDeCarte()
        }
        .explicable(.élémentInterface(clé: "droit.accessibilité"))
    }
}
