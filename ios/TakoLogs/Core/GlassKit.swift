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
            if theme.settings.auroraBackground && !theme.isOLED && theme.fantasy?.noAurora != true {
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
            if let scene = theme.fantasy?.scene, !theme.settings.hasWallpaper {
                // 60.0 : le décor Rétro 1 bit glisse lentement, comme un fond d'écran dynamique.
                if scene == .retro { RetroPanningScene(animate: animate) } else { ThemeSceneView(scene: scene) }
            }
            // Passe 9 : molécules en fond, qui tournent lentement (figées si animations réduites).
            if settings.v.moleculeBackground && !theme.isOLED && theme.fantasy?.scene == nil && theme.fantasy?.noMolecules != true {
                MoleculeBackdrop(color: p.foreground.opacity(p.isDark ? 0.10 : 0.09),
                                 animate: !lite && settings.v.uiAnimations && !theme.settings.reduceMotion && !UIAccessibility.isReduceMotionEnabled)
            }
            if settings.v.particles && (!lite || settings.particlesAllowedInLite) && !UIAccessibility.isReduceMotionEnabled, let fx = theme.fantasy?.particles {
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
            .modifier(MacReadableWidth())
            .background { GlassBackground() }
    }

    /// Carte en verre liquide (iOS 26).
    func glassCard(radius: CGFloat? = nil, tint: Color? = nil, interactive: Bool = false) -> some View {
        modifier(GlassCardModifier(radius: radius, tint: tint, interactive: interactive))
    }

    /// Carte d'une ligne de longue liste : Liquid Glass, ou verre « peint » sur les iPhone modestes (voir `AppSettings.lightRows`).
    @ViewBuilder
    func glassRow(radius: CGFloat = 22) -> some View {
        if let surface = ThemeStore.shared.fantasy?.surface, surface != .glass { modifier(SurfaceCardModifier(surface: surface, radius: radius, tint: nil)) }
        else if AppSettings.shared.lightRows { modifier(PaintedGlassModifier(radius: radius)) }
        else { glassCard(radius: radius, interactive: true) }
    }
}

/// Aspect du verre (voile, reflet en haut, liseré) avec de simples dégradés : aucun flou à recalculer pendant le défilement.
private struct PaintedGlassModifier: ViewModifier {
    @Environment(\.palette) private var p
    var radius: CGFloat

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let hi = p.isDark ? 0.13 : 0.72, lo = p.isDark ? 0.05 : 0.46
        content
            .background {
                shape.fill(LinearGradient(colors: [.white.opacity(hi), .white.opacity(lo)], startPoint: .top, endPoint: .bottom))
                shape.fill(p.accent.opacity(p.isDark ? 0.06 : 0.05))
            }
            .overlay {
                shape.strokeBorder(LinearGradient(colors: [.white.opacity(p.isDark ? 0.30 : 0.95), .white.opacity(p.isDark ? 0.05 : 0.30)],
                                                  startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 0.8)
                    .allowsHitTesting(false)
            }
            .contentShape(shape)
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
        if let surface = theme.fantasy?.surface, surface != .glass {
            // 51.2.1 : Minimal, Skéomorphisme, Hermès remplacent le verre par leur propre matière.
            content.modifier(SurfaceCardModifier(surface: surface, radius: r, tint: tint))
        } else if settings.matteGlass {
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

/// 51.2.1 : cartes des thèmes à matière propre.
/// - flat (Minimal) : aplat uni, contour net, aucun flou. Lisibilité maximale.
/// - skeuo (Skéomorphisme) : cellule blanche brillante, liseré gris, ombre portée, reflet en haut, comme les listes d'iOS 6.
/// - leather (Hermès) : cuir grainé en dégradé, surpiqûre pointillée.
struct SurfaceCardModifier: ViewModifier {
    @Environment(\.palette) private var p
    var surface: FantasyTheme.Surface
    var radius: CGFloat
    var tint: Color?

    func body(content: Content) -> some View {
        switch surface {
        case .glass:
            content
        case .flat:
            let shape = RoundedRectangle(cornerRadius: min(radius, 14), style: .continuous)
            content
                .background((tint ?? .clear).opacity(0.25), in: shape)
                .background(p.background, in: shape)
                .overlay(shape.strokeBorder(p.foreground, lineWidth: 1.5).allowsHitTesting(false))
                .contentShape(shape)
        case .skeuo:
            let shape = RoundedRectangle(cornerRadius: min(radius, 11), style: .continuous)
            content
                .background {
                    ZStack {
                        shape.fill(LinearGradient(colors: [Color(white: 1), Color(white: 0.94)], startPoint: .top, endPoint: .bottom))
                        if let tint { shape.fill(tint.opacity(0.18)) }
                        // Reflet brillant sur la moitié haute.
                        shape.fill(LinearGradient(colors: [.white.opacity(0.9), .white.opacity(0)], startPoint: .top, endPoint: .center))
                            .padding(1)
                    }
                    .shadow(color: .black.opacity(0.28), radius: 1.5, y: 1.5)
                }
                .overlay(shape.strokeBorder(Color(hex: "#a7b0bb"), lineWidth: 1).allowsHitTesting(false))
                .overlay(shape.inset(by: 1).stroke(Color.white.opacity(0.9), lineWidth: 1).mask(LinearGradient(colors: [.white, .clear], startPoint: .top, endPoint: .center)).allowsHitTesting(false))
                .contentShape(shape)
        case .leather:
            let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
            // 51.9 : marge supplémentaire pour que le texte ne colle pas à la couture.
            content.padding(5)
                .background {
                    ZStack {
                        shape.fill(LinearGradient(colors: [Color(hex: "#7a4120"), Color(hex: "#55290f")], startPoint: .topLeading, endPoint: .bottomTrailing))
                        if let tint { shape.fill(tint.opacity(0.22)) }
                        LeatherGrain().clipShape(shape).opacity(0.5)
                    }
                    .shadow(color: .black.opacity(0.45), radius: 6, y: 3)
                }
                .overlay(shape.inset(by: 3.5).stroke(Color(hex: "#f3d9a8").opacity(0.75), style: StrokeStyle(lineWidth: 1.2, dash: [6, 4])).allowsHitTesting(false))
                .contentShape(shape)
        case .blackLeather:
            // 51.6 — Cuir noir : cuir grainé noir, surpiqûre ivoire.
            let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
            content.padding(5)
                .background {
                    ZStack {
                        shape.fill(LinearGradient(colors: [Color(hex: "#2e2b29"), Color(hex: "#121110")], startPoint: .topLeading, endPoint: .bottomTrailing))
                        if let tint { shape.fill(tint.opacity(0.18)) }
                        LeatherGrain().clipShape(shape).opacity(0.55)
                    }
                    .shadow(color: .black.opacity(0.6), radius: 6, y: 3)
                }
                .overlay(shape.inset(by: 3.5).stroke(Color(hex: "#e6dfd3").opacity(0.6), style: StrokeStyle(lineWidth: 1.2, dash: [6, 4])).allowsHitTesting(false))
                .contentShape(shape)
        case .system:
            // 51.6 — iOS classique : cellule groupée unie (blanc sur gris clair, gris foncé sur noir), sans bordure.
            let shape = RoundedRectangle(cornerRadius: min(radius, 12), style: .continuous)
            content
                .background((tint ?? .clear).opacity(0.14), in: shape)
                .background(p.isDark ? Color(hex: "#1c1c1e") : Color.white, in: shape)
                .contentShape(shape)
        case .pixel:
            // 60.0 — Rétro 1 bit : fenêtre blanche, contour noir de 2 pt, ombre portée dure (sans flou).
            let shape = RoundedRectangle(cornerRadius: min(radius, 5), style: .continuous)
            content
                .background((tint ?? .clear).opacity(0.14), in: shape)
                .background(Color.white, in: shape)
                .background(shape.fill(Color.black).offset(x: 3, y: 3))
                .overlay(shape.strokeBorder(Color.black, lineWidth: 2).allowsHitTesting(false))
                .contentShape(shape)
        case .wiki:
            // 60.0 — Encyclopédie : bloc de page net, filet gris bleuté, ombre très légère.
            let shape = RoundedRectangle(cornerRadius: min(radius, 10), style: .continuous)
            content
                .background((tint ?? .clear).opacity(0.10), in: shape)
                .background(p.isDark ? Color(hex: "#1b1d2a") : Color.white, in: shape)
                .overlay(shape.strokeBorder(p.isDark ? Color(hex: "#2e3246") : Color(hex: "#d3d6e4"), lineWidth: 1).allowsHitTesting(false))
                .shadow(color: Color(hex: "#1d1f2b").opacity(0.06), radius: 4, y: 2)
                .contentShape(shape)
        case .archive:
            // 60.0 — Archives : papier sombre, double filet doré.
            let shape = RoundedRectangle(cornerRadius: min(radius, 6), style: .continuous)
            content
                .background((tint ?? .clear).opacity(0.14), in: shape)
                .background(LinearGradient(colors: [Color(hex: "#241d13"), Color(hex: "#18130c")], startPoint: .top, endPoint: .bottom), in: shape)
                .overlay(shape.strokeBorder(Color(hex: "#8a7046").opacity(0.75), lineWidth: 1).allowsHitTesting(false))
                .overlay(shape.inset(by: 3.5).stroke(Color(hex: "#8a7046").opacity(0.28), lineWidth: 0.6).allowsHitTesting(false))
                .contentShape(shape)
        case .clear:
            // 60.0 — Futuriste : carte entièrement transparente, simple filet dégradé.
            let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
            content
                .background((tint ?? .clear).opacity(0.06), in: shape)
                .overlay(shape.strokeBorder(LinearGradient(colors: [p.foreground.opacity(0.30), p.foreground.opacity(0.05), p.accent.opacity(0.22)],
                                                           startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 0.6).allowsHitTesting(false))
                .contentShape(shape)
        case .aero:
            // 51.6 — Aero Glass (Windows 7) : verre bleuté translucide, reflet brillant en haut, liseré blanc et contour sombre.
            let shape = RoundedRectangle(cornerRadius: min(radius, 10), style: .continuous)
            content
                .background {
                    ZStack {
                        shape.fill(.ultraThinMaterial)
                        shape.fill(LinearGradient(colors: [Color(hex: "#9fd8ff").opacity(p.isDark ? 0.30 : 0.45), Color(hex: "#2a7fd4").opacity(p.isDark ? 0.30 : 0.22)],
                                                  startPoint: .top, endPoint: .bottom))
                        if let tint { shape.fill(tint.opacity(0.15)) }
                        shape.fill(LinearGradient(colors: [.white.opacity(0.55), .white.opacity(0.08), .clear], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.48)))
                            .padding(1)
                    }
                    .shadow(color: .black.opacity(0.25), radius: 5, y: 2)
                }
                .overlay(shape.inset(by: 1).stroke(Color.white.opacity(0.75), lineWidth: 1).allowsHitTesting(false))
                .overlay(shape.strokeBorder(Color(hex: "#0b2a4a").opacity(0.55), lineWidth: 1).allowsHitTesting(false))
                .contentShape(shape)
        }
    }
}

/// Grain de cuir (points aléatoires, dessinés une fois).
struct LeatherGrain: View {
    var body: some View {
        Canvas { g, size in
            var seed: UInt64 = 0x9E3779B97F4A7C15
            func next() -> CGFloat { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return CGFloat(seed >> 33) / CGFloat(UInt32.max >> 1) }
            let n = Int(size.width * size.height / 90)
            for _ in 0..<min(n, 6000) {
                let x = next() * size.width, y = next() * size.height, r = 1 + next() * 2.4
                g.fill(Path(ellipseIn: CGRect(x: x, y: y, width: r, height: r * 0.8)), with: .color(next() > 0.5 ? .black.opacity(0.18) : .white.opacity(0.07)))
            }
        }
        .drawingGroup()
        .allowsHitTesting(false)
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
    private static var on: Bool { AppSettings.shared.v.haptics }
    static func tap() { if on { UIImpactFeedback.light() } }
    static func success() { if on { UINotificationFeedbackGenerator().notificationOccurred(.success) } }
    static func warning() { if on { UINotificationFeedbackGenerator().notificationOccurred(.warning) } }
}

private enum UIImpactFeedback {
    static func light() { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
}

// MARK: - Racine thématisée

/// Applique palette, tint, police et rayon des cartes à tout le sous-arbre.
struct ThemedRoot<Content: View>: View {
    @EnvironmentObject private var theme: ThemeStore
    @ObservedObject private var app = AppSettings.shared
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var systemType
    @ViewBuilder var content: () -> Content

    var body: some View {
        let pal = theme.palette(dark: scheme == .dark)
        content()
            // 51.3 : taille et graisse du texte choisies dans Affichage personnalisé.
            .dynamicTypeSize(app.dynamicType ?? systemType)
            .environment(\.legibilityWeight, app.v.boldText ? .bold : .regular)
            .environment(\.palette, pal)
            .environment(\.cardRadius, CGFloat(theme.settings.cornerRadius))
            .tint(pal.accent)
            .foregroundStyle(pal.foreground)
            // (passe 7) plus de .fontDesign ici : il pouvait remplacer Josefin par une police système.
            .font(.tako(.body))
    }
}


/// 51.5 (Mac) : sur une grande fenêtre, le contenu des pages reste sur une colonne lisible et centrée
/// (marges latérales du défilement), au lieu de cartes étirées sur toute la largeur.
struct MacReadableWidth: ViewModifier {
    @State private var width: CGFloat = 0
    func body(content: Content) -> some View {
        #if targetEnvironment(macCatalyst)
        content
            .contentMargins(.horizontal, max(0, (width - 900) / 2), for: .scrollContent)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        #else
        content
        #endif
    }
}
