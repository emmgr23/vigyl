//  ParcoursDuDisque.swift
//  Vigyl
//
//  Le même passage relève ce que la page montre : les sous dossiers, les gros fichiers, les paquets
//  (une photothèque de montage est UN document, pas mille fichiers) et ce qu'un projet sait refaire.

import Darwin
import Foundation

/// Un fichier ou un paquet retenu : la taille occupée, et la taille exacte pour chercher les doublons.
nonisolated struct FichierVu: Sendable, Hashable {
    let chemin: String
    /// Les blocs occupés sur le disque : zéro pour un fichier resté dans iCloud.
    let octets: UInt64
    let taille: Int64
    let écrit: Date
    var paquet = false
}

/// Un dossier que l'outil du projet refait : « node_modules » à côté d'un « package.json ».
nonisolated struct DossierDeProjet: Sendable, Hashable {
    enum Genre: String, Sendable, CaseIterable { case node = "node_modules", swift = ".build", cargo = "target", pods = "Pods", venv = ".venv", venvNu = "venv", next = ".next" }
    let chemin: String
    let genre: Genre
    var octets: UInt64
    var écrit: Date
    var projet: String { (chemin as NSString).deletingLastPathComponent }
}

nonisolated struct EnfantMesuré: Sendable, Hashable, Identifiable {
    let chemin: String
    var octets: UInt64
    var écrit: Date?
    var id: String { chemin }
    var nom: String { (chemin as NSString).lastPathComponent }
}

nonisolated struct Parcours: Sendable {
    var octets: UInt64 = 0
    var fichiers = 0
    var illisibles = 0
    var écrit: Date?
    var enfants: [EnfantMesuré] = []
    var gros: [FichierVu] = []
    var projets: [DossierDeProjet] = []
    var nonParcourus: [String] = []
    var interrompu = false

    /// 100 Mo : en dessous, un fichier ne se voit pas dans une liste de gigaoctets.
    static let seuilGros: UInt64 = 100 * 1_000_000
    /// Des documents faits d'un dossier : jetés ou gardés d'un bloc, jamais fichier par fichier.
    static let paquets: Set<String> = ["app", "fcpbundle", "imovielibrary", "tvlibrary", "musiclibrary", "aplibrary", "logicx", "band", "sparsebundle",
                                       "utm", "pvm", "vmwarevm", "vbox", "xcarchive", "rtfd", "pages", "key", "numbers", "theater", "dvdproj", "lrdata", "cocatalog"]
    /// La photothèque est protégée par macOS : la parcourir ferait au mieux une pluie de refus, au pire
    /// une demande d'autorisation. Elle est nommée, pas mesurée.
    static let protégés: Set<String> = ["photoslibrary"]

    static func lis(_ racine: String, retient: Bool = false) -> Parcours {
        var p = Parcours()
        guard let c = strdup(racine) else { return p }
        defer { free(c) }
        var racines: [UnsafeMutablePointer<CChar>?] = [c, nil]
        // PHYSICAL : aucun lien symbolique suivi. XDEV : jamais sur un autre disque. NOCHDIR : le dossier
        // courant est à toute l'app, un parcours ne le change pas.
        guard let f = fts_open(&racines, FTS_PHYSICAL | FTS_NOCHDIR | FTS_XDEV, nil) else { return p }
        defer { fts_close(f) }

        var enfant: EnfantMesuré?
        var bloc: (niveau: Int16, fichier: FichierVu?, projet: DossierDeProjet?, octets: UInt64, écrit: Date)?
        // Un fichier à plusieurs noms (pnpm, uv) n'occupe sa place qu'une fois.
        var liés = Set<UInt64>()
        var vus = 0
        while let e = fts_read(f) {
            vus += 1
            if vus & 4_095 == 0, Task.isCancelled { p.interrompu = true; break }
            let niveau = e.pointee.fts_level
            switch Int32(e.pointee.fts_info) {
            case FTS_D:
                guard niveau > 0 else { continue }
                let chemin = String(cString: e.pointee.fts_path)
                let nom = (chemin as NSString).lastPathComponent
                let ext = (nom as NSString).pathExtension.lowercased()
                if protégés.contains(ext) {
                    p.nonParcourus.append(chemin.replacingOccurrences(of: NSHomeDirectory(), with: "~"))
                    fts_set(f, e, FTS_SKIP)
                    continue
                }
                if niveau == 1 { enfant = EnfantMesuré(chemin: chemin, octets: 0) }
                guard retient, bloc == nil else { continue }
                if let g = DossierDeProjet.Genre(rawValue: nom), RèglesDeNettoyage.seRefait(chemin) {
                    bloc = (niveau, nil, DossierDeProjet(chemin: chemin, genre: g, octets: 0, écrit: .distantPast), 0, .distantPast)
                } else if paquets.contains(ext) {
                    bloc = (niveau, FichierVu(chemin: chemin, octets: 0, taille: 0, écrit: .distantPast, paquet: true), nil, 0, .distantPast)
                }
            case FTS_DP:
                if let b = bloc, b.niveau == niveau {
                    if var d = b.projet { d.octets = b.octets; d.écrit = b.écrit; p.projets.append(d) }
                    if let v = b.fichier, b.octets >= seuilGros { p.gros.append(FichierVu(chemin: v.chemin, octets: b.octets, taille: 0, écrit: b.écrit, paquet: true)) }
                    bloc = nil
                }
                if niveau == 1, let fini = enfant { p.enfants.append(fini); enfant = nil }
            case FTS_F:
                guard let s = e.pointee.fts_statp else { continue }
                p.fichiers += 1
                if s.pointee.st_nlink > 1, !liés.insert(s.pointee.st_ino).inserted { continue }
                let o = UInt64(max(0, s.pointee.st_blocks)) * 512
                let écrit = Date(timeIntervalSince1970: Double(s.pointee.st_mtimespec.tv_sec))
                p.octets += o
                if écrit > (p.écrit ?? .distantPast) { p.écrit = écrit }
                if enfant != nil {
                    enfant!.octets += o
                    if écrit > (enfant!.écrit ?? .distantPast) { enfant!.écrit = écrit }
                }
                if bloc != nil {
                    bloc!.octets += o
                    if écrit > bloc!.écrit { bloc!.écrit = écrit }
                    continue
                }
                guard o >= seuilGros else { continue }
                let v = FichierVu(chemin: String(cString: e.pointee.fts_path), octets: o, taille: Int64(s.pointee.st_size), écrit: écrit)
                if niveau == 1 { p.enfants.append(EnfantMesuré(chemin: v.chemin, octets: o, écrit: écrit)) }
                if retient { p.gros.append(v) }
            case FTS_DNR, FTS_ERR, FTS_NS:
                p.illisibles += 1
            default:
                continue
            }
        }
        p.enfants.sort { $0.octets > $1.octets }
        return p
    }
}
