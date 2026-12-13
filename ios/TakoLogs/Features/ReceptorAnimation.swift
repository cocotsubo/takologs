import SwiftUI
import UIKit

/// Mode d'action simplifié, déduit de la catégorie.
enum ReceptorAction: String {
    case release, reuptake, agonist, antagonist

    static func from(category: String) -> ReceptorAction {
        switch category {
        case "stimulant": return .reuptake
        case "empathogen": return .release
        case "dissociative": return .antagonist
        default: return .agonist
        }
    }

    var label: String {
        switch self {
        case .release: return TL("Libération massive du neurotransmetteur", "Massive neurotransmitter release")
        case .reuptake: return TL("Recapture bloquée : le signal s’accumule", "Reuptake blocked: the signal builds up")
        case .agonist: return TL("Active directement les récepteurs", "Directly activates the receptors")
        case .antagonist: return TL("Bloque les récepteurs", "Blocks the receptors")
        }
    }
}

/// Synapse animée : bouton présynaptique, fente, récepteurs ; les molécules circulent selon le mode d'action.
struct ReceptorAnimationView: View {
    var color: Color
    var action: ReceptorAction
    var height: CGFloat = 150
    @ObservedObject private var settings = AppSettings.shared
    @Environment(\.palette) private var p

    private func rnd(_ i: Int, _ s: Int) -> Double {
        var x = UInt64(truncatingIfNeeded: i &* 73856093 &+ s &* 19349663)
        x ^= x >> 12; x = x &* 0x2545F4914F6CDD1D; x ^= x >> 17
        return Double(x % 10_000) / 10_000
    }

    var body: some View {
        let animate = settings.v.receptorAnimations && !UIAccessibility.isReduceMotionEnabled
        TimelineView(.animation(minimumInterval: 1 / max(settings.fps, 12), paused: !animate)) { ctx in
            let t = animate ? ctx.date.timeIntervalSinceReferenceDate : 0
            Canvas { g, size in
                let w = size.width, h = size.height
                // Bouton présynaptique
                let pre = Path(roundedRect: CGRect(x: w * 0.18, y: -h * 0.35, width: w * 0.64, height: h * 0.62), cornerRadius: h * 0.3)
                g.fill(pre, with: .color(p.foreground.opacity(0.08)))
                g.stroke(pre, with: .color(p.foreground.opacity(0.25)), lineWidth: 1.5)
                // Transporteur de recapture
                let tx = w * 0.72, ty = h * 0.22
                g.fill(Path(roundedRect: CGRect(x: tx - 8, y: ty - 6, width: 16, height: 12), cornerRadius: 4),
                       with: .color(action == .reuptake ? p.danger.opacity(0.8) : p.foreground.opacity(0.3)))
                // Membrane postsynaptique
                let membraneY = h * 0.82
                g.fill(Path(CGRect(x: 0, y: membraneY, width: w, height: h - membraneY)), with: .color(p.foreground.opacity(0.06)))
                // Récepteurs
                let receptors = 5
                for r in 0..<receptors {
                    let x = w * (0.16 + 0.68 * Double(r) / Double(receptors - 1))
                    let pulse = action == .antagonist ? 0.0 : (0.5 + 0.5 * sin(t * 3 + Double(r)))
                    var cup = Path()
                    cup.move(to: CGPoint(x: x - 10, y: membraneY - 14))
                    cup.addLine(to: CGPoint(x: x - 10, y: membraneY))
                    cup.addLine(to: CGPoint(x: x + 10, y: membraneY))
                    cup.addLine(to: CGPoint(x: x + 10, y: membraneY - 14))
                    g.stroke(cup, with: .color(color.opacity(0.5 + 0.5 * pulse)), lineWidth: 3)
                    if action != .antagonist {
                        g.fill(Path(ellipseIn: CGRect(x: x - 14, y: membraneY - 4, width: 28, height: 10)),
                               with: .color(color.opacity(0.15 + 0.35 * pulse)))
                    } else {
                        // bouchon : la molécule bloque le récepteur
                        g.fill(Path(roundedRect: CGRect(x: x - 7, y: membraneY - 12, width: 14, height: 9), cornerRadius: 3), with: .color(p.danger.opacity(0.8)))
                    }
                }
                // Molécules
                let n = action == .release ? 34 : 22
                for i in 0..<n {
                    let speed = 0.25 + rnd(i, 1) * 0.35
                    var ph = (rnd(i, 2) + t * speed).truncatingRemainder(dividingBy: 1)
                    let lane = rnd(i, 3)
                    var x = w * (0.2 + 0.6 * lane) + sin(t * 2 + Double(i)) * 4
                    var y = h * 0.22 + ph * (membraneY - h * 0.22 - 8)
                    if action == .reuptake {
                        // une partie remonte vers le transporteur… mais il est bloqué : elles restent dans la fente
                        ph = min(ph, 0.75 + 0.2 * sin(t + Double(i)))
                        y = h * 0.22 + ph * (membraneY - h * 0.22 - 8)
                    } else if action == .release && i % 3 == 0 {
                        x += sin(t * 6 + Double(i)) * 8
                    } else if action != .antagonist && i % 4 == 0 && ph > 0.6 {
                        // recapture normale
                        x = x + (tx - x) * (ph - 0.6) * 2.5
                        y = y + (ty - y) * (ph - 0.6) * 2.5
                    }
                    let s: CGFloat = 5
                    g.fill(Path(ellipseIn: CGRect(x: x - s / 2, y: y - s / 2, width: s, height: s)), with: .color(color.opacity(0.85)))
                }
            }
        }
        .frame(height: height)
        .accessibilityLabel(action.label)
    }
}

/// Bloc « Comment ça agit » : animation + légende, pour une fiche substance.
struct SubstanceMechanismAnimation: View {
    let substance: Substance
    @EnvironmentObject private var catalog: Catalog
    @Environment(\.palette) private var p

    var body: some View {
        let key = substance.neurotransmitters.first ?? ""
        let color = Color(hex: catalog.neuro[key]?.color ?? "#a87c45")
        let action = ReceptorAction.from(category: substance.category)
        VStack(alignment: .leading, spacing: 8) {
            ReceptorAnimationView(color: color, action: action)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            HStack(spacing: 6) {
                Circle().fill(color).frame(width: 8, height: 8)
                Text((catalog.neuro[key]?.label ?? key) + " · " + action.label).font(.tako(.caption, weight: .semibold))
            }
            Text(TL("Schéma simplifié, à but pédagogique.", "Simplified, educational diagram.")).font(.tako(.caption2)).foregroundStyle(p.secondary)
        }
    }
}
