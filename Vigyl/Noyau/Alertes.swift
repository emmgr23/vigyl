//  Alertes.swift
//  Vigyl

import Foundation

nonisolated enum TexteDAlerte {
    /// Le préfixe des notifications GRAVES. Une notification ne peut pas être rouge : c'est le mot
    /// qui porte l'urgence, et l'icône de la barre de menus qui porte la couleur.
    static func grave(_ titre: String) -> String {
        String(localized: "Attention : \(titre)", comment: "Titre d'une notification grave")
    }

    // MARK: Commande copiée

    static var copieTitre: String { String(localized: "Commande suspecte copiée", comment: "Alerte de l'accueil, presse-papiers") }
    static var copieÉtiquette: String { String(localized: "arnaque possible", comment: "Étiquette d'une alerte de l'accueil") }
    static var copiePourquoi: String { String(localized: "Tu as copié une commande de Terminal qui porte les marques d'une arnaque : elle se cache, s'enchaîne, ou demande des droits. Vigyl ne l'écrit nulle part : il la garde en mémoire pour te la montrer, jusqu'à ce que tu quittes Vigyl.", comment: "Alerte de l'accueil, presse-papiers") }
    static var copieConseil: String { String(localized: "Ne la colle pas dans le Terminal. Si un site ou un message t'a demandé de la coller pour « réparer » ou « vérifier » quelque chose, c'est très probablement une arnaque.", comment: "Conseil d'une alerte de l'accueil, presse-papiers") }

    // MARK: Règle d'Apple

    static var règleÉtiquette: String { String(localized: "reconnu par Apple", comment: "Étiquette d'une alerte de l'accueil") }
    static var règlePourquoi: String { String(localized: "Une règle d'Apple contre les logiciels malveillants a réagi sur ce fichier. Ce n'est pas une preuve, mais c'est le signal le plus fort que Vigyl puisse donner sur un fichier.", comment: "Alerte de l'accueil, règle d'Apple") }
    static var règleConseil: String { String(localized: "Ne l'ouvre pas tant que tu ne sais pas d'où il vient. Clique pour voir la règle et l'endroit où il est rangé.", comment: "Conseil d'une alerte de l'accueil, règle d'Apple") }

    // MARK: Programme téléchargé

    static func arrivéePourquoi(téléchargéPar: String?) -> String {
        téléchargéPar.map { String(localized: "Un programme vient d'arriver par le réseau, téléchargé par \($0). Il peut s'exécuter sur ton Mac.", comment: "Point d'attention de l'accueil, arrivée") }
            ?? String(localized: "Un programme vient d'arriver par le réseau. Il peut s'exécuter sur ton Mac.", comment: "Point d'attention de l'accueil, arrivée")
    }
    static var arrivéeConseil: String { String(localized: "Si c'est toi qui l'as téléchargé, clique « C'était moi ». Sinon, ne l'ouvre pas et regarde d'où il vient dans Analyse virus.", comment: "Conseil d'un point d'attention de l'accueil, arrivée") }

    // MARK: Démarrage

    static var démarrageNouveauConseil: String { String(localized: "Un programme s'est installé pour se relancer tout seul à chaque démarrage. Si tu viens d'installer une application, c'est sans doute elle. Sinon, regarde le de près : c'est aussi la première chose que fait un logiciel malveillant pour rester sur un Mac.", comment: "Conseil d'un point d'attention de l'accueil, démarrage nouveau") }
    static var démarrageModifiéConseil: String { String(localized: "Un programme qui se relance tout seul a changé. Une mise à jour fait ça ; clique pour voir ce qui a changé.", comment: "Conseil d'un point d'attention de l'accueil, démarrage modifié") }

    // MARK: Exécution automatique, identités, réseau

    static var surfaceConseil: String { String(localized: "Un fichier que ton Mac exécute de lui-même (réglages du Terminal, configuration d'un outil) a changé. Si ce n'est pas toi ou une installation que tu viens de faire, clique pour voir la différence ligne par ligne.", comment: "Conseil d'un point d'attention de l'accueil, exécution automatique") }
    static var identitéConseil: String { String(localized: "Deux applications se présentent à macOS sous le même nom sans venir du même éditeur. Une copie piégée d'une application connue ressemble à ça. Clique pour voir les deux et garder la bonne.", comment: "Conseil d'un point d'attention de l'accueil, identité partagée") }
    // MARK: Accès à distance (capteur 9)

    static func sessionÀDistanceTitre(_ utilisateur: String, _ hôte: String) -> String {
        String(localized: "Session ouverte sur ce Mac depuis \(hôte), compte \(utilisateur)", comment: "Titre d'une alerte d'accès à distance")
    }
    static func connexionTitre(_ porte: String, _ distante: String) -> String {
        String(localized: "Quelqu'un est connecté à ce Mac : \(porte), depuis \(distante)", comment: "Titre d'une alerte d'accès à distance")
    }
    static func compteAjoutéTitre(_ nom: String) -> String {
        String(localized: "Un compte est apparu sur ce Mac : \(nom)", comment: "Titre d'une alerte d'accès à distance")
    }
    static func administrateurAjoutéTitre(_ nom: String) -> String {
        String(localized: "\(nom) est devenu administrateur de ce Mac", comment: "Titre d'une alerte d'accès à distance")
    }
    static var intrusionÉtiquette: String { String(localized: "accès", comment: "Étiquette d'une alerte d'accès à distance") }
    static var intrusionPourquoi: String { String(localized: "Ce n'était pas là au passage précédent de Vigyl. Une personne qui entre ou un compte qui apparaît, c'est ce que fait quelqu'un qui veut garder la main sur un Mac.", comment: "Phrase d'une alerte d'accès à distance") }
    static var intrusionConseil: String { String(localized: "Si c'est toi, depuis un autre appareil, ou un compte que tu viens de créer, clique « Vu ». Sinon : Réglages Système, Général, Partage, coupe ce qui est allumé ; puis Utilisateurs et groupes pour regarder le compte ; et change le mot de passe de ta session.", comment: "Conseil d'une alerte d'accès à distance") }

    static var premièreParoleConseil: String { String(localized: "Si tu viens d'installer ou d'ouvrir cette application, c'est normal. Sinon, regarde dans Réseau à qui elle parle, et coupe la si tu ne la connais pas.", comment: "Conseil du journal de bord, première parole") }

    // MARK: Protections de macOS

    static func protectionConseil(_ id: String) -> String {
        switch id {
        case "sip": String(localized: "La protection d'intégrité du système est coupée : un programme qui obtient ton mot de passe peut modifier macOS lui-même. Si tu ne l'as pas coupée exprès, réactive la depuis le mode de récupération (commande csrutil enable).", comment: "Conseil d'une protection de macOS")
        case "filevault": String(localized: "Ton disque n'est pas chiffré : quelqu'un qui prend ton Mac lit tes fichiers sans mot de passe. Active FileVault dans Réglages Système, Confidentialité et sécurité.", comment: "Conseil d'une protection de macOS")
        case "gatekeeper": String(localized: "Gatekeeper est coupé : macOS laisse s'ouvrir des applications que personne n'a vérifiées. Remets le dans Réglages Système, Confidentialité et sécurité.", comment: "Conseil d'une protection de macOS")
        case "xprotect": String(localized: "Les règles d'Apple contre les logiciels malveillants ne sont pas à jour. Lance les mises à jour dans Réglages Système, Général, Mise à jour de logiciels.", comment: "Conseil d'une protection de macOS")
        case "parefeu": String(localized: "Le pare-feu de macOS est éteint : rien ne refuse les connexions qui arrivent de l'extérieur vers tes applications. Allume le dans Réglages Système, Réseau, Coupe-feu.", comment: "Conseil d'une protection de macOS")
        case "ssh": String(localized: "Ton Mac accepte les connexions à distance par le port 22 : quelqu'un qui connaît ton mot de passe peut s'y connecter depuis un autre ordinateur. Si tu ne t'y connectes pas toi-même à distance, coupe « Session à distance » dans Réglages Système, Général, Partage.", comment: "Conseil d'une protection de macOS")
        case "admin": String(localized: "Le compte que tu utilises tous les jours est administrateur : un programme à qui tu donnes ton mot de passe obtient tout le Mac. C'est courant ; le plus sûr est un compte standard au quotidien et un compte administrateur à part.", comment: "Conseil d'une protection de macOS")
        case "isolement": String(localized: "Le mode Isolement sert aux personnes visées personnellement par des attaquants. Si ce n'est pas ton cas, tu peux le laisser éteint.", comment: "Conseil d'une protection de macOS")
        case "maj": String(localized: "macOS ne cherche pas ses mises à jour tout seul, et la plupart des failles se corrigent par là. Active la recherche automatique dans Réglages Système, Général, Mise à jour de logiciels.", comment: "Conseil d'une protection de macOS")
        default: String(localized: "Une protection de macOS n'est pas dans l'état conseillé. Clique pour voir pourquoi elle compte et où la régler.", comment: "Conseil d'un point d'attention de l'accueil, protection du système")
        }
    }
}

nonisolated extension Notification.Name {
    /// Un clic sur une notification de Vigyl : la fenêtre s'ouvre sur l'accueil.
    static let vigylOuvreLAccueil = Notification.Name("com.emm.Vigyl.ouvreLAccueil")
    static let vigylOuvreLesRetours = Notification.Name("com.emm.Vigyl.ouvreLesRetours")
}
