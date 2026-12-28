//  PastilleDAirDrop.swift
//  Vigyl
//
//  LE MÊME RÉGLAGE QUE LES INTERRUPTEURS D'APPLE. Réglages Système, Barre des menus, Live Activities écrit un oui ou non par
//  app dans les préférences de `liveactivitiesd` (compte de l'utilisateur, aucun mot de passe). AirDrop n'est pas dans
//  cette page, mais il passe par le même service. MESURÉ sur macOS 27.3.1 : réglage posé, un envoi reçu à 15:44:50, et
//  macOS a refusé la pastille 7 fois sur 7 ; les deux envois d'avant l'avaient eue. Pris en compte SANS relancer le
//  service : il tournait depuis 13:41.
//
//  LA VALEUR EST UN VRAI BOOLÉEN, comme celles d'Apple, jamais un nombre.
//
//  CE QUE ÇA COÛTE : la pastille porte Accepter et Refuser. Vigyl le dit à côté de l'interrupteur.

import Foundation

@Observable
final class PastilleDAirDrop {
    static let partagé = PastilleDAirDrop()
    private static let domaine = "com.apple.liveactivitiesd" as CFString, clé = "AppAuthorizationRecords" as CFString
    private static let app = "com.apple.Sharing.AirDropUI"

    private(set) var cachée = false
    /// macOS n'a pas gardé le changement : on le dit au lieu de montrer un interrupteur qui ment.
    private(set) var refusée = false

    private init() {}

    private static func liste() -> [String: Any] {
        CFPreferencesAppSynchronize(domaine)
        return CFPreferencesCopyAppValue(clé, domaine) as? [String: Any] ?? [:]
    }
    /// Relu à chaque ouverture de la page : une commande ou une mise à jour de macOS a pu le changer.
    func regarde() {
        #if DEBUG
        if MacFictif.actif { return }
        #endif
        cachée = Self.liste()[Self.app] as? Bool == false
    }

    /// Les autres lignes de la liste sont les choix faits dans Réglages Système : elles sont réécrites telles quelles.
    /// Remettre la pastille enlève la ligne, macOS retrouve son état d'origine.
    func cache(_ oui: Bool) {
        #if DEBUG
        if MacFictif.actif { cachée = oui; return }
        #endif
        var l = Self.liste()
        l[Self.app] = oui ? false : nil
        CFPreferencesSetAppValue(Self.clé, l as CFDictionary, Self.domaine)
        CFPreferencesAppSynchronize(Self.domaine)
        regarde()
        refusée = cachée != oui
    }
}
