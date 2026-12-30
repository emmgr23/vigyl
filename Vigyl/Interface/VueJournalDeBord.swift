//  VueJournalDeBord.swift
//  Vigyl

import SwiftUI
import AppKit

struct VueJournalDeBord: View {
    @Environment(Vigie.self) private var vigie
    @Environment(Assistant.self) private var assistant
    /// `.intégrité` ouvre la vue technique, chaîne dépliée (voir PagesRéunies.swift).
    @Binding var rubrique: Rubrique

    enum Vue: Hashable { case àConfirmer, alertes, tout, technique }
    @State private var vue: Vue = .alertes
    @State private var filtre: CapteurID? = nil
    @State private var ouvert: Relevé.ID?
    @State private var chaîneOuverte = false
    @State private var demande = false
    @State private var jours: [Jour] = []
    /// Ce qui attend, compté comme il s'affiche : une ligne « ×3 » compte pour une.
    @State private var attente = 0
    @State private var ordinaires: [Groupe] = []
    @State private var graves: [Groupe] = []

    /// Les mêmes faits d'une journée, réunis : trois « .mcp.json a changé » à 16:32 sont une ligne, « ×3 ».
    struct Groupe: Identifiable {
        let faits: [Relevé]
        var premier: Relevé { faits[0] }
        var id: Relevé.ID { faits[0].id }
    }
    struct Jour: Identifiable {
        let jour: Date
        let groupes: [Groupe]
        var id: Date { jour }
    }
    /// Ce dont dépend la liste. Elle se calcule quand l'un change, pas à chaque dessin : jusqu'à 5 000 faits.
    private struct Clé: Equatable {
        let vue: Vue, filtre: CapteurID?, premier: Relevé.ID?, compte: Int, traitées: [String: Date]
    }
    private var clé: Clé {
        Clé(vue: vue, filtre: filtre, premier: vigie.journalDeBord.first?.id, compte: vigie.journalDeBord.count, traitées: vigie.alertesTraitées)
    }

    private func recalcule() {
        let enAttente = réunis(vigie.journalDeBord.filter { $0.niveau >= .indicateur && (filtre == nil || $0.capteur == filtre) && !vigie.estTraitée($0) })
        attente = enAttente.reduce(0) { $0 + $1.groupes.count }
        // Les rouges à part : « Tout confirmer » les compte, et ne les prend que si on le lui dit.
        ordinaires = enAttente.flatMap(\.groupes).filter { !RécitDUnFait.grave($0.premier) }
        graves = enAttente.flatMap(\.groupes).filter { RécitDUnFait.grave($0.premier) }
        if vue == .àConfirmer { jours = enAttente; return }
        jours = réunis(vigie.journalDeBord.filter { r in
            guard filtre == nil || r.capteur == filtre else { return false }
            switch vue {
            case .àConfirmer, .alertes: return r.niveau >= .indicateur
            case .tout, .technique: return true
            }
        })
    }

    private func réunis(_ l: [Relevé]) -> [Jour] {
        let calendrier = Calendar.current
        var résultat: [Jour] = [], jour: Date?, ordre: [String] = [], parClé: [String: [Relevé]] = [:]
        func ferme() {
            if let jour { résultat.append(Jour(jour: jour, groupes: ordre.compactMap { parClé[$0].map(Groupe.init) })) }
            ordre = []; parClé = [:]
        }
        for r in l {
            let j = calendrier.startOfDay(for: r.date)
            if j != jour { ferme(); jour = j }
            let c = RécitDUnFait.cléDeGroupe(r) + (r.niveau >= .indicateur && vigie.estTraitée(r) ? "|traité" : "")
            if parClé[c] == nil { ordre.append(c) }
            parClé[c, default: []].append(r)
        }
        ferme()
        return résultat
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                OngletsDePage(pages: [(.àConfirmer, attente == 0 ? String(localized: "À confirmer", comment: "Section d'une page")
                                                                     : String(localized: "À confirmer, \(attente)", comment: "Onglet de la page Alertes ; un nombre")),
                                      (.alertes, String(localized: "Toutes les alertes", comment: "Onglet de la page Alertes")),
                                      (.tout, String(localized: "Tout ce qui est noté", comment: "Onglet de la page Alertes")),
                                      (.technique, String(localized: "Vue technique", comment: "Onglet de la page Alertes"))], choix: $vue)
                if vue != .technique { actions }
            }
            if vue == .technique { technique } else { frise }
        }
        .task {
            if !vigie.journalDeBordChargé { await vigie.chargeLeJournalDeBord() }
            vigie.ancreLesReconnaissances()
            if rubrique != .intégrité, vigie.relevéÀMontrer == nil, ouvert == nil, GuideDeVigyl.partagé.enCours == nil { recalcule(); vue = attente == 0 ? .alertes : .àConfirmer }
        }
        .onChange(of: rubrique, initial: true) { _, r in
            if r == .intégrité { vue = .technique; chaîneOuverte = true }
        }
        .onChange(of: GuideDeVigyl.partagé.onglet, initial: true) { _, o in
            switch o {
            case .confirmer: vue = .àConfirmer
            case .alertes: vue = .alertes
            case .technique: vue = .technique
            default: return
            }
            GuideDeVigyl.partagé.onglet = nil
        }
        .onChange(of: vue) { _, v in if v != .technique, rubrique == .intégrité { rubrique = .historique } }
        .onChange(of: clé, initial: true) { recalcule() }
    }

    private var actions: some View {
        HStack(spacing: 10) {
            if vue == .àConfirmer, attente > 1 {
                Button("Tout confirmer") { demande = true }
                    .confirmationDialog(String(localized: "Confirmer d'un coup ?", comment: "Page Alertes, question avant de tout confirmer"), isPresented: $demande) {
                        if !ordinaires.isEmpty {
                            Button(String(localized: "Les \(ordinaires.count) orange", comment: "Page Alertes, bouton ; confirmer les alertes orange")) { withAnimation(.snappy(duration: 0.25)) { vigie.confirme(ordinaires.flatMap(\.faits)) } }
                        }
                        if !graves.isEmpty {
                            Button(String(localized: "Tout, avec les \(graves.count) rouges", comment: "Page Alertes, bouton ; confirmer aussi les alertes rouges"), role: .destructive) { withAnimation(.snappy(duration: 0.25)) { vigie.confirme((ordinaires + graves).flatMap(\.faits)) } }
                        }
                    } message: {
                        Text("Tu dis que tu les connais. Elles restent dans « Toutes les alertes », et un nouveau changement te sera signalé.")
                    }
            }
            Picker(String(localized: "Capteur", comment: "Filtre du journal de bord"), selection: $filtre) {
                Text("Tous les capteurs").tag(CapteurID?.none)
                ForEach(CapteurID.allCases) { Text($0.nom).tag(CapteurID?.some($0)) }
            }
            .labelsHidden()
            .fixedSize()
            BoutonCopier(texte: {
                jours.flatMap(\.groupes).flatMap(\.faits).map { r in
                    "\(r.date.formatted(date: .numeric, time: .standard))\t\(RécitDUnFait.gravité(r))\t\(RécitDUnFait.titre(r))\t\(RécitDUnFait.sujet(r) ?? "")\t\(r.trace)"
                }.joined(separator: "\n")
            })
        }
        .padding(.trailing, 24).padding(.top, 14).padding(.bottom, 6)
    }

    // MARK: Les alertes

    private var frise: some View {
        ScrollViewReader { lecteur in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
                    entête.padding(.bottom, 18)
                    if !vigie.journalDeBordChargé {
                        ProgressView().controlSize(.small).padding(.vertical, 40).frame(maxWidth: .infinity)
                    } else if jours.isEmpty {
                        vide
                    }
                    ForEach(jours) { j in
                        Section {
                            ForEach(j.groupes) { g in
                                LigneDuJournal(groupe: g, ouvert: ouvert == g.id,
                                               traitée: g.premier.niveau >= .indicateur && vigie.estTraitée(g.premier),
                                               bascule: { withAnimation(.snappy(duration: 0.2)) { ouvert = ouvert == g.id ? nil : g.id } },
                                               confirme: { withAnimation(.snappy(duration: 0.25)) { vigie.confirme(g.faits) } },
                                               rouvre: { withAnimation(.snappy(duration: 0.25)) { vigie.rouvre(g.faits) } },
                                               explique: { assistant.explique(.relevé(id: g.premier.id), vigie: vigie) },
                                               ouvre: { rubrique = $0 })
                                .repère(j.id == jours.first?.id && g.id == j.groupes.first?.id ? "alertes.ligne" : nil)
                                .padding(.bottom, g.id == j.groupes.last?.id ? 20 : 6)
                                .id(g.id)
                            }
                        } header: {
                            EnTêteDeJour(jour: j.jour, faits: j.groupes.map(\.premier))
                        }
                    }
                    if vue == .tout, vigie.journalDeBord.count >= Vigie.faitsDuJournalDeBord {
                        Text("Les \(Vigie.faitsDuJournalDeBord) derniers faits. Les alertes, elles, remontent à \(Vigie.joursDuJournalDeBord) jours.")
                            .font(.caption).foregroundStyle(Thème.texteTertiaire).padding(.top, 4)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.top, 12)
                .padding(.bottom, 24)
            }
            // Chaque onglet repart en haut : garder la position menait au milieu d'une autre liste.
            .id(vue)
            .scrollEdgeEffectStyle(.hard, for: .top)
            // DEPUIS UNE CARTE DE L'ACCUEIL : le fait est ouvert et amené au centre. Les filtres
            // s'écartent s'ils le cachaient, sinon le clic ne mènerait à rien de visible.
            .onChange(of: vigie.relevéÀMontrer, initial: true) { _, id in
                guard let id, vigie.journalDeBordChargé else { return }
                vue = (vigie.journalDeBord.first { $0.id == id }?.niveau ?? .journal) >= .indicateur ? .alertes : .tout
                filtre = nil
                recalcule()
                let groupe = jours.flatMap(\.groupes).first { $0.faits.contains { $0.id == id } }?.id ?? id
                ouvert = groupe
                vigie.relevéÀMontrer = nil
                Task {
                    // Une trame, le temps que la liste filtrée existe avant qu'on y défile.
                    do { try await Task.sleep(for: .milliseconds(50)) } catch { return }
                    withAnimation { lecteur.scrollTo(groupe, anchor: .center) }
                }
            }
            .onChange(of: vigie.journalDeBordChargé) { _, chargé in
                // Une demande arrivée avant la fin de la lecture est rejouée quand elle finit.
                if chargé, let id = vigie.relevéÀMontrer { vigie.relevéÀMontrer = nil; vigie.relevéÀMontrer = id }
            }
        }
    }

    private var vide: some View {
        ContentUnavailableView {
            Label(vue == .àConfirmer ? String(localized: "Rien à confirmer", comment: "Page Alertes, liste vide")
                  : (vue == .alertes ? String(localized: "Aucune alerte", comment: "Page Alertes, liste vide") : String(localized: "Aucun fait", comment: "Journal de bord vide")),
                  systemImage: "checkmark.circle")
        } description: {
            Text(vue == .àConfirmer ? String(localized: "Toutes les alertes des 30 derniers jours ont eu ta réponse. Elles sont dans « Toutes les alertes ».", comment: "Page Alertes, liste vide")
                 : (vue == .alertes ? vigie.surveilleDepuisMoinsDe30Jours.map { String(localized: "Vigyl n'a rien signalé depuis qu'il surveille ce Mac, le \($0). « Tout ce qui est noté » montre aussi ce qu'il a vérifié.", comment: "Page Alertes, liste vide ; une date") }
                       ?? String(localized: "Vigyl n'a rien signalé ces 30 derniers jours. « Tout ce qui est noté » montre aussi ce qu'il a vérifié.", comment: "Page Alertes, liste vide")
                    : String(localized: "Le journal ne contient aucun fait pour ce filtre.", comment: "Journal de bord vide")))
        }
        .padding(.vertical, 30).frame(maxWidth: .infinity)
    }

    // MARK: La vue technique

    /// Les relevés bruts, et au dessus la preuve qu'aucun n'a été réécrit (la page Chaîne, jusqu'au 23 décembre 2026).
    private var technique: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                let i = vigie.intégrité
                CarréTeinté(symbole: "link", couleur: i.map { $0.intacte ? Thème.vert : Thème.rouge } ?? Thème.texteSecondaire, côté: 30)
                VStack(alignment: .leading, spacing: 2) {
                    Text(i.map { $0.intacte ? String(localized: "Le journal n'a pas été modifié", comment: "Page Alertes, preuve du journal") : String(localized: "Le journal de Vigyl a été modifié", comment: "Alerte de l'accueil, chaîne cassée") }
                         ?? String(localized: "Journal pas encore vérifié", comment: "Page Alertes, preuve du journal"))
                        .font(.system(size: 13.5, weight: .medium))
                    Text("Chaque ligne porte l'empreinte de la précédente : une ligne effacée ou réécrite se voit.")
                        .font(.system(size: 12)).foregroundStyle(Thème.texteSecondaire)
                    // Le second témoin, voir `SecondTémoin`. Rien quand macOS n'a rien laissé lire : ce n'est pas une confirmation.
                    if let t = vigie.secondTémoin {
                        Text(t.confirme
                             ? String(localized: "Le journal de macOS est d'accord sur la dernière heure : \(t.relus) battements, aucun ne manque ici.", comment: "Page Alertes, second témoin")
                             : String(localized: "\(t.absents) battements notés par macOS manquent dans ce journal depuis \(t.premierAbsent?.formatted(date: .omitted, time: .shortened) ?? "?"). Quelqu'un a pu le refaire.", comment: "Page Alertes, second témoin"))
                            .font(.system(size: 12)).foregroundStyle(t.confirme ? Thème.texteSecondaire : Thème.rouge)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 12)
                Button("Vérifier la chaîne") { Task { await vigie.vérifieLaChaîne() } }.buttonStyle(.neutrePetit).repère("alertes.chaine")
                Button(chaîneOuverte ? String(localized: "Voir les relevés", comment: "Page Alertes, vue technique") : String(localized: "Détails", comment: "Page Alertes, vue technique")) { withAnimation(.snappy(duration: 0.2)) { chaîneOuverte.toggle() } }
                    .buttonStyle(.neutrePetit)
            }
            .padding(12).surfaceDeCarte(rayon: 12)
            .padding(.horizontal, 24).padding(.top, 10).padding(.bottom, 6)
            if chaîneOuverte { VueIntégrité() } else { VueHistorique() }
        }
    }

    private var entête: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Text(Rubrique.historique.titre).font(.system(size: 30, weight: .semibold))
                Text("Ce que Vigyl a remarqué sur ton Mac ces 30 derniers jours. Clique sur une ligne pour voir ce qui s'est passé exactement, et quoi en penser.")
                    .font(.system(size: 15)).foregroundStyle(Thème.texteSecondaire)
                    .fixedSize(horizontal: false, vertical: true)
            }
            // LA LÉGENDE, TOUJOURS VISIBLE : une couleur qu'il faut deviner n'aide personne.
            HStack(spacing: 16) {
                PastilleDeGravité(couleur: Thème.rouge, texte: String(localized: "Rouge : dangereux, à vérifier maintenant", comment: "Légende de la page Alertes"))
                PastilleDeGravité(couleur: Thème.orange, texte: String(localized: "Orange : un changement, était-ce toi ?", comment: "Légende de la page Alertes"))
                PastilleDeGravité(couleur: Thème.texteSecondaire, texte: vue == .tout ? String(localized: "Gris : confirmé par toi, ou noté pour mémoire", comment: "Légende de la page Alertes")
                                                                                     : String(localized: "Gris : confirmé par toi", comment: "Légende de la page Alertes"))
            }
            .repère("alertes.legende")
        }
    }
}

/// Une couleur et ce qu'elle veut dire, en une ligne.
private struct PastilleDeGravité: View {
    let couleur: Color
    let texte: String
    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(couleur).frame(width: 8, height: 8)
            Text(verbatim: texte).font(.caption).foregroundStyle(.secondary)
        }
    }
}

/// « Aujourd'hui », « Hier », ou la date, avec le compte par couleur. Fond opaque : la ligne reste
/// épinglée en haut pendant le défilement, et le texte qui passe dessous ne doit pas la traverser.
private struct EnTêteDeJour: View {
    @Environment(Vigie.self) private var vigie
    let jour: Date
    let faits: [Relevé]

    private var titre: String {
        let c = Calendar.current
        if c.isDateInToday(jour) { return String(localized: "Aujourd'hui", comment: "Journal de bord, titre du jour") }
        if c.isDateInYesterday(jour) { return String(localized: "Hier", comment: "Journal de bord, titre du jour") }
        return Langue.jour(jour)
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(titre).font(.headline)
            Spacer()
            // Seulement ce qui attend une réponse : le jour réglé n'affiche plus rien.
            ForEach([true, false], id: \.self) { grave in
                let k = faits.filter { $0.niveau >= .indicateur && RécitDUnFait.grave($0) == grave && !vigie.estTraitée($0) }.count
                if k > 0 {
                    HStack(spacing: 5) {
                        Circle().fill(grave ? Thème.rouge : Thème.orange).frame(width: 7, height: 7)
                        Text("\(k)").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Thème.fenêtre)
    }
}

/// Une ligne de la frise, et son détail quand elle est ouverte.
private struct LigneDuJournal: View {
    let groupe: VueJournalDeBord.Groupe
    let ouvert: Bool
    let traitée: Bool
    let bascule: () -> Void
    let confirme: () -> Void
    let rouvre: () -> Void
    let explique: () -> Void
    let ouvre: (Rubrique) -> Void

    /// 46 points pour « 14:05 », 64 pour « 12:51 PM » : à 46, l'heure sur douze heures passait à la ligne.
    private static let largeurDeLHeure: CGFloat = DateFormatter.dateFormat(fromTemplate: "j", options: 0, locale: .current)?.contains("a") == true ? 64 : 46

    private var relevé: Relevé { groupe.premier }
    private var grave: Bool { RécitDUnFait.grave(relevé) }
    /// Une alerte qui attend encore sa réponse.
    private var attend: Bool { relevé.niveau >= .indicateur && !traitée }
    private var couleur: Color { attend ? (grave ? Thème.rouge : Thème.orange) : Thème.texteSecondaire }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Button(action: bascule) {
                    HStack(alignment: .center, spacing: 12) {
                        Text(relevé.date, format: .dateTime.hour().minute())
                            .font(.callout.monospacedDigit())
                            .foregroundStyle(.secondary)
                            .lineLimit(1).frame(width: Self.largeurDeLHeure, alignment: .leading)
                        // L'ICÔNE DIT DE QUOI IL S'AGIT, SA COULEUR DIT LA GRAVITÉ. 28 points : la
                        // taille d'une icône de liste de macOS, lisible sans dominer le titre.
                        CarréTeinté(symbole: RécitDUnFait.symbole(relevé.capteur), couleur: couleur, côté: 28)
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 8) {
                                Text(RécitDUnFait.titre(relevé))
                                    .font(.body.weight(attend ? .semibold : .regular))
                                    .foregroundStyle(attend ? Thème.texte : Thème.texteSecondaire)
                                if groupe.faits.count > 1 {
                                    Text(verbatim: "×\(groupe.faits.count)").font(.caption.weight(.semibold).monospacedDigit()).foregroundStyle(couleur)
                                        .padding(.horizontal, 7).padding(.vertical, 1).background(couleur.opacity(0.14), in: .capsule)
                                }
                            }
                            if let s = RécitDUnFait.sujet(groupe.faits) {
                                Text(s).font(.callout).foregroundStyle(.secondary)
                                    .lineLimit(1).truncationMode(.middle)
                            }
                        }
                        Spacer(minLength: 8)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                if attend {
                    if grave {
                        Text(RécitDUnFait.gravité(relevé))
                            .font(.caption2.weight(.semibold)).textCase(.uppercase).kerning(0.6).foregroundStyle(couleur)
                            .padding(.horizontal, 8).padding(.vertical, 3)
                            .overlay(Capsule().strokeBorder(couleur, lineWidth: 1)).fixedSize()
                    }
                    Button(RécitDUnFait.réponse(relevé), action: confirme).buttonStyle(.neutrePetit).fixedSize()
                } else if traitée {
                    Label("Confirmé", systemImage: "checkmark").font(.caption.weight(.medium)).foregroundStyle(Thème.texteTertiaire).fixedSize()
                }
                Button(action: bascule) {
                    Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
                        .rotationEffect(.degrees(ouvert ? 90 : 0)).frame(width: 18, height: 28).contentShape(.rect)
                }
                .buttonStyle(.plain).accessibilityLabel(ouvert ? Text("Replier") : Text("Déplier"))
            }
            .padding(.vertical, 9)
            .padding(.horizontal, 12)

            if ouvert {
                DétailDuFait(groupe: groupe, traitée: traitée, rouvre: rouvre, explique: explique, ouvre: ouvre)
                    // Aligné sous le titre : 12 + l'heure + 12 + 28 + 12 points.
                    .padding(.leading, 64 + Self.largeurDeLHeure)
                    .padding(.trailing, 16)
                    .padding(.bottom, 14)
                    .transition(.opacity)
            }
        }
        // Données sur fond opaque, pas de verre. Une alerte qui attend garde son liseré de couleur.
        .background(Thème.carte.opacity(attend || ouvert ? 1 : 0.6), in: .rect(cornerRadius: 10))
        .overlay(alignment: .leading) {
            if attend {
                UnevenRoundedRectangle(topLeadingRadius: 10, bottomLeadingRadius: 10,
                                       bottomTrailingRadius: 0, topTrailingRadius: 0)
                    .fill(couleur)
                    .frame(width: 3)
            }
        }
    }
}

/// Ce que dit une ligne ouverte. Quatre blocs dans l'ordre où on se pose les questions : qu'est ce
/// que c'est, est ce que c'était moi, que dois je faire, et la preuve.
private struct DétailDuFait: View {
    @Environment(Vigie.self) private var vigie
    let groupe: VueJournalDeBord.Groupe
    let traitée: Bool
    let rouvre: () -> Void
    let explique: () -> Void
    let ouvre: (Rubrique) -> Void
    private var relevé: Relevé { groupe.premier }

    /// 12 : au delà, la liste des répétitions prendrait plus de place que l'explication.
    private static let répétitions = 12

    /// Le chemin que le Finder peut montrer, quel que soit le sujet qui le porte.
    private var cheminDuFichier: String? {
        switch relevé.sujet {
        case .fichier(let chemin), .vérificationAntivirus(_, let chemin): chemin
        default: nil
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            bloc(String(localized: "Ce que ça veut dire", comment: "Journal de bord, titre d'un bloc"), RécitDUnFait.explication(relevé))
            if let c = RécitDUnFait.contexte(relevé) {
                bloc(String(localized: "À ce moment là", comment: "Journal de bord, titre d'un bloc"), c)
            }
            if let q = RécitDUnFait.conseil(relevé) {
                Text("**Que faire :** \(q)")
                    .font(.callout)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if case .vérificationAntivirus(let empreinte, _) = relevé.sujet {
                if let v = vigie.vérificationsFaites.first(where: { $0.empreinte == empreinte && abs($0.date.timeIntervalSince(relevé.date)) < 60 })
                    ?? vigie.vérificationsFaites.first(where: { $0.empreinte == empreinte }) {
                    DétailDUneVérification(vérification: v)
                } else {
                    Text("Le détail de cette vérification n'est plus dans l'historique, qui garde les 500 dernières.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            if groupe.faits.count > 1 {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Les \(groupe.faits.count) fois").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    ForEach(groupe.faits.prefix(Self.répétitions)) { r in
                        Text(verbatim: r.date.formatted(date: .omitted, time: .standard) + "  " + (RécitDUnFait.chemin(r) ?? ""))
                            .font(.caption.monospacedDigit()).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle).textSelection(.enabled)
                    }
                }
            }
            VStack(alignment: .leading, spacing: 4) {
                Text("Ce que Vigyl a écrit, tel quel").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                Text(relevé.trace)
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                Text(relevé.date.formatted(date: .complete, time: .standard))
                    .font(.caption2).foregroundStyle(.tertiary)
            }
            HStack(spacing: 10) {
                Button(action: explique) { Label("Expliquer", systemImage: "sparkles") }
                    .buttonStyle(.glass)
                if let page = RécitDUnFait.page(relevé) {
                    Button(String(localized: "Ouvrir \(page.titre)", comment: "Panneau de la barre, aide d'un bouton")) { ouvre(page) }.buttonStyle(.glass)
                }
                if traitée { Button("Revenir dessus", action: rouvre).buttonStyle(.glass) }
                if let chemin = cheminDuFichier, chemin.hasPrefix("/"), FileManager.default.fileExists(atPath: chemin) {
                    Button {
                        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: chemin)])
                    } label: { Label("Afficher dans le Finder", systemImage: "folder") }
                        .buttonStyle(.glass)
                }
            }
            .controlSize(.small)
        }
    }

    private func bloc(_ titre: String, _ texte: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(titre).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            Text(texte).font(.callout).fixedSize(horizontal: false, vertical: true)
        }
    }
}

// MARK: Le récit d'un fait

/// UN FAIT RACONTÉ EN MOTS DE TOUS LES JOURS, à partir de ce qu'il porte de TYPÉ : son capteur, son
/// niveau, son sujet, l'intention mesurée. La trace, elle, reste la preuve affichée telle quelle :
/// elle a été écrite dans la langue de l'interface du moment et n'est jamais relue ni interprétée.
enum RécitDUnFait {
    /// DANGEREUX, OU SEULEMENT CHANGÉ. Le même partage que l'accueil (`PointDAttention.grave`) : reconnu par un
    /// antivirus ou par Apple, commande d'arnaque copiée, quelqu'un entré, journal réécrit. Le reste est un
    /// changement : la notification qu'il a envoyée ne le rend pas anormal.
    static func grave(_ r: Relevé) -> Bool {
        guard r.niveau >= .indicateur else { return false }
        if case .vérificationAntivirus = r.sujet { return true }
        switch r.capteur {
        case .analyse, .intention, .intrusion, .vigyl: return r.niveau == .interruption
        case .surfaceExécution, .posture, .persistance, .réseau, .arrivées, .applications: return false
        }
    }

    static func gravité(_ r: Relevé) -> String {
        guard r.niveau >= .indicateur else { return String(localized: "noté", comment: "Gravité d'un fait du journal de bord") }
        return grave(r) ? String(localized: "anormal", comment: "Gravité d'un fait du journal de bord") : String(localized: "à confirmer", comment: "Gravité d'un fait du journal de bord")
    }

    static func réponse(_ r: Relevé) -> String {
        switch r.capteur {
        case .surfaceExécution, .persistance, .applications: return String(localized: "C'était moi", comment: "Carte À traiter")
        case .arrivées where !grave(r): return String(localized: "C'était moi", comment: "Carte À traiter")
        default: return String(localized: "Vu", comment: "Carte À traiter")
        }
    }

    /// La page où agir sur la chose, quand ce n'est pas celle ci.
    static func page(_ r: Relevé) -> Rubrique? {
        switch r.capteur {
        case .surfaceExécution: .surface
        case .posture, .intrusion: .posture
        case .persistance: .shield
        case .réseau: .narc
        case .arrivées, .analyse: .bases
        case .applications: .applications
        case .intention, .vigyl: nil
        }
    }

    static func chemin(_ r: Relevé) -> String? {
        switch r.sujet {
        case .fichier(let c) where r.capteur != .persistance, .vérificationAntivirus(_, let c), .processus(_, let c): (c as NSString).abbreviatingWithTildeInPath
        default: nil
        }
    }

    /// Ce qui fait que deux faits du même jour sont « le même » : le capteur, la gravité, et la chose par son
    /// NOM. Trois project.pbxproj de trois projets se lisent comme une seule chose, leurs chemins sont dans le
    /// détail. Une commande copiée ne se réunit jamais : chacune est différente.
    static func cléDeGroupe(_ r: Relevé) -> String {
        let quoi: String = switch r.sujet {
        case .fichier(let c): r.capteur == .persistance ? c : (c as NSString).lastPathComponent
        case .vérificationAntivirus(let e, _): "antivirus " + e
        case .processus(_, let c): c
        case .application(let i): i
        case .contrôle(let nom): r.capteur == .intention ? r.id.uuidString : nom + r.trace
        case .vigyl: r.trace
        }
        return "\(r.capteur.rawValue)|\(r.niveau.rawValue)|\(quoi)"
    }

    /// La chose, et où elle est : « project.pbxproj, dans Vigyl.xcodeproj ».
    static func sujet(_ l: [Relevé]) -> String? {
        guard let s = sujet(l[0]) else { return nil }
        guard l[0].capteur != .persistance, case .fichier = l[0].sujet else { return s }
        let dossiers = Set(l.compactMap { r -> String? in if case .fichier(let c) = r.sujet { (c as NSString).deletingLastPathComponent } else { nil } })
        guard let d = dossiers.first else { return s }
        return dossiers.count == 1 ? String(localized: "\(s), dans \((d as NSString).lastPathComponent)", comment: "Page Alertes, un fichier et son dossier")
                                   : String(localized: "\(s), dans \(dossiers.count) dossiers", comment: "Page Alertes, un fichier de même nom dans plusieurs dossiers")
    }

    static func symbole(_ c: CapteurID) -> String {
        switch c {
        case .intention: "doc.on.clipboard"
        case .surfaceExécution: "terminal"
        case .posture: "checkmark.shield"
        case .persistance: "power"
        case .réseau: "globe"
        case .arrivées: "arrow.down.circle"
        case .analyse: "doc.viewfinder"
        case .applications: "square.stack"
        case .intrusion: "person.badge.key"
        case .vigyl: "eye"
        }
    }

    static func titre(_ r: Relevé) -> String {
        let marqué = r.niveau >= .indicateur
        switch r.capteur {
        case .intention:
            return marqué ? TexteDAlerte.copieTitre : String(localized: "Commande copiée, rien de suspect", comment: "Titre d'un fait du journal de bord")
        case .surfaceExécution:
            return String(localized: "Un fichier lancé automatiquement a changé", comment: "Titre d'un fait du journal de bord")
        case .posture:
            return marqué ? String(localized: "Une protection de macOS est à regarder", comment: "Titre d'un fait du journal de bord")
                : String(localized: "Protection de macOS vérifiée", comment: "Titre d'un fait du journal de bord")
        case .persistance:
            return marqué ? String(localized: "Un programme s'est ajouté au démarrage", comment: "Titre d'un fait du journal de bord")
                : String(localized: "Changement au démarrage, noté", comment: "Titre d'un fait du journal de bord")
        case .réseau:
            return String(localized: "Une application a parlé au réseau pour la première fois", comment: "Titre d'un fait du journal de bord")
        case .arrivées:
            if case .contrôle = r.sujet { return String(localized: "Inventaire des fichiers entrés", comment: "Titre d'un fait du journal de bord") }
            if case .vérificationAntivirus = r.sujet {
                return marqué ? String(localized: "Une base antivirus a reconnu un fichier", comment: "Titre d'un fait du journal de bord")
                    : String(localized: "Fichier vérifié par les bases antivirus", comment: "Titre d'un fait du journal de bord")
            }
            return marqué ? String(localized: "Un programme téléchargé est arrivé", comment: "Titre d'un fait du journal de bord")
                : String(localized: "Un fichier est arrivé", comment: "Titre d'un fait du journal de bord")
        case .analyse:
            return marqué ? String(localized: "Une règle d'Apple a reconnu un fichier", comment: "Titre d'un fait du journal de bord")
                : String(localized: "Fichier passé aux règles d'Apple", comment: "Titre d'un fait du journal de bord")
        case .applications:
            return marqué ? String(localized: "Deux applications portent la même identité", comment: "Titre d'un fait du journal de bord")
                : String(localized: "Identité partagée par un même éditeur", comment: "Titre d'un fait du journal de bord")
        case .intrusion:
            return marqué ? String(localized: "Quelqu'un est entré ou un compte a changé", comment: "Titre d'un fait du journal de bord")
                : String(localized: "Accès à ce Mac, noté", comment: "Titre d'un fait du journal de bord")
        case .vigyl:
            return marqué ? String(localized: "Vigyl a marqué un moment important", comment: "Titre d'un fait du journal de bord")
                : String(localized: "Vigyl", comment: "Titre d'un fait du journal de bord")
        }
    }

    /// La chose concernée, lisible : un nom de fichier, une application, une protection.
    static func sujet(_ r: Relevé) -> String? {
        switch r.sujet {
        case .vigyl: return r.trace
        case .application(let identifiant): return NomApplication.nom(pour: identifiant)
        case .fichier(let chemin):
            // Un élément de démarrage porte un identifiant (« launchd:… ») : la trace dit mieux son nom.
            if r.capteur == .persistance { return r.trace }
            return (chemin as NSString).lastPathComponent
        case .processus(_, let chemin): return (chemin as NSString).lastPathComponent
        case .vérificationAntivirus(_, let chemin): return (chemin as NSString).lastPathComponent
        case .contrôle:
            // Les protections et le presse-papiers : la trace commence par le nom et l'état.
            return r.trace
        }
    }

    static func explication(_ r: Relevé) -> String {
        if case .vérificationAntivirus = r.sujet {
            return String(localized: "Vigyl a envoyé l'empreinte de ce fichier, jamais le fichier, aux bases antivirus que tu as branchées. Le détail de chaque service est ci-dessous.", comment: "Explication d'un fait du journal de bord")
        }
        return switch r.capteur {
        case .intention: String(localized: "Vigyl regarde ce que tu copies, sans jamais garder le texte, pour repérer les commandes qu'un site ou un message te pousse à coller dans le Terminal. C'est une arnaque courante sur Mac : rien ne se passe tant que tu ne colles pas.", comment: "Explication d'un fait du journal de bord")
        case .surfaceExécution: String(localized: "Certains fichiers sont lus et exécutés tout seuls par ton Mac ou tes outils : réglages du Terminal, configuration d'un outil de développement. Les modifier, c'est faire exécuter quelque chose à chaque ouverture.", comment: "Explication d'un fait du journal de bord")
        case .posture: String(localized: "Vigyl vérifie les protections intégrées à macOS : chiffrement du disque, Gatekeeper, pare-feu, mises à jour, accès à distance. Une protection éteinte n'est pas une attaque, c'est une porte moins bien fermée.", comment: "Explication d'un fait du journal de bord")
        case .persistance: String(localized: "Un programme peut s'inscrire pour se relancer tout seul à chaque démarrage. Les applications le font pour leurs mises à jour, et les logiciels malveillants aussi, pour rester sur le Mac.", comment: "Explication d'un fait du journal de bord")
        case .réseau: String(localized: "Vigyl connaît toutes les applications qui ont déjà parlé au réseau sur ce Mac. Une nouvelle venue est notée la première fois qu'elle parle.", comment: "Explication d'un fait du journal de bord")
        case .arrivées: String(localized: "Tout ce qui arrive par le réseau sur ton Mac (téléchargement, image disque, paquet d'installation) est noté, avec l'application qui l'a apporté.", comment: "Explication d'un fait du journal de bord")
        case .analyse: String(localized: "Les fichiers qui peuvent s'exécuter passent sous les règles qu'Apple écrit contre les logiciels malveillants connus. Si aucune ne réagit, ça ne veut pas dire « sain », seulement « pas reconnu ».", comment: "Explication d'un fait du journal de bord")
        case .applications: String(localized: "macOS accroche tes autorisations (caméra, fichiers, réseau) à l'identité d'une application. Deux applications de même identité partagent ces autorisations.", comment: "Explication d'un fait du journal de bord")
        case .intrusion: String(localized: "Vigyl note qui ouvre une session sur ce Mac, qui se connecte à ses portes à distance (session SSH, partage d'écran, partage de fichiers), et chaque compte ou administrateur qui apparaît. Une connexion venue d'ailleurs n'est pas forcément une attaque : c'est toi depuis un autre appareil, ou quelqu'un d'autre.", comment: "Explication d'un fait du journal de bord")
        case .vigyl: String(localized: "Ce que Vigyl dit de lui-même : son démarrage, la vérification de son journal, le gel de la scène.", comment: "Explication d'un fait du journal de bord")
        }
    }

    static func contexte(_ r: Relevé) -> String? {
        var morceaux: [String] = []
        if let s = r.intention.secondesDepuisDernièreEntrée {
            let n = Int(s)
            // 15 secondes : le temps d'un geste et de sa conséquence (télécharger, puis le fichier
            // arrive). 10 minutes : au delà, personne n'était devant le Mac.
            if n < 15 {
                morceaux.append(String(localized: "Tu utilisais le clavier ou la souris \(n) s avant : c'est probablement un de tes gestes.", comment: "Contexte d'un fait du journal de bord"))
            } else if n >= 600 {
                morceaux.append(String(localized: "Personne n'avait touché au clavier ni à la souris depuis \(n / 60) min : ça s'est fait sans toi.", comment: "Contexte d'un fait du journal de bord"))
            } else {
                morceaux.append(String(localized: "Dernière frappe ou dernier clic \(n) s avant.", comment: "Contexte d'un fait du journal de bord"))
            }
        }
        if let app = r.intention.appAuPremierPlan, !app.isEmpty {
            morceaux.append(String(localized: "Au premier plan : \(NomApplication.nom(pour: app)).", comment: "Contexte d'un fait du journal de bord"))
        }
        return morceaux.isEmpty ? nil : morceaux.joined(separator: " ")
    }

    /// Le geste conseillé, pour l'orange et le rouge seulement : ce qui est gris ne demande rien.
    static func conseil(_ r: Relevé) -> String? {
        guard r.niveau >= .indicateur else { return nil }
        switch r.capteur {
        case .intention: return TexteDAlerte.copieConseil
        case .surfaceExécution: return TexteDAlerte.surfaceConseil
        case .posture:
            if case .contrôle(let id) = r.sujet { return TexteDAlerte.protectionConseil(id) }
            return TexteDAlerte.protectionConseil("")
        case .persistance: return TexteDAlerte.démarrageNouveauConseil
        case .réseau: return TexteDAlerte.premièreParoleConseil
        case .arrivées:
            if case .vérificationAntivirus = r.sujet {
                return String(localized: "Ne l'ouvre pas et ne le décompresse pas. Le mettre à la corbeille est sans risque.", comment: "Conseil d'un fait du journal de bord")
            }
            return TexteDAlerte.arrivéeConseil
        case .analyse: return TexteDAlerte.règleConseil
        case .applications: return TexteDAlerte.identitéConseil
        case .intrusion: return TexteDAlerte.intrusionConseil
        case .vigyl: return nil
        }
    }
}
