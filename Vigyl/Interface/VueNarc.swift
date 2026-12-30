//  VueNarc.swift
//  Vigyl

import AppKit
import SwiftUI

struct VueNarc: View {
    @Environment(Vigie.self) private var vigie
    @State private var enCours = false
    @State private var recherche = ""
    @State private var rechercheAppliquée = ""
    /// 250 ms : plus court que l'intervalle entre deux touches d'une saisie suivie, assez court
    /// pour que la liste suive sans attente visible.
    private static let délaiDeRecherche: Duration = .milliseconds(250)
    @State private var dépliées: Set<String> = []

    private var estConfiguré: Bool { vigie.étapeNarc == .filtreConfiguré }

    var body: some View {
        Group {
            if estConfiguré { vueActivité } else { vueActivation }
        }
        // Sur toute la page : un rechargement demandé depuis la liste laissait « En attente de macOS » à jamais si le filtre
        // s'éteignait ensuite.
        .onChange(of: vigie.étapeNarc) { _, é in
            switch é { case .activée, .filtreConfiguré, .échec: enCours = false; default: break }
        }
        .task(id: recherche) {
            // Effacer s'applique tout de suite : vider le champ doit rendre la liste sans attendre.
            if !recherche.isEmpty {
                do { try await Task.sleep(for: Self.délaiDeRecherche) } catch { return }   // touche suivante : annulé
            }
            rechercheAppliquée = recherche
        }
        // Pendant la relecture de la journée, les chiffres sont ceux d'avant : la pastille le dit,
        // au lieu de laisser croire que le trafic explose. Voir `Vigie.rattrapageEnCours`.
        .overlay(alignment: .bottom) {
            if vigie.rattrapageEnCours {
                PastilleDeRelecture().padding(.bottom, 18)
            }
        }
    }

    // MARK: Le visage vivant

    private var vueActivité: some View {
        let tous = SurveillantPrincipal.partagé.chronomètre(String(localized: "tri des applications du Réseau", comment: "Étiquette d'une pause de l'acteur principal")) { tousLesGroupes }
        let groupes = SurveillantPrincipal.partagé.chronomètre(String(localized: "recherche du Réseau", comment: "Étiquette d'une pause de l'acteur principal")) { groupesFiltrés(tous) }
        let durée = vigie.agrégatFlux.duréeFenêtre
        // La barre la plus longue est celle de l'application la plus active de la fenêtre ; les
        // autres sont à l'échelle. Sans activité, aucune barre : pas de bruit visuel.
        let débitMaximal = max(1, Double(tous.map { max($0.fenêtreEntrants, $0.fenêtreSortants) }.max() ?? 0)) / durée
        // LE PARTAGE EN DEUX SECTIONS. Une règle porte sur le GROUPE, donc on regarde l'identifiant
        // du groupe et pas celui de ses membres : bloquer Discord bloque ses assistants, et ils ne
        // doivent pas se retrouver dans « le reste » pendant que leur application est en haut.
        //
        // L'ordre à l'intérieur de chaque section ne change pas : le plus actif d'abord, comme
        // avant. Le partage ne re trie rien, il coupe la liste en deux au même endroit du tri.
        let bloquées = vigie.règlesNarc.applicationsBloquées
        let bloqués = groupes.filter { bloquées.contains($0.identifiant) }
        let libres = groupes.filter { !bloquées.contains($0.identifiant) }
        /// Une ligne, écrite une fois pour les deux sections : une ligne recopiée dans deux
        /// branches finit par diverger, et c'est exactement le défaut que D62 a coûté hier.
        /// Pas `@Sendable` : elle lit `vigie` et `dépliées`, isolés sur l'acteur principal, et ne
        /// sert qu'aux `ForEach` du corps, sur ce même acteur. Le build du 26 septembre 2026 le
        /// disait : « this is an error in the Swift 6 language mode ».
        // `premier` : celle que le guide montre.
        func ligne(_ groupe: GroupeÉmetteurs, premier: Bool) -> some View {
            LigneApplication(groupe: groupe,
                             dépliée: dépliées.contains(groupe.id),
                             bloquées: bloquées,
                             coupés: vigie.blocageDepuis[groupe.identifiant].map {
                                 (nombre: vigie.coupésDepuisBlocage[groupe.identifiant] ?? 0, depuis: $0)
                             },
                             débit: Débit(entrant: Double(groupe.fenêtreEntrants) / durée,
                                          sortant: Double(groupe.fenêtreSortants) / durée,
                                          maximal: débitMaximal),
                             maintenant: vigie.horloge.maintenant(),
                             recherche: rechercheAppliquée,
                             bascule: {
                                 if dépliées.contains(groupe.id) { dépliées.remove(groupe.id) } else { dépliées.insert(groupe.id) }
                             },
                             règle: { identifiant, bloquer in vigie.bloqueNarc(identifiant, bloquer: bloquer) },
                             nomDHôte: { vigie.nomDHôte(adresse: $0.adresse, port: $0.port) },
                             premièreFois: vigie.aParléPourLaPremièreFoisAujourdHui(groupe.identifiantDePaquet),
                             programmesSansNom: groupe.identifiant.isEmpty ? vigie.programmesSansNom : [],
                             montrée: premier)
            .repère(premier ? "reseau.ligne" : nil)
        }
        return Group {
            if groupes.isEmpty {
                ContentUnavailableView(
                    recherche.isEmpty ? String(localized: "Rien vu pour l'instant", comment: "Texte de Vigyl") : String(localized: "Aucune application ne correspond", comment: "Texte de Vigyl"),
                    systemImage: recherche.isEmpty ? "network" : "magnifyingglass",
                    description: Text(recherche.isEmpty
                        ? String(localized: "L'extension réseau écrit chaque flux, l'app les relit toutes les deux secondes. Le premier apparaît ici dès qu'une application parle.", comment: "Texte de Vigyl")
                        : String(localized: "La recherche porte sur le nom de l'application, son identifiant et ses correspondants.", comment: "Texte de Vigyl")))
                // Toute la hauteur proposée. Sans ce cadre, la vue vide prenait sa hauteur idéale et
                // SwiftUI la centrait, en tête compris : mesuré par la sonde le 10 septembre 2026 à
                // 15:45:38, racine de 1637×301 posée à y = 391 au lieu de 1637×980 à y = 52.
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                // DEUX SECTIONS DANS UNE SEULE LISTE, ET PAS DEUX LISTES NI DEUX ONGLETS.
                //
                // PAS DEUX LISTES NON PLUS. Deux zones de défilement se partagent la hauteur : la
                // liste du haut finit à trois lignes avec sa propre barre, et on défile dans la
                // mauvaise. Et la recherche devrait choisir dans laquelle chercher.
                List {
                    if !bloqués.isEmpty {
                        Section {
                            ForEach(bloqués) { groupe in ligne(groupe, premier: groupe.id == bloqués.first?.id && libres.isEmpty).alignmentGuide(.listRowSeparatorLeading) { _ in 0 } }
                        } header: {
                            EnTêteDeSection(
                                titre: bloqués.count == 1 ? String(localized: "Bloquée par toi", comment: "Texte de Vigyl") : String(localized: "Bloquées par toi", comment: "Texte de Vigyl"),
                                compte: bloqués.count, teinte: .red)
                        }
                    }
                    Section {
                        // Le trait part du bord : sans ce repère, la liste l'aligne sur le premier texte de droite.
                        ForEach(libres) { groupe in ligne(groupe, premier: groupe.id == libres.first?.id).alignmentGuide(.listRowSeparatorLeading) { _ in 0 } }
                    } header: {
                        // Pas d'en tête quand rien n'est bloqué : une liste qui n'a qu'une section
                        // n'a pas besoin qu'on lui dise qu'elle est la seule.
                        if !bloqués.isEmpty {
                            EnTêteDeSection(titre: String(localized: "Le reste", comment: "Texte de Vigyl"), compte: libres.count, teinte: .secondary)
                        }
                    }
                }
                .listStyle(.inset)
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            VStack(spacing: 0) {
                bandeauVersion
                enTête(applications: tous.count { !$0.membres.isEmpty })
                légendeDesColonnes
                Divider()
            }
            // Fond opaque : ce sont des données, et sans lui la liste se verrait à travers.
            .background(Thème.fenêtre)
        }
        .scrollEdgeEffectStyle(.hard, for: .top)
        .safeAreaBar(edge: .top, spacing: 0) { ActionsDeRubrique {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").font(.caption).foregroundStyle(.secondary)
                TextField("Application, adresse ou port", text: $recherche)
                    .textFieldStyle(.plain)
                    .frame(width: 240)
                if !recherche.isEmpty {
                    Button { recherche = "" } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(.tertiary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 8).padding(.vertical, 4)
            .background(Color.primary.opacity(0.06), in: .capsule)
            .repère("reseau.recherche")
            Button {
                enCours = true
                vigie.activeNarc()
            } label: {
                Label("Recharger l'extension", systemImage: "arrow.clockwise")
            }
            .help("Demande à macOS de charger la version de l'extension réseau contenue dans cette copie de Vigyl. Nécessaire après chaque mise à jour.")
        } }
        .overlay(alignment: .bottom) {
            if let étape = vigie.dernièreÉtapeActivation {
                Text(étape.texte)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 12).padding(.vertical, 6)
                    .glassEffect()
                    .padding(12)
            }
        }
    }

    @ViewBuilder
    private var bandeauVersion: some View {
        if vigie.versionsNarc.rechargementNécessaire {
                // Le message qui manquait le 10 septembre 2026. Sur fond opaque et en orange :
                // c'est une alerte, pas une commande, et le verre n'a rien à faire derrière.
                HStack(spacing: 12) {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    Text("L'extension qui tourne est la version \(vigie.versionsNarc.installée ?? String(localized: "aucune", comment: "Aucune version de l'extension installée")), cette copie de Vigyl embarque la \(vigie.versionsNarc.embarquée ?? "?"). Tout ce que tu mesures vient de l'ancienne tant que tu n'as pas rechargé.")
                        .font(.callout)
                        // Pas de fixedSize ici : hypothèse du 10 septembre 2026, un texte à hauteur
                        // libre dans l'encart supérieur gonflait la hauteur idéale de toute la vue.
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Button {
                        enCours = true
                        vigie.activeNarc()
                    } label: {
                        Label("Recharger l'extension", systemImage: "arrow.clockwise")
                    }
                    .buttonStyle(.glassProminent)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
                .background(Color.orange.opacity(0.12))
        }
    }

    /// UN CHIFFRE PRINCIPAL, LE RESTE EN APPUI (règle R2, D94).
    ///
    /// Avant le 20 septembre 2026, les cinq chiffres de cet en-tête étaient au même corps,
    /// `.title2` : 168 applications, 61 957 flux, 1 593 correspondants, 3,1 Go reçus, 1,99 Go
    /// envoyés. Cinq nombres de même taille côte à côte n'ont pas de premier regard, donc ils se
    /// lisent de gauche à droite comme une ligne de tableau. Le compte d'applications est celui
    /// que la LISTE montre juste en dessous : c'est lui le sujet de la rubrique, les quatre autres
    /// le qualifient.
    ///
    /// Le compte d'applications est celui des GROUPES : trois lignes Discord n'ont jamais fait
    /// trois applications.
    private func enTête(applications: Int) -> some View {
        let correspondants = vigie.agrégatFlux.applications.values.reduce(0) { $0 + $1.correspondants.count }
        return HStack(alignment: .top, spacing: 26) {
            VStack(alignment: .leading, spacing: 0) {
                Text(Nombre.lisible(applications))
                    // 32 points : le sujet de la rubrique, lisible avant tout le reste.
                    .font(.system(size: 32, weight: .semibold, design: .rounded).monospacedDigit())
                Text(applications == 1 ? String(localized: "application entendue aujourd'hui", comment: "Texte de Vigyl") : String(localized: "applications entendues aujourd'hui", comment: "Texte de Vigyl"))
                    .font(.caption).foregroundStyle(.secondary)
            }
            VStack(alignment: .leading, spacing: 5) {
                // « aujourd'hui » et pas « depuis le démarrage » : le fichier du jour est relu
                // depuis minuit au lancement, donc ce chiffre a toujours compté depuis minuit.
                Text("\(Nombre.lisible(vigie.agrégatFlux.fluxTotal)) flux  ·  \(Nombre.lisible(correspondants)) correspondants")
                    .font(.callout).foregroundStyle(.secondary).monospacedDigit()
                HStack(spacing: 14) {
                    Label(String(localized: "\(Octets.lisible(vigie.agrégatFlux.octetsEntrants)) reçus", comment: "Octets reçus depuis minuit"), systemImage: "arrow.down")
                        .foregroundStyle(Color.blue)
                    Label(String(localized: "\(Octets.lisible(vigie.agrégatFlux.octetsSortants)) envoyés", comment: "Octets envoyés depuis minuit"), systemImage: "arrow.up")
                        .foregroundStyle(Color.pink)
                }
                .font(.callout.monospacedDigit())
            }
            .padding(.top, 4)
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                let n = vigie.règlesNarc.applicationsBloquées.count
                Label(n == 0 ? String(localized: "Rien n'est bloqué", comment: "Texte de Vigyl") : (n == 1 ? String(localized: "1 application bloquée par toi", comment: "Texte de Vigyl") : String(localized: "\(n) applications bloquées par toi", comment: "Texte de Vigyl")),
                      systemImage: n == 0 ? "eye" : "hand.raised.fill")
                    .font(.callout)
                    .foregroundStyle(n == 0 ? Color.primary : Color.red)
                Text("Vigyl regarde et écrit. Seule ta règle coupe.")
                    .font(.caption).foregroundStyle(.secondary)
                // D5 et D63 : une première parole qu'on n'a pas su voir, ou qu'on a vue sans le
                // dire à l'écran, reste un fait. Le silence ne doit jamais se lire « rien de neuf ».
                if !vigie.registreParolesPrêt {
                    Text("La liste des applications déjà entendues ne s'est pas lue : aucune première parole ne sera annoncée.")
                        .font(.caption).foregroundStyle(.orange)
                        .frame(maxWidth: 380, alignment: .trailing)
                } else if vigie.parolesTues > 0 {
                    Text("\(vigie.parolesTues) premières paroles écrites au journal sans notification")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
    }

    /// LA LÉGENDE DES COLONNES (D77).
    ///
    /// Chaque mot est lui même explicable, et son explication est ÉCRITE, pas demandée : ce que
    /// veut dire une colonne ne change jamais, donc la réponse est instantanée et gratuite.
    /// Les largeurs sont exactement celles des lignes, sinon une légende désigne la mauvaise
    /// colonne, ce qui est pire que pas de légende du tout.
    private var légendeDesColonnes: some View {
        HStack(spacing: 12) {
            Text("application")
                .explicable(.colonneNarc(champ: .identifiant))
            Spacer()
            Text("débit")
                .frame(width: 150, alignment: .trailing)
                .explicable(.colonneNarc(champ: .débit))
            Text("↑ émises ↓ reçues")
                .frame(width: 150, alignment: .trailing)
                .explicable(.colonneNarc(champ: .connexions))
            Text("dernier flux")
                .frame(width: 70, alignment: .trailing)
                .explicable(.colonneNarc(champ: .dernierVu))
            Text("ta règle")
                .frame(width: 58, alignment: .trailing)
                .explicable(.colonneNarc(champ: .règle))
        }
        .font(.caption2)
        .foregroundStyle(.tertiary)
        .lineLimit(1)
        .padding(.horizontal, 20)
        .padding(.bottom, 8)
        .help("Clic droit sur un mot pour savoir ce que la colonne veut dire")
    }

    /// Les émetteurs rangés sous l'application qui les englobe, table tenue par la Vigie à
    /// partir des lignes d'appartenance de l'extension.
    private var tousLesGroupes: [GroupeÉmetteurs] {
        let l = vigie.agrégatFlux.groupesTriés(appartenance: vigie.englobantePar)
        // UNE APP BLOQUÉE QUI SE TAIT A QUAND MÊME SA LIGNE. L'en-tête disait « 2 apps bloquées » au dessus d'une seule : l'autre
        // n'avait pas parlé de la journée, donc rien à l'écran ne permettait de la débloquer.
        let là = Set(l.flatMap { [$0.identifiant] + $0.membres.map(\.identifiant) })
        return l + vigie.règlesNarc.applicationsBloquées.subtracting(là).sorted().map { GroupeÉmetteurs(identifiant: $0, membres: []) }
    }

    private func groupesFiltrés(_ groupes: [GroupeÉmetteurs]) -> [GroupeÉmetteurs] {
        let r = rechercheAppliquée.trimmingCharacters(in: .whitespaces).lowercased()
        guard !r.isEmpty else { return groupes }
        // Le NOM affiché compte aussi : « Messages » s'appelle `com.apple.MobileSMS`, et la recherche
        // « message » ne trouvait rien le 10 septembre 2026 alors que la ligne existait. Comparaison
        // insensible à la casse et aux accents, comme la recherche du Finder. Le groupe répond dès
        // qu'un de ses membres répond : chercher « renderer » doit ramener la ligne Discord.
        return groupes.filter { groupe in
            NomApplication.nom(pour: groupe.identifiantDePaquet).localizedStandardContains(r)
            || groupe.identifiant.localizedStandardContains(r)
            || groupe.membres.contains { membre in
                membre.identifiant.localizedStandardContains(r)
                || NomApplication.nom(pour: membre.identifiantDePaquet).localizedStandardContains(r)
                || membre.correspondants.values.contains { c in
                    c.extrémité.localizedStandardContains(r)
                    || (vigie.nomDHôte(adresse: c.adresse, port: c.port)?.localizedStandardContains(r) ?? false)
                }
            }
        }
    }

    // MARK: Le premier lancement

    /// L'extension est là, il ne manque que le filtre : la première étape est faite.
    private var extensionPrête: Bool { vigie.étapeNarc == .activée || vigie.versionsNarc.installée != nil }

    private var vueActivation: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Réseau").font(.system(size: 30, weight: .semibold))
                    Text("Vois quelles apps parlent à internet, et coupe celles que tu veux.").font(.system(size: 15)).foregroundStyle(Thème.texteSecondaire)
                }
                CarteDuDossierApplications()
                VStack(spacing: 0) {
                    étape(1, faite: extensionPrête, String(localized: "Charger l'extension de Vigyl", comment: "Réseau, première étape"),
                          String(localized: "macOS te demande de l'autoriser dans Réglages Système, Général, Éléments de connexion et extensions.", comment: "Réseau, première étape")) {
                        Button(enCours ? String(localized: "En attente de macOS", comment: "Réseau, bouton") : String(localized: "Charger", comment: "Réseau, bouton")) { enCours = true; vigie.activeNarc() }
                            .buttonStyle(.plein).disabled(!Narc.dansApplications || enCours)
                    }
                    Rectangle().fill(Thème.liseré).frame(height: 1).padding(.leading, 56)
                    étape(2, faite: false, String(localized: "Allumer le filtre", comment: "Réseau, seconde étape"),
                          String(localized: "macOS te demande si Vigyl peut filtrer le réseau. Vigyl regarde, et ne coupe que les apps que tu bloques.", comment: "Réseau, seconde étape")) {
                        Button(String(localized: "Allumer", comment: "Réseau, bouton")) { Task { await vigie.configureNarc() } }
                            .buttonStyle(.plein).disabled(!Narc.dansApplications || !extensionPrête)
                    }
                }
                .surfaceDeCarte().repère("reseau.activer")
                if case .échec(let raison) = vigie.étapeNarc {
                    Label { Text(verbatim: raison).textSelection(.enabled) } icon: { Image(systemName: "exclamationmark.triangle") }
                        .font(.system(size: 12.5)).foregroundStyle(Thème.orange).fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: 860, alignment: .leading)
            .padding(.horizontal, 24).padding(.vertical, 24)
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
    }

    private func étape<G: View>(_ n: Int, faite: Bool, _ titre: String, _ texte: String, @ViewBuilder _ geste: () -> G) -> some View {
        HStack(alignment: .center, spacing: 14) {
            ZStack {
                Circle().fill(faite ? Thème.vert.opacity(0.18) : Thème.bleu.opacity(0.18))
                if faite { Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)).foregroundStyle(Thème.vert) }
                else { Text(verbatim: "\(n)").font(.system(size: 13, weight: .semibold)).foregroundStyle(Thème.bleu) }
            }
            .frame(width: 26, height: 26)
            VStack(alignment: .leading, spacing: 3) {
                Text(titre).font(.system(size: 14, weight: .semibold)).foregroundStyle(Thème.texte)
                Text(texte).font(.system(size: 12.5)).foregroundStyle(Thème.texteSecondaire).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 12)
            if !faite { geste() }
        }
        .padding(16)
    }
}

// MARK: Une application et ses programmes

private struct LigneApplication: View {
    let groupe: GroupeÉmetteurs
    let dépliée: Bool
    let bloquées: Set<String>
    /// Flux coupés depuis que l'extension a reçu le blocage en cours. Nil quand l'application
    /// n'est pas bloquée : aucun rouge ne survit à une autorisation.
    let coupés: (nombre: Int, depuis: Date)?
    let débit: Débit
    let maintenant: Date
    let recherche: String
    let bascule: () -> Void
    /// Identifiant visé, puis bloquer ou laisser passer. La ligne de tête vise le groupe, une
    /// ligne de programme vise ce programme.
    let règle: (String, Bool) -> Void
    /// Le nom d'hôte connu pour un correspondant, ou nil. Une fermeture plutôt que la table
    /// entière : la table tient jusqu'à 4000 entrées et n'a rien à faire dans une ligne de liste.
    let nomDHôte: (Correspondant) -> String?
    /// Vrai quand cette application a parlé pour la première fois aujourd'hui (D63). La pastille
    /// disparaît demain toute seule : c'est un fait daté, pas un état.
    let premièreFois: Bool
    /// Les chemins des programmes que macOS n'a pas su nommer (D69). Vide pour toute ligne qui a
    /// un identifiant : seule la ligne sans nom s'en sert.
    var programmesSansNom: [String] = []
    /// La ligne que le guide montre : son interrupteur porte le repère.
    var montrée = false
    /// Quelles familles repliées sont ouvertes, pour cette application seulement. Refermées à
    /// chaque repli de la ligne : ce n'est pas un réglage, c'est un geste.
    @State private var replisOuverts: Set<String> = []

    private var bloquée: Bool { bloquées.contains(groupe.identifiant) }

    /// Le détail d'un correspondant, au survol. D60 du 18 septembre 2026 : le protocole et le
    /// partage entrant contre sortant n'ont jamais fait changer une décision de blocage, ils
    /// quittent la ligne sans quitter l'app.
    private func détail(_ c: Correspondant, nom: String?) -> String {
        let tête = nom.map { "\($0)\n\(c.extrémité)" } ?? c.extrémité
        let octets = String(localized: "reçu \(Octets.lisible(c.octetsEntrants)), ", comment: "Texte de Vigyl")
            + String(localized: "envoyé \(Octets.lisible(c.octetsSortants))", comment: "Octets envoyés à un correspondant")
        let sens = String(localized: "\(c.sortants) sortants", comment: "Accordé au pluriel par le catalogue") + ", " + String(localized: "\(c.entrants) entrants", comment: "Accordé au pluriel par le catalogue")
        return tête + "\n\(c.nomProtocoles), \(sens)\n" + octets
    }

    /// L'identifiant du paquet, et le nombre de programmes quand il y en a plusieurs : c'est ce
    /// qui explique qu'une seule ligne compte le trafic de trois processus.
    private var sousTitre: String {
        // D69 : quand le système n'a nommé personne, on dit COMBIEN de programmes se cachent
        // derrière la ligne, parce que ce chiffre change la lecture. « Le système n'a pas nommé
        // l'émetteur » se lisait comme un incident unique ; « 4 programmes sans identifiant de
        // paquet » dit que la ligne est une poubelle commune, ce qu'elle est.
        if groupe.identifiant.isEmpty {
            guard !programmesSansNom.isEmpty else { return String(localized: "le système n'a pas nommé l'émetteur", comment: "Texte de Vigyl") }
            return programmesSansNom.count == 1
                ? String(localized: "1 programme sans identifiant de paquet", comment: "Texte de Vigyl")
                : String(localized: "\(programmesSansNom.count) programmes sans identifiant de paquet", comment: "Texte de Vigyl")
        }
        let base = groupe.identifiantDePaquet
        guard groupe.membres.count > 1 else { return base }
        return String(localized: "\(base), \(groupe.membres.count) programmes", comment: "Texte de Vigyl")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button(action: bascule) {
                HStack(spacing: 12) {
                    Image(systemName: dépliée ? "chevron.down" : "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.tertiary)
                        .frame(width: 12)
                    IcôneApplication(identifiant: groupe.identifiantDePaquet)
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(NomApplication.nom(pour: groupe.identifiantDePaquet))
                                .font(.body.weight(.medium))
                                .foregroundStyle(groupe.identifiant.isEmpty ? .secondary : .primary)
                                .explicable(.applicationRéseau(identifiant: groupe.identifiantDePaquet))
                            if premièreFois { PastillePremièreFois() }
                        }
                        Text(sousTitre)
                            .font(.caption).foregroundStyle(.secondary)
                            .textSelection(.enabled)
                            .explicable(.applicationRéseau(identifiant: groupe.identifiantDePaquet,
                                                           champ: .identifiant))
                    }
                    Spacer()
                    if bloquée, let coupés {
                        // Le chiffre porte sa borne : un compte sans « depuis » se lisait comme un
                        // état, et restait rouge après l'autorisation (10 septembre 2026).
                        Text(String(localized: "\(coupés.nombre) coupés", comment: "Accordé au pluriel par le catalogue") + String(localized: " depuis \(coupés.depuis.formatted(.dateTime.hour().minute().second().locale(Langue.locale)))", comment: "Heure du début d'un blocage, collée à la phrase"))
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.red)
                    }
                    // D77 : chaque CHIFFRE porte son propre sujet, pas seulement la ligne.
                    // Un clic droit sur « 24 156 » parle de ce chiffre là, pas de l'application.
                    BarreDébit(débit: débit, total: (groupe.octetsEntrants, groupe.octetsSortants))
                        .explicable(.applicationRéseau(identifiant: groupe.identifiantDePaquet, champ: .débit))
                    Compteurs(sortants: groupe.sortants, entrants: groupe.entrants)
                        .explicable(.applicationRéseau(identifiant: groupe.identifiantDePaquet, champ: .connexions))
                    Text(groupe.membres.isEmpty ? String(localized: "pas aujourd'hui", comment: "Réseau, une app bloquée qui n'a rien tenté depuis minuit") : Relatif.dernierVu(groupe.dernierVu, depuis: maintenant))
                        .font(.caption).foregroundStyle(.secondary)
                        .frame(width: 70, alignment: .trailing)
                        .explicable(.applicationRéseau(identifiant: groupe.identifiantDePaquet, champ: .dernierVu))
                    InterrupteurRègle(bloquée: bloquée,
                                      disponible: !groupe.identifiant.isEmpty,
                                      règle: { règle(groupe.identifiant, $0) })
                        .repère(montrée ? "reseau.interrupteur" : nil)
                        .explicable(.applicationRéseau(identifiant: groupe.identifiantDePaquet, champ: .règle))
                }
                .padding(.vertical, 6)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)

            if dépliée {
                // D69, ET ELLE PASSE AVANT TOUT LE RESTE SUR CETTE LIGNE. Les chemins que
                // l'extension a résolus par jeton d'audit, pour les flux dont le paquet n'a pas
                // d'identifiant. C'est la seule chose qui répond à « qui est derrière ça ».
                if groupe.identifiant.isEmpty, !programmesSansNom.isEmpty {
                    ProgrammesSansNom(chemins: programmesSansNom)
                }
                // Les programmes d'abord, les correspondants ensuite : on dit QUI a parlé avant
                // de dire à qui. Un groupe d'un seul programme n'a rien à annoncer, la ligne de
                // tête le dit déjà.
                if groupe.membres.count > 1 {
                    ForEach(groupe.membres) { membre in
                        LigneProgramme(membre: membre,
                                       estLaTête: membre.identifiant == groupe.identifiant,
                                       bloquéÀPart: bloquées.contains(membre.identifiant),
                                       maintenant: maintenant,
                                       règle: { règle(membre.identifiant, $0) })
                    }
                }
                let vus = correspondants
                if !vus.visibles.isEmpty || !vus.replis.isEmpty { légendeDesCorrespondants }
                ForEach(vus.visibles) { ligneCorrespondant($0, retrait: 0) }
                // Les deux familles repliées viennent APRÈS, même si elles pèsent le plus lourd :
                // ce sont les plus gros compteurs et les moins utiles à une décision (D60).
                ForEach(vus.replis) { repli in
                    let ouvert = replisOuverts.contains(repli.id)
                    Button {
                        if ouvert { replisOuverts.remove(repli.id) } else { replisOuverts.insert(repli.id) }
                    } label: {
                        HStack(spacing: 12) {
                            Spacer().frame(width: 12 + 12 + 28)
                            Image(systemName: ouvert ? "chevron.down" : "chevron.right")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.tertiary).frame(width: 14)
                            Text(repli.titre)
                                .font(.callout).foregroundStyle(.secondary)
                            Text("\(repli.membres.count)")
                                .font(.caption.monospacedDigit()).foregroundStyle(.tertiary)
                            Spacer()
                            Text("\(repli.total)")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                                .frame(width: 150, alignment: .trailing)
                            Text(Relatif.dernierVu(repli.dernierVu, depuis: maintenant))
                                .font(.caption).foregroundStyle(.secondary)
                                .frame(width: 70, alignment: .trailing)
                        }
                        .contentShape(.rect)
                        .padding(.vertical, 4)
                    }
                    .buttonStyle(.plain)
                    .explicable(.élémentInterface(clé: repli.clé))
                    if ouvert {
                        ForEach(repli.membres) { ligneCorrespondant($0, retrait: 26) }
                    }
                }
                if vus.total > vus.affichés {
                    Text("\(vus.total - vus.affichés) autres correspondants")
                        .font(.caption).foregroundStyle(.secondary)
                        .padding(.leading, 12 + 12 + 28)
                        .padding(.vertical, 4)
                }
            }
        }
    }

    /// La légende des machines contactées, aux largeurs exactes des sous lignes.
    private var légendeDesCorrespondants: some View {
        HStack(spacing: 12) {
            Spacer().frame(width: 12 + 12 + 28)
            Spacer().frame(width: 14)
            Text("machine contactée, et son port")
                .explicable(.colonneNarc(champ: .adresse))
            Spacer()
            Text("connexions ouvertes")
                .frame(width: 150, alignment: .trailing)
                .explicable(.colonneNarc(champ: .connexions))
            Text("dernier flux")
                .frame(width: 70, alignment: .trailing)
                .explicable(.colonneNarc(champ: .dernierVu))
        }
        .font(.caption2)
        .foregroundStyle(.tertiary)
        .lineLimit(1)
        .padding(.vertical, 3)
        .help("Clic droit sur un mot pour savoir ce que la colonne veut dire")
    }

    /// Une ligne de correspondant. Sortie du corps pour être posée aussi bien à plat que sous
    /// une famille repliée, sans deux copies qui divergeraient.
    @ViewBuilder
    private func ligneCorrespondant(_ c: Correspondant, retrait: CGFloat) -> some View {
        let nom = nomDHôte(c)
        HStack(spacing: 12) {
            Spacer().frame(width: 12 + 12 + 28 + retrait)
            Image(systemName: c.sortants >= c.entrants ? "arrow.up.right" : "arrow.down.left")
                .font(.caption).foregroundStyle(.tertiary).frame(width: 14)
            VStack(alignment: .leading, spacing: 1) {
                // Le nom d'abord : c'est la seule chose de cette ligne qui dise À QUI le Mac
                // parle. Sans nom, l'adresse prend sa place plutôt que de laisser une ligne
                // muette avec un blanc au dessus.
                Text(nom ?? c.extrémité)
                    .font(nom == nil ? .callout.monospacedDigit() : .callout)
                    .textSelection(.enabled)
                    // CETTE machine là, sous CETTE application. Le menu vit sur le NOM et non sur
                    // la ligne, pour que le chiffre de droite garde le sien.
                    .explicable(.correspondantRéseau(application: groupe.identifiantDePaquet,
                                                     clé: c.id, champ: .adresse))
                if nom != nil {
                    Text(c.extrémité)
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
            }
            Spacer()
            Text("\(c.total)")
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(width: 150, alignment: .trailing)
                .explicable(.correspondantRéseau(application: groupe.identifiantDePaquet,
                                                 clé: c.id, champ: .connexions))
            Text(Relatif.dernierVu(c.dernierVu, depuis: maintenant))
                .font(.caption).foregroundStyle(.secondary)
                .frame(width: 70, alignment: .trailing)
                .explicable(.correspondantRéseau(application: groupe.identifiantDePaquet,
                                                 clé: c.id, champ: .dernierVu))
        }
        .padding(.vertical, 4)
        .help(détail(c, nom: nom))
    }

    /// Une famille de correspondants repliée sous une seule ligne.
    struct Repli: Identifiable {
        let id: String
        let titre: String
        let clé: String
        let membres: [Correspondant]
        var total: Int { membres.reduce(0) { $0 + $1.total } }
        var dernierVu: Date { membres.map(\.dernierVu).max() ?? .distantPast }
    }

    /// 50 correspondants affichés au plus par application : au delà, la liste ne se lit plus et
    /// c'est la recherche qui sert. Avec une recherche, seuls ceux qui y répondent apparaissent.
    /// La fusion des membres n'a lieu qu'ici, donc seulement pour une ligne dépliée.
    private var correspondants: (visibles: [Correspondant], replis: [Repli], total: Int, affichés: Int) {
        let r = recherche.trimmingCharacters(in: .whitespaces).lowercased()
        let tous = groupe.correspondantsTriés
        // Une recherche vise l'application, ou bien ses correspondants. Si elle vise
        // l'application, la liste n'est pas filtrée et les replis RESTENT : chercher « brave »
        // pour trouver Brave ne doit pas défaire le rangement. Mesuré le 18 septembre 2026 :
        // la première version repliait seulement quand le champ était vide, et la liste
        // revenait entièrement à plat dès qu'on cherchait le nom d'une application.
        //
        // Le nom AFFICHÉ compte autant que l'identifiant, ici comme dans `groupesFiltrés` :
        // Messages s'appelle `com.apple.MobileSMS`, et sans cette ligne son dépliage était vide
        // sous la recherche « messages », alors que sa ligne de tête répondait.
        let viseLApplication = r.isEmpty
            || groupe.identifiant.localizedStandardContains(r)
            || NomApplication.nom(pour: groupe.identifiantDePaquet).localizedStandardContains(r)
            || groupe.membres.contains { m in
                m.identifiant.localizedStandardContains(r)
                || NomApplication.nom(pour: m.identifiantDePaquet).localizedStandardContains(r)
            }
        let filtrés = viseLApplication
            ? tous
            : tous.filter { c in
                c.extrémité.localizedStandardContains(r)
                || (nomDHôte(c)?.localizedStandardContains(r) ?? false)
            }
        guard viseLApplication else {
            // La recherche vise un correspondant : on montre ceux qui répondent, à plat, sans
            // rien replier, sinon la réponse serait cachée derrière un chevron.
            let v = Array(filtrés.prefix(50))
            return (v, [], tous.count, v.count)
        }
        // 53 : le résolveur, toujours la même machine, et son nom est celui qu'on CHERCHE, pas
        // celui qu'on joint. 5353 : mDNS, la découverte des appareils du réseau local.
        let dns = filtrés.filter { $0.port == 53 }
        let local = filtrés.filter { $0.port == 5353 }
        let reste = Array(filtrés.filter { $0.port != 53 && $0.port != 5353 }.prefix(50))
        var replis: [Repli] = []
        if !dns.isEmpty {
            replis.append(Repli(id: "dns", titre: String(localized: "Résolution de noms", comment: "Texte de Vigyl"), clé: "narc.repli.dns", membres: dns))
        }
        if !local.isEmpty {
            replis.append(Repli(id: "local", titre: String(localized: "Découverte sur le réseau local", comment: "Texte de Vigyl"),
                                clé: "narc.repli.local", membres: local))
        }
        let affichés = reste.count + replis.reduce(0) { $0 + $1.membres.count }
        return (reste, replis, tous.count, affichés)
    }
}

/// Un programme du groupe : l'application elle même, ou un assistant que l'extension a rangé
/// sous elle. Sa propre règle reste possible, pour défaire une règle posée sur un assistant
/// avant que le regroupement existe.
private struct LigneProgramme: View {
    let membre: ÉmetteurVu
    /// Vrai pour le programme qui porte l'identifiant du groupe : son interrupteur est celui de
    /// la ligne de tête, le répéter ferait deux commandes pour une seule règle.
    let estLaTête: Bool
    let bloquéÀPart: Bool
    let maintenant: Date
    let règle: (Bool) -> Void

    var body: some View {
        HStack(spacing: 12) {
            Spacer().frame(width: 12 + 12 + 28)
            Image(systemName: estLaTête ? "app" : "gearshape")
                .font(.caption).foregroundStyle(.tertiary).frame(width: 14)
            VStack(alignment: .leading, spacing: 1) {
                Text(NomApplication.nom(pour: membre.identifiantDePaquet))
                    .font(.callout)
                Text(membre.identifiant.isEmpty ? String(localized: "le système n'a pas nommé l'émetteur", comment: "Texte de Vigyl") : membre.identifiantDePaquet)
                    .font(.caption2).foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }
            if bloquéÀPart && !estLaTête {
                Text("règle à part")
                    .font(.caption2).foregroundStyle(.red)
            }
            Spacer()
            Compteurs(sortants: membre.sortants, entrants: membre.entrants)
            Text(Relatif.dernierVu(membre.dernierVu, depuis: maintenant))
                .font(.caption).foregroundStyle(.secondary)
                .frame(width: 70, alignment: .trailing)
            if estLaTête {
                // 58 points : la largeur de l'interrupteur, pour que les colonnes restent alignées.
                Spacer().frame(width: 58)
            } else {
                InterrupteurRègle(bloquée: bloquéÀPart,
                                  disponible: !membre.identifiant.isEmpty,
                                  règle: règle)
            }
        }
        .padding(.vertical, 4)
    }
}

private struct Compteurs: View {
    let sortants: Int
    let entrants: Int
    var body: some View {
        HStack(spacing: 10) {
            Label("\(sortants)", systemImage: "arrow.up")
            Label("\(entrants)", systemImage: "arrow.down")
        }
        .font(.caption.monospacedDigit())
        .foregroundStyle(.secondary)
        .frame(width: 150, alignment: .trailing)
    }
}

private struct InterrupteurRègle: View {
    let bloquée: Bool
    let disponible: Bool
    let règle: (Bool) -> Void

    var body: some View {
        if disponible { boutons } else { sansRègle }
    }

    private var sansRègle: some View {
        Image(systemName: "minus")
            .font(.caption.weight(.semibold))
            .foregroundStyle(.tertiary)
            // 58 points : la largeur de l'interrupteur, colonne alignée.
            .frame(width: 58, height: 22)
            .help(String(localized: "Le système n'a pas nommé cet émetteur, il n'y a rien à quoi attacher une règle", comment: "Texte de Vigyl"))
            .accessibilityLabel(Text("Aucune règle possible"))
    }

    private var boutons: some View {
        HStack(spacing: 2) {
            Button { règle(true) } label: {
                Image(systemName: "xmark").font(.caption.weight(.bold)).frame(width: 22, height: 18)
            }
            .buttonStyle(.plain)
            .foregroundStyle(bloquée ? Color.white : Color.secondary)
            .background(bloquée ? Color.red : Color.clear, in: .rect(cornerRadius: 5))
            .help("Couper toutes les connexions de cette application")

            Button { règle(false) } label: {
                Image(systemName: "checkmark").font(.caption.weight(.bold)).frame(width: 22, height: 18)
            }
            .buttonStyle(.plain)
            .foregroundStyle(bloquée ? Color.secondary : Color.white)
            .background(bloquée ? Color.clear : Color.green, in: .rect(cornerRadius: 5))
            .help("Laisser passer")
        }
        .padding(2)
        .background(.quaternary, in: .rect(cornerRadius: 7))
    }
}

/// Le débit d'une application sur la dernière fenêtre de relevé, en octets par seconde.
struct Débit {
    let entrant: Double
    let sortant: Double
    /// Le plus fort débit de la fenêtre, toutes applications confondues : l'échelle des barres.
    let maximal: Double
}

/// Deux barres fines, reçu en bleu et envoyé en rose, à l'échelle de l'application la plus
/// active, avec le débit en clair. Sans activité dans la fenêtre, le total reçu et envoyé
/// depuis le démarrage prend la place, en gris : on ne dessine pas une barre vide.
private struct BarreDébit: View {
    let débit: Débit
    let total: (Int, Int)

    private func texte(_ octetsParSeconde: Double) -> String {
        Octets.débit(octetsParSeconde) + "/s"
    }

    var body: some View {
        let actif = débit.entrant > 0 || débit.sortant > 0
        VStack(alignment: .trailing, spacing: 3) {
            if actif {
                HStack(spacing: 8) {
                    Label(texte(débit.entrant), systemImage: "arrow.down").foregroundStyle(.blue)
                    Label(texte(débit.sortant), systemImage: "arrow.up").foregroundStyle(.pink)
                }
                .font(.caption.monospacedDigit())
                HStack(spacing: 2) {
                    barre(débit.entrant, .blue)
                    barre(débit.sortant, .pink)
                }
            } else {
                HStack(spacing: 8) {
                    Label(Octets.lisible(Int(total.0)), systemImage: "arrow.down")
                    Label(Octets.lisible(Int(total.1)), systemImage: "arrow.up")
                }
                .font(.caption.monospacedDigit())
                .foregroundStyle(.tertiary)
            }
        }
        .frame(width: 190, alignment: .trailing)
    }

    private func barre(_ valeur: Double, _ teinte: Color) -> some View {
        // 90 points de large au plus par barre, 4 de haut : lisible sans dominer la ligne.
        let largeur = max(2, 90 * min(1, valeur / débit.maximal))
        return RoundedRectangle(cornerRadius: 2)
            .fill(teinte)
            .frame(width: largeur, height: 4)
            .frame(width: 90, alignment: .trailing)
    }
}

// `Chiffre` et `ChiffreOctets` ont disparu avec l'en-tête à cinq nombres identiques (R2, D94).
// Plus aucun appel ne les visait : un composant que personne n'instancie n'est pas une réserve,
// c'est un piège pour celui qui le lira demain en croyant qu'il sert.

// MARK: Icône et nom, résolus une fois et gardés

/// L'icône de l'application, si le paquet est installé ; sinon un symbole. Les assistants
/// (« com.brave.Browser.helper ») et les démons d'Apple n'ont pas de paquet : symbole aussi.
private struct IcôneApplication: View {
    let identifiant: String
    var body: some View {
        if let image = NomApplication.icône(pour: identifiant) {
            Image(nsImage: image).resizable().frame(width: 28, height: 28)
        } else {
            Image(systemName: identifiant.hasPrefix("com.apple.") ? "apple.logo" : "app.dashed")
                .font(.title3)
                .foregroundStyle(.secondary)
                .frame(width: 28, height: 28)
        }
    }
}

/// Résolution paquet → nom et icône, avec mémoire : NSWorkspace est coûteux, et une liste
/// SwiftUI redessine ses lignes souvent. Sur l'acteur principal parce que NSWorkspace l'exige.
@MainActor
enum NomApplication {
    private static var noms: [String: String] = [:]
    private static var icônes: [String: NSImage?] = [:]

    /// Un assistant « X.helper » ou « X.helper.renderer » porte le nom de X.
    private static func paquetRacine(_ id: String) -> String {
        var s = id
        while let r = s.range(of: ".helper", options: [.backwards, .caseInsensitive]) {
            s = String(s[..<r.lowerBound])
            if s.hasSuffix(".renderer") || s.hasSuffix(".gpu") || s.hasSuffix(".plugin") { break }
        }
        return s
    }

    #if DEBUG
    /// Le nom d'une app inventée pour les captures (voir MacFictif.swift).
    static func nomme(_ identifiant: String, _ nom: String) { noms[identifiant] = nom }
    #endif

    static func nom(pour identifiant: String) -> String {
        if identifiant.isEmpty { return String(localized: "Émetteur non nommé", comment: "Texte de Vigyl") }
        if let n = noms[identifiant] { return n }
        let racine = paquetRacine(identifiant)
        var nom = identifiant
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: racine) {
            nom = FileManager.default.displayName(atPath: url.path)
            if nom.hasSuffix(".app") { nom = String(nom.dropLast(4)) }
            if racine != identifiant { nom += String(localized: " (assistant)", comment: "Suffixe d'un programme auxiliaire d'une application") }
        } else if identifiant.hasPrefix("com.apple.") {
            // Un démon d'Apple : le dernier segment est plus lisible que l'identifiant entier.
            nom = identifiant.split(separator: ".").last.map(String.init) ?? identifiant
        } else if let m = identifiant.firstMatch(of: /^(.+)-[0-9a-f]{32,}$/) {
            // Un programme signé sur place porte son nom puis une empreinte : « veldrad-55554944f8c4… » se lit « veldrad ».
            nom = String(m.1)
        }
        noms[identifiant] = nom
        return nom
    }

    static func icône(pour identifiant: String) -> NSImage? {
        if let i = icônes[identifiant] { return i }
        var image: NSImage?
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: paquetRacine(identifiant)) {
            image = NSWorkspace.shared.icon(forFile: url.path)
        }
        icônes[identifiant] = image
        return image
    }
}

/// LES PROGRAMMES DERRIÈRE « ÉMETTEUR NON NOMMÉ », D69.
///
/// Un chemin, éventuellement suivi de « POUR » et du chemin de l'application pour laquelle le
/// programme travaille : c'est le format que l'extension écrit dans sa ligne I, et on le découpe
/// ici pour le rendre lisible plutôt que de le réécrire dans l'extension.
///
/// PAS D'INTERRUPTEUR SUR CES LIGNES, ET C'EST VOLONTAIRE. La règle de Narc porte sur un
/// identifiant de paquet ; ces programmes n'en ont pas. Un interrupteur qui ne peut rien couper
/// serait un mensonge, et `mDNSResponder` est le résolveur DNS du système : un clic couperait la
/// résolution de noms de tout le Mac. On nomme d'abord, on décidera de couper ensuite.
private struct ProgrammesSansNom: View {
    let chemins: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Ce que l'extension a pu résoudre par le jeton d'audit")
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
            ForEach(chemins, id: \.self) { chemin in
                let parts = chemin.components(separatedBy: " POUR ")
                VStack(alignment: .leading, spacing: 1) {
                    Text((parts[0] as NSString).lastPathComponent)
                        .font(.callout)
                    Text(parts[0])
                        .font(.caption2).foregroundStyle(.tertiary)
                        .lineLimit(1).truncationMode(.middle)
                        .textSelection(.enabled)
                    if parts.count > 1 {
                        Text("travaille pour \((parts[1] as NSString).lastPathComponent)")
                            .font(.caption2).foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            Text("Ces programmes n'ont pas d'identifiant de paquet : macOS ne leur en donne pas, donc aucune règle ne peut les viser. Vigyl les nomme, il ne peut pas les couper.")
                .font(.caption2).foregroundStyle(.tertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 8)
        .padding(.leading, 34)
        .frame(maxWidth: .infinity, alignment: .leading)
        .explicable(.élémentInterface(clé: "narc.sansnom"))
    }
}

/// L'EN TÊTE D'UNE SECTION DE LA LISTE, avec son compte.
private struct EnTêteDeSection: View {
    let titre: String
    let compte: Int
    let teinte: Color

    var body: some View {
        HStack(spacing: 8) {
            Text(titre)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(teinte)
            Text("\(compte)")
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
                .padding(.horizontal, 6).padding(.vertical, 1)
                .background(Color.primary.opacity(0.07), in: .capsule)
            Spacer()
        }
        .textCase(nil)
        .padding(.vertical, 2)
    }
}

private struct PastillePremièreFois: View {
    var body: some View {
        Text("1re fois")
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 6).padding(.vertical, 2)
            .foregroundStyle(Color.accentColor)
            .background(Color.accentColor.opacity(0.12), in: .capsule)
            .explicable(.élémentInterface(clé: "narc.premièreparole"))
    }
}

extension Relatif {
    static let seuilInstant: TimeInterval = 1

    static func dernierVu(_ date: Date, depuis maintenant: Date) -> String {
        maintenant.timeIntervalSince(date) < seuilInstant ? String(localized: "à l'instant", comment: "Texte de Vigyl") : texte(date, depuis: maintenant)
    }
}

/// « Relecture de la journée » : affichée tant que Vigyl relit le fichier du jour de l'extension.
struct PastilleDeRelecture: View {
    var body: some View {
        HStack(spacing: 8) {
            ProgressView().controlSize(.small)
            Text("Relecture de la journée depuis minuit : les chiffres arrivent d'un coup dans quelques secondes.")
                .font(.callout)
        }
        .padding(.horizontal, 14).padding(.vertical, 8)
        .background(.regularMaterial, in: .capsule)
        .overlay(Capsule().strokeBorder(.separator, lineWidth: 0.5))
        .fixedSize()
    }
}
