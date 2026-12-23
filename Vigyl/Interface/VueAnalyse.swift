//  VueAnalyse.swift
//  Vigyl
//
//  Capteur 7. Ce qu'on lit ici, ce sont des règles écrites par Apple, pas un verdict de Vigyl.
//  Deux phrases sont affichées partout et jamais confondues : « aucune règle n'a réagi » et
//  « ce fichier est sain ». La première est une mesure, la seconde est une promesse que Vigyl ne
//  fera jamais (D8 : ne jamais afficher « ton Mac est sain »).

import AppKit
import SwiftUI

struct VueAnalyse: View {
    @Environment(Vigie.self) private var vigie
    @State private var enCours: String?

    var body: some View {
        List {
            // LA CARTE DES RÈGLES, venue de l'accueil le 15 octobre 2026 : le nombre, la frise de
            // croissance, les familles et le rescan vivent ici ; l'accueil n'en garde qu'une ligne.
            Section {
                CarteRèglesDApple(règles: vigie.règles,
                                  historique: vigie.historiqueRègles,
                                  analysesDuJour: vigie.analyses.count,
                                  ontRéagi: vigie.analyses.filter(\.aRéagi).count,
                                  msAnalyses: vigie.analyses.reduce(0) { $0 + $1.duréeMs },
                                  maintenant: vigie.horloge.maintenant(),
                                  vérification: vigie.vérificationXProtect,
                                  vérifie: { Task { await vigie.vérifieXProtect() } },
                                  ouvre: {})
                    .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                    .listRowBackground(Color.clear)
            }

            Section {
                if let r = vigie.règles {
                    if let v = r.versionXProtect {
                        LigneChiffre(clé: String(localized: "Règles d'Apple", comment: "Libelle d'un fait mesure"), valeur: v.texte(depuis: vigie.horloge.maintenant()))
                        LigneChiffre(clé: String(localized: "Sortie brute de la commande", comment: "Libelle d'un fait mesure"), valeur: v.brut)
                    } else {
                        Label("La commande xprotect n'a pas rendu de version reconnaissable. Les règles sont compilées, mais Vigyl ne sait pas les dater.",
                              systemImage: "eye.slash")
                            .font(.callout).foregroundStyle(.orange)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    LigneChiffre(clé: String(localized: "Règles chargées", comment: "Libelle d'un fait mesure"),
                                 valeur: "\(r.règlesTotales) · "
                                 + r.règlesParFichier.map { "\($0.fichier) \($0.règles.map(String.init) ?? String(localized: "non compté"))" }.joined(separator: ", "))
                    LigneChiffre(clé: String(localized: "Compilées en", comment: "Libelle d'un fait mesure"), valeur: "\(r.duréeCompilationMs) ms")
                    LigneChiffre(clé: String(localized: "Taille compilée", comment: "Libelle d'un fait mesure"), valeur: Octets.lisible(r.octetsCompilés))
                    ForEach(r.fichiers, id: \.self) { f in
                        LienFichier(chemin: f, police: .caption, couleur: .secondary)
                    }
                } else if case .aveugle(let raison) = vigie.états[.analyse] ?? .aveugle(raison: .pasConstruit) {
                    Label(raison.texte, systemImage: "eye.slash")
                        .font(.callout).foregroundStyle(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    Text("Compilation en cours…").font(.callout).foregroundStyle(.tertiary)
                }
            } header: {
                Text("Les règles d'Apple")
            } footer: {
                Text("Vigyl ne télécharge AUCUNE règle. Elle lit celles que macOS a déjà sur le disque, qu'Apple signe et met à jour. Il n'y a donc rien à empoisonner en amont.")
                    .font(.caption).foregroundStyle(.secondary)
            }

            Section {
                Button {
                    choisitUnFichier()
                } label: {
                    Label("Analyser un fichier…", systemImage: "doc.viewfinder")
                }
                .buttonStyle(.glassProminent)
                .disabled(vigie.règles == nil || enCours != nil)
                if let e = enCours {
                    Label("Analyse de \(e)…", systemImage: "hourglass")
                        .font(.callout).foregroundStyle(.secondary)
                }
            } header: {
                Text("À la demande")
            } footer: {
                Text("Les fichiers qui entrent et peuvent s'exécuter sont analysés tout seuls. Ce bouton sert à interroger n'importe quel autre fichier, quand tu veux.")
                    .font(.caption).foregroundStyle(.secondary)
            }

            Section {
                if vigie.analyses.isEmpty {
                    Text("Rien d'analysé pour l'instant").font(.callout).foregroundStyle(.tertiary)
                } else {
                    ForEach(vigie.analyses) { a in LigneAnalyse(analyse: a) }
                }
            } header: {
                Text("Ce qui a été analysé")
            } footer: {
                Text("« Aucune règle n'a réagi » ne veut PAS dire « ce fichier est sain ». Les règles reconnaissent ce qui est déjà connu ; elles sont aveugles à ce qui est nouveau. C'est pour ça que Vigyl regarde d'abord si TU as voulu ce qui arrive.")
                    .font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .navigationSubtitle(sousTitre)
    }

    private var sousTitre: String {
        guard let r = vigie.règles else { return String(localized: "Moteur non embarqué, capteur aveugle", comment: "Texte de Vigyl") }
        let n = vigie.analyses.count
        let réagi = vigie.analyses.filter(\.aRéagi).count
        let version = r.versionXProtect.map { "XProtect \($0.numéro)" } ?? String(localized: "version des règles inconnue", comment: "Texte de Vigyl")
        let analysés = n == 0 ? String(localized: "aucun fichier analysé", comment: "Texte de Vigyl")
            : (n == 1 ? String(localized: "1 fichier analysé", comment: "Texte de Vigyl") : String(localized: "\(n) fichiers analysés", comment: "Texte de Vigyl"))
        let ontRéagi = réagi == 0 ? String(localized: "aucune règle n'a réagi", comment: "Texte de Vigyl")
            : (réagi == 1 ? String(localized: "1 fois une règle a réagi", comment: "Texte de Vigyl") : String(localized: "\(réagi) fois une règle a réagi", comment: "Texte de Vigyl"))
        return "\(version) · \(analysés), \(ontRéagi)"
    }

    private func choisitUnFichier() {
        let panneau = NSOpenPanel()
        panneau.canChooseFiles = true
        panneau.canChooseDirectories = false
        panneau.allowsMultipleSelection = false
        panneau.message = String(localized: "Choisis un fichier à passer sous les règles d'Apple.", comment: "Texte de Vigyl")
        guard panneau.runModal() == .OK, let url = panneau.url else { return }
        enCours = url.lastPathComponent
        Task {
            await vigie.analyse(url.path, nom: url.lastPathComponent)
            enCours = nil
        }
    }
}

private struct LigneChiffre: View {
    let clé: String
    let valeur: String
    var body: some View {
        HStack {
            Text(clé).font(.callout)
            Spacer()
            Text(valeur).font(.callout.monospacedDigit()).foregroundStyle(.secondary).textSelection(.enabled)
        }
        // Dans une liste, le filet de la rubrique ne descend pas forcément jusqu'aux lignes : la
        // ligne le porte donc elle même (25 septembre 2026, « tout doit avoir Expliquer »).
        .explicableEnFond(.élémentInterface(clé: "capteur.7"))
    }
}

private struct LigneAnalyse: View {
    let analyse: Analyse

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: analyse.aRéagi ? "exclamationmark.triangle.fill" : "circle")
                    .foregroundStyle(analyse.aRéagi ? Color.orange : Color.secondary.opacity(0.4))
                    .font(.caption)
                Text(analyse.nom).font(.body.weight(analyse.aRéagi ? .semibold : .regular)).lineLimit(1)
                Spacer(minLength: 8)
                Text("\(analyse.duréeMs) ms").font(.caption.monospacedDigit()).foregroundStyle(.tertiary)
            }
            LienFichier(chemin: analyse.chemin)
            if analyse.aRéagi {
                Text("Règles déclenchées : \(analyse.règles.joined(separator: ", "))")
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(.orange)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                Text("Le nom d'une règle se lit, il ne se croit pas. Regarde le fichier et demande toi si tu l'as voulu.")
                    .font(.caption2).foregroundStyle(.secondary)
            } else {
                Text("Aucune règle n'a réagi. Ce n'est pas « sain », c'est « pas reconnu ».")
                    .font(.caption2).foregroundStyle(.tertiary)
            }
        }
        .padding(.vertical, 3)
        .explicableEnFond(.élémentInterface(clé: "capteur.7"))
    }
}
