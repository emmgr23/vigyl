//  VueArrivees.swift
//  Vigyl
//
//  Capteur 6 : ce qui est entré dans le Mac. macOS pose lui même l'attribut com.apple.quarantine sur
//  tout fichier venu du réseau, avec le nom de l'app qui l'a téléchargé. Vigyl le lit sans privilège.
//  La signature est AFFICHÉE, jamais transformée en verdict : la moitié des Mach-O malveillants sont
//  signés (mesuré, rapport macOS de mi 2026).

import SwiftUI

struct VueArrivées: View {
    @Environment(Vigie.self) private var vigie
    @State private var seulementRéseau = true
    @State private var seulementExécutables = false

    private var visibles: [Arrivée] {
        vigie.arrivées.filter {
            (!seulementRéseau || $0.venuDuRéseau) && (!seulementExécutables || $0.nature.exécutable)
        }
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { _ in
            let maintenant = vigie.horloge.maintenant()
            List {
                if !vigie.nouvellesArrivées.isEmpty {
                    Section {
                        ForEach(vigie.nouvellesArrivées) { a in
                            LigneArrivée(arrivée: a, maintenant: maintenant, àRegarder: true)
                                .explicable(.arrivée(chemin: a.chemin))
                        }
                    } header: {
                        Text("À regarder")
                    } footer: {
                        Text("Un fichier qui vient du réseau et qui peut s'exécuter. La signature est affichée, elle ne prouve rien : plus de la moitié des logiciels malveillants pour Mac sont signés.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }

                Section {
                    if visibles.isEmpty {
                        Text("Rien").font(.callout).foregroundStyle(.tertiary)
                    } else {
                        ForEach(visibles.prefix(300)) { a in
                            LigneArrivée(arrivée: a, maintenant: maintenant, àRegarder: false)
                                .explicable(.arrivée(chemin: a.chemin))
                        }
                    }
                } header: {
                    Text("Les \(CapteurArrivées.inventaireJours) derniers jours")
                } footer: {
                    Text("Téléchargements, Bureau et Documents, à deux niveaux de profondeur. Seuls les fichiers venus du réseau ou capables de s'exécuter sont retenus.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            .navigationSubtitle(sousTitre)
            .scrollEdgeEffectStyle(.hard, for: .top)
            .safeAreaBar(edge: .top, spacing: 0) { ActionsDeRubrique {
                Toggle(isOn: $seulementRéseau) { Label("Venus du réseau", systemImage: "globe") }
                    .toggleStyle(.button)
                Toggle(isOn: $seulementExécutables) { Label("Exécutables", systemImage: "terminal") }
                    .toggleStyle(.button)
            } }
        }
    }

    private var sousTitre: String {
        let réseau = vigie.arrivées.filter(\.venuDuRéseau).count
        let exécutables = vigie.arrivées.filter { $0.nature.exécutable }.count
        return String(localized: "\(vigie.arrivées.count) fichiers, \(réseau) venus du réseau, \(exécutables) capables de s'exécuter", comment: "Texte de Vigyl")
    }
}

private struct LigneArrivée: View {
    @Environment(Vigie.self) private var vigie
    let arrivée: Arrivée
    let maintenant: Date
    let àRegarder: Bool

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: arrivée.venuDuRéseau ? "globe" : "internaldrive")
                .foregroundStyle(àRegarder ? Color.orange : Color.secondary)
                .frame(width: 18)
            VStack(alignment: .leading, spacing: 2) {
                LienFichier(chemin: arrivée.chemin, texte: arrivée.nom,
                            police: .body.weight(àRegarder ? .medium : .regular), couleur: .primary)
                    .lineLimit(1)
                Text(détail).font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if arrivée.nature.exécutable, let s = arrivée.signature {
                    Text(arrivée.teamID.map { String(localized: "Team ID \($0)", comment: "Texte de Vigyl") } ?? CodeDonnée.affiché(s))
                        .font(.system(.caption2, design: .monospaced)).foregroundStyle(.tertiary).lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            if àRegarder {
                Button("Afficher") { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: arrivée.chemin)]) }
                    .buttonStyle(.glass).controlSize(.small)
                Button("C'est moi") { vigie.reconnaîtArrivée(arrivée) }
                    .buttonStyle(.glass).controlSize(.small)
            }
        }
        .padding(.vertical, 3)
    }

    private var détail: String {
        var parties = [arrivée.nature.texte, Octets.lisible(arrivée.taille), Relatif.texte(arrivée.dateFichier, depuis: maintenant)]
        if let agent = arrivée.téléchargéPar { parties.append(String(localized: "téléchargé par \(agent)", comment: "Texte de Vigyl")) }
        else if arrivée.venuDuRéseau { parties.append(String(localized: "venu du réseau", comment: "Texte de Vigyl")) }
        return parties.joined(separator: " · ")
    }
}
