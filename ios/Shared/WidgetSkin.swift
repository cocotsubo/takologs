import SwiftUI

// MARK: - 51.6 : habillage des widgets et de la Live Activity selon le thème de l'app
//
// L'app écrit l'identifiant du thème (`skin`) et sa couleur d'accent dans l'instantané des widgets et dans
// l'état de la Live Activity. Les thèmes cuir (Hermès, Cuir noir) ont un fond grainé et une surpiqûre.

public enum WidgetSkin {
    public struct Leather {
        public let top: Color
        public let bottom: Color
        public let stitch: Color
        public let ink: Color
    }

    public static func leather(_ skin: String?) -> Leather? {
        switch skin {
        case "hermes":
            return Leather(top: TakoColor.hex("#7a4322"), bottom: TakoColor.hex("#2a160a"), stitch: TakoColor.hex("#f3d9a8"), ink: TakoColor.hex("#fbe9d0"))
        case "cuirnoir":
            return Leather(top: TakoColor.hex("#2e2b29"), bottom: TakoColor.hex("#0a0909"), stitch: TakoColor.hex("#d9d4cc"), ink: TakoColor.hex("#f2efe9"))
        case "developpeur":
            return Leather(top: TakoColor.hex("#2a2e2e"), bottom: TakoColor.hex("#080a0a"), stitch: TakoColor.hex("#bfeaea"), ink: TakoColor.hex("#eefafa"))
        default:
            return nil
        }
    }

    /// 51.9 : fond des widgets pour les autres thèmes : dégradé de leurs couleurs, lueur de l'accent.
    public static func gradient(_ hexes: [String]?) -> [Color]? {
        guard let hexes, hexes.count >= 2 else { return nil }
        return hexes.prefix(4).map { TakoColor.hex($0) }
    }

    /// Accent du thème s'il est connu, sinon la teinte classique.
    public static func accent(hex: String?, hue: Double, dark: Bool) -> Color {
        if let hex, !hex.isEmpty { return TakoColor.hex(hex) }
        return TakoColor.accent(hue: hue, dark: dark)
    }
}

/// Cuir grainé avec surpiqûre (dessiné en une passe, compatible widgets).
public struct LeatherSkinView: View {
    public let leather: WidgetSkin.Leather
    public var cornerRadius: CGFloat
    public var inset: CGFloat

    public init(_ leather: WidgetSkin.Leather, cornerRadius: CGFloat = 18, inset: CGFloat = 7) {
        self.leather = leather; self.cornerRadius = cornerRadius; self.inset = inset
    }

    public var body: some View {
        Canvas { g, size in
            let rect = CGRect(origin: .zero, size: size)
            g.fill(Path(rect), with: .radialGradient(Gradient(colors: [leather.top, leather.bottom]),
                                                     center: CGPoint(x: size.width * 0.5, y: size.height * 0.25),
                                                     startRadius: 0, endRadius: max(size.width, size.height) * 0.9))
            // Grain : petits points clairs et sombres, répartition pseudo-aléatoire stable.
            let count = Int(size.width * size.height / 38)
            for i in 0..<min(count, 2600) {
                let x = Self.rnd(i, 1) * size.width, y = Self.rnd(i, 2) * size.height, r = 0.8 + Self.rnd(i, 3) * 1.8
                g.fill(Path(ellipseIn: CGRect(x: x, y: y, width: r, height: r * 0.8)),
                       with: .color(Self.rnd(i, 4) > 0.5 ? Color.black.opacity(0.22) : Color.white.opacity(0.06)))
            }
            let stitch = rect.insetBy(dx: inset, dy: inset)
            g.stroke(Path(roundedRect: stitch, cornerRadius: max(4, cornerRadius - inset)),
                     with: .color(leather.stitch.opacity(0.55)), style: StrokeStyle(lineWidth: 1.2, dash: [5, 4]))
        }
    }

    static func rnd(_ i: Int, _ salt: Int) -> CGFloat {
        var x = UInt64(truncatingIfNeeded: i) &* 2_654_435_761 &+ UInt64(truncatingIfNeeded: salt) &* 40_503
        x ^= x >> 13; x = x &* 0x5bd1e995; x ^= x >> 15
        return CGFloat(x % 10_000) / 10_000
    }
}
