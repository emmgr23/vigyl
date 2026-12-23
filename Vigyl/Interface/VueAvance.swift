//  VueAvance.swift
//  Vigyl

import SwiftUI

struct VueAvancé: View {
    let ouvreRubrique: (Rubrique) -> Void
    @State private var survolée: Rubrique?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Avancé").font(.system(.title2, design: .rounded).weight(.semibold))
                    Text("Le détail de ce que Vigyl surveille, et ses outils. L'accueil résume déjà l'essentiel : ces pages servent à creuser.")
                        .font(.callout).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                groupe(String(localized: "Sécurité du système", comment: "Groupe de la page Avancé"), Rubrique.avancéesSécurité)
                groupe(String(localized: "Outils techniques", comment: "Groupe de la page Avancé"), Rubrique.avancéesOutils)
            }
            .padding(24)
            .frame(maxWidth: 1180, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
    }

    private func groupe(_ titre: String, _ rubriques: [Rubrique]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(titre).font(.headline).foregroundStyle(.secondary)
            // 260 points par tuile : trois colonnes dans une fenêtre de 980, deux au minimum de 820.
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 260), spacing: 14)], spacing: 14) {
                ForEach(rubriques) { r in tuile(r) }
            }
        }
    }

    private func tuile(_ r: Rubrique) -> some View {
        Button { ouvreRubrique(r) } label: {
            HStack(alignment: .top, spacing: 14) {
                Image(systemName: r.symbole)
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(Color.accentColor)
                    .frame(width: 36, height: 36)
                    .background(Color.accentColor.opacity(0.12), in: .rect(cornerRadius: 9))
                VStack(alignment: .leading, spacing: 4) {
                    Text(r.titre).font(.callout.weight(.semibold)).foregroundStyle(.primary)
                    Text(r.àQuoiÇaSert).font(.caption).foregroundStyle(.secondary)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 84, alignment: .topLeading)
            .background(survolée == r ? Color.primary.opacity(0.06) : Color.primary.opacity(0.03), in: .rect(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Color.primary.opacity(0.07), lineWidth: 1))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { survolée = $0 ? r : (survolée == r ? nil : survolée) }
        .animation(.easeOut(duration: 0.12), value: survolée)
    }
}
