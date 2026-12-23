//  Console.swift
//  Vigyl
//
//  Le panneau de la barre de menus. Il répond à une seule question avant toutes les autres :
//  est-ce que quelque chose ne va pas ? Il ne dit jamais « ton Mac est sain » (D5) : il dit
//  ce qu'il a regardé, et ce qu'il ne regarde pas encore.
//
//  Maintenant, de haut en bas, seulement ce qui change ou ce qui attend un geste :
//  1. l'état en une ligne, dans la couleur de son sens, et les capteurs en un point ;
//  2. les alertes graves, chacune avec « Voir » qui ouvre SA rubrique ;
//  3. « À traiter » : les nouveautés qui attendent une décision, une ligne par rubrique ;
//  4. « En ce moment » : le Mac, le réseau et les portefeuilles, en chiffres qui bougent ;
//  5. « Rubriques » : les neuf rubriques de la barre, icône ET titre, chacune ouvre la sienne ;
//  6. le battement et le journal, puis Ouvrir et Quitter.
//  Deux autres onglets, Mémoire et Activité, quittent ou forcent à quitter une app (voir
//  PanneauProcessus.swift).
//  Les réglages de macOS « à regarder » (pare feu, session à distance, compte administrateur)
//  restent sur l'accueil et dans Défenses : ils n'ont rien de neuf à dire à chaque ouverture.

import AppKit
import SwiftUI

struct Console: View {
    @Environment(Vigie.self) private var vigie
    @Environment(\.openWindow) private var openWindow
    @Environment(\.dismiss) private var ferme
    enum Onglet: String, CaseIterable, Identifiable { case vigyl, mémoire, activité; var id: String { rawValue } }
    @State private var onglet: Onglet = .vigyl
    @State private var lecture = LectureActivité()

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            entête
            // Les alertes graves restent visibles quel que soit l'onglet : c'est l'œil rouge qui
            // a fait ouvrir le panneau.
            if !vigie.alertesGraves.isEmpty { alertesGraves }
            Picker("", selection: $onglet) {
                Text("Vigyl").tag(Onglet.vigyl)
                Text("Mémoire").tag(Onglet.mémoire)
                Text("Activité").tag(Onglet.activité)
            }
            .pickerStyle(.segmented).labelsHidden()
            switch onglet {
            case .vigyl:
                if !nouveautés.isEmpty { àTraiter }
                enCeMoment
                rubriques
                nettoyer
            case .mémoire:
                OngletMémoireDuPanneau(lecture: lecture)
            case .activité:
                OngletActivitéDuPanneau(lecture: lecture)
            }
            if let erreur = vigie.dernièreErreur { erreurJournal(erreur) }
            PiedDuPanneau(ouvre: { ouvre(nil) })
        }
        // LA LECTURE NE TOURNE QUE SUR LES DEUX ONGLETS DE GESTE, ET PANNEAU VISIBLE. Elle relit
        // 1 400 processus toutes les 3 s ; le panneau caché par `orderOut` n'est pas toujours
        // détruit, d'où le test de visibilité à chaque tour.
        .task(id: onglet) {
            guard onglet != .vigyl else { return }
            lecture.mémoire.journalise = { [vigie] ligne in vigie.trace("mémoire", ligne) }
            await lecture.boucle(visible: {
                NSApplication.shared.windows.contains { $0.className.contains("MenuBarExtra") && $0.isVisible }
            })
        }
        // La largeur est posée sur le CONTENU, puis la marge s'ajoute autour. Dans l'autre ordre,
        // la marge est comprise dans la largeur et le contenu déborde, ce qui l'a rogné des deux
        // côtés le 7 septembre 2026. 344 + 2 × 18 = 380 points de large.
        .frame(width: 344, alignment: .leading)
        .padding(18)
        .onExitCommand { fermeLePanneau() }
    }

    // MARK: 1. L'en tête

    private var entête: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text("Vigyl")
                    .font(.system(size: 11.5, weight: .semibold))
                    .tracking(1.4)
                    .textCase(.uppercase)
                    .foregroundStyle(Thème.texteSecondaire)
                Spacer(minLength: 8)
                Button { ouvre(.ensemble) } label: {
                    let aveugles = vigie.capteursAveugles
                    PointDÉtat(texte: aveugles == 0
                               ? String(localized: "\(vigie.états.count) capteurs actifs", comment: "Panneau de la barre ; accordé au pluriel par le catalogue")
                               : String(localized: "\(aveugles) aveugles", comment: "Capteurs aveugles, accordé au pluriel par le catalogue"),
                               couleur: aveugles == 0 ? Thème.vert : Thème.orange)
                }
                .buttonStyle(.plain)
                .help("Les capteurs de Vigyl, sur l'accueil. Un capteur aveugle n'est jamais vert.")
            }
            // La même phrase que l'en tête de la fenêtre : deux endroits, un seul état.
            ÉtatDeLaFenêtre(taille: 17)
        }
    }

    // MARK: 2. Les alertes graves

    private var alertesGraves: some View {
        VStack(alignment: .leading, spacing: 8) {
            ÉtiquetteDeSection(titre: vigie.alertesGraves.count == 1
                               ? String(localized: "1 chose anormale", comment: "Panneau de la barre")
                               : String(localized: "\(vigie.alertesGraves.count) choses anormales", comment: "Panneau de la barre"))
            ForEach(vigie.alertesGraves.prefix(3)) { a in
                VStack(alignment: .leading, spacing: 6) {
                    Text(a.titre).font(.system(size: 13.5, weight: .semibold)).foregroundStyle(Thème.texte)
                        .lineLimit(1).truncationMode(.middle)
                    Text(a.détail).font(.system(size: 12)).foregroundStyle(Thème.texteSecondaire).lineLimit(4)
                        .fixedSize(horizontal: false, vertical: true)
                    if let extrait = a.extrait { ExtraitDeCommande(texte: extrait, lignes: 5) }
                    HStack(spacing: 8) {
                        Spacer()
                        if a.acquittable {
                            Button("C'est OK") { withAnimation(.snappy) { vigie.acquitte(a) } }
                                .buttonStyle(.neutrePetit)
                                .help("Tu as regardé et ce n'est pas un danger : l'œil arrête de clignoter pour cette alerte. Elle reste au journal de bord.")
                        }
                        Button("Voir") { ouvre(Rubrique(rawValue: a.rubrique)) }
                            .buttonStyle(.pleinRouge)
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Thème.rouge.opacity(0.10), in: .rect(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Thème.rouge.opacity(0.35), lineWidth: 1))
            }
            if vigie.alertesGraves.count > 3 {
                Button(String(localized: "+ \(vigie.alertesGraves.count - 3) autres, sur l'accueil", comment: "Panneau de la barre")) { ouvre(.ensemble) }
                    .buttonStyle(.plain).font(.system(size: 12)).foregroundStyle(Thème.texteSecondaire)
            }
        }
    }

    // MARK: 3. À traiter

    private struct Nouveauté: Identifiable {
        let rubrique: Rubrique
        let compte: String
        var id: String { rubrique.rawValue }
    }

    /// Ce qui attend une décision, une ligne par rubrique, dans l'ordre de la barre. Seules les
    /// rubriques qui ont quelque chose à trancher apparaissent : une ligne à zéro serait du bruit.
    private var nouveautés: [Nouveauté] {
        var l: [Nouveauté] = []
        let démarrage = vigie.nouveautésShield.count
        if démarrage > 0 { l.append(.init(rubrique: .shield, compte: String(localized: "\(démarrage) nouveautés", comment: "Panneau de la barre ; accordé au pluriel par le catalogue"))) }
        let surface = vigie.nouveautésSurface.count
        if surface > 0 { l.append(.init(rubrique: .surface, compte: String(localized: "\(surface) nouveautés", comment: "Panneau de la barre ; accordé au pluriel par le catalogue"))) }
        let arrivées = vigie.nouvellesArrivées.count
        if arrivées > 0 { l.append(.init(rubrique: .arrivées, compte: String(localized: "\(arrivées) à regarder", comment: "Panneau de la barre ; accordé au pluriel par le catalogue"))) }
        let identités = vigie.identitésÀRegarder.count
        if identités > 0 { l.append(.init(rubrique: .applications, compte: String(localized: "\(identités) identités partagées", comment: "Panneau de la barre ; accordé au pluriel par le catalogue"))) }
        return l
    }

    private var àTraiter: some View {
        VStack(alignment: .leading, spacing: 8) {
            ÉtiquetteDeSection(titre: String(localized: "À traiter", comment: "Panneau de la barre"),
                               précision: String(localized: "attend ta décision", comment: "Panneau de la barre"))
            VStack(spacing: 0) {
                ForEach(nouveautés) { n in
                    Button { ouvre(n.rubrique) } label: {
                        HStack(spacing: 10) {
                            CarréTeinté(symbole: n.rubrique.symbole, couleur: Thème.orange, côté: 26)
                            Text(n.rubrique.titre).font(.system(size: 13.5, weight: .medium)).foregroundStyle(Thème.texte)
                            Spacer(minLength: 8)
                            Text(n.compte).font(.system(size: 12.5)).foregroundStyle(Thème.orange)
                            Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold)).foregroundStyle(Thème.texteTertiaire)
                        }
                        .padding(.vertical, 8).padding(.horizontal, 10)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.ligneDuPanneau)
                    if n.id != nouveautés.last?.id { Divider().padding(.leading, 46) }
                }
            }
            .clipShape(.rect(cornerRadius: 12, style: .continuous))
            .surfaceDePanneau(rayon: 12)
        }
    }

    // MARK: 4. En ce moment

    private var enCeMoment: some View {
        VStack(alignment: .leading, spacing: 8) {
            ÉtiquetteDeSection(titre: String(localized: "En ce moment", comment: "Panneau de la barre"))
            // Quatre tuiles et non plus une carte coupée de traits : chacune s'éclaire sous la
            // souris et mène à sa rubrique. 4 × 81,5 + 3 × 6 = 344.
            HStack(alignment: .top, spacing: 6) {
                celluleProcesseur
                celluleMémoire
                celluleRéseau
                celluleCrypto
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }


    /// Le processeur du dernier relevé (sur 10 s). Orange seulement si macOS dit le Mac chaud (D5).
    private var celluleProcesseur: some View {
        let r = vigie.relevésPerformance.last
        // La courbe : les 60 derniers relevés, soit 10 minutes à un relevé toutes les 10 s.
        let courbe = vigie.relevésPerformance.suffix(60).compactMap(\.cpuOccupé)
        let couleur: Color? = (r?.thermique ?? 0) >= 2 ? Thème.orange : nil
        return cellule(rubrique: .performance, symbole: "cpu", titre: String(localized: "Processeur", comment: "Panneau de la barre, cellule"),
                       valeur: r?.cpuOccupé.map { "\(Int($0.rounded())) %" } ?? "…",
                       contexte: r?.charge.map { String(localized: "charge \($0.formatted(.number.precision(.fractionLength(1)).locale(Langue.locale)))", comment: "Panneau de la barre, cellule Processeur") } ?? "",
                       couleur: couleur) {
            PetiteCourbe(valeurs: courbe, couleur: couleur ?? Thème.bleu).frame(height: 16)
                .help("Les 10 dernières minutes")
        }
    }

    /// La mémoire UTILISÉE, comme la carte Mémoire de l'accueil et le « Mémoire utilisée » du
    /// Moniteur d'activité : mémoire des apps + mémoire réservée au système + mémoire comprimée,
    /// sur le total. Lue à chaque dessin (host_statistics64, une lecture du noyau). Orange seulement
    /// quand macOS dit la pression tendue ou critique.
    private var celluleMémoire: some View {
        var part: Int?
        if let c = CompositionMémoire(vm: SignauxPerformance.mémoire(), taillePage: SignauxPerformance.taillePage, total: SignauxPerformance.mémoireTotale) {
            let utilisée = Double(c.programmes + c.système + c.compressée)
            part = Int((utilisée / Double(max(c.total, 1)) * 100).rounded())
        }
        let pression = SignauxPerformance.pression()
        let couleur: Color? = (pression ?? 1) >= 2 ? Thème.orange : nil
        return cellule(rubrique: .performance, symbole: "memorychip", titre: String(localized: "Mémoire", comment: "Tuile Performance"),
                       valeur: part.map { "\($0) %" } ?? "…",
                       contexte: String(localized: "pression \(VuePerformance.motPression(pression).lowercased(with: Langue.locale))", comment: "Panneau de la barre, onglet Mémoire"),
                       couleur: couleur) {
            // La jauge de la mémoire utilisée, sur toute la largeur de la tuile.
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.primary.opacity(0.10))
                    Capsule().fill(couleur ?? Thème.bleu).frame(width: g.size.width * CGFloat(min(max(Double(part ?? 0) / 100, 0), 1)))
                }
            }
            .frame(height: 4)
            .padding(.vertical, 6)
        }
    }

    /// Le réseau d'aujourd'hui : les flux coupés par tes règles et les premières paroles.
    private var celluleRéseau: some View {
        let coupés = vigie.coupésAujourdhui
        let premières = vigie.nombreDePremièresParolesAujourdhui
        return cellule(rubrique: .narc, titre: String(localized: "Réseau", comment: "Nom d'une rubrique, dans la barre du haut et le titre de la fenetre"),
                       valeur: Nombre.lisible(coupés),
                       contexte: premières == 0
                           ? String(localized: "coupés, aucune 1re parole", comment: "Panneau de la barre, cellule Réseau")
                           : String(localized: "coupés, \(premières) 1res paroles", comment: "Panneau de la barre, cellule Réseau ; accordé au pluriel par le catalogue"),
                       couleur: nil)
    }

    /// Les portefeuilles : combien sont sous garde, et combien d'extensions restent à vérifier.
    private var celluleCrypto: some View {
        let c = vigie.coffre
        let gardées = c?.apps.filter { $0.gardéeDepuis != nil }.count ?? 0
        let extensions = c?.navigateurs.flatMap(\.extensions) ?? []
        let àVérifier = extensions.filter { $0.verdict != .officielle && $0.verdict != .reconnue }.count
        return cellule(rubrique: .crypto, titre: String(localized: "Crypto", comment: "Panneau de la barre, cellule"),
                       valeur: c == nil ? "…" : "\(gardées)",
                       contexte: àVérifier == 0
                           ? String(localized: "sous garde", comment: "Panneau de la barre, cellule Crypto")
                           : String(localized: "sous garde, \(àVérifier) à vérifier", comment: "Panneau de la barre, cellule Crypto ; accordé au pluriel par le catalogue"),
                       couleur: àVérifier > 0 ? Thème.orange : nil)
    }

    private func cellule(rubrique: Rubrique, symbole: String? = nil, titre: String, valeur: String, contexte: String, couleur: Color?) -> some View {
        cellule(rubrique: rubrique, symbole: symbole, titre: titre, valeur: valeur, contexte: contexte, couleur: couleur) { EmptyView() }
    }

    private func cellule<Bas: View>(rubrique: Rubrique, symbole: String? = nil, titre: String, valeur: String, contexte: String, couleur: Color?,
                                    @ViewBuilder bas: () -> Bas) -> some View {
        Button { ouvre(rubrique) } label: {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 4) {
                    Image(systemName: symbole ?? rubrique.symbole).font(.system(size: 10.5, weight: .medium))
                    Text(titre).font(.system(size: 11, weight: .medium)).lineLimit(1).minimumScaleFactor(0.8)
                }
                .foregroundStyle(Thème.texteSecondaire)
                Text(valeur)
                    .font(.system(size: 20, weight: .semibold).monospacedDigit())
                    .foregroundStyle(couleur ?? Thème.texte)
                    .lineLimit(1).minimumScaleFactor(0.7)
                bas()
                Text(contexte)
                    .font(.system(size: 11))
                    .foregroundStyle(couleur ?? Thème.texteTertiaire)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            // 8 points de marge : quatre tuiles de 81,5 points dans 344.
            .padding(8)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .contentShape(.rect)
        }
        .buttonStyle(.tuileDuPanneau)
        .help(String(localized: "Ouvrir \(rubrique.titre)", comment: "Panneau de la barre, aide d'un bouton"))
    }

    // MARK: 5. Les rubriques

    /// Les neuf rubriques de la barre de la fenêtre, dans son ordre, chacune avec son titre.
    /// 3 colonnes : 3 × 108 + 2 × 10 = 344, la largeur du panneau.
    private var rubriques: some View {
        VStack(alignment: .leading, spacing: 8) {
            ÉtiquetteDeSection(titre: String(localized: "Rubriques", comment: "Panneau de la barre"))
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) {
                ForEach(Rubrique.barre) { r in
                    Button { ouvre(r) } label: {
                        VStack(spacing: 6) {
                            Image(systemName: r.symbole).font(.system(size: 16, weight: .medium))
                                .foregroundStyle(Thème.texte)
                                .frame(height: 20)
                            Text(r.titre).font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(Thème.texteSecondaire)
                                .lineLimit(1).minimumScaleFactor(0.8)
                        }
                        .frame(maxWidth: .infinity, minHeight: 58, maxHeight: 58)
                        .contentShape(.rect)
                    }
                    .buttonStyle(TuileDuPanneau(rayon: 10))
                    .help(String(localized: "Ouvrir \(r.titre)", comment: "Panneau de la barre, aide d'un bouton"))
                }
            }
        }
    }

    private var nettoyer: some View {
        Button {
            fermeLePanneau()
            NotificationCenter.default.post(name: .vigylOuvreLeNettoyage, object: nil)
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "bubbles.and.sparkles").font(.system(size: 15, weight: .medium)).frame(width: 22)
                Text("Nettoyer ton Mac").font(.system(size: 13, weight: .medium))
                Spacer(minLength: 8)
                Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold)).foregroundStyle(Thème.texteTertiaire)
            }
            .foregroundStyle(Thème.texte)
            .padding(.horizontal, 12).frame(height: 38)
            .contentShape(.rect)
        }
        .buttonStyle(TuileDuPanneau(rayon: 10))
    }

    private func erreurJournal(_ texte: String) -> some View {
        Label(texte, systemImage: "exclamationmark.triangle.fill")
            .font(.caption)
            .foregroundStyle(Thème.rouge)
            .lineLimit(3)
    }

    // MARK: Ouvrir une rubrique

    /// Ouvre la fenêtre sur la rubrique demandée (l'accueil si nil) et referme le panneau.
    private func ouvre(_ rubrique: Rubrique?) {
        vigie.rubriqueDemandée = (rubrique ?? .ensemble).rawValue
        fermeLePanneau()
        openWindow(id: FenêtrePrincipale.identifiant)
        NSApplication.shared.activate()
    }

    /// Referme le panneau de la barre de menus. Sans ça, il restait ouvert par dessus la fenêtre
    /// qu'on vient de demander, ce qui obligeait à cliquer ailleurs pour s'en débarrasser.
    private func fermeLePanneau() {
        ferme()
        // Filet : `dismiss` est documenté pour le contenu d'un MenuBarExtra en style fenêtre, mais
        // il ne ferme pas le panneau sur toutes les versions.
        DispatchQueue.main.async {
            let restés = NSApplication.shared.windows.filter { $0.className.contains("MenuBarExtra") && $0.isVisible }
            for fenêtre in restés { fenêtre.orderOut(nil) }
            vigie.trace("vigyl", restés.isEmpty
                ? String(localized: "panneau de la barre de menus refermé par SwiftUI", comment: "Texte de Vigyl : trace, constat ou notification")
                : String(localized: "panneau de la barre de menus encore visible après la demande de fermeture : caché de force (\(restés.count) fenêtre)", comment: "Texte de Vigyl : trace, constat ou notification"))
        }
    }
}

// MARK: 6. Le pied du panneau

/// Le battement et le journal, puis Ouvrir et Quitter. SEUL à se redessiner chaque seconde : avant,
/// la `TimelineView` d'une seconde enveloppait tout le panneau, qui se recalculait en entier pour
/// faire avancer le compteur du battement.
private struct PiedDuPanneau: View {
    @Environment(Vigie.self) private var vigie
    let ouvre: () -> Void
    static let largeurDesBoutons: CGFloat = 120

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            TimelineView(.periodic(from: .now, by: 1)) { _ in
                let maintenant = vigie.horloge.maintenant()
                HStack(spacing: 6) {
                    Circle()
                        .fill(vigie.battementRécent ? Thème.vert : Thème.rouge)
                        .frame(width: 6, height: 6)
                    Text(battementTexte(maintenant))
                        .font(.system(size: 11.5))
                        .foregroundStyle(Thème.texteSecondaire)
                    Spacer()
                    if let i = vigie.intégrité {
                        Text(i.intacte ? String(localized: "Journal intact, \(i.lignes) lignes", comment: "Texte de Vigyl") : String(localized: "Chaîne cassée", comment: "Texte de Vigyl"))
                            .font(.system(size: 11.5))
                            .foregroundStyle(i.intacte ? Thème.texteSecondaire : Thème.rouge)
                    }
                }
            }
            HStack {
                Button(action: ouvre) { Text("Ouvrir Vigyl").frame(minWidth: Self.largeurDesBoutons) }
                    .buttonStyle(.plein)
                    .keyboardShortcut(.defaultAction)
                Spacer()
                // Rouge plein, écrit en blanc : quitter arrête tous les capteurs, c'est la seule
                // action de ce panneau qui fait perdre quelque chose.
                Button { NSApplication.shared.terminate(nil) } label: { Text("Quitter").frame(minWidth: Self.largeurDesBoutons) }
                    .buttonStyle(BoutonPlein(couleur: Thème.rouge, texte: .white))
                    .keyboardShortcut("q")
            }
        }
    }

    private func battementTexte(_ maintenant: Date) -> String {
        guard let d = vigie.dernierBattement else { return String(localized: "Aucun battement encore", comment: "Texte de Vigyl") }
        let s = Int(maintenant.timeIntervalSince(d))
        return vigie.battementRécent ? String(localized: "Battement il y a \(s) s", comment: "Texte de Vigyl") : String(localized: "Silence depuis \(s) s", comment: "Texte de Vigyl")
    }
}
