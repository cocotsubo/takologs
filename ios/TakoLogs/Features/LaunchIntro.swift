import SwiftUI

/// Écran de chargement animé (51.2), joué juste après l'écran de lancement iOS.
/// 1. Une courbe de session se dessine sur toute la largeur (délai, montée, pic, descente, comme les vraies courbes).
/// 2. Elle se resserre et retombe sur la cloche du logo officiel, pendant que le carré camel de l'icône apparaît derrière.
/// 3. « TakoLogs » s'affiche, puis tout s'efface (≈ 2,2 s au total).
/// Désactivée si « Réduire les animations » (iOS) ou si les animations de l'interface sont coupées dans TakoLogs.
struct LaunchIntro: View {
    var onFinish: () -> Void
    @Environment(\.palette) private var p
    @State private var draw: CGFloat = 0
    @State private var morph: CGFloat = 0
    @State private var showWord = false
    @State private var fade = false

    /// Couleurs du logo officiel (icône Camel).
    static let camelTop = Color(hex: "#c9a679")
    static let camelBottom = Color(hex: "#b48c5c")
    static let cream = Color(hex: "#f7efe3")

    private let canvas: CGFloat = 300
    private let iconSize: CGFloat = 132

    var body: some View {
        ZStack {
            GlassBackground()
            VStack(spacing: 18) {
                ZStack {
                    // Carré de l'icône : apparaît pendant que la courbe se pose dessus.
                    RoundedRectangle(cornerRadius: iconSize * 0.225, style: .continuous)
                        .fill(LinearGradient(colors: [Self.camelTop, Self.camelBottom], startPoint: .top, endPoint: .bottom))
                        .frame(width: iconSize, height: iconSize)
                        .shadow(color: Self.camelBottom.opacity(0.45), radius: 22, y: 10)
                        .scaleEffect(0.6 + 0.4 * morph)
                        .opacity(Double(morph))
                    IntroCurveShape(morph: morph, iconSize: iconSize)
                        .trim(from: 0, to: draw)
                        .stroke(strokeColor, style: StrokeStyle(lineWidth: 5 + (iconSize * 0.075 - 5) * morph, lineCap: .round, lineJoin: .round))
                        .shadow(color: p.accent.opacity(0.5 * Double(1 - morph)), radius: 10)
                }
                .frame(width: canvas, height: canvas * 0.62)

                HStack(spacing: 0) {
                    Text("Tako").foregroundStyle(p.foreground)
                    Text("Logs").foregroundStyle(p.accent)
                }
                .font(TakoFonts.heading(40, weight: .bold))
                .tracking(-0.5)
                .opacity(showWord ? 1 : 0)
                .offset(y: showWord ? 0 : 10)
            }
        }
        .opacity(fade ? 0 : 1)
        .allowsHitTesting(!fade)
        .accessibilityHidden(true)
        .task {
            Self.played = true
            // 1. La courbe progresse de gauche à droite.
            withAnimation(.easeInOut(duration: 0.95)) { draw = 1 }
            try? await Task.sleep(for: .milliseconds(1000))
            // 2. Elle revient sur le logo.
            withAnimation(.spring(response: 0.6, dampingFraction: 0.82)) { morph = 1 }
            try? await Task.sleep(for: .milliseconds(380))
            withAnimation(.easeOut(duration: 0.35)) { showWord = true }
            try? await Task.sleep(for: .milliseconds(600))
            // 3. Fondu : l'app est utilisable dès qu'il commence.
            withAnimation(.easeOut(duration: 0.25)) { fade = true }
            try? await Task.sleep(for: .milliseconds(260))
            onFinish()
        }
    }

    /// Couleur du trait : accent du thème pendant le tracé, crème du logo une fois posée sur l'icône.
    private var strokeColor: Color {
        morph < 0.5 ? p.accent : Self.cream
    }

    /// Jouée une seule fois par lancement (même si l'interface est reconstruite, ex. changement de langue).
    static var played = false

    /// Faut-il jouer l'intro ? (Un simple tracé : jouée aussi sur les iPhone modestes.)
    static var enabled: Bool {
        AppSettings.shared.v.uiAnimations && AppSettings.shared.v.launchIntro && !UIAccessibility.isReduceMotionEnabled
            && TakoIntentBridge.pendingURL == nil   // pas d'intro si on arrive par une notification ou une action rapide
    }
}

/// Courbe qui passe d'une courbe de session (large) à la cloche du logo (dans le carré de l'icône).
/// Les deux formes ont le même nombre de points : on interpole chaque point.
private struct IntroCurveShape: Shape {
    var morph: CGFloat
    var iconSize: CGFloat
    var animatableData: CGFloat {
        get { morph }
        set { morph = newValue }
    }

    private static let count = 64

    /// Courbe de session calculée avec le vrai modèle (délai, montée, pic, descente), avec une redose.
    private static let session: [CGPoint] = {
        let a = CurveParams(onset: 8, peakStart: 26, peakEnd: 48, total: 92)
        return (0..<count).map { i in
            let u = Double(i) / Double(count - 1)
            let t = u * 100
            let v = min(1, CurveMath.intensity(a, at: t) * 0.82 + CurveMath.intensity(a, at: t - 30) * 0.3)
            return CGPoint(x: u, y: v)
        }
    }()

    /// Cloche du logo officiel, en coordonnées 0…1 du carré de l'icône (pic légèrement à gauche, comme l'icône).
    private static let logo: [CGPoint] = (0..<count).map { i in
        let u = Double(i) / Double(count - 1)
        let peakAt = 0.42
        let h = u < peakAt ? CurveMath.smooth(u / peakAt) : CurveMath.smooth((1 - u) / (1 - peakAt))
        return CGPoint(x: 0.17 + 0.66 * u, y: 0.64 - 0.35 * h)
    }

    func path(in rect: CGRect) -> Path {
        let n = Self.count
        // Zone de la courbe large et zone de l'icône (centrée).
        let wide = rect.insetBy(dx: 8, dy: rect.height * 0.08)
        let icon = CGRect(x: rect.midX - iconSize / 2, y: rect.midY - iconSize / 2, width: iconSize, height: iconSize)
        let m = min(max(morph, 0), 1.05)
        let pts: [CGPoint] = (0..<n).map { i in
            let s = Self.session[i], l = Self.logo[i]
            let a = CGPoint(x: wide.minX + s.x * wide.width, y: wide.maxY - s.y * wide.height)
            let b = CGPoint(x: icon.minX + l.x * icon.width, y: icon.minY + l.y * icon.height)
            return CGPoint(x: a.x + (b.x - a.x) * m, y: a.y + (b.y - a.y) * m)
        }
        var path = Path()
        path.move(to: pts[0])
        for i in 1..<n {
            let mid = CGPoint(x: (pts[i - 1].x + pts[i].x) / 2, y: (pts[i - 1].y + pts[i].y) / 2)
            path.addQuadCurve(to: mid, control: pts[i - 1])
        }
        path.addLine(to: pts[n - 1])
        return path
    }
}
