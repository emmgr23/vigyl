//  SurveillantFichiers.swift
//  Vigyl
//
//  Enveloppe de FSEvents, partagée par Shield (capteur 4) et le capteur 2.
//  Elle ne décide rien : elle rend les chemins touchés, coalescés par le système,
//  et c'est le capteur qui rescanne et compare.

import Foundation
import CoreServices

nonisolated final class SurveillantFichiers: @unchecked Sendable {
    private var flux: FSEventStreamRef?
    private let file = DispatchQueue(label: "com.emm.Vigyl.fsevents", qos: .utility)
    let gestionnaire: @Sendable ([String]) -> Void
    let chemins: [String]
    let exclusions: [String]

    /// Latence de coalescence FSEvents. 0,5 s : une écriture de plist et sa fermeture arrivent
    /// en un seul lot, et une demi seconde ne change rien pour une persistance qu'on ne peut pas
    /// empêcher, seulement défaire (D23).
    static let latence: CFTimeInterval = 0.5

    /// exclusions : huit chemins au plus, c'est la limite de FSEventStreamSetExclusionPaths.
    init(chemins: [String], exclusions: [String] = [], gestionnaire: @escaping @Sendable ([String]) -> Void) {
        self.chemins = chemins
        self.exclusions = Array(exclusions.prefix(8))
        self.gestionnaire = gestionnaire
    }

    enum Erreur: Error { case création, démarrage }

    func démarre() throws {
        var contexte = FSEventStreamContext(
            version: 0,
            info: Unmanaged.passUnretained(self).toOpaque(),
            retain: nil, release: nil, copyDescription: nil
        )
        let rappel: FSEventStreamCallback = { _, info, nombre, cheminsBruts, _, _ in
            guard let info, nombre > 0 else { return }
            let moi = Unmanaged<SurveillantFichiers>.fromOpaque(info).takeUnretainedValue()
            let tableau = Unmanaged<CFArray>.fromOpaque(cheminsBruts).takeUnretainedValue() as NSArray
            let chemins = tableau.compactMap { $0 as? String }
            moi.gestionnaire(chemins)
        }
        let drapeaux = FSEventStreamCreateFlags(kFSEventStreamCreateFlagFileEvents | kFSEventStreamCreateFlagUseCFTypes | kFSEventStreamCreateFlagNoDefer)
        guard let f = FSEventStreamCreate(nil, rappel, &contexte, chemins as CFArray,
                                          FSEventStreamEventId(kFSEventStreamEventIdSinceNow), Self.latence, drapeaux) else {
            throw Erreur.création
        }
        if !exclusions.isEmpty { FSEventStreamSetExclusionPaths(f, exclusions as CFArray) }
        FSEventStreamSetDispatchQueue(f, file)
        guard FSEventStreamStart(f) else {
            FSEventStreamInvalidate(f)
            FSEventStreamRelease(f)
            throw Erreur.démarrage
        }
        flux = f
    }

    func arrête() {
        guard let f = flux else { return }
        FSEventStreamStop(f)
        FSEventStreamInvalidate(f)
        FSEventStreamRelease(f)
        flux = nil
    }

    deinit { arrête() }
}
