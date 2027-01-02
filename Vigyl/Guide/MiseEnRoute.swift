//  MiseEnRoute.swift
//  Vigyl
//
//  LES QUATRE CHOSES QUE VIGYL DEMANDE À macOS, chacune avec ce qu'elle permet et son bouton. Audit du premier lancement,
//  29 décembre 2026 : les fenêtres de macOS s'ouvraient sans un mot d'explication, et rien ne disait que Vigyl ne se rouvre pas
//  après un redémarrage.
//
//  Une seule liste, à trois endroits : l'écran de bienvenue, la carte de l'accueil tant qu'il en manque, et Réglages.

import Observation
import ServiceManagement
import SwiftUI
import UserNotifications

/// OUVRIR VIGYL AVEC LE MAC. L'état est celui de macOS, relu et jamais gardé par Vigyl : on peut l'éteindre dans Réglages Système.
@MainActor @Observable final class OuvertureAvecLeMac {
    static let partagé = OuvertureAvecLeMac()
    private(set) var état = SMAppService.mainApp.status
    private(set) var échec: String?
    var allumée: Bool { état == .enabled }

    func relis() { let n = SMAppService.mainApp.status; if n != état { état = n } }

    func règle(_ oui: Bool, _ vigie: Vigie) {
        échec = nil
        do {
            if oui { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            échec = error.localizedDescription
        }
        relis()
        vigie.trace("vigyl", String(localized: "ouverture avec le Mac : \(état.rawValue) (1 : allumée)", comment: "Texte de Vigyl : trace, constat ou notification") + (échec.map { ", " + $0 } ?? ""))
        // macOS garde un refus de l'utilisateur : lui seul peut le lever, dans sa page.
        if oui, état == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
    }
}

@MainActor @Observable final class MiseEnRoute {
    static let partagé = MiseEnRoute()

    enum Demande: String, CaseIterable, Identifiable {
        case ouverture, notifications, disque, réseau
        var id: String { rawValue }
        var symbole: String {
            switch self {
            case .ouverture: "power"
            case .notifications: "bell"
            case .disque: "internaldrive"
            case .réseau: "network"
            }
        }
        var titre: String {
            switch self {
            case .ouverture: String(localized: "Ouvrir Vigyl avec ton Mac", comment: "Mise en route")
            case .notifications: String(localized: "T'envoyer des notifications", comment: "Mise en route")
            case .disque: String(localized: "Accès complet au disque", comment: "Mise en route")
            case .réseau: String(localized: "Filtre réseau", comment: "Mise en route")
            }
        }
        var raison: String {
            switch self {
            case .ouverture: String(localized: "Sinon, plus rien n'est surveillé après un redémarrage.", comment: "Mise en route")
            case .notifications: String(localized: "Pour te prévenir quand sa fenêtre est fermée.", comment: "Mise en route")
            case .disque where !PagesMontrées.partagé.crypto: String(localized: "Pour ranger tes icônes et mesurer tout ton disque. macOS te demandera de rouvrir Vigyl.", comment: "Mise en route")
            case .disque: String(localized: "Pour ranger tes icônes, vérifier tes extensions de portefeuille et mesurer tout ton disque. macOS te demandera de rouvrir Vigyl.", comment: "Mise en route")
            case .réseau: String(localized: "Pour voir et couper les connexions. macOS pose deux questions.", comment: "Mise en route")
            }
        }
    }

    private(set) var accèsAuDisque = false
    private(set) var notifications = UNAuthorizationStatus.notDetermined
    /// Pour les captures : ce qui est fait, sans rien demander au Mac.
    var essai: Set<Demande>?

    func relis() async {
        OuvertureAvecLeMac.partagé.relis()
        let d = await Task.detached(priority: .userInitiated) { AnalyseDeNettoyage.accèsCompletAuDisque() }.value
        if d != accèsAuDisque { accèsAuDisque = d }
        let n = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        if n != notifications { notifications = n }
    }

    func faite(_ d: Demande, _ vigie: Vigie) -> Bool {
        if let essai { return essai.contains(d) }
        return switch d {
        case .ouverture: OuvertureAvecLeMac.partagé.allumée
        case .notifications: notifications == .authorized || notifications == .provisional
        case .disque: accèsAuDisque
        case .réseau: vigie.étapeNarc == .filtreConfiguré
        }
    }
    func manquantes(_ vigie: Vigie) -> [Demande] { Demande.allCases.filter { !faite($0, vigie) } }

    /// Le mot du bouton : il dit ce qui va s'ouvrir.
    func bouton(_ d: Demande, _ vigie: Vigie) -> String {
        switch d {
        case .ouverture: String(localized: "Allumer", comment: "Réseau, bouton")
        case .notifications: notifications == .denied ? String(localized: "Ouvrir Réglages Système", comment: "Bouton") : String(localized: "Autoriser", comment: "Mise en route, bouton")
        case .disque: String(localized: "Ouvrir Réglages Système", comment: "Bouton")
        case .réseau: extensionPrête(vigie) ? String(localized: "Allumer", comment: "Réseau, bouton") : String(localized: "Charger", comment: "Réseau, bouton")
        }
    }
    private func extensionPrête(_ v: Vigie) -> Bool { v.étapeNarc == .activée || v.versionsNarc.installée != nil }

    func demande(_ d: Demande, _ vigie: Vigie) {
        switch d {
        case .ouverture: OuvertureAvecLeMac.partagé.règle(true, vigie)
        case .notifications:
            if notifications == .denied { if let u = vigie.lienNotifications { NSWorkspace.shared.open(u) } }
            else { Task { await vigie.demandeAutorisationNotifications(parTonClic: true); await relis() } }
        case .disque:
            if let u = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles") { NSWorkspace.shared.open(u) }
        case .réseau:
            if extensionPrête(vigie) { Task { await vigie.configureNarc() } } else { vigie.activeNarc() }
        }
    }
}

/// Les lignes, une par demande. `seulementCeQuiManque` pour l'accueil : ce qui est fait n'y prend pas de place.
struct ListeDeMiseEnRoute: View {
    @Environment(Vigie.self) private var vigie
    var seulementCeQuiManque = false
    /// Dans Réglages, l'ouverture est sur la page Général et le reste sur la page Autorisations.
    var demandes = MiseEnRoute.Demande.allCases
    private var m: MiseEnRoute { .partagé }

    var body: some View {
        let l = seulementCeQuiManque ? m.manquantes(vigie) : demandes
        VStack(spacing: 0) {
            ForEach(Array(l.enumerated()), id: \.element) { i, d in
                if i > 0 { LiseréDeLigne(retrait: 60) }
                ligne(d)
            }
        }
        .task { await m.relis() }
        // De retour de Réglages Système : la coche arrive sans rien demander.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in Task { await m.relis() } }
    }

    private func ligne(_ d: MiseEnRoute.Demande) -> some View {
        let faite = m.faite(d, vigie)
        let bloquée = d == .réseau && !Narc.dansApplications && m.essai == nil
        return HStack(alignment: .center, spacing: 14) {
            CarréTeinté(symbole: d.symbole, couleur: faite ? Thème.vert : Thème.texteSecondaire, côté: 32)
            VStack(alignment: .leading, spacing: 3) {
                Text(d.titre).font(.system(size: 14, weight: .semibold)).foregroundStyle(Thème.texte)
                Text(bloquée ? String(localized: "Mets d'abord Vigyl dans le dossier Applications.", comment: "Mise en route")
                     : d == .ouverture ? (OuvertureAvecLeMac.partagé.échec.map { String(localized: "macOS a refusé : \($0)", comment: "Mise en route") } ?? d.raison) : d.raison)
                    .font(.system(size: 12.5)).foregroundStyle(Thème.texteSecondaire).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 12)
            if d == .ouverture, faite, !seulementCeQuiManque {
                // Seul réglage que Vigyl peut aussi éteindre lui même.
                Toggle(isOn: Binding(get: { true }, set: { OuvertureAvecLeMac.partagé.règle($0, vigie) })) { Text(d.titre) }.toggleStyle(.switch).controlSize(.small).labelsHidden()
            } else if faite {
                Label("Fait", systemImage: "checkmark").font(.system(size: 13, weight: .medium)).foregroundStyle(Thème.vert)
            } else {
                Button(m.bouton(d, vigie)) { m.demande(d, vigie) }.buttonStyle(.neutrePetit).fixedSize().disabled(bloquée)
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .accessibilityElement(children: .contain)
    }
}

/// SUR L'ACCUEIL, TANT QU'IL MANQUE QUELQUE CHOSE. La croix la range pour de bon ; la liste reste dans Réglages.
struct CarteDeMiseEnRoute: View {
    @Environment(Vigie.self) private var vigie
    @AppStorage("miseEnRoute.rangée") private var rangée = false
    private var m: MiseEnRoute { .partagé }
    @State private var lue = false

    var body: some View {
        let manque = m.manquantes(vigie)
        Group {
            if !rangée || m.essai != nil, lue || m.essai != nil, !manque.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 10) {
                        Text("Finir de régler Vigyl").font(.system(size: 15, weight: .semibold)).foregroundStyle(Thème.texte)
                        Text("\(MiseEnRoute.Demande.allCases.count - manque.count) sur \(MiseEnRoute.Demande.allCases.count)").font(.system(size: 13).monospacedDigit()).foregroundStyle(Thème.texteTertiaire)
                        Spacer()
                        Button { withAnimation(.snappy(duration: 0.25)) { rangée = true } } label: {
                            Image(systemName: "xmark").font(.system(size: 11, weight: .semibold)).foregroundStyle(Thème.texteTertiaire).frame(width: 26, height: 26).contentShape(.rect)
                        }
                        .buttonStyle(.plain).help(Text("Ranger cette carte. Tout reste dans Réglages.")).accessibilityLabel(Text("Ranger cette carte. Tout reste dans Réglages."))
                    }
                    .padding(.leading, 16).padding(.trailing, 10).padding(.top, 12).padding(.bottom, 2)
                    ListeDeMiseEnRoute(seulementCeQuiManque: true)
                }
                .surfaceDeCarte()
            }
        }
        // Rien avant la première lecture : la carte ne clignote pas au lancement chez quelqu'un qui a tout fait.
        .task { await m.relis(); lue = true }
    }
}
