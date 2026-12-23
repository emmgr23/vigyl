//  PressePapiersDeVigyl.swift
//  Vigyl
//
//  Le changeCount est un compteur que macOS augmente à chaque écriture, quel qu'en soit l'auteur.
//  Celui qui suit l'écriture de Vigyl est retenu ; le capteur ne saute QUE ce numéro là. Un autre
//  programme qui écrirait juste après change le compteur, et sa copie reste analysée.

import AppKit

@MainActor
enum PressePapiersDeVigyl {
    /// Le changeCount lu juste après la dernière écriture de Vigyl.
    private(set) static var dernièreÉcriture: Int?

    /// Écrit un texte et retient le numéro de l'écriture. Rend faux si macOS a refusé.
    @discardableResult
    static func écris(_ texte: String) -> Bool {
        let presse = NSPasteboard.general
        presse.clearContents()
        guard presse.setString(texte, forType: .string) else { return false }
        dernièreÉcriture = presse.changeCount
        return true
    }

    /// Vide le presse papiers et retient le numéro : le capteur 1 ne prend pas ce vidage pour une
    /// copie. Seul usage : une adresse remplacée par un voleur (D106), pour qu'elle ne soit pas collée.
    @discardableResult
    static func vide() -> Bool {
        let presse = NSPasteboard.general
        presse.clearContents()
        dernièreÉcriture = presse.changeCount
        return presse.string(forType: .string) == nil
    }
}
