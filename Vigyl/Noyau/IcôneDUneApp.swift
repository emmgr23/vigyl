//  IcôneDUneApp.swift
//  Vigyl

import AppKit
import UniformTypeIdentifiers

nonisolated enum IcôneDUneApp {
    /// En points et en pixels : 27 points à l'écran au plus, en double.
    private static let côté = 64

    static func cherche(_ chemin: String) -> CGImage? {
        if let i = deMacOS(chemin) { return i }
        var dehors = chemin
        // « Grande.app/Contents/Library/LoginItems/Petite.app » : on remonte d'app en app.
        while let r = (dehors as NSString).deletingLastPathComponent.range(of: ".app/", options: .backwards) ?? finParUneApp(dehors) {
            dehors = String((dehors as NSString).deletingLastPathComponent[..<r.lowerBound]) + ".app"
            if let i = deMacOS(dehors) { return i }
        }
        if let id = Bundle(path: chemin)?.bundleIdentifier {
            for u in NSWorkspace.shared.urlsForApplications(withBundleIdentifier: id) where u.path != chemin {
                if let i = deMacOS(u.path) { return i }
            }
        }
        // La plus lourde : une app garde aussi là les icônes, plus petites, de ses documents.
        let r = chemin + "/Contents/Resources"
        let images = ((try? FileManager.default.contentsOfDirectory(atPath: r)) ?? []).filter { $0.hasSuffix(".icns") }.map { r + "/" + $0 }
        func poids(_ p: String) -> Int { (try? FileManager.default.attributesOfItem(atPath: p)[.size] as? Int) ?? 0 }
        if let p = images.max(by: { poids($0) < poids($1) }), let i = NSImage(contentsOfFile: p) { return dessine { i.draw(in: $0) } }
        return lettres(chemin)
    }

    private static func finParUneApp(_ p: String) -> Range<String.Index>? {
        let d = (p as NSString).deletingLastPathComponent
        return d.hasSuffix(".app") ? d.index(d.endIndex, offsetBy: -4)..<d.endIndex : nil
    }

    /// L'icône que donne macOS, ou nil si c'est son carré vide. Comparée à l'image, pas à la fiche de l'app : une app pour iPad
    /// posée sur un Mac n'a pas la même fiche, et a bien une icône.
    private static func deMacOS(_ chemin: String) -> CGImage? {
        guard let i = dessine({ NSWorkspace.shared.icon(forFile: chemin).draw(in: $0) }) else { return nil }
        guard chemin.hasSuffix(".app"), let v = vide, let a = i.dataProvider?.data, let b = v.dataProvider?.data else { return i }
        return a == b ? nil : i
    }
    private static let vide: CGImage? = dessine { NSWorkspace.shared.icon(for: .applicationBundle).draw(in: $0) }

    private static func dessine(_ d: (NSRect) -> Void) -> CGImage? {
        guard let c = CGContext(data: nil, width: côté, height: côté, bitsPerComponent: 8, bytesPerRow: côté * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        let avant = NSGraphicsContext.current
        NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: false)
        defer { NSGraphicsContext.current = avant }
        d(NSRect(x: 0, y: 0, width: côté, height: côté))
        return c.makeImage()
    }

    /// Aux mesures d'une icône de macOS : 52 pixels sur 64, coins de 12.
    private static func lettres(_ chemin: String) -> CGImage? {
        let nom = IndexDesApps.nom(Bundle(path: chemin)?.infoDictionary ?? [:]) ?? ((chemin as NSString).lastPathComponent as NSString).deletingPathExtension
        return dessine { _ in
            let carré = NSBezierPath(roundedRect: NSRect(x: 6, y: 6, width: 52, height: 52), xRadius: 12, yRadius: 12)
            NSGradient(starting: NSColor(srgbRed: 0.47, green: 0.50, blue: 0.58, alpha: 1), ending: NSColor(srgbRed: 0.33, green: 0.36, blue: 0.43, alpha: 1))?.draw(in: carré, angle: -90)
            let t = NSAttributedString(string: String(nom.prefix(2)).capitalized, attributes: [.font: NSFont.systemFont(ofSize: 27, weight: .semibold), .foregroundColor: NSColor.white])
            t.draw(at: NSPoint(x: 32 - t.size().width / 2, y: 32 - t.size().height / 2))
        }
    }
}
