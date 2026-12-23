import SwiftUI
import UIKit

// MARK: - Particules (Core Animation)
//
// Passe 12 : les particules sont animées par le système (CAEmitterLayer), à la fréquence de l'écran.
// Avant, l'app redessinait tout le calque 24 à 30 fois par seconde sur le fil d'affichage, ce qui gênait le défilement.

struct ParticleOverlay: UIViewRepresentable {
    let kind: FantasyTheme.Particles
    let color: Color

    func makeUIView(context: Context) -> EmitterView { EmitterView() }
    func updateUIView(_ view: EmitterView, context: Context) { view.configure(kind, color: UIColor(color)) }

    final class EmitterView: UIView {
        override class var layerClass: AnyClass { CAEmitterLayer.self }
        private var emitter: CAEmitterLayer { layer as! CAEmitterLayer }
        private var kind: FantasyTheme.Particles?
        private var color = UIColor.clear
        private var builtFor = CGSize.zero

        override init(frame: CGRect) {
            super.init(frame: frame)
            isUserInteractionEnabled = false
            isAccessibilityElement = false
            clipsToBounds = true
        }
        required init?(coder: NSCoder) { fatalError() }

        func configure(_ k: FantasyTheme.Particles, color c: UIColor) {
            guard k != kind || c != color else { return }
            kind = k; color = c; builtFor = .zero
            setNeedsLayout()
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            guard bounds.width > 0, bounds.size != builtFor, let kind else { return }
            builtFor = bounds.size
            build(kind)
        }

        private enum Source { case top, bottom, everywhere }

        private func build(_ k: FantasyTheme.Particles) {
            let h = bounds.height
            var source = Source.bottom
            var cells: [CAEmitterCell] = []

            /// `count` : nombre moyen à l'écran. `speed` en points/s (négatif = monte).
            func cell(_ image: UIImage, count: Double, speed: CGFloat, scale: CGFloat, alpha: CGFloat, sway: CGFloat = 8, spin: CGFloat = 0, life: Double? = nil) {
                let c = CAEmitterCell()
                c.contents = image.cgImage
                c.contentsScale = image.scale
                let lifetime = life ?? Double((h + image.size.height * 2) / max(abs(speed) * 0.75, 1))
                c.lifetime = Float(lifetime)
                c.lifetimeRange = life == nil ? 0 : Float(lifetime * 0.3)
                c.birthRate = Float(count / lifetime)
                c.velocity = abs(speed)
                c.velocityRange = abs(speed) * 0.5
                // Sur une ligne, l'angle se compte depuis la perpendiculaire : 0 = vers le haut, π = vers le bas.
                c.emissionLongitude = speed < 0 ? 0 : .pi
                c.xAcceleration = 0
                c.emissionRange = sway == 0 ? 0 : sway / 60
                c.scale = scale
                c.scaleRange = scale * 0.5
                c.spin = spin
                c.spinRange = spin == 0 ? 0 : abs(spin)
                c.color = UIColor(white: 1, alpha: alpha).cgColor
                c.alphaRange = Float(alpha * 0.5)
                if life != nil { c.alphaSpeed = -Float(Double(alpha) / lifetime) }
                cells.append(c)
            }

            switch k {
            case .snow:
                source = .top
                cell(Sprites.dot(.white), count: 34, speed: 36, scale: 0.45, alpha: 0.6)
            case .hearts:
                cell(Sprites.text("♥", color: color, size: 20), count: 20, speed: -34, scale: 0.8, alpha: 0.4)
            case .bubbles:
                cell(Sprites.ring(color), count: 22, speed: -34, scale: 0.7, alpha: 0.45)
            case .embers:
                cell(Sprites.dot(color), count: 24, speed: -32, scale: 0.4, alpha: 0.55)
            case .stars:
                source = .everywhere
                cell(Sprites.dot(.white), count: 46, speed: 1, scale: 0.28, alpha: 0.8, life: 4)
            case .glitter:
                for (i, hex) in ["#ff5fae", "#ffa25c", "#b48bff", "#ffffff"].enumerated() {
                    cell(Sprites.text(i == 0 ? "♡" : "✦", color: UIColor(Color(hex: hex)), size: 18), count: 7, speed: -30, scale: 0.75, alpha: 0.65, spin: 0.3)
                }
            case .neonDust:
                for hex in ["#ff6fb5", "#ffb066", "#4fe3e0"] {
                    cell(Sprites.dot(UIColor(Color(hex: hex))), count: 9, speed: -22, scale: 0.38, alpha: 0.6, sway: 20)
                }
            case .goldDust:
                source = .everywhere
                cell(Sprites.text("✦", color: UIColor(Color(hex: "#ffe7a0")), size: 18), count: 14, speed: 6, scale: 0.6, alpha: 0.9, spin: 0.4, life: 3.5)
                cell(Sprites.dot(color), count: 30, speed: 10, scale: 0.22, alpha: 0.8, sway: 60, life: 6)
            case .crystals:
                source = .top
                cell(Sprites.crystal, count: 20, speed: 30, scale: 0.6, alpha: 0.6, spin: 0.6)
            case .codeRain:
                source = .top
                for i in 0..<6 { cell(Sprites.codeStreak(i), count: 5, speed: CGFloat(90 + i * 22), scale: 0.9, alpha: 0.55, sway: 0) }
            // 51.2.1
            case .rainbow:
                for hex in ["#e40303", "#ff8c00", "#ffed00", "#008026", "#004dff", "#750787"] {
                    cell(Sprites.text("♥", color: UIColor(Color(hex: hex)), size: 16), count: 4, speed: -28, scale: 0.75, alpha: 0.55, sway: 14)
                }
            case .smoke:
                cell(Sprites.blur(UIColor(Color(hex: "#d8f5c4"))), count: 10, speed: -18, scale: 1.4, alpha: 0.16, sway: 30)
                cell(Sprites.dot(color), count: 10, speed: -22, scale: 0.3, alpha: 0.45, sway: 20)
            case .psyche:
                source = .everywhere
                for hex in ["#ff3cac", "#784ba0", "#2b86c5", "#00f5a0", "#f9f871"] {
                    cell(Sprites.ring(UIColor(Color(hex: hex))), count: 5, speed: 8, scale: 0.9, alpha: 0.7, sway: 60, spin: 0.5, life: 5)
                }
            case .neonBits:
                source = .top
                for hex in ["#00f0ff", "#ff2bd6"] {
                    cell(Sprites.bar(UIColor(Color(hex: hex))), count: 7, speed: 120, scale: 0.8, alpha: 0.55, sway: 0)
                }
            case .pixelIcons:
                // 60.0 — Rétro 1 bit : icônes pixel qui dérivent, étincelles qui clignotent (pixels nets, jamais lissés).
                source = .everywhere
                let sprites = PixelArt.icons.map { ($0, false) } + [(PixelArt.sparkle, true)]
                for (art, twinkle) in sprites {
                    let img = PixelArt.image(art, px: 2)
                    let c = CAEmitterCell()
                    c.contents = img.cgImage
                    c.contentsScale = img.scale
                    c.magnificationFilter = CALayerContentsFilter.nearest.rawValue
                    c.minificationFilter = CALayerContentsFilter.nearest.rawValue
                    c.lifetime = twinkle ? 1.8 : 10
                    c.lifetimeRange = twinkle ? 0.6 : 3
                    c.birthRate = twinkle ? 1.6 : 0.07
                    c.velocity = twinkle ? 0 : 8
                    c.velocityRange = twinkle ? 0 : 4
                    c.emissionRange = .pi * 2
                    c.scale = 1
                    c.color = UIColor(white: 1, alpha: twinkle ? 0.75 : 0.42).cgColor
                    c.alphaSpeed = twinkle ? -0.42 : -0.04
                    cells.append(c)
                }
            }

            let pad: CGFloat = (k == .codeRain || k == .neonBits) ? 130 : 20
            switch source {
            case .top: emitter.emitterPosition = CGPoint(x: bounds.midX, y: -pad); emitter.emitterShape = .line; emitter.emitterSize = CGSize(width: bounds.width, height: 1)
            case .bottom: emitter.emitterPosition = CGPoint(x: bounds.midX, y: h + pad); emitter.emitterShape = .line; emitter.emitterSize = CGSize(width: bounds.width, height: 1)
            case .everywhere: emitter.emitterPosition = CGPoint(x: bounds.midX, y: bounds.midY); emitter.emitterShape = .rectangle; emitter.emitterSize = bounds.size
            }
            emitter.emitterMode = .surface
            emitter.renderMode = .unordered
            // Démarre « déjà en cours » : l'écran n'est pas vide pendant les premières secondes.
            emitter.beginTime = CACurrentMediaTime() - 20
            emitter.emitterCells = cells
        }
    }

    /// Petites images des particules, dessinées une fois.
    private enum Sprites {
        static func draw(_ size: CGSize, _ body: (CGContext) -> Void) -> UIImage {
            let f = UIGraphicsImageRendererFormat()
            f.opaque = false
            f.scale = 2
            return UIGraphicsImageRenderer(size: size, format: f).image { body($0.cgContext) }
        }
        static func dot(_ c: UIColor) -> UIImage {
            draw(CGSize(width: 14, height: 14)) { g in
                g.setFillColor(c.cgColor); g.fillEllipse(in: CGRect(x: 1, y: 1, width: 12, height: 12))
            }
        }
        static func blur(_ c: UIColor) -> UIImage {
            draw(CGSize(width: 40, height: 40)) { g in
                let grad = CGGradient(colorsSpace: nil, colors: [c.cgColor, c.withAlphaComponent(0).cgColor] as CFArray, locations: [0, 1])!
                g.drawRadialGradient(grad, startCenter: CGPoint(x: 20, y: 20), startRadius: 0, endCenter: CGPoint(x: 20, y: 20), endRadius: 20, options: [])
            }
        }
        static func bar(_ c: UIColor) -> UIImage {
            draw(CGSize(width: 3, height: 34)) { g in
                let grad = CGGradient(colorsSpace: nil, colors: [c.withAlphaComponent(0).cgColor, c.cgColor] as CFArray, locations: [0, 1])!
                g.drawLinearGradient(grad, start: .zero, end: CGPoint(x: 0, y: 34), options: [])
            }
        }
        static func ring(_ c: UIColor) -> UIImage {
            draw(CGSize(width: 22, height: 22)) { g in
                g.setStrokeColor(c.cgColor); g.setLineWidth(1.6); g.strokeEllipse(in: CGRect(x: 2, y: 2, width: 18, height: 18))
            }
        }
        static func text(_ t: String, color: UIColor, size: CGFloat) -> UIImage {
            let s = NSAttributedString(string: t, attributes: [.font: UIFont.systemFont(ofSize: size, weight: .bold), .foregroundColor: color])
            let b = s.size()
            return draw(CGSize(width: ceil(b.width), height: ceil(b.height))) { _ in s.draw(at: .zero) }
        }
        static let crystal: UIImage = draw(CGSize(width: 18, height: 26)) { g in
            let pts = [CGPoint(x: 9, y: 1), CGPoint(x: 17, y: 9), CGPoint(x: 13, y: 25), CGPoint(x: 5, y: 25), CGPoint(x: 1, y: 9)]
            g.addLines(between: pts); g.closePath()
            g.setFillColor(UIColor(red: 0.42, green: 0.80, blue: 0.96, alpha: 0.75).cgColor); g.fillPath()
            g.addLines(between: [CGPoint(x: 9, y: 1), CGPoint(x: 9, y: 25)])
            g.addLines(between: [CGPoint(x: 1, y: 9), CGPoint(x: 17, y: 9)])
            g.setStrokeColor(UIColor.white.withAlphaComponent(0.7).cgColor); g.setLineWidth(1); g.strokePath()
        }
        /// Traînée verticale de signes, tête claire en bas.
        static func codeStreak(_ seed: Int) -> UIImage {
            let n = 9 + seed % 4
            return draw(CGSize(width: 16, height: CGFloat(n) * 15)) { _ in
                for i in 0..<n {
                    let head = i == n - 1
                    let c = head ? UIColor(red: 0.85, green: 1, blue: 0.9, alpha: 1)
                                 : UIColor(red: 0.24, green: 1, blue: 0.49, alpha: CGFloat(i + 1) / CGFloat(n) * 0.8)
                    CodeGlyphs.string(seed * 31 + i, color: c, size: 13).draw(at: CGPoint(x: 1, y: CGFloat(i) * 15))
                }
            }
        }
    }
}

enum CodeGlyphs {
    static let all = Array("ｱｲｳｴｵｶｷｸｹｺｻｼｽｾｿﾀﾁﾂﾃﾄﾅﾆﾇﾈﾉ0123456789")
    static func string(_ i: Int, color: UIColor, size: CGFloat) -> NSAttributedString {
        NSAttributedString(string: String(all[(i * 17 + 5) % all.count]),
                           attributes: [.font: UIFont.monospacedSystemFont(ofSize: size, weight: .semibold), .foregroundColor: color])
    }
}

// MARK: - Décors fixes

/// Décor d'un thème. Dessiné une fois par taille d'écran, jamais pendant le défilement.
struct ThemeSceneView: View {
    let scene: FantasyTheme.Scene

    private static func rnd(_ i: Int, _ salt: Int) -> Double {
        var x = UInt64(truncatingIfNeeded: i &* 2_654_435_761 &+ salt &* 40_503)
        x ^= x >> 13; x = x &* 0x5bd1e995; x ^= x >> 15
        return Double(x % 10_000) / 10_000
    }

    var body: some View {
        Canvas { g, size in
            switch scene {
            case .sunset: Self.sunset(&g, size)
            case .gold: Self.gold(&g, size)
            case .desert: Self.desert(&g, size)
            case .code: Self.code(&g, size)
            case .pride: Self.pride(&g, size)
            case .space: Self.space(&g, size)
            case .snowfield: Self.snowfield(&g, size)
            case .psy: Self.psy(&g, size)
            case .weed: Self.weed(&g, size)
            case .cyber: Self.cyber(&g, size)
            case .leather: Self.leather(&g, size)
            case .pinstripe: Self.pinstripe(&g, size)
            case .drank: Self.drank(&g, size)
            case .aero: Self.aero(&g, size)
            case .dunes: Self.dunes(&g, size)
            case .fire: Self.fire(&g, size)
            case .blackLeather: Self.blackLeather(&g, size)
            case .racing: Self.racing(&g, size)
            case .dusk: Self.dusk(&g, size)
            case .bliss: Self.bliss(&g, size)
            case .retro: Self.retro(&g, size)
            case .leopard: Self.leopard(&g, size)
            case .encyclo: Self.encyclo(&g, size)
            case .archives: Self.archives(&g, size)
            case .futur: Self.futur(&g, size)
            }
        }
        .drawingGroup()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private static func sunset(_ g: inout GraphicsContext, _ s: CGSize) {
        let w = s.width, h = s.height
        g.fill(Path(CGRect(origin: .zero, size: s)), with: .linearGradient(
            Gradient(stops: [.init(color: Color(hex: "#1b0b3a").opacity(0.75), location: 0), .init(color: Color(hex: "#6b1f78").opacity(0.55), location: 0.45),
                             .init(color: Color(hex: "#e0447f").opacity(0.55), location: 0.72), .init(color: Color(hex: "#ff9a4d").opacity(0.60), location: 0.90),
                             .init(color: Color(hex: "#2a0d3f"), location: 1)]),
            startPoint: .zero, endPoint: CGPoint(x: 0, y: h)))
        // Soleil rayé.
        let r = w * 0.30, c = CGPoint(x: w * 0.5, y: h * 0.76)
        var sun = g
        sun.clip(to: Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)))
        sun.opacity = 0.55
        var y = c.y - r
        for i in 0..<14 {
            let band = r * 2 / 14, gap = i < 6 ? 0 : CGFloat(i - 5) * 1.1
            sun.fill(Path(CGRect(x: c.x - r, y: y, width: r * 2, height: max(band - gap, 1) + 0.5)),
                     with: .linearGradient(Gradient(colors: [Color(hex: "#ffd36b"), Color(hex: "#ff5f94")]), startPoint: CGPoint(x: 0, y: c.y - r), endPoint: CGPoint(x: 0, y: c.y + r)))
            y += band
        }
        // Mer, puis palmiers en ombre chinoise.
        g.fill(Path(CGRect(x: 0, y: h * 0.86, width: w, height: h * 0.14)), with: .color(Color(hex: "#1d0a33").opacity(0.85)))
        for i in 0..<9 {
            let ly = h * 0.87 + CGFloat(i) * h * 0.012, lw = w * CGFloat(0.38 - Double(i) * 0.03)
            g.fill(Path(CGRect(x: w * 0.5 - lw / 2, y: ly, width: lw, height: 1.4)), with: .color(Color(hex: "#ff8fae").opacity(0.45)))
        }
        palm(&g, base: CGPoint(x: w * 0.10, y: h), height: h * 0.40, lean: w * 0.08)
        palm(&g, base: CGPoint(x: w * 0.92, y: h), height: h * 0.32, lean: -w * 0.07)
        palm(&g, base: CGPoint(x: w * 0.80, y: h), height: h * 0.22, lean: w * 0.04)
    }

    private static func palm(_ g: inout GraphicsContext, base: CGPoint, height: CGFloat, lean: CGFloat) {
        let ink = GraphicsContext.Shading.color(Color(hex: "#12061f").opacity(0.92))
        let top = CGPoint(x: base.x + lean, y: base.y - height)
        var trunk = Path()
        trunk.move(to: base)
        trunk.addQuadCurve(to: top, control: CGPoint(x: base.x - lean * 0.2, y: base.y - height * 0.55))
        g.stroke(trunk, with: ink, style: StrokeStyle(lineWidth: max(4, height * 0.022), lineCap: .round))
        let len = height * 0.34
        for a in stride(from: -200.0, through: 20.0, by: 27.5) {
            let rad = a * .pi / 180
            let tip = CGPoint(x: top.x + cos(rad) * len, y: top.y + sin(rad) * len * 0.62 + len * 0.28)
            let mid = CGPoint(x: top.x + cos(rad) * len * 0.55, y: top.y + sin(rad) * len * 0.75 - len * 0.10)
            var leaf = Path()
            leaf.move(to: top)
            leaf.addQuadCurve(to: tip, control: mid)
            leaf.addQuadCurve(to: top, control: CGPoint(x: mid.x, y: mid.y + len * 0.20))
            g.fill(leaf, with: ink)
        }
    }

    private static func gold(_ g: inout GraphicsContext, _ s: CGSize) {
        let w = s.width, h = s.height
        // Reflets de métal brossé.
        for (x, width, o) in [(0.10, 0.16, 0.16), (0.42, 0.07, 0.10), (0.70, 0.24, 0.14)] {
            var band = Path()
            let x0 = w * x, bw = w * width, slant = h * 0.30
            band.move(to: CGPoint(x: x0 + slant, y: 0)); band.addLine(to: CGPoint(x: x0 + slant + bw, y: 0))
            band.addLine(to: CGPoint(x: x0 - slant + bw, y: h)); band.addLine(to: CGPoint(x: x0 - slant, y: h)); band.closeSubpath()
            g.fill(band, with: .linearGradient(Gradient(colors: [.clear, Color(hex: "#f4d27a").opacity(o), .clear]),
                                               startPoint: CGPoint(x: x0, y: h / 2), endPoint: CGPoint(x: x0 + bw, y: h / 2)))
        }
        // Éventails art déco.
        let r = w / 4
        var row = 0
        var y = h
        while y > h * 0.62 {
            var x = row % 2 == 0 ? 0 : r
            while x <= w + r {
                for k in 1...4 {
                    let rr = r * CGFloat(k) / 4
                    var arc = Path()
                    arc.addArc(center: CGPoint(x: x, y: y), radius: rr, startAngle: .degrees(180), endAngle: .degrees(360), clockwise: false)
                    g.stroke(arc, with: .color(Color(hex: "#e9c05a").opacity(0.16 * Double((y - h * 0.55) / (h * 0.45)))), lineWidth: 1)
                }
                x += r * 2
            }
            y -= r * 0.5; row += 1
        }
    }

    private static func desert(_ g: inout GraphicsContext, _ s: CGSize) {
        let w = s.width, h = s.height
        g.fill(Path(CGRect(origin: .zero, size: s)), with: .linearGradient(
            Gradient(stops: [.init(color: Color(hex: "#16301a").opacity(0.7), location: 0), .init(color: Color(hex: "#5c6b1e").opacity(0.45), location: 0.6),
                             .init(color: Color(hex: "#c79a2a").opacity(0.55), location: 0.84), .init(color: Color(hex: "#3a2a10"), location: 1)]),
            startPoint: .zero, endPoint: CGPoint(x: 0, y: h)))
        func mesa(_ pts: [(Double, Double)], _ c: Color) {
            var path = Path()
            path.move(to: CGPoint(x: 0, y: h))
            for p in pts { path.addLine(to: CGPoint(x: w * p.0, y: h * p.1)) }
            path.addLine(to: CGPoint(x: w, y: h)); path.closeSubpath()
            g.fill(path, with: .color(c))
        }
        mesa([(0, 0.84), (0.10, 0.84), (0.14, 0.77), (0.34, 0.77), (0.39, 0.85), (0.60, 0.86), (0.66, 0.80), (0.86, 0.80), (0.91, 0.86), (1, 0.86)], Color(hex: "#6b4a1c").opacity(0.65))
        mesa([(0, 0.91), (0.22, 0.89), (0.46, 0.93), (0.72, 0.90), (1, 0.93)], Color(hex: "#2c1e0b").opacity(0.9))
        // Cases du tableau périodique.
        for (sym, num, name, x, y, o) in [("Br", "35", "Brome", 0.08, 0.13, 0.30), ("Ba", "56", "Baryum", 0.70, 0.40, 0.26)] {
            let side = w * 0.21, rect = CGRect(x: w * x, y: h * y, width: side, height: side)
            let ink = Color(hex: "#b9dc6a").opacity(o)
            g.fill(Path(rect), with: .color(Color(hex: "#1d5230").opacity(o)))
            g.stroke(Path(rect), with: .color(ink), lineWidth: 1.5)
            g.draw(Text(sym).font(.system(size: side * 0.46, weight: .bold)).foregroundStyle(ink), at: CGPoint(x: rect.midX, y: rect.midY + side * 0.02))
            g.draw(Text(num).font(.system(size: side * 0.15, weight: .semibold)).foregroundStyle(ink), at: CGPoint(x: rect.maxX - side * 0.16, y: rect.minY + side * 0.14))
            g.draw(Text(name).font(.system(size: side * 0.11, weight: .medium)).foregroundStyle(ink), at: CGPoint(x: rect.midX, y: rect.maxY - side * 0.12))
        }
    }

    private static func code(_ g: inout GraphicsContext, _ s: CGSize) {
        let step: CGFloat = 19, line: CGFloat = 16
        var glyphs: [GraphicsContext.ResolvedText] = []
        for ch in CodeGlyphs.all {
            glyphs.append(g.resolve(Text(String(ch)).font(.system(size: 13, weight: .semibold, design: .monospaced)).foregroundStyle(Color(hex: "#3dff7c"))))
        }
        for col in 0..<Int(s.width / step) + 1 {
            let length = 8 + Int(rnd(col, 1) * 22)
            let start = rnd(col, 2) * Double(s.height) - 120
            for i in 0..<length {
                g.opacity = 0.03 + 0.24 * Double(i) / Double(length)
                g.draw(glyphs[Int(rnd(col * 97 + i, 3) * Double(glyphs.count)) % glyphs.count],
                       at: CGPoint(x: CGFloat(col) * step + step / 2, y: start + CGFloat(i) * line))
            }
        }
    }

    // MARK: 51.2.1

    private static func pride(_ g: inout GraphicsContext, _ s: CGSize) {
        let cols = ["#e40303", "#ff8c00", "#ffed00", "#008026", "#004dff", "#750787"]
        let band = s.height * 0.5 / CGFloat(cols.count)
        // Arc-en-ciel incliné, en bas de l'écran, doux pour garder le texte lisible.
        for (i, hex) in cols.enumerated() {
            var path = Path()
            let y = s.height * 0.55 + CGFloat(i) * band
            path.move(to: CGPoint(x: -20, y: y + s.height * 0.08))
            path.addQuadCurve(to: CGPoint(x: s.width + 20, y: y - s.height * 0.06), control: CGPoint(x: s.width * 0.5, y: y - s.height * 0.12))
            g.stroke(path, with: .color(Color(hex: hex).opacity(0.22)), lineWidth: band + 1)
        }
    }

    private static func space(_ g: inout GraphicsContext, _ s: CGSize) {
        let w = s.width, h = s.height
        g.fill(Path(CGRect(origin: .zero, size: s)), with: .linearGradient(
            Gradient(colors: [Color(hex: "#02030c"), Color(hex: "#0b1030").opacity(0.8), Color(hex: "#1d2b64").opacity(0.6)]),
            startPoint: .zero, endPoint: CGPoint(x: 0, y: h)))
        for i in 0..<160 {
            let x = rnd(i, 11) * Double(w), y = rnd(i, 12) * Double(h), r = 0.6 + rnd(i, 13) * 1.8
            g.fill(Path(ellipseIn: CGRect(x: x, y: y, width: r, height: r)), with: .color(.white.opacity(0.25 + rnd(i, 14) * 0.6)))
        }
        // Planète avec anneau.
        let pr = w * 0.16, pc = CGPoint(x: w * 0.78, y: h * 0.16)
        g.fill(Path(ellipseIn: CGRect(x: pc.x - pr, y: pc.y - pr, width: pr * 2, height: pr * 2)),
               with: .linearGradient(Gradient(colors: [Color(hex: "#f6c27a"), Color(hex: "#a0522d")]), startPoint: CGPoint(x: pc.x - pr, y: pc.y - pr), endPoint: CGPoint(x: pc.x + pr, y: pc.y + pr)))
        var ring = Path(ellipseIn: CGRect(x: pc.x - pr * 1.8, y: pc.y - pr * 0.35, width: pr * 3.6, height: pr * 0.7))
        ring = ring.applying(CGAffineTransform(translationX: -pc.x, y: -pc.y).concatenating(CGAffineTransform(rotationAngle: -0.35)).concatenating(CGAffineTransform(translationX: pc.x, y: pc.y)))
        g.stroke(ring, with: .color(Color(hex: "#f6e2b8").opacity(0.7)), lineWidth: 3)
        // Horizon de la Terre en bas.
        let er = w * 1.4
        g.fill(Path(ellipseIn: CGRect(x: w / 2 - er, y: h * 0.9, width: er * 2, height: er * 2)),
               with: .radialGradient(Gradient(colors: [Color(hex: "#2f7fd8").opacity(0.75), Color(hex: "#0b2a5a").opacity(0.9)]), center: CGPoint(x: w / 2, y: h * 0.9 + er), startRadius: er * 0.8, endRadius: er))
        g.stroke(Path(ellipseIn: CGRect(x: w / 2 - er, y: h * 0.9, width: er * 2, height: er * 2)), with: .color(Color(hex: "#8fd0ff").opacity(0.6)), lineWidth: 3)
    }

    private static func snowfield(_ g: inout GraphicsContext, _ s: CGSize) {
        let w = s.width, h = s.height
        func hill(_ y0: Double, _ amp: Double, _ c: Color, _ salt: Int) {
            var p = Path()
            p.move(to: CGPoint(x: 0, y: h))
            let n = 6
            for i in 0...n {
                let x = w * CGFloat(i) / CGFloat(n)
                p.addLine(to: CGPoint(x: x, y: h * (y0 + amp * (rnd(i, salt) - 0.5))))
            }
            p.addLine(to: CGPoint(x: w, y: h)); p.closeSubpath()
            g.fill(p, with: .color(c))
        }
        hill(0.78, 0.08, Color(hex: "#cfe6fb").opacity(0.7), 21)
        hill(0.86, 0.05, Color(hex: "#ffffff").opacity(0.9), 22)
        // Sapins.
        for (x, sc) in [(0.12, 1.0), (0.2, 0.7), (0.84, 0.9)] {
            let bx = w * x, by = h * 0.86, th = h * 0.12 * sc
            var t = Path()
            t.move(to: CGPoint(x: bx, y: by - th)); t.addLine(to: CGPoint(x: bx + th * 0.32, y: by)); t.addLine(to: CGPoint(x: bx - th * 0.32, y: by)); t.closeSubpath()
            g.fill(t, with: .color(Color(hex: "#2e5d7a").opacity(0.55)))
        }
    }

    private static func psy(_ g: inout GraphicsContext, _ s: CGSize) {
        let cols = ["#ff3cac", "#784ba0", "#2b86c5", "#00f5a0", "#f9f871", "#ff8c42"]
        let c = CGPoint(x: s.width * 0.5, y: s.height * 0.42)
        let maxR = max(s.width, s.height) * 0.9
        var r = maxR
        var i = 0
        while r > 8 {
            g.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r * 0.85, width: r * 2, height: r * 1.7)), with: .color(Color(hex: cols[i % cols.count]).opacity(0.13)))
            r -= maxR / 22; i += 1
        }
    }

    private static func weed(_ g: inout GraphicsContext, _ s: CGSize) {
        // Feuilles à 7 folioles en filigrane.
        for (i, (x, y, sc)) in [(0.15, 0.22, 1.0), (0.85, 0.5, 1.3), (0.3, 0.85, 1.1), (0.75, 0.12, 0.7)].enumerated() {
            var leaf = g
            leaf.translateBy(x: s.width * x, y: s.height * y)
            leaf.rotate(by: .radians(Double(i) * 0.7 - 0.6))
            let len = s.width * 0.18 * sc
            for k in 0..<7 {
                var l = leaf
                l.rotate(by: .radians((Double(k) - 3) * 0.42))
                let fl = len * (1 - abs(Double(k) - 3) * 0.18)
                var p = Path()
                p.move(to: .zero)
                p.addQuadCurve(to: CGPoint(x: 0, y: -fl), control: CGPoint(x: fl * 0.22, y: -fl * 0.5))
                p.addQuadCurve(to: .zero, control: CGPoint(x: -fl * 0.22, y: -fl * 0.5))
                l.fill(p, with: .color(Color(hex: "#9be15d").opacity(0.10)))
            }
        }
    }

    private static func cyber(_ g: inout GraphicsContext, _ s: CGSize) {
        let w = s.width, h = s.height, horizon = h * 0.72
        g.fill(Path(CGRect(origin: .zero, size: s)), with: .linearGradient(
            Gradient(colors: [Color(hex: "#07010f"), Color(hex: "#2a0a4a").opacity(0.8), Color(hex: "#ff2bd6").opacity(0.25)]),
            startPoint: .zero, endPoint: CGPoint(x: 0, y: horizon)))
        // Skyline.
        var x: CGFloat = 0
        var i = 0
        while x < w {
            let bw = w * CGFloat(0.05 + rnd(i, 31) * 0.07), bh = h * CGFloat(0.08 + rnd(i, 32) * 0.22)
            let r = CGRect(x: x, y: horizon - bh, width: bw, height: bh)
            g.fill(Path(r), with: .color(Color(hex: "#0d0420").opacity(0.95)))
            for j in 0..<Int(bh / 14) where rnd(i * 13 + j, 33) > 0.55 {
                g.fill(Path(CGRect(x: r.minX + 3, y: r.minY + CGFloat(j) * 14 + 4, width: bw - 6, height: 2)), with: .color(Color(hex: rnd(j, i) > 0.5 ? "#00f0ff" : "#ff2bd6").opacity(0.45)))
            }
            x += bw + 2; i += 1
        }
        // Sol en grille.
        g.fill(Path(CGRect(x: 0, y: horizon, width: w, height: h - horizon)), with: .color(Color(hex: "#05010f")))
        for k in 0...12 {
            let t = CGFloat(k) / 12, y = horizon + (h - horizon) * t * t
            g.stroke(Path { $0.move(to: CGPoint(x: 0, y: y)); $0.addLine(to: CGPoint(x: w, y: y)) }, with: .color(Color(hex: "#ff2bd6").opacity(0.4)), lineWidth: 1)
        }
        for k in -8...18 {
            g.stroke(Path { $0.move(to: CGPoint(x: w / 2, y: horizon)); $0.addLine(to: CGPoint(x: CGFloat(k) * w / 10, y: h)) }, with: .color(Color(hex: "#00f0ff").opacity(0.3)), lineWidth: 1)
        }
    }

    private static func leather(_ g: inout GraphicsContext, _ s: CGSize) {
        g.fill(Path(CGRect(origin: .zero, size: s)), with: .radialGradient(
            Gradient(colors: [Color(hex: "#6b3a1c"), Color(hex: "#2a160a")]), center: CGPoint(x: s.width / 2, y: s.height * 0.35), startRadius: 0, endRadius: s.height * 0.8))
        for i in 0..<5000 {
            let x = rnd(i, 41) * Double(s.width), y = rnd(i, 42) * Double(s.height), r = 1 + rnd(i, 43) * 2.6
            g.fill(Path(ellipseIn: CGRect(x: x, y: y, width: r, height: r * 0.8)), with: .color(rnd(i, 44) > 0.5 ? .black.opacity(0.16) : .white.opacity(0.05)))
        }
        // Surpiqûre sur le pourtour.
        let inset = CGRect(origin: .zero, size: s).insetBy(dx: 5, dy: 5)
        g.stroke(Path(roundedRect: inset, cornerRadius: 50), with: .color(Color(hex: "#f3d9a8").opacity(0.4)), style: StrokeStyle(lineWidth: 1.5, dash: [8, 6]))
    }

    /// Fond rayé vertical des listes groupées d'iOS 6.
    private static func pinstripe(_ g: inout GraphicsContext, _ s: CGSize) {
        g.fill(Path(CGRect(origin: .zero, size: s)), with: .color(Color(hex: "#cbd2d8")))
        var x: CGFloat = 0
        while x < s.width {
            g.fill(Path(CGRect(x: x, y: 0, width: 3, height: s.height)), with: .color(Color(hex: "#c5ccd4")))
            x += 7
        }
    }
}


// MARK: - 51.6 : décors Purple Drank, Aero Glass, Blanc / sable, Feu

extension ThemeSceneView {
    private static func r(_ i: Int, _ salt: Int) -> Double {
        var x = UInt64(truncatingIfNeeded: i &* 2_654_435_761 &+ salt &* 40_503)
        x ^= x >> 13; x = x &* 0x5bd1e995; x ^= x >> 15
        return Double(x % 10_000) / 10_000
    }

    /// Purple Drank : dégradé violet, liquide en vagues en bas, gobelet en filigrane, bulles.
    static func drank(_ g: inout GraphicsContext, _ s: CGSize) {
        let w = s.width, h = s.height
        g.fill(Path(CGRect(origin: .zero, size: s)), with: .linearGradient(
            Gradient(colors: [Color(hex: "#12061f"), Color(hex: "#2a0a4a"), Color(hex: "#4b1380")]),
            startPoint: .zero, endPoint: CGPoint(x: 0, y: h)))
        for (k, (y0, amp, c, o)) in [(0.70, 0.025, "#7a2fd1", 0.55), (0.78, 0.03, "#9b4dff", 0.5), (0.86, 0.02, "#5a1a9a", 0.8)].enumerated() {
            var p = Path(); p.move(to: CGPoint(x: 0, y: h))
            for i in 0...40 {
                let x = w * Double(i) / 40
                p.addLine(to: CGPoint(x: x, y: h * (y0 + amp * sin(Double(i) / 40 * .pi * 3 + Double(k)))))
            }
            p.addLine(to: CGPoint(x: w, y: h)); p.closeSubpath()
            g.fill(p, with: .color(Color(hex: c).opacity(o)))
        }
        // Gobelet stylisé
        let cw = w * 0.34, ch = h * 0.3, cx = w * 0.72, cy = h * 0.22
        var cup = Path()
        cup.move(to: CGPoint(x: cx - cw / 2, y: cy)); cup.addLine(to: CGPoint(x: cx + cw / 2, y: cy))
        cup.addLine(to: CGPoint(x: cx + cw * 0.36, y: cy + ch)); cup.addLine(to: CGPoint(x: cx - cw * 0.36, y: cy + ch)); cup.closeSubpath()
        g.fill(cup, with: .color(.white.opacity(0.06)))
        g.stroke(cup, with: .color(Color(hex: "#d9b8ff").opacity(0.22)), lineWidth: 2)
        var liquid = Path()
        liquid.move(to: CGPoint(x: cx - cw * 0.44, y: cy + ch * 0.35)); liquid.addLine(to: CGPoint(x: cx + cw * 0.44, y: cy + ch * 0.35))
        liquid.addLine(to: CGPoint(x: cx + cw * 0.36, y: cy + ch)); liquid.addLine(to: CGPoint(x: cx - cw * 0.36, y: cy + ch)); liquid.closeSubpath()
        g.fill(liquid, with: .color(Color(hex: "#9b4dff").opacity(0.22)))
        for i in 0..<26 {
            let rr = 2 + r(i, 3) * 7
            let rect = CGRect(x: w * r(i, 1), y: h * (0.35 + 0.6 * r(i, 2)), width: rr * 2, height: rr * 2)
            g.stroke(Path(ellipseIn: rect), with: .color(Color(hex: "#e2c8ff").opacity(0.18)), lineWidth: 1)
        }
    }

    /// Aero : fond lumineux façon Windows 7 (bleu ciel, halo, rubans de lumière vert-bleu).
    static func aero(_ g: inout GraphicsContext, _ s: CGSize) {
        let w = s.width, h = s.height
        g.fill(Path(CGRect(origin: .zero, size: s)), with: .linearGradient(
            Gradient(colors: [Color(hex: "#6fb6ec"), Color(hex: "#a5daf8"), Color(hex: "#e4f5ff")]),
            startPoint: .zero, endPoint: CGPoint(x: 0, y: h)))
        g.fill(Path(ellipseIn: CGRect(x: w * 0.15, y: h * 0.25, width: w * 0.9, height: w * 0.9)),
               with: .radialGradient(Gradient(colors: [.white.opacity(0.45), .white.opacity(0)]), center: CGPoint(x: w * 0.6, y: h * 0.25 + w * 0.45), startRadius: 0, endRadius: w * 0.45))
        for (k, (y0, c, o)) in [(0.55, "#7fe0c8", 0.35), (0.62, "#b6f0ff", 0.30), (0.70, "#4fd18b", 0.25)].enumerated() {
            var p = Path()
            p.move(to: CGPoint(x: -w * 0.1, y: h * (y0 + 0.08)))
            p.addCurve(to: CGPoint(x: w * 1.1, y: h * (y0 - 0.12)),
                       control1: CGPoint(x: w * 0.3, y: h * (y0 - 0.15 + 0.03 * Double(k))), control2: CGPoint(x: w * 0.65, y: h * (y0 + 0.12)))
            g.stroke(p, with: .color(Color(hex: c).opacity(o)), style: StrokeStyle(lineWidth: h * 0.03, lineCap: .round))
            g.stroke(p, with: .color(.white.opacity(o * 0.8)), style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
        }
    }

    /// Blanc / sable : blanc chaud et dunes douces en bas.
    static func dunes(_ g: inout GraphicsContext, _ s: CGSize) {
        let w = s.width, h = s.height
        g.fill(Path(CGRect(origin: .zero, size: s)), with: .linearGradient(
            Gradient(colors: [Color(hex: "#fffdf8"), Color(hex: "#fbf3e6")]), startPoint: .zero, endPoint: CGPoint(x: 0, y: h)))
        for (y0, amp, c) in [(0.78, 0.05, "#efdfc4"), (0.85, 0.04, "#e6cfa9"), (0.92, 0.03, "#d9bd90")] {
            var p = Path(); p.move(to: CGPoint(x: 0, y: h))
            p.addLine(to: CGPoint(x: 0, y: h * y0))
            p.addCurve(to: CGPoint(x: w, y: h * (y0 - amp * 0.5)),
                       control1: CGPoint(x: w * 0.35, y: h * (y0 - amp * 2)), control2: CGPoint(x: w * 0.6, y: h * (y0 + amp)))
            p.addLine(to: CGPoint(x: w, y: h)); p.closeSubpath()
            g.fill(p, with: .color(Color(hex: c).opacity(0.7)))
        }
        g.fill(Path(ellipseIn: CGRect(x: w * 0.68, y: h * 0.08, width: w * 0.2, height: w * 0.2)), with: .color(Color(hex: "#f3dcb4").opacity(0.55)))
    }

    /// Feu : nuit rougeoyante, flammes en bas de l'écran.
    static func fire(_ g: inout GraphicsContext, _ s: CGSize) {
        let w = s.width, h = s.height
        g.fill(Path(CGRect(origin: .zero, size: s)), with: .linearGradient(
            Gradient(stops: [.init(color: Color(hex: "#140603"), location: 0), .init(color: Color(hex: "#2a0904"), location: 0.55),
                             .init(color: Color(hex: "#7a1a05"), location: 0.85), .init(color: Color(hex: "#c23a0a"), location: 1)]),
            startPoint: .zero, endPoint: CGPoint(x: 0, y: h)))
        for (layer, (c, o, hgt)) in [("#ff3d00", 0.55, 0.26), ("#ff7a1f", 0.55, 0.19), ("#ffc04d", 0.6, 0.11)].enumerated() {
            var p = Path(); p.move(to: CGPoint(x: 0, y: h))
            let n = 14
            for i in 0...n {
                let x = w * Double(i) / Double(n)
                let peak = h * (1 - hgt * (0.55 + 0.45 * r(i, layer + 7)))
                let valley = h * (1 - hgt * 0.35)
                if i > 0 { p.addQuadCurve(to: CGPoint(x: x, y: valley), control: CGPoint(x: x - w / Double(n) / 2, y: peak)) }
                else { p.addLine(to: CGPoint(x: 0, y: valley)) }
            }
            p.addLine(to: CGPoint(x: w, y: h)); p.closeSubpath()
            g.fill(p, with: .color(Color(hex: c).opacity(o)))
        }
    }
}


// MARK: - 51.6 : décors Cuir noir, Bolide, Coucher de soleil, Bliss

extension ThemeSceneView {
    private static func q(_ i: Int, _ salt: Int) -> Double {
        var x = UInt64(truncatingIfNeeded: i &* 2_654_435_761 &+ salt &* 40_503)
        x ^= x >> 13; x = x &* 0x5bd1e995; x ^= x >> 15
        return Double(x % 10_000) / 10_000
    }

    /// Cuir noir grainé, éclairage doux en haut, surpiqûre ivoire sur le pourtour.
    static func blackLeather(_ g: inout GraphicsContext, _ s: CGSize) {
        g.fill(Path(CGRect(origin: .zero, size: s)), with: .radialGradient(
            Gradient(colors: [Color(hex: "#34302d"), Color(hex: "#0b0a09")]), center: CGPoint(x: s.width / 2, y: s.height * 0.3), startRadius: 0, endRadius: s.height * 0.85))
        for i in 0..<5200 {
            let x = q(i, 61) * Double(s.width), y = q(i, 62) * Double(s.height), r = 1 + q(i, 63) * 2.4
            g.fill(Path(ellipseIn: CGRect(x: x, y: y, width: r, height: r * 0.8)), with: .color(q(i, 64) > 0.5 ? .black.opacity(0.35) : .white.opacity(0.045)))
        }
        let inset = CGRect(origin: .zero, size: s).insetBy(dx: 5, dy: 5)
        g.stroke(Path(roundedRect: inset, cornerRadius: 50), with: .color(Color(hex: "#e6dfd3").opacity(0.35)), style: StrokeStyle(lineWidth: 1.5, dash: [8, 6]))
    }

    /// Rouge course, traits de vitesse, éclairs et damier d'arrivée en bas.
    static func racing(_ g: inout GraphicsContext, _ s: CGSize) {
        let w = s.width, h = s.height
        g.fill(Path(CGRect(origin: .zero, size: s)), with: .linearGradient(
            Gradient(colors: [Color(hex: "#3a0008"), Color(hex: "#8e0a17"), Color(hex: "#2a0306")]), startPoint: .zero, endPoint: CGPoint(x: w, y: h)))
        // Traits de vitesse.
        for i in 0..<38 {
            let y = q(i, 71) * h * 0.85, len = (0.2 + q(i, 72) * 0.5) * w, x = q(i, 73) * w
            g.stroke(Path { $0.move(to: CGPoint(x: x, y: y)); $0.addLine(to: CGPoint(x: x + len, y: y - len * 0.08)) },
                     with: .color(.white.opacity(0.05 + q(i, 74) * 0.08)), lineWidth: 1 + q(i, 75) * 2)
        }
        // Éclairs.
        func bolt(_ g: inout GraphicsContext, at c: CGPoint, scale k: CGFloat, opacity: Double) {
            let pts: [CGPoint] = [(0, 0), (0.45, 0), (0.25, 0.42), (0.62, 0.42), (0.05, 1.1), (0.22, 0.55), (-0.12, 0.55)]
                .map { CGPoint(x: c.x + $0.0 * k, y: c.y + $0.1 * k) }
            var p = Path(); p.addLines(pts); p.closeSubpath()
            var layer = g
            layer.opacity = opacity
            layer.fill(p, with: .linearGradient(Gradient(colors: [Color(hex: "#fff07a"), Color(hex: "#ff9a00")]), startPoint: pts[0], endPoint: pts[4]))
        }
        bolt(&g, at: CGPoint(x: w * 0.68, y: h * 0.12), scale: w * 0.42, opacity: 0.2)
        bolt(&g, at: CGPoint(x: w * 0.06, y: h * 0.46), scale: w * 0.26, opacity: 0.12)
        // Damier d'arrivée.
        let cell = max(14, w / 14), top = h - cell * 3
        for r in 0..<3 {
            for c in 0..<Int(w / cell) + 1 {
                if (r + c) % 2 == 0 {
                    g.fill(Path(CGRect(x: CGFloat(c) * cell, y: top + CGFloat(r) * cell, width: cell, height: cell)), with: .color(.white.opacity(0.16)))
                } else {
                    g.fill(Path(CGRect(x: CGFloat(c) * cell, y: top + CGFloat(r) * cell, width: cell, height: cell)), with: .color(.black.opacity(0.35)))
                }
            }
        }
    }

    /// Coucher de soleil sur la mer : ciel en dégradé, soleil posé sur l'horizon, reflets.
    static func dusk(_ g: inout GraphicsContext, _ s: CGSize) {
        let w = s.width, h = s.height, horizon = h * 0.68
        g.fill(Path(CGRect(x: 0, y: 0, width: w, height: horizon)), with: .linearGradient(
            Gradient(stops: [.init(color: Color(hex: "#1d1446"), location: 0), .init(color: Color(hex: "#5b2a7a"), location: 0.35),
                             .init(color: Color(hex: "#d4506b"), location: 0.65), .init(color: Color(hex: "#ff9a4d"), location: 0.88),
                             .init(color: Color(hex: "#ffd27a"), location: 1)]),
            startPoint: .zero, endPoint: CGPoint(x: 0, y: horizon)))
        let r = w * 0.26
        g.fill(Path(ellipseIn: CGRect(x: w / 2 - r * 1.8, y: horizon - r * 1.8, width: r * 3.6, height: r * 3.6)),
               with: .radialGradient(Gradient(colors: [Color(hex: "#ffd27a").opacity(0.55), .clear]), center: CGPoint(x: w / 2, y: horizon), startRadius: r * 0.6, endRadius: r * 1.8))
        g.fill(Path(ellipseIn: CGRect(x: w / 2 - r, y: horizon - r, width: r * 2, height: r * 2)),
               with: .linearGradient(Gradient(colors: [Color(hex: "#fff1b0"), Color(hex: "#ff8a3d")]), startPoint: CGPoint(x: 0, y: horizon - r), endPoint: CGPoint(x: 0, y: horizon)))
        // Nuages fins.
        for i in 0..<7 {
            let y = horizon * (0.25 + q(i, 81) * 0.6), cw = w * (0.3 + q(i, 82) * 0.5), x = q(i, 83) * w - cw / 3
            g.fill(Path(roundedRect: CGRect(x: x, y: y, width: cw, height: 5 + q(i, 84) * 6), cornerRadius: 6), with: .color(Color(hex: "#ffb3a0").opacity(0.18)))
        }
        // Mer.
        g.fill(Path(CGRect(x: 0, y: horizon, width: w, height: h - horizon)), with: .linearGradient(
            Gradient(colors: [Color(hex: "#5a2a5e"), Color(hex: "#1d0f2e")]), startPoint: CGPoint(x: 0, y: horizon), endPoint: CGPoint(x: 0, y: h)))
        for i in 0..<26 {
            let y = horizon + 6 + Double(i) * (h - horizon) / 26, spread = r * (0.5 + Double(i) * 0.05)
            let x = w / 2 - spread / 2 + (q(i, 85) - 0.5) * 20
            g.fill(Path(roundedRect: CGRect(x: x, y: y, width: spread * (0.4 + q(i, 86) * 0.6), height: 2.5), cornerRadius: 1.2),
                   with: .color(Color(hex: "#ffc070").opacity(0.55 - Double(i) * 0.018)))
        }
        g.fill(Path(CGRect(x: 0, y: h * 0.55, width: w, height: h * 0.45)), with: .linearGradient(
            Gradient(colors: [.clear, Color(hex: "#1d0f2e").opacity(0.55)]), startPoint: CGPoint(x: 0, y: h * 0.55), endPoint: CGPoint(x: 0, y: h)))
    }

    /// Colline verte sous un ciel bleu, nuages doux (dessin original).
    static func bliss(_ g: inout GraphicsContext, _ s: CGSize) {
        let w = s.width, h = s.height
        g.fill(Path(CGRect(origin: .zero, size: s)), with: .linearGradient(
            Gradient(colors: [Color(hex: "#2a6fdb"), Color(hex: "#5aa9ff"), Color(hex: "#b9dcff")]), startPoint: .zero, endPoint: CGPoint(x: 0, y: h * 0.7)))
        for i in 0..<9 {
            let cx = q(i, 91) * w, cy = h * (0.08 + q(i, 92) * 0.38), cw = w * (0.18 + q(i, 93) * 0.25)
            for k in 0..<4 {
                let dx = (Double(k) - 1.5) * cw * 0.28, ch = cw * (0.32 + q(i * 7 + k, 94) * 0.2)
                g.fill(Path(ellipseIn: CGRect(x: cx + dx - cw * 0.25, y: cy - ch / 2 - (k == 1 || k == 2 ? ch * 0.25 : 0), width: cw * 0.5, height: ch)),
                       with: .color(.white.opacity(0.55)))
            }
        }
        // Colline du fond, puis colline principale.
        var back = Path()
        back.move(to: CGPoint(x: 0, y: h * 0.70))
        back.addCurve(to: CGPoint(x: w, y: h * 0.62), control1: CGPoint(x: w * 0.35, y: h * 0.58), control2: CGPoint(x: w * 0.7, y: h * 0.70))
        back.addLine(to: CGPoint(x: w, y: h)); back.addLine(to: CGPoint(x: 0, y: h)); back.closeSubpath()
        g.fill(back, with: .linearGradient(Gradient(colors: [Color(hex: "#4f9a3a"), Color(hex: "#2f6b22")]), startPoint: CGPoint(x: 0, y: h * 0.6), endPoint: CGPoint(x: 0, y: h)))
        var hill = Path()
        hill.move(to: CGPoint(x: 0, y: h * 0.80))
        hill.addCurve(to: CGPoint(x: w, y: h * 0.74), control1: CGPoint(x: w * 0.3, y: h * 0.62), control2: CGPoint(x: w * 0.62, y: h * 0.64))
        hill.addLine(to: CGPoint(x: w, y: h)); hill.addLine(to: CGPoint(x: 0, y: h)); hill.closeSubpath()
        g.fill(hill, with: .linearGradient(Gradient(colors: [Color(hex: "#8fd14f"), Color(hex: "#4f9a2a"), Color(hex: "#2e6a1a")]),
                                           startPoint: CGPoint(x: w * 0.3, y: h * 0.66), endPoint: CGPoint(x: w * 0.5, y: h)))
        // Reflet lumineux sur le sommet.
        g.fill(hill, with: .radialGradient(Gradient(colors: [Color.white.opacity(0.22), .clear]), center: CGPoint(x: w * 0.45, y: h * 0.68), startRadius: 0, endRadius: w * 0.5))
    }
}
