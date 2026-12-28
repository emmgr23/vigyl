//  Demenagement.swift
//  Vigyl

import AppKit
import SwiftUI

@MainActor enum Déménagement {
    static var nécessaire: Bool {
        #if DEBUG
        if MacFictif.actif { return false }
        #endif
        return !Narc.dansApplications
    }

    /// Nil quand tout va bien : l'app se ferme et se rouvre. Sinon, la raison.
    static func déplace(_ ici: URL = Bundle.main.bundleURL, vers cible: URL = MiseÀJour.cible, rouvre: Bool = true) async -> String? {
        do {
            try await Task.detached(priority: .userInitiated) {
                let fm = FileManager.default
                let déjà = NSDictionary(contentsOf: cible.appendingPathComponent("Contents/Info.plist"))?["CFBundleShortVersionString"] as? String
                // Une version plus récente est déjà là : c'est elle qu'on ouvre.
                if let déjà, MiseÀJour.suit(déjà, MiseÀJour.version), MiseÀJour.signéeParNous(cible) { return }
                let dossier = try fm.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: cible, create: true)
                defer { try? fm.removeItem(at: dossier) }
                let copie = dossier.appendingPathComponent("Vigyl.app", isDirectory: true)
                try fm.copyItem(at: ici, to: copie)
                guard MiseÀJour.signéeParNous(copie) else { throw MiseÀJour.Refus(texte: String(localized: "la copie n'a pas la bonne signature", comment: "Déménagement, raison d'un arrêt")) }
                // macOS a déjà laissé ouvrir cette copie. La marque « venu d'internet » la ferait tourner d'un dossier caché, hors
                // d'Applications, et tout serait à refaire.
                _ = try? await Commande.lance("/usr/bin/xattr", ["-dr", "com.apple.quarantine", copie.path])
                if fm.fileExists(atPath: cible.path) { try MiseÀJour.échange(copie, avec: cible) } else { try fm.moveItem(at: copie, to: cible) }
            }.value
            guard rouvre else { return nil }
            try MiseÀJour.rouvreAprèsLArrêt(cible)
            NSApplication.shared.terminate(nil)
            return nil
        } catch { return (error as? MiseÀJour.Refus)?.texte ?? error.localizedDescription }
    }
}

/// La carte, sur l'accueil et dans Réseau. Absente quand Vigyl est à sa place.
struct CarteDuDossierApplications: View {
    @State private var occupé = false
    @State private var raté: String?

    var body: some View {
        if Déménagement.nécessaire {
            HStack(alignment: .center, spacing: 14) {
                CarréTeinté(symbole: "folder", couleur: Thème.bleu, côté: 34)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Mets Vigyl dans le dossier Applications").font(.system(size: 14, weight: .semibold)).foregroundStyle(Thème.texte)
                    Text(raté.map { String(localized: "Ça n'a pas marché : \($0). Glisse Vigyl dans Applications toi-même, puis ouvre-le de là.", comment: "Déménagement ; la raison") }
                         ?? String(localized: "D'ici, macOS ne lui laisse pas voir le réseau, et il ne peut pas se mettre à jour.", comment: "Déménagement"))
                        .font(.system(size: 12.5)).foregroundStyle(raté == nil ? Thème.texteSecondaire : Thème.orange).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 12)
                Button("Déplacer et rouvrir") { occupé = true; raté = nil; Task { raté = await Déménagement.déplace(); occupé = false } }
                    .buttonStyle(.plein).disabled(occupé)
            }
            .padding(16).surfaceDeCarte()
        }
    }
}
