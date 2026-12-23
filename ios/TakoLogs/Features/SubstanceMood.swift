import SwiftUI
import UIKit

// MARK: - Emojis « pilule » par famille de médicament (51.2.1)

enum PillEmoji {
    /// (mots-clés cherchés dans la classe, le nom et le résumé) → emoji. Le premier qui correspond gagne.
    private static let rules: [([String], String)] = [
        (["fentanyl patch", "nicotine patch", "patch"], "🩹"),
        (["glp-1", "insuline", "injectable", "sémaglutide", "semaglutide"], "💉"),
        (["nicotine", "varénicline", "varenicline", "sevrage tabac", "tabac"], "🚭"),
        (["rdr alcool", "aldéhyde", "baclof", "acamprosate", "naltrexone", "disulfirame"], "🍷"),
        (["antagoniste opioïde", "naloxone"], "🛟"),
        (["méthadone", "buprénorphine", "substitution"], "🔁"),
        (["opioïde", "morphine", "oxycodone", "tramadol", "codéine", "fentanyl", "tapentadol"], "🩸"),
        (["zolpidem", "zopiclone", "mélatonin", "hypnotique", "sommeil", "oxybate"], "😴"),
        (["benzodiazép", "bromazépam", "alprazolam", "diazépam", "oxazépam", "clonazépam", "prazépam", "lorazépam", "anxiolytique", "buspirone", "hydroxyzine"], "🫧"),
        (["isrs", "irsn", "imao", "tricyclique", "tétracyclique", "antidépresseur", "sari", "ndri", "mirtazapine", "agomélatine"], "🌤️"),
        (["antipsychotique", "neuroleptique", "phénothiazine", "butyrophénone", "quétiapine", "olanzapine", "aripiprazole", "rispéridone", "clozapine", "halopéridol", "cyamémazine", "chlorpromazine", "alimémazine"], "🧩"),
        (["lithium", "thymorégulateur", "divalproate", "valproate", "lamotrigine"], "⚖️"),
        (["antiépileptique", "carbamazépine", "lévétiracétam", "prégabaline", "gabapentine"], "⚡"),
        (["méthylphénidate", "lisdexamfétamine", "atomoxétine", "adhd", "tdah", "modafinil", "α2"], "🎯"),
        (["anti-h1", "antihistaminique", "anti-h3", "cétirizine", "loratadine"], "🤧"),
        (["ains", "ibuprofène", "kétoprofène", "naproxène", "anilide", "paracétamol", "antalgique", "aspirine", "coxib"], "🌡️"),
        (["bêtabloquant", "propranolol", "cardiaque", "tension"], "❤️‍🩹"),
        (["ipde5", "sildénafil", "tadalafil"], "🔥"),
        (["ipp", "anti-h2", "oméprazole", "ésoméprazole", "setron", "antidopaminergique", "dompéridone", "métoclopramide", "nausée"], "🫄"),
        (["corticoïde", "prednisolone", "prednisone"], "🛡️"),
        (["hormone", "thyroïd", "lévothyrox", "contracept"], "🌸"),
        (["myorelaxant"], "🦵"),
        (["antibiotique", "amoxicilline"], "🦠"),
    ]

    /// Emoji d'un médicament selon sa famille ; `nil` si rien de plus précis que 💊.
    static func forMedication(_ s: Substance) -> String? {
        guard s.category == "medication" else { return nil }
        if let e = s.emoji, e != "💊" { return e }
        let hay = (s.chemicalClass + " " + s.psychoactiveClass + " " + s.name + " " + s.summary.prefix(200)).lowercased()
        return rules.first(where: { $0.0.contains(where: { hay.contains($0) }) })?.1
    }
}

// MARK: - Ambiance des fiches substance

/// Une fiche est « dangereuse » si la molécule est ultra-puissante ou très toxique physiquement.
extension Substance {
    var isHighRisk: Bool {
        harm.physical >= 80 || Catalog.ultraPotentKeys.contains { name.lowercased().contains($0) || slug.contains($0) }
    }
}

extension Catalog {
    static let ultraPotentKeys = ["nitazene", "fentanyl", "carfentanil", "isotonitazene", "metonitazene", "protonitazene", "etonitazene", "u-47700", "sufentanil", "remifentanil"]
}

/// Teinte l'interface à la couleur de la famille de la molécule, avec une molécule animée en fond.
struct SubstanceMood: ViewModifier {
    let color: Color
    let chemClass: String
    let danger: Bool
    @ObservedObject private var s = AppSettings.shared
    @Environment(\.palette) private var base
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        if s.v.substanceTint {
            var tinted = base
            tinted.accent = color
            tinted.accentSoft = color.opacity(0.25)
            return AnyView(
                content
                    .environment(\.palette, tinted)
                    .tint(color)
                    .background(alignment: .top) {
                        SubstanceMolecule(color: color, rings: SubstanceMolecule.rings(for: chemClass), animated: !reduceMotion)
                            .frame(height: 420)
                            .allowsHitTesting(false)
                            .ignoresSafeArea()
                    }
                    .overlay { if danger && s.v.dangerFlash && !reduceMotion { DangerPulse() } }
            )
        }
        return AnyView(content.overlay { if danger && s.v.dangerFlash && !reduceMotion { DangerPulse() } })
    }
}

extension View {
    func substanceMood(color: Color, chemClass: String, danger: Bool) -> some View {
        modifier(SubstanceMood(color: color, chemClass: chemClass, danger: danger))
    }
}

/// Squelette moléculaire stylisé (cycles hexagonaux + atomes) qui tourne lentement.
struct SubstanceMolecule: View {
    let color: Color
    let rings: Int
    var animated = true

    /// Nombre de cycles selon la famille chimique (indole = 2, ergoline = 4, phénéthylamine = 1…).
    static func rings(for chem: String) -> Int {
        let c = chem.lowercased()
        if c.contains("ergoline") || c.contains("lysergamide") { return 4 }
        if c.contains("benzodiazép") || c.contains("tricyclique") || c.contains("phénothiazine") || c.contains("morphinane") { return 3 }
        if c.contains("indole") || c.contains("tryptamine") || c.contains("benzimidazole") || c.contains("benzofurane") || c.contains("naphtyl") { return 2 }
        return 1
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !animated)) { tl in
            let t = animated ? tl.date.timeIntervalSinceReferenceDate : 0
            Canvas { ctx, size in
                let r: CGFloat = min(size.width, size.height) * 0.11
                let center = CGPoint(x: size.width * 0.72, y: size.height * 0.32)
                ctx.translateBy(x: center.x, y: center.y)
                ctx.rotate(by: .radians(t * 0.12))
                let w = r * sqrt(3)
                var bonds = Path()
                var atoms: [CGPoint] = []
                for k in 0..<rings {
                    // Cycles accolés en zig-zag, comme une vraie formule squelettique.
                    let cx = CGFloat(k) * w - CGFloat(rings - 1) * w / 2
                    let cy: CGFloat = k % 2 == 0 ? 0 : r * 0.0
                    var hex: [CGPoint] = []
                    for i in 0..<6 {
                        let a = CGFloat(i) * .pi / 3 + .pi / 6
                        hex.append(CGPoint(x: cx + r * cos(a), y: cy + r * sin(a)))
                    }
                    bonds.addLines(hex + [hex[0]])
                    atoms += hex
                    // Double liaison intérieure (aromatique).
                    let inner = hex.map { CGPoint(x: cx + ($0.x - cx) * 0.72, y: cy + ($0.y - cy) * 0.72) }
                    bonds.move(to: inner[0]); bonds.addLine(to: inner[1])
                    bonds.move(to: inner[2]); bonds.addLine(to: inner[3])
                    bonds.move(to: inner[4]); bonds.addLine(to: inner[5])
                }
                // Chaîne latérale (amine) qui ondule.
                if let last = atoms.last {
                    var p = last
                    for j in 0..<3 {
                        let a = CGFloat(j % 2 == 0 ? -0.5 : 0.5) + CGFloat(sin(t * 0.8 + Double(j))) * 0.15
                        let q = CGPoint(x: p.x + r * cos(a), y: p.y + r * sin(a) + r * 0.3)
                        bonds.move(to: p); bonds.addLine(to: q)
                        atoms.append(q)
                        p = q
                    }
                }
                ctx.stroke(bonds, with: .color(color.opacity(0.32)), style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
                for (i, a) in atoms.enumerated() {
                    let pulse = 1 + 0.25 * sin(t * 1.6 + Double(i))
                    let d = 5 * pulse
                    ctx.fill(Path(ellipseIn: CGRect(x: a.x - d / 2, y: a.y - d / 2, width: d, height: d)), with: .color(color.opacity(0.55)))
                }
            }
            .background(
                RadialGradient(colors: [color.opacity(0.28), color.opacity(0.0)],
                               center: UnitPoint(x: 0.5 + 0.15 * sin(t * 0.3), y: 0.15), startRadius: 10, endRadius: 380)
            )
        }
    }
}

/// Léger halo rouge qui pulse sur les bords de l'écran (fiches dangereuses).
struct DangerPulse: View {
    @State private var on = false
    var body: some View {
        RoundedRectangle(cornerRadius: 0)
            .stroke(Color.red.opacity(on ? 0.45 : 0.0), lineWidth: 18)
            .blur(radius: 14)
            .background(Color.red.opacity(on ? 0.06 : 0))
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .onAppear {
                // Trois pulsations douces puis on s'arrête : alerter sans fatiguer.
                withAnimation(.easeInOut(duration: 0.7).repeatCount(5, autoreverses: true)) { on = true }
                DispatchQueue.main.asyncAfter(deadline: .now() + 3.6) { withAnimation(.easeOut(duration: 0.6)) { on = false } }
            }
            .accessibilityHidden(true)
    }
}

/// Flash global (fenêtre au-dessus de l'app), utilisé par l'espace développeur pour tester.
@MainActor
enum DangerFlash {
    private static var window: UIWindow?

    static func trigger(force: Bool = false) {
        guard force || (AppSettings.shared.v.dangerFlash && !UIAccessibility.isReduceMotionEnabled) else { return }
        guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else { return }
        let w = UIWindow(windowScene: scene)
        w.isUserInteractionEnabled = false
        w.windowLevel = .alert + 1
        w.backgroundColor = .clear
        let host = UIHostingController(rootView: DangerPulse())
        host.view.backgroundColor = .clear
        w.rootViewController = host
        w.isHidden = false
        window = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 4.4) { window?.isHidden = true; window = nil }
    }
}
