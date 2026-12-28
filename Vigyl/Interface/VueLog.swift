//  VueLog.swift
//  Vigyl

import SwiftUI
import AppKit

/// Ce que le menu déroulant propose.
enum SourceLog: Hashable {
    case live
    case aujourdHui
    case jour(String)

    var titre: String {
        switch self {
        case .live: String(localized: "Live", comment: "Onglet du log de débogage")
        case .aujourdHui: String(localized: "Aujourd'hui", comment: "Onglet du log de débogage")
        case .jour(let j): j
        }
    }
}

struct VueLog: View {
    @Environment(Vigie.self) private var vigie
    @State private var source: SourceLog = .live
    @State private var joursPassés: [String] = []
    /// Le fichier du jour, découpé UNE fois à la lecture. Avant, il l'était à chaque évaluation du
    /// corps : le fichier entier recoupé à chaque redessin.
    @State private var lignesDisque: [String] = []
    @State private var erreur: String?
    @State private var toutAfficher = false

    static let lignesDessinées = 1_000

    static let motsDAlerte = ["ÉCHEC", "CASSÉE", "FAILED", "BROKEN"]

    private var nombre: Int { source == .live ? vigie.logLive.count : lignesDisque.count }

    private var visibles: [LigneLive] {
        switch source {
        case .live:
            let l = vigie.logLive
            return toutAfficher ? l : Array(l.suffix(Self.lignesDessinées))
        case .aujourdHui, .jour:
            let l = lignesDisque
            let début = toutAfficher ? 0 : max(0, l.count - Self.lignesDessinées)
            return (début..<l.count).map { LigneLive(id: $0, texte: l[$0]) }
        }
    }

    private func texteÀCopier() -> String {
        source == .live ? vigie.logLive.map(\.texte).joined(separator: "\n") : lignesDisque.joined(separator: "\n")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Ce que fait l'app, ligne par ligne.").font(.title2.weight(.semibold))
                Text("À coller tel quel dans un rapport. Effacer ne vide que Live : tout reste dans Aujourd'hui, et sur le disque \(JournalDébogage.joursConservés) jours.")
                    .font(.callout).foregroundStyle(.secondary)
            }

            HStack(spacing: 10) {
                Text("Log de débogage").font(.headline)
                Text("\(nombre) lignes").font(.caption).foregroundStyle(.secondary)
                if !toutAfficher, nombre > Self.lignesDessinées {
                    Button(String(localized: "Afficher les \(nombre) lignes", comment: "Bouton du log de débogage, au-delà des 1 000 dernières")) { toutAfficher = true }
                        .buttonStyle(.link)
                        .font(.caption)
                        .help(String(localized: "Seules les \(Self.lignesDessinées) dernières sont dessinées. Copier prend toujours tout.", comment: "Aide du log de débogage"))
                }
                Spacer()
                Picker(selection: $source) {
                    Text(SourceLog.live.titre).tag(SourceLog.live)
                    Text(SourceLog.aujourdHui.titre).tag(SourceLog.aujourdHui)
                    if !joursPassés.isEmpty {
                        Divider()
                        ForEach(joursPassés, id: \.self) { j in Text(j).tag(SourceLog.jour(j)) }
                    }
                } label: {
                    Label("Source", systemImage: "calendar")
                }
                .pickerStyle(.menu)
                .fixedSize()

                BoutonCopier(texte: { texteÀCopier() })
                    .disabled(nombre == 0)

                if source == .live {
                    Button("Effacer") { vigie.effaceLogLive() }
                        .buttonStyle(.glass)
                        .disabled(nombre == 0)
                        .help("Vide Live seulement. Le disque garde tout.")
                }
            }

            ScrollViewReader { lecteur in
                ScrollView([.vertical, .horizontal]) {
                    if nombre == 0 {
                        Text(source == .live ? String(localized: "Rien en Live. Ce que l'app fera à partir de maintenant apparaîtra ici.", comment: "Texte de Vigyl") : String(localized: "Aucune ligne ce jour-là.", comment: "Texte de Vigyl"))
                            .font(.callout).foregroundStyle(.tertiary)
                            .padding(16)
                    } else {
                        LazyVStack(alignment: .leading, spacing: 2) {
                            ForEach(visibles) { ligne in
                                Text(ligne.texte)
                                    .font(.system(size: 11.5, design: .monospaced))
                                    .foregroundStyle(Self.motsDAlerte.contains { ligne.texte.contains($0) } ? Color.red : Color.primary)
                                    .textSelection(.enabled)
                            }
                        }
                        .padding(12)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                // Données sur fond opaque, pas de verre.
                .surfaceDeCarte()
                // Sans animation : les lignes arrivent par paquets à chaque relevé, et chaque
                // défilement animé redessinait la liste le temps de l'animation.
                .onChange(of: vigie.logLive.last?.id) { _, id in
                    if source == .live, let id { lecteur.scrollTo(id, anchor: .bottom) }
                }
            }

            if let erreur {
                Label(erreur, systemImage: "exclamationmark.triangle.fill").font(.caption).foregroundStyle(.red)
            }
        }
        .padding(24)
        .task { await charge() }
        .onChange(of: source) { _, _ in toutAfficher = false; Task { await charge() } }
    }

    private func charge() async {
        do {
            joursPassés = try await vigie.débogage.joursPassés()
            switch source {
            case .live: lignesDisque = []
            case .aujourdHui: lignesDisque = await Self.découpe(try await vigie.débogage.contenu(duJour: JournalDébogage.nomDuJour(vigie.horloge.maintenant())))
            case .jour(let j): lignesDisque = await Self.découpe(try await vigie.débogage.contenu(duJour: j))
            }
            erreur = nil
        } catch {
            erreur = String(localized: "Lecture du log : \(String(describing: error))", comment: "Texte de Vigyl")
        }
    }

    /// Hors de l'acteur principal : découper un jour entier n'a rien à y faire.
    @concurrent private static func découpe(_ texte: String) async -> [String] {
        texte.split(separator: "\n", omittingEmptySubsequences: true).map(String.init)
    }
}
