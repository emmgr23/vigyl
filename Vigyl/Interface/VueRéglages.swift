//  VueRéglages.swift
//  Vigyl
//
//  Les réglages. Peu nombreux, expliqués en face, chacun avec ce qu'il coûte.

import AppKit
import SwiftUI

struct VueRéglages: View {
    @Environment(Vigie.self) private var vigie
    /// Le choix affiché. Il vit dans la vue et pas dans `Réglages` : ce n'est pas un réglage de
    /// Vigyl mais un réglage de macOS POUR Vigyl, écrit dans `AppleLanguages`. Le mettre dans le
    /// fichier des réglages en ferait deux sources pour une même valeur, et on sait ce que ça
    /// donne (règle R3, D94).
    @State private var langue = Langue.choisie
    @State private var relancementNécessaire = false
    @State private var licencesOuvertes = false

    var body: some View {
        Form {
            // LA LANGUE EN PREMIER. C'est le seul réglage qui change TOUT l'écran, donc c'est le
            // seul qu'on cherche sans savoir où il est.
            Section {
                Picker("Langue de Vigyl", selection: $langue) {
                    ForEach(Langue.allCases) { Text($0.nom).tag($0) }
                }
                .pickerStyle(.radioGroup)
                .onChange(of: langue) { _, nouvelle in
                    if Langue.choisis(nouvelle) { relancementNécessaire = true }
                }
                if relancementNécessaire {
                    Label("Quitte et rouvre Vigyl pour voir la nouvelle langue. Les paquets de textes sont ouverts au démarrage du processus, et les recharger à chaud laisserait la moitié de l'écran dans l'ancienne langue.",
                          systemImage: "arrow.clockwise.circle")
                        .font(.callout).foregroundStyle(Color.orange)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } header: {
                Text("Langue")
            } footer: {
                // CE QUI EST VRAIMENT SERVI, et pas seulement ce qui est demandé. Demander une
                // langue que le paquet ne contient pas ne la fait pas apparaître, et un réglage
                // qui n'a pas pris doit se voir plutôt que de se deviner.
                Text("La langue affichée en ce moment : \(Langue.serviePasLeBundle).")
                    .font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Section {
                Picker("Lecture détaillée des éléments d'ouverture", selection: Binding(
                    get: { vigie.réglages.lectureDétaillée },
                    set: { vigie.règle(lectureDétaillée: $0) }
                )) {
                    ForEach(ModeLectureDétaillée.allCases) { Text($0.titre).tag($0) }
                }
                .pickerStyle(.radioGroup)
                Text(vigie.réglages.lectureDétaillée.explication)
                    .font(.callout).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } header: {
                Text("Démarrage")
            } footer: {
                Text("Vigyl ne demande jamais de mot de passe. La boîte de cette lecture est celle de macOS, pour l'outil sfltool d'Apple, et elle n'a pas de « toujours autoriser ». C'est pourquoi la lecture n'est jamais périodique et désactivée par défaut.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section {
                ForEach(GenreNotification.allCases) { genre in
                    LigneNotification(
                        genre: genre,
                        niveau: vigie.réglages.niveau(de: genre),
                        tues: vigie.notificationsTues[genre.rawValue] ?? 0,
                        choisis: { vigie.règle(notification: genre, niveau: $0) })
                    // Le sous réglage tient sous SA ligne, en retrait, et pas dans une section à
                    // part : il ne concerne qu'elle. Affiché même quand la première parole est
                    // éteinte, parce qu'un réglage qui disparaît est un réglage qu'on cherche.
                    if genre == .premièreParole {
                        Toggle(isOn: Binding(
                            get: { vigie.réglages.premièreParoleInclutApple },
                            set: { vigie.règle(premièreParoleInclutApple: $0) }
                        )) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text("Inclure les binaires d'Apple")
                                Text("Les services de macOS parlent souvent pour la première fois après une mise à jour ou l'ouverture d'une app d'Apple. Éteint, ils restent au journal et gardent leur pastille, ils ne t'interrompent plus.")
                                    .font(.caption).foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .padding(.leading, 38)
                        .padding(.bottom, 4)
                        .explicable(.élémentInterface(clé: "réglage.paroleapple"))
                    }
                }
                // L'ESSAI : voir l'alerte telle qu'elle arrivera, sans attendre un vrai danger.
                HStack(alignment: .top, spacing: 16) {
                    Image(systemName: "eye.fill").foregroundStyle(.red).frame(width: 22)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Essayer l'alerte")
                        Text("L'œil de la barre de menus clignote en rouge jusqu'à ce que tu cliques « C'est OK » dans le panneau de la barre, la notification s'affiche et l'alarme sonne si le réglage Crypto est avec son. Rien ne s'ajoute à la page Alertes.")
                            .font(.caption).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 12)
                    if vigie.alerteDEssai {
                        Button("Arrêter l'essai") {
                            if let e = vigie.alertesGraves.first(where: { $0.id == "essai" }) { vigie.acquitte(e) }
                        }
                        .buttonStyle(.glass)
                    } else {
                        Button("Essayer") { vigie.essaieLAlerte() }
                            .buttonStyle(.glass)
                    }
                }
                .padding(.vertical, 4)
            } header: {
                Text("Notifications")
            } footer: {
                Text("Éteindre une notification ne fait perdre aucun fait. La ligne part au journal, la rubrique affiche l'élément, le compteur compte : c'est l'interruption à l'écran qui s'arrête, rien d'autre. Vigyl dit d'ailleurs dans son journal combien il en a fait taire.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            // LES LICENCES DES TIERS. Bilan de vente du 31 octobre 2026 : « aucun écran de licences
            // (YARA-X, BSD 3, attribution requise) ». Le fichier embarqué, Ressources/Licences-tierces.txt
            // (480 Ko, produit le 28 novembre 2026 par Outils/licences-tierces.py), donne le texte de
            // YARA-X et des 259 crates Rust compilées avec lui.
            Section {
                FicheDeVigyl()
                RéglageDesMisesÀJour()
                HStack(alignment: .top, spacing: 16) {
                    Image(systemName: "doc.text").foregroundStyle(.secondary).frame(width: 22)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Licences des logiciels tiers")
                        Text("Vigyl embarque YARA-X, le moteur de règles de VirusTotal (licence BSD 3 clauses), et les bibliothèques Rust avec lesquelles il est construit. Leurs textes de licence sont ici.")
                            .font(.caption).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 12)
                    Button("Afficher") { licencesOuvertes = true }
                        .buttonStyle(.glass)
                }
                .padding(.vertical, 4)
            } header: {
                Text("À propos")
            }
            Section {
                GrilleDesApps()
            } header: {
                Text("Du même développeur")
            }
            if let e = vigie.réglagesIllisibles {
                Section {
                    Label("Le fichier de réglages est illisible. Les défauts sont en mémoire et le fichier n'a pas été touché : \(e)", systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red).font(.callout)
                }
            }
        }
        .formStyle(.grouped)
        .sheet(isPresented: $licencesOuvertes) { FeuilleLicences() }
    }
}

/// LA FEUILLE DES LICENCES. Un NSTextView et pas un `Text` : 480 Ko et 8 721 lignes. NSTextView
/// met en page à la demande (mise en page non contiguë), là où un `Text` mesurerait tout le
/// fichier sur l'acteur principal à l'ouverture.
private struct FeuilleLicences: View {
    @Environment(\.dismiss) private var ferme
    private static let fichier = Bundle.main.url(forResource: "Licences-tierces", withExtension: "txt")

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Licences des logiciels tiers").font(.headline)
                Spacer()
                if let f = Self.fichier {
                    Button("Ouvrir dans TextEdit") { NSWorkspace.shared.open(f) }
                }
                Button("Fermer") { ferme() }.keyboardShortcut(.cancelAction)
            }
            .padding(14)
            Divider()
            if let f = Self.fichier, let texte = try? String(contentsOf: f, encoding: .utf8) {
                TexteLong(texte: texte)
            } else {
                Text("Le fichier des licences manque dans cette copie de Vigyl.")
                    .foregroundStyle(.secondary).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(minWidth: 720, idealWidth: 820, minHeight: 520, idealHeight: 640)
    }
}

/// Un texte long, en lecture seule, sélectionnable, à chasse fixe.
private struct TexteLong: NSViewRepresentable {
    let texte: String

    func makeNSView(context: Context) -> NSScrollView {
        let défilement = NSTextView.scrollableTextView()
        guard let vue = défilement.documentView as? NSTextView else { return défilement }
        vue.isEditable = false
        vue.isSelectable = true
        vue.layoutManager?.allowsNonContiguousLayout = true
        vue.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
        vue.textContainerInset = NSSize(width: 12, height: 12)
        vue.string = texte
        return défilement
    }

    func updateNSView(_ nsView: NSScrollView, context: Context) {}
}

/// UNE LIGNE, UN GENRE, TROIS ÉTATS. Un segmenté et pas deux interrupteurs : « afficher » et
/// « sonner » ne sont pas deux questions indépendantes, une notification qui sonne sans
/// s'afficher n'existe pas. Trois états dans un seul contrôle disent la même chose sans laisser
/// écrire l'état impossible.
private struct LigneNotification: View {
    let genre: GenreNotification
    let niveau: NiveauNotification
    /// Combien celle ci a été tue depuis le lancement. Affiché seulement au dessus de zéro : un
    /// « 0 tue » sur sept lignes serait du bruit, et D60 l'interdit.
    let tues: Int
    let choisis: (NiveauNotification) -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            Image(systemName: genre.capteur.symbole)
                .font(.body)
                .foregroundStyle(.secondary)
                .frame(width: 22)
            VStack(alignment: .leading, spacing: 3) {
                Text(genre.titre).font(.body)
                Text(genre.explication)
                    .font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if tues > 0 {
                    Text("\(tues) tues depuis le lancement, toutes au journal")
                        .font(.caption).foregroundStyle(.tertiary)
                }
            }
            Spacer(minLength: 12)
            Picker("", selection: Binding(get: { niveau }, set: choisis)) {
                ForEach(NiveauNotification.allCases) { n in
                    Image(systemName: n.symbole).help(n.titre).tag(n)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 130)
        }
        .padding(.vertical, 4)
        .explicable(.élémentInterface(clé: "réglage.notifications"))
    }
}
