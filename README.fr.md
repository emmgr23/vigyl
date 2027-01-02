<p align="center">
  <img src="images/icon.png" width="96" alt="Icône de Vigyl, un œil bleu">
</p>

<h1 align="center">Vigyl</h1>

<p align="center">
  Un moniteur de sécurité et d'activité pour macOS, gratuit et open source.<br>
  Il regarde ce qui se passe sur ton Mac, et te l'explique avec des mots simples.
</p>

<p align="center">
  <a href="../../releases/latest"><b>Télécharger</b></a> ·
  <a href="#installer">Installer</a> ·
  <a href="#vie-privée">Vie privée</a> ·
  <a href="README.md">English</a>
</p>

https://github.com/user-attachments/assets/73bb8f3e-cbbc-4903-a12d-b27233297240

## Tout ce que Vigyl sait faire

<table>
  <tr>
    <td width="33%" valign="top"><a href="#assistant-ia"><b>Assistant IA</b></a><br>Demande ce qu'est un programme, un processus, un fichier ou une connexion, et à quoi ça sert. Il répond simplement.</td>
    <td width="33%" valign="top"><a href="#que-se-passe-t-il-"><b>Que se passe-t-il ?</b></a><br>Ton Mac est bizarre. Un bouton l'examine et te dit quoi faire.</td>
    <td width="33%" valign="top"><a href="#réseau"><b>Réseau</b></a><br>Vois quelle app parle à internet. Un interrupteur la coupe.</td>
  </tr>
  <tr>
    <td width="33%" valign="top"><a href="#analyse-virus"><b>Analyse virus</b></a><br>Chaque programme téléchargé est vérifié. Dépose un fichier pour le vérifier.</td>
    <td width="33%" valign="top"><a href="#fausses-commandes-clickfix"><b>Fausses commandes</b></a><br>Te prévient quand tu copies une commande dangereuse, avant de coller.</td>
    <td width="33%" valign="top"><a href="#garde-crypto-expérimental"><b>Garde crypto</b></a><br>Surveille tes portefeuilles, leurs extensions et les adresses copiées.</td>
  </tr>
  <tr>
    <td width="33%" valign="top"><a href="#alertes"><b>Alertes</b></a><br>Ce qui a changé en 30 jours. Était-ce toi ? Un clic.</td>
    <td width="33%" valign="top"><a href="#démarrage"><b>Démarrage</b></a><br>Ce qui se lance tout seul. Désactive, puis réactive.</td>
    <td width="33%" valign="top"><a href="#défenses"><b>Défenses</b></a><br>Neuf protections de macOS, vérifiées et expliquées.</td>
  </tr>
  <tr>
    <td width="33%" valign="top"><a href="#accès-à-distance"><b>Accès à distance</b></a><br>Qui se connecte à ton Mac, et les nouveaux comptes.</td>
    <td width="33%" valign="top"><a href="#exécution-auto"><b>Exécution auto</b></a><br>Les fichiers qui lancent du code quand tu ouvres un projet.</td>
    <td width="33%" valign="top"><a href="#identités-dapps"><b>Identités d'apps</b></a><br>Deux apps qui portent la même identité sans le même éditeur.</td>
  </tr>
  <tr>
    <td width="33%" valign="top"><a href="#performance"><b>Performance</b></a><br>Pourquoi ton Mac rame, et quelle app en est la cause.</td>
    <td width="33%" valign="top"><a href="#mesures-dans-la-barre-de-menus"><b>Mesures dans la barre de menus</b></a><br>CPU, GPU, mémoire, disque, réseau, chaleur, ventilateurs et plus. Un clic montre quelle app est derrière.</td>
    <td width="33%" valign="top"><a href="#cacher-des-icônes-de-la-barre-de-menus"><b>Cacher des icônes de la barre de menus</b></a><br>Trop d'icônes en haut de l'écran ? Cache celles que tu veux, comme avec Bartender. Un clic les montre.</td>
  </tr>
  <tr>
    <td width="33%" valign="top"><a href="#mesures-dans-la-barre-de-menus"><b>Batteries</b></a><br>AirPods et leur boîtier, souris, clavier, iPhone, iPad et Apple Watch, dans la barre de menus.</td>
    <td width="33%" valign="top"><a href="#nettoyer"><b>Nettoyer</b></a><br>Restes, caches, doublons et gros fichiers, à la corbeille.</td>
    <td width="33%" valign="top"><a href="#désinstaller"><b>Désinstaller</b></a><br>Plusieurs apps d'un coup, avec ce qu'elles ont laissé.</td>
  </tr>
  <tr>
    <td width="33%" valign="top"><a href="#historique-du-disque"><b>Historique du disque</b></a><br>Ce qui a pris ta place, jour par jour.</td>
    <td width="33%" valign="top"><a href="#pour-les-développeurs"><b>Pour les développeurs</b></a><br>Vieux builds d'Xcode, archives, simulateurs, fichiers d'appareils.</td>
    <td width="33%" valign="top"><a href="#geler-la-scène"><b>Geler la scène</b></a><br>Tu penses que quelque chose est entré ? Garde une photo complète de ton Mac à cet instant.</td>
  </tr>
</table>

<p align="center">
  <img src="images/overview.png" width="900" alt="L'accueil de Vigyl">
</p>

## En quoi il est différent

macOS fait tourner des centaines de programmes que tu n'as jamais ouverts : `mds_stores`, `trustd`, `WindowServer`. La plupart des outils de sécurité te montrent cette liste, ou te demandent de cliquer Autoriser ou Refuser. Pour répondre, il faut déjà connaître macOS.

- **Il explique.** Ce que c'est, d'où ça vient, qui l'a signé, et si tu as quelque chose à faire.
- **Il ne t'interrompt pas avec des questions.** Pas de fenêtre Autoriser ou Refuser. Il note ce qu'il voit, et te prévient quand quelque chose paraît grave.
- **C'est toi qui décides.** Il coupe une app d'internet quand tu le demandes. Seule exception : une app de portefeuille dont la signature a changé.
- **Il ne dit jamais « ton Mac est sain ».** Il dit ce qu'il a regardé. Un capteur qui ne voit pas est affiché aveugle, jamais en vert.

---

# En détail

## Assistant IA

<p align="center">
  <img src="images/assistant.png" width="900" alt="L'assistant répond : mon Mac rame et je vois mds_stores, est-ce un virus ?">
</p>

Ton Mac fait tourner des centaines de processus, avec des noms comme `mds_stores` ou `trustd`. Quand tu en vois un que tu ne connais pas, fais un clic droit dessus dans Vigyl, puis **Expliquer**. Tu apprends ce que c'est, à quoi il sert, d'où il vient, et si tu as quelque chose à faire.

Ça marche sur presque chaque ligne de l'app : un processus, une connexion, un fichier, un réglage, une alerte, un dossier. Tu peux aussi écrire ta question avec tes mots. Chaque réponse dit d'où elle vient :

- **Mesuré par Vigyl** : un fait lu sur ton Mac, comme la signature, l'emplacement, le programme parent ou le réseau. Tu as cette partie même sans aucune IA.
- **Dit par un modèle, pas mesuré** : l'explication écrite par l'IA.

**Tu choisis l'IA.** Une IA locale, avec **Ollama** ou **LM Studio**, et rien ne quitte ton Mac. Ou ta propre clé **ChatGPT, Claude, Gemini, Grok, Mistral ou Groq**, ou toute API compatible. Plusieurs ont un palier gratuit. Tant que tu n'en branches pas, l'IA est éteinte.

**Pose une question sur ton Mac.** Une question générale part avec un court résumé : alertes, mémoire, processeur, chaleur, place libre. Une question sur le disque part avec ce que Vigyl a mesuré, y compris les noms des dossiers et des gros fichiers. La conversation te montre ce bilan du disque. Avec une IA locale, il reste sur ton Mac.

**Tu peux déposer un fichier** dans la conversation. Les clés et les mots de passe reconnus sont masqués avant, et tu peux lire le texte exact qui part. Si le fichier cache des ordres pour l'IA, Vigyl te les signale.

**Elle reste à sa place.** Rien ne part sans un clic. L'IA ne peut rien supprimer, bloquer ni débloquer. Les boutons sous une réponse viennent de Vigyl, pas de l'IA.

### Que se passe-t-il ?

Le bouton bleu de l'accueil. Vigyl rassemble tout ce qu'il mesure, te dit ce qui ne va pas avec des mots simples, et te donne les boutons utiles, comme quitter l'app qui prend toute la mémoire. Ça marche sans IA, et tu peux ensuite lui en demander plus.

## Réseau

<p align="center">
  <img src="images/network.png" width="820" alt="La rubrique Réseau">
</p>

Chaque connexion, par app et par destination, avec son débit et son total depuis minuit. Clique une app pour voir les serveurs à qui elle parle.

- **Un interrupteur coupe une app**, avec ses programmes assistants. Vigyl compte ce qu'il a arrêté.
- **Première fois** : Vigyl te dit quand une app parle à internet pour la première fois.
- **Recherche** par app, adresse ou port.

Il faut l'extension réseau de Vigyl, que macOS te demande d'autoriser une fois.

## Analyse virus

<p align="center">
  <img src="images/virus-scan.png" width="820" alt="La page Analyse virus">
</p>

Chaque programme ou archive que tu télécharges est vérifié tout seul. Tu peux aussi déposer n'importe quel fichier.

- **Sur ton Mac** : les règles XProtect d'Apple, lues avec le moteur YARA-X.
- **En ligne, si tu ajoutes tes clés gratuites** : son empreinte (SHA-256) est cherchée chez **VirusTotal**, qui réunit environ 70 antivirus, et chez **MalwareBazaar**. Le fichier ne quitte jamais ton Mac.
- **D'où il vient** : quelle app l'a apporté, quand, et de quel site.

« Personne ne le reconnaît » est une mesure, pas la promesse que le fichier est sûr. Vigyl le dit.

## Fausses commandes (ClickFix)

<p align="center">
  <img src="images/alert.png" width="820" alt="Alerte : commande suspecte copiée">
</p>

Une attaque courante : une page web te demande de copier une commande et de la coller dans le Terminal « pour prouver que tu es humain ». Vigyl reconnaît la forme de ces commandes **quand tu copies, avant que tu colles**. L'œil de la barre de menus devient rouge et te montre la vraie commande. Ce que tu copies n'est jamais écrit sur le disque.

## Garde crypto (expérimental)

<p align="center">
  <img src="images/crypto.png" width="820" alt="Garde crypto : une app de portefeuille coupée du réseau, avec quoi faire étape par étape">
</p>

- **Tes apps de portefeuille.** Vigyl retient qui signe chacune. Si la signature change, ce que font les voleurs qui remplacent une app par une copie, il coupe le réseau de cette app et liste quoi faire, étape par étape. C'est la seule app qu'il coupe de lui-même, et toi seul peux la débloquer. Il faut l'extension réseau.
- **Tes extensions de portefeuille.** Il vérifie celles de tes navigateurs, et te prévient si une fausse imite un portefeuille connu.
- **L'adresse que tu copies.** Si une autre la remplace juste après, Vigyl vide le presse-papiers et te prévient.

Il n'ouvre jamais ton coffre, et ne demande jamais ta phrase de récupération.

Pas de crypto ? Éteins cette page dans **Réglages** : elle disparaît, et Vigyl ne surveille plus les portefeuilles ni les adresses que tu copies.

## Alertes

<p align="center">
  <img src="images/alerts.png" width="820" alt="La page Alertes">
</p>

Ce qui a changé sur ton Mac en 30 jours. Le rouge est dangereux, l'orange est un changement : était-ce toi ? Un clic répond.

Chaque ligne du journal porte l'empreinte de la précédente : une ligne changée ou retirée après coup se voit. Tu choisis ce qui te prévient, genre par genre : éteint, silencieux, ou avec le son.

## Sécurité

### Défenses

<p align="center">
  <img src="images/defenses.png" width="820" alt="Défenses : neuf contrôles">
</p>

Intégrité du système, FileVault, Gatekeeper, règles XProtect, pare-feu d'Apple, session à distance, compte administrateur, mode Isolement, mises à jour automatiques. Clique pour savoir à quoi ça sert. Quand l'une demande ton attention, Vigyl ouvre la bonne page des Réglages Système.

### Démarrage

<p align="center">
  <img src="images/security.png" width="820" alt="Démarrage : ce qui se lance tout seul">
</p>

Agents, démons, éléments d'ouverture, tâches planifiées, profils de shell et extensions système. Vigyl te prévient quand un nouveau apparaît. Tu peux désactiver ceux de ta session en un clic, et les restaurer. Pour ceux du système, il te montre les étapes.

### Exécution auto

Certains fichiers lancent du code quand tu ouvres un projet ou installes un paquet : `mcp.json`, scripts npm, réglages git qui lancent des hooks, tâches d'éditeur, réglages des outils d'IA qui codent. Vigyl les trouve, te dit ce qu'ils lancent, et te prévient quand l'un d'eux change.

### Identités d'apps

macOS accroche tes autorisations à l'identifiant d'une app. Vigyl te montre quand deux apps portent le même sans venir du même éditeur.

### Accès à distance

Les sessions ouvertes, les accès à distance allumés, les nouveaux comptes et administrateurs. Vigyl te dit quand quelqu'un se connecte à ton Mac depuis une autre machine.

## Performance

<p align="center">
  <img src="images/performance.png" width="820" alt="La page Performance">
</p>

Le processeur, l'affichage, la pression mémoire et la chaleur, avec l'app responsable.

- **Mon Mac rame maintenant** : un clic garde une photo de l'instant, pour voir ce qui tournait.
- **Mémoire** : qui la tient, avec Quitter et Forcer à quitter.
- **Processus** : chaque programme qui tourne, et lequel l'a lancé.

## Mesures dans la barre de menus

<p align="center">
  <img src="images/widgets.png" width="820" alt="Les widgets de la barre de menus">
</p>

**Quinze widgets au choix** : CPU, GPU, mémoire, disque, réseau, température, ventilateurs, consommation, batterie, accessoires, temps depuis le démarrage, micro utilisé, connexions coupées aujourd'hui, apps entendues pour la première fois, portefeuilles. Un clic montre quelles apps sont derrière, et permet de quitter une app bloquée. Tu choisis l'ordre, les couleurs, un chiffre ou un graphique.

**Batteries** : AirPods, chaque côté et le boîtier, souris, clavier, iPhone, iPad et Apple Watch.

### Cacher des icônes de la barre de menus

<p align="center">
  <img src="images/menu-bar.png" width="820" alt="La page Barre de menus">
</p>

Si tu connais Bartender ou Ice, c'est la même idée. Glisse l'icône de chaque app où tu la veux :

- **Barre de menus** : elle reste visible.
- **Sous l'œil** : elle est cachée, et attend dans le panneau de l'icône de Vigyl, l'œil. Clique dessus pour t'en servir, ou montre les toutes pendant quelques secondes.
- **Jamais** : elle reste cachée.

Vigyl se sert de l'interrupteur que macOS a pour chaque app : il n'a pas besoin d'enregistrer ton écran. Les icônes sous l'œil reviennent quand tu quittes Vigyl. Il faut l'accès complet au disque, et l'ordre des icônes ne change pas : c'est macOS qui le règle, avec ⌘ et glisser.

## Nettoyer

<p align="center">
  <img src="images/cleanup.png" width="820" alt="La page Nettoyer">
</p>

Restes des apps retirées, dossiers qu'aucune app ne réclame, caches, doublons exacts, gros fichiers, vieux installeurs. Chaque ligne dit depuis quand elle dort, et ce que Vigyl en conclut : **tu peux l'effacer**, **se refait tout seul**, **regarde avant**, ou **sert en ce moment**.

Tu coches, et tout part à la corbeille. Les dossiers de portefeuilles, de clés et de mots de passe ne sont jamais proposés. Un doute ? Clique **C'est quoi ?**

### Désinstaller

<p align="center">
  <img src="images/uninstall.png" width="820" alt="L'onglet Désinstaller">
</p>

Tes apps, triées par dernière ouverture. Retires-en plusieurs d'un coup. Avant que quoi que ce soit parte, Vigyl te montre ce que chacune a laissé ailleurs.

### Historique du disque

<p align="center">
  <img src="images/space.png" width="820" alt="Historique du disque">
</p>

Tout ce qui s'est ajouté sur ton Mac, jour par jour, avec l'heure et la taille, et si c'est encore là. Une courbe suit ta place libre. Vigyl peut te prévenir quand tu perds plus de 10, 20 ou 50 Go en un jour. Tu peux aussi demander à l'assistant ce qui a pris ta place et ce que tu peux récupérer.

### Pour les développeurs

Au même endroit : les vieux builds d'Xcode, les archives remplacées par une plus récente, les fichiers système copiés de tes appareils, les simulateurs qui ne peuvent plus démarrer, les caches de paquets et les modèles d'IA téléchargés.

## Geler la scène

Tu penses que quelque chose est entré ? Un bouton garde un instantané du disque et écrit un dossier : programmes, démarrage, fichiers récents, réglages et dernières lignes du journal, tels qu'ils étaient à cet instant. Tu peux le relire plus tard, ou le donner à quelqu'un qui peut t'aider.

---

## Installer

**Il faut** macOS 27 ou plus récent, sur un Mac à puce Apple.

1. Télécharge `Vigyl-….dmg` dans la [dernière version](../../releases/latest).
2. Ouvre le DMG, glisse **Vigyl** sur **Applications**, puis ouvre-le depuis là.
3. Pour la rubrique Réseau, macOS te demande d'autoriser l'extension réseau dans Réglages Système.

Vigyl est signé avec un Developer ID et notarisé par Apple. Il est en français et en anglais. Quand une nouvelle version sort, il la propose : clic droit sur l'œil, puis Mettre à jour.

**C'est une première version.** Elle tourne tous les jours sur le Mac de son auteur, et sur peu d'autres pour l'instant. Si quelque chose cloche, ou si tu as une idée, ouvre **Aide**, à côté des Réglages : il y a une page pour signaler un problème, et une pour les idées. Tu écris directement au développeur, et la réponse arrive dans l'app. Tu peux aussi [ouvrir un ticket](../../issues/new/choose).

## Vie privée

- **Pas de compte, pas de télémétrie, pas de serveur.** Le journal, les réglages et la quarantaine restent sur ton Mac.
- **Vigyl utilise internet pour quatre choses**, et rien d'autre :
  - l'IA en ligne que tu branches, éteinte tant que tu ne l'as pas réglée ;
  - la recherche d'empreintes d'Analyse virus, éteinte tant que tu n'as pas ajouté de clé ;
  - une fois par jour, il demande à GitHub le numéro de la dernière version. Ça se coupe dans les Réglages ;
  - les pages Signaler un problème et Idées, dans Aide, par l'iCloud d'Apple. Si tu ne les ouvres jamais, Vigyl ne contacte jamais iCloud.
- **Les signalements sont privés** : toi seul et le développeur les lisez. Le log technique joint ne contient ni ton nom, ni tes fichiers, ni les sites que tes apps contactent, et un interrupteur permet de ne pas le joindre. Les idées sont publiques.
- **Les clés d'API** sont dans le trousseau de macOS.
- **Vigyl ne demande jamais ton mot de passe.** Une fenêtre qui le fait en son nom n'est pas Vigyl. Quand tu désinstalles une app qui appartient au système, c'est le Finder qui le demande, en son nom, et Vigyl ne le voit jamais.

## Endpoint Security, accordée par Apple

macOS ne donne ses événements de sécurité en temps réel qu'aux apps autorisées par Apple. **Apple a accordé cette autorisation (`com.apple.developer.endpoint-security.client`) à Vigyl en décembre 2026**, sur demande.

L'extension qui s'en sert est incluse, et encore en test : aujourd'hui, les fonctions décrites plus haut n'en dépendent pas. Elle reçoit des notifications, et ne bloque jamais un programme. C'est une permission technique, pas un avis d'Apple sur Vigyl.

## Limites

- Vigyl n'est pas un antivirus, et ne remplace pas les protections de macOS.
- Un programme qui contrôle déjà tout le Mac peut aveugler n'importe quel outil de sécurité, celui-ci compris.
- Une explication écrite par une IA peut être fausse. C'est pour ça qu'elle est étiquetée.

## Apps proches

Si tu utilises ou cherches l'une d'elles, Vigyl couvre une partie de ce qu'elles font, dans une seule app : [LuLu](https://github.com/objective-see/LuLu) ou Little Snitch pour les connexions, [Stats](https://github.com/exelban/stats) ou iStat Menus pour les mesures de la barre de menus, Bartender ou [Ice](https://github.com/jordanbaird/Ice) pour cacher des icônes, [Pearcleaner](https://github.com/alienator88/Pearcleaner) ou CleanMyMac pour le ménage. Chacune va plus loin dans son domaine. Vigyl n'est lié à aucune d'elles.

## Le construire toi-même

Swift, SwiftUI, Xcode 27. Voir [CONTRIBUTING.md](CONTRIBUTING.md). Une faille ? Lis [SECURITY.md](SECURITY.md) avant d'ouvrir un ticket.

## Autres apps du même développeur

[Gramatix](https://github.com/emmgr23/Gramatix) (open source) · [Eko](https://github.com/emmgr23/Eko) (open source) · [Remote Desktop](https://apps.apple.com/app/id6825457720) · [NabuKey](https://apps.apple.com/app/id6807318805) · [Silim](https://apps.apple.com/app/id6804481963) · [Plasma Ball](https://apps.apple.com/app/id6807157622) · [Calib](https://apps.apple.com/app/id6832501235) · [Synapsdex](https://chromewebstore.google.com/detail/synapsdex/dlbcdaecibhalkjebnjoaklfmakjfoml) · [emmgr.dev](https://emmgr.dev/apps)

## Licence

[GPL-3.0](LICENSE). Vigyl inclut [YARA-X](https://github.com/VirusTotal/yara-x) (BSD 3 clauses). Le nom Vigyl et son icône ne sont pas couverts par la licence.

<sub>Les captures montrent la vraie app, avec des données d'exemple.</sub>
