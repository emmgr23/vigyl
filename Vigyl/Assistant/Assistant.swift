//  Assistant.swift
//  Vigyl

import Foundation
import Observation

/// UN GESTE QUE VIGYL PROPOSE SUR UNE CARTE (D75).
///
/// D38 DISAIT L'INVERSE : aucun bouton qui change quelque chose ne vivait dans ce panneau. La
/// décision n'est pas contournée en silence, elle est REMPLACÉE, et voici ce qui la remplace :
///
/// **Le modèle n'a aucun droit d'action.** Les gestes d'une carte sont calculés par VIGYL à partir
/// du sujet, avant tout appel, et ils existent même quand aucun modèle n'est branché. Un modèle
/// entièrement détourné ne peut donc pas faire apparaître un bouton, ni en changer l'effet : il
/// écrit du texte, et le texte n'agit pas.
///
/// Et chaque geste est REVERSIBLE : bloquer se débloque, reconnaître se retire. Rien
/// d'irréversible ne se déclenche depuis ce panneau.
nonisolated enum GesteDeCarte: Identifiable, Sendable, Hashable {
    /// Couper ou laisser passer une application dans Narc. Le même geste que la croix et la coche
    /// de la rubrique, au même endroit du code.
    case règleNarc(identifiant: String, bloquéeActuellement: Bool)
    /// Un bouton du diagnostic de l'accueil, calculé par `Diagnostic.gestes`.
    case diagnostic(GesteDiagnostic)
    /// La case d'un élément de Nettoyer. Elle ne jette rien : elle coche, et c'est le bouton rouge de
    /// la page qui met à la corbeille (D107).
    case cocheDeNettoyage(id: String)

    var id: String {
        switch self {
        case .règleNarc(let i, let b): String(localized: "narc:\(i):\(String(describing: b))", comment: "Texte de Vigyl")
        case .diagnostic(.quitter(let pid, _, _)): "quitter:\(pid)"
        case .diagnostic(.éteindreSimulateurs): "simulateurs"
        case .cocheDeNettoyage(let i): "coche:\(i)"
        }
    }

    var titre: String {
        switch self {
        case .règleNarc(_, let bloquée): bloquée ? String(localized: "Laisser passer", comment: "Texte de Vigyl") : String(localized: "Couper le réseau", comment: "Texte de Vigyl")
        case .diagnostic(.quitter(_, let nom, let octets)): String(localized: "Quitter \(nom) (\(Octets.mémoire(Int(clamping: octets))))", comment: "Bouton du diagnostic")
        case .diagnostic(.éteindreSimulateurs(let octets)): String(localized: "Éteindre les iPhone simulés (\(Octets.mémoire(Int(clamping: octets))))", comment: "Bouton du diagnostic")
        case .cocheDeNettoyage: String(localized: "À mettre à la corbeille", comment: "Case d'une fiche de l'assistant, élément de Nettoyer")
        }
    }

    var symbole: String {
        switch self {
        case .règleNarc(_, let bloquée): bloquée ? "checkmark.circle" : "xmark.circle"
        case .diagnostic(.quitter): "xmark.app"
        case .diagnostic(.éteindreSimulateurs): "iphone.slash"
        case .cocheDeNettoyage: "checkmark.square"
        }
    }

    /// Ce que le geste fait, en une phrase, parce qu'un bouton dont on ne sait pas ce qu'il fait
    /// ne se clique pas.
    var explication: String {
        switch self {
        case .règleNarc(_, let bloquée):
            bloquée
            ? String(localized: "Retire ta règle. L'application pourra rouvrir des connexions.", comment: "Texte de Vigyl")
            : String(localized: "Coupe ses NOUVELLES connexions. Rien n'est supprimé, rien n'est désinstallé, et tu peux revenir en arrière à tout moment.", comment: "Texte de Vigyl")
        case .diagnostic(.quitter(_, let nom, _)):
            String(localized: "Comme ⌘Q : \(nom) te demande d'enregistrer ce qui doit l'être, puis se ferme et rend sa mémoire. Rien n'est supprimé, tu le rouvres quand tu veux. Vigyl mesure ensuite ce qui a été rendu.", comment: "Explication d'un bouton du diagnostic")
        case .diagnostic(.éteindreSimulateurs):
            String(localized: "Éteint les iPhone simulés du Simulateur et des aperçus d'Xcode, qui restent allumés quand on ferme l'app. Ils se rallument au prochain lancement depuis Xcode.", comment: "Explication d'un bouton du diagnostic")
        case .cocheDeNettoyage:
            String(localized: "La même case que dans la liste. Rien ne part avant le bouton rouge de la page.", comment: "Case d'une fiche de l'assistant, élément de Nettoyer")
        }
    }

    var destructeur: Bool {
        switch self {
        case .règleNarc(_, let bloquée): !bloquée
        case .diagnostic: true
        case .cocheDeNettoyage: false
        }
    }
}

/// UNE CARTE DU FIL (D74).
///
/// CHAQUE CARTE PORTE SA SOURCE, et c'est la règle qui tient tout le reste : les faits sont
/// mesurés par Vigyl, la glose est dite par un modèle, et les deux ne se confondent jamais.
nonisolated struct CarteDuFil: Identifiable, Sendable {
    /// `var` et non `let` : après un geste, la carte est REFAITE et doit garder son identité,
    /// sinon le fil la voit disparaître et réapparaître, et la glose déjà posée perd sa cible.
    var id = UUID()
    let sujet: SujetExplicable
    let titre: String
    let explicationLocale: String?
    let décision: String?
    let faits: [Fait]
    let gestes: [GesteDeCarte]
    let posée: Date
    var glose: Glose?
    var gloseEnCours = false
    var erreurGlose: String?
    /// L'erreur se répare dans Réglages, Modèles IA : la carte y mène.
    var erreurDeConnexion = false

    /// Vrai quand la résolution n'a rien trouvé. La carte s'affiche quand même, parce que
    /// l'absence est une information, mais elle ne part pas vers un modèle.
    var introuvable = false

    /// Un élément d'interface ne part JAMAIS vers un modèle : nous connaissons déjà la réponse.
    var resteLocal: Bool {
        if case .élémentInterface = sujet { return true }
        return false
    }
}

@MainActor
@Observable
final class Assistant {
    /// Bornes 300 et 1200 : celles de la colonne, inchangées. 300, en dessous une ligne de fait ne
    /// tient plus ; 1200, une ligne de commande de mdworker (200 caractères) tient entière.
    /// 720 au premier lancement, l'ancienne largeur idéale.
    static let largeurMinimale: CGFloat = 300
    static let largeurMaximale: CGFloat = 1200
    static let largeurParDéfaut: CGFloat = 720
    /// Une préférence d'affichage, pas un réglage de sécurité : elle vit dans les préférences de
    /// macOS et non dans le fichier de réglages chaîné. La perdre ne coûte qu'un glissement.
    static let cléLargeur = "assistant.largeurDuPanneau"

    /// Relue une fois, au lancement : c'est la largeur d'OUVERTURE. Elle n'est pas observée
    /// ensuite, sinon chaque point tiré réécrirait la largeur idéale pendant le geste même.
    static func largeurMémorisée() -> CGFloat {
        let v = UserDefaults.standard.double(forKey: cléLargeur)
        guard v > 0 else { return largeurParDéfaut }
        return min(max(CGFloat(v), largeurMinimale), largeurMaximale)
    }

    static func mémorise(largeur: CGFloat) {
        guard largeur >= largeurMinimale, largeur <= largeurMaximale else { return }
        UserDefaults.standard.set(Double(largeur.rounded()), forKey: cléLargeur)
    }


    /// La carte dont le fil suit le sujet. `nil` = la dernière posée. Cliquer « à propos de » sur
    /// un message ramène le fil sur SON sujet.
    var carteSélectionnée: UUID?

    var carteAffichée: CarteDuFil? {
        if let id = carteSélectionnée, let c = fil.first(where: { $0.id == id }) { return c }
        return fil.last
    }

    // MARK: La conversation, persistée (D76)

    private(set) var messages: [MessageConversation] = []
    /// Vrai pendant qu'une réponse est attendue. Une seule question à la fois : deux questions en
    /// vol consommeraient deux requêtes du quota pour un fil qu'on ne saurait plus ordonner.
    private(set) var réponseEnCours = false
    private(set) var erreurConversation: String?
    /// L'erreur se répare dans Réglages, Modèles IA : le panneau y mène.
    private(set) var erreurDeConnexion = false
    /// La dernière question, tant que rien ne lui a répondu : « Réessayer » la renvoie sans la réécrire.
    var questionSansRéponse: String? {
        guard let d = messagesAffichés.last(where: { $0.bilan != true }), d.auteur == .emm else { return nil }
        return d.texte
    }
    /// Ce qu'un service refuse, en clair : son propre message dit « You're log out. Please login », sans dire de quoi il parle.
    static func lisible(_ e: Error, _ c: ConnexionIA) -> (texte: String, connexion: Bool) {
        switch e as? MarcheC.Erreur {
        case .http(let code, let corps) where code == 401 || code == 403:
            let dit = MarcheC.Erreur.messageLisible(corps).trimmingCharacters(in: .whitespacesAndNewlines)
            return (String(localized: "« \(c.nom) » refuse l'accès, erreur \(code) : ta connexion a expiré, ou sa clé n'est plus bonne. Reconnecte ce service, puis réessaie.", comment: "Erreur de l'assistant ; un nom de connexion, un code")
                    + (dit.isEmpty ? "" : "\n" + String(localized: "Il répond : « \(dit) »", comment: "Erreur de l'assistant ; le message du service")), true)
        case .modèleIntrouvable, .aucunModèleChoisi, .adresseInvalide: return (e.localizedDescription, true)
        default: return (e.localizedDescription, false)
        }
    }
    /// Le fichier glissé dans la conversation, en attente de la question qui l'emportera.
    private(set) var pièceJointe: PièceJointe?
    private(set) var lecturePièceJointe = false

    /// Lit le fichier hors de l'acteur principal : 8 Mo au plus et trois passes d'expressions.
    func joins(_ url: URL) async {
        lecturePièceJointe = true
        defer { lecturePièceJointe = false }
        erreurConversation = nil
        do {
            pièceJointe = try await Task.detached(priority: .userInitiated) { try LecturePièceJointe.lis(url) }.value
        } catch {
            pièceJointe = nil
            erreurConversation = String(describing: error)
        }
    }

    func retireLaPièceJointe() { pièceJointe = nil }
    /// Non nil quand le fichier est illisible. On n'écrit alors RIEN par dessus (règle 1).
    private(set) var conversationIllisible: String?

    private var fichierConversation: URL {
        (racineDesDonnées ?? FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Vigyl", isDirectory: true))
            .appendingPathComponent("Assistant/conversation.json")
    }
    /// Injectable pour les bancs, qui n'écrivent jamais dans les vrais fichiers.
    var racineDesDonnées: URL?

    private var conversationChargée = false

    func chargeLaConversation() {
        guard !conversationChargée else { return }
        conversationChargée = true
        do {
            messages = try SurveillantPrincipal.partagé.chronomètre(String(localized: "lecture de la conversation", comment: "Chrono d'une pause de l'acteur principal")) {
                try FichierConversation.lis(depuis: fichierConversation).messages
            }
            conversationIllisible = nil
        } catch {
            conversationIllisible = String(describing: error)
        }
    }

    private func écrisLaConversation() {
        // Un fichier illisible n'est jamais écrasé : on perdrait ce qu'on n'a pas su relire.
        guard conversationIllisible == nil else { return }
        if messages.count > FichierConversation.messagesMaximum {
            messages.removeFirst(messages.count - FichierConversation.messagesMaximum)
        }
        do { try FichierConversation(messages: messages).écris(dans: fichierConversation) }
        catch { erreurConversation = String(localized: "La conversation n'a pas pu être enregistrée : \(String(describing: error))", comment: "Texte de Vigyl") }
    }

    func videLaConversation() {
        messages.removeAll()
        conversationIllisible = nil
        écrisLaConversation()
    }

    /// TOUTES LES CONVERSATIONS OU CELLE DU SUJET (D78).
    ///
    /// Le filtre se fait sur la RACINE du sujet, donc un clic droit sur un chiffre et un clic
    /// droit sur sa ligne tombent dans la même conversation : ils parlent de la même chose.
    var toutesLesConversations = false

    var messagesAffichés: [MessageConversation] {
        guard !toutesLesConversations else { return messages }
        guard let sujet = carteAffichée?.sujet.racine else { return messages }
        return messages.filter { $0.sujet?.racine == sujet }
    }

    func supprime(_ identifiantDuMessage: UUID) {
        messages.removeAll { $0.id == identifiantDuMessage }
        écrisLaConversation()
    }

    /// Supprime tous les messages d'un sujet, sans toucher aux autres conversations.
    func supprimeLaConversation(de sujet: SujetExplicable) {
        let racine = sujet.racine
        messages.removeAll { $0.sujet?.racine == racine }
        écrisLaConversation()
    }

    private func pose(_ message: MessageConversation) {
        messages.append(message)
        écrisLaConversation()
    }

    func demandeLaMarcheÀSuivre(pour carte: UUID, _ magasin: MagasinConnexions) async {
        carteSélectionnée = carte
        await envoie(String(localized: "Qu'est-ce qui ne va pas sur mon Mac en ce moment, et qu'est-ce que je fais, étape par étape ?", comment: "Question envoyée au modèle par le bouton du diagnostic"), magasin)
    }

    func demandeSiÇaSEfface(pour carte: UUID, _ magasin: MagasinConnexions) async {
        carteSélectionnée = carte
        await envoie(String(localized: "Qu'est-ce que c'est, à quoi ça sert, et est-ce que je risque quelque chose si je l'efface ?", comment: "Question envoyée au modèle par le bouton d'un dossier ou d'un fichier"), magasin)
    }

    /// 10 minutes : « et ça, je peux l'effacer ? » posé après un bilan parle encore du disque.
    private static let suiteDuBilan: TimeInterval = 600

    func envoie(_ question: String, _ magasin: MagasinConnexions, vigie: Vigie? = nil) async {
        var propre = question.trimmingCharacters(in: .whitespacesAndNewlines)
        let jointe = pièceJointe
        // Un fichier glissé sans question : la question la plus probable, écrite par Vigyl.
        if propre.isEmpty, jointe != nil {
            propre = String(localized: "Qu'est-ce que ce fichier, à quoi sert-il, et y a-t-il quelque chose d'inquiétant dedans ?", comment: "Question envoyée avec un fichier joint sans question")
        }
        guard !propre.isEmpty, !réponseEnCours else { return }
        erreurConversation = nil
        erreurDeConnexion = false
        réponseEnCours = true
        defer { réponseEnCours = false }

        let carte = carteAffichée
        let dernier = messagesAffichés.last { $0.bilan != true }
        // CE QUE VIGYL JOINT DE LUI MÊME. Une question sur la place reçoit le bilan du disque, même si une autre fiche est ouverte ; une
        // question sans sujet reçoit l'état du Mac. Un fichier joint parle de lui même.
        var duDisque = false, surUnDossier = false
        if case .emplacementDisque = carte?.sujet { surUnDossier = true }
        if let vigie, jointe == nil, !surUnDossier {
            let récent = messagesAffichés.last { $0.bilan == true }.map { Date().timeIntervalSince($0.date) < Self.suiteDuBilan } ?? false
            duDisque = récent || QuestionSurLeDisque.enEstUne(propre, surNettoyer: vigie.rubriqueAffichée == Rubrique.ménage.titre)
        }
        let duMac = vigie != nil && jointe == nil && !duDisque && carte == nil
        if !(dernier?.auteur == .emm && dernier?.texte == propre && dernier?.sujet == carte?.sujet
             && dernier?.pièceJointe == jointe?.nom) {
            var m = MessageConversation(auteur: .emm, texte: propre, date: Date(),
                                        sujet: carte?.sujet, sujetTitre: carte?.titre)
            m.pièceJointe = jointe?.nom
            if duMac { m.contexte = String(localized: "Avec l'état de ce Mac", comment: "Sous une question : ce que Vigyl a joint") }
            pose(m)
        }
        var mesuré: String?
        if duDisque {
            let b = await JournalDuDisque.partagé.bilan(jours: QuestionSurLeDisque.jours(propre))
            mesuré = b
            // Un bilan par conversation et par 10 minutes : le suivant part, sans se répéter à l'écran. « Réessayer » remplace l'ancien.
            if messages.last?.bilan == true { messages.removeLast() }
            if !(messagesAffichés.last { $0.bilan == true }.map { Date().timeIntervalSince($0.date) < Self.suiteDuBilan } ?? false) {
                let c = magasin.connexionsActives.first
                var n = MessageConversation(auteur: .vigyl, texte: b + (c.map { "\n\n" + ($0.fournisseur.estLocal
                    ? String(localized: "Ce bilan part avec ta question à « \($0.nom) », sur ce Mac.", comment: "Sous le bilan du disque ; un nom de connexion")
                    : String(localized: "Ce bilan, avec ces noms de dossiers et de fichiers, part avec ta question à « \($0.nom) ».", comment: "Sous le bilan du disque ; un nom de connexion")) } ?? ""), date: Date(), sujet: carte?.sujet, sujetTitre: carte?.titre)
                n.bilan = true
                pose(n)
            }
        }

        guard let connexion = magasin.connexionsActives.first else {
            erreurDeConnexion = true
            erreurConversation = String(localized: "Aucun modèle d'IA n'est branché. Ajoute le tien, puis active le.", comment: "Texte de Vigyl")
            return
        }
        guard !magasin.plafondAtteint(connexion) else {
            erreurConversation = String(localized: "Plafond du jour atteint sur « \(connexion.nom) ». Ta question reste écrite, elle partira demain ou après avoir relevé le plafond.", comment: "Texte de Vigyl")
            return
        }
        let secret = connexion.besoinDeClé ? (TrousseauIA.clé(pour: connexion.id) ?? "") : ""
        if connexion.besoinDeClé && secret.isEmpty {
            erreurDeConnexion = true
            erreurConversation = String(localized: "Cette connexion n'a pas de clé dans le trousseau.", comment: "Texte de Vigyl")
            return
        }

        var fiche: String?
        if let mesuré { fiche = mesuré + "\n\n" + MarcheC.consigneDuDisque }
        else if duMac, let vigie { fiche = await ÉtatDuMac.fiche(vigie) }
        else if let c = carte, !c.introuvable {
            fiche = MarcheC.fiche(titre: c.titre, explicationLocale: c.explicationLocale, faits: c.faits)
        }
        // Les derniers tours, dans l'ordre. `MarcheC` n'en garde que trois paires : au delà, chaque
        // question renverrait toute la conversation et le coût monterait en carré.
        // L'historique envoyé suit le MÊME filtre que l'affichage : une question posée sur
        // usbmuxd ne doit pas traîner le contexte de .mcp.json, ni à l'écran ni dans la requête.
        // Le bilan se pose APRÈS la question : sans l'écarter d'abord, c'est lui que `dropLast` retirait, et la question partait deux fois.
        let historique: [(rôle: String, texte: String)] = messagesAffichés.filter { $0.bilan != true }.dropLast().compactMap {
            switch $0.auteur {
            case .emm: ("user", $0.texte)
            case .modèle: ("assistant", $0.texte)
            case .vigyl: nil
            }
        }

        // Un fichier ou un dossier : la consigne reçoit en plus ce qu'on attend d'une question
        // d'effacement, et le renvoi à la case de Vigyl plutôt qu'à une commande.
        var complément: String?
        if case .emplacementDisque = carte?.sujet { complément = MarcheC.consigneEffacement }

        do {
            let g = try await MarcheC.répond(question: propre, fiche: fiche, historique: historique,
                                             pièceJointe: jointe?.bloc, complément: complément, attente: duDisque ? MarcheC.attenteDuDisque : MarcheC.délai,
                                             connexion: connexion, clé: secret)
            // Envoyé : la pièce part avec cette question et pas avec la suivante.
            if pièceJointe == jointe { pièceJointe = nil }
            magasin.compte(connexion, entrée: g.jetonsEntrée, sortie: g.jetonsSortie,
                           enCache: g.jetonsEnCache, erreur: false, jetonsRapportés: g.jetonsRapportés)
            pose(MessageConversation(auteur: .modèle, texte: g.phrase, date: Date(),
                                     sujet: carte?.sujet, sujetTitre: carte?.titre,
                                     modèle: g.modèle, jetonsEntrée: g.jetonsEntrée,
                                     jetonsSortie: g.jetonsSortie, jetonsRapportés: g.jetonsRapportés,
                                     injectionSuspecte: g.injection.suspect,
                                     injectionTexte: g.injection.suspect ? g.injection.texte : nil))
        } catch {
            magasin.compte(connexion, entrée: 0, sortie: 0, enCache: 0, erreur: true, jetonsRapportés: false)
            (erreurConversation, erreurDeConnexion) = { ($0.texte, $0.connexion) }(Self.lisible(error, connexion))
        }
    }

    private(set) var sujet: SujetExplicable?
    private(set) var titre: String = ""
    private(set) var faits: [Fait] = []
    /// L'explication locale : le texte du dictionnaire pour un élément d'interface, ou la raison d'être
    /// du capteur pour un objet mesuré. Déterministe, jamais produite par un modèle.
    private(set) var explicationLocale: String?
    private(set) var décision: String?
    var ouvert = false

    private(set) var fil: [CarteDuFil] = []
    static let filMaximum = 30

    private(set) var historique: [SujetExplicable] = []
    /// 20 sujets gardés : de quoi revenir sur une demi heure de travail sans faire du panneau une archive.
    static let historiqueMaximal = 20

    /// « Connecter une API » vient d'être cliqué : la première connexion allumée ouvrira l'assistant.
    var attendUnModèle = false
    /// Une question écrite d'avance par le guide. Le champ la prend et l'efface ; rien ne part sans un geste (D12).
    var questionProposée: String?
    /// « Continuer sans » a été choisi : la fenêtre ne revient plus, le panneau garde le bouton.
    var sansModèle: Bool = UserDefaults.standard.bool(forKey: "assistant.sansModèle") { didSet { UserDefaults.standard.set(sansModèle, forKey: "assistant.sansModèle") } }

    /// Un modèle écrit, dans la conversation ou sur une carte.
    var répondEnCeMoment: Bool { réponseEnCours || fil.contains(where: \.gloseEnCours) }

    func ferme() { ouvert = false }

    func revient(à sujet: SujetExplicable, vigie: Vigie) {
        explique(sujet, vigie: vigie, empile: false)
    }

    /// Résout le sujet depuis ce que Vigyl a mesuré, et ouvre le panneau. Aucun appel réseau, aucun processus.
    func explique(_ sujet: SujetExplicable, vigie: Vigie, empile: Bool = true) {
        self.sujet = sujet
        ouvert = true
        décision = nil
        explicationLocale = nil
        glose = nil
        erreurGlose = nil
        sujetIntrouvable = false
        if empile {
            historique.removeAll { $0 == sujet }
            historique.insert(sujet, at: 0)
            if historique.count > Self.historiqueMaximal { historique.removeLast() }
        }
        switch sujet {
        case .élémentInterface(let clé): résoutInterface(clé)
        case .contrôlePosture(let id): résoutPosture(id, vigie)
        case .persistance(let id): résoutPersistance(id, vigie)
        case .fichierSurface(let chemin): résoutSurface(chemin, vigie)
        case .relevé(let id): résoutRelevé(id, vigie)
        case .rapportClone(let dépôt): résoutRapport(dépôt, vigie)
        case .arrivée(let chemin): résoutArrivée(chemin, vigie)
        case .processus(let pid, let naissance): résoutProcessus(pid, naissance)
        case .applicationRéseau(let i, let ch): résoutApplicationRéseau(i, ch, vigie)
        case .correspondantRéseau(let app, let clé, let ch): résoutCorrespondantRéseau(app, clé, ch, vigie)
        case .colonneNarc(let ch): résoutColonneNarc(ch)
        case .performance: résoutPerformance(vigie)
        case .diagnostic: résoutDiagnostic(vigie)
        case .vérificationAntivirus(let e): résoutVérificationAntivirus(e, vigie)
        case .emplacementDisque(let c): résoutEmplacementDisque(c)
        }
        if empile { poseLaCarte(sujet, vigie) }
    }

    private func poseLaCarte(_ sujet: SujetExplicable, _ vigie: Vigie) {
        // Avant la sortie : redemander le dernier sujet pendant qu'une carte plus ancienne est ouverte doit le montrer.
        carteSélectionnée = nil
        if fil.last?.sujet == sujet { return }
        var carte = CarteDuFil(sujet: sujet, titre: titre, explicationLocale: explicationLocale,
                               décision: décision, faits: faits,
                               gestes: gestesPossibles(pour: sujet, vigie),
                               posée: Date())
        carte.introuvable = sujetIntrouvable
        fil.append(carte)
        if fil.count > Self.filMaximum { fil.removeFirst(fil.count - Self.filMaximum) }

        let corps: String
        if let e = explicationLocale {
            corps = e
        } else if !faits.isEmpty {
            corps = String(localized: "Vigyl n'a pas d'explication écrite pour ce sujet. Voici ce qu'il a mesuré.", comment: "Texte de Vigyl")
        } else {
            corps = String(localized: "Vigyl n'a rien à dire sur ce sujet, et c'est un défaut de revue, pas une réponse.", comment: "Texte de Vigyl")
        }
        pose(MessageConversation(auteur: .vigyl, texte: corps, date: Date(),
                                 sujet: sujet, sujetTitre: titre))
    }

    func rafraîchis(_ identifiantDeCarte: UUID, vigie: Vigie) {
        guard let i = fil.firstIndex(where: { $0.id == identifiantDeCarte }) else { return }
        let ancienne = fil[i]
        // `empile: false` : on rejoue la résolution pour relire les faits, sans poser de carte.
        explique(ancienne.sujet, vigie: vigie, empile: false)
        var neuve = CarteDuFil(sujet: ancienne.sujet, titre: titre,
                               explicationLocale: explicationLocale, décision: décision,
                               faits: faits,
                               gestes: gestesPossibles(pour: ancienne.sujet, vigie),
                               posée: ancienne.posée)
        neuve.id = ancienne.id
        neuve.glose = ancienne.glose
        neuve.introuvable = sujetIntrouvable
        fil[i] = neuve
    }

    /// LES GESTES SONT CALCULÉS ICI, PAR VIGYL, à partir du seul sujet (D75). Aucun modèle n'a
    /// encore parlé quand cette fonction tourne, et c'est le point : un bouton ne peut pas être
    /// inventé par du texte.
    private func gestesPossibles(pour sujet: SujetExplicable, _ vigie: Vigie) -> [GesteDeCarte] {
        switch sujet {
        case .applicationRéseau(let identifiant, _):
            // L'identifiant vide est l'émetteur non nommé : il n'y a rien à bloquer, parce qu'il
            // n'y a pas d'identifiant à donner à l'extension (D26).
            guard !identifiant.isEmpty else { return [] }
            return [.règleNarc(identifiant: identifiant,
                               bloquéeActuellement: vigie.règlesNarc.applicationsBloquées.contains(identifiant))]
        case .diagnostic:
            return (vigie.dernierDiagnostic?.gestes ?? []).map { .diagnostic($0) }
        case .emplacementDisque(let chemin):
            guard let e = Nettoyage.partagé.élément(chemin), e.bloqué == nil else { return [] }
            return [.cocheDeNettoyage(id: e.id)]
        default:
            return []
        }
    }

    // MARK: La marche C, et elle ne part que sur un geste (D72, mode manuel)

    private(set) var glose: Glose?
    private(set) var gloseEnCours = false
    private(set) var erreurGlose: String?

    private var glosesEnCache: [Int: Glose] = [:]

    /// Rien ici ne remplace quoi que ce soit : les faits mesurés restent affichés au dessus, et une
    /// erreur laisse l'écran exactement dans l'état où la marche A l'avait mis (D13).
    func demandeLaGlose(_ magasin: MagasinConnexions, pour carte: UUID) async {
        guard let rang = fil.firstIndex(where: { $0.id == carte }) else { return }
        guard !fil[rang].resteLocal, !fil[rang].gloseEnCours, fil[rang].glose == nil else { return }
        guard !fil[rang].introuvable else {
            fil[rang].erreurGlose = String(localized: "Ce sujet n'est plus dans ce que Vigyl tient en mémoire. Rien n'est envoyé : un modèle ne ferait que broder sur une absence.", comment: "Texte de Vigyl")
            return
        }
        let titre = fil[rang].titre
        let explicationLocale = fil[rang].explicationLocale
        let faits = fil[rang].faits
        fil[rang].erreurGlose = nil
        fil[rang].erreurDeConnexion = false

        /// Retrouve la carte par son identifiant, jamais par son rang : le fil a pu s'allonger,
        /// et une glose posée sur la mauvaise carte serait pire qu'une glose absente.
        func pose(_ modifie: (inout CarteDuFil) -> Void) {
            guard let i = fil.firstIndex(where: { $0.id == carte }) else { return }
            modifie(&fil[i])
        }

        var h = Hasher()
        h.combine(titre)
        for f in faits { h.combine(f) }
        let empreinte = h.finalize()
        if let déjà = glosesEnCache[empreinte] { pose { $0.glose = déjà }; return }

        guard let connexion = magasin.connexionsActives.first else {
            pose { $0.erreurDeConnexion = true; $0.erreurGlose = String(localized: "Aucun modèle d'IA n'est branché. Ajoute le tien, puis active le.", comment: "Texte de Vigyl") }
            return
        }
        guard !magasin.plafondAtteint(connexion) else {
            pose { $0.erreurGlose = String(localized: "Plafond du jour atteint sur « \(connexion.nom) ». Les faits ci-dessus restent affichés : Vigyl ne se tait pas, il arrête seulement de demander.", comment: "Texte de Vigyl") }
            return
        }
        let secret = connexion.besoinDeClé ? (TrousseauIA.clé(pour: connexion.id) ?? "") : ""
        if connexion.besoinDeClé && secret.isEmpty {
            pose { $0.erreurDeConnexion = true; $0.erreurGlose = String(localized: "Cette connexion n'a pas de clé dans le trousseau. Modifie la et saisis la.", comment: "Texte de Vigyl") }
            return
        }

        pose { $0.gloseEnCours = true }
        defer { pose { $0.gloseEnCours = false } }

        do {
            let g = try await MarcheC.glose(titre: titre, explicationLocale: explicationLocale,
                                            faits: faits, connexion: connexion, clé: secret)
            magasin.compte(connexion, entrée: g.jetonsEntrée, sortie: g.jetonsSortie,
                           enCache: g.jetonsEnCache, erreur: false, jetonsRapportés: g.jetonsRapportés)
            glosesEnCache[empreinte] = g
            pose { $0.glose = g }
            // ET la réponse entre dans la conversation persistée, qui est le seul endroit où elle
            // survivra à la fermeture de l'application.
            let sujetDeLaCarte = fil.first(where: { $0.id == carte })?.sujet
            self.pose(MessageConversation(auteur: .modèle, texte: g.phrase, date: Date(),
                                          sujet: sujetDeLaCarte, sujetTitre: titre,
                                          modèle: g.modèle, jetonsEntrée: g.jetonsEntrée,
                                          jetonsSortie: g.jetonsSortie,
                                          jetonsRapportés: g.jetonsRapportés,
                                          injectionSuspecte: g.injection.suspect,
                                          injectionTexte: g.injection.suspect ? g.injection.texte : nil))
        } catch {
            // Un appel raté compte quand même : il a consommé une requête du quota, et un compteur
            // qui n'enregistre que les succès mentirait sur ce qui reste.
            magasin.compte(connexion, entrée: 0, sortie: 0, enCache: 0, erreur: true, jetonsRapportés: false)
            let l = Self.lisible(error, connexion)
            pose { $0.erreurGlose = l.texte; $0.erreurDeConnexion = l.connexion }
        }
    }

    // MARK: Résolution, une par nature de sujet

    private func résoutInterface(_ clé: String) {
        guard let e = DictionnaireInterface.entrée(clé) else {
            titre = clé
            faits = [Fait(clé: String(localized: "Inconnu", comment: "Libelle d'un fait mesure"), valeur: String(localized: "Aucune entrée de dictionnaire pour « \(clé) ». C'est un défaut de revue, pas une réponse.", comment: "Texte de Vigyl"), vérifiable: false)]
            return
        }
        titre = e.titre
        explicationLocale = e.texte
        décision = e.décision
        faits = [Fait(clé: String(localized: "Source", comment: "Libelle d'un fait mesure"), valeur: String(localized: "Dictionnaire livré avec Vigyl, hors ligne. Rien n'est envoyé nulle part.", comment: "Texte de Vigyl"))]
    }

    private func résoutPosture(_ id: String, _ vigie: Vigie) {
        guard let c = vigie.contrôles.first(where: { $0.id == id }) else { return manquant(String(localized: "contrôle de posture", comment: "Texte de Vigyl"), id) }
        titre = c.nom
        explicationLocale = c.pourquoi
        var fp: [Fait] = [
            Fait(clé: String(localized: "Verdict", comment: "Libelle d'un fait mesure"), valeur: c.verdict.texte),
            Fait(clé: String(localized: "Commande", comment: "Libelle d'un fait mesure"), valeur: c.commande),
            Fait(clé: String(localized: "Sortie brute", comment: "Libelle d'un fait mesure"), valeur: c.trace.isEmpty ? String(localized: "aucune", comment: "Sortie brute vide") : c.trace),
            Fait(clé: String(localized: "Rejouable", comment: "Libelle d'un fait mesure"), valeur: String(localized: "Oui, colle la commande dans un terminal et compare.", comment: "Texte de Vigyl")),
        ]
        // Le contrôle porte déjà le panneau des Réglages Système qui le gouverne : on l'expose ici
        // plutôt que de le retrouver par un nom, qui changerait à la prochaine version de macOS.
        if let l = c.lienRéglages {
            fp.append(Fait(clé: String(localized: "Où ça se règle", comment: "Libelle d'un fait mesure"), valeur: String(localized: "Réglages Système", comment: "Texte de Vigyl"),
                           lien: .réglagesSystème(l.absoluteString), vérifiable: false))
        }
        faits = fp
    }

    private func résoutPersistance(_ id: String, _ vigie: Vigie) {
        guard let e = vigie.élémentsShield.first(where: { $0.id == id }) else { return manquant(String(localized: "élément de persistance", comment: "Texte de Vigyl"), id) }
        titre = e.nom
        explicationLocale = String(localized: "Cet élément est dans « \(e.emplacement.nom) ». \(e.emplacement.neutralisation).", comment: "Texte de Vigyl")
        décision = e.emplacement.peutNeutraliser ? "D23" : nil
        var f: [Fait] = [
            Fait(clé: String(localized: "Emplacement", comment: "Libelle d'un fait mesure"), valeur: e.emplacement.nom),
            Fait(clé: String(localized: "Identifiant", comment: "Libelle d'un fait mesure"), valeur: e.id),
            Fait(clé: String(localized: "Ce qu'il lance", comment: "Libelle d'un fait mesure"), valeur: LecturePièceJointe.masqueUneCommande(CodeDonnée.affiché(e.détail))),
            Fait(clé: String(localized: "Vu pour la première fois", comment: "Libelle d'un fait mesure"), valeur: Self.date(e.premièreVue)),
            Fait(clé: String(localized: "Dernière modification", comment: "Libelle d'un fait mesure"), valeur: Self.date(e.dernièreModification)),
            Fait(clé: String(localized: "Empreinte", comment: "Libelle d'un fait mesure"), valeur: String(e.empreinte.prefix(16))),
        ]
        if let (premier, existe) = ProgrammeDéclaré.chemin(dans: e.détail) {
            f.append(Fait(clé: String(localized: "L'exécutable visé existe", comment: "Libelle d'un fait mesure"),
                          valeur: existe ? String(localized: "oui, \(premier)", comment: "L'exécutable existe") : String(localized: "NON, \(premier) est absent", comment: "Texte de Vigyl"),
                          lien: .fichier(premier)))
        }
        if let base = vigie.ligneDeBaseShield {
            f.append(Fait(clé: String(localized: "Connu à la ligne de base", comment: "Libelle d'un fait mesure"), valeur: e.premièreVue > base ? String(localized: "non, apparu après", comment: "Texte de Vigyl") : String(localized: "oui", comment: "Texte de Vigyl")))
        }
        faits = f
    }

    private func résoutSurface(_ chemin: String, _ vigie: Vigie) {
        guard let f = vigie.fichiersSurface.first(where: { $0.chemin == chemin }) else { return manquant(String(localized: "fichier de la surface d'exécution", comment: "Texte de Vigyl"), chemin) }
        titre = (chemin as NSString).lastPathComponent
        explicationLocale = f.famille.pourquoi
        faits = [
            Fait(clé: String(localized: "Famille", comment: "Libelle d'un fait mesure"), valeur: f.famille.nom),
            Fait(clé: String(localized: "Chemin", comment: "Libelle d'un fait mesure"), valeur: Self.court(chemin), lien: .fichier(chemin)),
            Fait(clé: String(localized: "Ce qu'il lance", comment: "Libelle d'un fait mesure"), valeur: LecturePièceJointe.masqueUneCommande(f.description)),
            Fait(clé: String(localized: "Présent sur le disque", comment: "Libelle d'un fait mesure"), valeur: f.empreinte == "absent" ? String(localized: "non, il a disparu", comment: "Texte de Vigyl") : String(localized: "oui", comment: "Texte de Vigyl")),
            Fait(clé: String(localized: "Vu pour la première fois", comment: "Libelle d'un fait mesure"), valeur: Self.date(f.premièreVue)),
            Fait(clé: String(localized: "Dernière modification", comment: "Libelle d'un fait mesure"), valeur: Self.date(f.dernièreModification)),
            Fait(clé: String(localized: "Lu par", comment: "Libelle d'un fait mesure"), valeur: String(localized: "JSONSerialization ou PropertyListSerialization, les décodeurs du système. Le contenu est affiché tel quel, jamais interprété.", comment: "Texte de Vigyl")),
        ]
    }

    private func résoutRelevé(_ id: UUID, _ vigie: Vigie) {
        // Le journal de bord d'abord : il remonte 30 jours, les derniers relevés environ 80 minutes.
        guard let r = vigie.journalDeBord.first(where: { $0.id == id }) ?? vigie.derniersRelevés.first(where: { $0.id == id }) else { return manquant("relevé", id.uuidString) }
        titre = "\(r.capteur.nom), \(r.niveau.nom.lowercased())"
        explicationLocale = r.trace
        faits = [
            Fait(clé: String(localized: "Date", comment: "Libelle d'un fait mesure"), valeur: Self.date(r.date)),
            Fait(clé: String(localized: "Capteur", comment: "Libelle d'un fait mesure"), valeur: r.capteur.nom),
            Fait(clé: String(localized: "Niveau", comment: "Libelle d'un fait mesure"), valeur: "\(r.niveau.rawValue), \(r.niveau.nom)"),
            Fait(clé: String(localized: "Sujet", comment: "Libelle d'un fait mesure"), valeur: r.sujet.texte),
            Fait(clé: String(localized: "App au premier plan", comment: "Libelle d'un fait mesure"), valeur: r.intention.appAuPremierPlan ?? String(localized: "inconnue", comment: "Application au premier plan non mesurée")),
            Fait(clé: String(localized: "Inactivité à cet instant", comment: "Libelle d'un fait mesure"), valeur: r.intention.secondesDepuisDernièreEntrée.map { String(localized: "\(Int($0)) s depuis ta dernière frappe", comment: "Texte de Vigyl") } ?? String(localized: "non mesurée", comment: "Texte de Vigyl")),
            Fait(clé: String(localized: "Empreinte précédente", comment: "Libelle d'un fait mesure"), valeur: String(r.empreintePrécédente.prefix(16))),
        ]
    }

    /// CE QUI PREND DE LA PLACE, ET CE QUE C'EST. Les faits disent ce que Vigyl voit sans ouvrir un
    /// seul fichier : la mesure de Ménage, les NOMS du premier niveau (c'est souvent eux qui disent
    /// à quoi sert un dossier : « api », « bin », « logs »), les plus gros fichiers, et l'application
    /// installée qui porte le même nom. Le modèle s'en sert pour nommer l'outil ; il ne lit rien.
    private func résoutEmplacementDisque(_ chemin: String) {
        let fm = FileManager.default
        guard fm.fileExists(atPath: chemin) else { return manquant(String(localized: "emplacement du disque", comment: "Texte de Vigyl"), chemin) }
        let nom = (chemin as NSString).lastPathComponent
        let mesure = Ménage.partagé.mesures.first { $0.emplacement.id == chemin }
        let nettoyage = Nettoyage.partagé.élément(chemin)
        titre = nettoyage?.titre ?? mesure?.emplacement.nom ?? nom
        explicationLocale = nettoyage.map {
            $0.raison + " " + String(localized: "Si tu le coches, il part à la corbeille : tu peux le remettre tant que tu ne l'as pas vidée.", comment: "Fiche d'un élément de Nettoyer")
        } ?? mesure?.emplacement.explication
        var f: [Fait] = [
            Fait(clé: String(localized: "Emplacement", comment: "Libelle d'un fait mesure"), valeur: Self.court(chemin), lien: .fichier(chemin)),
        ]
        if let m = mesure {
            f.append(Fait(clé: String(localized: "Taille sur le disque", comment: "Libelle d'un fait mesure"), valeur: Octets.lisible(Int(clamping: m.octets))))
            f.append(Fait(clé: String(localized: "Fichiers", comment: "Libelle d'un fait mesure"), valeur: Nombre.lisible(m.fichiers)))
        } else if let e = nettoyage {
            f.append(Fait(clé: String(localized: "Taille sur le disque", comment: "Libelle d'un fait mesure"), valeur: Octets.lisible(Int(clamping: e.octets))))
        } else if let e = Ménage.partagé.mesures.lazy.flatMap(\.enfants).first(where: { $0.chemin == chemin }) {
            // Un sous dossier de « Où est ta place ».
            f.append(Fait(clé: String(localized: "Taille sur le disque", comment: "Libelle d'un fait mesure"), valeur: Octets.lisible(Int(clamping: e.octets))))
            if let d = e.écrit { f.append(Fait(clé: String(localized: "Dernière écriture", comment: "Libelle d'un fait mesure"), valeur: Self.date(d))) }
        } else if let a = Ménage.partagé.applications.first(where: { $0.id == chemin }), let o = a.octets {
            f.append(Fait(clé: String(localized: "Taille sur le disque", comment: "Libelle d'un fait mesure"), valeur: Octets.lisible(Int(clamping: o))))
            if let d = a.ouverte { f.append(Fait(clé: String(localized: "Ouvert pour la dernière fois", comment: "Libelle d'un fait mesure"), valeur: Self.date(d))) }
        }
        // LA NATURE ET LES DATES. Lues sur la fiche du fichier, jamais dans son contenu. Pour un
        // DOSSIER, aucune taille : macOS donne alors celle de sa fiche, quelques centaines d'octets,
        // et le modèle la prenait pour le poids du dossier (défaut trouvé le 23 décembre 2026).
        if let v = try? URL(fileURLWithPath: chemin).resourceValues(forKeys: [.isDirectoryKey, .localizedTypeDescriptionKey, .totalFileAllocatedSizeKey, .contentModificationDateKey]) {
            if v.isDirectory != true {
                if mesure == nil, nettoyage == nil, let t = v.totalFileAllocatedSize {
                    f.append(Fait(clé: String(localized: "Taille sur le disque", comment: "Libelle d'un fait mesure"), valeur: Octets.lisible(t)))
                }
                if let n = v.localizedTypeDescription { f.append(Fait(clé: String(localized: "Nature", comment: "Libelle d'un fait mesure"), valeur: n)) }
                if let o = AnalyseDeNettoyage.dernièreOuverture(chemin) {
                    f.append(Fait(clé: String(localized: "Ouvert pour la dernière fois", comment: "Libelle d'un fait mesure"), valeur: Self.date(o)))
                }
            }
            if let d = nettoyage?.dernièreÉcriture ?? (v.isDirectory == true ? nil : v.contentModificationDate) {
                f.append(Fait(clé: String(localized: "Dernière écriture", comment: "Libelle d'un fait mesure"), valeur: Self.date(d)))
            }
        }
        if let e = nettoyage {
            f.append(Fait(clé: String(localized: "Pourquoi Nettoyer le propose", comment: "Libelle d'un fait mesure"), valeur: e.raison))
            f.append(Fait(clé: String(localized: "L'avis de Vigyl", comment: "Libelle d'un fait mesure"), valeur: e.avis.titre + ". " + e.avis.explication))
            if let id = e.identifiant { f.append(Fait(clé: String(localized: "Identifiant de l'app", comment: "Libelle d'un fait mesure"), valeur: id)) }
            // 8 chemins au plus : une fiche se lit, et la liste entière est dans la page.
            if e.chemins.count > 1 {
                f.append(Fait(clé: String(localized: "Tous ses emplacements", comment: "Libelle d'un fait mesure"),
                              valeur: e.chemins.prefix(8).map { "\($0.court) (\(Octets.lisible(Int(clamping: $0.octets))))" }.joined(separator: ", ")
                                + (e.chemins.count > 8 ? String(localized: ", et \(e.chemins.count - 8) autres", comment: "Texte de Vigyl") : "")))
            }
            let gros = e.chemins.flatMap(\.gros).sorted { $0.octets > $1.octets }.prefix(5)
            if !gros.isEmpty {
                f.append(Fait(clé: String(localized: "Ses plus gros fichiers", comment: "Libelle d'un fait mesure"),
                              valeur: gros.map { "\($0.nom) (\(Octets.lisible(Int(clamping: $0.octets))))" }.joined(separator: ", ")))
            }
        }
        // Les noms du premier niveau : 20 au plus, les dossiers marqués d'une barre. Les cachés
        // comptent : un dossier de configuration commence souvent par un point.
        do {
            let noms = try fm.contentsOfDirectory(atPath: chemin).sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
            let marqués = noms.prefix(20).map { n -> String in
                var d: ObjCBool = false
                fm.fileExists(atPath: (chemin as NSString).appendingPathComponent(n), isDirectory: &d)
                return d.boolValue ? n + "/" : n
            }
            if !noms.isEmpty {
                f.append(Fait(clé: String(localized: "Ce qu'il contient au premier niveau", comment: "Libelle d'un fait mesure"),
                              valeur: marqués.joined(separator: ", ") + (noms.count > 20 ? String(localized: ", et \(noms.count - 20) autres", comment: "Texte de Vigyl") : "")))
            }
        } catch let e as NSError where e.code == NSFileReadNoPermissionError {
            f.append(Fait(clé: String(localized: "Ce qu'il contient au premier niveau", comment: "Libelle d'un fait mesure"), valeur: String(localized: "macOS refuse à Vigyl de le lister", comment: "Texte de Vigyl")))
        } catch {
            // Un fichier, pas un dossier : rien à lister.
        }
        if nettoyage == nil, let m = mesure, !m.gros.isEmpty {
            f.append(Fait(clé: String(localized: "Ses plus gros fichiers", comment: "Libelle d'un fait mesure"),
                          valeur: m.gros.sorted { $0.octets > $1.octets }.prefix(5).map { "\(($0.chemin as NSString).lastPathComponent) (\(Octets.lisible(Int(clamping: $0.octets))))" }.joined(separator: ", ")))
        }
        // L'application du même nom, s'il y en a une : ~/pinokio et /Applications/Pinokio.app.
        let base = nom.trimmingCharacters(in: CharacterSet(charactersIn: ".")).lowercased()
        if base.count >= 3, let apps = try? fm.contentsOfDirectory(atPath: "/Applications"),
           let app = apps.first(where: { $0.lowercased().hasSuffix(".app") && $0.lowercased().dropLast(4).replacingOccurrences(of: " ", with: "").contains(base.replacingOccurrences(of: " ", with: "")) }) {
            // `try?` admis : /Applications illisible laisse simplement le fait absent.
            let paquet = Bundle(path: "/Applications/" + app)
            f.append(Fait(clé: String(localized: "Application installée du même nom", comment: "Libelle d'un fait mesure"),
                          valeur: "/Applications/\(app)" + (paquet?.bundleIdentifier.map { ", \($0)" } ?? ""),
                          lien: .fichier("/Applications/" + app)))
        }
        faits = f
    }

    private func résoutRapport(_ dépôt: String, _ vigie: Vigie) {
        guard let r = vigie.rapportsClone.first(where: { $0.dépôt == dépôt }) else { return manquant(String(localized: "rapport après clone", comment: "Texte de Vigyl"), dépôt) }
        titre = (dépôt as NSString).lastPathComponent
        explicationLocale = String(localized: "Tu viens de cloner ce dépôt, c'est ton geste. Ce qui compte est ce qu'il contient et qui s'exécutera à l'ouverture, avant que tu aies lu une ligne.", comment: "Texte de Vigyl")
        décision = "D8"
        var f: [Fait] = [
            Fait(clé: String(localized: "Dépôt", comment: "Libelle d'un fait mesure"), valeur: Self.court(dépôt), lien: .fichier(dépôt)),
            Fait(clé: String(localized: "Rapporté le", comment: "Libelle d'un fait mesure"), valeur: Self.date(r.date)),
            Fait(clé: String(localized: "Fichiers qui s'exécutent", comment: "Libelle d'un fait mesure"), valeur: r.fichiers.isEmpty ? String(localized: "aucun, à la profondeur parcourue", comment: "Texte de Vigyl") : "\(r.fichiers.count)"),
        ]
        for fichier in r.fichiers {
            f.append(Fait(clé: fichier.chemin.replacingOccurrences(of: dépôt + "/", with: ""),
                          valeur: fichier.description,
                          lien: .fichier(fichier.chemin)))
        }
        faits = f
    }

    private func résoutVérificationAntivirus(_ empreinte: String, _ vigie: Vigie) {
        guard let v = vigie.vérificationsFaites.first(where: { $0.empreinte == empreinte }) else {
            return manquant(String(localized: "fichier vérifié", comment: "Texte de Vigyl"), String(empreinte.prefix(12)))
        }
        titre = v.nom
        explicationLocale = v.reconnu
            ? String(localized: "Au moins une base antivirus reconnaît ce fichier comme dangereux. Ne l'ouvre pas et ne le décompresse pas. Le mettre à la corbeille est sans risque. Les noms de menace ci-dessous disent de quelle famille il s'agit.", comment: "Texte de Vigyl")
            : String(localized: "Aucune des bases interrogées ne reconnaît ce fichier. Ce n'est pas une preuve qu'il est sûr : un fichier tout neuf n'est connu de personne. Sa signature et sa provenance comptent autant.", comment: "Texte de Vigyl")
        var f: [Fait] = [
            Fait(clé: String(localized: "Fichier", comment: "Libelle d'un fait mesure"), valeur: Self.court(v.chemin), lien: .fichier(v.chemin)),
            Fait(clé: "SHA-256", valeur: v.empreinte, lien: .page("https://www.virustotal.com/gui/file/\(v.empreinte)")),
            Fait(clé: String(localized: "Vérifié le", comment: "Libelle d'un fait mesure"), valeur: Self.date(v.date)),
        ]
        for r in v.réponses {
            f.append(Fait(clé: r.service.nom, valeur: Vigie.bilan(r)))
        }
        for s in v.sautés {
            f.append(Fait(clé: String(localized: "Pas interrogé", comment: "Libelle d'un fait mesure"), valeur: s))
        }
        if let a = vigie.arrivées.first(where: { $0.chemin == v.chemin }) {
            f.append(Fait(clé: String(localized: "Nature", comment: "Libelle d'un fait mesure"), valeur: a.nature.texte))
            f.append(Fait(clé: String(localized: "Taille", comment: "Libelle d'un fait mesure"), valeur: Octets.lisible(a.taille)))
            if let agent = a.téléchargéPar { f.append(Fait(clé: String(localized: "Téléchargé par", comment: "Libelle d'un fait mesure"), valeur: agent)) }
            if let t = a.teamID { f.append(Fait(clé: String(localized: "Team ID", comment: "Libelle d'un fait mesure"), valeur: t)) }
            if let s = a.signature { f.append(Fait(clé: String(localized: "Signature", comment: "Libelle d'un fait mesure"), valeur: CodeDonnée.affiché(s))) }
        }
        faits = f
    }

    private func résoutArrivée(_ chemin: String, _ vigie: Vigie) {
        guard let a = vigie.arrivées.first(where: { $0.chemin == chemin }) else { return manquant(String(localized: "fichier entré", comment: "Texte de Vigyl"), chemin) }
        titre = a.nom
        explicationLocale = a.venuDuRéseau
            ? String(localized: "Ce fichier vient du réseau : macOS lui a posé l'attribut com.apple.quarantine, qui garde le nom de l'app qui l'a téléchargé. C'est le marqueur le plus fiable de ce qui entre, et il se lit sans aucun privilège.", comment: "Texte de Vigyl")
            : String(localized: "Ce fichier n'a pas d'attribut de quarantaine : il n'est pas venu du réseau, ou il a été créé sur place.", comment: "Texte de Vigyl")
        var f: [Fait] = [
            Fait(clé: String(localized: "Nature", comment: "Libelle d'un fait mesure"), valeur: a.nature.texte),
            Fait(clé: String(localized: "Chemin", comment: "Libelle d'un fait mesure"), valeur: Self.court(a.chemin), lien: .fichier(a.chemin)),
            Fait(clé: String(localized: "Taille", comment: "Libelle d'un fait mesure"), valeur: Octets.lisible(a.taille)),
            Fait(clé: String(localized: "Date du fichier", comment: "Libelle d'un fait mesure"), valeur: Self.date(a.dateFichier)),
            Fait(clé: String(localized: "Venu du réseau", comment: "Libelle d'un fait mesure"), valeur: a.venuDuRéseau ? String(localized: "oui", comment: "Texte de Vigyl") : String(localized: "non", comment: "Texte de Vigyl")),
        ]
        if let agent = a.téléchargéPar { f.append(Fait(clé: String(localized: "Téléchargé par", comment: "Libelle d'un fait mesure"), valeur: agent)) }
        if !a.quarantaine.isEmpty { f.append(Fait(clé: String(localized: "Attribut brut", comment: "Libelle d'un fait mesure"), valeur: a.quarantaine)) }
        if let t = a.teamID { f.append(Fait(clé: String(localized: "Team ID", comment: "Libelle d'un fait mesure"), valeur: t)) }
        if let s = a.signature { f.append(Fait(clé: String(localized: "Signature", comment: "Libelle d'un fait mesure"), valeur: CodeDonnée.affiché(s))) }
        if let v = vigie.vérificationsFaites.first(where: { $0.chemin == a.chemin }) {
            for r in v.réponses { f.append(Fait(clé: r.service.nom, valeur: Vigie.bilan(r))) }
        }
        if a.nature.exécutable {
            f.append(Fait(clé: String(localized: "Ce que la signature ne prouve pas", comment: "Libelle d'un fait mesure"),
                          valeur: String(localized: "Plus de la moitié des logiciels malveillants pour Mac sont signés, un cinquième avec un certificat Apple valide. Une signature dit qui a signé, jamais si le fichier est sain.", comment: "Texte de Vigyl"),
                          vérifiable: false))
        }
        faits = f
    }

    /// La fiche porte ce que Vigyl a MESURÉ : l'instant, la dernière heure de WindowServer (médiane et
    /// pire, pour que le modèle sache ce qui est habituel sur CE Mac), et la dernière photo des
    /// programmes lourds. Aucun seuil n'y est affirmé : Vigyl n'en a pas encore appris.
    private func résoutPerformance(_ vigie: Vigie) {
        titre = String(localized: "La fluidité du Mac", comment: "Titre d'une fiche de l'assistant")
        let heure = vigie.relevésPerformance
        guard let r = heure.last else {
            explicationLocale = String(localized: "Aucun relevé encore : Vigyl relève toutes les 10 secondes, reviens dans un instant.", comment: "Texte de Vigyl")
            faits = []
            return
        }
        func pc(_ v: Double?) -> String { v.map { "\(Int($0.rounded())) %" } ?? "?" }
        let ws = heure.compactMap(\.windowServerCPU).sorted()
        let médiane = ws.isEmpty ? nil : ws[ws.count / 2]
        let pire = ws.last
        let secondes = Int(r.date.timeIntervalSince(heure.first?.date ?? r.date).rounded())
        let étendue = secondes < 120
            ? String(localized: "\(secondes) s, \(ws.count) relevés", comment: "Étendue d'une médiane courte")
            : String(localized: "\(secondes / 60) min", comment: "Étendue d'une médiane")
        var f: [Fait] = [
            Fait(clé: String(localized: "WindowServer maintenant", comment: "Libelle d'un fait mesure"), valeur: pc(r.windowServerCPU)
                 + (r.windowServerMémoire.map { ", " + Octets.mémoire($0) } ?? "")),
            Fait(clé: String(localized: "WindowServer sur \(étendue)", comment: "Libelle d'un fait mesure"),
                 valeur: String(localized: "médiane \(pc(médiane)), pire \(pc(pire))", comment: "Texte de Vigyl")),
            Fait(clé: String(localized: "Processeur entier", comment: "Libelle d'un fait mesure"),
                 valeur: pc(r.cpuOccupé) + (r.charge.map { ", " + String(localized: "charge \($0.formatted(.number.precision(.fractionLength(1)).locale(Langue.locale))) pour \(SignauxPerformance.cœurs) cœurs", comment: "Tuile Performance") } ?? "")),
            Fait(clé: String(localized: "Mémoire", comment: "Tuile Performance"),
                 valeur: [String(localized: "pression \(r.pression.map(String.init) ?? "?") (1 normal, 2 avertissement, 4 critique)", comment: "Texte de Vigyl"),
                          r.compressé.map { String(localized: "\(Octets.mémoire(Int(clamping: $0))) compressés", comment: "Tuile Performance") },
                          r.swapUtilisé.map { String(localized: "swap \(Octets.mémoire(Int(clamping: $0)))", comment: "Tuile Performance") },
                          SignauxPerformance.mémoireTotale > 0 ? String(localized: "\(Octets.mémoire(Int(clamping: SignauxPerformance.mémoireTotale))) installés", comment: "Texte de Vigyl") : nil]
                    .compactMap { $0 }.joined(separator: ", ")),
            Fait(clé: String(localized: "Chaleur", comment: "Tuile Performance"),
                 valeur: String(localized: "état thermique \(r.thermique) (0 nominal, 3 critique)", comment: "Texte de Vigyl")),
        ]
        if let p = vigie.périodesDuDémarrage {
            let heure = RésuméDePériode.de(vigie.relevésPerformance)
            func trois(_ v: (RésuméDePériode) -> String?) -> String {
                [p.avant, p.aprèsDémarrage, heure].map { $0.flatMap(v) ?? "?" }.joined(separator: " / ")
            }
            f.append(Fait(clé: String(localized: "Démarrage du Mac", comment: "Libelle d'un fait mesure"),
                          valeur: String(localized: "le \(Self.date(p.démarrage)), allumé depuis \(Int(Date().timeIntervalSince(p.démarrage) / 3600)) h", comment: "Texte de Vigyl")))
            f.append(Fait(clé: String(localized: "WindowServer médian : 24 h avant le démarrage / 2 h après / dernière heure", comment: "Libelle d'un fait mesure"),
                          valeur: trois { $0.windowServer.map { "\(Int($0.rounded())) %" } }))
            f.append(Fait(clé: String(localized: "Mémoire de WindowServer médiane : 24 h avant / 2 h après / dernière heure", comment: "Libelle d'un fait mesure"),
                          valeur: trois { $0.windowServerMémoire.map { Octets.mémoire($0) } }))
            f.append(Fait(clé: String(localized: "Mémoire compressée médiane : 24 h avant / 2 h après / dernière heure", comment: "Libelle d'un fait mesure"),
                          valeur: trois { $0.compressé.map { Octets.mémoire(Int(clamping: $0)) } }))
        }
        if let photo = vigie.dernièrePhoto {
            let quand = Self.date(photo.date)
            f.append(Fait(clé: String(localized: "Plus lourds en processeur, \(quand)", comment: "Libelle d'un fait mesure"),
                          valeur: photo.parProcesseur.prefix(6).map { "\($0.nom) \(Int($0.cpu.rounded())) %" }.joined(separator: ", ")))
            f.append(Fait(clé: String(localized: "Plus lourds en mémoire, \(quand)", comment: "Libelle d'un fait mesure"),
                          valeur: photo.parMémoire.prefix(6).map { "\($0.nom) \(Octets.mémoire($0.mémoire))" }.joined(separator: ", ")))
            if !photo.rapports.isEmpty {
                f.append(Fait(clé: String(localized: "Rapports de macOS, 10 min avant", comment: "Libelle d'un fait mesure"),
                              valeur: photo.rapports.prefix(5).joined(separator: ", ")))
            }
        }
        if let m = vigie.momentsMarqués.first {
            let contexte = m.relevé.map { r in
                String(localized: "WindowServer \(pc(r.windowServerCPU)), processeur \(pc(r.cpuOccupé))", comment: "Texte de Vigyl") + " ; "
            } ?? ""
            // La mémoire part aussi : le 14 novembre, le suspect de 9 h 35 n'était que là.
            if m.id != vigie.momentÀExpliquer?.id {
                f.append(Fait(clé: String(localized: "Dernier ralentissement marqué à la main, \(Self.date(m.date))", comment: "Libelle d'un fait mesure"),
                              valeur: contexte + m.parProcesseur.prefix(5).map { "\($0.nom) \(Int($0.cpu.rounded())) %" }.joined(separator: ", ")
                                + " ; " + String(localized: "mémoire : ", comment: "Texte de Vigyl")
                                + m.parMémoire.prefix(5).map { "\($0.nom) \(Octets.mémoire($0.mémoire))" }.joined(separator: ", ")))
            }
        }
        f.append(Fait(clé: String(localized: "Ralentissements marqués à la main", comment: "Libelle d'un fait mesure"),
                      valeur: "\(vigie.momentsMarqués.count)"))
        if let m = vigie.momentÀExpliquer {
            let marqué = vigie.momentsMarqués.contains { $0.id == m.id }
            let quand = Self.date(m.date)
            titre = marqué
                ? String(localized: "Le ralentissement du \(quand)", comment: "Titre d'une fiche de l'assistant")
                : String(localized: "Ce qui pesait le \(quand)", comment: "Titre d'une fiche de l'assistant")
            var g: [Fait] = []
            if let r = m.relevé {
                g.append(Fait(clé: String(localized: "Le Mac sur 10 s, \(quand)", comment: "Libelle d'un fait mesure"),
                              valeur: [String(localized: "WindowServer \(pc(r.windowServerCPU))", comment: "Texte de Vigyl"),
                                       String(localized: "processeur \(pc(r.cpuOccupé))", comment: "Texte de Vigyl"),
                                       r.charge.map { String(localized: "charge \($0.formatted(.number.precision(.fractionLength(1)).locale(Langue.locale))) pour \(SignauxPerformance.cœurs) cœurs", comment: "Tuile Performance") },
                                       String(localized: "pression mémoire \(r.pression.map(String.init) ?? "?") (1 normal, 2 avertissement, 4 critique)", comment: "Texte de Vigyl"),
                                       r.swapUtilisé.map { String(localized: "swap \(Octets.mémoire(Int(clamping: $0)))", comment: "Tuile Performance") },
                                       String(localized: "état thermique \(r.thermique) (0 nominal, 3 critique)", comment: "Texte de Vigyl")]
                                .compactMap { $0 }.joined(separator: ", ")))
            }
            g.append(Fait(clé: String(localized: "Plus lourds en processeur, \(quand)", comment: "Libelle d'un fait mesure"),
                          valeur: m.parProcesseur.map { "\($0.nom) \(Int($0.cpu.rounded())) %" }.joined(separator: ", ")))
            g.append(Fait(clé: String(localized: "Plus lourds en mémoire, \(quand)", comment: "Libelle d'un fait mesure"),
                          valeur: m.parMémoire.map { "\($0.nom) \(Octets.mémoire($0.mémoire))" }.joined(separator: ", ")))
            if !m.rapports.isEmpty {
                g.append(Fait(clé: String(localized: "Rapports de macOS dans les 10 min avant, \(quand)", comment: "Libelle d'un fait mesure"),
                              valeur: m.rapports.prefix(8).joined(separator: ", ")))
            }
            f.insert(contentsOf: g, at: 0)
        }
        faits = f
        explicationLocale = vigie.momentÀExpliquer != nil
            ? String(localized: "Les premiers chiffres sont ceux du moment que tu as choisi, les suivants ceux de maintenant. Demande au modèle ce qui faisait ramer ton Mac à ce moment là, en regardant la mémoire autant que le processeur, et ce qu'il faudrait essayer, dans l'ordre.", comment: "Texte de Vigyl")
            : String(localized: "WindowServer dessine toutes les fenêtres : quand il sature, déplacer une fenêtre saccade. La médiane de l'heure dit ce qui est habituel sur ton Mac, le pire dit jusqu'où il monte. Demande au modèle ce qui peut faire ramer, et ce qu'il faudrait essayer, dans l'ordre.", comment: "Texte de Vigyl")
    }

    /// LE DIAGNOSTIC DE L'ACCUEIL. Les faits et le verdict viennent de `Vigie.dernierDiagnostic`,
    /// mesuré juste avant l'ouverture de la carte. Le verdict est écrit ici, sans modèle (D13) :
    /// le bouton de l'accueil répond même quand aucune IA n'est branchée.
    private func résoutDiagnostic(_ vigie: Vigie) {
        titre = String(localized: "Ce qui se passe sur ton Mac", comment: "Titre d'une fiche de l'assistant")
        guard let d = vigie.dernierDiagnostic else {
            explicationLocale = String(localized: "Vigyl est en train de mesurer. Reviens dans un instant.", comment: "Texte de Vigyl")
            faits = []
            return
        }
        func o(_ v: UInt64) -> String { Octets.mémoire(Int(clamping: v)) }
        let niveau: String = switch d.pressionNiveau {
        case 2: String(localized: "en avertissement", comment: "Niveau de pression mémoire de macOS")
        case 4: String(localized: "critique", comment: "Niveau de pression mémoire de macOS")
        default: String(localized: "normale", comment: "Niveau de pression mémoire de macOS")
        }

        // LE VERDICT, du plus urgent au moins urgent, une phrase par constat.
        var v: [String] = []
        if let première = d.alertes.first {
            v.append(d.alertes.count == 1
                ? String(localized: "Le plus urgent : une alerte grave attend sur l'accueil, « \(première) ». Lis sa carte rouge et suis son « Que faire » avant tout le reste.", comment: "Verdict du diagnostic")
                : String(localized: "Le plus urgent : \(d.alertes.count) alertes graves attendent sur l'accueil, la première est « \(première) ». Lis leurs cartes rouges et suis leur « Que faire » avant tout le reste.", comment: "Verdict du diagnostic"))
        }
        if d.mémoireManque {
            v.append(String(localized: "La mémoire manque : macOS la dit \(niveau), pression à \(d.pressionPourCent.map { "\($0) %" } ?? "?"), et il ne reste que \(d.disponible.map(o) ?? "?") disponibles. Quitter une des applications les plus lourdes, proposées ci-dessous, est ce qui aide vraiment.", comment: "Verdict du diagnostic"))
        }
        if let p = d.programmeQuiPrendLeProcesseur {
            v.append(String(localized: "\(p.nom) occupe le processeur à \(Int(p.cpu.rounded())) %. S'il ne travaille pas pour toi en ce moment, le quitter rend le Mac plus vif.", comment: "Verdict du diagnostic"))
        }
        if d.affichageSature, let ws = d.relevé?.windowServerCPU {
            v.append(String(localized: "L'affichage sature : WindowServer, qui dessine toutes les fenêtres, est à \(Int(ws.rounded())) %, contre \(d.médianeWindowServer.map { "\(Int($0.rounded())) %" } ?? "?") d'habitude sur ce Mac. Les fenêtres peuvent saccader.", comment: "Verdict du diagnostic"))
        }
        if d.chaud {
            v.append(String(localized: "Le Mac chauffe : macOS ralentit lui-même le processeur pour refroidir.", comment: "Verdict du diagnostic"))
        }
        if let s = d.simulateurs {
            v.append(String(localized: "Des iPhone simulés sont encore allumés et prennent \(o(s.octets)).", comment: "Verdict du diagnostic"))
        }
        if d.rienNeCloche {
            v.insert(String(localized: "Rien ne cloche dans ce que Vigyl mesure en ce moment : aucune alerte grave, assez de mémoire (\(d.disponible.map(o) ?? "?") disponibles), aucun programme qui accapare le processeur, un affichage normal.", comment: "Verdict du diagnostic"), at: 0)
        }
        if d.swapImportant, let sw = d.swap {
            v.append(String(localized: "\(o(sw)) de mémoire sont partis sur le disque plus tôt (le « swap »). Ce n'est pas urgent ; seul un redémarrage les vide.", comment: "Verdict du diagnostic"))
        }
        if d.àDécider > 0 {
            v.append(d.àDécider == 1
                ? String(localized: "Un changement attend aussi ton avis sur l'accueil, sans urgence.", comment: "Verdict du diagnostic")
                : String(localized: "\(d.àDécider) changements attendent aussi ton avis sur l'accueil, sans urgence.", comment: "Verdict du diagnostic"))
        }
        if !d.rienNeCloche {
            v.append(String(localized: "Pour une marche à suivre pas à pas, demande à l'IA juste en dessous.", comment: "Verdict du diagnostic"))
        }
        explicationLocale = v.joined(separator: "\n\n")

        var f: [Fait] = []
        if let e = d.effetDuDernierGeste {
            f.append(Fait(clé: String(localized: "Ce que ton dernier geste a changé", comment: "Libelle d'un fait mesure"), valeur: e))
        }
        f.append(Fait(clé: String(localized: "Alertes graves en attente", comment: "Libelle d'un fait mesure"),
                      valeur: d.alertes.isEmpty ? String(localized: "aucune", comment: "Aucune alerte") : "\(d.alertes.count) : " + d.alertes.prefix(3).joined(separator: " ; ")))
        f.append(Fait(clé: String(localized: "Changements qui attendent ton avis", comment: "Libelle d'un fait mesure"), valeur: "\(d.àDécider)"))
        if let c = d.composition {
            let utilisée = c.programmes + c.système + c.compressée
            f.append(Fait(clé: String(localized: "Mémoire", comment: "Tuile Performance"),
                          valeur: String(localized: "\(Int((Double(utilisée) / Double(max(c.total, 1)) * 100).rounded())) % utilisée, pression \(d.pressionPourCent.map { "\($0) %" } ?? "?") (\(niveau)), \(o(c.libre + c.cache)) disponibles sur \(o(c.total))", comment: "Fait du diagnostic")))
        }
        if let sw = d.swap {
            f.append(Fait(clé: String(localized: "Swap", comment: "Libelle d'un fait mesure"), valeur: o(sw)))
        }
        let lourds = d.groupes.filter { $0.famille != .macOS }.prefix(5)
        if !lourds.isEmpty {
            f.append(Fait(clé: String(localized: "Les applications les plus lourdes en mémoire", comment: "Libelle d'un fait mesure"),
                          valeur: lourds.map { "\($0.nom) \(o($0.octets))" }.joined(separator: ", ")))
        }
        if let r = d.relevé {
            f.append(Fait(clé: String(localized: "Processeur entier", comment: "Libelle d'un fait mesure"),
                          valeur: (r.cpuOccupé.map { "\(Int($0.rounded())) %" } ?? "?")
                            + (r.charge.map { ", " + String(localized: "charge \($0.formatted(.number.precision(.fractionLength(1)).locale(Langue.locale))) pour \(SignauxPerformance.cœurs) cœurs", comment: "Tuile Performance") } ?? "")))
        }
        if !d.parProcesseur.isEmpty {
            f.append(Fait(clé: String(localized: "Plus lourds en processeur", comment: "Libelle d'un fait mesure"),
                          valeur: d.parProcesseur.prefix(5).map { "\($0.nom) \(Int($0.cpu.rounded())) %" }.joined(separator: ", ")))
        }
        if let ws = d.relevé?.windowServerCPU {
            f.append(Fait(clé: String(localized: "Affichage (WindowServer)", comment: "Libelle d'un fait mesure"),
                          valeur: String(localized: "\(Int(ws.rounded())) % maintenant, \(d.médianeWindowServer.map { "\(Int($0.rounded())) %" } ?? "?") d'habitude sur la dernière heure", comment: "Fait du diagnostic")))
        }
        if let t = d.relevé?.thermique {
            f.append(Fait(clé: String(localized: "Chaleur", comment: "Tuile Performance"),
                          valeur: String(localized: "état thermique \(t) (0 nominal, 3 critique)", comment: "Texte de Vigyl")))
        }
        let boutons = d.gestes.map { GesteDeCarte.diagnostic($0).titre }
        f.append(Fait(clé: String(localized: "Boutons que Vigyl propose sous cette fiche", comment: "Libelle d'un fait mesure"),
                      valeur: boutons.isEmpty ? String(localized: "aucun", comment: "Aucun bouton") : boutons.joined(separator: ", ")))
        faits = f
    }

    /// Un processus se résout en le RELISANT au moment de la question, jamais depuis une liste en
    /// mémoire : entre l'affichage et le clic droit, il a pu mourir, et un PID mort qu'on présente
    /// comme vivant est un mensonge. La date de naissance distingue un PID réemployé.
    private func résoutProcessus(_ pid: Int32, _ naissance: Double) {
        let table = Processus.tous(avecArguments: false)
        guard let vu = table.first(where: { $0.pid == pid }) else {
            titre = String(localized: "Processus terminé", comment: "Texte de Vigyl")
            faits = [Fait(clé: String(localized: "PID \(pid)", comment: "Libelle d'un fait mesure"), valeur: String(localized: "Ce processus n'existe plus. C'est une information : il est mort entre l'affichage et ta question.", comment: "Texte de Vigyl"))]
            return
        }
        guard abs(vu.naissance.timeIntervalSince1970 - naissance) < 2 else {
            titre = String(localized: "PID réemployé", comment: "Texte de Vigyl")
            faits = [Fait(clé: String(localized: "PID \(pid)", comment: "Libelle d'un fait mesure"), valeur: String(localized: "Ce PID appartient maintenant à un AUTRE processus, né le \(Self.date(vu.naissance)). Le système réemploie les numéros ; celui que tu regardais est mort.", comment: "Texte de Vigyl"))]
            return
        }
        let arguments = Processus.arguments(de: pid)
        let complet = ProcessusVu(pid: vu.pid, ppid: vu.ppid, uid: vu.uid, naissance: vu.naissance, arguments: arguments, commande: vu.commande)
        let indexée = Dictionary(table.map { ($0.pid, $0) }, uniquingKeysWith: { a, _ in a })
        // La table est lue SANS arguments, pour ne pas payer 1 646 appels système sur une question qui
        // ne concerne qu'un processus. Les parents, eux, sont au plus 12 : on lit leurs arguments un
        // par un, sinon le test « nom lisible ? » plus bas répondrait faux pour tout le monde.
        let lignée = Processus.lignée(de: pid, dans: indexée).map { p in
            ProcessusVu(pid: p.pid, ppid: p.ppid, uid: p.uid, naissance: p.naissance,
                        arguments: Processus.arguments(de: p.pid), commande: p.commande)
        }

        titre = complet.nom
        let origine = OrigineProcessus.de(complet.chemin)
        let parent: String = lignée.first.map { p in
            if p.arguments != nil { return p.nom }
            return p.commande.isEmpty ? String(localized: "le pid \(p.pid)", comment: "Parent sans nom lisible") : p.commande
        } ?? String(localized: "un parent déjà mort", comment: "Processus dont le parent est mort")
        var phrase = String(localized: "\(complet.nom). \(origine.phraseCourte). Lancé par \(parent), le \(Self.date(vu.naissance)).", comment: "Explication propre à un processus")
        // launchd, pid 1, est le parent de presque tout : dit une fois, sinon « lancé par launchd »
        // se lit comme un indice alors que c'est le cas ordinaire.
        if lignée.first?.pid == 1 {
            phrase += " " + String(localized: "launchd est le tout premier processus de macOS : c'est lui qui démarre les applications et les services, donc ce parent est le cas ordinaire.", comment: "Texte de Vigyl")
        }
        if arguments == nil {
            phrase += " " + String(localized: "Sa ligne de commande n'est pas lisible : il tourne sous un autre compte que le tien, et le système ne la donne pas à une app sans privilège.", comment: "Texte de Vigyl")
        }
        explicationLocale = phrase
        var f: [Fait] = [
            Fait(clé: String(localized: "PID", comment: "Libelle d'un fait mesure"), valeur: "\(pid)"),
            Fait(clé: String(localized: "Chemin", comment: "Libelle d'un fait mesure"), valeur: complet.arguments?.first.map(Self.court) ?? String(localized: "non lisible", comment: "Texte de Vigyl"),
                 lien: complet.arguments?.first.flatMap { $0.hasPrefix("/") ? LienFait.fichier($0) : nil }),
            Fait(clé: String(localized: "Lancé le", comment: "Libelle d'un fait mesure"), valeur: Self.date(vu.naissance)),
            Fait(clé: String(localized: "Compte", comment: "Libelle d'un fait mesure"), valeur: vu.uid == getuid() ? String(localized: "le tien (uid \(vu.uid))", comment: "Texte de Vigyl") : String(localized: "un autre compte (uid \(vu.uid))", comment: "Texte de Vigyl")),
            // Un parent dont Vigyl ne lit pas les arguments s'affichait « (non lisible) », ce qui ne dit
            // rien. Le pid, lui, est toujours connu : le fait d'abord, l'aveu ensuite.
            Fait(clé: String(localized: "Lignée", comment: "Libelle d'un fait mesure"), valeur: lignée.isEmpty
                 ? String(localized: "aucun parent vivant : celui qui l'a lancé est déjà mort", comment: "Texte de Vigyl")
                 : lignée.map { p in
                     if p.arguments != nil { return p.nom }
                     // Arguments refusés : le nom court du noyau, avec le pid pour qu'il se retrouve.
                     return p.commande.isEmpty ? String(localized: "pid \(p.pid), nom non lisible", comment: "Texte de Vigyl") : "\(p.commande) (\(p.pid))"
                 }.joined(separator: " ← ")),
        ]
        // L'APPLICATION QUI LE CONTIENT, quand il vit dans un paquet : c'est elle qu'on désinstalle,
        // jamais l'exécutable seul. Le premier « .app/ » du chemin, lu, pas deviné.
        if let chemin = arguments?.first, let borne = chemin.range(of: ".app/") {
            let paquet = String(chemin[chemin.startIndex..<borne.lowerBound]) + ".app"
            f.append(Fait(clé: String(localized: "Dans l'application", comment: "Libelle d'un fait mesure"),
                          valeur: Self.court(paquet), lien: .fichier(paquet)))
        }
        if let a = arguments, a.count > 1 {
            f.append(Fait(clé: String(localized: "Ligne de commande", comment: "Libelle d'un fait mesure"), valeur: LecturePièceJointe.masqueUneCommande(a.joined(separator: " "))))
        } else if arguments == nil {
            f.append(Fait(clé: String(localized: "Ce que Vigyl ne voit pas", comment: "Libelle d'un fait mesure"),
                          valeur: String(localized: "La ligne de commande de ce processus, faute de privilège. Vigyl le dit plutôt que d'afficher un vide qui ressemblerait à « rien à signaler ».", comment: "Texte de Vigyl"),
                          vérifiable: false))
        }
        faits = f
    }

    // MARK: Narc, une application et une machine

    private static func octets(_ n: Int) -> String {
        Octets.lisible(n)
    }

    /// UNE APPLICATION VUE PAR NARC. Les compteurs sont ceux de l'agrégat vivant, relus au moment
    /// de la question : entre l'affichage et le clic droit, ils ont bougé.
    ///
    /// Une application peut porter PLUSIEURS émetteurs : un identifiant brut peut être préfixé par
    /// une équipe de signature, et un programme auxiliaire parle sous son propre identifiant. On
    /// agrège tout ce qui retombe sur le même identifiant de paquet, comme la rubrique le fait.
    /// UNE COLONNE SEULE (D77). Zéro requête, réponse immédiate : ce que veut dire une colonne
    /// est écrit dans le code, pas demandé à un modèle.
    private func résoutColonneNarc(_ champ: ChampNarc) {
        titre = champ.titre.capitalized
        explicationLocale = champ.explication
        décision = champ == .règle ? "D24" : nil
        faits = [Fait(clé: String(localized: "Source", comment: "Libelle d'un fait mesure"), valeur: String(localized: "Écrit dans Vigyl, hors ligne. Cette colonne veut toujours dire la même chose, sur toutes les lignes.", comment: "Texte de Vigyl"))]
    }

    private func résoutApplicationRéseau(_ identifiant: String, _ champ: ChampNarc?, _ vigie: Vigie) {
        // ON CHERCHE DANS LES GROUPES, exactement comme la rubrique les construit.
        //
        // La règle qui en sort : quand l'interface affiche une chose, l'assistant doit la résoudre
        // par LE MÊME chemin, sinon il cherche un objet qui n'a jamais existé.
        let groupes = vigie.agrégatFlux.groupesTriés(appartenance: vigie.englobantePar)
        guard let groupe = groupes.first(where: { $0.identifiantDePaquet == identifiant }) else {
            return manquant(String(localized: "application vue par l'extension réseau", comment: "Texte de Vigyl"), identifiant)
        }
        let siens = groupe.membres

        let sortants = groupe.sortants
        let entrants = groupe.entrants
        let bloqués = groupe.bloqués
        let reçus = groupe.octetsEntrants
        let envoyés = groupe.octetsSortants
        let dernier = groupe.dernierVu
        let équipe = siens.compactMap(\.équipe).first
        let bloquéeParEmm = vigie.règlesNarc.applicationsBloquées.contains(identifiant)

        // Tous les correspondants de tous ses émetteurs, les plus parlants d'abord.
        var tous: [Correspondant] = []
        for é in siens { tous.append(contentsOf: é.correspondants.values) }
        tous.sort { $0.total > $1.total }

        titre = champ.map { String(localized: "\($0.titre.capitalized) de \(identifiant)", comment: "Titre : une colonne, de quelle application") } ?? identifiant
        explicationLocale = champ?.explication ?? (bloquéeParEmm
            ? String(localized: "TU AS BLOQUÉ cette application. L'extension coupe ses nouvelles connexions. Les compteurs ci-dessous continuent de monter tant que d'anciennes connexions vivent encore, et s'arrêtent ensuite : c'est ce qui permet de vérifier que la coupure tient vraiment.", comment: "Texte de Vigyl")
            : String(localized: "Vigyl ne dit pas si une application est bonne ou mauvaise. Il dit à QUI elle parle, combien, et depuis quand. La question utile est : est-ce que tu reconnais cette application, et est-ce que tu t'attendais à ce qu'elle parle à ces machines là.", comment: "Texte de Vigyl"))
        décision = "D24"

        var f: [Fait] = [
            Fait(clé: String(localized: "Identifiant de paquet", comment: "Libelle d'un fait mesure"), valeur: identifiant),
        ]
        if let é = équipe { f.append(Fait(clé: String(localized: "Équipe de signature", comment: "Libelle d'un fait mesure"), valeur: é)) }
        if siens.count > 1 {
            f.append(Fait(clé: String(localized: "Programmes qui parlent sous ce nom", comment: "Libelle d'un fait mesure"),
                          valeur: siens.map(\.identifiant).sorted().joined(separator: ", ")))
        }
        f.append(Fait(clé: String(localized: "Bloquée par toi", comment: "Libelle d'un fait mesure"), valeur: bloquéeParEmm
                      ? String(localized: "oui, et \(bloqués) flux ont été coupés", comment: "Texte de Vigyl")
                      : String(localized: "non. Rien n'est bloqué tant que tu ne l'as pas décidé.", comment: "Texte de Vigyl")))
        if let première = vigie.premièresParoles[identifiant] {
            f.append(Fait(clé: String(localized: "Première parole sur ce Mac", comment: "Libelle d'un fait mesure"), valeur: Self.date(première)))
        } else {
            f.append(Fait(clé: String(localized: "Première parole sur ce Mac", comment: "Libelle d'un fait mesure"),
                          valeur: String(localized: "non datée : elle parlait déjà avant que le registre des paroles existe.", comment: "Texte de Vigyl"),
                          vérifiable: false))
        }
        f.append(contentsOf: [
            Fait(clé: String(localized: "Connexions", comment: "Libelle d'un fait mesure"), valeur: String(localized: "\(sortants) sortantes", comment: "Accordé au pluriel par le catalogue") + ", " + String(localized: "\(entrants) entrantes", comment: "Accordé au pluriel par le catalogue")),
            Fait(clé: String(localized: "Octets", comment: "Libelle d'un fait mesure"), valeur: String(localized: "reçu \(Self.octets(reçus)), envoyé \(Self.octets(envoyés))", comment: "Texte de Vigyl")),
            Fait(clé: String(localized: "Machines contactées", comment: "Libelle d'un fait mesure"), valeur: "\(tous.count)"),
            Fait(clé: String(localized: "Dernier flux", comment: "Libelle d'un fait mesure"), valeur: Self.date(dernier)),
        ])
        // Les cinq premières machines, nommées quand macOS a donné un nom. Cinq et pas toutes :
        // une liste de trois cents lignes dans un panneau n'est pas une explication.
        for c in tous.prefix(5) {
            let nom = vigie.nomDHôte(adresse: c.adresse, port: c.port)
            f.append(Fait(clé: nom ?? c.extrémité,
                          valeur: String(localized: "\(c.total) connexions", comment: "Accordé au pluriel par le catalogue") + ", \(c.nomProtocoles)"
                                + (nom == nil ? "" : ", \(c.extrémité)")))
        }
        if tous.count > 5 {
            f.append(Fait(clé: String(localized: "Et ensuite", comment: "Libelle d'un fait mesure"), valeur: String(localized: "\(tous.count - 5) autres machines, dépliables dans la rubrique.", comment: "Texte de Vigyl"), vérifiable: false))
        }
        faits = f
    }

    /// UNE MACHINE PRÉCISE. Le nom d'hôte vient de macOS, jamais d'une résolution que Vigyl
    /// ferait elle même : ouvrir une connexion pour nommer une connexion serait absurde dans un
    /// outil qui surveille les connexions (D60).
    private func résoutCorrespondantRéseau(_ application: String, _ clé: String, _ champ: ChampNarc?, _ vigie: Vigie) {
        // Même chemin que la rubrique : le groupe, puis ses membres.
        let groupes = vigie.agrégatFlux.groupesTriés(appartenance: vigie.englobantePar)
        var trouvé: Correspondant?
        if let groupe = groupes.first(where: { $0.identifiantDePaquet == application }) {
            for é in groupe.membres {
                if let c = é.correspondants.values.first(where: { $0.id == clé }) { trouvé = c; break }
            }
            // Un correspondant peut avoir été fusionné entre plusieurs membres du groupe : la
            // rubrique affiche `correspondantsTriés`, qui fusionne, donc on l'interroge aussi.
            if trouvé == nil { trouvé = groupe.correspondantsTriés.first { $0.id == clé } }
        }
        guard let c = trouvé else { return manquant(String(localized: "correspondant de \(application)", comment: "Texte de Vigyl"), clé) }

        let nom = vigie.nomDHôte(adresse: c.adresse, port: c.port)
        titre = champ.map { String(localized: "\($0.titre.capitalized) de \(nom ?? c.extrémité)", comment: "Titre : une colonne, de quelle application") } ?? (nom ?? c.extrémité)
        explicationLocale = champ?.explication ?? (nom == nil
            ? String(localized: "macOS n'a donné aucun nom pour cette machine, donc Vigyl affiche son adresse. Il ne la devine pas et n'ouvre aucune connexion pour la trouver : un outil qui surveille les connexions n'en ouvre pas pour se renseigner.", comment: "Texte de Vigyl")
            : String(localized: "Ce nom vient de macOS lui-même, qui l'attache à la connexion au moment où elle s'ouvre. C'est un fait du système, pas une déduction de Vigyl.", comment: "Texte de Vigyl"))

        var f: [Fait] = [
            Fait(clé: String(localized: "Application qui lui parle", comment: "Libelle d'un fait mesure"), valeur: application),
            Fait(clé: String(localized: "Adresse et port", comment: "Libelle d'un fait mesure"), valeur: c.extrémité),
        ]
        if let n = nom { f.append(Fait(clé: String(localized: "Nom donné par macOS", comment: "Libelle d'un fait mesure"), valeur: n)) }
        f.append(contentsOf: [
            Fait(clé: String(localized: "Protocole", comment: "Libelle d'un fait mesure"), valeur: c.nomProtocoles),
            Fait(clé: String(localized: "Connexions", comment: "Libelle d'un fait mesure"), valeur: String(localized: "\(c.sortants) sortantes", comment: "Accordé au pluriel par le catalogue") + ", " + String(localized: "\(c.entrants) entrantes", comment: "Accordé au pluriel par le catalogue")),
            Fait(clé: String(localized: "Octets", comment: "Libelle d'un fait mesure"), valeur: String(localized: "reçu \(Self.octets(c.octetsEntrants)), envoyé \(Self.octets(c.octetsSortants))", comment: "Texte de Vigyl")),
            Fait(clé: String(localized: "Vue pour la première fois", comment: "Libelle d'un fait mesure"), valeur: Self.date(c.premierVu)),
            Fait(clé: String(localized: "Dernier flux", comment: "Libelle d'un fait mesure"), valeur: Self.date(c.dernierVu)),
        ])
        // Le port dit souvent ce que la connexion fait, et c'est déterministe.
        let usage: String? = switch c.port {
        case 443: String(localized: "HTTPS, du web chiffré. Le contenu n'est pas lisible, ni par Vigyl ni par personne d'autre sur le chemin.", comment: "Texte de Vigyl")
        case 80: String(localized: "HTTP, du web NON chiffré.", comment: "Texte de Vigyl")
        case 53: String(localized: "une requête DNS : la machine demande l'adresse d'un nom. Ici c'est ta box ou ton fournisseur.", comment: "Texte de Vigyl")
        case 5353: String(localized: "du mDNS, la découverte d'appareils sur ton réseau local. Ça ne sort pas de chez toi.", comment: "Texte de Vigyl")
        case 22: String(localized: "du SSH, une session de terminal à distance.", comment: "Texte de Vigyl")
        default: nil
        }
        if let u = usage { f.append(Fait(clé: String(localized: "Ce que le port \(c.port) veut dire", comment: "Libelle d'un fait mesure"), valeur: u)) }
        faits = f
    }

    private(set) var sujetIntrouvable = false

    private func manquant(_ nature: String, _ id: String) {
        sujetIntrouvable = true
        titre = String(localized: "Introuvable", comment: "Sujet disparu de la mémoire de Vigyl")
        faits = [Fait(clé: String(localized: "Sujet absent", comment: "Libelle d'un fait mesure"), valeur: String(localized: "Ce \(nature) n'est plus dans ce que Vigyl tient en mémoire (\(id)). Recharge la rubrique.", comment: "Texte de Vigyl"), vérifiable: false)]
    }

    // MARK: Mise en forme

    static func date(_ d: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = String(localized: "d MMM yyyy 'à' HH:mm:ss", comment: "Texte de Vigyl")
        f.locale = Langue.locale
        return f.string(from: d)
    }

    static func court(_ chemin: String) -> String {
        chemin.replacingOccurrences(of: NSHomeDirectory(), with: "~")
    }

    /// LA CONVERSATION ENTIÈRE, copiable, avec l'auteur de chaque message écrit en clair : ce
    /// qu'un modèle a dit ne doit pas devenir une mesure une fois collé ailleurs.
    var texteDeLaConversation: String {
        guard !messages.isEmpty else { return String(localized: "La conversation est vide.", comment: "Texte de Vigyl") }
        let f = DateFormatter()
        f.dateFormat = String(localized: "d MMM 'à' HH:mm:ss", comment: "Texte de Vigyl")
        f.locale = Langue.locale
        return messages.map { m in
            let qui = switch m.auteur {
            case .emm: String(localized: "TOI", comment: "Auteur d'un message, dans la conversation copiée")
            case .vigyl: String(localized: "VIGYL (mesuré)", comment: "Texte de Vigyl")
            case .modèle: String(localized: "MODÈLE \(m.modèle ?? "") (dit, pas mesuré)", comment: "Texte de Vigyl")
            }
            let sujet = m.sujetTitre.map { String(localized: " · à propos de \($0)", comment: "Texte de Vigyl") } ?? ""
            return String(localized: "[\(f.string(from: m.date))] \(qui)\(sujet)\n\(m.texte)\n", comment: "Texte de Vigyl")
        }.joined(separator: "\n")
    }

}
