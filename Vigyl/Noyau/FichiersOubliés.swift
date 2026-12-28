//  FichiersOubliés.swift
//  Vigyl
//
//  RIEN DE TOUT ÇA N'EST COCHÉ D'AVANCE, et un fichier à lui n'est jamais « tu peux l'effacer » : Vigyl
//  sait depuis quand il dort, pas s'il y tient.

import Darwin
import Foundation
import UniformTypeIdentifiers

nonisolated extension AnalyseDeNettoyage {
    @concurrent
    static func personnels(_ mesures: [MesureMénage], déjà: Set<String>, progrès: @escaping @MainActor @Sendable (String) -> Void) async -> (éléments: [ÉlémentANettoyer], sensibles: Int) {
        let maison = NSHomeDirectory()
        let utilisés = FichiersOuverts.lis(sous: maison)
        var éléments: [ÉlémentANettoyer] = []
        var sensibles = 0

        func pose(_ c: ÉlémentANettoyer.Catégorie, _ titre: String, _ avis: AvisDeNettoyage, _ raison: String, _ chemin: String, _ octets: UInt64, date: Date?, repère: ÉlémentANettoyer.Repère, jumeau: String? = nil) {
            let p = utilisés.utilisateur(de: chemin)
            éléments.append(ÉlémentANettoyer(
                catégorie: c, titre: titre,
                raison: p.map { String(localized: "\($0) a un fichier ouvert dedans : quitte-le, puis relance l'analyse.", comment: "Nettoyage, raison d'une ligne ; l'argument est un programme") } ?? raison,
                chemins: [CheminMesuré(chemin: chemin, octets: octets)], dernièreÉcriture: date, cochéDAvance: false,
                bloqué: p.map { String(localized: "\($0) s'en sert en ce moment", comment: "Nettoyage, case éteinte ; l'argument est un programme") },
                avis: p == nil ? avis : .pasMaintenant, repère: repère, jumeau: jumeau))
        }

        // MARK: Ce que les projets refont
        for d in mesures.flatMap(\.projets) where d.octets >= tailleMinimale && !déjà.contains(d.chemin) {
            guard RèglesDeNettoyage.jetablePersonnel(d.chemin, maison: maison, estDossier: true) else { continue }
            let projet = (d.projet as NSString).lastPathComponent
            let (avis, raison) = RèglesDeNettoyage.raisonDuProjet(d)
            pose(.projets, String(localized: "\(d.genre.rawValue) de \(projet)", comment: "Nettoyage, titre d'une ligne : un dossier refait par un outil, puis le nom du projet"), avis, raison, d.chemin, d.octets, date: d.écrit, repère: .écriture)
        }

        // MARK: Les gros fichiers
        struct Candidat { let vu: FichierVu; let date: Date; let repère: ÉlémentANettoyer.Repère; let ouvert: Date? }
        var candidats: [Candidat] = []
        for v in mesures.flatMap(\.gros) where !déjà.contains(v.chemin) {
            if Task.isCancelled { return ([], 0) }
            guard RèglesDeNettoyage.jetablePersonnel(v.chemin, maison: maison, estDossier: v.paquet) else {
                if RèglesDeNettoyage.cheminSensible(v.chemin, maison: maison) { sensibles += 1 }
                continue
            }
            let ouvert = dernièreOuverture(v.chemin)
            let arrivé = (try? URL(fileURLWithPath: v.chemin).resourceValues(forKeys: [.addedToDirectoryDateKey]))?.addedToDirectoryDate
            let (date, repère) = [(ouvert, ÉlémentANettoyer.Repère.ouverture), (v.écrit, .écriture), (arrivé, .arrivée)]
                .compactMap { d, r in d.map { ($0, r) } }.max { $0.0 < $1.0 } ?? (v.écrit, .écriture)
            candidats.append(Candidat(vu: v, date: date, repère: repère, ouvert: ouvert))
        }

        // MARK: Les doublons
        var copies = Set<String>()
        var clones = Set<String>()
        let groupes = Dictionary(grouping: candidats.filter { !$0.vu.paquet && $0.vu.taille > 0 }, by: \.vu.taille).values.filter { $0.count > 1 }
        for g in groupes {
            var gardés: [Candidat] = []
            for c in g.sorted(by: { ($0.ouvert ?? .distantPast, $1.vu.chemin.count) > ($1.ouvert ?? .distantPast, $0.vu.chemin.count) }) {
                if Task.isCancelled { return ([], 0) }
                await progrès(c.vu.chemin.replacingOccurrences(of: maison, with: "~"))
                guard let original = gardés.first(where: { mêmeContenu($0.vu.chemin, c.vu.chemin) }) else { gardés.append(c); continue }
                // UN CLONE N'OCCUPE RIEN : « Dupliquer » dans le Finder partage les mêmes blocs du disque.
                // Le jeter ne rendrait pas un octet : il n'est pas montré du tout.
                if let bloc = premierBloc(c.vu.chemin), bloc == premierBloc(original.vu.chemin) { clones.insert(c.vu.chemin); continue }
                copies.insert(c.vu.chemin)
                pose(.doublons, (c.vu.chemin as NSString).lastPathComponent, .àRegarder,
                     String(localized: "Le même fichier, octet pour octet, est aussi ici : \(original.vu.chemin.replacingOccurrences(of: maison, with: "~")).", comment: "Nettoyage, raison d'une ligne ; un chemin"),
                     c.vu.chemin, c.vu.octets, date: c.date, repère: c.repère, jumeau: original.vu.chemin)
            }
        }
        for c in candidats where !copies.contains(c.vu.chemin) && !clones.contains(c.vu.chemin) {
            pose(.gros, (c.vu.chemin as NSString).lastPathComponent, .àRegarder, nature(c.vu), c.vu.chemin, c.vu.octets, date: c.date, repère: c.repère)
        }
        return (éléments.sorted { $0.octets > $1.octets }, sensibles)
    }

    /// Ce qu'est un gros fichier, en un ou deux mots, d'après son extension.
    private static func nature(_ v: FichierVu) -> String {
        let e = (v.chemin as NSString).pathExtension.lowercased()
        if ContenuPersonnel.modèles.contains(e) { return String(localized: "Modèle d'IA", comment: "Nettoyage, nature d'un gros fichier") }
        if e == "app" { return String(localized: "App hors du dossier Applications", comment: "Nettoyage, nature d'un gros fichier") }
        if e == "xcarchive" { return String(localized: "Archive d'Xcode : garde celles des versions distribuées", comment: "Nettoyage, nature d'un gros fichier") }
        if ["utm", "pvm", "vmwarevm", "vbox", "qcow2", "vmdk", "vdi"].contains(e) { return String(localized: "Machine virtuelle", comment: "Nettoyage, nature d'un gros fichier") }
        guard let t = UTType(filenameExtension: e) else { return String(localized: "Fichier", comment: "Nettoyage, nature d'un gros fichier") }
        // Le type précis avant le général : une image disque est aussi une archive pour macOS.
        if t.conforms(to: .diskImage) || ["dmg", "iso", "ipsw"].contains(e) { return String(localized: "Image disque", comment: "Nettoyage, nature d'un gros fichier") }
        if t.conforms(to: .audiovisualContent) { return t.conforms(to: .audio) ? String(localized: "Son", comment: "Nettoyage, nature d'un gros fichier") : String(localized: "Vidéo", comment: "Nettoyage, nature d'un gros fichier") }
        if t.conforms(to: .image) { return String(localized: "Image", comment: "Nettoyage, nature d'un gros fichier") }
        if t.conforms(to: .archive) || ["rar", "7z", "xz", "zst"].contains(e) { return String(localized: "Archive", comment: "Nettoyage, nature d'un gros fichier") }
        return String(localized: "Fichier", comment: "Nettoyage, nature d'un gros fichier")
    }

    // MARK: Comparer deux fichiers

    /// 4 Mo par lecture : assez pour que le disque travaille à plein débit, assez peu pour la mémoire.
    private static let morceau = 4 * 1_048_576

    /// Vrai si les deux fichiers sont identiques du premier au dernier octet. Trois endroits d'abord (début,
    /// milieu, fin) : deux fichiers différents de même taille se séparent là, sans lire le reste.
    static func mêmeContenu(_ a: String, _ b: String) -> Bool {
        let fa = open(a, O_RDONLY), fb = open(b, O_RDONLY)
        defer { if fa >= 0 { close(fa) }; if fb >= 0 { close(fb) } }
        guard fa >= 0, fb >= 0 else { return false }
        // Hors du cache de macOS : comparer 20 Go ne doit pas en chasser les fichiers des autres apps.
        _ = fcntl(fa, F_NOCACHE, 1); _ = fcntl(fb, F_NOCACHE, 1)
        var sa = stat(), sb = stat()
        guard fstat(fa, &sa) == 0, fstat(fb, &sb) == 0, sa.st_size == sb.st_size, sa.st_size > 0 else { return false }
        if sa.st_ino == sb.st_ino, sa.st_dev == sb.st_dev { return false }
        let ma = UnsafeMutableRawPointer.allocate(byteCount: morceau, alignment: 16_384), mb = UnsafeMutableRawPointer.allocate(byteCount: morceau, alignment: 16_384)
        defer { ma.deallocate(); mb.deallocate() }
        func pareil(_ o: off_t) -> Bool {
            let la = pread(fa, ma, morceau, o), lb = pread(fb, mb, morceau, o)
            return la > 0 && la == lb && memcmp(ma, mb, la) == 0
        }
        let pages = off_t(morceau)
        for o in [0, sa.st_size / 2 / pages * pages, (sa.st_size - 1) / pages * pages] where !pareil(o) { return false }
        var o: off_t = 0
        while o < sa.st_size {
            if Task.isCancelled || !pareil(o) { return false }
            o += pages
        }
        return true
    }

    /// Où commence le fichier sur le disque. Deux clones APFS commencent au même endroit.
    private static func premierBloc(_ chemin: String) -> off_t? {
        let f = open(chemin, O_RDONLY)
        guard f >= 0 else { return nil }
        defer { close(f) }
        var l = log2phys()
        l.l2p_contigbytes = 4_096
        l.l2p_devoffset = 0
        guard withUnsafeMutablePointer(to: &l, { fcntl(f, F_LOG2PHYS_EXT, UnsafeMutableRawPointer($0)) }) != -1 else { return nil }
        return l.l2p_devoffset
    }
}
