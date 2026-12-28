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
        let rappel: FSEventStreamCallback = { _, info, nombre, cheminsBruts, drapeauxVus, _ in
            guard let info, nombre > 0 else { return }
            let moi = Unmanaged<SurveillantFichiers>.fromOpaque(info).takeUnretainedValue()
            let tableau = Unmanaged<CFArray>.fromOpaque(cheminsBruts).takeUnretainedValue() as NSArray
            var chemins = tableau.compactMap { $0 as? String }
            // MustScanSubDirs : trop d'événements d'un coup, macOS ne donne plus que le DOSSIER. Le
            // fichier arrivé dedans était perdu. On relève alors ce qui y a bougé récemment.
            let àRelire = UInt32(kFSEventStreamEventFlagMustScanSubDirs)
            for i in 0..<min(nombre, tableau.count) where drapeauxVus[i] & àRelire != 0 {
                if let dossier = tableau[i] as? String { chemins += SurveillantFichiers.récents(dans: dossier) }
            }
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

    /// Les fichiers d'un dossier et de ses sous dossiers directs, modifiés depuis 2 minutes. 2 000 au
    /// plus : c'est un rattrapage, pas un inventaire. Sans suivre les liens.
    static func récents(dans dossier: String) -> [String] {
        let clés: Set<URLResourceKey> = [.contentModificationDateKey, .isDirectoryKey]
        guard let e = FileManager.default.enumerator(at: URL(fileURLWithPath: dossier), includingPropertiesForKeys: Array(clés),
                                                     options: [.skipsPackageDescendants]) else { return [] }
        let limite = Date().addingTimeInterval(-120)
        var trouvés: [String] = []
        var vus = 0
        for case let url as URL in e {
            vus += 1
            if vus > 20_000 || trouvés.count >= 2_000 { break }
            if e.level >= 2 { e.skipDescendants() }
            guard let v = try? url.resourceValues(forKeys: clés), let quand = v.contentModificationDate, quand >= limite else { continue }
            trouvés.append(url.path)
        }
        return trouvés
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
