<p align="center">
  <img src="images/icon.png" width="128" alt="Icône de Vigyl, un œil bleu">
</p>

<h1 align="center">Vigyl</h1>

<p align="center">
  Un moniteur de sécurité et d'activité pour macOS, gratuit et open source.<br>
  Il regarde ce qui se passe sur ton Mac, et te l'explique avec des mots simples.
</p>

<p align="center">
  <a href="../../releases/latest">Télécharger</a> ·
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

**Presse-papiers.** Une attaque courante, appelée ClickFix : une page web te demande de copier une commande et de la coller dans le Terminal « pour prouver que tu es humain ». Vigyl reconnaît la forme de ces commandes **quand tu copies, avant que tu colles**. L'œil de la barre de menus devient rouge. Ce que tu copies n'est jamais écrit sur le disque.

<p align="center"><img src="images/alert.png" width="380" alt="Alerte : commande suspecte copiée"></p>

**Portefeuilles crypto.** Vigyl retient qui signe chaque app de portefeuille. Si la signature change, ce que font les voleurs qui remplacent une app par une copie, il coupe le réseau de cette app et liste quoi faire, étape par étape. C'est le seul blocage automatique, et toi seul peux le lever. Il faut que l'extension réseau soit active. Il vérifie aussi les extensions de portefeuille de tes navigateurs, et te prévient quand une adresse copiée est remplacée par une autre. Il ne lit jamais ton coffre ni ta phrase de récupération.

<p align="center"><img src="images/crypto.png" width="820" alt="La rubrique Crypto"></p>

**Barre de menus.** CPU, GPU, mémoire, disque, réseau, batterie et plus. Un clic montre quelles apps s'en servent, et permet de quitter une app bloquée.

<p align="center"><img src="images/widgets.png" width="820" alt="Les widgets de la barre de menus"></p>

**Nettoyer.** Restes des apps retirées, caches, vieux journaux, fichiers de développement, installateurs oubliés. Tu vois tout avant, tu coches, et tout part à la corbeille. Les dossiers de portefeuilles, de clés et de mots de passe ne sont jamais proposés.

<p align="center"><img src="images/cleanup.png" width="440" alt="La fenêtre Nettoyer"></p>

**Et aussi :** vérification des téléchargements par empreinte (VirusTotal et MalwareBazaar, avec tes clés), ce qui démarre tout seul, les fichiers qui s'exécutent à l'ouverture d'un projet, les règles XProtect d'Apple, les accès à distance, les réglages de protection de macOS, la performance, la liste des programmes et qui les a lancés, un journal dont une ligne modifiée se voit, et un dossier d'incident.

## Endpoint Security, accordée par Apple

macOS ne donne ses événements de sécurité en temps réel qu'aux apps autorisées par Apple. **Apple a accordé cette autorisation (`com.apple.developer.endpoint-security.client`) à Vigyl en décembre 2026**, sur demande.

L'extension qui s'en sert est incluse, et encore en test : aujourd'hui, les capteurs décrits plus haut n'en dépendent pas. Elle reçoit des notifications, et ne bloque jamais un programme. C'est une permission technique, pas un avis d'Apple sur Vigyl.

## Installer

**Il faut** macOS 27 ou plus récent, sur un Mac à puce Apple.

1. Télécharge la dernière version dans [Releases](../../releases/latest).
2. Mets **Vigyl** dans ton dossier **Applications** et ouvre la.
3. Pour la rubrique Réseau, macOS te demande d'autoriser l'extension réseau dans Réglages Système.

Vigyl est signée avec un Developer ID et notarisée par Apple. Elle est en français et en anglais.

**C'est une première version.** Elle tourne tous les jours sur le Mac de son auteur, et sur peu d'autres pour l'instant. Si quelque chose cloche, [ouvre un ticket](../../issues/new/choose).

## Vie privée

- Pas de compte, pas de télémétrie, pas de serveur.
- Le journal, les réglages et la quarantaine restent sur ton Mac.
- Vigyl n'utilise internet que pour deux choses, éteintes tant que tu ne les as pas réglées : l'IA en ligne que tu branches, et la vérification des empreintes.
- Les clés d'API sont dans le trousseau de macOS.
- Vigyl ne demande jamais ton mot de passe. Une fenêtre qui le fait en son nom n'est pas Vigyl.

## Limites

- Vigyl n'est pas un antivirus, et ne remplace pas les protections de macOS.
- Un programme qui contrôle déjà tout le Mac peut aveugler n'importe quel outil de sécurité, celui ci compris.
- Une explication écrite par une IA peut être fausse. C'est pour ça qu'elle est étiquetée.

## Licence

[GPL-3.0](LICENSE). Vigyl inclut [YARA-X](https://github.com/VirusTotal/yara-x) (BSD 3 clauses). Le nom Vigyl et son icône ne sont pas couverts par la licence.

<sub>Les captures montrent la vraie app, avec des données d'exemple.</sub>
