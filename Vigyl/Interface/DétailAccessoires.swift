//  DétailAccessoires.swift
//  Vigyl

import SwiftUI

struct DétailAccessoires: View {
    @Environment(Widgets.self) private var widgets
    private var a: Accessoires { .partagé }
    @State private var survolé: String?

    var body: some View {
        if let s = a.sansFil { sansCâble(s) }
        if let p = a.principal {
            enGrand(p)
            let autres = a.montrés.filter { $0.id != p.id }
            if !autres.isEmpty {
                VStack(spacing: 0) {
                    ForEach(autres) { x in
                        ligne(x)
                        if x.id != autres.last?.id { LiseréDeLigne(retrait: 44) }
                    }
                }
                .padding(.vertical, 2)
                .background(Color.primary.opacity(0.045), in: .rect(cornerRadius: 12, style: .continuous))
            }
        } else if let premier = a.montrés.first {
            enGrand(premier)
        } else {
            Text("Aucun accessoire vu pour l'instant. Une souris, un clavier ou des écouteurs Bluetooth apparaissent ici dès que macOS connaît leur batterie.")
                .font(.system(size: 12.5)).foregroundStyle(Thème.texteSecondaire).fixedSize(horizontal: false, vertical: true)
        }
    }

    /// Proposé tant que l'appareil est branché, et une seule fois : après, il se lit tout seul.
    private func sansCâble(_ s: MobilesApple.SansFil) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(String(localized: "\(s.nom) est branché. Le lire aussi sans le câble ?", comment: "Accessoires ; un nom d'appareil")).font(.system(size: 12.5, weight: .medium)).foregroundStyle(Thème.texte).fixedSize(horizontal: false, vertical: true)
            Text("Vigyl coche « Afficher cet appareil en Wi-Fi », comme dans le Finder.").font(.system(size: 11.5)).foregroundStyle(Thème.texteTertiaire).fixedSize(horizontal: false, vertical: true)
            Button("Lire par le Wi-Fi") { MobilesApple.partagé.liSansCâble(s) }.buttonStyle(.plein).padding(.top, 2)
        }
        .padding(12).frame(maxWidth: .infinity, alignment: .leading)
        .background(Thème.bleu.opacity(0.10), in: .rect(cornerRadius: 12, style: .continuous))
    }

    static func couleur(_ x: Accessoire) -> Color { x.enCharge ? Thème.vert : x.pourCent <= 10 ? Thème.rouge : x.pourCent <= 20 ? Thème.orange : Thème.vert }

    private func précision(_ x: Accessoire, enGrand: Bool = false) -> String? {
        // Le côté sur la deuxième ligne : après le nom, « Prénom's AirPods Pro 3, left » se coupait au milieu.
        let côté = x.côté.map { $0 == .gauche ? String(localized: "gauche", comment: "Accessoires, l'oreillette gauche") : String(localized: "droite", comment: "Accessoires, l'oreillette droite") }
        if !a.estLà(x) { return (côté.map { $0 + ", " } ?? "") + String(localized: "vu \(x.vu.formatted(.relative(presentation: .named).locale(Langue.locale)))", comment: "Accessoires ; un moment, comme il y a 2 heures") }
        var l = [côté].compactMap { $0 }
        // Sur une ligne, un éclair à côté du chiffre suffit.
        if x.enCharge, enGrand { l.append(String(localized: "en charge", comment: "Accessoires")) }
        return l.isEmpty ? nil : l.joined(separator: ", ")
    }

    private func enGrand(_ x: Accessoire) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 14) {
                Image(systemName: x.symbole).font(.system(size: 26, weight: .regular)).foregroundStyle(Thème.texte).frame(width: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text(x.nom).font(.system(size: 13, weight: .medium)).foregroundStyle(Thème.texte).lineLimit(1).truncationMode(.middle)
                    if let p = précision(x, enGrand: true) ?? (widgets.placés.contains(.accessoires) ? String(localized: "Dans la barre de menus", comment: "Accessoires") : nil) {
                        Text(p).font(.system(size: 12)).foregroundStyle(Thème.texteSecondaire).lineLimit(1)
                    }
                }
                Spacer(minLength: 8)
                Text(verbatim: "\(x.pourCent)%").font(.system(size: 26, weight: .semibold).monospacedDigit()).foregroundStyle(Thème.texte)
            }
            jauge(x, hauteur: 6)
        }
        .opacity(a.estLà(x) ? 1 : 0.6)
        .accessibilityElement(children: .combine)
    }

    private func jauge(_ x: Accessoire, hauteur: CGFloat) -> some View {
        Capsule().fill(Color.primary.opacity(0.10)).frame(height: hauteur)
            .overlay(alignment: .leading) { GeometryReader { g in Capsule().fill(Self.couleur(x)).frame(width: max(hauteur, g.size.width * CGFloat(x.pourCent) / 100)) } }
            .accessibilityHidden(true)
    }

    private func ligne(_ x: Accessoire) -> some View {
        Button { withAnimation(.snappy) { a.choisis(x.id) } } label: {
            HStack(spacing: 12) {
                Image(systemName: x.symbole).font(.system(size: 15, weight: .medium)).foregroundStyle(Thème.texteSecondaire).frame(width: 22)
                VStack(alignment: .leading, spacing: 1) {
                    Text(x.nom).font(.system(size: 12.5, weight: .medium)).foregroundStyle(Thème.texte).lineLimit(1).truncationMode(.middle)
                    if let p = survolé == x.id ? String(localized: "Mettre dans la barre", comment: "Accessoires, au survol d'une ligne") : précision(x) {
                        Text(p).font(.system(size: 11.5)).foregroundStyle(survolé == x.id ? Thème.bleu : Thème.texteTertiaire).lineLimit(1)
                    }
                }
                Spacer(minLength: 8)
                if x.enCharge, a.estLà(x) { Image(systemName: "bolt.fill").font(.system(size: 9)).foregroundStyle(Thème.vert).accessibilityLabel(Text("en charge")) }
                jauge(x, hauteur: 4).frame(width: 52)
                Text(verbatim: "\(x.pourCent)%").font(.system(size: 12.5, weight: .semibold).monospacedDigit()).foregroundStyle(Thème.texte).frame(width: 40, alignment: .trailing)
            }
            .opacity(a.estLà(x) ? 1 : 0.55)
            .padding(.horizontal, 10).frame(height: 44).contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { oui in if oui { survolé = x.id } else if survolé == x.id { survolé = nil } }
        .accessibilityHint(Text("Mettre dans la barre"))
    }
}
