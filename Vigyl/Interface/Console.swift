//  Console.swift
//  Vigyl
//
//  Le panneau de la barre de menus. Il répond à une seule question avant toutes les autres :
//  est-ce que quelque chose ne va pas ? Il ne dit jamais « ton Mac est sain » (D5) : il dit
//  ce qu'il a regardé, et ce qu'il ne regarde pas encore.

import AppKit
import SwiftUI

struct Console: View {
    @Environment(Vigie.self) private var vigie
    @Environment(\.dismiss) private var ferme
    /// Posé quand l'œil est groupé avec les widgets : le panneau est alors une fenêtre de Vigyl (voir
    /// `PanneauDeWidget`), que `dismiss` ne connaît pas.
    var fermeLeGroupe: (() -> Void)?
    private var icônes: IcônesDeLaBarre { .partagé }
    /// Ce qui est sous la souris : son nom s'affiche dessous pour une app, au dessus pour une page de Vigyl.
    @State private var survolé: String?
    init(fermeLeGroupe: (() -> Void)? = nil, survolé: String? = nil) { self.fermeLeGroupe = fermeLeGroupe; _survolé = State(initialValue: survolé) }
    private var trait: some View { Rectangle().fill(Color.primary.opacity(0.09)).frame(height: 1) }

    /// UNE ICÔNE SANS CADRE, et son nom quand la souris est dessus, comme la page Barre de menus. `place` et `sur` :
    /// sa colonne et leur nombre. Aux deux bouts le nom s'aligne sur l'icône au lieu de se centrer : la fenêtre
    /// s'arrête 14 points plus loin et le couperait.
    private func pastille<Dessin: View>(_ id: String, _ nom: String, place: Int, sur: Int, auDessus: Bool = false, largeur: CGFloat, hauteur: CGFloat, _ geste: @escaping () -> Void, @ViewBuilder _ dessin: () -> Dessin) -> some View {
        Button(action: geste) {
            dessin().frame(width: largeur, height: hauteur)
                .background(Color.primary.opacity(survolé == id ? 0.12 : 0), in: .rect(cornerRadius: 9, style: .continuous)).contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { oui in if oui { survolé = id } else if survolé == id { survolé = nil } }
        .overlay(alignment: Alignment(horizontal: place < 3 ? .leading : place >= sur - 3 ? .trailing : .center, vertical: auDessus ? .top : .bottom)) {
            if survolé == id {
                Text(nom).font(.system(size: 11.5, weight: .medium)).foregroundStyle(Thème.texte).lineLimit(1).fixedSize()
                    .padding(.horizontal, 8).frame(height: 22).background(Thème.relief, in: .capsule).overlay(Capsule().strokeBorder(Thème.liseréFort, lineWidth: 1))
                    .shadow(color: .black.opacity(0.3), radius: 7, y: 3).offset(y: auDessus ? -24 : 24).allowsHitTesting(false).accessibilityHidden(true)
            }
        }
        .zIndex(survolé == id ? 1 : 0)
        .accessibilityLabel(nom)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !vigie.alertesGraves.isEmpty { alertesGraves }
            CarteDeMiseÀJour()
            if !nouveautés.isEmpty { àTraiter }
            if vigie.capteursAveugles > 0 { aveugles }
            rangées
            trait
            rubriques
            trait
            if !retours.isEmpty { nouveauxRetours; trait }
            if let erreur = vigie.dernièreErreur { erreurJournal(erreur) }
            PiedDuPanneau(ouvre: { ouvre(nil) })
        }
        .onAppear { icônes.relis() }
        // La largeur est posée sur le CONTENU, puis la marge s'ajoute autour. Dans l'autre ordre,
        // la marge est comprise dans la largeur et le contenu déborde, ce qui l'a rogné des deux
        // côtés le 7 septembre 2026. 312 + 2 × 14 = 340 points de large.
        .frame(width: 312, alignment: .leading)
        .padding(.horizontal, 14).padding(.top, 14).padding(.bottom, 8)
        .onExitCommand { fermeLePanneau() }
    }

    // MARK: 1. Les icônes masquées

    /// 8 par ligne : 8 × 39 = 312. L'icône de l'app et pas sa petite image de la barre : la lire demanderait
    /// d'enregistrer l'écran, et Vigyl ne le demande pas.
    @ViewBuilder private var rangées: some View {
        let l = icônes.rangées
        if icônes.active, !l.isEmpty {
            RangéeQuiPasseÀLaLigne(espace: 0) {
                ForEach(Array(l.enumerated()), id: \.element.id) { n, a in
                    pastille(a.id, a.nom, place: n % 8, sur: 8, largeur: 39, hauteur: 38, { fermeLePanneau(); icônes.ouvre(a) }) {
                        if let s = a.symbole { Image(systemName: s).font(.system(size: 16, weight: .medium)).foregroundStyle(a.système ? Thème.texteSecondaire : Thème.orange) }
                        else { Image(nsImage: IcônesDeLaBarre.image(a.chemin)).resizable().interpolation(.high).frame(width: 27, height: 27) }
                    }
                }
            }
            .zIndex(2)
        } else if let c = icônes.concurrent {
            VStack(alignment: .leading, spacing: 9) {
                Label { Text(String(localized: "\(c) range déjà ta barre", comment: "Panneau de la barre ; un nom d'app")).font(.system(size: 13, weight: .medium)).foregroundStyle(Thème.texte) }
                    icon: { Image(systemName: "exclamationmark.triangle").font(.system(size: 13, weight: .medium)).foregroundStyle(Thème.orange) }
                Button(String(localized: "Fermer \(c) et reprendre la barre", comment: "Barre de menus, bouton ; un nom d'app")) { icônes.fermeLeConcurrent() }.buttonStyle(.neutrePetit)
            }
            .padding(12).frame(maxWidth: .infinity, alignment: .leading).surfaceDePanneau(rayon: 11)
        } else {
            Button {
                ouvre(.widgets)
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "menubar.rectangle").font(.system(size: 14, weight: .medium)).frame(width: 22)
                    Text((icônes.active ? String(localized: "Aucune app masquée n'est ouverte", comment: "Panneau de la barre") : String(localized: "Ranger des icônes ici", comment: "Panneau de la barre")))
                        .font(.system(size: 13, weight: .medium)).lineLimit(1)
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold)).foregroundStyle(Thème.texteTertiaire)
                }
                .foregroundStyle(Thème.texte).padding(.horizontal, 12).frame(height: 38).contentShape(.rect)
            }
            .buttonStyle(TuileDuPanneau(rayon: 11))
        }
    }

    /// Un capteur aveugle ne se tait jamais.
    private var aveugles: some View {
        Button { ouvre(.ensemble) } label: {
            PointDÉtat(texte: String(localized: "\(vigie.capteursAveugles) aveugles", comment: "Capteurs aveugles, accordé au pluriel par le catalogue"), couleur: Thème.orange)
        }
        .buttonStyle(.plain)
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
                                .help("Tu as regardé et ce n'est pas un danger : l'œil arrête de clignoter pour cette alerte. Elle reste dans Alertes.")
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
        let démarrage = vigie.démarragesÀTrancher
        if démarrage > 0 { l.append(.init(rubrique: .shield, compte: String(localized: "\(démarrage) nouveautés", comment: "Panneau de la barre ; accordé au pluriel par le catalogue"))) }
        let surface = vigie.surfaceÀTrancher
        if surface > 0 { l.append(.init(rubrique: .surface, compte: String(localized: "\(surface) nouveautés", comment: "Panneau de la barre ; accordé au pluriel par le catalogue"))) }
        let arrivées = vigie.arrivéesÀTrancher
        if arrivées > 0 { l.append(.init(rubrique: .bases, compte: String(localized: "\(arrivées) à regarder", comment: "Panneau de la barre ; accordé au pluriel par le catalogue"))) }
        let identités = vigie.identitésÀTrancher
        if identités > 0 { l.append(.init(rubrique: .applications, compte: String(localized: "\(identités) identités partagées", comment: "Panneau de la barre ; accordé au pluriel par le catalogue"))) }
        return l
    }

    private var àTraiter: some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(spacing: 0) {
                ForEach(nouveautés) { n in
                    Button { ouvre(n.rubrique) } label: {
                        HStack(spacing: 10) {
                            Image(systemName: n.rubrique.symbole).font(.system(size: 13, weight: .medium)).foregroundStyle(Thème.orange).frame(width: 20)
                            Text(n.rubrique.titre).font(.system(size: 13.5, weight: .medium)).foregroundStyle(Thème.texte)
                            Spacer(minLength: 8)
                            Text(n.compte).font(.system(size: 12.5)).foregroundStyle(Thème.orange)
                            Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold)).foregroundStyle(Thème.texteTertiaire)
                        }
                        .padding(.vertical, 8).padding(.horizontal, 10)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.ligneDuPanneau)
                    if n.id != nouveautés.last?.id { Divider().padding(.leading, 40) }
                }
            }
            .clipShape(.rect(cornerRadius: 12, style: .continuous))
            .surfaceDePanneau(rayon: 12)
        }
    }

    // MARK: 4. Les pages

    /// Les pages de la barre de la fenêtre, dans son ordre et avec ses symboles, sur une ligne : 312 points pour 11 pages au plus.
    private var rubriques: some View {
        let l = Rubrique.barre
        return HStack(spacing: 0) {
            ForEach(Array(l.enumerated()), id: \.element) { n, r in
                pastille(r.rawValue, r.titre, place: n, sur: l.count, auDessus: true, largeur: 312 / CGFloat(max(l.count, 1)), hauteur: 30, {
                    if r == .ménage { fermeLePanneau(); NotificationCenter.default.post(name: .vigylOuvreLeNettoyage, object: nil) } else { ouvre(r) }
                }) { Image(systemName: r.symbole).font(.system(size: 14, weight: .medium)).foregroundStyle(survolé == r.rawValue ? Thème.texte : Thème.texteSecondaire) }
            }
        }
        .zIndex(3)
    }

    // MARK: 5. Les retours

    private var retours: [NouveauRetour] { NouveauRetour.tous }

    private var nouveauxRetours: some View {
        VStack(spacing: 2) {
            ForEach(retours.prefix(3)) { r in
                Button { CheminDesRetours.partagé.cible = r.cible; ouvre(.retours) } label: {
                    HStack(spacing: 10) {
                        PastilleDuNouveau(nombre: r.nombre)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(verbatim: r.titre).font(.system(size: 13, weight: .medium)).foregroundStyle(Thème.texte).lineLimit(1)
                            Text(verbatim: r.quoi + ", " + ilYA(r.date)).font(.system(size: 11.5)).foregroundStyle(Thème.texteSecondaire).lineLimit(1)
                        }
                        Spacer(minLength: 6)
                        Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold)).foregroundStyle(Thème.texteTertiaire)
                    }
                    .padding(.horizontal, 10).padding(.vertical, 7)
                    .background(survolé == r.id ? Thème.orange.opacity(0.24) : Thème.orange.opacity(0.13), in: .rect(cornerRadius: 9, style: .continuous)).contentShape(.rect)
                }
                .buttonStyle(.plain).onHover { oui in if oui { survolé = r.id } else if survolé == r.id { survolé = nil } }
            }
            if retours.count > 3 {
                Button { ouvre(.retours) } label: { Text("+ \(retours.count - 3) autres").font(.system(size: 12, weight: .medium)).foregroundStyle(Thème.orange).padding(.top, 5).padding(.horizontal, 10).frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect) }.buttonStyle(.plain)
            }
        }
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
        OuvreurDeFenêtres.partagé.ouvre(FenêtrePrincipale.identifiant)
    }

    /// Referme le panneau de la barre de menus. Sans ça, il restait ouvert par dessus la fenêtre
    /// qu'on vient de demander, ce qui obligeait à cliquer ailleurs pour s'en débarrasser.
    private func fermeLePanneau() {
        if let fermeLeGroupe { fermeLeGroupe(); return }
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

/// Ouvrir et Quitter, et le battement s'il s'arrête. SEUL à se redessiner chaque seconde : avant,
/// la `TimelineView` d'une seconde enveloppait tout le panneau, qui se recalculait en entier pour
/// faire avancer le compteur du battement.
private struct PiedDuPanneau: View {
    @Environment(Vigie.self) private var vigie
    let ouvre: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // UN SILENCE OU UNE CHAÎNE CASSÉE, ET RIEN SINON : le battement et le nombre de lignes, quand tout
            // marche, sont sur l'accueil.
            TimelineView(.periodic(from: .now, by: 1)) { _ in
                if vigie.dernierBattement != nil, !vigie.battementRécent {
                    PointDÉtat(texte: battementTexte(vigie.horloge.maintenant()), couleur: Thème.rouge).padding(.bottom, 12)
                }
            }
            if vigie.intégrité?.intacte == false { PointDÉtat(texte: String(localized: "Chaîne cassée", comment: "Texte de Vigyl"), couleur: Thème.rouge).padding(.bottom, 12) }
            // DEUX MOTS, À LA MÊME TAILLE. Deux gros boutons pleins jusqu'au 24 décembre 2026 : le rouge de Quitter, le
            // geste le plus rare, était ce qu'on voyait en premier. Il reste écrit en rouge : il arrête tous les capteurs.
            HStack(spacing: 4) {
                Button(action: ouvre) { Text("Ouvrir Vigyl").foregroundStyle(Thème.texte).modifier(MotDuPied()) }
                    .keyboardShortcut(.defaultAction)
                Spacer()
                Button { NSApplication.shared.terminate(nil) } label: { Text("Quitter").foregroundStyle(Thème.rouge).modifier(MotDuPied()) }
                    .keyboardShortcut("q")
            }
            .buttonStyle(.plain).padding(.horizontal, -8)
        }
    }

    private struct MotDuPied: ViewModifier {
        @State private var survol = false
        func body(content: Content) -> some View {
            content.font(.system(size: 13, weight: .medium)).padding(.horizontal, 10).frame(height: 30)
                .background(Color.primary.opacity(survol ? 0.10 : 0), in: .rect(cornerRadius: 8, style: .continuous)).contentShape(.rect).onHover { survol = $0 }
        }
    }

    private func battementTexte(_ maintenant: Date) -> String {
        guard let d = vigie.dernierBattement else { return String(localized: "Premier battement dans quelques secondes", comment: "Panneau de la barre, juste après le lancement") }
        let s = Int(maintenant.timeIntervalSince(d))
        return vigie.battementRécent ? String(localized: "Battement il y a \(s) s", comment: "Texte de Vigyl") : String(localized: "Silence depuis \(s) s", comment: "Texte de Vigyl")
    }
}
