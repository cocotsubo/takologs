import SwiftUI

/// Lot 12 : animation d'ouverture « Curve » jouée juste après l'écran de lancement iOS.
/// Une courbe de session se dessine, le logo apparaît, puis tout s'efface (≈ 0,9 s).
/// Désactivée si « Réduire les animations » (iOS) ou si les animations de l'interface sont coupées dans TakoLogs.
struct LaunchIntro: View {
    var onFinish: () -> Void
    @Environment(\.palette) private var p
    @State private var draw: CGFloat = 0
    @State private var showLogo = false
    @State private var fade = false

    private static let curve: [Double] = (0..<60).map { i in
        let x = Double(i) / 59
        let rise = 1 / (1 + exp(-14 * (x - 0.22)))
        let fall = 1 / (1 + exp(12 * (x - 0.72)))
        return 0.08 + 0.84 * rise * fall
    }

    var body: some View {
        ZStack {
            GlassBackground()
            VStack(spacing: 28) {
                SessionCurveShape(points: Self.curve)
                    .trim(from: 0, to: draw)
                    .stroke(p.accent, style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
                    .shadow(color: p.accent.opacity(0.5), radius: 10)
                    .frame(width: 220, height: 90)
                TakoLogo(size: 64, vertical: true)
                    .opacity(showLogo ? 1 : 0)
                    .scaleEffect(showLogo ? 1 : 0.92)
            }
        }
        .opacity(fade ? 0 : 1)
        .allowsHitTesting(!fade)
        .accessibilityHidden(true)
        .task {
            Self.played = true
            // Version courte (≈ 0,9 s) : l'app reste utilisable dès que le fondu commence.
            withAnimation(.easeInOut(duration: 0.5)) { draw = 1 }
            try? await Task.sleep(for: .milliseconds(250))
            withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { showLogo = true }
            try? await Task.sleep(for: .milliseconds(400))
            withAnimation(.easeOut(duration: 0.22)) { fade = true }
            try? await Task.sleep(for: .milliseconds(240))
            onFinish()
        }
    }

    /// Jouée une seule fois par lancement (même si l'interface est reconstruite, ex. changement de langue).
    static var played = false

    /// Faut-il jouer l'intro ?
    static var enabled: Bool {
        AppSettings.shared.v.uiAnimations && !UIAccessibility.isReduceMotionEnabled && !AppSettings.shared.lite
            && TakoIntentBridge.pendingURL == nil   // pas d'intro si on arrive par une notification ou une action rapide
    }
}
