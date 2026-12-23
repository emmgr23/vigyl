//  VueBancs.swift
//  Vigyl
//
//  Mise en page : aucune ligne de commandes horizontale non compressible. Le 5 septembre 2026,
//  une barre de trois boutons larges a poussé la barre latérale sous sa largeur minimale,
//  vidant l'écran et bloquant la navigation. Les commandes vivent donc en lignes de liste,
//  qui se comprime, et le bouton Copier est dans la barre d'outils de la fenêtre.

import SwiftUI

struct VueBancs: View {
    @Environment(Bancs.self) private var bancs
    /// Durée de M4. 600 s, les dix minutes du document ; 60 s pour un essai de forme.
    @State private var duréeM4 = 600

    var body: some View {
        // DEUX COLONNES, LA LISTE À GAUCHE SUR TOUTE LA HAUTEUR, LA SORTIE À DROITE.
        HStack(alignment: .top, spacing: 0) {
            List {
                Section {
                    LigneMesure(nom: String(localized: "M1, arguments et fenêtres", comment: "Texte de Vigyl"),
                                détail: String(localized: "Ouvre deux fausses fenêtres de mot de passe à fermer avec Cancel, sans rien taper, puis demande 20 s sans toucher au clavier.", comment: "Texte de Vigyl"),
                                titreBouton: String(localized: "Lancer", comment: "Bouton qui lance un banc de mesure"),
                                action: { await bancs.m1() })
                    VStack(alignment: .leading, spacing: 8) {
                        LigneMesure(nom: String(localized: "M4, presse-papiers", comment: "Texte de Vigyl"),
                                    détail: String(localized: "Sonde changeCount sans lire, puis lit une seule fois. Travaille normalement et compte les boîtes système.", comment: "Texte de Vigyl"),
                                    titreBouton: String(localized: "Lancer", comment: "Bouton qui lance un banc de mesure"),
                                    action: { await bancs.m4(durée: duréeM4) })
                        Picker("Durée", selection: $duréeM4) {
                            Text("10 minutes").tag(600)
                            Text("1 minute").tag(60)
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .frame(maxWidth: 260)
                    }
                    LigneMesure(nom: String(localized: "M5, naissance de processus", comment: "Texte de Vigyl"),
                                détail: String(localized: "Une minute, aucune interaction. kqueue contre un sondage à 1 Hz, enfant, petit enfant, double fork.", comment: "Texte de Vigyl"),
                                titreBouton: String(localized: "Lancer", comment: "Bouton qui lance un banc de mesure"),
                                action: { await bancs.m5() })
                    LigneMesure(nom: String(localized: "M6, le battement dans le journal de macOS", comment: "Texte de Vigyl"),
                                détail: String(localized: "Quelques secondes, lecture seule. Relit les battements de Vigyl des 10 dernières minutes dans le journal de macOS, par trois chemins, pour savoir si un second témoin peut vérifier le journal de Vigyl sans mot de passe. Lance le quand Vigyl tourne depuis au moins 10 minutes.", comment: "Texte de Vigyl"),
                                titreBouton: String(localized: "Lancer", comment: "Bouton qui lance un banc de mesure"),
                                action: { await bancs.m6() })
                    LigneMesure(nom: String(localized: "M7, préalables de l'extension réseau", comment: "Texte de Vigyl"),
                                détail: String(localized: "Instantané, lecture seule, n'installe ni n'active aucune extension. Dit si une extension système peut seulement se charger sur cette machine, et ce qui est déjà chargé.", comment: "Texte de Vigyl"),
                                titreBouton: String(localized: "Lancer", comment: "Bouton qui lance un banc de mesure"),
                                action: { await bancs.m7() })
                    LigneMesure(nom: String(localized: "M9, geler la scène", comment: "Texte de Vigyl"),
                                détail: String(localized: "Une dizaine de secondes. Crée un instantané APFS (aucun octet copié, il expire seul) et lit l'arbre des processus. Préalable au dossier d'incident.", comment: "Texte de Vigyl"),
                                titreBouton: String(localized: "Lancer", comment: "Bouton qui lance un banc de mesure"),
                                action: { await bancs.m9() })
                    LigneMesure(nom: String(localized: "M10, XProtect sans rien installer", comment: "Texte de Vigyl"),
                                détail: String(localized: "Quelques secondes, lecture seule. Cherche si /usr/bin/xprotect sait analyser un fichier à la demande. Si oui, Vigyl n'embarque aucun moteur et ne télécharge aucune règle. Une boîte du système peut apparaître : note laquelle.", comment: "Texte de Vigyl"),
                                titreBouton: String(localized: "Lancer", comment: "Bouton qui lance un banc de mesure"),
                                action: { await bancs.m10() })
                    LigneMesure(nom: String(localized: "M11, le moteur lit il les règles d'Apple", comment: "Texte de Vigyl"),
                                détail: String(localized: "Une seconde, lecture seule. Compile les règles d'Apple avec le moteur YARA-X lié dans Vigyl, le même que le capteur, et scanne tes arrivées exécutables. Rien à installer.", comment: "Texte de Vigyl"),
                                titreBouton: String(localized: "Lancer", comment: "Bouton qui lance un banc de mesure"),
                                action: { await bancs.m11() })
                    LigneMesure(nom: String(localized: "M12, coût d'une empreinte", comment: "Texte de Vigyl"),
                                détail: String(localized: "Quelques secondes, aucun réseau, aucune clé. Mesure ce que coûte le SHA-256 de tes arrivées exécutables. C'est l'empreinte qu'on enverrait à une base de réputation, jamais le fichier.", comment: "Texte de Vigyl"),
                                titreBouton: String(localized: "Lancer", comment: "Bouton qui lance un banc de mesure"),
                                action: { await bancs.m12() })
                    LigneMesure(nom: String(localized: "M13, applications en double", comment: "Texte de Vigyl"),
                                détail: String(localized: "Quelques secondes, lecture seule. Cherche les applications que macOS connaît à deux endroits, ou deux applications qui portent le même nom. Parti du « Brave Browser » vu deux fois dans les Réglages.", comment: "Texte de Vigyl"),
                                titreBouton: String(localized: "Lancer", comment: "Bouton qui lance un banc de mesure"),
                                action: { await bancs.m13() })
                    LigneMesure(nom: String(localized: "M14, consommation par processus", comment: "Texte de Vigyl"),
                                détail: String(localized: "Deux secondes, lecture seule. Lit la consommation de chaque processus (processeur, mémoire, disque, énergie) avec tes seuls droits, compte ce qui est lisible pour tes processus, ceux de root et ceux des autres comptes, et compare avec top. Préalable aux onglets façon Moniteur d'activité.", comment: "Texte de Vigyl"),
                                titreBouton: String(localized: "Lancer", comment: "Bouton qui lance un banc de mesure"),
                                action: { await bancs.m14() })
                    LigneMesure(nom: String(localized: "M15, ps et top pour les processus du système", comment: "Texte de Vigyl"),
                                détail: String(localized: "Trois secondes, lecture seule. M14 a montré que Vigyl ne lit pas la consommation des processus de root et des autres comptes. Ce banc mesure si ps et top, les outils d'Apple, les couvrent, et ce qu'ils coûtent.", comment: "Texte de Vigyl"),
                                titreBouton: String(localized: "Lancer", comment: "Bouton qui lance un banc de mesure"),
                                action: { await bancs.m15() })
                    LigneMesure(nom: String(localized: "M16, les signaux d'un Mac qui rame", comment: "Texte de Vigyl"),
                                détail: String(localized: "Cinq secondes, lecture seule. Mesure ce que Vigyl peut lire sans mot de passe quand le Mac ralentit : charge du processeur, pression mémoire et swap, chaleur, WindowServer, rapports de blocage de macOS, retard des réveils. Lance le une fois au calme, une fois pendant que ça rame.", comment: "Texte de Vigyl"),
                                titreBouton: String(localized: "Lancer", comment: "Bouton qui lance un banc de mesure"),
                                action: { await bancs.m16() })
                    LigneMesure(nom: String(localized: "M17, les saccades", comment: "Texte de Vigyl"),
                                détail: String(localized: "Trente secondes, lecture seule. Lance le PENDANT que les fenêtres accrochent, puis déplace une fenêtre sans t'arrêter. Compte les images manquées de l'écran et le retard des réveils seconde par seconde, pour savoir si un accroc que tu sens laisse une trace lisible.", comment: "Texte de Vigyl"),
                                titreBouton: String(localized: "Lancer", comment: "Bouton qui lance un banc de mesure"),
                                action: { await bancs.m17() })
                    LigneMesure(nom: String(localized: "M18, qui peut entrer dans ce Mac", comment: "Texte de Vigyl"),
                                détail: String(localized: "Moins d'une minute, lecture seule, sans mot de passe. Sessions ouvertes, historique des connexions, comptes et administrateurs, portes à distance ouvertes ou connectées, tentatives de connexion des dernières 24 heures. Préalable au capteur d'intrusion.", comment: "Texte de Vigyl"),
                                titreBouton: String(localized: "Lancer", comment: "Bouton qui lance un banc de mesure"),
                                action: { await bancs.m18() })
                    LigneMesure(nom: String(localized: "M19, Gatekeeper fichier par fichier", comment: "Texte de Vigyl"),
                                détail: String(localized: "Une à deux minutes, lecture seule, sans mot de passe. Demande à macOS, pour chaque téléchargement qui peut s'exécuter, s'il est notarisé par Apple et qui l'a signé, et combien de temps prend la réponse. Préalable au verdict Gatekeeper sur les fichiers entrés.", comment: "Texte de Vigyl"),
                                titreBouton: String(localized: "Lancer", comment: "Bouton qui lance un banc de mesure"),
                                action: { await bancs.m19() })
                    LigneMesure(nom: String(localized: "M23, Endpoint Security", comment: "Texte de Vigyl"),
                                détail: String(localized: "Environ 4 minutes. Active l'extension Veille, qui constate seulement, puis compte pendant 60 s les lancements, connexions à distance, comptes, éléments de démarrage et lectures de fichiers de portefeuilles. Peut demander une autorisation et l'Accès complet au disque dans Réglages Système.", comment: "Texte de Vigyl"),
                                titreBouton: String(localized: "Lancer", comment: "Bouton qui lance un banc de mesure"),
                                action: { await bancs.m23() })
                    LigneMesure(nom: String(localized: "MI, détecteur d'injection", comment: "Texte de Vigyl"),
                                détail: String(localized: "Instantané, aucune interaction. Dix cas, dont trois légitimes qui ne doivent pas sonner.", comment: "Texte de Vigyl"),
                                titreBouton: String(localized: "Lancer", comment: "Bouton qui lance un banc de mesure"),
                                action: { await bancs.mi() })
                } header: {
                    Text("Les mesures, par numéro")
                } footer: {
                    Text("Elles tournent sous l'identité de Vigyl, com.emm.Vigyl, le seul contexte où le presse-papiers et les autorisations se comportent comme en vrai. Aucune ligne n'entre dans le journal.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            // 380 points au minimum : le nom d'un banc et son bouton tiennent sur une ligne, la
            // description sur deux. 560 au plus : au delà, la sortie perd la place qu'il lui faut.
            .frame(minWidth: 380, idealWidth: 480, maxWidth: 560)
            .disabled(bancs.enCours != nil)

            VStack(spacing: 0) {

            if let p = bancs.progression {
                HStack(spacing: 10) {
                    ProgressView().controlSize(.small)
                    Text(p).font(.callout.weight(.medium)).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Thème.relief, in: .rect(cornerRadius: 10, style: .continuous))
                .padding(.horizontal, 20)
                .padding(.bottom, 8)
            }

            ScrollViewReader { lecteur in
                ScrollView([.vertical, .horizontal]) {
                    if bancs.lignes.isEmpty {
                        Text("Aucune mesure lancée. Commence par M5, elle ne demande rien.")
                            .font(.callout).foregroundStyle(.tertiary).padding(16)
                    } else {
                        LazyVStack(alignment: .leading, spacing: 2) {
                            ForEach(Array(bancs.lignes.enumerated()), id: \.offset) { i, ligne in
                                Text(ligne)
                                    .font(.system(size: 11.5, design: .monospaced))
                                    .textSelection(.enabled)
                                    .id(i)
                            }
                        }
                        .padding(12)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .surfaceDeCarte()
                .padding([.horizontal, .bottom], 20)
                .onChange(of: bancs.lignes.count) { _, n in
                    if n > 0 { lecteur.scrollTo(n - 1, anchor: .bottom) }
                }
            }
            }
            .padding(.top, 12)
        }
        .scrollEdgeEffectStyle(.hard, for: .top)
        .safeAreaBar(edge: .top, spacing: 0) { ActionsDeRubrique {
            BoutonCopier(texte: { bancs.texte }, raccourci: nil)
                .disabled(bancs.lignes.isEmpty)
        } }
    }
}

/// Une mesure : son nom, ce qu'elle demande, et son bouton. La ligne se comprime, elle ne pousse jamais la fenêtre.
private struct LigneMesure: View {
    let nom: String
    let détail: String
    let titreBouton: String
    let action: () async -> Void

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(nom).font(.body.weight(.medium))
                Text(détail).font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            Button(titreBouton) { Task { await action() } }
                .buttonStyle(.glassProminent)
                .controlSize(.small)
                .fixedSize()
        }
        .padding(.vertical, 4)
    }
}

#Preview("Bancs") {
    VueBancs()
        .environment(Bancs())
        .frame(width: 700, height: 600)
}
