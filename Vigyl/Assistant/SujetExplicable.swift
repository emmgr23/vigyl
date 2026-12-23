//  SujetExplicable.swift
//  Vigyl
//
//  Tout ce que l'interface affiche est explicable, et le sujet d'une explication est un objet typé,
//  jamais un pixel et jamais un chemin en paramètre (D11) : Vigyl résout l'identifiant elle même et
//  revérifie avant de répondre. Catalogue fermé : rien d'autre n'est demandable, même par un modèle
//  entièrement détourné.

import Foundation

/// UNE COLONNE DE NARC, c'est à dire un CHIFFRE précis d'une ligne (D77).
///
/// CES EXPLICATIONS SONT ÉCRITES ICI, PAS DEMANDÉES À UN MODÈLE. Ce que veut dire une colonne ne
/// change jamais : c'est nous qui l'avons décidé en écrivant le capteur. Une explication écrite
/// est instantanée, gratuite, et toujours exacte ; une explication demandée serait lente, comptée
/// sur le quota, et parfois fausse. Le modèle sert pour ce qui est propre à CETTE ligne là, jamais
/// pour ce qui est vrai de toutes.
nonisolated enum ChampNarc: String, Codable, Sendable, CaseIterable, Identifiable {
    case connexions, entrantes, sortantes, dernierVu, débit, octetsReçus, octetsEnvoyés
    case adresse, nomDHôte, identifiant, règle

    var id: String { rawValue }

    /// Le mot de la légende, en haut de la liste.
    var titre: String {
        switch self {
        case .connexions: String(localized: "connexions", comment: "Titre d'une colonne du réseau")
        case .sortantes: String(localized: "sortantes", comment: "Titre d'une colonne du réseau")
        case .entrantes: String(localized: "entrantes", comment: "Titre d'une colonne du réseau")
        case .dernierVu: String(localized: "dernier flux", comment: "Texte de Vigyl")
        case .débit: String(localized: "débit", comment: "Titre d'une colonne du réseau")
        case .octetsReçus: String(localized: "reçus", comment: "Titre d'une colonne du réseau")
        case .octetsEnvoyés: String(localized: "envoyés", comment: "Titre d'une colonne du réseau")
        case .adresse: String(localized: "adresse", comment: "Titre d'une colonne du réseau")
        case .nomDHôte: String(localized: "nom d'hôte", comment: "Texte de Vigyl")
        case .identifiant: String(localized: "application", comment: "Titre d'une colonne du réseau")
        case .règle: String(localized: "ta règle", comment: "Texte de Vigyl")
        }
    }

    /// La phrase, écrite une fois pour toutes.
    var explication: String {
        switch self {
        case .connexions:
            String(localized: "Le nombre de fois qu'une connexion a été OUVERTE. Ce n'est pas une quantité de données : une application qui ouvre mille connexions minuscules fait un grand chiffre ici et presque zéro octet. Le compteur repart à zéro chaque jour à minuit, avec le fichier du jour.", comment: "Texte de Vigyl")
        case .sortantes:
            String(localized: "Les connexions que TON Mac a ouvertes vers l'extérieur. C'est le cas ordinaire : une application va chercher quelque chose.", comment: "Texte de Vigyl")
        case .entrantes:
            String(localized: "Les connexions ouvertes DEPUIS l'extérieur vers ton Mac. Sur un Mac de bureau c'est rare, et ça vient presque toujours de tes propres appareils sur ton réseau local, comme ton iPhone.", comment: "Texte de Vigyl")
        case .dernierVu:
            String(localized: "Quand cette ligne a bougé pour la dernière fois. « à l'instant » veut dire dans le dernier relevé, qui passe toutes les deux secondes. Ce n'est pas la durée de la connexion, c'est la fraîcheur du fait.", comment: "Texte de Vigyl")
        case .débit:
            String(localized: "Ce qui passe EN CE MOMENT, calculé sur la fenêtre du dernier relevé. Bleu pour ce qui descend, rose pour ce qui monte. Une barre vide veut dire « rien ne passe maintenant », pas « rien n'est jamais passé ».", comment: "Texte de Vigyl")
        case .octetsReçus:
            String(localized: "Le volume descendu depuis minuit. Il ne dit rien de ce que contenaient ces octets : en HTTPS, personne sur le chemin ne le sait, Vigyl comprise.", comment: "Texte de Vigyl")
        case .octetsEnvoyés:
            String(localized: "Le volume monté depuis minuit. C'est le chiffre qui compte le plus quand on se demande si quelque chose part de la machine.", comment: "Texte de Vigyl")
        case .adresse:
            String(localized: "L'adresse de la machine d'en face, et le port. Une adresse qui commence par 192.168, 10. ou fe80:: est sur ton réseau local : elle ne sort pas de chez toi.", comment: "Texte de Vigyl")
        case .nomDHôte:
            String(localized: "Le nom que macOS a attaché à la connexion au moment où elle s'est ouverte. Vigyl ne le devine pas et n'ouvre aucune connexion pour le trouver : sans nom donné par le système, l'adresse reste seule.", comment: "Texte de Vigyl")
        case .identifiant:
            String(localized: "L'identifiant de paquet, le nom interne que macOS donne à une application. C'est une CHAÎNE que n'importe qui peut écrire dans son logiciel : elle dit qui prétend être là, pas qui est là. Ce que la signature prouve, c'est autre chose.", comment: "Texte de Vigyl")
        case .règle:
            String(localized: "La croix coupe les nouvelles connexions de cette application, la coche les laisse passer. Rien n'est supprimé, rien n'est désinstallé, et tu peux revenir en arrière à tout moment.", comment: "Texte de Vigyl")
        }
    }
}

nonisolated enum SujetExplicable: Codable, Sendable, Hashable, Identifiable {
    case élémentInterface(clé: String)              // un bouton, une colonne, un état, un mot du vocabulaire
    case relevé(id: UUID)                           // une ligne du journal
    case contrôlePosture(id: String)                // un des neuf contrôles
    case persistance(id: String)                    // un élément vu par Shield
    case fichierSurface(chemin: String)             // un fichier du capteur 2, identifié par son chemin, qui EST sa clé
    case rapportClone(dépôt: String)                // un rapport après clone
    case arrivée(chemin: String)                    // un fichier entré dans le Mac
    case processus(pid: Int32, naissance: Double)   // un processus vivant. Le PID seul ne suffit pas :
    case applicationRéseau(identifiant: String, champ: ChampNarc? = nil)
    /// Une machine précise, sous une application précise. La clé est celle de l'agrégat,
    /// « adresse|port|protocole » : une même adresse sur deux ports est deux correspondants.
    case correspondantRéseau(application: String, clé: String, champ: ChampNarc? = nil)
    /// Une colonne de la légende, sans aucune ligne : ce que ce mot veut dire, point.
    case colonneNarc(champ: ChampNarc)
    /// L'état de fluidité du Mac à l'instant de la question (rubrique Performance, 28 septembre 2026).
    /// Pas d'identifiant : il n'y a qu'un Mac, et l'état se RELIT au moment de la question.
    case performance
    /// « Que se passe-t-il sur mon Mac ? », le bouton de l'accueil (15 octobre 2026) : tout ce que
    /// Vigyl mesure, en une fiche. Relu au moment du clic, comme la performance.
    case diagnostic
    /// Un fichier vérifié par les bases antivirus (19 octobre 2026), désigné par son empreinte :
    /// c'est elle qui identifie le fichier, et c'est elle que les services connaissent.
    case vérificationAntivirus(empreinte: String)
    case emplacementDisque(chemin: String)

    var id: String {
        switch self {
        case .élémentInterface(let c): "ui:\(c)"
        case .relevé(let i): "relevé:\(i.uuidString)"
        case .contrôlePosture(let i): "posture:\(i)"
        case .persistance(let i): "persistance:\(i)"
        case .fichierSurface(let c): "surface:\(c)"
        case .rapportClone(let d): "clone:\(d)"
        case .arrivée(let c): "arrivée:\(c)"
        case .processus(let p, let n): String(localized: "processus:\(p)-\(Int(n))", comment: "Texte de Vigyl")
        case .applicationRéseau(let i, let ch): "réseau:\(i)" + (ch.map { ":" + $0.rawValue } ?? "")
        case .correspondantRéseau(let a, let c, let ch): "correspondant:\(a)|\(c)" + (ch.map { ":" + $0.rawValue } ?? "")
        case .colonneNarc(let ch): "colonne:\(ch.rawValue)"
        case .performance: "performance"
        case .diagnostic: "diagnostic"
        case .vérificationAntivirus(let e): "antivirus:\(e)"
        case .emplacementDisque(let c): "disque:\(c)"
        }
    }

    /// LA RACINE D'UN SUJET : le même sujet, débarrassé du champ pointé (D78).
    var racine: SujetExplicable {
        switch self {
        case .applicationRéseau(let i, _): .applicationRéseau(identifiant: i, champ: nil)
        case .correspondantRéseau(let a, let c, _): .correspondantRéseau(application: a, clé: c, champ: nil)
        default: self
        }
    }

    var profilDeFuite: String {
        switch self {
        case .élémentInterface: String(localized: "Rien, jamais : la réponse est locale.", comment: "Texte de Vigyl")
        case .relevé: String(localized: "Le capteur, le niveau et la trace du relevé, chemin réduit à ~.", comment: "Texte de Vigyl")
        case .contrôlePosture: String(localized: "Le nom du contrôle et son verdict.", comment: "Texte de Vigyl")
        case .persistance: String(localized: "Le nom de l'élément, son emplacement et ce qu'il lance, chemin réduit à ~.", comment: "Texte de Vigyl")
        case .fichierSurface: String(localized: "Le nom du fichier, sa famille et ce qu'il lance, chemin réduit à ~.", comment: "Texte de Vigyl")
        case .rapportClone: String(localized: "Le nom du dépôt et la liste des fichiers qui s'y exécutent.", comment: "Texte de Vigyl")
        case .arrivée: String(localized: "Le nom du fichier, sa nature, sa taille, l'app qui l'a téléchargé et sa signature.", comment: "Texte de Vigyl")
        case .processus: String(localized: "Le nom de l'exécutable, son chemin réduit à ~, sa lignée et sa ligne de commande. Une ligne de commande peut contenir un jeton : elle est affichée AVANT tout envoi, et rien ne part sans ton geste.", comment: "Texte de Vigyl")
        case .applicationRéseau: String(localized: "L'identifiant de l'application, son équipe de signature, ses compteurs de flux et d'octets, et les noms d'hôtes qu'elle a contactés. Aucune adresse de ton réseau local.", comment: "Texte de Vigyl")
        case .colonneNarc: String(localized: "Rien, jamais : la réponse est locale.", comment: "Texte de Vigyl")
        case .performance: String(localized: "Les chiffres de charge du processeur, de mémoire et de chaleur, le travail de WindowServer sur la dernière heure, et les noms des programmes les plus lourds avec leur consommation. Aucun chemin, aucune ligne de commande.", comment: "Texte de Vigyl")
        case .diagnostic: String(localized: "Le nombre et le titre des alertes en attente, les chiffres de mémoire, de processeur, d'affichage et de chaleur, les noms des applications les plus lourdes, et les boutons que Vigyl propose. Aucun chemin, aucune ligne de commande.", comment: "Texte de Vigyl")
        case .vérificationAntivirus: String(localized: "Le nom du fichier, son empreinte SHA-256, ce que chaque base antivirus en dit et le nom de la menace. Son chemin réduit à ~. Jamais le fichier lui même.", comment: "Texte de Vigyl")
        case .emplacementDisque: String(localized: "Le nom du dossier ou du fichier, son emplacement réduit à ~, sa taille, le nombre de fichiers, les noms de ce qu'il contient au premier niveau et de ses plus gros fichiers, et l'application installée du même nom s'il y en a une. Jamais le contenu d'un fichier.", comment: "Texte de Vigyl")
        case .correspondantRéseau: String(localized: "L'adresse de la machine contactée, son port, son protocole, son nom d'hôte quand macOS l'a donné, les compteurs, et le nom de l'application qui lui parle. Une adresse publique dit chez qui tu vas : elle est affichée AVANT tout envoi.", comment: "Texte de Vigyl")
        }
    }
}

/// Où un fait peut emmener. Fabriqué à la SOURCE, là où le chemin exact est connu, jamais par
/// détection de chemins dans du texte : un chemin peut contenir des espaces et des parenthèses,
/// et une heuristique se tromperait un jour sur le fichier de quelqu'un.
nonisolated enum LienFait: Sendable, Hashable {
    /// Révélé dans le Finder, sélectionné. Le chemin est absolu.
    case fichier(String)
    /// Un panneau des Réglages Système, par son URL x-apple.systempreferences.
    case réglagesSystème(String)
    /// Une page web fixée par Vigyl, jamais par un modèle : la fiche du fichier chez VirusTotal.
    case page(String)
}

/// Un fait mesuré par Vigyl. Il n'est jamais interprété : il est affiché tel quel, au dessus de toute
/// prose de modèle, et il existe même quand aucun modèle n'est branché (D13).
nonisolated struct Fait: Sendable, Identifiable, Hashable {
    let id = UUID()
    let clé: String
    let valeur: String
    /// Le lien que ce fait ouvre, quand il en a un. Aucun bouton qui CHANGE quelque chose ne vit
    /// dans le panneau (D38) : révéler un fichier et ouvrir un panneau de réglages ne modifient rien.
    var lien: LienFait? = nil
    /// Vrai quand la valeur vient d'une mesure que Vigyl sait rejouer, et qui pourra servir de troisième
    /// arbitre face à une affirmation de modèle (D15).
    var vérifiable: Bool = true

    static func == (a: Fait, b: Fait) -> Bool { a.clé == b.clé && a.valeur == b.valeur }
    func hash(into h: inout Hasher) { h.combine(clé); h.combine(valeur) }
}

/// L'explication d'un élément d'interface est locale et déterministe, jamais confiée à un modèle :
/// nous connaissons déjà la réponse, et un verdict non déterministe sur nos propres boutons n'a aucun sens.
/// Le dictionnaire est livré avec l'app, versionné, corrigible.
nonisolated enum DictionnaireInterface {
    struct Entrée: Sendable {
        let titre: String
        let texte: String
        /// La décision du document qui fonde ce comportement, quand il y en a une.
        var décision: String? = nil
    }

    static let entrées: [String: Entrée] = [
        // Vocabulaire
        "niveau": .init(titre: String(localized: "Les trois niveaux", comment: "Titre d'une fiche de l'assistant"),
                        texte: String(localized: "Niveau 1, journal : écrit, consultable, n'interrompt jamais. Niveau 2, indicateur : l'icône de la barre de menus change d'état. Niveau 3, interruption : une notification, une fois, avec ses boutons. Un seul niveau interrompt.", comment: "Explication d'une fiche de l'assistant, ecrite dans Vigyl et jamais par un modele"),
                        décision: "D17"),
        "aveugle": .init(titre: String(localized: "Capteur aveugle", comment: "Titre d'une fiche de l'assistant"),
                         texte: String(localized: "Le capteur ne voit pas, et Vigyl le dit plutôt que de le peindre en vert. Un capteur aveugle n'est jamais vert, parce qu'une absence de mesure n'est pas une absence de problème.", comment: "Explication d'une fiche de l'assistant, ecrite dans Vigyl et jamais par un modele"),
                         décision: "D5"),
        "intention": .init(titre: String(localized: "L'intention", comment: "Titre d'une fiche de l'assistant"),
                           texte: String(localized: "Le contexte humain au moment du fait : depuis combien de temps ton clavier dort, quelle app était au premier plan. Vigyl ne demande pas si un fichier est méchant, elle demande si tu as voulu ce qui vient de se passer.", comment: "Explication d'une fiche de l'assistant, ecrite dans Vigyl et jamais par un modele"),
                           décision: "D7"),
        "chaîne": .init(titre: String(localized: "La chaîne du journal", comment: "Titre d'une fiche de l'assistant"),
                        texte: String(localized: "Chaque ligne du journal porte l'empreinte de la précédente. Une ligne effacée ou modifiée casse la chaîne, et Vigyl dit laquelle. On ne vise pas l'inviolable, on vise l'irréfutable.", comment: "Explication d'une fiche de l'assistant, ecrite dans Vigyl et jamais par un modele"),
                        décision: "D9"),
        "quarantaine": .init(titre: String(localized: "La quarantaine", comment: "Titre d'une fiche de l'assistant"),
                             texte: String(localized: "Neutraliser ne veut jamais dire supprimer. L'élément est déplacé ici avec un manifeste qui garde son chemin d'origine, et Restaurer le remet exactement où il était. L'opération de suppression n'existe pas dans Vigyl.", comment: "Explication d'une fiche de l'assistant, ecrite dans Vigyl et jamais par un modele"),
                             décision: "D23"),
        "battement": .init(titre: String(localized: "Le battement", comment: "Titre d'une fiche de l'assistant"),
                           texte: String(localized: "Vigyl écrit une ligne toutes les 10 secondes. Au redémarrage elle constate le trou et le date. Ce n'est pas le battement qui compte, c'est le trou.", comment: "Explication d'une fiche de l'assistant, ecrite dans Vigyl et jamais par un modele"),
                           décision: "D9"),

        // Capteurs
        "capteur.1": .init(titre: String(localized: "Capteur 1, Presse-papiers", comment: "Titre d'une fiche de l'assistant"),
                           texte: String(localized: "Presse-papiers, inactivité, app au premier plan, naissance et lignée des processus, fenêtres à l'écran. Il vise le geste avant la touche Entrée. Les mesures M1, M4 et M5 qu'il attendait sont faites depuis le 7 septembre 2026 ; le sondage du presse-papiers tourne, le reste du capteur est à construire.", comment: "Explication d'une fiche de l'assistant, ecrite dans Vigyl et jamais par un modele"),
                           décision: "D19"),
        "capteur.2": .init(titre: String(localized: "Capteur 2, Exécution auto", comment: "Titre d'une fiche de l'assistant"),
                           texte: String(localized: "Les fichiers qu'un outil exécute à l'ouverture ou à l'installation, sans te demander : configurations MCP, hooks d'agent, tâches d'éditeur, scripts d'installation, configuration Git. Le vecteur est la classe de fichier, pas un fichier précis.", comment: "Explication d'une fiche de l'assistant, ecrite dans Vigyl et jamais par un modele"),
                           décision: "D8"),
        "capteur.3": .init(titre: String(localized: "Capteur 3, Défenses", comment: "Titre d'une fiche de l'assistant"),
                           texte: String(localized: "L'état de tes défenses, mesuré par neuf commandes d'Apple lancées depuis Vigyl. Chaque ligne affiche la commande, pour que tu puisses la rejouer toi même.", comment: "Explication d'une fiche de l'assistant, ecrite dans Vigyl et jamais par un modele"),
                           décision: nil),
        "capteur.4": .init(titre: String(localized: "Capteur 4, Démarrage", comment: "Titre d'une fiche de l'assistant"),
                           texte: String(localized: "Ce qui peut se relancer sans toi : agents et démons, services de ta session, cron, profils de shell, extensions système. Il ne peut pas empêcher une écriture, il la voit en quelques millisecondes et propose de la défaire.", comment: "Explication d'une fiche de l'assistant, ecrite dans Vigyl et jamais par un modele"),
                           décision: "D23"),
        "capteur.6": .init(titre: String(localized: "Capteur 6, Fichiers entrés", comment: "Titre d'une fiche de l'assistant"),
                           texte: String(localized: "Tout ce qui entre : Téléchargements, Bureau, Documents. macOS pose lui même l'attribut com.apple.quarantine sur ce qui vient du réseau, avec le nom de l'app qui l'a téléchargé, et Vigyl le lit sans aucun privilège. Un fichier venu du réseau qui peut s'exécuter est de niveau 3.", comment: "Explication d'une fiche de l'assistant, ecrite dans Vigyl et jamais par un modele"),
                           décision: nil),
        "capteur.5": .init(titre: String(localized: "Capteur 5, Réseau", comment: "Titre d'une fiche de l'assistant"),
                           texte: String(localized: "Le réseau sortant. Une extension système signée voit chaque connexion, l'attribue à l'application qui la veut même quand un service du système l'ouvre à sa place, affiche le nom d'hôte que macOS donne, et coupe d'un clic tout ce qui travaille pour une application. Elle ne coupe que ce que tu as coupé toi même. En service depuis le 10 septembre 2026, version 20 au 18 septembre.", comment: "Explication d'une fiche de l'assistant, ecrite dans Vigyl et jamais par un modele"),
                           décision: "D24"),

        // Commandes
        "bouton.désactiver": .init(titre: String(localized: "Désactiver", comment: "Titre d'une fiche de l'assistant"),
                                   texte: String(localized: "Décharge l'élément de ta session puis déplace son fichier dans la quarantaine de Vigyl, avec un manifeste. Réversible par Restaurer. Jamais automatique : c'est ton geste.", comment: "Explication d'une fiche de l'assistant, ecrite dans Vigyl et jamais par un modele"),
                                   décision: "D23"),
        "bouton.restaurer": .init(titre: String(localized: "Restaurer", comment: "Titre d'une fiche de l'assistant"),
                                  texte: String(localized: "Remet le fichier exactement à son chemin d'origine et le recharge si c'était un agent de ta session.", comment: "Explication d'une fiche de l'assistant, ecrite dans Vigyl et jamais par un modele"),
                                  décision: "D23"),
        "bouton.cestmoi": .init(titre: String(localized: "C'est moi", comment: "Titre d'une fiche de l'assistant"),
                                texte: String(localized: "Sort la nouveauté de la liste à regarder. Elle reste dans le journal et dans l'inventaire : Vigyl n'oublie rien, elle cesse seulement d'en parler.", comment: "Explication d'une fiche de l'assistant, ecrite dans Vigyl et jamais par un modele"),
                                décision: nil),
        "bouton.lecturedétaillée": .init(titre: String(localized: "Lire les éléments d'ouverture", comment: "Titre d'une fiche de l'assistant"),
                                         texte: String(localized: "Lance l'outil sfltool d'Apple une fois. macOS demandera une autorisation d'administrateur, c'est sa boîte à lui, pas celle de Vigyl, qui ne demande jamais de mot de passe. C'est pourquoi cette lecture n'est jamais périodique.", comment: "Explication d'une fiche de l'assistant, ecrite dans Vigyl et jamais par un modele"),
                                         décision: "D4"),
        "droit.accessibilité": .init(titre: String(localized: "Accessibilité, un droit que Vigyl ne demande pas", comment: "Titre d'une fiche de l'assistant"),
                                     texte: String(localized: "L'autorisation Accessibilité laisse un processus poster des événements clavier et souris comme s'ils venaient de toi. Mesuré le 7 septembre 2026 : un événement posté par un processus qui la détient remet à zéro les deux sources d'inactivité de macOS, 28 secondes tombées à 0,5. Le signal d'intention de Vigyl est donc falsifiable par un tel processus. Vigyl n'en a aucun besoin, et si elle l'affiche comme détenue alors qu'elle tourne depuis Xcode, c'est probablement le droit de Xcode dont elle hérite comme processus responsable.", comment: "Explication d'une fiche de l'assistant, ecrite dans Vigyl et jamais par un modele"),
                                     décision: "D7"),
        // Rubrique Narc, D61 du 18 septembre 2026 : rien à l'écran sans explication.
        "narc.correspondant": .init(titre: String(localized: "Un correspondant", comment: "Titre d'une fiche de l'assistant"),
                                    texte: String(localized: "Une machine que cette application a contactée, ou qui l'a contactée. La ligne porte son adresse et son port, le nombre de connexions, et l'heure de la dernière. Survole la pour voir le protocole et le partage entre envoyé et reçu. Vigyl ne fait aucune résolution de nom et n'ouvre aucune connexion pour remplir cette liste : elle n'écrit que ce que l'extension a vu passer.", comment: "Explication d'une fiche de l'assistant, ecrite dans Vigyl et jamais par un modele"),
                                    décision: "D60"),
        "narc.nomdhôte": .init(titre: String(localized: "Le nom d'un correspondant", comment: "Titre d'une fiche de l'assistant"),
                               texte: String(localized: "Le nom affiché vient de macOS lui même, qui l'attache à la connexion au moment où elle s'ouvre. Vigyl ne le devine pas, ne le déduit pas d'une requête DNS voisine, et ne fait aucune recherche réseau pour le trouver : sans nom donné par le système, l'adresse reste seule. Mesuré le 17 septembre 2026 : le système en donne un pour 19 à 34 % des connexions selon l'activité. Les requêtes DNS elles mêmes sont écartées, car elles portent le nom cherché et l'adresse de ta box, ce qui attacherait n'importe quel nom à ton routeur.", comment: "Explication d'une fiche de l'assistant, ecrite dans Vigyl et jamais par un modele"),
                               décision: "D60"),

        "narc.repli.dns": .init(titre: String(localized: "Résolution de noms", comment: "Titre d'une fiche de l'assistant"),
                               texte: String(localized: "Les connexions par lesquelles cette application demande « quelle est l'adresse de tel site ». Elles vont toutes à la même machine, ton routeur ou le résolveur que ton Mac utilise, et le nom qui compte est celui qu'elles CHERCHENT, pas celui qu'elles joignent. Repliées ici parce qu'elles sont nombreuses et qu'aucune ne t'aide à décider de couper une application. Déplie pour les voir. Elles sont comptées comme toutes les autres, et une règle posée sur l'application les coupe aussi.", comment: "Explication d'une fiche de l'assistant, ecrite dans Vigyl et jamais par un modele"),
                               décision: "D60"),
        "narc.repli.local": .init(titre: String(localized: "Découverte sur le réseau local", comment: "Titre d'une fiche de l'assistant"),
                                 texte: String(localized: "Les connexions par lesquelles cette application cherche des appareils autour d'elle, imprimantes, téléviseurs, iPhone, haut parleurs. Elles ne sortent pas de chez toi : les adresses commencent par 192.168 ou fe80, et le port 5353 est celui de Bonjour, le protocole de découverte d'Apple. Repliées parce qu'elles noient la liste sans rien apprendre sur ce que l'application envoie dehors.", comment: "Explication d'une fiche de l'assistant, ecrite dans Vigyl et jamais par un modele"),
                                 décision: "D60"),

        "shield.revue": .init(titre: String(localized: "La revue de la ligne de base", comment: "Titre d'une fiche de l'assistant"),
                             texte: String(localized: "Le capteur Démarrage te dit ce qui a CHANGÉ depuis le jour où il a posé sa ligne de base. Tout ce qui existait déjà ce jour-là est entré dans « connu » sans un mot, et y reste pour toujours : un Mac qui avait déjà un problème le jour de l'installation de Vigyl garde ce problème en silence. Cette revue montre ce que cette règle a rangé, pour les trois seuls emplacements qui s'exécutent en root ou pour tous les comptes de la machine : les démons, les agents système et les extensions système. Elle affiche le programme lancé, qui l'a signé, et la date du FICHIER, pas celle de la ligne de base, parce que c'est la seule qui dit quand la chose a vraiment été posée. Elle ne rend aucun verdict : le 19 septembre 2026 un démon root resté cinq semaines invisible était parfaitement signé, et c'est un humain regardant une liste de seize lignes qui l'a reconnu comme un reste inutile. « C'est moi » sort la ligne de la revue ; elle reste dans l'inventaire et dans le journal, et tout changement futur la fera sonner comme les autres.", comment: "Explication d'une fiche de l'assistant, ecrite dans Vigyl et jamais par un modele"),
                             décision: "D70"),

        "narc.sansnom": .init(titre: String(localized: "Les programmes sans identifiant de paquet", comment: "Titre d'une fiche de l'assistant"),
                             texte: String(localized: "macOS reconnaît une application par son identifiant de paquet, du genre com.apple.Safari. Un exécutable en ligne de commande, lui, n'en a aucun : le résolveur DNS du système, le serveur de langage d'un éditeur de code, un service livré avec macOS. Vigyl ne peut donc pas les nommer, et tous leurs flux se retrouvaient dans une seule ligne appelée « Émetteur non nommé », qui portait le 18 septembre 2026 plus de trafic que Telegram et Claude réunis. L'extension, elle, sait qui c'est : elle demande au système le chemin du processus à partir du jeton d'audit du flux, et l'écrit. C'est ce chemin qui s'affiche ici. Aucun interrupteur sur ces lignes, et ce n'est pas un oubli : une règle de Vigyl vise un identifiant de paquet, et ces programmes n'en ont pas. Un interrupteur qui ne peut rien couper serait un mensonge. Le résolveur DNS est d'ailleurs dans cette liste : le couper arrêterait la résolution de noms de tout ton Mac.", comment: "Explication d'une fiche de l'assistant, ecrite dans Vigyl et jamais par un modele"),
                             décision: "D69"),

        // MARK: Trous comblés par l'audit du 19 septembre 2026 au soir

        // UTILISÉE DEPUIS LE DÉBUT DANS `VueApplications`, JAMAIS DÉFINIE. Le panneau répondait
        // donc « Aucune entrée de dictionnaire pour identité.partagée. C'est un défaut de revue,
        // pas une réponse. » Trouvé en comparant les clés utilisées aux clés définies, ce qu'aucune
        // relecture à l'œil n'aurait donné.
        "identité.partagée": .init(titre: String(localized: "Deux paquets, un seul identifiant", comment: "Titre d'une fiche de l'assistant"),
                                  texte: String(localized: "macOS reconnaît une application par son identifiant de paquet, pas par son nom ni par son emplacement. Quand deux applications portent le même identifiant, elles se partagent tout ce que le système accroche à cet identifiant : tes autorisations de micro, de caméra, de fichiers, ses réglages, son trousseau. Ce n'est pas toujours un problème : une application et sa copie de sauvegarde avant mise à jour portent le même identifiant, signées par la même équipe, et c'est normal. Ce qui compte est le SIGNATAIRE. Deux paquets de même identifiant signés par des équipes différentes, c'est une autre affaire : celui qui démarre le second hérite de ce que tu avais accordé au premier. Vigyl lit le signataire avec `codesign`, la commande d'Apple, et affiche les deux côte à côte pour que tu voies la différence toi même.", comment: "Explication d'une fiche de l'assistant, ecrite dans Vigyl et jamais par un modele"),
                                  décision: nil),

        "capteur.7": .init(titre: String(localized: "Capteur 7, Règles d'Apple", comment: "Titre d'une fiche de l'assistant"),
                          texte: String(localized: "XProtect est la base de signatures qu'Apple installe et met à jour sur ton Mac sans rien te demander. C'est la seule écrite POUR macOS. Vigyl ne la télécharge pas : elle la lit là où elle est déjà, et la fait tourner hors ligne, sur ta machine. Un fichier qui entre du réseau ET peut s'exécuter est analysé tout seul ; les vidéos et les captures d'écran ne le sont pas, parce que les passer contre des règles de malware serait des minutes pour rien. Une règle qui réagit porte un NOM : ce nom se lit, il ne se croit pas. Et « aucune règle n'a réagi » est une mesure, pas une promesse que le fichier est sain.", comment: "Explication d'une fiche de l'assistant, ecrite dans Vigyl et jamais par un modele"),
                          décision: "D19"),

        "capteur.8": .init(titre: String(localized: "Capteur 8, Applications", comment: "Titre d'une fiche de l'assistant"),
                          texte: String(localized: "Ce capteur inventorie les applications que Spotlight connaît et lit leur identifiant de paquet. Il ne cherche pas des virus : il cherche des COLLISIONS, c'est à dire deux paquets qui portent le même identifiant. C'est une faiblesse structurelle de macOS et non un défaut d'une application en particulier, parce que le système accroche tes autorisations à l'identifiant plutôt qu'au paquet. Les signatures ne sont lues que pour les identifiants partagés, parce que lancer `codesign` sur 424 applications à chaque passage coûterait des secondes pour rien.", comment: "Explication d'une fiche de l'assistant, ecrite dans Vigyl et jamais par un modele"),
                          décision: nil),

        "capteur.processus": .init(titre: String(localized: "Programmes, ce qui tourne maintenant", comment: "Titre d'une fiche de l'assistant"),
                                  texte: String(localized: "Tous les programmes vivants, lus par `sysctl`, sans aucun privilège. Un processus n'est ni bon ni mauvais en soi : ce qui compte est D'OÙ IL VIENT et QUI L'A LANCÉ. D'où viennent les quatre familles, déduites du chemin de l'exécutable : macOS, tes applications, ton dossier personnel, et les programmes d'un tiers installés avec les droits du système. Cette dernière famille est la plus courte et la plus lourde de conséquences : y être demande un mot de passe d'administrateur, donc quelqu'un l'a saisi. Déplier une ligne montre la lignée, c'est à dire qui a lancé qui.", comment: "Explication d'une fiche de l'assistant, ecrite dans Vigyl et jamais par un modele"),
                                  décision: nil),

        "ensemble": .init(titre: String(localized: "La vue d'ensemble", comment: "Titre d'une fiche de l'assistant"),
                         texte: String(localized: "Elle ne dit jamais « tu es protégé », et c'est délibéré : personne ne peut le savoir, et un logiciel qui l'affiche te demande de le croire. Ce Mac en est la preuve, un service installé en root y a vécu cinq semaines, parfaitement signé et notarisé, sans qu'aucun scan au monde ne le signale. Ce que cet écran montre à la place, c'est ce qui est REGARDÉ : combien, et depuis quand. Un capteur qui a cessé de passer se voit alors tout seul, et c'est la seule chose ici qui devrait t'inquiéter. La liste du bas est vide la plupart du temps, et c'est le bon signal.", comment: "Explication d'une fiche de l'assistant, ecrite dans Vigyl et jamais par un modele"),
                         décision: "D80"),

        // MARK: L'accueil (D80)

        "accueil.phrase": .init(titre: String(localized: "Ce que dit cette phrase", comment: "Titre d'une fiche de l'assistant"),
                               texte: String(localized: "Elle compte les capteurs qui ont réellement tourné, pas ceux qui existent. Un capteur aveugle n'est pas compté, et sa ligne plus bas dit pourquoi il l'est. Le point vert et le délai disent depuis quand le plus récent d'entre eux est passé : c'est la seule chose de cet écran qui devrait t'inquiéter si elle se met à parler en minutes au lieu de secondes. Ce que tu ne verras jamais ici, c'est « Vous êtes protégé ». Vigyl ne le sait pas, personne ne le sait, et un logiciel qui l'affiche te demande de le croire. Ce Mac en est la preuve : un service installé en root y a vécu cinq semaines, parfaitement signé et notarisé par Apple, et aucun antivirus au monde ne l'aurait signalé.", comment: "Explication d'une fiche de l'assistant, ecrite dans Vigyl et jamais par un modele"),
                               décision: "D80"),

        "accueil.processus": .init(titre: String(localized: "Ce qui tourne maintenant", comment: "Titre d'une fiche de l'assistant"),
                                  texte: String(localized: "Tous les programmes vivants à cet instant, lus par sysctl, sans aucun privilège et sans rien demander au système. Le nombre est plus grand qu'on ne l'imagine, parce qu'un Mac fait tourner en permanence des dizaines de services d'Apple dont personne n'entend jamais parler. Ce chiffre n'est pas une alerte, c'est une échelle : ce qui compte est d'où vient chacun, et la rubrique le dit en quatre familles.", comment: "Explication d'une fiche de l'assistant, ecrite dans Vigyl et jamais par un modele"),
                                  décision: nil),

        "accueil.réseau": .init(titre: String(localized: "Ce qui parle à internet", comment: "Titre d'une fiche de l'assistant"),
                               texte: String(localized: "Le nombre d'applications que l'extension réseau a entendues depuis minuit. Chaque connexion ouverte est comptée, pas chaque octet : une application qui ouvre mille connexions minuscules fait un grand chiffre et presque aucun trafic. Vigyl regarde et écrit ; seule une règle que tu poses toi même coupe quelque chose.", comment: "Explication d'une fiche de l'assistant, ecrite dans Vigyl et jamais par un modele"),
                               décision: "D24"),

        "accueil.persistance": .init(titre: String(localized: "Ce qui démarre tout seul", comment: "Titre d'une fiche de l'assistant"),
                                    texte: String(localized: "Les démons, agents et éléments d'ouverture inscrits pour se relancer sans toi. C'est la famille la plus courte de ton Mac et la plus lourde de conséquences : y être demande souvent un mot de passe d'administrateur, donc quelqu'un l'a saisi un jour. Le capteur Démarrage dit ce qui a CHANGÉ depuis sa ligne de base ; ce qui était déjà là avant elle ne s'annonce pas, et c'est son angle mort connu.", comment: "Explication d'une fiche de l'assistant, ecrite dans Vigyl et jamais par un modele"),
                                    décision: nil),

        "accueil.applications": .init(titre: String(localized: "Ce que tu as installé", comment: "Titre d'une fiche de l'assistant"),
                                     texte: String(localized: "Les paquets que Spotlight connaît et dont l'identifiant est lisible. Le capteur cherche surtout les identités partagées : deux applications qui portent le même identifiant de paquet sans être signées par la même équipe. macOS accroche tes autorisations à cet identifiant, pas à l'application, donc deux paquets qui le partagent héritent des mêmes droits.", comment: "Explication d'une fiche de l'assistant, ecrite dans Vigyl et jamais par un modele"),
                                     décision: nil),

        "accueil.arrivées": .init(titre: String(localized: "Ce qui est entré", comment: "Titre d'une fiche de l'assistant"),
                                 texte: String(localized: "Les fichiers arrivés sur ton Mac ces trente derniers jours, reconnus par l'attribut de quarantaine que macOS pose sur tout ce qui vient du réseau. C'est le marqueur le plus fiable de ce qui entre, et il se lit sans aucun privilège. La grande majorité sont des captures d'écran et des vidéos ; les quelques fichiers qui peuvent s'exécuter sont les seuls que Vigyl analyse, parce que analyser une vidéo contre des règles de malware ne sert à rien.", comment: "Explication d'une fiche de l'assistant, ecrite dans Vigyl et jamais par un modele"),
                                 décision: nil),

        "accueil.surface": .init(titre: String(localized: "Ce qui s'exécute sans geste", comment: "Titre d'une fiche de l'assistant"),
                                texte: String(localized: "Les fichiers que ton Mac lance tout seul à l'ouverture d'un dossier ou d'un projet : hooks de git, scripts d'installation, tâches d'éditeur, serveurs déclarés dans un dépôt. Cloner un dépôt est ton geste ; ce qu'il contient et qui s'exécutera avant que tu aies lu une ligne ne l'est pas.", comment: "Explication d'une fiche de l'assistant, ecrite dans Vigyl et jamais par un modele"),
                                décision: "D8"),

        "accueil.intention": .init(titre: String(localized: "Ce que tu copies", comment: "Titre d'une fiche de l'assistant"),
                                  texte: String(localized: "Vigyl surveille le presse papiers pour une seule chose : reconnaître la FORME d'une commande de terminal, celle qu'on te demande de coller quand on veut te faire installer quelque chose. Elle ne lit jamais le contenu de ce que tu copies et ne le garde nulle part. Un type de contenu dissimulé ou transitoire, celui qu'utilisent les gestionnaires de mots de passe, est ignoré sans être lu du tout.", comment: "Explication d'une fiche de l'assistant, ecrite dans Vigyl et jamais par un modele"),
                                  décision: nil),

        "accueil.règles": .init(titre: String(localized: "Les règles d'Apple", comment: "Titre d'une fiche de l'assistant"),
                               texte: String(localized: "XProtect est la base de signatures qu'Apple installe et met à jour sur ton Mac sans rien te demander, plusieurs fois par mois. C'est la SEULE base écrite pour macOS, pour les familles qui visent réellement un Mac. Vigyl ne la télécharge pas : elle la lit là où elle est déjà, ce qui lui évite la chaîne d'approvisionnement qu'une source extérieure ajouterait. Elle la fait tourner hors ligne, sur ta machine : aucune empreinte, aucun fichier, aucun compte, rien ne sort d'ici. Et Vigyl ne parcourt jamais ton disque entier : elle sait déjà ce qui est entré et quand, donc elle n'a rien à fouiller. La frise sous le nombre porte un relevé par version de XProtect, compté par Vigyl elle même au moment où elle compile : elle commence donc courte et grandit au rythme d'Apple, qui publie toutes les deux à trois semaines. Son échelle est resserrée sur l'écart et pas sur zéro, sinon 527 et 540 donneraient deux barres identiques ; c'est écrit sous la frise, parce qu'une échelle resserrée exagère toujours une pente. Les puces en dessous sont les familles les plus représentées, lues dans le NOM des règles d'Apple, la seule source qui existe : Apple ne publie aucune liste de familles. Elles ne s'affichent que si la troisième pèse au moins cinq règles, sinon ce seraient des variantes isolées présentées comme une information.", comment: "Explication d'une fiche de l'assistant, ecrite dans Vigyl et jamais par un modele"),
                               décision: nil),

        "accueil.attention": .init(titre: String(localized: "Ce qui mérite ton regard", comment: "Titre d'une fiche de l'assistant"),
                                  texte: String(localized: "Cette liste est vide la plupart du temps, et c'est le bon signal. Elle ne porte QUE des choses mesurées : une application que tu as coupée toi même et le nombre de flux que l'extension a refusés depuis, un identifiant de paquet porté par deux fichiers signés par des équipes différentes, quelque chose qui s'est inscrit pour se relancer sans toi, un réglage de sécurité de macOS qui n'est pas dans l'état attendu, un fichier sur lequel une règle d'Apple contre les logiciels malveillants a réagi, une commande d'arnaque copiée, un programme téléchargé, un journal de Vigyl réécrit. Les lignes rouges sont les graves et passent en premier. Chaque ligne porte le nom de la chose, ce qui a été mesuré, l'identifiant brut que tu peux recopier dans un terminal pour vérifier toi même, et « Que faire », écrit pour quelqu'un qui n'y connaît rien. Quand un genre dépasse trois objets, la ligne redevient un total : trois lignes nommées se lisent, huit redeviennent du bruit. Une liste vide ne veut pas dire « ton Mac est sain », elle veut dire « rien de nouveau n'a été mesuré », et ce sont deux phrases différentes.", comment: "Explication d'une fiche de l'assistant, ecrite dans Vigyl et jamais par un modele"),
                                  décision: "D80"),

        "narc.premièreparole": .init(titre: String(localized: "Première parole", comment: "Titre d'une fiche de l'assistant"),
                                    texte: String(localized: "Cette application a parlé aujourd'hui pour la première fois depuis que Vigyl tient la liste. Vigyl garde sur ton disque la liste de toutes les applications qu'elle a déjà entendues : la marque ne vient pas du trafic du jour, sinon une application qui parle chaque matin serait neuve chaque matin. La toute première fois que Vigyl a lu tes flux, tout ce qui parlait déjà a été inscrit d'un coup, sans notification et sans marque : ces applications là ne sont pas des nouveautés, elles étaient simplement là avant. Une première parole est annoncée dix secondes après avoir été vue, le temps que le système dise à quelle application appartient le programme qui parle, et cinq notifications par heure au plus. Au delà, le fait est écrit au journal et la marque reste, mais rien n'interrompt.", comment: "Explication d'une fiche de l'assistant, ecrite dans Vigyl et jamais par un modele"),
                                    décision: "D63"),

        "réglage.notifications": .init(titre: String(localized: "Le niveau d'une notification", comment: "Titre d'une fiche de l'assistant"),
                                      texte: String(localized: "Trois positions. Éteinte : Vigyl ne t'interrompt plus pour ce genre là. Silencieuse : la notification apparaît, sans un bruit. Avec son : elle apparaît et sonne. Dans les trois cas le FAIT est écrit au journal chaîné, affiché dans sa rubrique et compté : ce réglage ne touche qu'à ce qui arrive à l'écran, jamais à ce que Vigyl mesure. Le nombre de notifications tues s'affiche sous la ligne dès qu'il dépasse zéro, pour qu'un silence ne se lise jamais comme une absence.", comment: "Explication d'une fiche de l'assistant, ecrite dans Vigyl et jamais par un modele"),
                                      décision: "D17"),

        "barre.rubriques": .init(titre: String(localized: "La barre des rubriques", comment: "Titre d'une fiche de l'assistant"),
                                texte: String(localized: "Les rubriques de Vigyl, en haut, dans une capsule. L'icône cerclée est celle que tu regardes en ce moment. Les deux traits fins séparent trois familles : la vue d'ensemble, puis ce que Vigyl surveille ou mesure, puis les outils : journal, chaîne, mesures, modèles IA, traces et réglages. Le nom qui s'affiche au-dessus, au centre, est celui de l'icône que ta souris survole, pas celui de la rubrique ouverte : il répond à « qu'est-ce que cette icône ». Le nom en gras à gauche, lui, répond à « où suis-je » et ne bouge pas quand tu promènes la souris. Cette barre a remplacé la colonne de gauche le 18 septembre 2026, ce qui rend deux cents points de largeur au contenu sur une fenêtre de neuf cent quatre-vingts.", comment: "Explication d'une fiche de l'assistant, ecrite dans Vigyl et jamais par un modele"),
                                décision: "D65"),

        "réglage.paroleapple": .init(titre: String(localized: "Les binaires d'Apple et la première parole", comment: "Titre d'une fiche de l'assistant"),
                                    texte: String(localized: "Éteint, un programme du système d'Apple qui parle pour la première fois ne t'interrompt pas : sa ligne part au journal chaîné, sa pastille « 1re fois » reste dans Réseau, il est inscrit au registre. Rien n'est perdu, tu ne le vois simplement pas arriver à l'écran. Le défaut vient d'une mesure : le 18 septembre 2026, les neuf premières paroles de la journée étaient toutes des démons d'Apple, et sept d'entre elles sont arrivées en quatre-vingt-quinze secondes parce que l'ouverture de TestFlight a réveillé toute la mécanique de l'App Store. Vigyl ne se fie pas au nom seul pour reconnaître un binaire d'Apple : un identifiant est une chaîne que n'importe qui écrit dans son fichier de configuration. Elle vérifie qu'aucun préfixe d'équipe n'accompagne la signature, ce qu'un binaire tiers distribué porte toujours et qu'un binaire d'Apple n'a jamais.", comment: "Explication d'une fiche de l'assistant, ecrite dans Vigyl et jamais par un modele"),
                                    décision: "D63"),

        // MARK: Les quatre rubriques sans explication, 25 septembre 2026

        "rubrique.performance": .init(titre: String(localized: "La performance", comment: "Titre d'une fiche de l'assistant"),
                                     texte: String(localized: "Ce qui fait ramer ton Mac. Toutes les 10 secondes, Vigyl relève sans aucun privilège la charge du processeur, la pression mémoire et le swap, l'état thermique, et le travail de WindowServer, le programme qui dessine toutes les fenêtres : quand il sature, déplacer une fenêtre saccade. Le bouton « Mon Mac rame maintenant » photographie les programmes les plus lourds à l'instant où tu le sens. Aucun seuil n'est deviné : ils seront appris de ces moments, et ensuite seulement Vigyl t'avertira, une fois par épisode.", comment: "Explication d'une fiche de l'assistant, ecrite dans Vigyl et jamais par un modele"),
                                     décision: "D19"),
        "rubrique.ménage": .init(titre: String(localized: "Le ménage", comment: "Titre d'une fiche de l'assistant"),
                                texte: String(localized: "Ce qui prend de la place sur ton disque : la place libre de chaque disque, les plus gros fichiers, chaque dossier de ton compte, les compilations et archives d'Xcode, les simulateurs, les caches de npm, Homebrew et pip, les caches de chaque app et la corbeille. Rien n'est mesuré tant que tu n'appuies pas sur Mesurer, parce que parcourir ces dossiers peut toucher des centaines de milliers de fichiers. Vigyl ne supprime jamais rien : il montre le dossier dans le Finder, et quand l'outil qui l'a rempli sait le vider, il te donne sa commande à copier. Aucune commande de suppression brute n'est proposée.", comment: "Explication d'une fiche de l'assistant, ecrite dans Vigyl et jamais par un modele"),
                                décision: "D24"),
        "rubrique.bancs": .init(titre: String(localized: "Les bancs", comment: "Titre d'une fiche de l'assistant"),
                               texte: String(localized: "Les mesures de Vigyl. Chaque banc exécute une vraie mesure sur ton Mac et en écrit la sortie, pour qu'aucune affirmation de Vigyl ne repose sur un souvenir ou sur une documentation qui n'a jamais tourné ici. Un capteur ne s'écrit pas avant la mesure qui le rend possible. Un banc n'écrit jamais dans les vrais réglages ni dans le vrai journal de Vigyl : ses fichiers portent le suffixe .banc.", comment: "Explication d'une fiche de l'assistant, ecrite dans Vigyl et jamais par un modele"),
                               décision: "D19"),
        "rubrique.connexions": .init(titre: String(localized: "Les connexions à un modèle", comment: "Titre d'une fiche de l'assistant"),
                                    texte: String(localized: "Les modèles d'IA que tu as branchés à l'assistant. Aucune n'est branchée par défaut, et c'est voulu : sans modèle, Vigyl détecte exactement pareil, elle explique seulement moins bien. Un modèle branché explique, propose et traduit ; il ne décide jamais, sa sortie n'est que du texte affiché. Ce qui partirait vers un modèle en nuage est montré avant tout envoi, et rien ne part sans ton geste. Le compteur d'usage dit combien de jetons et de requêtes chaque connexion a coûté.", comment: "Explication d'une fiche de l'assistant, ecrite dans Vigyl et jamais par un modele"),
                                    décision: "D12"),
        "rubrique.log": .init(titre: String(localized: "Le log de débogage", comment: "Titre d'une fiche de l'assistant"),
                             texte: String(localized: "Ce que fait l'app, ligne par ligne, à coller tel quel dans un rapport. Live montre ce qui s'écrit maintenant, Aujourd'hui tout le fichier du jour, et les jours passés restent lisibles sur le disque. Effacer ne vide que Live. Copier met les lignes affichées dans le presse papiers, pour que les mêmes lignes n'aient jamais à être redonnées deux fois. Ce log n'est pas le journal chaîné : il sert à comprendre l'app, pas à prouver un fait.", comment: "Explication d'une fiche de l'assistant, ecrite dans Vigyl et jamais par un modele"),
                             décision: nil),
        "rubrique.réglages": .init(titre: String(localized: "Les réglages", comment: "Titre d'une fiche de l'assistant"),
                                  texte: String(localized: "La langue de Vigyl, la lecture détaillée des éléments d'ouverture, et le niveau de chaque genre de notification. Aucun réglage ne touche à ce que Vigyl MESURE : éteindre une notification ne fait perdre aucun fait, la ligne part au journal chaîné et la rubrique affiche l'élément. Plusieurs lignes ont leur propre explication au clic droit.", comment: "Explication d'une fiche de l'assistant, ecrite dans Vigyl et jamais par un modele"),
                                  décision: nil),

        "réglage.lecturedétaillée": .init(titre: String(localized: "Lecture détaillée des éléments d'ouverture", comment: "Titre d'une fiche de l'assistant"),
                                          texte: String(localized: "Désactivée, le capteur Démarrage lit les services de ta session par launchctl, sans aucune boîte. Au lancement, une autorisation par ouverture de Vigyl. À la demande, une par clic. Aucune position n'autorise une lecture périodique.", comment: "Explication d'une fiche de l'assistant, ecrite dans Vigyl et jamais par un modele"),
                                          décision: "D4"),
    ]

    static func entrée(_ clé: String) -> Entrée? { entrées[clé] }
}
