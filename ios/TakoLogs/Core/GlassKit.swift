import SwiftUI
import UIKit

// MARK: - Fond "aurore" + fond d'écran personnalisé

struct GlassBackground: View {
    @EnvironmentObject private var theme: ThemeStore
    @ObservedObject private var settings = AppSettings.shared
    @Environment(\.palette) private var p
    @State private var drift = false

    var body: some View {
        let lite = settings.lite
        let animate = !lite && !theme.settings.reduceMotion && !UIAccessibility.isReduceMotionEnabled
        ZStack {
            p.background
            if theme.settings.hasWallpaper, let img = theme.wallpaper {
                Image(uiImage: img)
                    .resizable()
                    .scaledToFill()
                    .blur(radius: lite ? 0 : theme.settings.wallpaperBlur)
                    .opacity(theme.settings.wallpaperOpacity)
                    .clipped()
            }
            if theme.settings.auroraBackground && !theme.isOLED {
                // Les taches de couleur sont rendues UNE fois (drawingGroup) puis seulement déplacées :
                // Core Animation interpole le décalage sans recalculer les flous à chaque image.
                GeometryReader { geo in
                    let w = geo.size.width, h = geo.size.height
                    // Correctif : la zone dessinée déborde de 20 % de chaque côté.
                    // Avant, le décalage de l'animation laissait voir une bande sombre sur le bord gauche (et droit).
                    ZStack {
                        p.background
                        blob(p.blob1, size: w * 1.0).offset(x: -w * 0.25, y: -h * 0.30)
                        blob(p.blob2, size: w * 0.9).offset(x: w * 0.30, y: h * 0.05)
                        blob(p.blob3, size: w * 1.1).offset(x: -w * 0.1, y: h * 0.38)
                    }
                    .frame(width: w * 1.4, height: h * 1.2)
                    .drawingGroup()
                    .offset(x: drift ? w * 0.06 : -w * 0.06, y: drift ? -h * 0.03 : h * 0.03)
                    .scaleEffect(drift ? 1.06 : 1.0)
                    .frame(width: w, height: h)
                    .clipped()
                }
                .onAppear {
                    guard animate else { return }
                    withAnimation(.easeInOut(duration: 16).repeatForever(autoreverses: true)) { drift = true }
                }
            }
            // Passe 9 : molécules en fond, qui tournent lentement (figées si animations réduites).
            if settings.v.moleculeBackground && !theme.isOLED {
                MoleculeBackdrop(color: p.foreground.opacity(p.isDark ? 0.10 : 0.09),
                                 animate: !lite && settings.v.uiAnimations && !theme.settings.reduceMotion && !UIAccessibility.isReduceMotionEnabled)
            }
            if settings.v.particles && !lite && !UIAccessibility.isReduceMotionEnabled, let fx = theme.fantasy?.particles {
                ParticleOverlay(kind: fx, color: p.accent)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }

    private func blob(_ c: Color, size: CGFloat) -> some View {
        Circle()
            .fill(RadialGradient(colors: [c, c.opacity(0)], center: .center, startRadius: 0, endRadius: size * 0.5))
            .frame(width: size, height: size)
    }
}

extension View {
    /// Applique le fond TakoLogs (aurore + fond d'écran) derrière un écran.
    func takoScreen() -> some View {
        self
            .font(.tako(.body))   // Lot 02 : police par défaut aussi dans les feuilles et pages poussées
            .scrollContentBackground(.hidden)
            .background { GlassBackground() }
    }

    /// Carte en verre liquide (iOS 26).
    func glassCard(radius: CGFloat? = nil, tint: Color? = nil, interactive: Bool = false) -> some View {
        modifier(GlassCardModifier(radius: radius, tint: tint, interactive: interactive))
    }
}

private struct GlassCardModifier: ViewModifier {
    @Environment(\.cardRadius) private var envRadius
    @Environment(\.palette) private var p
    @EnvironmentObject private var theme: ThemeStore
    var radius: CGFloat?
    var tint: Color?
    var interactive: Bool

    @ObservedObject private var settings = AppSettings.shared

    func body(content: Content) -> some View {
        let r = radius ?? envRadius
        let shape = RoundedRectangle(cornerRadius: r, style: .continuous)
        if settings.matteGlass {
            // Mode compatibilité : matériau simple (beaucoup moins coûteux que le verre liquide en liste).
            content
                .background((tint ?? p.glassTint).opacity(p.isDark ? 0.16 : 0.10), in: shape)
                .background(p.isDark ? Color.white.opacity(0.07) : Color.white.opacity(0.55), in: shape)
                .overlay(shape.stroke(Color.white.opacity(p.isDark ? 0.10 : 0.45), lineWidth: 0.6))
        } else {
            glassBody(content, shape: shape)
        }
    }

    @ViewBuilder
    private func glassBody(_ content: Content, shape: RoundedRectangle) -> some View {
        let base: Glass = theme.settings.clearGlass ? .clear : .regular
        let glass = base.tint(tint ?? p.glassTint.opacity(theme.settings.glassTint))
        if interactive {
            content.glassEffect(glass.interactive(), in: shape)
        } else {
            content.glassEffect(glass, in: shape)
        }
    }
}

// MARK: - Conteneur carte

struct GlassCard<Content: View>: View {
    var padding: CGFloat = 16
    var tint: Color? = nil
    @ViewBuilder var content: () -> Content

    var body: some View {
        content()
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassCard(tint: tint)
    }
}

// MARK: - En-tête de section (équivalent de `ag` du site)

struct SectionHeader: View {
    var kicker: String
    var title: String
    var subtitle: String? = nil
    var icon: String? = nil
    @Environment(\.palette) private var p

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                if let icon { Image(systemName: icon).font(.tako(.caption, weight: .bold)) }
                Text(kicker.uppercased())
                    .font(.tako(.caption, weight: .bold))
                    .tracking(1.2)
            }
            .foregroundStyle(p.accent)
            .padding(.horizontal, 10).padding(.vertical, 5)
            .glassEffect(.regular.tint(p.accent.opacity(0.15)), in: Capsule())

            Text(title)
                .font(.tako(.largeTitle, weight: .bold))
                .foregroundStyle(p.foreground)
            if let subtitle {
                Text(subtitle)
                    .font(.tako(.subheadline))
                    .foregroundStyle(p.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Petits composants

struct TakoChip: View {
    var text: String
    var icon: String? = nil
    var selected: Bool = false
    var color: Color? = nil
    var action: (() -> Void)? = nil
    @Environment(\.palette) private var p

    var body: some View {
        let label = HStack(spacing: 5) {
            if let icon { Image(systemName: icon).font(.tako(.caption2, weight: .bold)) }
            Text(text).font(.tako(.footnote, weight: .semibold)).lineLimit(1)
        }
        .padding(.horizontal, 12).padding(.vertical, 7)
        .foregroundStyle(selected ? Color.white : (color ?? p.foreground))

        if let action {
            Button(action: action) {
                label.glassEffect(selected ? .regular.tint((color ?? p.accent).opacity(0.85)).interactive() : .regular.interactive(), in: Capsule())
            }
            .buttonStyle(.plain)
        } else {
            label.glassEffect(selected ? .regular.tint((color ?? p.accent).opacity(0.85)) : .regular, in: Capsule())
        }
    }
}

struct StatTile: View {
    var value: String
    var label: String
    var icon: String? = nil
    @Environment(\.palette) private var p

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let icon { Image(systemName: icon).font(.tako(.footnote)).foregroundStyle(p.accent) }
            Text(value).font(.tako(.title2, weight: .bold)).monospacedDigit().foregroundStyle(p.foreground)
            Text(label).font(.tako(.caption)).foregroundStyle(p.secondary).lineLimit(2)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 20)
    }
}

struct EmptyStateView: View {
    var icon: String
    var title: String
    var message: String? = nil
    @Environment(\.palette) private var p

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: icon).font(.system(size: 36)).foregroundStyle(p.accent)
            Text(title).font(.tako(.headline)).foregroundStyle(p.foreground)
            if let message { Text(message).font(.tako(.subheadline)).foregroundStyle(p.secondary).multilineTextAlignment(.center) }
        }
        .frame(maxWidth: .infinity)
        .padding(28)
        .glassCard()
    }
}

struct RiskBanner: View {
    enum Kind { case danger, caution, info }
    var kind: Kind
    var title: String
    var message: String
    @Environment(\.palette) private var p

    var body: some View {
        let c: Color = kind == .danger ? p.danger : (kind == .caution ? p.warn : p.accent)
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: kind == .info ? "info.circle.fill" : "exclamationmark.triangle.fill")
                .foregroundStyle(c)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.tako(.subheadline, weight: .bold)).foregroundStyle(c)
                Text(message).font(.tako(.footnote)).foregroundStyle(p.foreground)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 18, tint: c.opacity(0.22))
    }
}

struct ProgressBar: View {
    var value: Double   // 0…100
    var color: Color
    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(color.opacity(0.18))
                Capsule().fill(color).frame(width: geo.size.width * CGFloat(min(max(value, 0), 100) / 100))
            }
        }
        .frame(height: 8)
    }
}

// MARK: - Mise en page "flux" pour les puces

struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxW = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowH: CGFloat = 0, width: CGFloat = 0
        for s in subviews {
            let sz = s.sizeThatFits(.unspecified)
            if x + sz.width > maxW && x > 0 {
                x = 0
                y += rowH + spacing
                rowH = 0
            }
            x += sz.width + spacing
            rowH = max(rowH, sz.height)
            width = max(width, x - spacing)
        }
        return CGSize(width: width, height: y + rowH)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowH: CGFloat = 0
        for s in subviews {
            let sz = s.sizeThatFits(.unspecified)
            if x + sz.width > bounds.maxX && x > bounds.minX {
                x = bounds.minX
                y += rowH + spacing
                rowH = 0
            }
            s.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(sz))
            x += sz.width + spacing
            rowH = max(rowH, sz.height)
        }
    }
}

// MARK: - Retour haptique

enum Haptics {
    static func tap() { UIImpactFeedback.light() }
    static func success() { UINotificationFeedbackGenerator().notificationOccurred(.success) }
    static func warning() { UINotificationFeedbackGenerator().notificationOccurred(.warning) }
}

private enum UIImpactFeedback {
    static func light() { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
}

// MARK: - Racine thématisée

/// Applique palette, tint, police et rayon des cartes à tout le sous-arbre.
struct ThemedRoot<Content: View>: View {
    @EnvironmentObject private var theme: ThemeStore
    @Environment(\.colorScheme) private var scheme
    @ViewBuilder var content: () -> Content

    var body: some View {
        let pal = theme.palette(dark: scheme == .dark)
        content()
            .environment(\.palette, pal)
            .environment(\.cardRadius, CGFloat(theme.settings.cornerRadius))
            .tint(pal.accent)
            .foregroundStyle(pal.foreground)
            // (passe 7) plus de .fontDesign ici : il pouvait remplacer Josefin par une police système.
            .font(.tako(.body))
    }
}
