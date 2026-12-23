import SwiftUI
import UIKit

// MARK: - 51.9.2 : la courbe au milieu, comme sur takologs.com/app
//
// La cloche du logo occupe le milieu de l'écran, entre le texte de l'étape et ses réglages.
// Au départ on voit le logo entier ; à la première étape, la caméra plonge sur le début de la courbe,
// puis un point avance d'un arrêt à l'autre. Chaque arrêt est une fonctionnalité : le point s'y pose,
// l'icône apparaît (la pause), puis le texte et les réglages de l'étape arrivent.
// Utilisé par le premier lancement (OnboardingView) et la présentation de mise à jour (AppTourView).

/// Un arrêt sur la courbe : une fonctionnalité ou un réglage.
struct JourneyStop {
    var icon: String
    var label: String
    /// Image du catalogue (modèle) à la place du symbole, pour l'icône TakoApp.
    var asset: String? = nil
}

/// La cloche du logo officiel (repère 1024 × 1024 de l'icône), échantillonnée pour avancer à vitesse constante.
enum LogoCurve {
    private static let segments: [[CGPoint]] = [
        [CGPoint(x: 182, y: 657), CGPoint(x: 240, y: 652), CGPoint(x: 282, y: 566), CGPoint(x: 332, y: 462)],
        [CGPoint(x: 332, y: 462), CGPoint(x: 384, y: 356), CGPoint(x: 420, y: 300), CGPoint(x: 474, y: 300)],
        [CGPoint(x: 474, y: 300), CGPoint(x: 546, y: 302), CGPoint(x: 592, y: 372), CGPoint(x: 642, y: 452)],
        [CGPoint(x: 642, y: 452), CGPoint(x: 702, y: 548), CGPoint(x: 762, y: 626), CGPoint(x: 843, y: 648)],
    ]

    /// Points de la courbe et longueur cumulée.
    private static let samples: (pts: [CGPoint], len: [CGFloat]) = {
        var pts: [CGPoint] = [segments[0][0]]
        for s in segments {
            for i in 1...100 {
                let t = CGFloat(i) / 100, u = 1 - t
                let a = u * u * u, b = 3 * u * u * t, c = 3 * u * t * t, d = t * t * t
                pts.append(CGPoint(x: a * s[0].x + b * s[1].x + c * s[2].x + d * s[3].x,
                                   y: a * s[0].y + b * s[1].y + c * s[2].y + d * s[3].y))
            }
        }
        var len: [CGFloat] = [0]
        for i in 1..<pts.count { len.append(len[i - 1] + hypot(pts[i].x - pts[i - 1].x, pts[i].y - pts[i - 1].y)) }
        return (pts, len)
    }()

    static var length: CGFloat { samples.len.last ?? 1 }

    /// La courbe entière.
    static let path: Path = {
        var p = Path()
        p.move(to: segments[0][0])
        for s in segments { p.addCurve(to: s[3], control1: s[1], control2: s[2]) }
        return p
    }()

    private static func index(at target: CGFloat) -> (lo: Int, hi: Int, k: CGFloat) {
        let len = samples.len
        var lo = 0, hi = len.count - 1
        while hi - lo > 1 { let m = (lo + hi) / 2; if len[m] < target { lo = m } else { hi = m } }
        let span = len[hi] - len[lo]
        return (lo, hi, span > 0 ? (target - len[lo]) / span : 0)
    }

    /// Point à la fraction `f` (0…1) de la longueur.
    static func point(_ f: CGFloat) -> CGPoint {
        let pts = samples.pts
        let (lo, hi, k) = index(at: min(max(f, 0), 1) * length)
        return CGPoint(x: pts[lo].x + (pts[hi].x - pts[lo].x) * k, y: pts[lo].y + (pts[hi].y - pts[lo].y) * k)
    }

    /// Portion parcourue, du début jusqu'à la fraction `f`.
    static func travelled(_ f: CGFloat) -> Path {
        var p = Path()
        guard f > 0 else { return p }
        let pts = samples.pts
        let (lo, _, _) = index(at: min(f, 1) * length)
        p.move(to: pts[0])
        if lo > 0 { for i in 1...lo { p.addLine(to: pts[i]) } }
        p.addLine(to: point(f))
        return p
    }

    /// Position d'un arrêt : réparti sur la courbe, en laissant un peu de marge aux deux bouts.
    static func stop(_ i: Int, of n: Int) -> CGFloat {
        n <= 1 ? 0.5 : 0.04 + CGFloat(i) / CGFloat(n - 1) * 0.92
    }

    /// Phase de la courbe, comme sur les sessions et sur le site.
    static func phase(_ f: CGFloat) -> String {
        f < 0.3 ? TL("Montée", "Onset") : f < 0.55 ? TL("Pic", "Peak") : f < 0.97 ? TL("Descente", "Come-down") : TL("Fin", "End")
    }
}

// MARK: - Bandeau central

/// La courbe zoomée, au milieu de l'écran. Glisser dessus passe à l'étape suivante ou précédente.
struct CurveJourneyBand: View {
    var stops: [JourneyStop]
    var step: Int
    @Environment(\.palette) private var p
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Color.clear
            .modifier(JourneyCamera(f: LogoCurve.stop(step, of: stops.count),
                                    zoom: step == 0 ? 0 : 1,
                                    stops: stops, current: step, p: p, pulse: !reduceMotion))
            .animation(reduceMotion ? .easeInOut(duration: 0.25) : .timingCurve(0.55, 0, 0.25, 1, duration: 1.15), value: step)
            .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.08),
                                         .init(color: .black, location: 0.92), .init(color: .clear, location: 1)],
                                 startPoint: .top, endPoint: .bottom))
            .accessibilityHidden(true)
    }
}

/// Caméra animée : `f` (position sur la courbe) et `zoom` (0 = logo entier, 1 = au ras de la courbe)
/// sont interpolés image par image pendant le trajet d'un arrêt à l'autre.
private struct JourneyCamera: ViewModifier, Animatable {
    var f: CGFloat
    var zoom: CGFloat
    let stops: [JourneyStop]
    let current: Int
    let p: Palette
    let pulse: Bool

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(f, zoom) }
        set { f = newValue.first; zoom = newValue.second }
    }

    private static func ease(_ x: CGFloat) -> CGFloat {
        let x = min(max(x, 0), 1)
        return x < 0.5 ? 4 * x * x * x : 1 - pow(-2 * x + 2, 3) / 2
    }

    /// Repère écran : `écran = ancre + (point du logo − centre) × échelle`.
    private struct Cam {
        var s: CGFloat
        var c: CGPoint
        var anchor: CGPoint
        func map(_ q: CGPoint) -> CGPoint { CGPoint(x: anchor.x + (q.x - c.x) * s, y: anchor.y + (q.y - c.y) * s) }
        var transform: CGAffineTransform { CGAffineTransform(a: s, b: 0, c: 0, d: s, tx: anchor.x - c.x * s, ty: anchor.y - c.y * s) }
    }

    private func camera(_ size: CGSize) -> Cam {
        let w = max(size.width, 1), h = max(size.height, 1)
        let z = Self.ease(zoom)
        let s0 = min(w, h) * 0.74 / 1024                     // logo entier
        let s1 = min(w * 1.9 / 661, h * 2.1 / 357)           // au ras de la courbe : un tiers de la cloche à l'écran
        let s = s0 * pow(s1 / s0, z)
        let cur = LogoCurve.point(f), look = LogoCurve.point(min(1, f + 40 / LogoCurve.length))
        let travel = CGPoint(x: cur.x + (look.x - cur.x) * 0.35, y: cur.y + (look.y - cur.y) * 0.35)
        let c = CGPoint(x: 512 + (travel.x - 512) * z, y: 512 + (travel.y - 512) * z)
        return Cam(s: s, c: c, anchor: CGPoint(x: w / 2, y: h * (0.5 - 0.06 * z)))
    }

    func body(content: Content) -> some View {
        GeometryReader { geo in
            let cam = camera(geo.size)
            let z = Self.ease(zoom)
            let dot = cam.map(LogoCurve.point(f))
            ZStack {
                Canvas { ctx, _ in draw(ctx, cam: cam, z: z, dot: dot) }

                // Arrêts déjà passés ou à venir : petites pastilles avec l'icône de la fonction.
                ForEach(stops.indices, id: \.self) { i in
                    let fi = LogoCurve.stop(i, of: stops.count)
                    StationDot(stop: stops[i], passed: fi <= f + 0.001, p: p)
                        .opacity(Double(z) * Double(1 - near(i)))
                        .position(cam.map(LogoCurve.point(fi)))
                }

                // Le point qui avance, avec son halo.
                TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !pulse)) { tl in
                    let ph = tl.date.timeIntervalSinceReferenceDate
                    ZStack {
                        Circle().fill(p.accent.opacity(0.25)).frame(width: 44 + 8 * sin(ph * 3.3), height: 44 + 8 * sin(ph * 3.3))
                        Circle().fill(Color.white).frame(width: 16, height: 16)
                            .overlay(Circle().stroke(p.accent, lineWidth: 4))
                    }
                }
                .opacity(Double(z))
                .position(dot)

                // L'arrêt où l'on se pose : l'icône grossit, le nom de la fonction apparaît. C'est la pause.
                ForEach(stops.indices, id: \.self) { i in
                    let k = near(i)
                    if k > 0.01 {
                        StationPause(stop: stops[i], k: k, p: p, pulse: pulse)
                            .opacity(Double(z))
                            .position(cam.map(LogoCurve.point(LogoCurve.stop(i, of: stops.count))))
                    }
                }
            }
        }
    }

    /// 1 quand le point est posé sur l'arrêt `i`, 0 quand il en est loin.
    private func near(_ i: Int) -> CGFloat {
        let d = abs(f - LogoCurve.stop(i, of: stops.count))
        let k = max(0, 1 - d / 0.035)
        return k * k * (3 - 2 * k)
    }

    private func draw(_ ctx: GraphicsContext, cam: Cam, z: CGFloat, dot: CGPoint) {
        let full = LogoCurve.path.applying(cam.transform)

        // 1. Le carré de l'icône, qui s'efface pendant le zoom.
        let squareAlpha = 1 - min(1, z / 0.5)
        if squareAlpha > 0 {
            let r = CGRect(origin: cam.map(.zero), size: CGSize(width: 1024 * cam.s, height: 1024 * cam.s))
            var g = ctx
            g.opacity = squareAlpha
            g.addFilter(.shadow(color: LaunchIntro.camelBottom.opacity(0.45), radius: 22, y: 10))
            g.fill(Path(roundedRect: r, cornerRadius: 230 * cam.s, style: .continuous),
                   with: .linearGradient(Gradient(colors: [LaunchIntro.camelTop, LaunchIntro.camelBottom]),
                                         startPoint: CGPoint(x: r.midX, y: r.minY), endPoint: CGPoint(x: r.midX, y: r.maxY)))
        }

        // 2. La route à venir, en pointillés.
        var a = ctx
        a.opacity = z
        a.stroke(full, with: .color(p.foreground.opacity(0.26)), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, dash: [4, 10]))

        // 3. La cloche blanche du logo, qui s'amincit et disparaît en plongeant dessus.
        if z < 1 {
            var w = ctx
            w.opacity = 1 - z
            w.stroke(full, with: .color(LaunchIntro.cream),
                     style: StrokeStyle(lineWidth: 60 * cam.s + (6 - 60 * cam.s) * z, lineCap: .round, lineJoin: .round))
        }

        // 4. Le chemin parcouru, à la couleur du thème.
        if f > 0 {
            var d = ctx
            d.opacity = z
            d.addFilter(.shadow(color: p.accent.opacity(0.5), radius: 8))
            d.stroke(LogoCurve.travelled(f).applying(cam.transform),
                     with: .linearGradient(Gradient(colors: [p.accent.opacity(0.55), p.accent]),
                                           startPoint: cam.map(LogoCurve.point(0)), endPoint: dot),
                     style: StrokeStyle(lineWidth: 6, lineCap: .round, lineJoin: .round))
        }
    }
}

/// Icône d'un arrêt (symbole ou image du catalogue).
private struct StopGlyph: View {
    var stop: JourneyStop
    var size: CGFloat
    var body: some View {
        if let asset = stop.asset {
            Image(asset).renderingMode(.template).resizable().scaledToFit().frame(width: size * 1.25, height: size * 1.25)
        } else {
            Image(systemName: stop.icon).font(.system(size: size, weight: .semibold))
        }
    }
}

/// Petite pastille sur la courbe.
private struct StationDot: View {
    var stop: JourneyStop
    var passed: Bool
    var p: Palette
    var body: some View {
        StopGlyph(stop: stop, size: 11)
            .foregroundStyle(passed ? ChatInk.on(p.accent, dark: p.isDark) : p.accent)
            .frame(width: 28, height: 28)
            .background(Circle().fill(passed ? p.accent : p.background))
            .overlay(Circle().stroke(p.accent, lineWidth: 2))
    }
}

/// L'arrêt en cours : grande pastille en verre, halo et nom de la fonction.
private struct StationPause: View {
    var stop: JourneyStop
    var k: CGFloat
    var p: Palette
    var pulse: Bool
    var body: some View {
        ZStack {
            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !pulse)) { tl in
                let ph = tl.date.timeIntervalSinceReferenceDate
                Circle().stroke(p.accent.opacity(0.35), lineWidth: 2)
                    .frame(width: 78 + 10 * sin(ph * 2.4), height: 78 + 10 * sin(ph * 2.4))
            }
            StopGlyph(stop: stop, size: 22)
                .foregroundStyle(ChatInk.on(p.accent, dark: p.isDark))
                .frame(width: 58, height: 58)
                .glassEffect(.regular.tint(p.accent.opacity(0.85)), in: Circle())
                .shadow(color: p.accent.opacity(0.45), radius: 14, y: 6)
            Text(stop.label)
                .font(.tako(.caption, weight: .bold))
                .lineLimit(1).fixedSize()
                .padding(.horizontal, 12).padding(.vertical, 6)
                .glassEffect(.regular, in: Capsule())
                .offset(y: 54)
                .opacity(Double(max(0, k * 1.4 - 0.4)))
        }
        .scaleEffect(0.45 + 0.55 * k)
        .opacity(Double(k))
    }
}

// MARK: - Pastille de phase (en haut, comme sur le site)

struct JourneyPhasePill: View {
    var step: Int
    var count: Int
    @Environment(\.palette) private var p

    var body: some View {
        let f = LogoCurve.stop(step, of: count)
        HStack(spacing: 10) {
            Text(LogoCurve.phase(f)).font(.tako(.footnote, weight: .bold))
                .contentTransition(.opacity)
            Capsule().fill(p.secondary.opacity(0.25)).frame(width: 64, height: 4)
                .overlay(alignment: .leading) { Capsule().fill(p.accent).frame(width: 64 * f, height: 4) }
            Text("\(step + 1)/\(count)").font(.tako(.footnote, weight: .bold)).monospacedDigit()
                .foregroundStyle(p.accent)
                .contentTransition(.numericText(value: Double(step)))
        }
        .padding(.horizontal, 14).padding(.vertical, 7)
        .glassEffect(.regular, in: Capsule())
        .animation(.smooth(duration: 1.1), value: step)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(TL("Étape \(step + 1) sur \(count)", "Step \(step + 1) of \(count)"))
    }
}

// MARK: - Mise en page : texte en haut, courbe au milieu, réglages en bas

struct CurveJourneyScaffold<Header: View, Controls: View, Footer: View>: View {
    let stops: [JourneyStop]
    @Binding var step: Int
    /// Faux tant que l'étape attend une saisie (ex. le prénom) : le glissement vers l'avant est alors ignoré.
    var canGoForward: Bool = true
    @ViewBuilder var header: (Int) -> Header
    @ViewBuilder var controls: (Int) -> Controls
    @ViewBuilder var footer: () -> Footer

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var viewportH: CGFloat = 700
    @State private var headerH: CGFloat = 140
    @State private var controlsH: CGFloat = 200
    @State private var keyboard = false

    /// La courbe prend toute la place libre entre le texte et les réglages, sans descendre sous une hauteur lisible.
    private var bandH: CGFloat {
        let minH: CGFloat = keyboard ? 0 : (viewportH < 560 ? 140 : 210)
        let maxH = max(minH, viewportH * (step == 0 ? 0.56 : 0.48))
        return min(max(viewportH - headerH - controlsH - 6, minH), maxH)
    }

    private var inTransition: AnyTransition {
        reduceMotion ? .opacity
            : .opacity.combined(with: .offset(y: 18)).animation(.smooth(duration: 0.45).delay(0.6))
    }
    private var outTransition: AnyTransition { .opacity.animation(.easeOut(duration: 0.18)) }

    var body: some View {
        VStack(spacing: 0) {
            JourneyPhasePill(step: step, count: stops.count)
                .padding(.top, 8)
                .opacity(step == 0 ? 0 : 1)
                .animation(.smooth, value: step == 0)

            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 0) {
                        ZStack(alignment: .topLeading) {
                            header(step)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .id(step)
                                .transition(.asymmetric(insertion: inTransition, removal: outTransition))
                        }
                        .padding(.horizontal, 24).padding(.top, 14)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { headerH = $0 }
                        .id("journey-top")

                        CurveJourneyBand(stops: stops, step: step)
                            .frame(height: bandH)
                            .contentShape(Rectangle())
                            .simultaneousGesture(swipe)

                        ZStack(alignment: .top) {
                            VStack(alignment: .leading, spacing: 16) { controls(step) }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .id(step)
                                .transition(.asymmetric(insertion: inTransition, removal: outTransition))
                        }
                        .padding(.horizontal, 24).padding(.bottom, 20)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { controlsH = $0 }
                    }
                    .frame(maxWidth: 560)
                    .frame(maxWidth: .infinity)
                }
                .scrollDismissesKeyboard(.interactively)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { viewportH = $0 }
                .onChange(of: step) { _, _ in
                    withAnimation(.smooth(duration: 0.4)) { proxy.scrollTo("journey-top", anchor: .top) }
                }
            }

            footer()
        }
        .animation(.smooth(duration: 0.55), value: bandH)
        .onChange(of: step) { _, _ in
            // Petit tic quand le point se pose sur l'arrêt suivant.
            Task { try? await Task.sleep(for: .milliseconds(reduceMotion ? 50 : 1050)); Haptics.tap() }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in keyboard = true }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in keyboard = false }
    }

    /// Glisser sur la courbe : vers la gauche pour avancer, vers la droite pour revenir.
    private var swipe: some Gesture {
        DragGesture(minimumDistance: 24).onEnded { v in
            let dx = v.translation.width
            guard abs(dx) > 50, abs(dx) > abs(v.translation.height) * 1.4 else { return }
            if dx < 0, step < stops.count - 1, canGoForward { step += 1 }
            else if dx > 0, step > 0 { step -= 1 }
        }
    }
}
