import SwiftUI

// MARK: - 60.0 : molécule animée intégrée à la fiche d'une substance
//
// Structures issues de PubChem (domaine public) : coordonnées 3D quand elles existent, sinon 2D.
// Chaque fiche affiche sa propre molécule en haut à droite : elle tourne lentement, respire,
// et se fait tourner au doigt. Figée si « Réduire les animations » est actif.

struct MoleculeData {
    struct Atom { var z: Int; var x: Double; var y: Double; var depth: Double }
    struct Bond { var a: Int; var b: Int; var order: Int }
    var atoms: [Atom]
    var bonds: [Bond]
}

@MainActor
final class MoleculeStore: ObservableObject {
    static let shared = MoleculeStore()
    @Published private(set) var ready = false
    private var table: [String: MoleculeData] = [:]
    private var loading = false

    private struct Rec: Decodable { var d: Int; var a: [[Double]]; var b: [[Int]] }

    func load() async {
        guard !ready, !loading else { return }
        loading = true
        let result: [String: MoleculeData] = await Task.detached(priority: .utility) {
            guard let url = Bundle.main.url(forResource: "molecules3d", withExtension: "json"),
                  let data = try? Data(contentsOf: url),
                  let raw = try? JSONDecoder().decode([String: Rec?].self, from: data) else { return [:] }
            var out: [String: MoleculeData] = [:]
            for (slug, rec) in raw {
                guard let r = rec, !r.a.isEmpty else { continue }
                // Centre de gravité et rayon, pour que chaque molécule tienne dans le même cadre.
                let n = Double(r.a.count)
                let cx = r.a.reduce(0) { $0 + $1[1] } / n, cy = r.a.reduce(0) { $0 + $1[2] } / n
                let cz = r.d == 3 ? r.a.reduce(0) { $0 + $1[3] } / n : 0
                var atoms: [MoleculeData.Atom] = []
                for (i, a) in r.a.enumerated() {
                    // Une structure à plat reçoit un léger relief pour tourner joliment.
                    let z = r.d == 3 ? a[3] - cz : Double((i * 37) % 7 - 3) * 0.18
                    atoms.append(.init(z: Int(a[0]), x: a[1] - cx, y: -(a[2] - cy), depth: z))
                }
                let radius = max(0.5, atoms.map { ($0.x * $0.x + $0.y * $0.y + $0.depth * $0.depth).squareRoot() }.max() ?? 1)
                atoms = atoms.map { .init(z: $0.z, x: $0.x / radius, y: $0.y / radius, depth: $0.depth / radius) }
                let bonds = r.b.compactMap { b -> MoleculeData.Bond? in
                    b.count >= 3 && b[0] < atoms.count && b[1] < atoms.count ? .init(a: b[0], b: b[1], order: (1...3).contains(b[2]) ? b[2] : 1) : nil
                }
                out[slug] = MoleculeData(atoms: atoms, bonds: bonds)
            }
            return out
        }.value
        table = result
        ready = true
        loading = false
    }

    func molecule(_ slug: String) -> MoleculeData? { table[slug] }
}

struct SubstanceMoleculeView: View {
    let slug: String
    var size: CGFloat = 112
    @ObservedObject private var store = MoleculeStore.shared
    @Environment(\.palette) private var p
    @Environment(\.accessibilityReduceMotion) private var reduce
    @ObservedObject private var settings = AppSettings.shared
    @State private var drag: Double = 0
    @State private var dragBase: Double = 0
    @State private var appeared = false

    var body: some View {
        let has = store.molecule(slug) != nil
        // Conteneur toujours présent (même vide) : un `.task` sur une vue vide ne se déclencherait pas.
        ZStack {
            if let m = store.molecule(slug) {
                let animate = settings.v.uiAnimations && !reduce
                TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !animate)) { ctx in
                    let t = animate ? ctx.date.timeIntervalSinceReferenceDate : 0
                    Canvas { g, sz in draw(m, in: &g, size: sz, t: t) }
                }
                .frame(width: size, height: size)
                .background(
                    ZStack {
                        Circle().fill(.ultraThinMaterial)
                        Circle().fill(RadialGradient(colors: [p.accent.opacity(0.30), p.accent.opacity(0.04)], center: .center, startRadius: 0, endRadius: size * 0.55))
                        Circle().stroke(p.accent.opacity(0.35), lineWidth: 1)
                    }
                )
                .clipShape(Circle())
                .scaleEffect(appeared ? 1 : 0.6).opacity(appeared ? 1 : 0)
                .onAppear { withAnimation(.spring(duration: 0.8, bounce: 0.3)) { appeared = true } }
                .gesture(DragGesture(minimumDistance: 2)
                    .onChanged { drag = dragBase + Double($0.translation.width) / 60 }
                    .onEnded { _ in dragBase = drag })
                .accessibilityElement()
                .accessibilityLabel(TL("Structure de la molécule, animée", "Molecule structure, animated"))
            }
        }
        .frame(width: has ? size : 1, height: has ? size : 1)
        .task { await store.load() }
    }

    private static func color(_ z: Int, fallback: Color) -> Color {
        switch z {
        case 7: return Color(red: 0.29, green: 0.49, blue: 1)
        case 8: return Color(red: 1, green: 0.35, blue: 0.35)
        case 9, 17: return Color(red: 0.30, green: 0.76, blue: 0.54)
        case 16: return Color(red: 0.96, green: 0.77, blue: 0.26)
        case 15: return Color(red: 1, green: 0.62, blue: 0.11)
        case 35: return Color(red: 0.71, green: 0.40, blue: 0.11)
        case 53: return Color(red: 0.55, green: 0.30, blue: 0.75)
        default: return fallback
        }
    }

    private func draw(_ m: MoleculeData, in g: inout GraphicsContext, size: CGSize, t: Double) {
        let yaw = t * 0.55 + drag, pitch = 0.75 + 0.25 * sin(t * 0.37), roll = 0.9 * sin(t * 0.21)
        let cr = cos(roll), sr = sin(roll)
        let cy = cos(yaw), sy = sin(yaw), cp = cos(pitch), sp = sin(pitch)
        let R = min(size.width, size.height) * 0.45
        let cam = 6.0
        struct P { var x: CGFloat; var y: CGFloat; var z: Double; var k: CGFloat }
        let pts: [P] = m.atoms.map { a in
            let x1 = a.x * cy + a.depth * sy
            let z1 = -a.x * sy + a.depth * cy
            let y2 = a.y * cp - z1 * sp
            let z2 = a.y * sp + z1 * cp
            let k = cam / (cam - z2)
            // Un léger roulis : une molécule plate n'est jamais vue exactement de profil.
            let x3 = x1 * cr - y2 * sr, y3 = x1 * sr + y2 * cr
            return P(x: size.width / 2 + CGFloat(x3 * k) * R, y: size.height / 2 + CGFloat(y3 * k) * R, z: z2, k: CGFloat(k))
        }
        let carbon = p.foreground.opacity(p.isDark ? 0.82 : 0.70)
        // Liaisons puis atomes, de l'arrière vers l'avant.
        for b in m.bonds.sorted(by: { (pts[$0.a].z + pts[$0.b].z) < (pts[$1.a].z + pts[$1.b].z) }) {
            let a = pts[b.a], c = pts[b.b]
            let depth = CGFloat((a.z + c.z) / 2)
            let alpha = 0.55 + 0.40 * Double((depth + 1) / 2)
            let dx = c.x - a.x, dy = c.y - a.y
            let len = max(0.001, (dx * dx + dy * dy).squareRoot())
            let nx = -dy / len, ny = dx / len
            let w = max(1.2, 2.6 * (a.k + c.k) / 2)
            let offs: [CGFloat] = b.order == 1 ? [0] : (b.order == 2 ? [-1.9, 1.9] : [-3, 0, 3])
            for o in offs {
                var path = Path()
                path.move(to: CGPoint(x: a.x + nx * o * a.k, y: a.y + ny * o * a.k))
                path.addLine(to: CGPoint(x: c.x + nx * o * c.k, y: c.y + ny * o * c.k))
                g.stroke(path, with: .color(p.foreground.opacity(alpha)), style: StrokeStyle(lineWidth: b.order == 1 ? w : w * 0.75, lineCap: .round))
            }
        }
        let order = m.atoms.indices.sorted { pts[$0].z < pts[$1].z }
        for i in order {
            let a = m.atoms[i], q = pts[i]
            let base: CGFloat = a.z == 6 ? 3.6 : 4.5
            let pulse = 1 + 0.07 * sin(t * 2.2 + Double(i))
            let r = base * q.k * CGFloat(pulse) * (size.width / 112)
            let col = Self.color(a.z, fallback: carbon)
            let rect = CGRect(x: q.x - r, y: q.y - r, width: r * 2, height: r * 2)
            if a.z != 6 {
                g.fill(Path(ellipseIn: rect.insetBy(dx: -r * 0.9, dy: -r * 0.9)), with: .color(col.opacity(0.18)))
            }
            g.fill(Path(ellipseIn: rect), with: .radialGradient(Gradient(colors: [col.opacity(1), col.opacity(0.65)]),
                                                                 center: CGPoint(x: q.x - r * 0.3, y: q.y - r * 0.3), startRadius: 0, endRadius: r * 1.3))
        }
    }
}
