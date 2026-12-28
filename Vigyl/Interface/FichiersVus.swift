//  FichiersVus.swift
//  Vigyl
//
//  UN FICHIER, UNE LIGNE (23 décembre 2026). Une app téléchargée se lisait dans trois pages : Fichiers (les
//  antivirus en ligne), Fichiers entrés (d'où elle vient) et Règles d'Apple (ce qu'elles en disent). Ici les
//  trois mesures d'un même fichier se posent sur sa ligne. Rien n'est relu : on réunit ce que Vigie tient.

import AppKit
import SwiftUI

nonisolated struct FichierEntré: Identifiable, Sendable {
    let id: String
    let nom: String
    let chemin: String
    let date: Date
    var vérification: VérificationFaite?
    var arrivée: Arrivée?
    /// Les règles d'Apple qui ont réagi ; nil : le fichier n'est pas passé dessous.
    var règles: [String]?

    var dangereux: Bool { vérification?.reconnu == true || !(règles ?? []).isEmpty }
    /// Ce qui peut s'exécuter, et les archives qui peuvent en contenir : ce que Vigyl vérifie seul.
    var programmeOuArchive: Bool {
        vérification != nil || règles != nil || arrivée.map { $0.nature.exécutable || $0.nature == .archive } == true
    }

    enum Provenance: Hashable { case programmes, téléchargés, créésIci }
    func est(_ p: Provenance) -> Bool {
        let duRéseau = arrivée?.venuDuRéseau ?? true
        return switch p {
        case .programmes: dangereux || vérification != nil || (duRéseau && programmeOuArchive)
        case .téléchargés: vérification != nil || duRéseau
        case .créésIci: vérification == nil && !duRéseau
        }
    }

    /// Chaque vérification garde sa ligne : le même fichier revérifié plus tard est une autre réponse. La plus
    /// récente de chaque chemin porte l'arrivée et les règles d'Apple.
    static func réunis(vérifications: [VérificationFaite], arrivées: [Arrivée], analyses: [Analyse]) -> [FichierEntré] {
        let entrées = Dictionary(arrivées.map { ($0.chemin, $0) }, uniquingKeysWith: { a, _ in a })
        let lues = Dictionary(analyses.map { ($0.chemin, $0) }, uniquingKeysWith: { a, _ in a })
        var couverts = Set<String>(), l: [FichierEntré] = []
        for v in vérifications {
            let première = couverts.insert(v.chemin).inserted
            l.append(FichierEntré(id: v.id.uuidString, nom: v.nom, chemin: v.chemin, date: v.date, vérification: v,
                               arrivée: première ? entrées[v.chemin] : nil,
                               règles: v.règles ?? (première ? lues[v.chemin]?.règles : nil)))
        }
        for a in arrivées where !couverts.contains(a.chemin) {
            couverts.insert(a.chemin)
            l.append(FichierEntré(id: "arrivée|" + a.chemin, nom: a.nom, chemin: a.chemin, date: a.dateFichier, arrivée: a, règles: lues[a.chemin]?.règles))
        }
        // Un fichier choisi sans aucun service branché : seules les règles d'Apple l'ont lu.
        for x in analyses where !couverts.contains(x.chemin) && !vérifications.contains(where: { $0.nom == x.nom && $0.règles != nil }) {
            couverts.insert(x.chemin)
            l.append(FichierEntré(id: "analyse|" + x.chemin, nom: x.nom, chemin: x.chemin, date: x.date, règles: x.règles))
        }
        return l.sorted { $0.date > $1.date }
    }

    /// Le site que macOS a noté sur le fichier : son nom seul, jamais l'adresse entière, qui peut porter un jeton.
    nonisolated static func site(_ chemin: String) -> String? {
        let clé = "com.apple.metadata:kMDItemWhereFroms"
        let t = getxattr(chemin, clé, nil, 0, 0, 0)
        guard t > 0 else { return nil }
        var d = Data(count: t)
        guard d.withUnsafeMutableBytes({ getxattr(chemin, clé, $0.baseAddress, t, 0, 0) }) == t,
              let l = try? PropertyListSerialization.propertyList(from: d, format: nil) as? [String] else { return nil }
        // La page d'abord (le second lien), le serveur du fichier sinon.
        return l.reversed().lazy.compactMap { URL(string: $0)?.host() }.first.map { $0.hasPrefix("www.") ? String($0.dropFirst(4)) : $0 }
    }
}

/// Une ligne de la page Analyse virus, et son détail quand elle est ouverte.
struct LigneDeFichierEntré: View {
    @Environment(Vigie.self) private var vigie
    @Environment(Assistant.self) private var assistant
    let fichier: FichierEntré
    let ouverte: Bool
    /// Vrai quand ce programme téléchargé attend « C'était moi ».
    let enAttente: Bool
    /// Le chemin de l'alerte d'une règle d'Apple encore ouverte sur ce fichier.
    var signalé: String? = nil
    /// Vrai quand au moins un antivirus en ligne est branché.
    let branché: Bool
    let bascule: () -> Void
    let vérifie: () -> Void
    /// Le site d'où il vient et s'il est encore à sa place, lus hors de l'écran.
    @State private var lu: (site: String?, là: Bool)?

    private var parti: Bool { lu?.là == false }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Button(action: bascule) {
                    HStack(spacing: 10) {
                        Image(systemName: "chevron.right").font(.system(size: 10.5, weight: .bold)).foregroundStyle(Thème.texteTertiaire)
                            .rotationEffect(.degrees(ouverte ? 90 : 0))
                        CarréTeinté(symbole: symbole, couleur: fichier.dangereux ? Thème.rouge : (enAttente ? Thème.orange : Thème.texteSecondaire), côté: 30)
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 8) {
                                Text(fichier.nom).font(.system(size: 13.5, weight: .medium)).foregroundStyle(parti ? Thème.texteSecondaire : Thème.texte)
                                    .lineLimit(1).truncationMode(.middle)
                                if fichier.vérification?.àLaDemande == true {
                                    Text("déposé").font(.system(size: 11, weight: .semibold)).foregroundStyle(Thème.texteSecondaire)
                                        .padding(.horizontal, 7).padding(.vertical, 2).background(Color.secondary.opacity(0.12), in: .capsule).fixedSize()
                                }
                                if parti { PastilleDÉtat(état: .parti, déplacé: true) }
                            }
                            Text(provenance).font(.system(size: 12)).foregroundStyle(Thème.texteSecondaire).lineLimit(1).truncationMode(.middle)
                        }
                        Spacer(minLength: 8)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                if enAttente, let a = fichier.arrivée {
                    Button("C'était moi") { withAnimation(.snappy(duration: 0.2)) { vigie.reconnaîtArrivée(a) } }.buttonStyle(.neutrePetit)
                        .help("Tu as téléchargé ce fichier toi-même : il ne demande plus rien, et reste dans la liste.")
                }
                if let signalé {
                    Button("Vu") { withAnimation(.snappy(duration: 0.2)) { vigie.marqueVue("analyse." + signalé) } }.buttonStyle(.neutrePetit)
                        .help("L'alerte s'éteint. La ligne garde sa réponse en rouge.")
                }
                // Une image ou un document n'a pas besoin de ce bouton ; il reste là quand on ouvre la ligne.
                if fichier.vérification == nil, branché || fichier.règles == nil, !parti, fichier.programmeOuArchive || ouverte {
                    Button("Vérifier", action: vérifie).buttonStyle(.neutrePetit)
                }
                if !parti {
                    Button { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: fichier.chemin)]) } label: { Image(systemName: "magnifyingglass").frame(height: 16) }
                        .buttonStyle(.neutrePetit)
                        .help("Afficher dans le Finder").accessibilityLabel(Text("Afficher dans le Finder"))
                }
                if let sujet {
                    Button { assistant.explique(sujet, vigie: vigie) } label: { Label("Demander à l'IA", systemImage: "sparkles").frame(height: 16) }
                        .buttonStyle(.neutrePetit).fixedSize()
                }
            }
            if !(fichier.vérification == nil && fichier.règles == nil) {
                PucesÀLaLigne(espacement: 6) {
                    ForEach(fichier.vérification?.réponses ?? [], id: \.service) { r in PuceDeVerdict(r) }
                    if let règles = fichier.règles {
                        PuceDeVerdict(texte: règles.isEmpty ? String(localized: "Règles d'Apple : aucune ne réagit", comment: "Analyse virus, puce")
                                                           : String(localized: "Règles d'Apple : reconnu (\(règles.joined(separator: ", ")))", comment: "Analyse virus, puce ; le nom des règles"),
                                      couleur: règles.isEmpty ? .secondary : .red)
                    }
                    ForEach(fichier.vérification?.sautés ?? [], id: \.self) { PuceDeVerdict(texte: $0, couleur: .secondary) }
                }
                .padding(.leading, 60)
            }
            if ouverte { détail.padding(.leading, 60).padding(.top, 4).transition(.opacity) }
        }
        .padding(14)
        .task(id: fichier.chemin) {
            let c = fichier.chemin
            #if DEBUG
            if MacFictif.actif { lu = (nil, true); return }
            #endif
            lu = await Task.detached(priority: .utility) { (FichierEntré.site(c), FileManager.default.fileExists(atPath: c)) }.value
        }
    }

    private var sujet: SujetExplicable? {
        if let v = fichier.vérification { return .vérificationAntivirus(empreinte: v.empreinte) }
        return fichier.arrivée.map { .arrivée(chemin: $0.chemin) }
    }

    private var symbole: String {
        if fichier.dangereux { return "exclamationmark.octagon" }
        switch fichier.arrivée?.nature {
        case .application, .machO: return "app"
        case .image: return "opticaldiscdrive"
        case .paquet: return "shippingbox"
        case .archive: return "doc.zipper"
        case .script: return "terminal"
        default: return "doc"
        }
    }

    /// « il y a 2 h, 48 Mo, téléchargé par Brave depuis example.com ».
    private var provenance: String {
        var t = [fichier.date.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened, locale: Langue.locale))]
        if let o = fichier.arrivée?.taille ?? fichier.vérification?.taille { t.append(Octets.lisible(o)) }
        let par = fichier.arrivée?.téléchargéPar ?? fichier.vérification?.téléchargéPar
        switch (par, lu?.site) {
        // `sharingd` est le nom qu'AirDrop laisse sur ce qu'il apporte.
        case ("sharingd", _): t.append(String(localized: "reçu par AirDrop", comment: "Analyse virus, d'où vient un fichier"))
        case (let p?, let s?): t.append(String(localized: "téléchargé par \(p) depuis \(s)", comment: "Analyse virus, d'où vient un fichier ; une app et un site"))
        case (let p?, nil): t.append(String(localized: "téléchargé par \(p)", comment: "Texte de Vigyl"))
        case (nil, let s?): t.append(String(localized: "depuis \(s)", comment: "Analyse virus, le site d'où vient un fichier"))
        case (nil, nil): if fichier.arrivée?.venuDuRéseau == true { t.append(String(localized: "venu du réseau", comment: "Texte de Vigyl")) }
        }
        return t.joined(separator: " · ")
    }

    @ViewBuilder private var détail: some View {
        if let v = fichier.vérification {
            DétailDUneVérification(vérification: v)
        } else {
            VStack(alignment: .leading, spacing: 10) {
                if fichier.dangereux {
                    Text(TexteDAlerte.règleConseil).font(.callout).fixedSize(horizontal: false, vertical: true)
                } else if fichier.programmeOuArchive {
                    Text(fichier.règles == nil ? String(localized: "Ce fichier n'a été vérifié par personne. « Vérifier » le passe sous les règles d'Apple et envoie son empreinte, jamais le fichier, aux antivirus branchés.", comment: "Analyse virus, détail")
                                               : String(localized: "Aucune règle d'Apple n'a réagi. Ce n'est pas une preuve qu'il est sûr : elles reconnaissent ce qui est déjà connu.", comment: "Analyse virus, détail"))
                        .font(.callout).fixedSize(horizontal: false, vertical: true)
                }
                Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 14, verticalSpacing: 5) {
                    if let a = fichier.arrivée {
                        fait(String(localized: "Nature", comment: "Libelle d'un fait mesure"), a.nature.texte)
                        if let t = a.teamID, !t.isEmpty, t != "not set" { fait(String(localized: "Team ID", comment: "Libelle d'un fait mesure"), t) }
                        else if let s = a.signature { fait(String(localized: "Signature", comment: "Libelle d'un fait mesure"), CodeDonnée.affiché(s)) }
                    }
                    fait(String(localized: "Chemin", comment: "Libelle d'un fait mesure"), (fichier.chemin as NSString).abbreviatingWithTildeInPath)
                }
            }
        }
    }

    private func fait(_ clé: String, _ valeur: String) -> some View {
        GridRow {
            Text(verbatim: clé).font(.caption).foregroundStyle(.secondary)
            Text(verbatim: valeur).font(.caption).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// Le verdict d'un service ou des règles d'Apple, en une puce. Rouge : reconnu ; orange : pas de réponse.
struct PuceDeVerdict: View {
    let texte: String
    let couleur: Color

    init(texte: String, couleur: Color) { (self.texte, self.couleur) = (texte, couleur) }
    init(_ r: RéponseService) {
        texte = Vigie.bilan(r)
        couleur = switch r.verdict {
        case .reconnu, .suspect: .red
        case .rienTrouvé, .inconnu: .secondary
        case .cléRefusée, .quotaAtteint, .erreur: .orange
        }
    }

    var body: some View {
        Text(verbatim: texte)
            .font(.system(size: 11.5, weight: .medium)).lineLimit(1).truncationMode(.tail)
            .foregroundStyle(couleur == .secondary ? Thème.texteSecondaire : couleur)
            .padding(.horizontal, 8).padding(.vertical, 3)
            .background(couleur.opacity(0.12), in: .capsule)
    }
}
