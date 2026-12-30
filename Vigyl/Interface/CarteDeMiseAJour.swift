//  CarteDeMiseAJour.swift
//  Vigyl
//
//  LA NOUVELLE VERSION, SOUS L'ŒIL ET DANS LES RÉGLAGES : une ligne et un bouton, absente quand il n'y a rien à installer.
//  Voir `MiseÀJour`.

import SwiftUI

struct CarteDeMiseÀJour: View {
    @Environment(\.colorScheme) private var schéma
    private var m: MiseÀJour { .partagé }

    var body: some View {
        switch m.état {
        case .rien: EmptyView()
        case .prête(let p):
            // LA COULEUR DE L'ŒIL, AU MÊME INSTANT : c'est elle qui dit pourquoi l'œil changeait de couleur.
            TimelineView(LueurDeMiseÀJour.Cadence()) { i in
                let c = LueurDeMiseÀJour.teinte(LueurDeMiseÀJour.rang(i.date).rang)
                ligne("arrow.down.circle.fill", c, Self.nom(p), Self.détail(p), allumée: true) {
                    // Blanc en clair, noir en sombre : 4,4 et 5 de contraste au moins sur les deux couleurs.
                    Button("Mettre à jour") { FenêtreDeMiseÀJour.partagé.ouvre() }.buttonStyle(BoutonPlein(couleur: c, petit: true, texte: schéma == .dark ? .black.opacity(0.85) : .white))
                }
            }
        case .enCours(let é):
            Button { FenêtreDeMiseÀJour.partagé.ouvre() } label: {
                ligne(nil, Thème.bleu, Self.titre(é), "\(Int(m.avancement * 100)) %") { EmptyView() }.contentShape(.rect)
            }
            .buttonStyle(.plain)
        case .échec(let t):
            ligne("exclamationmark.triangle", Thème.orange, String(localized: "Mise à jour arrêtée", comment: "Mise à jour"),
                  String(localized: "Rien n'a changé : \(t).", comment: "Mise à jour ; la raison")) {
                Button("Réessayer") { FenêtreDeMiseÀJour.partagé.ouvre(); m.installe() }.buttonStyle(.neutrePetit)
            }
        }
    }

    static func nom(_ p: MiseÀJour.Proposition) -> String {
        switch p {
        case .compilée: String(localized: "Nouvelle version de Vigyl", comment: "Mise à jour")
        case .publiée(let v): String(localized: "Vigyl \(v.numéro) est disponible", comment: "Mise à jour ; un numéro de version")
        }
    }
    static func détail(_ p: MiseÀJour.Proposition) -> String {
        switch p {
        case .compilée(_, let d): String(localized: "Compilée \(d.formatted(.relative(presentation: .named).locale(Langue.locale)))", comment: "Mise à jour ; un moment, comme il y a 5 minutes")
        case .publiée(let v): String(localized: "\(Octets.lisible(v.octets)) à télécharger", comment: "Mise à jour ; une taille")
        }
    }

    static func titre(_ é: MiseÀJour.Étape) -> String {
        switch é {
        case .téléchargement: String(localized: "Téléchargement de la nouvelle version", comment: "Mise à jour, étape")
        case .copie: String(localized: "Vérification de la signature", comment: "Mise à jour, étape")
        case .apple: String(localized: "Apple valide la nouvelle version", comment: "Mise à jour, étape")
        case .remplacement: String(localized: "Installation", comment: "Mise à jour, étape")
        }
    }
    static func détail(_ é: MiseÀJour.Étape) -> String {
        switch é {
        case .téléchargement, .copie: String(localized: "Vigyl continue de surveiller.", comment: "Mise à jour, étape")
        case .apple: String(localized: "Une minute environ. Vigyl continue de surveiller.", comment: "Mise à jour, étape")
        case .remplacement: String(localized: "Vigyl va se fermer et se rouvrir.", comment: "Mise à jour, étape")
        }
    }

    private func ligne<Geste: View>(_ symbole: String?, _ couleur: Color, _ titre: String, _ détail: String, allumée: Bool = false, @ViewBuilder _ geste: () -> Geste) -> some View {
        let forme = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return HStack(alignment: .center, spacing: 11) {
            Group {
                if let symbole { Image(systemName: symbole).font(.system(size: 17, weight: .medium)).foregroundStyle(couleur) }
                else { ProgressView().controlSize(.small) }
            }
            .frame(width: 22)
            VStack(alignment: .leading, spacing: 2) {
                Text(titre).font(.system(size: 13, weight: .medium)).foregroundStyle(Thème.texte)
                Text(détail).font(.system(size: 11.5)).foregroundStyle(Thème.texteSecondaire)
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            geste()
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
        .background(couleur.opacity(allumée ? 0.24 : 0.10), in: forme)
        .overlay { if allumée { forme.strokeBorder(couleur.opacity(0.9), lineWidth: 1.5) } }
        // La lueur autour, 8 points : elle tient dans la marge de 14 du panneau.
        .background { if allumée { forme.stroke(couleur.opacity(0.55), lineWidth: 2).blur(radius: 5) } }
        .accessibilityElement(children: .contain)
    }
}

/// La recherche, dans les Réglages : la version installée, et si Vigyl cherche tout seul.
struct RéglageDesMisesÀJour: View {
    private var m: MiseÀJour { .partagé }
    static var version: String { let i = Bundle.main.infoDictionary; return "\(i?["CFBundleShortVersionString"] as? String ?? "?") (\(i?["CFBundleVersion"] as? String ?? "?"))" }

    var body: some View {
        if m.état != .rien { CarteDeMiseÀJour().padding(14); LiseréDeLigne(retrait: 0) }
        LigneDeRéglage(symbole: "arrow.down.circle", titre: String(localized: "Version \(Self.version)", comment: "Réglages, mise à jour ; un numéro de version"),
                       // Le numéro ne change qu'à la publication : la date dit si la mise à jour est bien passée.
                       détail: m.réponse ?? m.installée.map { String(localized: "compilée le \($0.formatted(.dateTime.day().month(.abbreviated).hour().minute().locale(Langue.locale)))", comment: "Fiche de Vigyl, à côté du numéro de version ; une date") }) {
            Button(m.recherche ? String(localized: "Recherche…", comment: "Mise à jour, bouton") : String(localized: "Chercher maintenant", comment: "Mise à jour, bouton")) { m.chercheMaintenant() }
                .buttonStyle(.neutrePetit).fixedSize().disabled(m.recherche)
        }
        LiseréDeLigne(retrait: 60)
        LigneDeRéglage(symbole: "calendar", titre: String(localized: "Chercher une nouvelle version chaque jour", comment: "Réglages, mise à jour")) {
            Toggle("Chercher une nouvelle version chaque jour", isOn: Bindable(m).chaqueJour).labelsHidden().toggleStyle(.switch).controlSize(.small)
        }
    }
}
