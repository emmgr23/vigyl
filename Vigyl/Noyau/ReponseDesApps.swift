//  ReponseDesApps.swift
//  Vigyl
//
//  macOS n'offre AUCUNE fonction publique pour cela. Le « Ne répond pas » du Moniteur d'activité et
//  de « Forcer à quitter » vient de WindowServer, qui sait quelle app ne relève plus ses événements.
//  Les deux autres voies publiques ne conviennent pas : l'accessibilité (Vigyl ne la détient pas,
//  et ne la demandera pas pour ça) et un Apple Event envoyé à chaque app (macOS demanderait une
//  autorisation d'automatisation par application).
//
//  Vigyl lit donc la réponse de WindowServer par sa bibliothèque privée SkyLight, chargée à
//  l'exécution : si une fonction manque (macOS les renomme parfois, CGS puis SLS), `disponible` est
//  faux, la colonne ne s'affiche pas, et le log le dit. Rien n'est écrit, rien n'est envoyé : ce
//  sont deux lectures.
//
//  `hypothèse` tant que le banc n'a pas tourné (Outils/banc-app-figee.sh) : les noms
//  SLSMainConnectionID, SLSEventIsAppUnresponsive et GetProcessForPID existent sur macOS 27, et la
//  seconde rend vrai pour une app dont le fil principal est bloqué.

import ApplicationServices
import Darwin

nonisolated enum RéponseDesApps {
    private typealias Connexion = @convention(c) () -> Int32
    private typealias SansRéponse = @convention(c) (Int32, UnsafePointer<ProcessSerialNumber>) -> UInt8
    private typealias NuméroPourPid = @convention(c) (pid_t, UnsafeMutablePointer<ProcessSerialNumber>) -> Int32

    private struct Fonctions: @unchecked Sendable {
        let connexion: Connexion
        let sansRéponse: SansRéponse
        let numéro: NuméroPourPid
        let noms: String
    }

    private static let fonctions: Fonctions? = {
        guard let skylight = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY) else { return nil }
        // RTLD_DEFAULT vaut -2 sous macOS : GetProcessForPID vit dans HIServices, déjà chargé par AppKit.
        let partout = UnsafeMutableRawPointer(bitPattern: -2)
        let nomConnexion = dlsym(skylight, "SLSMainConnectionID") != nil ? "SLSMainConnectionID" : "CGSMainConnectionID"
        let nomRéponse = dlsym(skylight, "SLSEventIsAppUnresponsive") != nil ? "SLSEventIsAppUnresponsive" : "CGSEventIsAppUnresponsive"
        guard let c = dlsym(skylight, nomConnexion), let s = dlsym(skylight, nomRéponse),
              let p = dlsym(partout, "GetProcessForPID") else { return nil }
        return Fonctions(connexion: unsafeBitCast(c, to: Connexion.self),
                         sansRéponse: unsafeBitCast(s, to: SansRéponse.self),
                         numéro: unsafeBitCast(p, to: NuméroPourPid.self),
                         noms: "\(nomConnexion), \(nomRéponse), GetProcessForPID")
    }()

    static var disponible: Bool { fonctions != nil }
    /// Les fonctions trouvées, pour le log.
    static var description: String { fonctions?.noms ?? "aucune" }

    /// Les pids, parmi ceux donnés, que WindowServer dit sans réponse.
    static func sansRéponse(_ pids: [pid_t]) -> Set<pid_t> {
        guard let f = fonctions else { return [] }
        let connexion = f.connexion()
        var r: Set<pid_t> = []
        for pid in pids {
            var n = ProcessSerialNumber()
            guard f.numéro(pid, &n) == 0 else { continue }
            if f.sansRéponse(connexion, &n) != 0 { r.insert(pid) }
        }
        return r
    }
}
