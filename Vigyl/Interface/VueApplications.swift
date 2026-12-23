//  VueApplications.swift
//  Vigyl
//
//  Capteur 8. La question posée ici n'est pas « combien d'applications », c'est « qui porte quelle
//  identité ». Un doublon n'est pas un défaut ; une identité portée par deux signataires différents
//  en est un, parce que macOS accroche les autorisations à l'identifiant, pas au fichier.

import AppKit
import SwiftUI

struct VueApplications: View {
    @Environment(Vigie.self) private var vigie
    @State private var enCours = false

    var body: some View {
        List {
            if !vigie.identitésÀRegarder.isEmpty {
                Section {
                    ForEach(vigie.identitésÀRegarder) { p in
                        LigneIdentité(partagée: p, àRegarder: true)
                            .explicable(.élémentInterface(clé: "identité.partagée"))
                    }
                } header: {
                    Text("À regarder")
                } footer: {
                    Text("Un même identifiant de paquet porté par des signataires différents. macOS accroche tes autorisations, tes notifications et tes accès à cet identifiant, pas au fichier : deux paquets qui le partagent héritent des mêmes droits. « C'est moi » le sort de cette liste, il reste dans l'inventaire et dans le journal.")
                        .font(.caption).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Section {
                // Trois états, jamais confondus : aveugle, pas encore lu, lu et vide. Les afficher tous
                // les trois comme « Lecture… » était un mensonge par omission (payé le 8 septembre 2026).
                if case .aveugle(let raison) = vigie.états[.applications] ?? .aveugle(raison: .pasConstruit) {
                    Label(raison.texte, systemImage: "eye.slash")
                        .font(.callout).foregroundStyle(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                } else if vigie.applicationsVues == 0 {
                    Label("Lecture en cours…", systemImage: "hourglass")
                        .font(.callout).foregroundStyle(.tertiary)
                } else if vigie.identitésPartagées.isEmpty {
                    Text("Aucun identifiant n'est porté par plusieurs paquets. \(vigie.applicationsVues) applications lues.")
                        .font(.callout).foregroundStyle(.secondary)
                } else if autres.isEmpty {
                    Text("Rien d'autre : les identités partagées de cette machine sont toutes ci dessus.")
                        .font(.callout).foregroundStyle(.tertiary)
                } else {
                    ForEach(autres) { p in
                        LigneIdentité(partagée: p, àRegarder: false)
                    }
                }
            } header: {
                Text(vigie.identitésÀRegarder.isEmpty ? String(localized: "Identités portées par plusieurs paquets", comment: "Texte de Vigyl")
                                                      : String(localized: "Les autres identités partagées", comment: "Texte de Vigyl"))
            } footer: {
                Text("Un doublon n'est pas un défaut. Une sauvegarde de retour arrière, une copie dans la Corbeille, un outil de mise à jour installé deux fois : tout ça est normal, et c'est pour ça que Vigyl ne t'interrompt pas dessus.")
                    .font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .navigationSubtitle(sousTitre)
        .scrollEdgeEffectStyle(.hard, for: .top)
        .safeAreaBar(edge: .top, spacing: 0) { ActionsDeRubrique {
            Button {
                enCours = true
                Task { await vigie.passeApplications(); enCours = false }
            } label: {
                Label("Relire", systemImage: "arrow.clockwise")
            }
            .disabled(enCours)
        } }
    }

    /// Ce qui n'est PAS déjà dans « À regarder ». Une même identité affichée deux fois dans la même
    /// liste, avec le même identifiant de vue, fait que SwiftUI réutilise une vue à la place de
    /// l'autre : le 8 septembre 2026, le bouton « C'est moi » apparaissait sur la ligne du bas, qui
    /// ne le demandait pas. Le doublon visuel et le bouton fantôme avaient la même cause.
    private var autres: [IdentitéPartagée] {
        let àRegarder = Set(vigie.identitésÀRegarder.map(\.identifiant))
        return vigie.identitésPartagées.filter { !àRegarder.contains($0.identifiant) }
    }

    private var sousTitre: String {
        if case .aveugle = vigie.états[.applications] ?? .aveugle(raison: .pasConstruit) {
            return String(localized: "Capteur aveugle, voir la raison ci dessous", comment: "Texte de Vigyl")
        }
        guard vigie.applicationsVues > 0 else { return String(localized: "Lecture en cours", comment: "Texte de Vigyl") }
        let n = vigie.identitésPartagées.count
        return String(localized: "\(vigie.applicationsVues) applications lues en \(vigie.duréeApplicationsMs) ms · ", comment: "Texte de Vigyl")
            + (n == 0 ? String(localized: "aucune identité partagée", comment: "Texte de Vigyl") : n == 1 ? String(localized: "1 identité partagée", comment: "Texte de Vigyl") : String(localized: "\(n) identités partagées", comment: "Texte de Vigyl"))
    }
}

private struct LigneIdentité: View {
    @Environment(Vigie.self) private var vigie
    let partagée: IdentitéPartagée
    let àRegarder: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Image(systemName: partagée.signatairesDiffèrent ? "exclamationmark.triangle.fill" : "square.stack")
                    .foregroundStyle(partagée.signatairesDiffèrent ? Color.orange : Color.secondary)
                    .font(.caption).frame(width: 16)
                VStack(alignment: .leading, spacing: 2) {
                    Text(partagée.identifiant).font(.body.weight(.medium)).textSelection(.enabled)
                    Text(String(localized: "\(partagée.copies.count) paquets · ", comment: "Copies d'une identité partagée")
                         + (partagée.signatairesDiffèrent ? String(localized: "signataires DIFFÉRENTS", comment: "Texte de Vigyl") : String(localized: "même signataire", comment: "Texte de Vigyl")))
                        .font(.caption)
                        .foregroundStyle(partagée.signatairesDiffèrent ? Color.orange : Color.secondary)
                }
                Spacer(minLength: 8)
                if àRegarder {
                    Button("C'est moi") { Task { await vigie.reconnaîtIdentité(partagée) } }
                        .buttonStyle(.glass).controlSize(.small)
                }
            }
            ForEach(partagée.copies) { copie in
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 6) {
                        Text(IdentitéPartagée.contexte(copie))
                            .font(.caption2.weight(.medium))
                            .padding(.horizontal, 6).padding(.vertical, 1)
                            .background(.secondary.opacity(0.15), in: .capsule)
                        Text("version \(copie.version)").font(.caption2).foregroundStyle(.tertiary)
                    }
                    LienFichier(chemin: copie.chemin)
                    Text(copie.teamID.flatMap { $0.isEmpty ? nil : String(localized: "Team ID \($0)", comment: "Texte de Vigyl") }
                         ?? copie.signataire ?? String(localized: "signature non lue", comment: "Texte de Vigyl"))
                        .font(.system(.caption2, design: .monospaced))
                        .foregroundStyle((copie.teamID ?? "").isEmpty ? Color.orange : Color.secondary)
                }
                .padding(.leading, 26)
            }
        }
        .padding(.vertical, 3)
    }
}
