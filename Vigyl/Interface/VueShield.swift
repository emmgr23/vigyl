//  VueShield.swift
//  Vigyl
//
//  Shield : ce qui se relance sans toi. Les nouveautés d'abord, avec le bouton sous ta main ;
//  puis l'inventaire par emplacement ; puis la quarantaine, d'où tout se restaure.
//  Aucun bouton n'est automatique, aucun n'est modal, tout est réversible (D6, D23).

import SwiftUI

struct VueShield: View {
    @Environment(Vigie.self) private var vigie
    @State private var revueOuverte = false

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            let maintenant = vigie.horloge.maintenant()
            List {
                if !vigie.nouveautésShield.isEmpty {
                    Section {
                        ForEach(vigie.nouveautésShield, id: \.élément.id) { c in
                            LigneNouveauté(changement: c, maintenant: maintenant)
                                .explicable(.persistance(id: c.élément.id))
                        }
                    } header: {
                        Text("À regarder")
                    } footer: {
                        Text("Apparu ou modifié depuis que Vigyl est là. « C'est moi » le sort de cette liste, il reste dans le journal et l'inventaire.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }

                ForEach(EmplacementPersistance.allCases) { emplacement in
                    let éléments = vigie.élémentsShield.filter { $0.emplacement == emplacement }.sorted { $0.nom.localizedCaseInsensitiveCompare($1.nom) == .orderedAscending }
                    Section {
                        if éléments.isEmpty {
                            // Une source que Vigyl n'a pas lue n'est pas une source vide (D5).
                            Text(nonLue(emplacement) ? String(localized: "Pas lu par Vigyl", comment: "Démarrage, source non lue") : String(localized: "Rien", comment: "Démarrage, source lue et vide"))
                                .font(.callout).foregroundStyle(.tertiary)
                        } else {
                            ForEach(éléments) { e in
                                LigneÉlément(élément: e, ligneDeBase: vigie.ligneDeBaseShield, maintenant: maintenant)
                                    .explicable(.persistance(id: e.id))
                                    .repère(e.emplacement.peutNeutraliser && e.id == éléments.first?.id ? "demarrage.desactiver" : nil)
                            }
                        }
                    } header: {
                        HStack {
                            Text(emplacement.nom)
                            Spacer()
                            Text(verbatim: éléments.isEmpty && nonLue(emplacement) ? "…" : "\(éléments.count)").foregroundStyle(.secondary).monospacedDigit()
                        }
                    } footer: {
                        HStack(spacing: 10) {
                            Text(emplacement.neutralisation).font(.caption).foregroundStyle(.secondary)
                            if emplacement == .cron, let s = vigie.dernièreSauvegardeCron {
                                Spacer()
                                Button("Remettre la crontab d'avant") { Task { await vigie.remetLaCrontab() } }
                                    .buttonStyle(.neutrePetit)
                                    .help(String(localized: "Sauvegarde : \(s.lastPathComponent)", comment: "Texte de Vigyl"))
                            }
                        }
                    }
                }

                Section {
                    if vigie.quarantaine.isEmpty {
                        Text("Vide").font(.callout).foregroundStyle(.tertiary)
                    } else {
                        ForEach(vigie.quarantaine) { q in
                            HStack(alignment: .firstTextBaseline) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(q.nom).font(.body.weight(.medium))
                                    Text("Origine : \(q.origine)").font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
                                    Text("\(q.date) · \(q.motif)").font(.caption).foregroundStyle(.tertiary)
                                }
                                Spacer()
                                Button("Restaurer") { Task { await vigie.restaure(q) } }
                                    .buttonStyle(.neutrePetit)
                            }
                            .padding(.vertical, 4)
                        }
                    }
                } header: {
                    Text("Quarantaine").repère("demarrage.quarantaine")
                } footer: {
                    Text("Neutraliser ne veut jamais dire supprimer. Un élément neutralisé est ici avec son manifeste, et « Restaurer » le remet exactement où il était.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            .navigationSubtitle(sousTitre(maintenant))
            .scrollEdgeEffectStyle(.hard, for: .top)
            .safeAreaBar(edge: .top, spacing: 0) { ActionsDeRubrique {
                if vigie.réglages.lectureDétaillée != .désactivé {
                    Button {
                        Task { await vigie.litLesÉlémentsDétaillés() }
                    } label: { Label("Lire les éléments d'ouverture", systemImage: "touchid") }
                    .disabled(vigie.lectureDétailléeEnCours)
                    .help("Lance sfltool une fois. macOS demandera l'autorisation d'administrateur.")
                }
                Button {
                    revueOuverte = true
                    if !vigie.revueShieldJouée { Task { await vigie.faisLaRevueDeShield() } }
                } label: {
                    Label(vigie.revueShieldJouée && !vigie.revueShield.isEmpty
                          ? String(localized: "Déjà là avant Vigyl (\(vigie.revueShield.count))", comment: "Texte de Vigyl")
                          : String(localized: "Déjà là avant Vigyl", comment: "Texte de Vigyl"),
                          systemImage: "text.magnifyingglass")
                }
                .repère("demarrage.revue")
                Button {
                    Task { await vigie.scanneShield(déclencheur: String(localized: "bouton", comment: "Ce qui a déclenché une relecture de Défenses, écrit dans la trace")) }
                } label: { Label("Scanner maintenant", systemImage: "arrow.clockwise") }
            } }
            // LA REVUE A SON PROPRE ÉCRAN, ET C'EST UN CHOIX DE DESSIN, PAS UN CONTOURNEMENT.
            //
            // MAIS LA FEUILLE EST AUSSI LE MEILLEUR DESSIN, indépendamment du défaut. Une revue de
            // 36 lignes n'est pas une section qu'on traverse tous les jours en cherchant autre
            // chose : c'est une tâche qu'on fait UNE FOIS, posément, et qu'on referme. Lui donner
            // son écran la rend lisible et la sort du chemin le reste du temps.
            .sheet(isPresented: $revueOuverte) { FeuilleDeRevue() }
        }
    }

    private func nonLue(_ e: EmplacementPersistance) -> Bool {
        e == .élémentsOuvertureDétaillés && !vigie.élémentsDétaillésLus || vigie.démarragesAveugles.contains(e)
    }

    private func sousTitre(_ maintenant: Date) -> String {
        let base = vigie.ligneDeBaseShield.map { String(localized: "ligne de base \(Relatif.texte($0, depuis: maintenant))", comment: "Texte de Vigyl") } ?? String(localized: "pas de ligne de base", comment: "Texte de Vigyl")
        return String(localized: "\(vigie.élémentsShield.count) éléments", comment: "Accordé au pluriel par le catalogue") + ", " + base
    }
}

private struct LigneNouveauté: View {
    @Environment(Vigie.self) private var vigie
    let changement: ChangementPersistance
    let maintenant: Date
    @State private var différence: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Image(systemName: "exclamationmark.circle.fill").foregroundStyle(.red).frame(width: 18)
                VStack(alignment: .leading, spacing: 2) {
                    Text(changement.genre == .apparu ? String(localized: "Apparu : \(changement.élément.nom)", comment: "Changement de démarrage") : String(localized: "Modifié : \(changement.élément.nom)", comment: "Changement de démarrage")).font(.body.weight(.medium))
                    Text("\(changement.élément.emplacement.nom) · \(Relatif.texte(changement.élément.dernièreModification, depuis: maintenant))")
                        .font(.caption).foregroundStyle(.secondary)
                    Text(CodeDonnée.affiché(changement.élément.détail))
                        .font(.system(.caption, design: .monospaced)).textSelection(.enabled).lineLimit(3)
                    LienFichier(chemin: changement.élément.id)
                }
                Spacer()
                HStack(spacing: 8) {
                    if changement.élément.emplacement.peutNeutraliser {
                        Button("Désactiver") { Task { await vigie.neutralise(changement.élément) } }
                            .buttonStyle(.glassProminent).tint(.red).controlSize(.small)
                    } else {
                        Button("Afficher dans le Finder") {
                            NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: changement.élément.id)])
                        }
                        .buttonStyle(.neutrePetit)
                        .disabled(!changement.élément.id.hasPrefix("/"))
                    }
                    ActionsCronEtProfil(élément: changement.élément, différence: $différence)
                    Button("C'est moi") { vigie.reconnaît(changement) }
                        .buttonStyle(.neutrePetit)
                }
            }
            if let différence { VueDifférence(texte: différence).padding(.leading, 28) }
        }
        .padding(.vertical, 6)
    }
}

private struct LigneÉlément: View {
    @Environment(Vigie.self) private var vigie
    let élément: ÉlémentPersistance
    let ligneDeBase: Date?
    let maintenant: Date
    @State private var détail = false
    @State private var différence: String?

    private var estNouveau: Bool { ligneDeBase.map { élément.premièreVue > $0 } ?? false }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Circle().fill(estNouveau ? Color.orange : Color.secondary.opacity(0.35)).frame(width: 6, height: 6)
                VStack(alignment: .leading, spacing: 2) {
                    Text(élément.nom).font(.body)
                    Text(estNouveau ? String(localized: "Apparu \(Relatif.texte(élément.premièreVue, depuis: maintenant))", comment: "Quand un élément de démarrage est apparu") : String(localized: "Connu à la ligne de base", comment: "Texte de Vigyl"))
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                if élément.emplacement.peutNeutraliser {
                    Button("Désactiver") { Task { await vigie.neutralise(élément) } }
                        .buttonStyle(.neutrePetit)
                }
                ActionsCronEtProfil(élément: élément, différence: $différence)
                Button {
                    withAnimation(.snappy) { détail.toggle() }
                } label: {
                    Image(systemName: "chevron.right").rotationEffect(.degrees(détail ? 90 : 0)).font(.caption.weight(.semibold))
                }
                .buttonStyle(.plain).foregroundStyle(.tertiary)
                .accessibilityLabel(détail ? String(localized: "Masquer le détail", comment: "Texte de Vigyl") : String(localized: "Afficher le détail", comment: "Texte de Vigyl"))
            }
            if détail {
                VStack(alignment: .leading, spacing: 4) {
                    Text(CodeDonnée.affiché(élément.détail)).font(.system(.caption, design: .monospaced)).textSelection(.enabled)
                    LienFichier(chemin: élément.id)
                }
                .padding(.leading, 16)
            }
            if let différence { VueDifférence(texte: différence).padding(.leading, 16) }
        }
        .padding(.vertical, 3)
    }
}


/// UNE LIGNE DE LA REVUE, D70. Le nom, le programme lancé, sa signature, sa vraie date de pose.
///
/// L'ORDRE DES INFORMATIONS SUIT L'ORDRE DES QUESTIONS. « Qu'est ce que c'est » vient du nom,
/// « qu'est ce que ça lance » du programme, « qui l'a fait » de la signature, « depuis quand »
/// de la date. Un binaire sans signature ou dont le programme n'existe plus porte la couleur
/// d'avertissement ET un symbole, jamais la couleur seule.
private struct LigneRevue: View {
    let revu: ÉlémentRevu
    let maintenant: Date
    let reconnais: () -> Void

    /// LE NOM DE L'ÉDITEUR D'ABORD, L'IDENTIFIANT EN DERNIER, D71.
    ///
    /// Il a raison, et la faute est de construire pour celui qui développe au lieu de celui qui
    /// possède le Mac. `com.google.keystone.xpcservice.plist` ne permet AUCUNE décision. « Google,
    /// lancé dans la session de chaque compte, l'entrée pointe vers un programme qui n'existe
    /// plus » en permet une immédiatement, et c'est la MÊME information.
    ///
    /// RIEN N'EST INVENTÉ POUR AUTANT. Le nom de l'éditeur sort de la signature du binaire, la
    /// phrase d'usage sort de l'emplacement, la phrase d'état sort de ce qui a été mesuré. Aucun
    /// dictionnaire de marques codé en dur, qui serait une devinette et vieillirait mal.
    /// L'identifiant reste, en petit, en bas : il sert à chercher sur le web et à coller dans un
    /// terminal, il n'est simplement plus la PREMIÈRE chose qu'on lit.
    private var inhabituel: Bool { revu.ceQuiCloche != nil }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: inhabituel ? "exclamationmark.triangle.fill"
                  : (revu.estDApple ? "apple.logo" : "shippingbox"))
                .foregroundStyle(inhabituel ? Color.orange : Color.secondary)
                .frame(width: 20)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text(revu.éditeur ?? String(localized: "Éditeur inconnu", comment: "Texte de Vigyl"))
                        .font(.body.weight(.semibold))
                    Text(revu.élément.emplacement.nom)
                        .font(.caption2).foregroundStyle(.secondary)
                        .padding(.horizontal, 5).padding(.vertical, 1)
                        .background(Color.primary.opacity(0.07), in: .capsule)
                }
                Text(revu.cequeÇaFait)
                    .font(.callout).foregroundStyle(.secondary)
                if let cloche = revu.ceQuiCloche {
                    Text(cloche)
                        .font(.callout).foregroundStyle(Color.orange)
                        .fixedSize(horizontal: false, vertical: true)
                }
                // L'identifiant et le chemin descendent ici, en petit : on les copie, on ne les
                // lit pas. La date de pose reste sur la même ligne, c'est elle qui situe la chose
                // dans l'histoire du Mac.
                HStack(spacing: 10) {
                    Text(revu.élément.nom)
                        .lineLimit(1).truncationMode(.middle).textSelection(.enabled)
                    if let d = revu.déposéLe {
                        Text("posé \(Relatif.texte(d, depuis: maintenant))")
                    }
                }
                .font(.caption2).foregroundStyle(.tertiary)
                if !revu.programme.isEmpty {
                    Text(revu.programme)
                        .font(.caption2).foregroundStyle(.tertiary)
                        .lineLimit(1).truncationMode(.middle).textSelection(.enabled)
                }
            }
            Spacer(minLength: 8)
            Button("C'est moi", action: reconnais)
                .buttonStyle(.glass)
        }
        .padding(.vertical, 6)
        .explicable(.élémentInterface(clé: "shield.revue"))
    }
}


/// LA REVUE DE LA LIGNE DE BASE, SUR SON PROPRE ÉCRAN, D70.
///
/// Shield dit ce qui a CHANGÉ. Cet écran dit ce qui était DÉJÀ LÀ, dans les trois emplacements qui
/// s'exécutent en root ou pour tous les comptes. Le 19 septembre 2026, un démon root posé le
/// 10 août est resté invisible cinq semaines parce qu'il précédait la ligne de base du 5 septembre.
private struct FeuilleDeRevue: View {
    @Environment(Vigie.self) private var vigie
    @Environment(\.dismiss) private var ferme

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Déjà là avant Vigyl").font(.title2.weight(.semibold))
                    Text(sousTitre).font(.callout).foregroundStyle(.secondary)
                }
                Spacer()
                Button("Fermer") { ferme() }.buttonStyle(.glassProminent)
            }
            .padding(20)

            Divider()

            if vigie.revueShieldEnCours {
                VStack(spacing: 12) {
                    ProgressView()
                    Text("Lecture des signatures…").font(.callout).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if vigie.revueShield.isEmpty {
                ContentUnavailableView("Tout est reconnu",
                                       systemImage: "checkmark.circle",
                                       description: Text("Rien à hauts droits n'attend ton regard. Un élément qui apparaît ou change après aujourd'hui sonnera comme n'importe quel autre."))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(vigie.revueShield) { r in
                    LigneRevue(revu: r, maintenant: vigie.horloge.maintenant(),
                               reconnais: { Task { await vigie.reconnaîtPersistance(r) } })
                }
                .listStyle(.inset)
            }

            Divider()
            Text("Root, ou lancé pour tous les comptes. La date est celle du FICHIER, pas celle de la ligne de base : c'est la seule qui dit quand la chose a vraiment été posée. « C'est moi » sort la ligne de la revue ; elle reste dans l'inventaire, et tout changement futur la fera sonner.")
                .font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 20).padding(.vertical, 12)
        }
        // 820 par 620 : assez large pour un chemin de programme complet sans coupure, assez haut
        // pour une dizaine de lignes, et ça tient sur la plus petite fenêtre de Vigyl.
        .frame(width: 820, height: 620)
    }

    private var sousTitre: String {
        guard vigie.revueShieldJouée else { return String(localized: "Lecture en cours…", comment: "Texte de Vigyl") }
        let horsApple = vigie.revueShield.filter { !$0.estDApple }.count
        return String(localized: "\(vigie.revueShield.count) éléments à regarder", comment: "Accordé au pluriel par le catalogue") + String(localized: ", dont \(horsApple) hors Apple. ", comment: "Texte de Vigyl")
            + String(localized: "Vigyl ne juge pas, il montre.", comment: "Texte de Vigyl")
    }
}


private struct ActionsCronEtProfil: View {
    @Environment(Vigie.self) private var vigie
    let élément: ÉlémentPersistance
    @Binding var différence: String?
    @State private var confirmation = false

    var body: some View {
        switch élément.emplacement {
        case .cron:
            Button("Retirer") { confirmation = true }
                .buttonStyle(.neutrePetit)
                .confirmationDialog(String(localized: "Retirer cette ligne de ta crontab ?", comment: "Texte de Vigyl"), isPresented: $confirmation) {
                    Button("Retirer la ligne", role: .destructive) { Task { await vigie.retireLigneCron(élément) } }
                } message: {
                    Text("Vigyl garde d'abord une copie de toute la crontab, que « Remettre la crontab d'avant » rétablit d'un clic. macOS peut demander l'autorisation d'administrer l'ordinateur.")
                }
        case .profilsShell:
            Button(différence == nil ? String(localized: "Ce qui a changé", comment: "Bouton de Shield") : String(localized: "Masquer", comment: "Bouton de Shield")) {
                if différence != nil { withAnimation(.snappy) { différence = nil }; return }
                Task {
                    let d = await vigie.différenceDuProfil(élément.id)
                    withAnimation(.snappy) {
                        différence = d ?? String(localized: "Aucun changement retenu : Vigyl garde une copie de ce profil, et la différence n'apparaît qu'au premier changement après.", comment: "Texte de Vigyl")
                    }
                }
            }
            .buttonStyle(.neutrePetit)
        default:
            EmptyView()
        }
    }
}

/// Une différence ligne à ligne : ajoutée en vert, retirée en rouge, le reste en secondaire.
private struct VueDifférence: View {
    let texte: String

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            ForEach(Array(texte.components(separatedBy: "\n").enumerated()), id: \.offset) { _, ligne in
                Text(ligne)
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(ligne.hasPrefix("+ ") ? Color.green : (ligne.hasPrefix("- ") ? Color.red : Color.secondary))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .textSelection(.enabled)
        .padding(8)
        .background(Color.primary.opacity(0.04), in: .rect(cornerRadius: 6))
    }
}
