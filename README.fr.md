<p align="center">
  <img src="images/icon.png" width="128" alt="Icône de Vigyl, un œil bleu">
</p>

<h1 align="center">Vigyl</h1>

<p align="center">
  Un moniteur de sécurité et d'activité pour macOS, gratuit et open source.<br>
  Il regarde ce qui se passe sur ton Mac, et te l'explique avec des mots simples.
</p>

<p align="center">
  <a href="../../releases">Télécharger</a> ·
  <a href="#ce-quil-fait">Ce qu'il fait</a> ·
  <a href="#lassistant">L'assistant</a> ·
  <a href="#vie-privée">Vie privée</a> ·
  <a href="README.md">English</a>
</p>

<p align="center">
  <img src="images/overview.png" width="900" alt="L'accueil de Vigyl">
</p>

## En quoi Vigyl est différent

macOS fait tourner des centaines de programmes que tu n'as jamais ouverts. Leurs noms ne disent rien : `mds_stores`, `trustd`, `WindowServer`. La plupart des outils de sécurité te montrent cette liste, ou te demandent de cliquer Autoriser ou Refuser. Pour répondre, il faut déjà connaître macOS.

Vigyl prend le problème dans l'autre sens. **Il te dit ce que c'est, d'où ça vient, qui l'a signé, et si tu as quelque chose à faire.** Même si tu ne connais rien à macOS, tu comprends ce qui se passe sur ton Mac.

- **Il explique.** Clic droit sur un programme, un fichier ou une connexion, puis Expliquer.
- **Il ne t'interrompt pas avec des questions.** Pas de fenêtre Autoriser ou Refuser. Il note ce qu'il voit, et te prévient quand quelque chose paraît grave.
- **C'est toi qui décides.** Il coupe une app d'internet quand tu le demandes. Une seule exception, pour les portefeuilles crypto, décrite plus bas.
- **Il ne dit jamais « ton Mac est sain ».** Il dit ce qu'il a regardé. Un capteur qui ne voit pas est affiché aveugle, jamais en vert.

## L'assistant

<p align="center">
  <img src="images/assistant.png" width="900" alt="L'assistant répond : qu'est-ce que mds_stores, est-ce un virus ?">
</p>

Pose ta question avec tes mots, ou fais un clic droit sur une ligne puis Expliquer. Quelque chose de nouveau est apparu sur ton Mac et tu ne sais pas ce que c'est ? Demande.

Chaque réponse dit d'où elle vient :

- **Mesuré par Vigyl** : un fait lu sur ton Mac (signature, emplacement, programme parent, réseau).
- **Dit par un modèle, pas mesuré** : l'explication écrite par l'IA.

L'assistant est éteint tant que tu n'as pas branché de modèle. Il peut être local, avec **Ollama** ou **LM Studio**, et alors rien ne quitte ton Mac, ou utiliser ta propre clé ChatGPT, Claude, Gemini, Grok, Mistral ou Groq. Rien ne part sans un clic. Quand tu joins un fichier, les clés et les mots de passe sont masqués, et tu peux lire le texte exact avant l'envoi. L'IA ne peut rien supprimer, bloquer ni débloquer.

## Ce qu'il fait

**Réseau.** Chaque connexion sortante, par app et par destination, avec son débit. Un interrupteur coupe une app. Vigyl te dit quand une app parle pour la première fois.

<p align="center"><img src="images/network.png" width="820" alt="La rubrique Réseau"></p>

**Analyse virus.** Chaque programme ou archive que tu télécharges est vérifié tout seul, et tu peux déposer un fichier pour le vérifier. Sur ton Mac, les règles XProtect d'Apple lisent les programmes. Avec tes clés gratuites, son empreinte est cherchée chez VirusTotal et MalwareBazaar. Le fichier ne quitte jamais ton Mac. Chaque ligne dit aussi quelle app l'a apporté, et de quel site.

<p align="center"><img src="images/virus-scan.png" width="820" alt="La page Analyse virus"></p>

**Sécurité.** Les réglages de macOS qui gardent ton Mac et qui peut y entrer, ce qui démarre tout seul, les fichiers qui s'exécutent à l'ouverture d'un projet, et les apps qui portent la même identité.

<p align="center"><img src="images/security.png" width="820" alt="La page Sécurité"></p>

**Alertes.** Ce qui a changé sur ton Mac en 30 jours. Le rouge est dangereux, l'orange est un changement : était-ce toi ? Un clic répond. Une ligne modifiée du journal se voit.

<p align="center"><img src="images/alerts.png" width="820" alt="La page Alertes"></p>

**Presse-papiers.** Une attaque courante, appelée ClickFix : une page web te demande de copier une commande et de la coller dans le Terminal « pour prouver que tu es humain ». Vigyl reconnaît la forme de ces commandes **quand tu copies, avant que tu colles**. L'œil de la barre de menus devient rouge. Ce que tu copies n'est jamais écrit sur le disque.

<p align="center"><img src="images/alert.png" width="380" alt="Alerte : commande suspecte copiée"></p>

**Garde crypto (expérimental).** Vigyl retient qui signe chaque app de portefeuille. Si la signature change, ce que font les voleurs qui remplacent une app par une copie, il coupe le réseau de cette app et liste quoi faire, étape par étape. C'est la seule app qu'il coupe de lui même, et toi seul peux la débloquer. Il faut que l'extension réseau soit active. Il vérifie aussi les extensions de portefeuille de tes navigateurs, et quand une adresse que tu as copiée est remplacée par une autre, il vide le presse-papiers et te prévient. Il n'ouvre jamais ton coffre et ne demande jamais ta phrase de récupération.

<p align="center"><img src="images/crypto.png" width="820" alt="La rubrique Crypto"></p>

**Barre de menus.** CPU, GPU, mémoire, disque, réseau, batterie et plus. Un clic montre quelles apps s'en servent, et permet de quitter une app bloquée. Aussi la batterie de tes AirPods, de ta souris, de ton clavier, de l'iPhone, de l'iPad et de l'Apple Watch, et les icônes dont tu n'as pas besoin rangées sous l'œil.

<p align="center"><img src="images/widgets.png" width="820" alt="Les widgets de la barre de menus"></p>

**Nettoyer.** Retrouver ce qui ne sert plus : restes des apps retirées, dossiers qu'aucune app ne réclame, caches, ce que tes projets savent refaire, doublons exacts, gros fichiers et apps que tu n'ouvres plus, simulateurs. Chaque ligne dit depuis quand elle dort et ce que Vigyl en conclut : tu peux l'effacer, se refait tout seul, regarde avant, ou sert en ce moment. Tu coches, et tout part à la corbeille. Tes apps sont triées par dernière ouverture, et tu peux en désinstaller plusieurs d'un coup, avec ce qu'elles ont laissé. Les dossiers de portefeuilles, de clés et de mots de passe ne sont jamais proposés. Un doute sur un gros dossier ? Clique « C'est quoi ? » : Vigyl montre ce qu'elle en sait, et tu peux demander à l'IA si tu peux l'effacer.

<p align="center"><img src="images/cleanup.png" width="820" alt="La page Nettoyer"></p>

**Historique du disque.** Tout ce qui s'est ajouté sur ton Mac, jour par jour, avec l'heure et la taille, et si c'est encore là ou effacé depuis. Une courbe suit ta place libre. Vigyl peut te prévenir quand tu perds plus de 10, 20 ou 50 Go en un jour.

**Développement.** Au même endroit : les vieilles compilations d'Xcode, les archives remplacées par un build plus récent, les fichiers système copiés de tes appareils, et les simulateurs qui ne peuvent plus démarrer.

<p align="center"><img src="images/space.png" width="820" alt="Historique du disque"></p>

**Et aussi :** les accès à distance, la performance, la liste des programmes et qui les a lancés, et un dossier d'incident.

## Endpoint Security, accordée par Apple

macOS ne donne ses événements de sécurité en temps réel qu'aux apps autorisées par Apple. **Apple a accordé cette autorisation (`com.apple.developer.endpoint-security.client`) à Vigyl en décembre 2026**, sur demande.

L'extension qui s'en sert est incluse, et encore en test : aujourd'hui, les capteurs décrits plus haut n'en dépendent pas. Elle reçoit des notifications, et ne bloque jamais un programme. C'est une permission technique, pas un avis d'Apple sur Vigyl.

## Installer

**Il faut** macOS 27 ou plus récent, sur un Mac à puce Apple.

1. Télécharge `Vigyl-….dmg` dans la [dernière version](../../releases/latest).
2. Ouvre le DMG, glisse **Vigyl** sur **Applications**, puis ouvre la depuis là.
3. Pour la rubrique Réseau, macOS te demande d'autoriser l'extension réseau dans Réglages Système.

Vigyl est signée avec un Developer ID et notarisée par Apple. Elle est en français et en anglais. Quand une nouvelle version sort, elle la propose : clic droit sur l'œil, puis Mettre à jour.

**C'est une première version.** Elle tourne tous les jours sur le Mac de son auteur, et sur peu d'autres pour l'instant. Si quelque chose cloche, ouvre Retours, à côté des Réglages, pour le signaler en privé, ou [ouvre un ticket](../../issues/new/choose).

## Vie privée

- Pas de compte, pas de télémétrie, pas de serveur.
- Le journal, les réglages et la quarantaine restent sur ton Mac.
- Vigyl utilise internet pour quatre choses. L'IA en ligne que tu branches et la vérification des empreintes sont éteintes tant que tu ne les as pas réglées. Une fois par jour, il demande à GitHub le numéro de la dernière version, et n'envoie rien d'autre. Ça se coupe dans les Réglages. Et quand tu signales un problème ou proposes une idée depuis Vigyl, ça passe par l'iCloud d'Apple. Les signalements sont privés : toi seul et le développeur les lisez. Le log technique joint ne contient ni ton nom, ni tes fichiers, ni les sites que tes apps contactent, et un interrupteur permet de ne pas le joindre. Les idées sont publiques. Si tu n'ouvres jamais cette page, Vigyl ne contacte jamais iCloud.
- Les clés d'API sont dans le trousseau de macOS.
- Vigyl ne demande jamais ton mot de passe. Une fenêtre qui le fait en son nom n'est pas Vigyl. Quand tu désinstalles une app qui appartient au système, c'est le Finder qui le demande, en son nom, et Vigyl ne le voit jamais.

## Limites

- Vigyl n'est pas un antivirus, et ne remplace pas les protections de macOS.
- Un programme qui contrôle déjà tout le Mac peut aveugler n'importe quel outil de sécurité, celui ci compris.
- Une explication écrite par une IA peut être fausse. C'est pour ça qu'elle est étiquetée.

## Apps proches

Si tu utilises ou cherches l'une d'elles, Vigyl couvre une partie de ce qu'elles font, dans une seule app : [LuLu](https://github.com/objective-see/LuLu) ou Little Snitch pour les connexions, [Stats](https://github.com/exelban/stats) ou iStat Menus pour la barre de menus, [Pearcleaner](https://github.com/alienator88/Pearcleaner) ou CleanMyMac pour le ménage. Chacune va plus loin dans son domaine. Vigyl n'est lié à aucune d'elles.

## Licence

[GPL-3.0](LICENSE). Vigyl inclut [YARA-X](https://github.com/VirusTotal/yara-x) (BSD 3 clauses). Le nom Vigyl et son icône ne sont pas couverts par la licence.

<sub>Les captures montrent la vraie app, avec des données d'exemple.</sub>
