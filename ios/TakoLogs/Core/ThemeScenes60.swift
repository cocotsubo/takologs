import SwiftUI
import UIKit

// MARK: - 60.0 : Rétro 1 bit, Léopard, Encyclopédie, Archives, Futuriste
//
// Tous les dessins sont originaux (pixel art dessiné ici, aucun visuel repris d'un système ou d'une marque).

/// Pixel art 1 bit : « # » encre, « o » papier, « . » transparent.
enum PixelArt {
    static let cursor: [String] = [
        "#..........", "##.........", "#o#........", "#oo#.......", "#ooo#......", "#oooo#.....", "#ooooo#....", "#oooooo#...",
        "#ooooooo#..", "#oooooooo#.", "#ooooo#####", "#oo#oo#....", "#o#.#oo#...", "##..#oo#...", "#....#oo#..", ".....####..",
    ]
    static let hourglass: [String] = [
        "############", "#oooooooooo#", ".#oooooooo#.", ".#o######o#.", "..#o####o#..", "...#o##o#...", "....#oo#....", ".....##.....",
        ".....##.....", "....#oo#....", "...#oo#o#...", "..#oo##oo#..", ".#oo####oo#.", ".#o######o#.", "#oooooooooo#", "############",
    ]
    static let pill: [String] = [
        "..############..", ".#oooooo#######.", "#ooooooo########", "#ooooooo########",
        "#ooooooo########", "#ooooooo########", ".#oooooo#######.", "..############..",
    ]
    static let tako: [String] = [
        "....######....", "..##oooooo##..", ".#oooooooooo#.", "#oooooooooooo#", "#oo##oooo##oo#", "#oo##oooo##oo#",
        "#oooooooooooo#", "#oooo#oo#oooo#", "#ooooo##ooooo#", ".#oooooooooo#.", "#o#oo#oo#oo#o#", "#o#oo#oo#oo#o#", "##.##.##.##.##",
    ]
    static let floppy: [String] = [
        "###########.", "#o#######o##", "#o###o###o##", "#o#######o##", "#oooooooooo#", "#oooooooooo#",
        "#o########o#", "#o#oooooo#o#", "#o#oooooo#o#", "#o#oooooo#o#", "#o#oooooo#o#", "############",
    ]
    static let heart: [String] = [
        ".###...###.", "#ooo#.#ooo#", "#oooo#oooo#", "#ooooooooo#", "#ooooooooo#",
        ".#ooooooo#.", "..#ooooo#..", "...#ooo#...", "....#o#....", ".....#.....",
    ]
    static let note: [String] = [
        "....#######", "....#ooooo#", "....#######", "....#.....#", "....#.....#", "....#.....#",
        "....#.....#", ".####..####", "#ooo#.#ooo#", "#ooo#.#ooo#", ".###...###.",
    ]
    static let bubble: [String] = [
        ".############.", "#oooooooooooo#", "#oo########oo#", "#oooooooooooo#", "#oo######oooo#",
        "#oooooooooooo#", ".####o#######.", "....#o#.......", "....##........",
    ]
    static let clock: [String] = [
        "....#####....", "..##ooooo##..", ".#ooooooooo#.", ".#oooo#oooo#.", "#ooooo#ooooo#", "#ooooo#ooooo#", "#ooooo####oo#",
        "#ooooooooooo#", "#ooooooooooo#", ".#ooooooooo#.", ".#ooooooooo#.", "..##ooooo##..", "....#####....",
    ]
    static let mug: [String] = [
        "...#..#......", "..#..#.......", "#########....", "#ooooooo#....", "#ooooooo####.", "#ooooooo#..#.",
        "#ooooooo#..#.", "#ooooooo####.", "#ooooooo#....", ".#######.....", "###########..",
    ]
    static let sparkle: [String] = ["...#...", "...#...", "..#o#..", "##ooo##", "..#o#..", "...#...", "...#..."]

    static let icons: [[String]] = [cursor, hourglass, pill, tako, floppy, heart, note, bubble, clock, mug]

    /// Dessine une image 1 bit dans un contexte Canvas.
    static func draw(_ rows: [String], in g: inout GraphicsContext, at o: CGPoint, px: CGFloat, ink: Color = .black, paper: Color = .white) {
        var inkPath = Path(), paperPath = Path()
        for (y, row) in rows.enumerated() {
            for (x, ch) in row.enumerated() where ch != "." {
                let r = CGRect(x: o.x + CGFloat(x) * px, y: o.y + CGFloat(y) * px, width: px, height: px)
                if ch == "#" { inkPath.addRect(r) } else { paperPath.addRect(r) }
            }
        }
        g.fill(paperPath, with: .color(paper))
        g.fill(inkPath, with: .color(ink))
    }

    /// Même chose en UIImage (sprites des particules).
    static func image(_ rows: [String], px: CGFloat, ink: UIColor = .black, paper: UIColor = .white) -> UIImage {
        let w = CGFloat(rows.map(\.count).max() ?? 1) * px, h = CGFloat(rows.count) * px
        let f = UIGraphicsImageRendererFormat()
        f.opaque = false
        f.scale = 2
        return UIGraphicsImageRenderer(size: CGSize(width: w, height: h), format: f).image { ctx in
            let g = ctx.cgContext
            g.setShouldAntialias(false)
            for (y, row) in rows.enumerated() {
                for (x, ch) in row.enumerated() where ch != "." {
                    g.setFillColor((ch == "#" ? ink : paper).cgColor)
                    g.fill(CGRect(x: CGFloat(x) * px, y: CGFloat(y) * px, width: px, height: px))
                }
            }
        }
    }

    /// Tuile de tramage ordonné (Bayer 4 × 4) : `level` pixels allumés sur 16.
    static func ditherTile(level: Int, px: CGFloat, ink: UIColor) -> UIImage {
        let bayer = [[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]
        let f = UIGraphicsImageRendererFormat()
        f.opaque = false
        f.scale = 3
        return UIGraphicsImageRenderer(size: CGSize(width: px * 4, height: px * 4), format: f).image { ctx in
            let g = ctx.cgContext
            g.setShouldAntialias(false)
            g.setFillColor(ink.cgColor)
            for y in 0..<4 { for x in 0..<4 where bayer[y][x] < level {
                g.fill(CGRect(x: CGFloat(x) * px, y: CGFloat(y) * px, width: px, height: px))
            } }
        }
    }
}

extension ThemeSceneView {
    fileprivate static func h(_ i: Int, _ salt: Int) -> Double {
        var x = UInt64(truncatingIfNeeded: i &* 2_246_822_519 &+ salt &* 3_266_489_917)
        x ^= x >> 15; x = x &* 0x2c1b3c6d; x ^= x >> 12
        return Double(x % 10_000) / 10_000
    }

    /// Rétro 1 bit : gris tramé, pavé de touches en perspective, icônes pixel (dessin original).
    static func retro(_ g: inout GraphicsContext, _ s: CGSize) {
        let w = s.width, hh = s.height, px: CGFloat = 2
        g.fill(Path(CGRect(origin: .zero, size: s)), with: .color(Color(hex: "#dcdcdc")))
        // Dégradé tramé : les niveaux de Bayer sont emboîtés, les bandes se cumulent proprement.
        for b in 0..<6 {
            let tile = Image(uiImage: PixelArt.ditherTile(level: 1 + b, px: px, ink: UIColor(white: 0.32, alpha: 1)))
            let y0 = hh * (0.34 + 0.09 * CGFloat(b))
            g.fill(Path(CGRect(x: 0, y: y0, width: w, height: hh - y0)), with: .tiledImage(tile))
        }
        // Icônes éparpillées en haut.
        var icons = g
        icons.opacity = 0.28
        for i in 0..<14 {
            let art = PixelArt.icons[i % PixelArt.icons.count]
            let x = (CGFloat(i % 4) + 0.15 + CGFloat(h(i, 3)) * 0.6) * w / 4
            let y = (CGFloat(i / 4) + 0.2 + CGFloat(h(i, 7)) * 0.5) * hh * 0.11
            PixelArt.draw(art, in: &icons, at: CGPoint(x: x.rounded(), y: y.rounded()), px: 3)
        }
        // Pavé numérique en perspective (touches blanches, flancs noirs, socle tramé).
        var k = g
        k.translateBy(x: w * 0.60, y: hh * 0.78)
        k.rotate(by: .degrees(-22))
        k.scaleBy(x: 1, y: 0.64)
        k.opacity = 0.62
        let key: CGFloat = min(w, 430) * 0.135, gap = key * 0.16, step = key + gap
        let base = CGRect(x: -2.3 * step, y: -2.3 * step, width: 4.6 * step, height: 4.6 * step)
        k.fill(Path(roundedRect: base.offsetBy(dx: 0, dy: key * 0.22), cornerRadius: key * 0.2), with: .color(.black))
        k.fill(Path(roundedRect: base, cornerRadius: key * 0.2), with: .color(.white))
        k.fill(Path(roundedRect: base, cornerRadius: key * 0.2), with: .tiledImage(Image(uiImage: PixelArt.ditherTile(level: 8, px: px, ink: .black))))
        k.stroke(Path(roundedRect: base, cornerRadius: key * 0.2), with: .color(.black), lineWidth: 3)
        let labels = [["7", "8", "9", "−"], ["4", "5", "6", "+"], ["1", "2", "3", "="], ["0", "·", "%", "↵"]]
        for r in 0..<4 {
            for c in 0..<4 {
                let rect = CGRect(x: CGFloat(c) * step - 2 * step + gap / 2, y: CGFloat(r) * step - 2 * step + gap / 2, width: key, height: key)
                let shape = Path(roundedRect: rect, cornerRadius: key * 0.14)
                k.fill(Path(roundedRect: rect.offsetBy(dx: 0, dy: key * 0.18), cornerRadius: key * 0.14), with: .color(.black))
                k.fill(shape, with: .color(.white))
                k.stroke(shape, with: .color(.black), lineWidth: 2.5)
                k.draw(Text(labels[r][c]).font(.system(size: key * 0.42, weight: .heavy, design: .monospaced)).foregroundColor(.black),
                       at: CGPoint(x: rect.midX, y: rect.midY))
            }
        }
        // Curseur géant qui « pointe » le pavé.
        var cur = g
        cur.opacity = 0.75
        PixelArt.draw(PixelArt.cursor, in: &cur, at: CGPoint(x: (w * 0.22).rounded(), y: (hh * 0.56).rounded()), px: 4)
    }

    /// Léopard : fond fauve, rosettes irrégulières, voile sombre pour la lisibilité.
    static func leopard(_ g: inout GraphicsContext, _ s: CGSize) {
        let w = s.width, hh = s.height
        g.fill(Path(CGRect(origin: .zero, size: s)), with: .linearGradient(
            Gradient(colors: [Color(hex: "#a36a2c"), Color(hex: "#7a4a1c"), Color(hex: "#5a3412")]), startPoint: .zero, endPoint: CGPoint(x: w, y: hh)))
        let cell: CGFloat = 78
        let cols = Int(w / cell) + 2, rows = Int(hh / cell) + 2
        for r in 0..<rows {
            for c in 0..<cols {
                let i = r * 97 + c
                let cx = (CGFloat(c) + (r % 2 == 0 ? 0 : 0.5) + CGFloat(h(i, 1) - 0.5) * 0.5) * cell
                let cy = (CGFloat(r) + CGFloat(h(i, 2) - 0.5) * 0.5) * cell
                let rad = cell * (0.22 + 0.12 * CGFloat(h(i, 3)))
                if h(i, 9) < 0.18 {
                    // Petite tache pleine.
                    g.fill(Path(ellipseIn: CGRect(x: cx - rad * 0.35, y: cy - rad * 0.3, width: rad * 0.7, height: rad * 0.55)), with: .color(Color(hex: "#160c04").opacity(0.85)))
                    continue
                }
                // Cœur orangé plus foncé de la rosette.
                g.fill(Path(ellipseIn: CGRect(x: cx - rad * 0.8, y: cy - rad * 0.7, width: rad * 1.6, height: rad * 1.4)), with: .color(Color(hex: "#6a3a0e").opacity(0.75)))
                // Anneau : 2 à 4 arcs épais et irréguliers (forme en « C » des rosettes).
                let n = 2 + Int(h(i, 4) * 3)
                let rot = h(i, 6) * 2 * .pi
                for k in 0..<n {
                    let span = 2 * .pi / Double(n)
                    let a0 = rot + Double(k) * span + span * 0.12, a1 = a0 + span * (0.55 + 0.25 * h(i * 13 + k, 5))
                    var arc = Path()
                    arc.addArc(center: .zero, radius: rad, startAngle: .radians(a0), endAngle: .radians(a1), clockwise: false)
                    arc = arc.applying(CGAffineTransform(scaleX: 1, y: 0.86).concatenating(CGAffineTransform(translationX: cx, y: cy)))
                    g.stroke(arc, with: .color(Color(hex: "#120902").opacity(0.92)),
                             style: StrokeStyle(lineWidth: rad * (0.32 + 0.18 * CGFloat(h(i * 5 + k, 8))), lineCap: .round))
                }
            }
        }
        g.fill(Path(CGRect(origin: .zero, size: s)), with: .linearGradient(
            Gradient(colors: [Color.black.opacity(0.55), Color.black.opacity(0.40), Color.black.opacity(0.62)]), startPoint: .zero, endPoint: CGPoint(x: 0, y: hh)))
    }

    /// Encyclopédie : page claire quadrillée, formules squelettes en filigrane.
    static func encyclo(_ g: inout GraphicsContext, _ s: CGSize) {
        let w = s.width, hh = s.height
        g.fill(Path(CGRect(origin: .zero, size: s)), with: .color(Color(hex: "#f5f6fa")))
        var grid = Path()
        stride(from: 0, through: w, by: 24).forEach { grid.move(to: CGPoint(x: $0, y: 0)); grid.addLine(to: CGPoint(x: $0, y: hh)) }
        stride(from: 0, through: hh, by: 24).forEach { grid.move(to: CGPoint(x: 0, y: $0)); grid.addLine(to: CGPoint(x: w, y: $0)) }
        g.stroke(grid, with: .color(Color(hex: "#5a4fcf").opacity(0.06)), lineWidth: 0.5)
        // Quelques cycles (hexagones liés) en violet très léger.
        for m in 0..<5 {
            let cx = CGFloat(h(m, 11)) * w, cy = CGFloat(0.1 + 0.85 * h(m, 12)) * hh, r = CGFloat(26 + 18 * h(m, 13))
            var mol = Path()
            for ring in 0..<2 {
                let ox = cx + CGFloat(ring) * r * 1.732, oy = cy + (ring == 1 ? r * 0 : 0)
                for k in 0...6 {
                    let a = Double(k) / 6 * 2 * .pi + .pi / 6
                    let p = CGPoint(x: ox + CGFloat(cos(a)) * r, y: oy + CGFloat(sin(a)) * r)
                    if k == 0 { mol.move(to: p) } else { mol.addLine(to: p) }
                }
            }
            // Chaîne latérale.
            let start = CGPoint(x: cx + r * 1.732 * 1.5, y: cy - r * 0.5)
            mol.move(to: start); mol.addLine(to: CGPoint(x: start.x + r * 0.87, y: start.y - r * 0.5)); mol.addLine(to: CGPoint(x: start.x + r * 1.73, y: start.y))
            g.stroke(mol, with: .color(Color(hex: "#5a4fcf").opacity(0.10)), lineWidth: 2)
        }
        // Liseré d'en-tête.
        g.fill(Path(CGRect(x: 0, y: 0, width: w, height: 3)), with: .linearGradient(
            Gradient(colors: [Color(hex: "#5a4fcf"), Color(hex: "#2fa4d8")]), startPoint: .zero, endPoint: CGPoint(x: w, y: 0)))
    }

    /// Archives : papier sombre de vieux registre, lignes, marge, fibres et vignettage.
    static func archives(_ g: inout GraphicsContext, _ s: CGSize) {
        let w = s.width, hh = s.height
        g.fill(Path(CGRect(origin: .zero, size: s)), with: .linearGradient(
            Gradient(colors: [Color(hex: "#1d170f"), Color(hex: "#120e08")]), startPoint: .zero, endPoint: CGPoint(x: 0, y: hh)))
        var lines = Path()
        stride(from: 120, through: hh, by: 30).forEach { lines.move(to: CGPoint(x: 0, y: $0)); lines.addLine(to: CGPoint(x: w, y: $0)) }
        g.stroke(lines, with: .color(Color(hex: "#d9b26f").opacity(0.05)), lineWidth: 0.7)
        var margin = Path(); margin.move(to: CGPoint(x: 34, y: 0)); margin.addLine(to: CGPoint(x: 34, y: hh))
        g.stroke(margin, with: .color(Color(hex: "#a0452e").opacity(0.18)), lineWidth: 1)
        var fibers = Path()
        for i in 0..<420 {
            let x = CGFloat(h(i, 21)) * w, y = CGFloat(h(i, 22)) * hh, l = CGFloat(4 + 10 * h(i, 23)), a = h(i, 24) * .pi
            fibers.move(to: CGPoint(x: x, y: y)); fibers.addLine(to: CGPoint(x: x + CGFloat(cos(a)) * l, y: y + CGFloat(sin(a)) * l))
        }
        g.stroke(fibers, with: .color(Color(hex: "#e8d3a8").opacity(0.035)), lineWidth: 0.6)
        // Taches d'encre et pliure.
        for i in 0..<6 {
            let r = CGFloat(30 + 70 * h(i, 31))
            g.fill(Path(ellipseIn: CGRect(x: CGFloat(h(i, 32)) * w - r, y: CGFloat(h(i, 33)) * hh - r, width: r * 2, height: r * 1.6)),
                   with: .radialGradient(Gradient(colors: [Color(hex: "#3a2c18").opacity(0.35), .clear]), center: CGPoint(x: CGFloat(h(i, 32)) * w, y: CGFloat(h(i, 33)) * hh), startRadius: 0, endRadius: r))
        }
        var fold = Path(); fold.move(to: CGPoint(x: 0, y: hh * 0.5)); fold.addLine(to: CGPoint(x: w, y: hh * 0.5))
        g.stroke(fold, with: .color(Color.black.opacity(0.25)), lineWidth: 1.2)
        g.fill(Path(CGRect(origin: .zero, size: s)), with: .radialGradient(
            Gradient(colors: [.clear, Color.black.opacity(0.55)]), center: CGPoint(x: w / 2, y: hh * 0.45), startRadius: min(w, hh) * 0.35, endRadius: max(w, hh) * 0.75))
    }

    /// Futuriste : noir profond, horizon lumineux, grille en perspective presque invisible.
    static func futur(_ g: inout GraphicsContext, _ s: CGSize) {
        let w = s.width, hh = s.height
        g.fill(Path(CGRect(origin: .zero, size: s)), with: .color(Color(hex: "#030509")))
        g.fill(Path(CGRect(origin: .zero, size: s)), with: .radialGradient(
            Gradient(colors: [Color(hex: "#7fe7ff").opacity(0.10), .clear]), center: CGPoint(x: w * 0.5, y: -hh * 0.05), startRadius: 0, endRadius: hh * 0.55))
        let horizon = hh * 0.74
        var grid = Path()
        for i in -12...12 {
            grid.move(to: CGPoint(x: w / 2 + CGFloat(i) * w * 0.02, y: horizon))
            grid.addLine(to: CGPoint(x: w / 2 + CGFloat(i) * w * 0.22, y: hh))
        }
        var y = horizon, step: CGFloat = 3
        while y < hh { grid.move(to: CGPoint(x: 0, y: y)); grid.addLine(to: CGPoint(x: w, y: y)); y += step; step *= 1.35 }
        var gg = g
        gg.clip(to: Path(CGRect(x: 0, y: horizon, width: w, height: hh - horizon)))
        gg.stroke(grid, with: .linearGradient(Gradient(colors: [Color(hex: "#7fe7ff").opacity(0.22), Color(hex: "#7fe7ff").opacity(0.04)]),
                                              startPoint: CGPoint(x: 0, y: horizon), endPoint: CGPoint(x: 0, y: hh)), lineWidth: 0.6)
        g.fill(Path(CGRect(x: 0, y: horizon - 0.5, width: w, height: 1)), with: .linearGradient(
            Gradient(colors: [.clear, Color(hex: "#7fe7ff").opacity(0.55), .clear]), startPoint: CGPoint(x: 0, y: horizon), endPoint: CGPoint(x: w, y: horizon)))
    }
}

// MARK: - Rétro 1 bit : décor qui glisse lentement (comme un fond d'écran dynamique)

/// Le décor est rendu une fois en image un peu plus grande que l'écran, puis déplacé par Core Animation
/// (aucun redessin pendant l'animation, aucun coût sur le fil principal).
struct RetroPanningScene: UIViewRepresentable {
    var animate: Bool

    func makeUIView(context: Context) -> PanView { PanView() }
    func updateUIView(_ v: PanView, context: Context) { v.animate = animate }

    final class PanView: UIView {
        private let imageView = UIImageView()
        private var builtFor = CGSize.zero
        var animate = true { didSet { if animate != oldValue { builtFor = .zero; setNeedsLayout() } } }

        override init(frame: CGRect) {
            super.init(frame: frame)
            isUserInteractionEnabled = false
            clipsToBounds = true
            imageView.layer.magnificationFilter = .nearest
            imageView.layer.minificationFilter = .nearest
            addSubview(imageView)
        }
        required init?(coder: NSCoder) { fatalError() }

        override func layoutSubviews() {
            super.layoutSubviews()
            guard bounds.width > 0, bounds.size != builtFor else { return }
            builtFor = bounds.size
            let big = CGSize(width: (bounds.width * 1.3).rounded(), height: (bounds.height * 1.18).rounded())
            let r = ImageRenderer(content: ThemeSceneView(scene: .retro).frame(width: big.width, height: big.height))
            r.scale = 2
            imageView.image = r.uiImage
            imageView.frame = CGRect(origin: .zero, size: big)
            imageView.layer.removeAllAnimations()
            guard animate else { return }
            let dx = big.width - bounds.width, dy = big.height - bounds.height
            let move = CABasicAnimation(keyPath: "position")
            move.fromValue = CGPoint(x: big.width / 2, y: big.height / 2)
            move.toValue = CGPoint(x: big.width / 2 - dx, y: big.height / 2 - dy)
            move.duration = 48
            move.autoreverses = true
            move.repeatCount = .infinity
            move.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            move.isRemovedOnCompletion = false
            imageView.layer.add(move, forKey: "pan")
        }
    }
}
