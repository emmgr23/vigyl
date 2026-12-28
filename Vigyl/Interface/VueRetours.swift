//  VueRetours.swift
//  Vigyl
//
//  Ce qui part et qui le lit : voir Signalements.swift et Demandes.swift.

import QuickLookThumbnailing
import SwiftUI
import UniformTypeIdentifiers

struct VueRetours: View {
    enum Onglet: String { case signaler, idées }
    /// Gardé tant que l'app tourne : la page se redessine à chaque ouverture.
    @AppStorage("retoursOnglet", store: Nuage.garde) private var gardé = Onglet.signaler.rawValue
    /// Pour les captures : l'onglet et la fiche montrés.
    var essai: Onglet? = nil, ouvert: String? = nil
    private var onglet: Onglet { essai ?? Onglet(rawValue: gardé) ?? .signaler }
    @State private var renomme = false
    @State private var écrit = false
    private var compte: CompteDesRetours { .partagé }

    static let signaler = String(localized: "Signaler un problème", comment: "Retours, onglet et menu")

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(Rubrique.retours.titre).font(.system(size: 30, weight: .semibold))
                    Text("Un problème, une idée : tu écris directement à celui qui fait Vigyl.").font(.system(size: 15)).foregroundStyle(Thème.texteSecondaire)
                }
                Spacer()
                if Nuage.disponible {
                    if compte.verrouillé {
                        Label(compte.nom, systemImage: "checkmark.seal.fill").font(.system(size: 12.5, weight: .semibold)).foregroundStyle(Thème.bleu)
                            .padding(.horizontal, 11).padding(.vertical, 5).background(Thème.bleu.opacity(0.12), in: .rect(cornerRadius: 8, style: .continuous))
                            .help(Text("Ton nom pour tout le monde. Il ne se change pas."))
                    } else {
                        Button { renomme = true } label: { Label(compte.nom, systemImage: "person.crop.circle") }
                            .buttonStyle(.neutrePetit).help(Text("Le nom qui signe ce que tu écris. Ton compte iCloud n'est jamais montré."))
                            .popover(isPresented: $renomme, arrowEdge: .bottom) { ChoixDuNom() }
                    }
                }
            }
            .padding(.horizontal, 24).padding(.top, 24)
            if Nuage.disponible {
                let s = Signalements.partagé.nonLus, d = Demandes.partagé.nouvelles
                OngletsDePage(pages: [(Onglet.signaler, Self.signaler + (s > 0 ? "  (\(s))" : "")),
                                      (.idées, String(localized: "Idées", comment: "Demandes, onglet") + (d > 0 ? "  (\(d))" : ""))],
                              choix: Binding(get: { onglet }, set: { gardé = $0.rawValue }))
                    .overlay(alignment: .trailing) {
                        // LE SEUL BOUTON PLEIN DE LA PAGE : écrire.
                        Button { écrit = true } label: { Label(onglet == .idées ? "Proposer une idée" : "Nouveau signalement", systemImage: onglet == .idées ? "lightbulb" : "square.and.pencil") }
                            .buttonStyle(.plein).padding(.trailing, 24).padding(.top, 8)
                    }
                if onglet == .idées { PageDesDemandes(ouverte: ouvert, écrit: $écrit) } else { PageDesSignalements(vue: ouvert.map { $0.hasPrefix("k") ? .connu($0) : .fiche($0) }, écrit: $écrit) }
            } else { SansNuage() }
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .task { await Signalements.partagé.relis(); await Demandes.partagé.relis() }
        // « Signaler un problème… » du clic droit sur l'œil ouvre la fenêtre d'écriture, pas seulement la page.
        .onChange(of: Signalements.partagé.àÉcrire, initial: true) { _, oui in
            guard oui else { return }
            Signalements.partagé.àÉcrire = false
            gardé = Onglet.signaler.rawValue; écrit = Nuage.disponible
        }
        // Une notification ou le panneau de l'œil mène à SA ligne : le bon onglet ici, la ligne dans la page.
        .onChange(of: CheminDesRetours.partagé.cible, initial: true) { _, c in
            switch c { case .signalement?: gardé = Onglet.signaler.rawValue; case .idée?: gardé = Onglet.idées.rawValue; case nil: break }
        }
    }
}

/// Une copie compilée par quelqu'un d'autre : iCloud lui est fermé, GitHub reste ouvert.
private struct SansNuage: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Cette copie de Vigyl n'est pas celle du développeur : elle ne peut pas lui écrire par iCloud. Les problèmes et les idées passent par GitHub, en public.")
                .font(.system(size: 14)).foregroundStyle(Thème.texteSecondaire).fixedSize(horizontal: false, vertical: true)
            LienVersGitHub()
        }
        .padding(18).frame(maxWidth: 560, alignment: .leading).surfaceDeCarte().padding(24)
    }
}
private struct LienVersGitHub: View {
    var body: some View {
        Button("Écrire sur GitHub") { NSWorkspace.shared.open(URL(string: "https://github.com/\(ComptesGitHub.dépôt)/issues/new/choose")!) }.buttonStyle(.neutre)
    }
}

private struct ChoixDuNom: View {
    @Environment(\.dismiss) private var ferme
    @State private var nom = CompteDesRetours.partagé.nom
    @State private var refusé = false
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Ton nom ici").font(.system(size: 13, weight: .semibold))
            TextField("Un pseudonyme", text: $nom).textFieldStyle(.roundedBorder).onSubmit(garde)
            Text(refusé ? "Ce nom n'est pas possible. Choisis en un autre." : "Pris au hasard. Il est public dans les idées.")
                .font(.system(size: 12)).foregroundStyle(refusé ? Thème.rouge : Thème.texteSecondaire).fixedSize(horizontal: false, vertical: true)
            HStack { Spacer(); Button("Enregistrer", action: garde).buttonStyle(BoutonPlein(petit: true)) }
        }
        .padding(16).frame(width: 260)
    }
    private func garde() { if CompteDesRetours.partagé.renomme(nom) { ferme() } else { refusé = true } }
}

// MARK: - Pièces communes

struct PastilleDuNouveau: View {
    let nombre: Int
    var côté: CGFloat = 18
    var body: some View {
        Text(verbatim: nombre > 99 ? "99+" : "\(nombre)").font(.system(size: côté * 0.61, weight: .bold).monospacedDigit()).foregroundStyle(Color.black.opacity(0.85))
            .padding(.horizontal, côté * 0.27).frame(minWidth: côté).frame(height: côté).background(Thème.orange, in: .capsule).fixedSize()
            .accessibilityLabel(Text("\(nombre) nouveaux"))
    }
}

private struct Catégorie: View {
    let symbole: String, titre: String, compte: Int, choisie: Bool
    var neufs = 0
    let geste: () -> Void
    var body: some View {
        let forme = RoundedRectangle(cornerRadius: 12, style: .continuous)
        Button { withAnimation(.snappy(duration: 0.2)) { geste() } } label: {
            HStack(spacing: 8) {
                Image(systemName: symbole).font(.system(size: 13, weight: .medium))
                Text(titre).font(.system(size: 13.5, weight: choisie ? .semibold : .medium)).lineLimit(1).minimumScaleFactor(0.85)
                Text(verbatim: "\(compte)").font(.system(size: 13, weight: .semibold).monospacedDigit()).foregroundStyle(choisie ? Thème.bleu : Thème.texteTertiaire)
            }
            .foregroundStyle(choisie ? Thème.texte : Thème.texteSecondaire)
            .frame(maxWidth: .infinity).frame(height: 40)
            .background(choisie ? Thème.bleu.opacity(0.10) : Thème.carte, in: forme)
            .overlay(forme.strokeBorder(choisie ? Thème.bleu.opacity(0.55) : Thème.liseré, lineWidth: 1))
            // Ce qui n'est pas lu se cache peut être dans une autre catégorie.
            .overlay(alignment: .topTrailing) { if neufs > 0 { PastilleDuNouveau(nombre: neufs).offset(x: 5, y: -6) } }
            .contentShape(forme)
        }
        .buttonStyle(.plain).accessibilityAddTraits(choisie ? .isSelected : [])
    }
}

private struct Rangée<L: View, D: View>: View {
    let ouverte: Bool, première: Bool
    /// Pas encore ouverte : la ligne reste orange jusqu'au clic.
    var neuve = false
    /// Où commence le titre : le détail s'aligne dessous.
    let retrait: CGFloat
    let geste: () -> Void
    @ViewBuilder let ligne: L
    @ViewBuilder let détail: D
    @State private var survolée = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 14) {
                ligne
                Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).foregroundStyle(Thème.texteTertiaire).rotationEffect(.degrees(ouverte ? 90 : 0)).accessibilityHidden(true)
            }
            // 44 points : 200 lignes font une dizaine d'écrans, et chacune reste facile à viser.
            .padding(.horizontal, 14).padding(.vertical, 7).frame(minHeight: 44)
            .background(survolée && !ouverte ? Color.primary.opacity(0.05) : .clear)
            .contentShape(.rect).onTapGesture(perform: geste).onHover { survolée = $0 }
            // 760 points : au delà, une ligne de texte ne se relit plus d'un coup d'œil.
            if ouverte { détail.frame(maxWidth: 760, alignment: .leading).padding(.leading, retrait).padding(.trailing, 14).padding(.top, 2).padding(.bottom, 18) }
        }
        .background(ouverte ? Thème.bleu.opacity(0.06) : (neuve ? Thème.orange.opacity(0.16) : .clear))
        .overlay(alignment: .leading) { if neuve, !ouverte { Rectangle().fill(Thème.orange).frame(width: 3) } }
        .overlay(alignment: .top) { if !première { Rectangle().fill(Thème.liseré).frame(height: 1) } }
    }
}
/// Le cadre d'une liste. Les lignes ne se construisent qu'en arrivant à l'écran.
private struct Lignes<C: View>: View {
    @ViewBuilder let contenu: C
    var body: some View { LazyVStack(spacing: 0) { contenu }.background(Thème.carte).clipShape(.rect(cornerRadius: 14, style: .continuous)).overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Thème.liseré, lineWidth: 1)) }
}
/// Le titre d'une ligne : une ligne fermée, tout le titre une fois ouverte. Un vrai bouton, pour le clavier et VoiceOver.
private struct TitreDeRangée: View {
    let titre: String, ouverte: Bool
    var neufs = 0
    let geste: () -> Void
    var body: some View {
        Button(action: geste) {
            HStack(spacing: 8) {
                if neufs > 0 { PastilleDuNouveau(nombre: neufs) }
                Text(verbatim: titre).font(.system(size: 14, weight: ouverte || neufs > 0 ? .semibold : .medium)).foregroundStyle(Thème.texte).lineLimit(ouverte ? nil : 1).multilineTextAlignment(.leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect)
        }
        .buttonStyle(.plain).accessibilityHint(Text(ouverte ? "Replier" : "Déplier"))
    }
}
private struct ChampDeRecherche: View {
    @Binding var texte: String
    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: "magnifyingglass").font(.system(size: 12, weight: .medium)).foregroundStyle(Thème.texteTertiaire)
            TextField("Chercher", text: $texte, prompt: Text("Chercher").foregroundStyle(Thème.texteTertiaire)).textFieldStyle(.plain).font(.system(size: 13)).onExitCommand { texte = "" }
            if !texte.isEmpty { Button { texte = "" } label: { Image(systemName: "xmark.circle.fill").font(.system(size: 12)).foregroundStyle(Thème.texteTertiaire) }.buttonStyle(.plain).accessibilityLabel(Text("Effacer la recherche")) }
        }
        .padding(.horizontal, 10).frame(width: 220, height: 30).surfaceDeChamp(rayon: 9)
    }
}
/// Sans accents ni majuscules, tous les mots, dans n'importe quel ordre.
private func trouve(_ q: String, dans l: [String]) -> Bool {
    func plat(_ s: String) -> String { s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil) }
    let t = plat(l.joined(separator: " "))
    return plat(q).split(separator: " ").allSatisfy { t.contains($0) }
}
/// Les colonnes de droite, à largeur fixe pour s'aligner d'une ligne à l'autre. Sous 900 points l'auteur s'efface : le titre d'abord.
private extension Array {
    /// Ceux qui répondent d'abord, chacun gardant son ordre.
    func partagées(_ devant: (Element) -> Bool) -> [Element] { filter(devant) + filter { !devant($0) } }
}
private enum Colonnes { static let étroite: CGFloat = 900, auteur: CGFloat = 110, état: CGFloat = 120, date: CGFloat = 96 }
private struct ColonneDate: View {
    let date: Date
    var body: some View { Text(ilYA(date)).font(.system(size: 12)).foregroundStyle(Thème.texteTertiaire).lineLimit(1).frame(width: Colonnes.date, alignment: .trailing) }
}
/// La page qui défile, et qui amène en haut la ligne qu'on vient d'ouvrir.
private struct PageDeLignes<Id: Hashable, C: View>: View {
    let ouverte: Id?
    let ferme: () -> Void
    @ViewBuilder let contenu: (Bool) -> C
    @State private var largeur: CGFloat = 1_200
    var body: some View {
        ScrollViewReader { p in
            ScrollView { VStack(alignment: .leading, spacing: 14) { contenu(largeur >= Colonnes.étroite) }.padding(.horizontal, 24).padding(.top, 14).padding(.bottom, 24) }
                // La barre de défilement permanente de macOS prenait 17 points et décalait le bord droit de la liste.
                .scrollIndicators(.never)
                .onChange(of: ouverte) { _, id in if let id { withAnimation(.snappy(duration: 0.28)) { p.scrollTo(id) } } }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { largeur = $0 }
        .background { if ouverte != nil { Button("", action: ferme).keyboardShortcut(.cancelAction).opacity(0).accessibilityHidden(true) } }
    }
}
private struct Fermer: View {
    let geste: () -> Void
    var body: some View {
        Button(action: geste) { Image(systemName: "xmark").font(.system(size: 11, weight: .semibold)) }
            .buttonStyle(.neutrePetit).keyboardShortcut(.cancelAction).accessibilityLabel(Text("Fermer"))
    }
}

/// LA FENÊTRE OÙ L'ON ÉCRIT : 560 points, une ligne d'environ 75 signes, ce qui se relit bien. Fermée, le brouillon reste.
private struct FenêtreDÉcriture<C: View>: View {
    let titre: LocalizedStringKey
    @ViewBuilder let contenu: C
    @Environment(\.dismiss) private var ferme
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack { Text(titre).font(.system(size: 20, weight: .semibold)); Spacer(); Fermer { ferme() } }
            contenu
        }
        .padding(22).frame(width: 560).background(Thème.fenêtre)
    }
}

/// Un texte de plusieurs lignes, avec son exemple tant qu'il est vide.
private struct ChampLong: View {
    let exemple: String
    @Binding var texte: String
    var hauteur: CGFloat = 130
    var body: some View {
        TextEditor(text: $texte).font(.system(size: 14)).scrollContentBackground(.hidden)
            .padding(.horizontal, 6).padding(.vertical, 9).frame(minHeight: hauteur, maxHeight: hauteur)
            .overlay(alignment: .topLeading) {
                if texte.isEmpty { Text(exemple).font(.system(size: 14)).foregroundStyle(Thème.texteTertiaire).padding(.horizontal, 11).padding(.vertical, 9).allowsHitTesting(false) }
            }
            .surfaceDeChamp(rayon: 12)
    }
}

private struct Problème: View {
    let texte: String?
    var body: some View {
        if let texte {
            Label(texte, systemImage: "exclamationmark.circle").font(.system(size: 13)).foregroundStyle(Thème.orange).fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// « il y a 3 h », « hier », puis la date après 6 jours : « la semaine dernière » était coupé dans la colonne de 96 pt (vu en français le 27 décembre 2026).
func ilYA(_ d: Date) -> String {
    d.timeIntervalSinceNow < -6 * 86_400 ? d.formatted(.dateTime.day().month(.abbreviated).locale(Langue.locale)) : d.formatted(.relative(presentation: .named, unitsStyle: .abbreviated).locale(Langue.locale))
}

private extension ÉtatDeSignalement {
    var couleur: Color { switch self { case .ouvert: Thème.orange; case .enCours: Thème.bleu; case .corrigé: Thème.vert; case .fermé: Thème.texteSecondaire } }
}
private extension StatutDeDemande {
    var couleur: Color { switch self { case .idée: Thème.texteSecondaire; case .enCours: Thème.bleu; case .faite: Thème.vert; case .refusée: Thème.texteTertiaire } }
}

/// Les captures à joindre : choisies, ou déposées.
private struct PiècesÀJoindre: View {
    @Binding var pièces: [URL]
    @State private var choisit = false
    @State private var refus = false
    var body: some View {
        HStack(spacing: 8) {
            ForEach(pièces, id: \.self) { u in
                Aperçu(url: u).overlay(alignment: .topTrailing) {
                    Button { pièces.removeAll { $0 == u } } label: { Image(systemName: "xmark.circle.fill").font(.system(size: 14)).symbolRenderingMode(.palette).foregroundStyle(.white, .black.opacity(0.6)) }
                        .buttonStyle(.plain).offset(x: 5, y: -5).accessibilityLabel(Text("Retirer cette pièce"))
                }
            }
            if pièces.count < Signalements.piècesMaximum {
                Button { choisit = true } label: { Label("Ajouter une capture", systemImage: "photo.badge.plus") }.buttonStyle(.neutrePetit)
            }
            if refus { Text("25 Mo au plus par pièce, images et vidéos.").font(.system(size: 12)).foregroundStyle(Thème.orange) }
        }
        .fileImporter(isPresented: $choisit, allowedContentTypes: [.image, .movie], allowsMultipleSelection: true) { r in if case .success(let l) = r { ajoute(l) } }
    }
    private func ajoute(_ l: [URL]) { let n = Self.acceptées(l, déjà: pièces); refus = n.count < l.count; pièces += n }
    static func acceptées(_ l: [URL], déjà: [URL]) -> [URL] {
        Array(l.filter { u in
            guard !déjà.contains(u), let t = UTType(filenameExtension: u.pathExtension), t.conforms(to: .image) || t.conforms(to: .movie),
                  let o = try? u.resourceValues(forKeys: [.fileSizeKey]).fileSize else { return false }
            return o <= Signalements.octetsParPièce
        }.prefix(Signalements.piècesMaximum - déjà.count))
    }
}
private struct Aperçu: View {
    let url: URL
    @State private var image: NSImage?
    var body: some View {
        RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Thème.relief).frame(width: 62, height: 42)
            .overlay { if let image { Image(nsImage: image).resizable().scaledToFill() } }
            .clipShape(.rect(cornerRadius: 8, style: .continuous))
            .task {
                let r = QLThumbnailGenerator.Request(fileAt: url, size: CGSize(width: 124, height: 84), scale: 2, representationTypes: .thumbnail)
                image = (try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: r))?.nsImage
            }
    }
}

private struct LogJoint: View {
    @Binding var joint: Bool
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            CarréTeinté(symbole: "lock.doc", couleur: joint ? Thème.bleu : Thème.texteSecondaire, côté: 32)
            VStack(alignment: .leading, spacing: 3) {
                Text(joint ? "Le log technique de Vigyl est joint, sans ton nom ni tes fichiers." : "Le log technique de Vigyl n'est pas joint.").font(.system(size: 13.5, weight: .medium))
                Text(joint ? "Seul le développeur peut l'ouvrir." : "Sans lui, un problème est bien plus long à trouver.").font(.system(size: 12.5)).foregroundStyle(Thème.texteSecondaire)
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            Toggle("Joindre le log technique", isOn: $joint).toggleStyle(.switch).labelsHidden().controlSize(.small)
        }
        .padding(12).surfaceDeChamp(rayon: 12)
    }
}

// MARK: - Signaler

private struct PageDesSignalements: View {
    enum Vue: Hashable { case fiche(String), connu(String) }
    @State var vue: Vue?
    @Binding var écrit: Bool
    /// nil : tous les états.
    @State private var état: ÉtatDeSignalement?
    @State private var publie = false
    @State private var cherche = ""
    @State private var repliées: Set<String> = []
    @State private var brouillon = BrouillonDeSignalement()
    private var s: Signalements { .partagé }
    private var admin: Bool { CompteDesRetours.partagé.admin }
    private var fiches: [Signalement] { admin ? s.reçus : s.miens }

    private func ouvre(_ v: Vue?) { withAnimation(.snappy(duration: 0.28)) { vue = v == vue ? nil : v } }
    private func compte(_ é: ÉtatDeSignalement?) -> Int { fiches.count { é == nil || $0.état == é } + s.connus.count { é == nil || $0.état == é } }
    private func catégorie(_ é: ÉtatDeSignalement?, _ symbole: String, _ titre: String) -> some View {
        Catégorie(symbole: symbole, titre: titre, compte: compte(é), choisie: état == é, neufs: fiches.count { (é == nil || $0.état == é) && s.nonLu($0) }) { état = é }
    }

    var body: some View {
        HStack(spacing: 8) {
            catégorie(nil, "tray.full", String(localized: "Tous", comment: "Signalements, catégorie"))
            ForEach(ÉtatDeSignalement.allCases) { catégorie($0, $0.symbole, $0.titre) }
        }
        .padding(.horizontal, 24).padding(.top, 12)
        PageDeLignes(ouverte: vue, ferme: { ouvre(nil) }) { large in
            VStack(alignment: .leading, spacing: 14) { if admin { lesFiches(large); lesConnus(large) } else { lesConnus(large); lesFiches(large) } }
                // Sur la ligne du premier titre, à droite.
                .overlay(alignment: .topTrailing) { HStack(spacing: 10) { if s.lecture { ProgressView().controlSize(.small) }; ChampDeRecherche(texte: $cherche) } }
        }
        .onChange(of: CheminDesRetours.partagé.cible, initial: true) { _, c in
            guard case .signalement(let id)? = c else { return }
            CheminDesRetours.partagé.cible = nil
            état = nil; cherche = ""; vue = .fiche(id)
        }
        .sheet(isPresented: $écrit) {
            FenêtreDÉcriture(titre: "Que s'est-il passé ?") { FormulaireDeSignalement(b: $brouillon) { id in brouillon = .init(); écrit = false; vue = .fiche(id) } }
        }
    }

    /// Une section se replie d'un clic : 200 signalements ne cachent pas la suivante.
    private func titre(_ t: String, _ n: Int) -> some View {
        Button { withAnimation(.snappy(duration: 0.2)) { if repliées.remove(t) == nil { repliées.insert(t) } } } label: {
            HStack(spacing: 8) {
                Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold)).foregroundStyle(Thème.texteTertiaire).rotationEffect(.degrees(repliées.contains(t) ? 0 : 90))
                ÉtiquetteDeSection(titre: t, précision: n > 0 ? "\(n)" : nil)
            }
            .frame(height: 30).contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
    private func vide(_ t: LocalizedStringKey) -> some View { Text(t).font(.system(size: 13.5)).foregroundStyle(Thème.texteSecondaire).fixedSize(horizontal: false, vertical: true).padding(.vertical, 2) }

    @ViewBuilder private func lesFiches(_ large: Bool) -> some View {
        let l = fiches.filter { (état == nil || $0.état == état) && trouve(cherche, dans: [$0.titre, $0.auteur] + $0.fil.map(\.texte)) }
        let t = admin ? String(localized: "Reçus", comment: "Signalements, le côté du développeur") : String(localized: "Les tiens", comment: "Signalements")
        VStack(alignment: .leading, spacing: 10) {
            titre(t, l.count)
            if !repliées.contains(t) {
                if l.isEmpty { if fiches.isEmpty, !admin { vide("Tes signalements et leurs réponses seront ici. Toi seul et le développeur les lisez.") } else { vide("Rien ici pour l'instant.") } }
                else { Lignes { ForEach(l) { f in rangée(f, première: f.id == l.first?.id, large) } } }
            }
        }
    }
    @ViewBuilder private func lesConnus(_ large: Bool) -> some View {
        let l = s.connus.filter { (état == nil || $0.état == état) && trouve(cherche, dans: [$0.titre, $0.texte]) }
        let t = String(localized: "Problèmes connus", comment: "Signalements")
        if admin || !l.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    titre(t, l.count)
                    if admin {
                        Button { publie = true } label: { Image(systemName: "plus") }.buttonStyle(.neutrePetit).help(Text("Publier un problème connu"))
                            .popover(isPresented: $publie) { ÉditeurDeConnu(connu: nil) }
                    }
                }
                if !repliées.contains(t), !l.isEmpty { Lignes { ForEach(l) { c in rangée(c, première: c.id == l.first?.id) } } }
            }
        }
    }

    private func rangée(_ f: Signalement, première: Bool, _ large: Bool) -> some View {
        let v = Vue.fiche(f.id)
        return Rangée(ouverte: vue == v, première: première, neuve: s.nonLu(f), retrait: 14) { ouvre(v) } ligne: {
            TitreDeRangée(titre: f.titre, ouverte: vue == v, neufs: s.nouveaux(f)) { ouvre(v) }
            if admin, large { Text(verbatim: CompteDesRetours.àMontrer(f.auteur, officiel: f.deMoi)).font(.system(size: 12.5)).foregroundStyle(Thème.texteSecondaire).lineLimit(1).frame(width: Colonnes.auteur, alignment: .leading) }
            PointDÉtat(texte: f.état.titre(dans: f.version), couleur: f.état.couleur).frame(width: Colonnes.état, alignment: .leading)
            ColonneDate(date: f.dernier)
        } détail: { FilDeSignalement(s: f) { ouvre(nil) } }
        .id(v)
    }
    private func rangée(_ c: ProblèmeConnu, première: Bool) -> some View {
        let v = Vue.connu(c.id)
        return Rangée(ouverte: vue == v, première: première, retrait: 14) { ouvre(v) } ligne: {
            TitreDeRangée(titre: c.titre, ouverte: vue == v) { ouvre(v) }
            MoiAussi(c: c)
            PointDÉtat(texte: c.état.titre(dans: c.version), couleur: c.état.couleur).frame(width: Colonnes.état, alignment: .leading)
            ColonneDate(date: c.date)
        } détail: { DétailDeConnu(c: c) }
        .id(v)
    }
}

/// « Moi aussi » et son compte, d'un geste, sans ouvrir la fiche.
private struct MoiAussi: View {
    let c: ProblèmeConnu
    var body: some View {
        let oui = Signalements.partagé.mesMoiAussi.contains(c.id), n = Signalements.partagé.moiAussi[c.id] ?? 0
        Button { Task { await Signalements.partagé.bascule(moiAussi: c.id) } } label: {
            HStack(spacing: 5) {
                Image(systemName: oui ? "hand.raised.fill" : "hand.raised").font(.system(size: 11))
                Text("Moi aussi")
                if n > 0 { Text(verbatim: "\(n)").monospacedDigit() }
            }
            .font(.system(size: 12, weight: .medium)).foregroundStyle(oui ? Thème.bleu : Thème.texteSecondaire)
            .padding(.horizontal, 10).padding(.vertical, 4)
            .background(oui ? Thème.bleu.opacity(0.14) : Color.primary.opacity(0.05), in: .capsule)
            .contentShape(.capsule)
        }
        .buttonStyle(.plain).accessibilityAddTraits(oui ? .isSelected : [])
    }
}

private struct BrouillonDeSignalement { var texte = "", joint = true, pièces: [URL] = [] }

private struct FormulaireDeSignalement: View {
    @Environment(Vigie.self) private var vigie
    @Binding var b: BrouillonDeSignalement
    let envoyé: (String) -> Void
    @State private var prépare = false
    private var s: Signalements { .partagé }
    private var occupé: Bool { prépare || s.envoi }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ChampLong(exemple: String(localized: "Ce que tu faisais, ce que tu attendais, et ce qui est arrivé.", comment: "Exemple du champ d'un signalement"), texte: $b.texte, hauteur: 150)
            PiècesÀJoindre(pièces: $b.pièces)
            LogJoint(joint: $b.joint)
            Problème(texte: s.problème)
            HStack(spacing: 12) {
                Text("Privé : seul le développeur lit ce que tu envoies, et il te répond ici.").font(.system(size: 12.5)).foregroundStyle(Thème.texteSecondaire).fixedSize(horizontal: false, vertical: true)
                Spacer()
                if !CompteDesRetours.partagé.connecté, s.problème != nil { LienVersGitHub() }
                if occupé { ProgressView().controlSize(.small) }
                Button("Envoyer") { Task { await envoie() } }.buttonStyle(.plein).keyboardShortcut(.return, modifiers: .command)
                    .disabled(occupé || b.texte.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .dropDestination(for: URL.self) { l, _ in let n = PiècesÀJoindre.acceptées(l, déjà: b.pièces); b.pièces += n; return !n.isEmpty }
    }
    private func envoie() async {
        prépare = true
        let log = b.joint ? await LogDeSignalement.prépare(dossier: vigie.débogage.dossier) : nil
        prépare = false
        if let id = await s.envoie(b.texte, log: log, pièces: b.pièces) { envoyé(id) }
    }
}

private struct FilDeSignalement: View {
    @Environment(Vigie.self) private var vigie
    let s: Signalement
    let partie: () -> Void
    @State private var texte = ""
    @State private var pièces: [URL] = []
    @State private var joint = false
    @State private var supprime = false
    @State private var version = ""
    @State private var copié: Int?
    private var tous: Signalements { .partagé }
    private var dev: Bool { CompteDesRetours.partagé.admin }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Text(s.appareil).font(.system(size: 12)).foregroundStyle(Thème.texteTertiaire).textSelection(.enabled)
                Spacer(minLength: 0)
                Menu {
                    if dev {
                        ForEach(ÉtatDeSignalement.allCases) { é in Button(é.titre) { Task { await tous.passe(s.id, à: é, version: é == .corrigé ? version : "") } } }
                        if !tous.connus.isEmpty { Menu("Relier à un problème connu") { ForEach(tous.connus) { c in Button(c.titre) { Task { await tous.relie(s.id, à: c) } } } } }
                        Divider()
                    }
                    Button("Supprimer", role: .destructive) { supprime = true }
                } label: { Image(systemName: "ellipsis").frame(height: 14) }
                    .menuStyle(.button).buttonStyle(.neutrePetit).menuIndicator(.hidden).fixedSize().accessibilityLabel(Text("Autres actions"))
            }
            ForEach(s.fil) { message($0) }
            réponse
        }
        .onChange(of: s.dernier, initial: true) { tous.marqueLu(s) }
        .onAppear { version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "" }
        .confirmationDialog("Supprimer ce signalement ?", isPresented: $supprime) {
            Button("Supprimer", role: .destructive) { Task { await tous.supprime(s.id); partie() } }
        } message: { Text("La discussion, le log et les captures sont effacés d'iCloud pour tout le monde. C'est définitif.") }
    }

    private var réponse: some View {
        VStack(alignment: .leading, spacing: 10) {
            ChampLong(exemple: String(localized: "Ta réponse", comment: "Exemple du champ de réponse"), texte: $texte, hauteur: 62)
            Problème(texte: tous.problème)
            HStack(spacing: 10) {
                PiècesÀJoindre(pièces: $pièces)
                if s.deMoi { Toggle("Joindre le log du moment", isOn: $joint).toggleStyle(.checkbox).font(.system(size: 12.5)) }
                else if dev { TextField("Version du correctif", text: $version).textFieldStyle(.roundedBorder).frame(width: 90).help(Text("Le numéro écrit quand tu passes ce signalement à Corrigé")) }
                Spacer()
                if tous.envoi { ProgressView().controlSize(.small) }
                Button("Répondre") { Task { await envoie() } }.buttonStyle(BoutonPlein(petit: true)).keyboardShortcut(.return, modifiers: .command)
                    .disabled(tous.envoi || (texte.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && pièces.isEmpty && !joint))
            }
        }
    }
    private func envoie() async {
        let log = joint ? await LogDeSignalement.prépare(dossier: vigie.débogage.dossier) : nil
        if await tous.réponds(à: s.id, texte, log: log, pièces: pièces) { texte = ""; pièces = []; joint = false }
    }

    @ViewBuilder private func message(_ m: MessageDeSignalement) -> some View {
        if let é = m.état.flatMap(ÉtatDeSignalement.init(rawValue:)) {
            HStack(spacing: 8) { PointDÉtat(texte: é.titre(dans: m.version ?? ""), couleur: é.couleur); Text(ilYA(m.date)).font(.system(size: 12)).foregroundStyle(Thème.texteTertiaire) }.frame(maxWidth: .infinity)
        } else if m.connu != nil {
            Label("C'est un problème connu : \(m.texte)", systemImage: "link").font(.system(size: 13)).foregroundStyle(Thème.texteSecondaire).frame(maxWidth: .infinity)
        } else {
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 7) {
                    Text(m.dev ? CompteDesRetours.nomOfficiel : (s.deMoi ? String(localized: "Toi", comment: "Auteur d'un message") : CompteDesRetours.àMontrer(s.auteur, officiel: false))).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(m.dev ? Thème.bleu : Thème.texte)
                    Text(ilYA(m.date)).font(.system(size: 12)).foregroundStyle(Thème.texteTertiaire)
                }
                // Un premier message d'une seule phrase est déjà le titre de la ligne.
                if !m.texte.isEmpty, m.texte != s.titre || m.id != s.fil.first?.id { Text(verbatim: m.texte).font(.system(size: 14)).textSelection(.enabled).fixedSize(horizontal: false, vertical: true) }
                if let r = m.log { log(r) }
                if let p = m.pièces { HStack { ForEach(p, id: \.self) { pièce($0) } } }
            }
            .padding(12).frame(maxWidth: .infinity, alignment: .leading)
            .background(m.dev ? Thème.bleu.opacity(0.09) : Thème.champ, in: .rect(cornerRadius: 12, style: .continuous))
        }
    }

    /// Le développeur l'ouvre ; les autres lisent qu'il est là, et qu'il ne s'ouvre pas.
    @ViewBuilder private func log(_ r: Int) -> some View {
        if dev {
            HStack(spacing: 8) {
                Button { Task { if let u = await tous.log(s.id, r) { NSWorkspace.shared.open(u) } } } label: { Label("Ouvrir le log", systemImage: "doc.plaintext") }
                Button {
                    Task {
                        guard let u = await tous.log(s.id, r), let t = try? String(contentsOf: u, encoding: .utf8), PressePapiersDeVigyl.écris(t) else { return }
                        copié = r; try? await Task.sleep(for: .milliseconds(900)); copié = nil
                    }
                } label: { Label(copié == r ? "Copié" : "Copier le log", systemImage: copié == r ? "checkmark" : "doc.on.doc") }
                if r == 0 { Text("\(s.lignes) lignes, \(s.alertes) échecs").font(.system(size: 12)).foregroundStyle(Thème.texteSecondaire) }
            }
            .buttonStyle(.neutrePetit)
        } else {
            Label("Log joint. Seul le développeur peut l'ouvrir.", systemImage: "lock.doc").font(.system(size: 12.5)).foregroundStyle(Thème.texteSecondaire)
        }
    }
    @ViewBuilder private func pièce(_ r: Int) -> some View {
        let g = s.genres.indices.contains(r) ? s.genres[r] : "image"
        if g == "effacee" { Text("Vidéo effacée après lecture").font(.system(size: 12)).foregroundStyle(Thème.texteTertiaire) } else {
            Button { Task { if let u = await tous.pièce(s, r) { NSWorkspace.shared.open(u) } } } label: { Label(g == "video" ? "Voir la vidéo" : "Voir la capture", systemImage: g == "video" ? "play.rectangle" : "photo") }.buttonStyle(.neutrePetit)
        }
    }
}

private struct DétailDeConnu: View {
    let c: ProblèmeConnu
    @State private var modifie = false
    private var s: Signalements { .partagé }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !c.texte.isEmpty { Text(verbatim: c.texte).font(.system(size: 14)).foregroundStyle(Thème.texteSecondaire).textSelection(.enabled).fixedSize(horizontal: false, vertical: true) }
            Problème(texte: s.problème)
            if CompteDesRetours.partagé.admin { Button("Modifier") { modifie = true }.buttonStyle(.neutrePetit).popover(isPresented: $modifie) { ÉditeurDeConnu(connu: c) } }
        }
    }
}

/// Le développeur seul : CloudKit refuse l'écriture aux autres.
private struct ÉditeurDeConnu: View {
    @Environment(\.dismiss) private var ferme
    @State private var c: ProblèmeConnu
    private let existe: Bool
    init(connu: ProblèmeConnu?) {
        _c = State(initialValue: connu ?? ProblèmeConnu(id: "connu-" + UUID().uuidString, titre: "", texte: "", état: .ouvert, version: "", date: Date()))
        existe = connu != nil
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            TextField("Titre, en anglais", text: $c.titre).textFieldStyle(.roundedBorder)
            ChampLong(exemple: String(localized: "Ce qui se passe, et comment s'en passer en attendant.", comment: "Exemple du champ d'un problème connu"), texte: $c.texte, hauteur: 90)
            HStack {
                Picker("", selection: $c.état) { ForEach(ÉtatDeSignalement.allCases) { Text($0.titre).tag($0) } }.labelsHidden().fixedSize()
                TextField("Version", text: $c.version).textFieldStyle(.roundedBorder).frame(width: 80)
                Spacer()
                if existe { Button("Retirer") { Task { await Signalements.partagé.retire(c); ferme() } }.buttonStyle(.neutreRougePetit) }
                Button("Publier") { Task { await Signalements.partagé.publie(c); ferme() } }.buttonStyle(BoutonPlein(petit: true)).disabled(c.titre.isEmpty)
            }
        }
        .padding(16).frame(width: 400)
    }
}

// MARK: - Les idées

private struct PageDesDemandes: View {
    @State var ouverte: String?
    @Binding var écrit: Bool
    @State private var brouillon = BrouillonDIdée()
    @State private var cherche = ""
    /// LES NOUVELLES EN TÊTE, quel que soit l'ordre : une idée neuve a 0 voix et tomberait en bas de cent autres. Gardées à leur place
    /// après le clic, pour que la ligne ouverte ne saute pas ; oubliées en changeant de catégorie ou d'ordre.
    @State private var enTête: Set<String> = []
    @State private var statut = StatutDeDemande.idée
    @State private var récentes = false
    @State private var miennes = false
    private var d: Demandes { .partagé }

    private func ouvre(_ id: String?) { withAnimation(.snappy(duration: 0.28)) { ouverte = id == ouverte ? nil : id } }

    private func mot(_ t: String, _ oui: Bool, _ geste: @escaping () -> Void) -> some View {
        Button { withAnimation(.snappy(duration: 0.2)) { geste() } } label: {
            Text(t).font(.system(size: 13, weight: oui ? .semibold : .regular)).foregroundStyle(oui ? Thème.texte : Thème.texteTertiaire).contentShape(.rect)
        }
        .buttonStyle(.plain).accessibilityAddTraits(oui ? .isSelected : [])
    }

    var body: some View {
        HStack(spacing: 8) {
            ForEach(StatutDeDemande.allCases) { s in
                Catégorie(symbole: s.symbole, titre: s.titre, compte: d.nombre(s), choisie: statut == s, neufs: d.nouvelles(dans: s)) { statut = s }
            }
        }
        .padding(.horizontal, 24).padding(.top, 12)
        PageDeLignes(ouverte: ouverte, ferme: { ouvre(nil) }) { large in
            HStack(spacing: 16) {
                mot(String(localized: "Populaires", comment: "Demandes, ordre"), !récentes && !miennes) { récentes = false; miennes = false }
                mot(String(localized: "Récentes", comment: "Demandes, ordre"), récentes && !miennes) { récentes = true; miennes = false }
                mot(String(localized: "Les miennes", comment: "Demandes, filtre"), miennes) { miennes.toggle() }
                Spacer()
                if d.lecture { ProgressView().controlSize(.small) }
                ChampDeRecherche(texte: $cherche)
            }
            if !d.abus.isEmpty { abus }
            let l = d.liste(statut, récentes: récentes, miennes: miennes).filter { trouve(cherche, dans: [$0.titre, $0.détail, $0.réponse, $0.auteur]) }.partagées { enTête.contains($0.id) }
            if l.isEmpty {
                Text(d.lecture ? "Lecture…" : (statut == .idée && !miennes && cherche.isEmpty ? "Aucune idée pour l'instant. La première peut être la tienne." : "Rien ici pour l'instant."))
                    .font(.system(size: 13)).foregroundStyle(Thème.texteSecondaire).padding(.vertical, 6)
            } else { Lignes { ForEach(l) { x in rangée(x, première: x.id == l.first?.id, large) } } }
        }
        .onChange(of: CheminDesRetours.partagé.cible, initial: true) { _, c in
            guard case .idée(let id)? = c else { return }
            CheminDesRetours.partagé.cible = nil
            if let x = d.toutes.first(where: { $0.id == id }) { statut = x.statut }
            cherche = ""; miennes = false; ouverte = id
        }
        .onChange(of: Set(d.toutes.filter(d.nouvelle).map(\.id)), initial: true) { _, n in enTête.formUnion(n) }
        .onChange(of: "\(statut) \(récentes) \(miennes)") { enTête = Set(d.toutes.filter(d.nouvelle).map(\.id)) }
        .sheet(isPresented: $écrit) {
            FenêtreDÉcriture(titre: "Qu'est-ce que Vigyl devrait faire ?") {
                FormulaireDeDemande(b: $brouillon) { id, publiée in
                    if publiée { brouillon = .init() }
                    écrit = false; ouverte = id
                    if let x = d.toutes.first(where: { $0.id == id }) { statut = x.statut }
                }
            }
        }
    }

    private func rangée(_ x: Demande, première: Bool, _ large: Bool) -> some View {
        // 82 : la marge, le vote et son écart. Le détail tombe sous le titre.
        Rangée(ouverte: ouverte == x.id, première: première, neuve: d.nouvelle(x), retrait: 82) { ouvre(x.id) } ligne: {
            Vote(d: x)
            if x.épinglée > 0 { Image(systemName: "pin.fill").font(.system(size: 10)).foregroundStyle(Thème.orange) }
            TitreDeRangée(titre: x.titre, ouverte: ouverte == x.id, neufs: d.nouveaux(x)) { ouvre(x.id) }
            if !x.réponse.isEmpty { Image(systemName: "checkmark.seal.fill").font(.system(size: 12)).foregroundStyle(Thème.bleu).help(Text("Réponse de Vigyl")).accessibilityLabel(Text("Réponse de Vigyl")) }
            HStack(spacing: 4) { if x.commentaires > 0 { Image(systemName: "bubble.right").font(.system(size: 11)); Text(verbatim: "\(x.commentaires)").monospacedDigit() } }
                .font(.system(size: 12.5)).foregroundStyle(Thème.texteSecondaire).frame(width: 40, alignment: .leading).accessibilityLabel(Text("\(x.commentaires) commentaires"))
            if !x.version.isEmpty { Text(verbatim: x.version).font(.system(size: 12.5, weight: .medium)).foregroundStyle(Thème.vert) }
            if large { Text(verbatim: CompteDesRetours.àMontrer(x.auteur, officiel: x.officielle)).font(.system(size: 12.5)).foregroundStyle(x.officielle ? Thème.bleu : Thème.texteSecondaire).lineLimit(1).frame(width: Colonnes.auteur, alignment: .leading) }
            ColonneDate(date: x.date)
        } détail: { DétailDeDemande(d: x) { ouvre(nil) } }
        .id(x.id)
    }
    /// Pour le développeur : ce que des gens ont signalé.
    private var abus: some View {
        VStack(alignment: .leading, spacing: 8) {
            ÉtiquetteDeSection(titre: String(localized: "Abus signalés", comment: "Demandes, le côté du développeur"), précision: "\(d.abus.count)")
            ForEach(d.abus) { a in
                HStack {
                    Button { if let x = d.toutes.first(where: { $0.id == a.demande }) { statut = x.statut }; ouvre(a.demande) } label: { Text(d.toutes.first { $0.id == a.demande }?.titre ?? a.demande).font(.system(size: 13)).lineLimit(1) }.buttonStyle(.plain)
                    Text(verbatim: a.raison).font(.system(size: 12)).foregroundStyle(Thème.texteSecondaire).lineLimit(1)
                    Spacer()
                    Button("Écarter") { Task { await d.écarte(a) } }.buttonStyle(.neutrePetit)
                }
            }
        }
        .padding(12).surfaceDeCarte(rayon: 12)
    }
}

private struct Vote: View {
    let d: Demande
    var body: some View {
        Button { Task { await Demandes.partagé.vote(d) } } label: {
            HStack(spacing: 5) {
                Image(systemName: "arrowtriangle.up.fill").font(.system(size: 9))
                Text(verbatim: d.voix.formatted()).font(.system(size: 13, weight: .semibold).monospacedDigit()).contentTransition(.numericText())
            }
            .foregroundStyle(d.votée ? Thème.bleu : Thème.texteSecondaire)
            .frame(width: 54, height: 28)
            .background(d.votée ? Thème.bleu.opacity(0.12) : Color.primary.opacity(0.04), in: .rect(cornerRadius: 8, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(d.votée ? Thème.bleu.opacity(0.45) : Thème.liseré, lineWidth: 1))
            .contentShape(.rect)
        }
        .buttonStyle(.plain).animation(.snappy(duration: 0.2), value: d.votée)
        .accessibilityLabel(Text(d.votée ? "Retirer mon vote" : "Voter pour cette idée")).accessibilityValue(Text(verbatim: "\(d.voix)"))
    }
}

/// Les règles, une seule fois, avant la première publication.
private struct Règles: ViewModifier {
    @Binding var montrées: Bool
    let accepte: () -> Void
    func body(content: Content) -> some View {
        content.confirmationDialog("Avant de publier", isPresented: $montrées) {
            Button("D'accord") { Demandes.partagé.accepteLesRègles(); accepte() }
        } message: { Text("Ce que tu écris ici est public, sous le nom \(CompteDesRetours.partagé.nom). Reste courtois, une idée à la fois, sans lien ni donnée personnelle. Ce qui insulte est retiré.") }
    }
}

private struct BrouillonDIdée { var titre = "", détail = "" }

private struct FormulaireDeDemande: View {
    @Binding var b: BrouillonDIdée
    /// L'idée à montrer, et si elle vient d'être publiée.
    let ouvre: (String, Bool) -> Void
    @State private var refus: String?
    @State private var envoi = false
    @State private var règles = false
    private var d: Demandes { .partagé }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            TextField("Ton idée, en une phrase", text: $b.titre, prompt: Text("Ton idée, en une phrase").foregroundStyle(Thème.texteTertiaire)).textFieldStyle(.plain).font(.system(size: 14)).padding(11).surfaceDeChamp(rayon: 12)
                .onChange(of: b.titre) { if b.titre.count > Demandes.titreMaximum { b.titre = String(b.titre.prefix(Demandes.titreMaximum)) } }
            let proches = d.semblables(à: b.titre)
            if !proches.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Déjà proposé ? Un vote compte plus qu'un doublon.").font(.system(size: 12.5)).foregroundStyle(Thème.texteSecondaire)
                    ForEach(proches) { x in Button { ouvre(x.id, false) } label: { Label("\(x.titre) (\(x.voix))", systemImage: "arrow.turn.down.right").font(.system(size: 13)) }.buttonStyle(.plain).foregroundStyle(Thème.bleu) }
                }
            }
            ChampLong(exemple: String(localized: "À quoi ça te servirait ? (facultatif)", comment: "Exemple du champ d'une idée"), texte: $b.détail)
            Problème(texte: refus ?? d.problème)
            HStack {
                Text("Public : tout le monde peut la lire et voter.").font(.system(size: 12.5)).foregroundStyle(Thème.texteSecondaire)
                Spacer()
                if envoi { ProgressView().controlSize(.small) }
                Button("Publier") { if d.règlesAcceptées { publie() } else { règles = true } }.buttonStyle(.plein).disabled(envoi || b.titre.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .modifier(Règles(montrées: $règles, accepte: publie))
    }
    private func publie() {
        Task {
            envoi = true
            refus = await d.propose(b.titre, b.détail)
            envoi = false
            if refus == nil, let x = d.toutes.first(where: \.deMoi) { ouvre(x.id, true) }
        }
    }
}

private struct DétailDeDemande: View {
    let d: Demande
    let partie: () -> Void
    @State private var texte = ""
    @State private var refus: String?
    @State private var règles = false
    @State private var supprime = false
    @State private var réponse = ""
    @State private var version = ""
    @State private var édite: CommentaireDeDemande?
    private var tous: Demandes { .partagé }
    private var admin: Bool { CompteDesRetours.partagé.admin }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if !d.détail.isEmpty { Text(verbatim: d.détail).font(.system(size: 14)).foregroundStyle(Thème.texteSecondaire).textSelection(.enabled).fixedSize(horizontal: false, vertical: true) }
            if admin { décision } else if !d.réponse.isEmpty {
                VStack(alignment: .leading, spacing: 5) {
                    Text("Réponse de Vigyl").font(.system(size: 12.5, weight: .semibold)).foregroundStyle(Thème.bleu)
                    Text(verbatim: d.réponse).font(.system(size: 14)).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                }
                .padding(12).frame(maxWidth: .infinity, alignment: .leading).background(Thème.bleu.opacity(0.09), in: .rect(cornerRadius: 12, style: .continuous))
            }
            if d.commentaires > 0 { ÉtiquetteDeSection(titre: String(localized: "Commentaires", comment: "Demandes"), précision: "\(d.commentaires)") }
            ForEach(tous.commentaires[d.id] ?? []) { commentaire($0) }
            VStack(alignment: .leading, spacing: 10) {
                ChampLong(exemple: String(localized: "Ajouter un commentaire", comment: "Exemple du champ d'un commentaire"), texte: $texte, hauteur: 62)
                Problème(texte: refus ?? tous.problème)
                HStack {
                    actions
                    if édite != nil { Button("Annuler") { édite = nil; texte = "" }.buttonStyle(.neutrePetit) }
                    Spacer()
                    Button(édite == nil ? "Commenter" : "Enregistrer") { if tous.règlesAcceptées { envoie() } else { règles = true } }
                        .buttonStyle(BoutonPlein(petit: true)).keyboardShortcut(.return, modifiers: .command).disabled(texte.trimmingCharacters(in: .whitespacesAndNewlines).count < 2)
                }
            }
        }
        .onChange(of: d, initial: true) { tous.marqueVue(d) }
        .onAppear { réponse = d.réponse; version = d.version }
        .modifier(Règles(montrées: $règles, accepte: envoie))
        .confirmationDialog("Supprimer cette idée ?", isPresented: $supprime) { Button("Supprimer", role: .destructive) { Task { await tous.supprime(d); partie() } } }
            message: { Text("Elle disparaît pour tout le monde, avec ses votes et ses commentaires. C'est définitif.") }
    }

    private func envoie() {
        let t = texte
        Task {
            refus = if let é = édite { await tous.modifie(é, t) } else { await tous.commente(d, t) }
            if refus == nil { texte = ""; édite = nil }
        }
    }
    private func auteur(_ n: String, _ officiel: Bool, _ q: Date) -> some View {
        HStack(spacing: 5) {
            Text(verbatim: CompteDesRetours.àMontrer(n, officiel: officiel)).font(.system(size: 12.5, weight: .medium)).foregroundStyle(officiel ? Thème.bleu : Thème.texteSecondaire)
            Text(ilYA(q)).font(.system(size: 12)).foregroundStyle(Thème.texteTertiaire)
        }
    }
    @ViewBuilder private func signaler(_ créateur: String, commentaire: String? = nil) -> some View {
        Menu("Signaler un abus") {
            Button("Insulte ou haine") { Task { await tous.signale(demande: d.id, commentaire: commentaire, créateur: créateur, raison: "insulte") } }
            Button("Publicité") { Task { await tous.signale(demande: d.id, commentaire: commentaire, créateur: créateur, raison: "spam") } }
            Button("Autre chose") { Task { await tous.signale(demande: d.id, commentaire: commentaire, créateur: créateur, raison: "autre") } }
        }
        Button("Masquer pour moi") { tous.masque(commentaire ?? d.id) }
        Button("Masquer tout ce qu'écrit cette personne") { tous.masque(créateur) }
    }
    private var actions: some View {
        Menu {
            if admin {
                Button(d.épinglée > 0 ? "Ne plus épingler" : "Épingler") { Task { await tous.décide(d, épingle: d.épinglée == 0) } }
                Menu("Fusionner dans") { ForEach(tous.toutes.filter { $0.id != d.id }) { x in Button(x.titre) { Task { await tous.décide(d, fusion: x.id); partie() } } } }
            }
            if !d.deMoi { signaler(d.créateur) }
            if tous.peutSupprimer(d) { Divider(); Button("Supprimer", role: .destructive) { supprime = true } }
        } label: { Image(systemName: "ellipsis").frame(height: 14) }
            .menuStyle(.button).buttonStyle(.neutrePetit).menuIndicator(.hidden).fixedSize().accessibilityLabel(Text("Autres actions"))
            .opacity(d.deMoi && !tous.peutSupprimer(d) ? 0 : 1)
    }
    /// Le statut, la version et la réponse, écrits par le développeur. CloudKit refuse aux autres.
    private var décision: some View {
        VStack(alignment: .leading, spacing: 10) {
            ChampLong(exemple: String(localized: "Ta réponse publique", comment: "Exemple du champ de réponse"), texte: $réponse, hauteur: 62)
            HStack {
                Picker("", selection: Binding(get: { d.statut }, set: { s in Task { await tous.décide(d, statut: s, version: version) } })) { ForEach(StatutDeDemande.allCases) { Text($0.titre).tag($0) } }.labelsHidden().fixedSize()
                TextField("Version", text: $version).textFieldStyle(.roundedBorder).frame(width: 80)
                Spacer()
                Button("Enregistrer") { Task { await tous.décide(d, réponse: réponse, version: version) } }.buttonStyle(.neutrePetit).disabled(réponse == d.réponse && version == d.version)
            }
        }
        .padding(12).surfaceDeChamp(rayon: 12)
    }
    private func commentaire(_ c: CommentaireDeDemande) -> some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                auteur(c.auteur, c.officiel, c.date)
                Text(verbatim: c.texte).font(.system(size: 14)).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            Menu {
                if c.deMoi { Button("Modifier") { édite = c; texte = c.texte } } else { signaler(c.créateur, commentaire: c.id) }
                if c.deMoi || admin { Button("Supprimer", role: .destructive) { Task { await tous.supprime(c) } } }
            } label: { Image(systemName: "ellipsis").foregroundStyle(Thème.texteTertiaire) }
                .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize().accessibilityLabel(Text("Autres actions"))
        }
    }
}

#if DEBUG
/// Les deux fenêtres d'écriture, pour les captures : une feuille ne se dessine pas dans l'image de sa fenêtre.
struct ÉcritureDEssai: View {
    @State private var s = BrouillonDeSignalement()
    @State private var i = BrouillonDIdée(titre: "Battery widget for my mouse", détail: "")
    var body: some View {
        HStack(alignment: .top, spacing: 30) {
            FenêtreDÉcriture(titre: "Que s'est-il passé ?") { FormulaireDeSignalement(b: $s) { _ in } }
            FenêtreDÉcriture(titre: "Qu'est-ce que Vigyl devrait faire ?") { FormulaireDeDemande(b: $i) { _, _ in } }
        }
        .padding(30)
    }
}
#endif
