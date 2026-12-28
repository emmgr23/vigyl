//  VueDeveloppeur.swift
//  Vigyl

import AppKit
import SwiftUI

struct VueDéveloppeur: View {
    let ouvreRubrique: (Rubrique) -> Void
    private let développeur = Développeur.partagé
    @State private var comptes: ComptesGitHub?
    @State private var erreur: String?
    @State private var lecture = false
    @Environment(Vigie.self) private var vigie
    @State private var essai: String?
    @State private var essaie = false

    /// 60 jours : le temps de renouveler un certificat et trois profils, puis de renotariser.
    private static let joursDAlerte = 60

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Développeur").font(.system(.title2, design: .rounded).weight(.semibold))
                    Text("Cette page n'apparaît que sur le Mac qui a signé cette copie de Vigyl. Personne d'autre ne la voit.")
                        .font(.callout).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                cetteCopie
                gitHub
                if Nuage.disponible { essais }
                outils
            }
            .padding(24)
            .frame(maxWidth: 1180, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
    }

    // MARK: La copie qui tourne

    private var cetteCopie: some View {
        section(String(localized: "Cette copie", comment: "Page Développeur")) {
            let i = Bundle.main.infoDictionary
            ligne(String(localized: "Version", comment: "Page Développeur"),
                  "\(i?["CFBundleShortVersionString"] as? String ?? "?") (\(i?["CFBundleVersion"] as? String ?? "?")), \(Self.configuration)")
            if let d = Self.construite {
                trait
                ligne(String(localized: "Construite le", comment: "Page Développeur"), d.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened, locale: Langue.locale)))
            }
            if let s = développeur.signature {
                trait
                ligne(String(localized: "Certificat", comment: "Page Développeur"), s.certificat)
                if let f = s.finDuCertificat {
                    trait
                    échéance(String(localized: "Fin du certificat", comment: "Page Développeur"), f)
                }
                ForEach(s.profils) { p in
                    trait
                    échéance(String(localized: "Fin du profil \(p.paquet)", comment: "Page Développeur ; l'argument est un nom de paquet"), p.fin)
                }
            }
        }
    }

    private func échéance(_ titre: String, _ date: Date) -> some View {
        let jours = Calendar.current.dateComponents([.day], from: .now, to: date).day ?? 0
        return ligne(titre, date.formatted(Date.FormatStyle(date: .abbreviated, time: .omitted, locale: Langue.locale)) + ", "
                     + (jours < 0 ? String(localized: "dépassée", comment: "Page Développeur, une date de fin")
                                  : String(localized: "dans \(jours) jours", comment: "Page Développeur ; accordé au pluriel par le catalogue")),
                     couleur: jours < 0 ? Thème.rouge : (jours < Self.joursDAlerte ? Thème.orange : Thème.texteSecondaire))
    }

    // MARK: GitHub

    private var gitHub: some View {
        section(String(localized: "Téléchargements", comment: "Page Développeur"),
                précision: String(localized: "un nombre, jamais des noms", comment: "Page Développeur")) {
            if let comptes {
                ligne(String(localized: "Étoiles", comment: "Page Développeur, étoiles GitHub"), Nombre.lisible(comptes.étoiles))
                ForEach(comptes.versions) { v in
                    trait
                    ligne(v.nom, String(localized: "\(v.téléchargements) téléchargements", comment: "Page Développeur ; accordé au pluriel par le catalogue"))
                }
                if comptes.versions.isEmpty {
                    trait
                    note(String(localized: "Aucune version publiée.", comment: "Page Développeur"))
                }
            } else {
                note(erreur ?? String(localized: "GitHub compte les téléchargements de chaque version. Vigyl ne les demande que si tu cliques.", comment: "Page Développeur"))
            }
            trait
            HStack(spacing: 8) {
                Button(lecture ? String(localized: "Lecture…", comment: "Page Développeur, bouton") : String(localized: "Lire les chiffres", comment: "Page Développeur, bouton")) { lis() }
                    .buttonStyle(.neutrePetit).disabled(lecture)
                Button(String(localized: "Visites et clones", comment: "Page Développeur, bouton")) { ouvre("graphs/traffic") }.buttonStyle(.neutrePetit)
                Button(String(localized: "Ouvrir le dépôt", comment: "Page Développeur, bouton")) { ouvre("") }.buttonStyle(.neutrePetit)
                Spacer(minLength: 0)
            }
            .padding(14)
        }
    }

    private func ouvre(_ page: String) {
        if let u = URL(string: "https://github.com/\(ComptesGitHub.dépôt)/\(page)") { NSWorkspace.shared.open(u) }
    }

    private func lis() {
        lecture = true
        Task {
            do {
                comptes = try await ComptesGitHub.lis()
                erreur = nil
            } catch ComptesGitHub.Erreur.introuvable {
                erreur = String(localized: "Dépôt introuvable : il est encore privé, GitHub ne donne donc rien sans connexion.", comment: "Page Développeur")
            } catch ComptesGitHub.Erreur.réponse(let c) {
                erreur = String(localized: "GitHub a répondu \(c).", comment: "Page Développeur ; un code HTTP")
            } catch { self.erreur = error.localizedDescription }
            lecture = false
        }
    }

    // MARK: Les essais de Feedback

    private var essais: some View {
        section(String(localized: "Essayer les notifications", comment: "Page Développeur")) {
            note(essai ?? String(localized: "Envoie un signalement et une idée comme s'ils venaient de quelqu'un d'autre. Toi seul les vois.", comment: "Page Développeur"))
            trait
            HStack(spacing: 8) {
                Button(String(localized: "Envoyer un essai", comment: "Page Développeur, bouton")) {
                    essaie = true
                    Task {
                        if let e = await EssaiDesRetours.envoie() { essai = e; essaie = false; return }
                        essai = String(localized: "Envoyé. La notification arrive dans 20 secondes.", comment: "Page Développeur")
                        try? await Task.sleep(for: .seconds(20))
                        await vigie.vérifieLesRetours()
                        essai = nil; essaie = false
                    }
                }
                .buttonStyle(.neutrePetit).disabled(essaie)
                Button(String(localized: "Effacer les essais", comment: "Page Développeur, bouton")) {
                    essaie = true
                    Task { let n = await EssaiDesRetours.efface(); essai = String(localized: "\(n) fiches d'essai effacées.", comment: "Page Développeur ; accordé au pluriel par le catalogue"); essaie = false }
                }
                .buttonStyle(.neutrePetit).disabled(essaie)
                Spacer(minLength: 0)
            }
            .padding(14)
        }
    }

    // MARK: Les outils

    private var outils: some View {
        VStack(alignment: .leading, spacing: 12) {
            ÉtiquetteDeSection(titre: String(localized: "Outils", comment: "Page Développeur"))
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 260), spacing: 14)], spacing: 14) {
                ForEach(Rubrique.développement) { r in
                    TuileDOutil(symbole: r.symbole, titre: r.titre, détail: r.àQuoiÇaSert) { ouvreRubrique(r) }
                }
                TuileDOutil(symbole: "eye.slash", titre: String(localized: "Voir Vigyl comme les autres", comment: "Page Développeur, tuile"),
                            détail: String(localized: "Cache cet onglet jusqu'au prochain lancement de Vigyl.", comment: "Page Développeur, tuile")) {
                    ouvreRubrique(.ensemble)
                    développeur.cachéJusquAuLancement = true
                }
            }
        }
    }

    // MARK: Les briques

    private func section<C: View>(_ titre: String, précision: String? = nil, @ViewBuilder _ contenu: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            ÉtiquetteDeSection(titre: titre, précision: précision)
            VStack(alignment: .leading, spacing: 0) { contenu() }.surfaceDeCarte()
        }
    }

    private func ligne(_ titre: String, _ valeur: String, couleur: Color = Thème.texteSecondaire) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 16) {
            Text(verbatim: titre).font(.system(size: 13.5, weight: .medium)).foregroundStyle(Thème.texte)
            Spacer(minLength: 12)
            Text(verbatim: valeur).font(.system(size: 13).monospacedDigit()).foregroundStyle(couleur)
                .lineLimit(1).truncationMode(.middle).textSelection(.enabled)
        }
        .padding(.horizontal, 14).padding(.vertical, 11)
    }

    private func note(_ texte: String) -> some View {
        Text(verbatim: texte).font(.system(size: 13)).foregroundStyle(Thème.texteSecondaire)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 14).padding(.vertical, 11)
    }

    private var trait: some View { Rectangle().fill(Thème.liseré).frame(height: 1).padding(.leading, 14) }

    private static let configuration: String = {
        #if DEBUG
        "Debug"
        #else
        "Release"
        #endif
    }()

    private static let construite: Date? = Bundle.main.executableURL
        .flatMap { try? FileManager.default.attributesOfItem(atPath: $0.path)[.modificationDate] as? Date }
}

/// Une tuile : une icône teintée, un nom, une phrase. Celles de Développeur.
struct TuileDOutil: View {
    let symbole: String
    let titre: String
    let détail: String
    let geste: () -> Void
    @State private var survolée = false

    var body: some View {
        Button(action: geste) {
            HStack(alignment: .top, spacing: 14) {
                Image(systemName: symbole)
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(Color.accentColor)
                    .frame(width: 36, height: 36)
                    .background(Color.accentColor.opacity(0.12), in: .rect(cornerRadius: 9))
                VStack(alignment: .leading, spacing: 4) {
                    Text(titre).font(.callout.weight(.semibold)).foregroundStyle(.primary)
                    Text(détail).font(.caption).foregroundStyle(.secondary)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 84, alignment: .topLeading)
            .background(Color.primary.opacity(survolée ? 0.06 : 0.03), in: .rect(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Color.primary.opacity(0.07), lineWidth: 1))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { survolée = $0 }
        .animation(.easeOut(duration: 0.12), value: survolée)
    }
}
