import SwiftUI

/// Passe 9 : fond de structures moléculaires qui tournent lentement, comme sur le site.
/// Structures réelles en formule topologique : caféine, MDMA, sérotonine (atomes N, O, NH, HO).
/// Désactivable dans les réglages avancés (« Molécules animées en fond ») ; figées si « Réduire les animations ».
struct Molecule {
    struct Atom { var x: Double; var y: Double; var label: String
        init(_ x: Double, _ y: Double, _ label: String) { self.x = x; self.y = y; self.label = label } }
    struct Bond { var a: Int; var b: Int; var order: Int
        init(_ a: Int, _ b: Int, _ order: Int) { self.a = a; self.b = b; self.order = order } }
    var name: String
    var atoms: [Atom]
    var bonds: [Bond]
    var aromatic: [CGPoint]

    static let all: [Molecule] = [
        Molecule(name: "caffeine",
                 atoms: [.init(0.866, 0.5, ""), .init(0.0, 1.0, ""), .init(-0.866, 0.5, "N"), .init(-0.866, -0.5, ""), .init(-0.0, -1.0, "N"), .init(0.866, -0.5, ""), .init(1.817, -0.809, "N"), .init(2.405, -0.0, ""), .init(1.817, 0.809, "N"), .init(0.0, 2.0, "O"), .init(-1.732, -1.0, "O"), .init(-1.732, 1.0, ""), .init(-0.0, -2.0, ""), .init(2.113, 1.764, "")],
                 bonds: [.init(0, 1, 1), .init(1, 2, 1), .init(2, 3, 1), .init(3, 4, 1), .init(4, 5, 1), .init(5, 0, 2), .init(5, 6, 1), .init(6, 7, 2), .init(7, 8, 1), .init(8, 0, 1), .init(1, 9, 2), .init(3, 10, 2), .init(2, 11, 1), .init(4, 12, 1), .init(8, 13, 1)],
                 aromatic: []),
        Molecule(name: "mdma",
                 atoms: [.init(0.0, 1.0, ""), .init(-0.866, 0.5, ""), .init(-0.866, -0.5, ""), .init(-0.0, -1.0, ""), .init(0.866, -0.5, ""), .init(0.866, 0.5, ""), .init(-1.817, -0.809, "O"), .init(-2.405, -0.0, ""), .init(-1.817, 0.809, "O"), .init(1.732, 1.0, ""), .init(2.598, 0.5, ""), .init(2.598, -0.5, ""), .init(3.464, 1.0, "NH"), .init(4.33, 0.5, "")],
                 bonds: [.init(0, 1, 1), .init(1, 2, 1), .init(2, 3, 1), .init(3, 4, 1), .init(4, 5, 1), .init(5, 0, 1), .init(2, 6, 1), .init(6, 7, 1), .init(7, 8, 1), .init(8, 1, 1), .init(5, 9, 1), .init(9, 10, 1), .init(10, 11, 1), .init(10, 12, 1), .init(12, 13, 1)],
                 aromatic: [CGPoint(x: 0, y: 0)]),
        Molecule(name: "serotonin",
                 atoms: [.init(0.0, 1.0, ""), .init(-0.866, 0.5, ""), .init(-0.866, -0.5, ""), .init(-0.0, -1.0, ""), .init(0.866, -0.5, ""), .init(0.866, 0.5, ""), .init(1.817, -0.809, "NH"), .init(2.405, -0.0, ""), .init(1.817, 0.809, ""), .init(2.317, 1.675, ""), .init(3.317, 1.675, ""), .init(3.817, 2.541, "NH₂"), .init(-1.732, 1.0, "HO")],
                 bonds: [.init(0, 1, 1), .init(1, 2, 1), .init(2, 3, 1), .init(3, 4, 1), .init(4, 5, 1), .init(5, 0, 1), .init(4, 6, 1), .init(6, 7, 1), .init(7, 8, 2), .init(8, 5, 1), .init(8, 9, 1), .init(9, 10, 1), .init(10, 11, 1), .init(1, 12, 1)],
                 aromatic: [CGPoint(x: 0, y: 0)])
    ]
}

/// Dessin d'une molécule (traits fins, étiquettes d'atomes), centrée dans son cadre.
struct MoleculeShapeView: View {
    let molecule: Molecule
    var color: Color

    var body: some View {
        Canvas { g, size in
            let xs = molecule.atoms.map(\.x), ys = molecule.atoms.map(\.y)
            let (minX, maxX, minY, maxY) = (xs.min() ?? 0, xs.max() ?? 1, ys.min() ?? 0, ys.max() ?? 1)
            let scale = min(size.width / (maxX - minX + 1.6), size.height / (maxY - minY + 1.6))
            let cx = (minX + maxX) / 2, cy = (minY + maxY) / 2
            func pt(_ x: Double, _ y: Double) -> CGPoint {
                CGPoint(x: size.width / 2 + (x - cx) * scale, y: size.height / 2 - (y - cy) * scale)
            }
            let lw = max(1, scale * 0.06)
            for bnd in molecule.bonds {
                let a = molecule.atoms[bnd.a], b = molecule.atoms[bnd.b]
                var p = pt(a.x, a.y), q = pt(b.x, b.y)
                let dx = q.x - p.x, dy = q.y - p.y, len = max(hypot(dx, dy), 0.001)
                let ux = dx / len, uy = dy / len
                let trim = scale * 0.32
                if !a.label.isEmpty { p.x += ux * trim; p.y += uy * trim }
                if !b.label.isEmpty { q.x -= ux * trim; q.y -= uy * trim }
                var path = Path(); path.move(to: p); path.addLine(to: q)
                if bnd.order == 2 {
                    let off = scale * 0.13
                    path.move(to: CGPoint(x: p.x - uy * off, y: p.y + ux * off))
                    path.addLine(to: CGPoint(x: q.x - uy * off, y: q.y + ux * off))
                }
                g.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: lw, lineCap: .round))
            }
            for c in molecule.aromatic {
                let center = pt(c.x, c.y), r = scale * 0.58
                g.stroke(Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2)),
                         with: .color(color), lineWidth: lw)
            }
            for a in molecule.atoms where !a.label.isEmpty {
                g.draw(Text(a.label).font(.system(size: scale * 0.42, weight: .semibold, design: .rounded)).foregroundStyle(color),
                       at: pt(a.x, a.y))
            }
        }
    }
}

/// Calque de fond : quelques molécules réparties sur l'écran, chacune tournant sur elle-même.
struct MoleculeBackdrop: View {
    var color: Color
    var animate: Bool
    @State private var spin = false

    /// (molécule, x, y relatifs, taille relative à la largeur, sens, durée d'un tour en s)
    private let layout: [(Int, CGFloat, CGFloat, CGFloat, Double, Double)] = [
        (0, 0.18, 0.14, 0.42, 1, 90), (1, 0.82, 0.34, 0.50, -1, 120), (2, 0.22, 0.62, 0.48, 1, 105),
        (0, 0.78, 0.82, 0.38, -1, 80), (1, 0.30, 0.95, 0.40, 1, 140),
    ]

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            ZStack {
                ForEach(Array(layout.enumerated()), id: \.offset) { _, it in
                    let side = w * it.3
                    MoleculeShapeView(molecule: Molecule.all[it.0 % Molecule.all.count], color: color)
                        .frame(width: side, height: side)
                        .drawingGroup()   // dessinée une fois, puis seulement tournée
                        .rotationEffect(.degrees(spin ? 360 * it.4 : 0))
                        .animation(animate ? .linear(duration: it.5).repeatForever(autoreverses: false) : nil, value: spin)
                        .position(x: w * it.1, y: h * it.2)
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear { if animate { spin = true } }
    }
}
