// Génère les images du logo TakoLogs (cloche) : icône d'onglet, icônes des thèmes.
// Usage : swift tools/render_logo.swift <dossier Assets.xcassets>
import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
import CoreText

func color(_ hex: String, _ a: CGFloat = 1) -> CGColor {
    var v: UInt64 = 0
    Scanner(string: hex.replacingOccurrences(of: "#", with: "")).scanHexInt64(&v)
    return CGColor(srgbRed: CGFloat((v >> 16) & 255) / 255, green: CGFloat((v >> 8) & 255) / 255, blue: CGFloat(v & 255) / 255, alpha: a)
}

func smooth(_ x: Double) -> Double { let c = min(max(x, 0), 1); return c * c * (3 - 2 * c) }

/// Cloche du logo, coordonnées 0…1 (y vers le bas), identique à LaunchIntro.
func bellPath(in r: CGRect) -> CGPath {
    let n = 64
    let pts: [CGPoint] = (0..<n).map { i in
        let u = Double(i) / Double(n - 1)
        let peak = 0.42
        let h = u < peak ? smooth(u / peak) : smooth((1 - u) / (1 - peak))
        return CGPoint(x: r.minX + (0.17 + 0.66 * u) * r.width, y: r.minY + (0.64 - 0.35 * h) * r.height)
    }
    let p = CGMutablePath()
    p.move(to: pts[0])
    for i in 1..<n {
        let mid = CGPoint(x: (pts[i - 1].x + pts[i].x) / 2, y: (pts[i - 1].y + pts[i].y) / 2)
        p.addQuadCurve(to: mid, control: pts[i - 1])
    }
    p.addLine(to: pts[n - 1])
    return p
}

func makeContext(_ w: Int, _ h: Int) -> CGContext {
    let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    // Repère en haut à gauche, comme les coordonnées du logo.
    ctx.translateBy(x: 0, y: CGFloat(h)); ctx.scaleBy(x: 1, y: -1)
    return ctx
}

func write(_ ctx: CGContext, _ path: String) {
    let url = URL(fileURLWithPath: path)
    try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, ctx.makeImage()!, nil)
    CGImageDestinationFinalize(dest)
}

func writeJSON(_ obj: Any, _ path: String) {
    let d = try! JSONSerialization.data(withJSONObject: obj, options: [.sortedKeys])
    try! d.write(to: URL(fileURLWithPath: path))
}

// MARK: Icône de l'onglet (image modèle : seul l'alpha compte)

func tabLogo(_ assets: String) {
    let dir = assets + "/TabLogo.imageset"
    var images: [[String: String]] = []
    for scale in [1, 2, 3] {
        let s = 25 * scale
        let ctx = makeContext(s, s)
        // La cloche occupe la largeur de l'icône (le carré de fond n'apparaît pas dans un onglet).
        let r = CGRect(x: -CGFloat(s) * 0.16, y: -CGFloat(s) * 0.02, width: CGFloat(s) * 1.32, height: CGFloat(s) * 1.32)
        ctx.addPath(bellPath(in: r))
        ctx.setStrokeColor(color("#000000")); ctx.setLineWidth(CGFloat(s) * 0.13); ctx.setLineCap(.round); ctx.setLineJoin(.round)
        ctx.strokePath()
        let name = "TabLogo@\(scale)x.png"
        write(ctx, dir + "/" + name)
        images.append(["filename": name, "idiom": "universal", "scale": "\(scale)x"])
    }
    writeJSON(["images": images, "info": ["author": "xcode", "version": 1], "properties": ["template-rendering-intent": "template"]], dir + "/Contents.json")
}

// MARK: Icônes des thèmes

enum Deco { case none, rainbow, stars, snow, leaf, neonGrid, stitch, gloss, swirl
    // v51.3 : décors des anciennes icônes « pieuvre », redessinées avec la courbe
    case sparkles, sunset, starfield, scales, moon, bubbles, hearts, matrix, periodic, festive
    // v51.6 : Purple Drank, Aero Glass, Blanc / sable, Feu
    case cup, aero, dune, flames
    // v51.7 : Cuir noir, Bolide, Coucher de soleil, Bliss
    case stitchDark, racing, dusk, hill
    // v60.0 : Rétro 1 bit, Léopard, Encyclopédie, Archives, Futuriste
    case pixel, leopard, wikiHex, ledger, horizon }

struct IconSpec {
    var name: String
    var top: String
    var bottom: String
    var line: String
    var deco: Deco
    /// v60.0 : > 0 = dessiné à cette résolution puis agrandi sans lissage (pixel art).
    var pixel = 0
}

func rnd(_ i: Int, _ salt: Int) -> CGFloat {
    var x = UInt64(truncatingIfNeeded: i &* 2_654_435_761 &+ salt &* 40_503)
    x ^= x >> 13; x = x &* 0x5bd1e995; x ^= x >> 15
    return CGFloat(x % 10_000) / 10_000
}

let cursorBits = ["#..........", "##.........", "#o#........", "#oo#.......", "#ooo#......", "#oooo#.....", "#ooooo#....", "#oooooo#...",
                  "#ooooooo#..", "#oooooooo#.", "#ooooo#####", "#oo#oo#....", "#o#.#oo#...", "##..#oo#...", "#....#oo#..", ".....####.."]

func drawDeco(_ ctx: CGContext, _ d: Deco, size s: CGFloat) {
    switch d {
    case .none: break
    case .rainbow:
        let cols = ["#e40303", "#ff8c00", "#ffed00", "#008026", "#004dff", "#750787"]
        let h = s / CGFloat(cols.count)
        for (i, c) in cols.enumerated() { ctx.setFillColor(color(c)); ctx.fill(CGRect(x: 0, y: CGFloat(i) * h, width: s, height: h + 1)) }
        ctx.setFillColor(color("#000000", 0.18)); ctx.fill(CGRect(x: 0, y: 0, width: s, height: s))
    case .stars:
        var g = SystemRandomNumberGenerator()
        for _ in 0..<70 {
            let x = CGFloat.random(in: 0...s, using: &g), y = CGFloat.random(in: 0...s, using: &g), r = CGFloat.random(in: 1.5...5, using: &g)
            ctx.setFillColor(color("#ffffff", CGFloat.random(in: 0.35...0.95, using: &g))); ctx.fillEllipse(in: CGRect(x: x, y: y, width: r, height: r))
        }
        ctx.setFillColor(color("#d9dde8", 0.9)); ctx.fillEllipse(in: CGRect(x: s * 0.66, y: s * 0.1, width: s * 0.2, height: s * 0.2))
    case .snow:
        var g = SystemRandomNumberGenerator()
        for _ in 0..<55 {
            let x = CGFloat.random(in: 0...s, using: &g), y = CGFloat.random(in: 0...s, using: &g), r = CGFloat.random(in: 4...12, using: &g)
            ctx.setFillColor(color("#ffffff", CGFloat.random(in: 0.4...0.9, using: &g))); ctx.fillEllipse(in: CGRect(x: x, y: y, width: r, height: r))
        }
        ctx.setFillColor(color("#ffffff", 0.85)); ctx.fill(CGRect(x: 0, y: s * 0.84, width: s, height: s * 0.16))
    case .leaf:
        ctx.saveGState()
        ctx.translateBy(x: s * 0.78, y: s * 0.8)
        for i in 0..<7 {
            ctx.saveGState()
            ctx.rotate(by: (CGFloat(i) - 3) * 0.42)
            let p = CGMutablePath()
            p.move(to: .zero)
            p.addQuadCurve(to: CGPoint(x: 0, y: -s * 0.2), control: CGPoint(x: s * 0.04, y: -s * 0.1))
            p.addQuadCurve(to: .zero, control: CGPoint(x: -s * 0.04, y: -s * 0.1))
            ctx.addPath(p); ctx.setFillColor(color("#c8f7a0", 0.5)); ctx.fillPath()
            ctx.restoreGState()
        }
        ctx.restoreGState()
    case .neonGrid:
        ctx.setStrokeColor(color("#ff2bd6", 0.45)); ctx.setLineWidth(3)
        for i in 0...10 {
            let y = s * 0.7 + CGFloat(i * i) * s * 0.003
            ctx.move(to: CGPoint(x: 0, y: y)); ctx.addLine(to: CGPoint(x: s, y: y))
        }
        for i in -6...16 {
            ctx.move(to: CGPoint(x: s / 2, y: s * 0.7)); ctx.addLine(to: CGPoint(x: CGFloat(i) * s / 10, y: s))
        }
        ctx.strokePath()
    case .stitch:
        // Couture sellier sur le bord, grain de cuir.
        var g = SystemRandomNumberGenerator()
        for _ in 0..<2600 {
            let x = CGFloat.random(in: 0...s, using: &g), y = CGFloat.random(in: 0...s, using: &g)
            ctx.setFillColor(color(Bool.random(using: &g) ? "#000000" : "#ffffff", 0.05)); ctx.fillEllipse(in: CGRect(x: x, y: y, width: 6, height: 6))
        }
        ctx.setStrokeColor(color("#f3d9a8", 0.9)); ctx.setLineWidth(5); ctx.setLineDash(phase: 0, lengths: [22, 14])
        ctx.addPath(CGPath(roundedRect: CGRect(x: s * 0.07, y: s * 0.07, width: s * 0.86, height: s * 0.86), cornerWidth: s * 0.16, cornerHeight: s * 0.16, transform: nil))
        ctx.strokePath(); ctx.setLineDash(phase: 0, lengths: [])
    case .gloss:
        // Reflet brillant façon icônes « skeuomorphes ».
        ctx.saveGState()
        let p = CGMutablePath()
        p.move(to: .zero); p.addLine(to: CGPoint(x: s, y: 0)); p.addLine(to: CGPoint(x: s, y: s * 0.42))
        p.addQuadCurve(to: CGPoint(x: 0, y: s * 0.42), control: CGPoint(x: s / 2, y: s * 0.56)); p.closeSubpath()
        ctx.addPath(p); ctx.clip()
        let grad = CGGradient(colorsSpace: nil, colors: [color("#ffffff", 0.55), color("#ffffff", 0.08)] as CFArray, locations: [0, 1])!
        ctx.drawLinearGradient(grad, start: .zero, end: CGPoint(x: 0, y: s * 0.5), options: [])
        ctx.restoreGState()
    case .sparkles:
        var g = SystemRandomNumberGenerator()
        for _ in 0..<9 {
            let c = CGPoint(x: CGFloat.random(in: s*0.08...s*0.92, using: &g), y: CGFloat.random(in: s*0.08...s*0.92, using: &g))
            let r = CGFloat.random(in: s*0.012...s*0.03, using: &g)
            let p = CGMutablePath()
            p.move(to: CGPoint(x: c.x, y: c.y - r*2)); p.addQuadCurve(to: CGPoint(x: c.x + r*2, y: c.y), control: c)
            p.addQuadCurve(to: CGPoint(x: c.x, y: c.y + r*2), control: c); p.addQuadCurve(to: CGPoint(x: c.x - r*2, y: c.y), control: c)
            p.addQuadCurve(to: CGPoint(x: c.x, y: c.y - r*2), control: c)
            ctx.addPath(p); ctx.setFillColor(color("#ffffff", 0.85)); ctx.fillPath()
        }
    case .sunset:
        // Soleil rayé façon rétro + deux palmiers.
        let sun = CGRect(x: s*0.2, y: s*0.28, width: s*0.6, height: s*0.6)
        ctx.saveGState(); ctx.addEllipse(in: sun); ctx.clip()
        let g2 = CGGradient(colorsSpace: nil, colors: [color("#ffe29a"), color("#ff6f91")] as CFArray, locations: [0, 1])!
        ctx.drawLinearGradient(g2, start: CGPoint(x: 0, y: sun.minY), end: CGPoint(x: 0, y: sun.maxY), options: [])
        ctx.setFillColor(color("#4a1d5e", 0.55))
        for i in 0..<6 { let y = sun.midY + CGFloat(i) * s * 0.05; ctx.fill(CGRect(x: 0, y: y, width: s, height: s * 0.012 * CGFloat(i + 1))) }
        ctx.restoreGState()
        for (x, flip) in [(s*0.1, CGFloat(1)), (s*0.9, CGFloat(-1))] {
            ctx.setStrokeColor(color("#1a0b24")); ctx.setLineWidth(s*0.022); ctx.setLineCap(.round)
            ctx.move(to: CGPoint(x: x, y: s)); ctx.addQuadCurve(to: CGPoint(x: x + flip*s*0.06, y: s*0.45), control: CGPoint(x: x - flip*s*0.03, y: s*0.7)); ctx.strokePath()
            for k in 0..<5 {
                let a = (CGFloat(k) - 2) * 0.55
                ctx.move(to: CGPoint(x: x + flip*s*0.06, y: s*0.45))
                ctx.addQuadCurve(to: CGPoint(x: x + flip*s*0.06 + cos(a)*s*0.16*(k % 2 == 0 ? 1 : -1), y: s*0.45 + sin(abs(a))*s*0.1 + s*0.02),
                                 control: CGPoint(x: x + flip*s*0.06 + cos(a)*s*0.08*(k % 2 == 0 ? 1 : -1), y: s*0.4))
                ctx.setLineWidth(s*0.016); ctx.strokePath()
            }
        }
    case .starfield:
        var g = SystemRandomNumberGenerator()
        for _ in 0..<110 {
            let x = CGFloat.random(in: 0...s, using: &g), y = CGFloat.random(in: 0...s, using: &g), r = CGFloat.random(in: 1.2...4, using: &g)
            ctx.setFillColor(color("#ffffff", CGFloat.random(in: 0.25...0.9, using: &g))); ctx.fillEllipse(in: CGRect(x: x, y: y, width: r, height: r))
        }
    case .scales:
        // Écailles dorées (motif seigaiha) dans le bas de l'icône.
        ctx.setStrokeColor(color("#d4a84a", 0.35)); ctx.setLineWidth(s*0.006)
        let r = s * 0.07
        var row = 0
        var y = s * 0.62
        while y < s + r {
            var x = row % 2 == 0 ? 0 : r
            while x < s + r {
                for k in 1...3 { let rr = r * CGFloat(k) / 3; ctx.addArc(center: CGPoint(x: x, y: y), radius: rr, startAngle: .pi, endAngle: 0, clockwise: false) ; ctx.strokePath() }
                x += r * 2
            }
            y += r * 0.55; row += 1
        }
    case .moon:
        var g = SystemRandomNumberGenerator()
        for _ in 0..<30 {
            let x = CGFloat.random(in: 0...s, using: &g), y = CGFloat.random(in: 0...s, using: &g)
            ctx.setFillColor(color("#ffb46b", CGFloat.random(in: 0.2...0.6, using: &g))); ctx.fillEllipse(in: CGRect(x: x, y: y, width: 4, height: 4))
        }
        ctx.setFillColor(color("#e8823a")); ctx.fillEllipse(in: CGRect(x: s*0.7, y: s*0.08, width: s*0.2, height: s*0.2))
    case .bubbles:
        var g = SystemRandomNumberGenerator()
        ctx.setLineWidth(s*0.006)
        for _ in 0..<18 {
            let r = CGFloat.random(in: s*0.012...s*0.035, using: &g)
            let x = CGFloat.random(in: s*0.05...s*0.95, using: &g), y = CGFloat.random(in: s*0.05...s*0.95, using: &g)
            ctx.setStrokeColor(color("#8ff0cf", 0.45)); ctx.strokeEllipse(in: CGRect(x: x, y: y, width: r*2, height: r*2))
        }
    case .hearts:
        for (cx, cy, r, a) in [(0.18, 0.18, 0.05, 0.5), (0.84, 0.24, 0.035, 0.45), (0.15, 0.82, 0.04, 0.4), (0.82, 0.8, 0.055, 0.5)] as [(CGFloat, CGFloat, CGFloat, CGFloat)] {
            let c = CGPoint(x: cx*s, y: cy*s), w = r*s
            let p = CGMutablePath()
            p.move(to: CGPoint(x: c.x, y: c.y + w))
            p.addCurve(to: CGPoint(x: c.x - w, y: c.y - w*0.3), control1: CGPoint(x: c.x - w*0.4, y: c.y + w*0.6), control2: CGPoint(x: c.x - w, y: c.y + w*0.2))
            p.addArc(center: CGPoint(x: c.x - w*0.5, y: c.y - w*0.3), radius: w*0.5, startAngle: .pi, endAngle: 0, clockwise: false)
            p.addArc(center: CGPoint(x: c.x + w*0.5, y: c.y - w*0.3), radius: w*0.5, startAngle: .pi, endAngle: 0, clockwise: false)
            p.addCurve(to: CGPoint(x: c.x, y: c.y + w), control1: CGPoint(x: c.x + w, y: c.y + w*0.2), control2: CGPoint(x: c.x + w*0.4, y: c.y + w*0.6))
            ctx.addPath(p); ctx.setFillColor(color("#ffd1e3", a)); ctx.fillPath()
        }
    case .matrix:
        var g = SystemRandomNumberGenerator()
        let glyphs = Array("01アイウエオカキクケコサシスセソ23456789")
        let font = CTFontCreateWithName("Menlo" as CFString, s*0.035, nil)
        ctx.saveGState(); ctx.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
        for col in 0..<16 {
            let x = CGFloat(col) * s / 16 + s*0.01
            let len = Int.random(in: 6...20, using: &g)
            let y0 = CGFloat.random(in: -s*0.3...s*0.5, using: &g)
            for k in 0..<len {
                let a = CGFloat(k) / CGFloat(len)
                let str = NSAttributedString(string: String(glyphs.randomElement(using: &g)!),
                                             attributes: [NSAttributedString.Key(kCTFontAttributeName as String): font,
                                                          NSAttributedString.Key(kCTForegroundColorAttributeName as String): color("#3cff8f", 0.15 + 0.6*a)])
                ctx.textPosition = CGPoint(x: x, y: y0 + CGFloat(k) * s*0.045)
                CTLineDraw(CTLineCreateWithAttributedString(str), ctx)
            }
        }
        ctx.restoreGState()
    case .periodic:
        // Case du tableau périodique « Tk 81 ».
        let r = CGRect(x: s*0.1, y: s*0.1, width: s*0.8, height: s*0.8)
        ctx.setStrokeColor(color("#d9ffe0", 0.9)); ctx.setLineWidth(s*0.018)
        ctx.addPath(CGPath(roundedRect: r, cornerWidth: s*0.05, cornerHeight: s*0.05, transform: nil)); ctx.strokePath()
        ctx.setFillColor(color("#0b2a12", 0.35)); ctx.addPath(CGPath(roundedRect: r, cornerWidth: s*0.05, cornerHeight: s*0.05, transform: nil)); ctx.fillPath()
        let font = CTFontCreateWithName("HelveticaNeue-Bold" as CFString, s*0.075, nil)
        ctx.saveGState(); ctx.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
        for (txt, x) in [("Tk", r.minX + s*0.04), ("81", r.maxX - s*0.14)] {
            let str = NSAttributedString(string: txt, attributes: [NSAttributedString.Key(kCTFontAttributeName as String): font,
                                                                   NSAttributedString.Key(kCTForegroundColorAttributeName as String): color("#d9ffe0")])
            ctx.textPosition = CGPoint(x: x, y: r.minY + s*0.1)
            CTLineDraw(CTLineCreateWithAttributedString(str), ctx)
        }
        ctx.restoreGState()
    case .festive:
        var g = SystemRandomNumberGenerator()
        for _ in 0..<60 {
            let x = CGFloat.random(in: 0...s, using: &g), y = CGFloat.random(in: 0...s, using: &g), r = CGFloat.random(in: 2...6, using: &g)
            ctx.setFillColor(color("#ffffff", CGFloat.random(in: 0.3...0.85, using: &g))); ctx.fillEllipse(in: CGRect(x: x, y: y, width: r, height: r))
        }
        // Étoile dorée
        let c = CGPoint(x: s*0.8, y: s*0.2), R = s*0.07, r2 = R*0.45
        let p = CGMutablePath()
        for i in 0..<10 {
            let a = -CGFloat.pi/2 + CGFloat(i) * .pi / 5, rr = i % 2 == 0 ? R : r2
            let pt = CGPoint(x: c.x + cos(a)*rr, y: c.y + sin(a)*rr)
            if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        p.closeSubpath(); ctx.addPath(p); ctx.setFillColor(color("#ffd34d")); ctx.fillPath()
    case .cup:
        ctx.setFillColor(color("#9b4dff", 0.55)); ctx.fill(CGRect(x: 0, y: s * 0.72, width: s, height: s * 0.28))
        ctx.setFillColor(color("#c58bff", 0.35)); ctx.fill(CGRect(x: 0, y: s * 0.68, width: s, height: s * 0.05))
        var g = SystemRandomNumberGenerator()
        for _ in 0..<26 {
            let x = CGFloat.random(in: 0...s, using: &g), y = CGFloat.random(in: s * 0.3...s, using: &g), r = CGFloat.random(in: 8...26, using: &g)
            ctx.setStrokeColor(color("#ecd6ff", 0.45)); ctx.setLineWidth(3); ctx.strokeEllipse(in: CGRect(x: x, y: y, width: r, height: r))
        }
    case .aero:
        for (i, c) in ["#7fe0c8", "#b6f0ff", "#4fd18b"].enumerated() {
            let p = CGMutablePath()
            let y0 = s * (0.62 + CGFloat(i) * 0.08)
            p.move(to: CGPoint(x: -s * 0.1, y: y0 + s * 0.1))
            p.addCurve(to: CGPoint(x: s * 1.1, y: y0 - s * 0.15), control1: CGPoint(x: s * 0.3, y: y0 - s * 0.2), control2: CGPoint(x: s * 0.65, y: y0 + s * 0.15))
            ctx.addPath(p); ctx.setStrokeColor(color(c, 0.45)); ctx.setLineWidth(s * 0.05); ctx.setLineCap(.round); ctx.strokePath()
        }
        let gl = CGGradient(colorsSpace: nil, colors: [color("#ffffff", 0.55), color("#ffffff", 0.0)] as CFArray, locations: [0, 1])!
        ctx.saveGState(); ctx.addRect(CGRect(x: 0, y: 0, width: s, height: s * 0.48)); ctx.clip()
        ctx.drawLinearGradient(gl, start: .zero, end: CGPoint(x: 0, y: s * 0.48), options: []); ctx.restoreGState()
    case .dune:
        for (y0, c) in [(0.72, "#efdfc4"), (0.8, "#e6cfa9"), (0.88, "#d9bd90")] {
            let p = CGMutablePath()
            p.move(to: CGPoint(x: 0, y: s)); p.addLine(to: CGPoint(x: 0, y: s * y0))
            p.addCurve(to: CGPoint(x: s, y: s * (y0 - 0.03)), control1: CGPoint(x: s * 0.35, y: s * (y0 - 0.1)), control2: CGPoint(x: s * 0.6, y: s * (y0 + 0.05)))
            p.addLine(to: CGPoint(x: s, y: s)); p.closeSubpath()
            ctx.addPath(p); ctx.setFillColor(color(c)); ctx.fillPath()
        }
        ctx.setFillColor(color("#e9c98f", 0.8)); ctx.fillEllipse(in: CGRect(x: s * 0.68, y: s * 0.1, width: s * 0.18, height: s * 0.18))
    case .flames:
        for (k, (c, hgt)) in [("#ff3d00", 0.42), ("#ff7a1f", 0.3), ("#ffc04d", 0.18)].enumerated() {
            let p = CGMutablePath(); p.move(to: CGPoint(x: 0, y: s))
            let n = 7
            p.addLine(to: CGPoint(x: 0, y: s * (1 - hgt * 0.4)))
            for i in 1...n {
                let x = s * CGFloat(i) / CGFloat(n)
                let peak = s * (1 - CGFloat(hgt) * (0.7 + 0.3 * CGFloat((i * 7 + k * 3) % 5) / 4))
                p.addQuadCurve(to: CGPoint(x: x, y: s * (1 - hgt * 0.4)), control: CGPoint(x: x - s / CGFloat(n) / 2, y: peak))
            }
            p.addLine(to: CGPoint(x: s, y: s)); p.closeSubpath()
            ctx.addPath(p); ctx.setFillColor(color(c, 0.85)); ctx.fillPath()
        }
    case .stitchDark:
        var g = SystemRandomNumberGenerator()
        for _ in 0..<2600 {
            let x = CGFloat.random(in: 0...s, using: &g), y = CGFloat.random(in: 0...s, using: &g)
            ctx.setFillColor(color(Bool.random(using: &g) ? "#000000" : "#ffffff", 0.045)); ctx.fillEllipse(in: CGRect(x: x, y: y, width: 6, height: 6))
        }
        ctx.setStrokeColor(color("#d9d4cc", 0.85)); ctx.setLineWidth(5); ctx.setLineDash(phase: 0, lengths: [22, 14])
        ctx.addPath(CGPath(roundedRect: CGRect(x: s * 0.07, y: s * 0.07, width: s * 0.86, height: s * 0.86), cornerWidth: s * 0.16, cornerHeight: s * 0.16, transform: nil))
        ctx.strokePath(); ctx.setLineDash(phase: 0, lengths: [])
    case .racing:
        // Damier en bas + éclair doré.
        let n = 12, c = s / CGFloat(n)
        for row in 0..<2 { for col in 0..<n where (row + col) % 2 == 0 {
            ctx.setFillColor(color("#ffffff", 0.85)); ctx.fill(CGRect(x: CGFloat(col) * c, y: s - CGFloat(row + 1) * c, width: c, height: c))
        } }
        ctx.setFillColor(color("#000000", 0.6))
        for row in 0..<2 { for col in 0..<n where (row + col) % 2 == 1 { ctx.fill(CGRect(x: CGFloat(col) * c, y: s - CGFloat(row + 1) * c, width: c, height: c)) } }
        let pts: [CGPoint] = [(0.62, 0.06), (0.86, 0.06), (0.75, 0.26), (0.92, 0.26), (0.6, 0.6), (0.69, 0.34), (0.52, 0.34)].map { CGPoint(x: $0.0 * s, y: $0.1 * s) }
        let p = CGMutablePath(); p.addLines(between: pts); p.closeSubpath()
        ctx.addPath(p); ctx.setFillColor(color("#ffcf26", 0.9)); ctx.fillPath()
    case .dusk:
        let sun = CGRect(x: s * 0.28, y: s * 0.5, width: s * 0.44, height: s * 0.44)
        ctx.setFillColor(color("#ffb45c", 0.95)); ctx.fillEllipse(in: sun)
        ctx.setFillColor(color("#ffd8a0", 0.35)); ctx.fillEllipse(in: sun.insetBy(dx: -s * 0.05, dy: -s * 0.05))
        let sea = CGGradient(colorsSpace: nil, colors: [color("#5a2a4a"), color("#1d0f2e")] as CFArray, locations: [0, 1])!
        ctx.saveGState(); ctx.clip(to: CGRect(x: 0, y: s * 0.72, width: s, height: s * 0.28))
        ctx.drawLinearGradient(sea, start: CGPoint(x: 0, y: s * 0.72), end: CGPoint(x: 0, y: s), options: []); ctx.restoreGState()
        ctx.setFillColor(color("#ffb45c", 0.5))
        for i in 0..<5 { let w = s * (0.36 - CGFloat(i) * 0.06); ctx.fill(CGRect(x: s / 2 - w / 2, y: s * (0.76 + CGFloat(i) * 0.045), width: w, height: s * 0.012)) }
    case .hill:
        // Colline verte originale sous un ciel bleu, nuages.
        for (cx, cy, r) in [(0.22, 0.2, 0.09), (0.32, 0.18, 0.11), (0.42, 0.21, 0.08), (0.74, 0.3, 0.07), (0.82, 0.28, 0.09)] as [(CGFloat, CGFloat, CGFloat)] {
            ctx.setFillColor(color("#ffffff", 0.85)); ctx.fillEllipse(in: CGRect(x: (cx - r) * s, y: (cy - r * 0.6) * s, width: r * 2 * s, height: r * 1.2 * s))
        }
        let p = CGMutablePath(); p.move(to: CGPoint(x: 0, y: s)); p.addLine(to: CGPoint(x: 0, y: s * 0.68))
        p.addCurve(to: CGPoint(x: s, y: s * 0.74), control1: CGPoint(x: s * 0.3, y: s * 0.5), control2: CGPoint(x: s * 0.65, y: s * 0.52))
        p.addLine(to: CGPoint(x: s, y: s)); p.closeSubpath()
        ctx.saveGState(); ctx.addPath(p); ctx.clip()
        let gr = CGGradient(colorsSpace: nil, colors: [color("#7bd34a"), color("#2f8a1e")] as CFArray, locations: [0, 1])!
        ctx.drawLinearGradient(gr, start: CGPoint(x: 0, y: s * 0.55), end: CGPoint(x: 0, y: s), options: []); ctx.restoreGState()
    case .swirl:
        let cols = ["#ff3cac", "#784ba0", "#2b86c5", "#00f5a0", "#f9f871"]
        for i in 0..<14 {
            let r = s * (0.08 + CGFloat(i) * 0.065)
            ctx.setStrokeColor(color(cols[i % cols.count], 0.45)); ctx.setLineWidth(s * 0.03)
            ctx.addEllipse(in: CGRect(x: s * 0.5 - r, y: s * 0.55 - r * 0.8, width: r * 2, height: r * 1.6)); ctx.strokePath()
        }
    case .pixel:
        // Tramage 1 bit en bas, curseur pixel en haut à droite (dessin original).
        let n = Int(s)
        ctx.setFillColor(color("#000000", 0.55))
        for y in Int(s * 0.62)..<n { for x in 0..<n where (x + y) % 2 == 0 && (y > Int(s * 0.8) || (x / 2 + y / 2) % 2 == 0) {
            ctx.fill(CGRect(x: x, y: y, width: 1, height: 1))
        } }
        let ox = Int(s * 0.70), oy = Int(s * 0.08)
        for (y, row) in cursorBits.enumerated() { for (x, ch) in row.enumerated() where ch != "." {
            ctx.setFillColor(color(ch == "#" ? "#000000" : "#ffffff")); ctx.fill(CGRect(x: ox + x, y: oy + y, width: 1, height: 1))
        } }
    case .leopard:
        for i in 0..<18 {
            let cx = rnd(i, 1) * s, cy = rnd(i, 2) * s, r = s * (0.05 + 0.04 * rnd(i, 3))
            ctx.setFillColor(color("#5e3510", 0.5)); ctx.fillEllipse(in: CGRect(x: cx - r * 0.7, y: cy - r * 0.6, width: r * 1.4, height: r * 1.2))
            for k in 0..<5 where rnd(i * 7 + k, 4) > 0.2 {
                let a = CGFloat(k) / 5 * 2 * .pi + rnd(i, 5) * 2
                ctx.saveGState(); ctx.translateBy(x: cx + cos(a) * r, y: cy + sin(a) * r * 0.85); ctx.rotate(by: a + .pi / 2)
                ctx.setFillColor(color("#140a03", 0.9)); ctx.fillEllipse(in: CGRect(x: -r * 0.32, y: -r * 0.15, width: r * 0.64, height: r * 0.3))
                ctx.restoreGState()
            }
        }
    case .wikiHex:
        ctx.setStrokeColor(color("#5a4fcf", 0.16)); ctx.setLineWidth(s * 0.014)
        for ring in 0..<2 {
            let ox = s * 0.62 + CGFloat(ring) * s * 0.16, oy = s * 0.8, r = s * 0.092
            for k in 0...6 {
                let a = CGFloat(k) / 6 * 2 * .pi + .pi / 6
                let pt = CGPoint(x: ox + cos(a) * r, y: oy + sin(a) * r)
                if k == 0 { ctx.move(to: pt) } else { ctx.addLine(to: pt) }
            }
            ctx.strokePath()
        }
        let gr = CGGradient(colorsSpace: nil, colors: [color("#5a4fcf"), color("#2fa4d8")] as CFArray, locations: [0, 1])!
        ctx.saveGState(); ctx.clip(to: CGRect(x: 0, y: 0, width: s, height: s * 0.035))
        ctx.drawLinearGradient(gr, start: .zero, end: CGPoint(x: s, y: 0), options: []); ctx.restoreGState()
    case .ledger:
        ctx.setStrokeColor(color("#d9b26f", 0.12)); ctx.setLineWidth(s * 0.004)
        var y = s * 0.16
        while y < s { ctx.move(to: CGPoint(x: 0, y: y)); ctx.addLine(to: CGPoint(x: s, y: y)); y += s / 13 }
        ctx.strokePath()
        ctx.setStrokeColor(color("#a0452e", 0.35)); ctx.setLineWidth(s * 0.005)
        ctx.move(to: CGPoint(x: s * 0.12, y: 0)); ctx.addLine(to: CGPoint(x: s * 0.12, y: s)); ctx.strokePath()
    case .horizon:
        let hz = s * 0.76
        ctx.saveGState(); ctx.clip(to: CGRect(x: 0, y: hz, width: s, height: s - hz))
        ctx.setStrokeColor(color("#7fe7ff", 0.22)); ctx.setLineWidth(s * 0.003)
        for i in -10...10 { ctx.move(to: CGPoint(x: s / 2 + CGFloat(i) * s * 0.02, y: hz)); ctx.addLine(to: CGPoint(x: s / 2 + CGFloat(i) * s * 0.2, y: s)) }
        var yy = hz, st = s * 0.006
        while yy < s { ctx.move(to: CGPoint(x: 0, y: yy)); ctx.addLine(to: CGPoint(x: s, y: yy)); yy += st; st *= 1.4 }
        ctx.strokePath(); ctx.restoreGState()
        ctx.setFillColor(color("#7fe7ff", 0.5)); ctx.fill(CGRect(x: 0, y: hz - s * 0.002, width: s, height: s * 0.004))
    }
}

func themeIcon(_ assets: String, _ spec: IconSpec) {
    for (size, folder, file) in [(1024, "\(spec.name).appiconset", "\(spec.name).png"), (240, "Preview\(spec.name).imageset", "Preview\(spec.name).png")] {
        let drawSize = spec.pixel > 0 ? spec.pixel : size
        let s = CGFloat(drawSize)
        let ctx = makeContext(drawSize, drawSize)
        if spec.pixel > 0 { ctx.setShouldAntialias(false) }
        let grad = CGGradient(colorsSpace: nil, colors: [color(spec.top), color(spec.bottom)] as CFArray, locations: [0, 1])!
        ctx.drawLinearGradient(grad, start: .zero, end: CGPoint(x: 0, y: s), options: [])
        drawDeco(ctx, spec.deco, size: s)
        ctx.addPath(bellPath(in: CGRect(x: 0, y: 0, width: s, height: s)))
        if spec.pixel == 0 { ctx.setShadow(offset: .zero, blur: s * 0.03, color: color(spec.line, 0.6)) }
        ctx.setStrokeColor(color(spec.line)); ctx.setLineWidth(s * 0.075); ctx.setLineCap(.round); ctx.setLineJoin(.round)
        ctx.strokePath()
        // Les icônes d'app n'ont pas de transparence : on aplatit sur un fond opaque.
        let fs = CGFloat(size)
        let flat = makeContext(size, size)
        flat.setFillColor(color(spec.bottom)); flat.fill(CGRect(x: 0, y: 0, width: fs, height: fs))
        flat.translateBy(x: 0, y: fs); flat.scaleBy(x: 1, y: -1)
        if spec.pixel > 0 { flat.interpolationQuality = .none }
        flat.draw(ctx.makeImage()!, in: CGRect(x: 0, y: 0, width: fs, height: fs))
        write(flat, "\(assets)/\(folder)/\(file)")
        if size == 1024 {
            writeJSON(["images": [["filename": file, "idiom": "universal", "platform": "ios", "size": "1024x1024"]], "info": ["author": "xcode", "version": 1]], "\(assets)/\(folder)/Contents.json")
        } else {
            writeJSON(["images": [["filename": file, "idiom": "universal"]], "info": ["author": "xcode", "version": 1]], "\(assets)/\(folder)/Contents.json")
        }
    }
}

let assets = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "TakoLogs/Assets.xcassets"
// Option : 2e argument = liste de noms à (re)générer, séparés par des virgules. Sans option : tout.
let only: Set<String>? = CommandLine.arguments.count > 2 ? Set(CommandLine.arguments[2].split(separator: ",").map(String.init)) : nil
if only == nil { tabLogo(assets) }
let icons: [IconSpec] = [
    IconSpec(name: "IconPride", top: "#e40303", bottom: "#750787", line: "#ffffff", deco: .rainbow),
    IconSpec(name: "IconMinimal", top: "#ffffff", bottom: "#ffffff", line: "#000000", deco: .none),
    IconSpec(name: "IconAstronaut", top: "#0b1030", bottom: "#1d2b64", line: "#f2f4ff", deco: .stars),
    IconSpec(name: "IconLSD", top: "#2b0a3d", bottom: "#0a2540", line: "#fff6a8", deco: .swirl),
    IconSpec(name: "IconSnow", top: "#bfe3ff", bottom: "#eaf6ff", line: "#3f7cc4", deco: .snow),
    IconSpec(name: "IconWeed", top: "#2f6b2a", bottom: "#163d17", line: "#dfffb8", deco: .leaf),
    IconSpec(name: "IconCyberpunk", top: "#14002e", bottom: "#05010f", line: "#00f0ff", deco: .neonGrid),
    IconSpec(name: "IconLeather", top: "#8a4b23", bottom: "#4e2810", line: "#f6dfb4", deco: .stitch),
    IconSpec(name: "IconSkeuo", top: "#6fa8e8", bottom: "#1e5aa8", line: "#ffffff", deco: .gloss),
    // v51.3 : anciennes icônes « pieuvre » → logo courbe, même ambiance.
    IconSpec(name: "IconAurora", top: "#8a6ee6", bottom: "#e46fa8", line: "#ffffff", deco: .none),
    IconSpec(name: "IconBreakingBad", top: "#1f4d2a", bottom: "#b5a72f", line: "#bfe8ff", deco: .periodic),
    IconSpec(name: "IconEden", top: "#f06fa0", bottom: "#a65ff0", line: "#ffffff", deco: .sparkles),
    IconSpec(name: "IconGTA6", top: "#3a1a5e", bottom: "#ff8a5c", line: "#fff4f8", deco: .sunset),
    IconSpec(name: "IconGalaxy", top: "#1b1240", bottom: "#0a0820", line: "#ffffff", deco: .starfield),
    IconSpec(name: "IconGold", top: "#2a1f10", bottom: "#120c05", line: "#e6bd5c", deco: .scales),
    IconSpec(name: "IconHalloween", top: "#2a1240", bottom: "#140822", line: "#f08a3a", deco: .moon),
    IconSpec(name: "IconInk", top: "#0e0e0e", bottom: "#0e0e0e", line: "#f4f1ea", deco: .none),
    IconSpec(name: "IconLab", top: "#123a36", bottom: "#0a1f1d", line: "#8ff0cf", deco: .bubbles),
    IconSpec(name: "IconLove", top: "#f28cb0", bottom: "#d8507e", line: "#ffffff", deco: .hearts),
    IconSpec(name: "IconMatrix", top: "#020a04", bottom: "#000000", line: "#7dffa8", deco: .matrix),
    IconSpec(name: "IconMono", top: "#f3f1ec", bottom: "#ece9e2", line: "#141414", deco: .none),
    IconSpec(name: "IconNeon", top: "#150a2e", bottom: "#0b0418", line: "#7df3ff", deco: .none),
    IconSpec(name: "IconNight", top: "#22262e", bottom: "#121418", line: "#e2c49a", deco: .none),
    IconSpec(name: "IconNoel", top: "#c0392b", bottom: "#7d1a14", line: "#ffffff", deco: .festive),
    IconSpec(name: "IconOLED", top: "#000000", bottom: "#000000", line: "#ffffff", deco: .none),
    IconSpec(name: "IconOcean", top: "#5aaed0", bottom: "#225f9a", line: "#ffffff", deco: .none),
    IconSpec(name: "IconSand", top: "#d8bb8c", bottom: "#a98552", line: "#fffaf0", deco: .none),
    IconSpec(name: "IconDrank", top: "#2a0a4a", bottom: "#4b1380", line: "#f0dcff", deco: .cup),
    IconSpec(name: "IconClassic", top: "#ffffff", bottom: "#f2f2f7", line: "#007aff", deco: .none),
    IconSpec(name: "IconAero", top: "#0a3d7a", bottom: "#5cc6ff", line: "#ffffff", deco: .aero),
    IconSpec(name: "IconDune", top: "#fffdf8", bottom: "#fbf3e6", line: "#b0895a", deco: .dune),
    IconSpec(name: "IconFire", top: "#140603", bottom: "#7a1a05", line: "#ffd27a", deco: .flames),
    IconSpec(name: "IconLeatherBlack", top: "#2e2b29", bottom: "#0a0909", line: "#e6dfd3", deco: .stitchDark),
    IconSpec(name: "IconRacer", top: "#e0141f", bottom: "#7a0610", line: "#ffffff", deco: .racing),
    IconSpec(name: "IconDusk", top: "#3a1a5e", bottom: "#ff7a45", line: "#fff4e6", deco: .dusk),
    IconSpec(name: "IconDeveloper", top: "#262a2a", bottom: "#080a0a", line: "#4fd6d6", deco: .stitchDark),
    IconSpec(name: "IconBliss", top: "#2f7fe0", bottom: "#a9d8ff", line: "#ffffff", deco: .hill),
    // v60.0
    IconSpec(name: "IconRetro", top: "#eeeeee", bottom: "#c8c8c8", line: "#000000", deco: .pixel, pixel: 64),
    IconSpec(name: "IconLeopard", top: "#c98a3a", bottom: "#7a4a1c", line: "#fff3dc", deco: .leopard),
    IconSpec(name: "IconEncyclo", top: "#ffffff", bottom: "#eceefa", line: "#5a4fcf", deco: .wikiHex),
    IconSpec(name: "IconArchives", top: "#2a2116", bottom: "#0f0c08", line: "#d9b26f", deco: .ledger),
    IconSpec(name: "IconFutur", top: "#0a0f18", bottom: "#020306", line: "#7fe7ff", deco: .horizon),
]
var done = 0
for spec in icons where only?.contains(spec.name) ?? true { themeIcon(assets, spec); done += 1 }

/// Icône de la montre : même rendu que l'icône principale (Camel), au format watchOS.
func watchIcon(_ watchAssets: String) {
    let spec = IconSpec(name: "AppIcon", top: "#c8a77a", bottom: "#a98552", line: "#fffaf0", deco: .none)
    let size = 1024, s = CGFloat(size)
    let ctx = makeContext(size, size)
    let grad = CGGradient(colorsSpace: nil, colors: [color(spec.top), color(spec.bottom)] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(grad, start: .zero, end: CGPoint(x: 0, y: s), options: [])
    // Sur la montre l'icône est ronde : on réduit un peu la cloche pour qu'elle reste dans le cercle.
    ctx.addPath(bellPath(in: CGRect(x: s * 0.06, y: s * 0.08, width: s * 0.88, height: s * 0.88)))
    ctx.setShadow(offset: .zero, blur: s * 0.03, color: color(spec.line, 0.6))
    ctx.setStrokeColor(color(spec.line)); ctx.setLineWidth(s * 0.08); ctx.setLineCap(.round); ctx.setLineJoin(.round)
    ctx.strokePath()
    let flat = makeContext(size, size)
    flat.setFillColor(color(spec.bottom)); flat.fill(CGRect(x: 0, y: 0, width: s, height: s))
    flat.translateBy(x: 0, y: s); flat.scaleBy(x: 1, y: -1)
    flat.draw(ctx.makeImage()!, in: CGRect(x: 0, y: 0, width: s, height: s))
    write(flat, "\(watchAssets)/AppIcon.appiconset/AppIcon.png")
}
if only?.contains("Watch") ?? false { watchIcon(CommandLine.arguments.count > 3 ? CommandLine.arguments[3] : "TakoLogsWatch/Assets.xcassets"); done += 1 }
print("OK : \(done) icône(s)")
