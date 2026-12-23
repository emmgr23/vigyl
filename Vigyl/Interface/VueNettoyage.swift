//  VueNettoyage.swift
//  Vigyl
//
//  Trois temps, comme la désinstallation : analyser (rien n'est touché), montrer tout avec une case
//  par ligne et la raison de chaque case, puis, au bouton rouge seulement, la corbeille (D107).

import AppKit
import SwiftUI

nonisolated extension Notification.Name {
    /// Le menu du clic droit demande la fenêtre de nettoyage (reçu par `IcôneDeLaBarre`, qui vit
    /// tant que Vigyl vit et sait ouvrir une fenêtre).
    static let vigylOuvreLeNettoyage = Notification.Name("com.emm.Vigyl.ouvreLeNettoyage")
}

struct VueNettoyage: View {
    static let identifiant = "nettoyage"

    @Environment(Vigie.self) private var vigie
    private var n: Nettoyage { .partagé }
    @State private var repliées: Set<ÉlémentANettoyer.Catégorie> = []

    var body: some View {
        VStack(spacing: 0) {
            Group {
                switch n.phase {
                case .accueil: accueil
                case .analyse, .jet: attente
                case .revue: revue
                case .fin: fin
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            if n.phase == .revue || n.phase == .fin {
                Rectangle().fill(Thème.liseré).frame(height: 1)
                pied.padding(.horizontal, 20).padding(.vertical, 14)
            }
        }
        .frame(minWidth: 480, idealWidth: 540, minHeight: 520, idealHeight: 680)
        .background(Thème.fenêtre.ignoresSafeArea())
        .animation(.snappy(duration: 0.25), value: n.phase)
    }

    // MARK: Accueil

    private var accueil: some View {
        VStack(spacing: 22) {
            Spacer(minLength: 0)
            Image(systemName: "bubbles.and.sparkles")
                .font(.system(size: 42, weight: .light))
                .foregroundStyle(Thème.bleu)
            VStack(spacing: 8) {
                Text("Nettoyer ton Mac").font(.system(size: 22, weight: .semibold)).foregroundStyle(Thème.texte)
                Text("Vigyl cherche les restes des apps parties, les caches, les vieux journaux et les fichiers de développement. Tu vois tout avant, et tout part à la corbeille.")
                    .font(.system(size: 13.5)).foregroundStyle(Thème.texteSecondaire)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: 380)
            }
            Button("Analyser") { n.analyse { vigie.trace("ménage", $0) } }
                .buttonStyle(.plein)
                .keyboardShortcut(.defaultAction)
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Fichiers oubliés").font(.system(size: 13.5, weight: .medium)).foregroundStyle(Thème.texte)
                    Spacer()
                    Picker("", selection: Bindable(n).délai) {
                        ForEach(Nettoyage.délais, id: \.self) { d in
                            Text(String(localized: "après \(d) jours", comment: "Nettoyage, délai des fichiers oubliés ; accordé au pluriel par le catalogue")).tag(d)
                        }
                    }
                    .labelsHidden().fixedSize()
                }
                Text("Les captures d'écran, les installateurs et les fichiers WhatsApp que tu n'as pas ouverts depuis ce temps. Montrés, jamais cochés d'avance.")
                    .font(.system(size: 12)).foregroundStyle(Thème.texteTertiaire)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(14)
            .surfaceDeCarte()
            Label("Les dossiers de portefeuilles, de clés et de mots de passe ne sont jamais proposés.", systemImage: "key.slash")
                .font(.system(size: 12)).foregroundStyle(Thème.texteTertiaire)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(28)
    }

    // MARK: Attente

    private var attente: some View {
        VStack(spacing: 14) {
            ProgressView().controlSize(.large)
            Text(n.phase == .jet ? String(localized: "Mise à la corbeille…", comment: "Fenêtre de nettoyage") : String(localized: "Analyse. Rien n'est touché.", comment: "Fenêtre de nettoyage"))
                .font(.system(size: 14, weight: .medium)).foregroundStyle(Thème.texte)
            if n.phase == .analyse {
                // Une ligne réservée : le chemin en cours change sans faire bouger la fenêtre.
                Text(verbatim: n.étape.isEmpty ? " " : n.étape)
                    .font(.system(size: 12, design: .monospaced)).foregroundStyle(Thème.texteTertiaire)
                    .lineLimit(1).truncationMode(.middle)
                    .frame(maxWidth: 400)
                Button("Arrêter") { n.arrête() }.buttonStyle(.neutre).keyboardShortcut(.cancelAction)
            }
        }
        .padding(40)
    }

    // MARK: Revue

    private var revue: some View {
        let parCatégorie = Dictionary(grouping: n.rapport.éléments, by: \.catégorie)
        return ScrollView {
            LazyVStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(n.rapport.éléments.isEmpty
                         ? String(localized: "Rien à nettoyer dans ce que Vigyl a regardé.", comment: "Fenêtre de nettoyage")
                         : String(localized: "\(Octets.lisible(Int(clamping: n.rapport.éléments.reduce(0) { $0 + $1.octets }))) trouvés", comment: "Fenêtre de nettoyage, titre de la revue"))
                        .font(.system(size: 22, weight: .semibold)).foregroundStyle(Thème.texte)
                    Text(sousTitre).font(.system(size: 12.5)).foregroundStyle(Thème.texteSecondaire)
                        .fixedSize(horizontal: false, vertical: true)
                }
                ForEach(ÉlémentANettoyer.Catégorie.allCases) { c in
                    if let éléments = parCatégorie[c] { section(c, éléments) }
                }
                if !n.rapport.refusés.isEmpty {
                    Label(String(localized: "macOS a refusé à Vigyl la lecture de \(n.rapport.refusés.joined(separator: ", ")). Ce qui s'y trouve n'est pas listé.", comment: "Note de la feuille de désinstallation"), systemImage: "lock")
                        .font(.system(size: 12)).foregroundStyle(Thème.texteTertiaire)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Text("Pas regardé : les conteneurs des apps, que macOS réserve à chacune, et /Library, qui demanderait ton mot de passe.")
                    .font(.system(size: 12)).foregroundStyle(Thème.texteTertiaire)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(20)
        }
    }

    private var sousTitre: String {
        var t = String(localized: "Comparé à \(n.rapport.programmes) programmes présents sur ce Mac, en \(VueMénage.secondes(n.rapport.durée)).", comment: "Fenêtre de nettoyage")
        if n.rapport.sensibles > 0 {
            t += " " + String(localized: "\(n.rapport.sensibles) dossiers de portefeuilles, de clés ou de mots de passe laissés de côté.", comment: "Fenêtre de nettoyage ; accordé au pluriel par le catalogue")
        }
        return t
    }

    private func section(_ c: ÉlémentANettoyer.Catégorie, _ éléments: [ÉlémentANettoyer]) -> some View {
        let repliée = repliées.contains(c)
        let cochables = éléments.filter { $0.bloqué == nil }
        let nombre = cochables.filter { n.cochés.contains($0.id) }.count
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                CarréTeinté(symbole: symbole(c), couleur: teinte(c), côté: 28)
                VStack(alignment: .leading, spacing: 1) {
                    Text(titre(c)).font(.system(size: 14, weight: .semibold)).foregroundStyle(Thème.texte)
                    Text(String(localized: "\(nombre) cochés sur \(éléments.count)", comment: "Fenêtre de nettoyage, compte d'une catégorie"))
                        .font(.system(size: 12)).foregroundStyle(Thème.texteTertiaire)
                }
                Spacer(minLength: 8)
                Text(Octets.lisible(Int(clamping: éléments.reduce(0) { $0 + $1.octets })))
                    .font(.system(size: 13, weight: .medium).monospacedDigit()).foregroundStyle(Thème.texteSecondaire)
                if !cochables.isEmpty {
                    Button(nombre == cochables.count ? String(localized: "Tout décocher", comment: "Fenêtre de nettoyage") : String(localized: "Tout cocher", comment: "Fenêtre de nettoyage")) {
                        n.coche(cochables, nombre != cochables.count)
                    }
                    .buttonStyle(.neutrePetit).fixedSize()
                }
                Button { withAnimation(.snappy) { if repliée { repliées.remove(c) } else { repliées.insert(c) } } } label: {
                    Image(systemName: "chevron.down").font(.system(size: 11, weight: .semibold))
                        .rotationEffect(.degrees(repliée ? -90 : 0))
                        .foregroundStyle(Thème.texteTertiaire).frame(width: 22, height: 22).contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(repliée ? Text("Déplier") : Text("Replier"))
            }
            if !repliée {
                LazyVStack(spacing: 0) {
                    ForEach(Array(éléments.enumerated()), id: \.element.id) { i, e in
                        if i > 0 { Rectangle().fill(Thème.liseré).frame(height: 1).padding(.leading, 40) }
                        ligne(e)
                    }
                }
                .surfaceDeCarte(rayon: 12)
            }
        }
    }

    private func ligne(_ e: ÉlémentANettoyer) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Toggle(isOn: Binding(get: { n.cochés.contains(e.id) && e.bloqué == nil }, set: { n.coche(e, $0) })) { Text(e.titre) }
                .toggleStyle(.checkbox).labelsHidden()
                .disabled(e.bloqué != nil)
                .help(e.bloqué ?? "")
                .padding(.top, 1)
            VStack(alignment: .leading, spacing: 3) {
                Text(e.titre).font(.system(size: 13, weight: .medium)).foregroundStyle(Thème.texte)
                    .lineLimit(1).truncationMode(.middle)
                Text(e.raison).font(.system(size: 12)).foregroundStyle(Thème.texteSecondaire)
                    .fixedSize(horizontal: false, vertical: true)
                // Les chemins, tous : c'est eux qui partent. 6 au plus à l'écran, le reste compté.
                ForEach(e.chemins.prefix(6)) { c in
                    Text(verbatim: c.court).font(.system(size: 11, design: .monospaced)).foregroundStyle(Thème.texteTertiaire)
                        .lineLimit(1).truncationMode(.middle).textSelection(.enabled)
                }
                if e.chemins.count > 6 {
                    Text(String(localized: "et \(e.chemins.count - 6) autres", comment: "Fenêtre de nettoyage, chemins non affichés"))
                        .font(.system(size: 11)).foregroundStyle(Thème.texteTertiaire)
                        .help(e.chemins.dropFirst(6).prefix(40).map(\.court).joined(separator: "\n"))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(Octets.lisible(Int(clamping: e.octets)))
                .font(.system(size: 12.5).monospacedDigit()).foregroundStyle(Thème.texteSecondaire)
            Button { RévèleDansFinder.révèle(e.id) } label: { Image(systemName: "magnifyingglass").font(.system(size: 12)) }
                .buttonStyle(.plain).foregroundStyle(Thème.texteTertiaire)
                .help("Afficher dans le Finder").accessibilityLabel(Text("Afficher dans le Finder"))
        }
        .padding(.horizontal, 12).padding(.vertical, 9)
        .contentShape(.rect)
    }

    private func titre(_ c: ÉlémentANettoyer.Catégorie) -> String {
        switch c {
        case .restes: String(localized: "Restes d'apps parties", comment: "Nettoyage, catégorie")
        case .caches: String(localized: "Caches des apps", comment: "Nettoyage, catégorie")
        case .journaux: String(localized: "Journaux", comment: "Genre d'une trace d'app")
        case .développeur: String(localized: "Fichiers de développement", comment: "Nettoyage, catégorie")
        case .captures: String(localized: "Captures oubliées", comment: "Nettoyage, catégorie")
        case .installateurs: String(localized: "Installateurs oubliés", comment: "Nettoyage, catégorie")
        case .whatsapp: String(localized: "Fichiers WhatsApp oubliés", comment: "Nettoyage, catégorie")
        }
    }
    private func symbole(_ c: ÉlémentANettoyer.Catégorie) -> String {
        switch c {
        case .restes: "app.dashed"
        case .caches: "archivebox"
        case .journaux: "doc.text"
        case .développeur: "hammer"
        case .captures: "camera.viewfinder"
        case .installateurs: "shippingbox"
        case .whatsapp: "bubble.left"
        }
    }
    private func teinte(_ c: ÉlémentANettoyer.Catégorie) -> Color {
        switch c {
        case .restes: Thème.orange
        case .caches: Thème.bleu
        case .journaux: Thème.sarcelle
        case .développeur: Thème.violet
        case .captures, .installateurs: Thème.ambre
        case .whatsapp: Thème.vert
        }
    }

    // MARK: Fin

    private var fin: some View {
        let refusés = n.refusés
        return ScrollView {
            VStack(spacing: 16) {
                Image(systemName: refusés.isEmpty ? "checkmark.circle" : "exclamationmark.circle")
                    .font(.system(size: 42, weight: .light)).foregroundStyle(refusés.isEmpty ? Thème.vert : Thème.orange)
                    .padding(.top, 40)
                Text(String(localized: "\(Octets.lisible(Int(clamping: n.octetsJetés))) à la corbeille", comment: "Fenêtre de nettoyage, résultat"))
                    .font(.system(size: 22, weight: .semibold)).foregroundStyle(Thème.texte)
                Text("La place revient quand tu vides la corbeille. D'ici là, « Remettre » dans le Finder remet chaque élément à sa place.")
                    .font(.system(size: 13)).foregroundStyle(Thème.texteSecondaire).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true).frame(maxWidth: 380)
                if !refusés.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        ÉtiquetteDeSection(titre: String(localized: "Laissés en place", comment: "Fenêtre de nettoyage"))
                        ForEach(refusés) { c in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(verbatim: c.court).font(.system(size: 11.5, design: .monospaced)).foregroundStyle(Thème.texte).lineLimit(1).truncationMode(.middle)
                                if case .refusé(let pourquoi) = n.résultats[c.chemin] {
                                    Text(pourquoi).font(.system(size: 12)).foregroundStyle(Thème.texteSecondaire).fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }
                    }
                    .padding(14).frame(maxWidth: .infinity, alignment: .leading).surfaceDeCarte()
                }
            }
            .padding(24).frame(maxWidth: .infinity)
        }
    }

    // MARK: Pied

    @ViewBuilder private var pied: some View {
        HStack(spacing: 10) {
            if n.phase == .revue {
                let choisis = n.sélection
                Button("Retour") { n.recommence() }.buttonStyle(.neutre).keyboardShortcut(.cancelAction)
                Spacer()
                Text(String(localized: "\(choisis.count) cochés, \(Octets.lisible(Int(clamping: choisis.reduce(0) { $0 + $1.octets })))", comment: "Pied de la feuille de désinstallation"))
                    .font(.system(size: 13).monospacedDigit()).foregroundStyle(Thème.texteSecondaire)
                Button("Mettre à la corbeille") { n.jette { vigie.trace("ménage", $0) } }
                    .buttonStyle(BoutonPlein(couleur: Thème.rouge, texte: .white))
                    .disabled(choisis.isEmpty)
            } else {
                Button("Ouvrir la corbeille") { NSWorkspace.shared.open(URL(fileURLWithPath: NSHomeDirectory() + "/.Trash")) }.buttonStyle(.neutre)
                Spacer()
                Button("Terminé") { n.recommence() }.buttonStyle(.plein).keyboardShortcut(.defaultAction)
            }
        }
    }
}
