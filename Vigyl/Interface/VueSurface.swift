//  VueSurface.swift
//  Vigyl
//
//  Capteur 2 : ce qu'un outil exécute sans te demander. Les nouveautés sans geste d'abord,
//  puis l'inventaire par famille, chaque ligne avec ce que le fichier lance, affiché tel quel.

import SwiftUI

struct VueSurface: View {
    @Environment(Vigie.self) private var vigie

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            let maintenant = vigie.horloge.maintenant()
            List {
                if !vigie.rapportsClone.isEmpty {
                    Section {
                        ForEach(vigie.rapportsClone.prefix(5)) { r in
                            VStack(alignment: .leading, spacing: 6) {
                                HStack(alignment: .firstTextBaseline) {
                                    Image(systemName: "arrow.down.doc").foregroundStyle(.orange).frame(width: 18)
                                    LienFichier(chemin: r.dépôt, police: .body.weight(.medium), couleur: .primary)
                                    Spacer()
                                    Text(Relatif.texte(r.date, depuis: maintenant)).font(.caption).foregroundStyle(.secondary)
                                }
                                if r.fichiers.isEmpty {
                                    Text("Aucun fichier exécuté automatiquement dans ce dépôt, à la profondeur parcourue.").font(.caption).foregroundStyle(.secondary).padding(.leading, 28)
                                } else {
                                    ForEach(r.fichiers) { f in
                                        VStack(alignment: .leading, spacing: 2) {
                                            LienFichier(chemin: f.chemin, texte: "\(f.chemin.replacingOccurrences(of: r.dépôt + "/", with: ""))  ·  \(f.famille.nom)", police: .caption.weight(.medium), couleur: .primary)
                                            Text(f.description).font(.system(.caption, design: .monospaced)).foregroundStyle(.secondary).textSelection(.enabled).lineLimit(4)
                                        }
                                        .padding(.leading, 28)
                                    }
                                }
                            }
                            .padding(.vertical, 6)
                            .explicable(.rapportClone(dépôt: r.dépôt))
                        }
                    } header: {
                        Text("Rapports après clone")
                    } footer: {
                        Text("Tu viens de cloner, c'est ton geste. Ce qui compte est ce que le dépôt contient et qui s'exécutera à l'ouverture : lis-le avant qu'un agent ne l'exécute.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                if !vigie.nouveautésSurface.isEmpty {
                    Section {
                        ForEach(vigie.nouveautésSurface, id: \.fichier.chemin) { c in
                            HStack(alignment: .firstTextBaseline, spacing: 10) {
                                Image(systemName: "exclamationmark.circle.fill").foregroundStyle(.red).frame(width: 18)
                                VStack(alignment: .leading, spacing: 2) {
                                    LienFichier(chemin: c.fichier.chemin, texte: String(localized: "\(c.genre.texte) : \(court(c.fichier.chemin))", comment: "Changement d'exécution automatique"), police: .body.weight(.medium), couleur: .primary)
                                    Text("\(c.fichier.famille.nom) · \(Relatif.texte(c.fichier.dernièreModification, depuis: maintenant))").font(.caption).foregroundStyle(.secondary)
                                    Text(c.fichier.description).font(.system(.caption, design: .monospaced)).textSelection(.enabled).lineLimit(4)
                                }
                                Spacer()
                                Button("Afficher dans le Finder") { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: c.fichier.chemin)]) }
                                    .buttonStyle(.glass).controlSize(.small)
                                Button("C'est moi") { vigie.reconnaîtSurface(c) }
                                    .buttonStyle(.glass).controlSize(.small)
                            }
                            .padding(.vertical, 6)
                        }
                    } header: {
                        Text("À regarder")
                    } footer: {
                        Text("Une configuration globale d'agent modifiée, ou un fichier exécuté automatiquement qui change pendant que ton clavier dort depuis plus de \(Int(Vigie.inactivitéSansIntention / 60)) minutes.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }

                ForEach(FamilleExécution.allCases) { famille in
                    let fichiers = vigie.fichiersSurface.filter { $0.famille == famille && $0.empreinte != "absent" }
                    Section {
                        if fichiers.isEmpty {
                            Text("Rien vu pour l'instant").font(.callout).foregroundStyle(.tertiary)
                        } else {
                            ForEach(fichiers) { f in
                                VStack(alignment: .leading, spacing: 3) {
                                    LienFichier(chemin: f.chemin, police: .body, couleur: .primary)
                                    Text(f.description).font(.system(.caption, design: .monospaced)).foregroundStyle(.secondary).textSelection(.enabled).lineLimit(3)
                                    Text("Modifié \(Relatif.texte(f.dernièreModification, depuis: maintenant))").font(.caption2).foregroundStyle(.tertiary)
                                }
                                .padding(.vertical, 3)
                                .explicable(.fichierSurface(chemin: f.chemin))
                            }
                        }
                    } header: {
                        HStack { Text(famille.nom); Spacer(); Text("\(fichiers.count)").foregroundStyle(.secondary).monospacedDigit() }
                    } footer: {
                        Text(famille.pourquoi).font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            .navigationSubtitle(String(localized: "\(vigie.fichiersSurface.count) fichiers connus. Les fichiers de projet entrent quand ils bougent, les configurations globales dès le lancement.", comment: "Texte de Vigyl"))
        }
    }

    private func court(_ chemin: String) -> String { chemin.replacingOccurrences(of: NSHomeDirectory(), with: "~") }
}
