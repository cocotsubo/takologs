import SwiftUI
import UIKit

/// Thèmes fantaisistes : palette complète, particules animées et icône assortie.
struct FantasyTheme: Identifiable, Equatable {
    enum Particles: String { case snow, hearts, bubbles, embers, stars, glitter }

    var id: String
    var fr: String
    var en: String
    var emoji: String
    var icon: String
    var forceDark: Bool
    var accent: String
    var accentLight: String
    var bgDark: String
    var bgLight: String
    var fgLight: String
    var blobs: [String]
    var particles: Particles?
    var noAurora = false

    var name: String { TL(fr, en) }

    static let all: [FantasyTheme] = [
        .init(id: "noel", fr: "Noël", en: "Christmas", emoji: "🎄", icon: "IconNoel", forceDark: true,
              accent: "#e8524a", accentLight: "#c8332f", bgDark: "#0d1a14", bgLight: "#f6efe6", fgLight: "#3a1a17",
              blobs: ["#c8332f", "#1f6b46", "#d9a441"], particles: .snow),
        .init(id: "amour", fr: "Amour", en: "Love", emoji: "💗", icon: "IconLove", forceDark: false,
              accent: "#ff6f9f", accentLight: "#e0457b", bgDark: "#22101a", bgLight: "#fff0f5", fgLight: "#5a1f36",
              blobs: ["#ff8fb1", "#ffb3a7", "#e0457b"], particles: .hearts),
        .init(id: "labo", fr: "Laboratoire", en: "Laboratory", emoji: "🧪", icon: "IconLab", forceDark: true,
              accent: "#5ff2d0", accentLight: "#159c85", bgDark: "#061517", bgLight: "#eef8f6", fgLight: "#0f3b3d",
              blobs: ["#1a6f6a", "#2bc4a6", "#7fdc6a"], particles: .bubbles),
        .init(id: "oled", fr: "OLED", en: "OLED", emoji: "⚫️", icon: "IconOLED", forceDark: true,
              accent: "#f2f2f2", accentLight: "#111111", bgDark: "#000000", bgLight: "#000000", fgLight: "#f2f2f2",
              blobs: ["#000000", "#000000", "#000000"], particles: nil, noAurora: true),
        .init(id: "halloween", fr: "Halloween", en: "Halloween", emoji: "🎃", icon: "IconHalloween", forceDark: true,
              accent: "#ff8a2a", accentLight: "#d9620d", bgDark: "#120819", bgLight: "#fbf0e6", fgLight: "#3b1259",
              blobs: ["#5b1d8c", "#ff8a2a", "#2b0d44"], particles: .embers),
        .init(id: "neon", fr: "Néon", en: "Neon", emoji: "🌃", icon: "IconNeon", forceDark: true,
              accent: "#3ff3ff", accentLight: "#0aa6c4", bgDark: "#07051a", bgLight: "#f1efff", fgLight: "#1a0630",
              blobs: ["#ff3ec8", "#3ff3ff", "#6b2cff"], particles: .stars),
        .init(id: "galaxie", fr: "Galaxie", en: "Galaxy", emoji: "🌌", icon: "IconGalaxy", forceDark: true,
              accent: "#b9a2ff", accentLight: "#5b3fc4", bgDark: "#07061a", bgLight: "#efeaff", fgLight: "#241a52",
              blobs: ["#4b2a8c", "#1d3a8a", "#8c2a7a"], particles: .stars),
        // Eden : pop Y2K pailletée, rose bonbon, orange cosmique et lilas, oreilles de chat sur l'icône.
        .init(id: "eden", fr: "Eden", en: "Eden", emoji: "😼", icon: "IconEden", forceDark: false,
              accent: "#ff5fae", accentLight: "#e0237f", bgDark: "#1c0716", bgLight: "#ffeaf5", fgLight: "#4d0f36",
              blobs: ["#ff3e96", "#ff8c46", "#9655ff"], particles: .glitter),
    ]

    static func find(_ id: String?) -> FantasyTheme? { all.first { $0.id == id } }

    func palette(dark: Bool, glassTint: Double) -> Palette {
        let d = dark || forceDark
        let acc = Color(hex: d ? accent : accentLight)
        let bg = Color(hex: d ? bgDark : bgLight)
        let fg = d ? Color(white: 0.94) : Color(hex: fgLight)
        return Palette(
            accent: acc, accentSoft: acc.opacity(0.18),
            foreground: fg, secondary: fg.opacity(0.62), background: bg,
            blob1: Color(hex: blobs[0]).opacity(d ? 0.55 : 0.45),
            blob2: Color(hex: blobs[1]).opacity(d ? 0.45 : 0.40),
            blob3: Color(hex: blobs[2]).opacity(d ? 0.45 : 0.35),
            glassTint: acc.opacity(0.08 + 0.3 * glassTint),
            good: Color(red: 0.30, green: 0.72, blue: 0.45),
            warn: Color(red: 0.95, green: 0.70, blue: 0.22),
            danger: Color(red: 0.95, green: 0.36, blue: 0.32),
            isDark: d)
    }
}

// MARK: - Particules (Canvas, sans état : positions calculées depuis le temps)

struct ParticleOverlay: View {
    let kind: FantasyTheme.Particles
    let color: Color
    @ObservedObject private var settings = AppSettings.shared

    private func rnd(_ i: Int, _ salt: Int) -> Double {
        var x = UInt64(truncatingIfNeeded: i &* 2654435761 &+ salt &* 40503)
        x ^= x >> 13; x = x &* 0x5bd1e995; x ^= x >> 15
        return Double(x % 10_000) / 10_000
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / max(settings.fps, 12))) { ctx in
            Canvas { g, size in
                let t = ctx.date.timeIntervalSinceReferenceDate
                let count = kind == .stars ? 40 : 24   // performances : moins de particules
                for i in 0..<count {
                    let speed = 0.02 + rnd(i, 1) * 0.05
                    let sway = sin(t * (0.4 + rnd(i, 2)) + Double(i)) * 18
                    let x = rnd(i, 3) * size.width + sway
                    let phase = (rnd(i, 4) + t * speed).truncatingRemainder(dividingBy: 1)
                    let s = 2 + rnd(i, 5) * 5
                    switch kind {
                    case .snow:
                        let y = phase * (size.height + 40) - 20
                        g.fill(Path(ellipseIn: CGRect(x: x, y: y, width: s, height: s)), with: .color(.white.opacity(0.35 + rnd(i, 6) * 0.45)))
                    case .hearts:
                        let y = (1 - phase) * (size.height + 40) - 20
                        g.draw(Text("♥").font(.system(size: 8 + s * 2)).foregroundStyle(color.opacity(0.25 + rnd(i, 6) * 0.3)), at: CGPoint(x: x, y: y))
                    case .bubbles:
                        let y = (1 - phase) * (size.height + 40) - 20
                        let r = 4 + s * 2
                        g.stroke(Path(ellipseIn: CGRect(x: x, y: y, width: r, height: r)), with: .color(color.opacity(0.25 + rnd(i, 6) * 0.3)), lineWidth: 1.2)
                    case .embers:
                        let y = (1 - phase) * (size.height + 40) - 20
                        g.fill(Path(ellipseIn: CGRect(x: x, y: y, width: s * 0.8, height: s * 0.8)), with: .color(color.opacity(0.25 + 0.5 * abs(sin(t * 2 + Double(i))))))
                    case .glitter:
                        // Paillettes ✦ qui scintillent en dérivant, rose / orange / lilas.
                        let y = (1 - phase) * (size.height + 40) - 20
                        let tw = 0.3 + 0.7 * abs(sin(t * (1.2 + rnd(i, 8) * 2) + Double(i)))
                        let tints: [Color] = [Color(hex: "#ff5fae"), Color(hex: "#ffa25c"), Color(hex: "#b48bff"), .white]
                        let c = tints[i % tints.count]
                        g.draw(Text(i % 7 == 0 ? "♡" : "✦").font(.system(size: 6 + s * 2.2, weight: .bold)).foregroundStyle(c.opacity(0.25 + 0.55 * tw)),
                               at: CGPoint(x: x, y: y))
                    case .stars:
                        let y = rnd(i, 7) * size.height
                        let tw = 0.2 + 0.8 * abs(sin(t * (0.5 + rnd(i, 8) * 1.5) + Double(i)))
                        g.fill(Path(ellipseIn: CGRect(x: rnd(i, 3) * size.width, y: y, width: s * 0.6, height: s * 0.6)), with: .color(.white.opacity(0.15 + 0.6 * tw)))
                    }
                }
            }
        }
        .allowsHitTesting(false)
    }
}

// MARK: - Sélecteur de thème fantaisiste

struct FantasyThemePicker: View {
    @EnvironmentObject private var theme: ThemeStore
    @ObservedObject private var icons = IconStore.shared
    @Environment(\.palette) private var p
    @State private var alsoIcon = true

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    item(nil, emoji: "✨", name: TL("Classique", "Classic"), colors: [p.accent, p.accent.opacity(0.4)])
                    ForEach(FantasyTheme.all) { f in
                        item(f, emoji: f.emoji, name: f.name, colors: f.blobs.map { Color(hex: $0) })
                    }
                }
                .padding(.vertical, 4)
            }
            .scrollClipDisabled()
            Toggle(TL("Changer aussi l’icône de l’app", "Also change the app icon"), isOn: $alsoIcon).font(.tako(.footnote))
        }
    }

    private func item(_ f: FantasyTheme?, emoji: String, name: String, colors: [Color]) -> some View {
        let selected = theme.settings.fantasy == f?.id
        return Button {
            withAnimation(.smooth) { theme.settings.fantasy = f?.id }
            if alsoIcon { icons.apply(f?.icon ?? "AppIcon") }
            Haptics.tap()
        } label: {
            VStack(spacing: 6) {
                Text(emoji).font(.title)
                    .frame(width: 64, height: 64)
                    .background(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(p.accent, lineWidth: selected ? 3 : 0))
                Text(name).font(.tako(.caption2, weight: .bold)).lineLimit(1)
            }
            .frame(width: 76)
        }
        .buttonStyle(.plain)
    }
}
