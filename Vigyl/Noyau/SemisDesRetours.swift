//  SemisDesRetours.swift
//  Vigyl

import CloudKit
import Foundation

@MainActor enum SemisDesRetours {
    private static let clé = "retoursSemis.1"

    static let idées: [(clé: String, titre: String, détail: String, statut: StatutDeDemande, réponse: String, version: String)] = [
        ("premier-lancement", "A guided first launch", "A short tour the first time you open Vigyl: what each page does, and which permissions are useful.", .idée, "Planned.", ""),
        ("gros-envoi", "An alert when an app sends a lot of data", "Tell me when an app uploads far more than usual.", .idée, "Planned.", ""),
        ("garde-crypto", "Crypto Guard", "Watch wallet apps, wallet extensions and copied addresses, and warn me when something changes.", .enCours, "You can already try it. It is still an experiment.", ""),
        ("mise-a-jour", "Update Vigyl from the app", "Install the new version without going to GitHub.", .faite, "Click Update when a new version is out, or right click the eye.", "1.0"),
        ("desinstaller", "Uninstall several apps at once", "Remove apps with the files they leave behind.", .faite, "In Cleanup. You see every file first, and everything goes to the Trash.", "1.0"),
        ("accessoires", "Battery of AirPods, iPhone, iPad and Apple Watch", "See them in the menu bar, next to the battery of the Mac.", .faite, "In Menu Bar, with the Accessories widget.", "1.0"),
        ("icones", "Hide menu bar icons", "Put the icons you do not need behind the eye.", .faite, "In Menu Bar.", "1.0"),
        ("ia-qui-agit", "Let the AI block or delete on its own", "The assistant could act without asking me.", .refusée, "No. The AI explains, you decide. It can never block or remove anything.", ""),
    ]
    static let problèmes: [(clé: String, titre: String, texte: String, état: ÉtatDeSignalement, version: String)] = [
        ("iphone-cable", "The iPhone battery is missing until you plug it in once", "Your Mac must know your iPhone before Vigyl can read its battery, and the battery of its Apple Watch, over Wi-Fi. Connect the iPhone with a cable once, then unplug it.", .ouvert, ""),
        ("autre-gestionnaire", "Menu bar icons do not hide while another menu bar manager is open", "Two apps cannot arrange the icons at the same time. Quit the other one: Vigyl shows a button for that in Menu Bar.", .ouvert, ""),
        ("deux-panneaux", "A click on a widget also opened the eye panel", "When the widgets were grouped with the eye, one click could open two panels.", .corrigé, "1.0"),
        ("montre", "Apple Watch missing from Accessories", "The iPhone was found, but not its Apple Watch.", .corrigé, "1.0"),
    ]

    /// Vrai si quelque chose vient d'être publié : l'appelant relit alors.
    static func publie(trace: (String) -> Void) async -> Bool {
        guard CompteDesRetours.partagé.officiel, !Nuage.garde.bool(forKey: clé) else { return false }
        var fiches: [CKRecord] = []
        for i in idées {
            let nom = "demande-vigyl-\(i.clé)"
            let r = CKRecord(recordType: "Demande", recordID: .init(recordName: nom))
            r["titre"] = i.titre; r["detail"] = i.détail; r["auteur"] = CompteDesRetours.nomOfficiel; r["langue"] = "en"
            let s = CKRecord(recordType: "Suite", recordID: .init(recordName: "suite-\(nom)"))
            s["demande"] = nom; s["statut"] = i.statut.rawValue; s["reponse"] = i.réponse; s["version"] = i.version; s["fusion"] = ""; s["epingle"] = 0
            fiches += [r, s]
        }
        for p in problèmes {
            let r = CKRecord(recordType: "Connu", recordID: .init(recordName: "connu-vigyl-\(p.clé)"))
            r["titre"] = p.titre; r["texte"] = p.texte; r["etat"] = p.état.rawValue; r["corrige"] = p.version
            fiches.append(r)
        }
        do {
            let lues = try await Nuage.base.records(for: fiches.map(\.recordID), desiredKeys: [])
            let manquent = fiches.filter { f in if case .success? = lues[f.recordID] { false } else { true } }
            if !manquent.isEmpty { _ = try await Nuage.écris(manquent, si: .ifServerRecordUnchanged) }
            Nuage.garde.set(true, forKey: clé)
            trace(String(localized: "exemples publiés : \(manquent.count) fiches, \(fiches.count - manquent.count) déjà là", comment: "Texte de Vigyl : trace, constat ou notification"))
            return !manquent.isEmpty
        } catch {
            trace(String(localized: "ÉCHEC des exemples, \(Nuage.décris(error))", comment: "Texte de Vigyl : trace, constat ou notification"))
            return false
        }
    }
}
