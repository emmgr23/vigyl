//  LienFichier.swift
//  Vigyl
//
//  Deux formes, une seule logique de révélation :
//  - `LienFichier`, une vue, pour les listes où le chemin est un champ à lui seul.
//  - `LiensFichiers.schéma`, pour le texte markdown du dossier d'incident, où les liens sont fabriqués
//    à la SOURCE par DossierIncident, avec le chemin exact. Jamais par détection de chemins dans du
//    texte : un chemin peut contenir des espaces et des parenthèses, une heuristique se tromperait.

import AppKit
import SwiftUI

nonisolated enum LiensFichiers {
    /// Le schéma d'URL interne. Il ne sort jamais de l'app : il est produit par Vigyl, consommé par Vigyl.
    static let schéma = "vigyl-fichier"

    /// Caractères laissés tels quels dans l'URL. Tout le reste est encodé, y compris les espaces et les
    /// parenthèses, qui casseraient la syntaxe d'un lien markdown.
    private static let autorisés = CharacterSet(charactersIn:
        "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~/")

    /// Un lien markdown vers un fichier. Le texte reste lisible, l'URL porte le chemin exact.
    static func markdown(texte: String, chemin: String) -> String {
        guard chemin.hasPrefix("/"), let encodé = chemin.addingPercentEncoding(withAllowedCharacters: autorisés) else {
            return texte
        }
        // Les crochets dans le texte casseraient le lien : ils deviennent des parenthèses.
        let sûr = texte.replacingOccurrences(of: "[", with: "(").replacingOccurrences(of: "]", with: ")")
        return "[\(sûr)](\(schéma)://\(encodé))"
    }

    /// Le chemin porté par une de nos URL, ou nil si l'URL vient d'ailleurs.
    static func chemin(de url: URL) -> String? {
        guard url.scheme == schéma else { return nil }
        let brut = url.path(percentEncoded: false)
        return brut.isEmpty ? nil : brut
    }
}

@MainActor
enum RévèleDansFinder {
    /// Révèle le fichier, sélectionné. S'il a disparu, ouvre le premier dossier parent qui existe encore :
    /// dans un dossier d'incident, un fichier absent est une information, pas une raison de ne rien faire.
    @discardableResult
    static func révèle(_ chemin: String) -> Bool {
        guard chemin.hasPrefix("/") else { return false }
        if FileManager.default.fileExists(atPath: chemin) {
            NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: chemin)])
            return true
        }
        var parent = (chemin as NSString).deletingLastPathComponent
        // 12 remontées : une profondeur qu'aucun chemin réel ne dépasse sans être une boucle.
        var garde = 0
        while parent.count > 1, garde < 12 {
            if FileManager.default.fileExists(atPath: parent) {
                NSWorkspace.shared.open(URL(fileURLWithPath: parent))
                return true
            }
            parent = (parent as NSString).deletingLastPathComponent
            garde += 1
        }
        return false
    }
}

/// Un chemin cliquable. Affiché raccourci avec ~, copiable, et il révèle le fichier au clic.
struct LienFichier: View {
    let chemin: String
    var texte: String?
    var police: Font = .caption2
    var couleur: Color = .secondary

    @State private var survolé = false

    private var affiché: String {
        texte ?? chemin.replacingOccurrences(of: NSHomeDirectory(), with: "~")
    }

    var body: some View {
        Button {
            RévèleDansFinder.révèle(chemin)
        } label: {
            Text(affiché)
                .font(police)
                .foregroundStyle(survolé ? Color.accentColor : couleur)
                .underline(survolé)
                .multilineTextAlignment(.leading)
        }
        .buttonStyle(.plain)
        .pointerStyle(.link)
        .onHover { survolé = $0 }
        .help("Afficher dans le Finder : \(chemin)")
        .accessibilityHint(String(localized: "Affiche le fichier dans le Finder", comment: "Texte de Vigyl"))
    }
}
