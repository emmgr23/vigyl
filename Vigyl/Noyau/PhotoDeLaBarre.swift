//  PhotoDeLaBarre.swift
//  Vigyl
//
//  Rien d'autre ne la donne : sur macOS 27 toute la barre est une seule fenêtre, à MenuBarAgent ; les places que
//  chaque app garde (« NSStatusItem Preferred Position ») sont périmées et se contredisent ; et le dessin d'une
//  icône n'est lisible que sur l'écran (mesuré le 24 décembre 2026). Il faut donc l'enregistrement de l'écran.
//
//  C'EST UN DROIT LARGE, donc : jamais demandé tout seul, seulement au bouton ; une photo quand la page s'ouvre et
//  après un changement, jamais en boucle ; la bande de la barre seulement, et rien d'autre de l'écran ; gardée en
//  mémoire, jamais écrite ni envoyée. Sans ce droit, la barre dessinée reste là.

import AppKit
import ScreenCaptureKit

@MainActor @Observable final class PhotoDeLaBarre {
    static let partagé = PhotoDeLaBarre()

    private(set) var image: NSImage?
    private(set) var prise: Date?
    private(set) var voulue = UserDefaults.standard.bool(forKey: clé) { didSet { UserDefaults.standard.set(voulue, forKey: Self.clé) } }
    /// Demandée, mais macOS n'a pas (encore) donné le droit.
    var attendLeDroit: Bool { voulue && image == nil && !permise }
    private(set) var permise = CGPreflightScreenCaptureAccess()
    @ObservationIgnored var trace: (String) -> Void = { _ in }
    @ObservationIgnored private var tâche: Task<Void, Never>?
    private static let clé = "barreVraiePhoto"

    /// 1 400 points : la page fait 1 384 au plus.
    static let largeur: CGFloat = 1_400

    func demande(_ écran: NSScreen?) {
        voulue = true
        permise = CGPreflightScreenCaptureAccess() || CGRequestScreenCaptureAccess()
        prends(écran)
    }
    func revientAuDessin() {
        tâche?.cancel()
        voulue = false
        image = nil
    }

    /// `délai` : la barre glisse 0,7 s quand une icône arrive ou part (mesuré) ; la photo attend qu'elle soit posée.
    func prends(_ écran: NSScreen?, délai: Double = 0) {
        guard voulue else { return }
        permise = CGPreflightScreenCaptureAccess()
        guard permise, let écran = écran ?? NSScreen.main, let principal = NSScreen.screens.first else { return }
        // La hauteur de la barre : ce que l'écran réserve en haut. 0 : elle est cachée, il n'y a rien à prendre.
        let hauteur = max(écran.safeAreaInsets.top, écran.frame.maxY - écran.visibleFrame.maxY)
        guard hauteur > 10 else { return }
        let l = min(Self.largeur, écran.frame.width)
        // ScreenCaptureKit compte depuis le haut de l'écran principal, AppKit depuis le bas.
        let zone = CGRect(x: écran.frame.maxX - l, y: principal.frame.maxY - écran.frame.maxY, width: l, height: hauteur)
        tâche?.cancel()
        tâche = Task { [weak self] in
            do {
                try await Task.sleep(for: .seconds(délai))
                let c = SCScreenshotConfiguration()
                c.showsCursor = false
                let photo = try await SCScreenshotManager.captureScreenshot(rect: zone, configuration: c).sdrImage
                guard let self, let photo, self.voulue, !Task.isCancelled else { return }
                self.image = NSImage(cgImage: photo, size: zone.size)
                self.prise = Date()
            } catch is CancellationError {
            } catch { self?.trace(String(localized: "barre de menus : photo impossible (\(error.localizedDescription))", comment: "Texte de Vigyl : trace, constat ou notification")) }
        }
    }

#if DEBUG
    /// Pour les captures : une image donnée, sans rien demander ni rien garder.
    func montre(_ i: NSImage?) { (image, prise) = (i, i == nil ? nil : Date()) }
#endif
}
