import SwiftUI

// MARK: - Couleurs HSL (même logique que les variables CSS du site)

public enum TakoColor {
    /// Convertit HSL (h 0…360, s 0…1, l 0…1) en Color SwiftUI.
    public static func hsl(_ h: Double, _ s: Double, _ l: Double, _ a: Double = 1) -> Color {
        let v = l + s * min(l, 1 - l)
        let sb = v == 0 ? 0 : 2 * (1 - l / v)
        let hh = (h.truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360) / 360
        return Color(hue: hh, saturation: sb, brightness: v, opacity: a)
    }

    /// Couleur d'accent ("clay-500") pour une teinte donnée. hue < 0 → monochrome.
    public static func accent(hue: Double, dark: Bool) -> Color {
        if hue < 0 { return dark ? Color(white: 0.94) : Color(white: 0.07) }
        return dark ? hsl(hue, 0.52, 0.58) : hsl(hue, 0.38, 0.48)
    }
}

// MARK: - Courbe lissée

/// Trace une courbe à partir de valeurs 0…1 (lissage par points médians).
public struct SessionCurveShape: Shape {
    public var points: [Double]
    public var closed: Bool
    public var inset: CGFloat

    public init(points: [Double], closed: Bool = false, inset: CGFloat = 4) {
        self.points = points
        self.closed = closed
        self.inset = inset
    }

    public func path(in rect: CGRect) -> Path {
        var path = Path()
        let n = points.count
        guard n > 1 else { return path }
        let h = max(rect.height - inset * 2, 1)
        func pt(_ i: Int) -> CGPoint {
            let x = rect.minX + rect.width * CGFloat(i) / CGFloat(n - 1)
            let y = rect.maxY - inset - CGFloat(min(max(points[i], 0), 1)) * h
            return CGPoint(x: x, y: y)
        }
        path.move(to: pt(0))
        for i in 1..<n {
            let prev = pt(i - 1)
            let cur = pt(i)
            let mid = CGPoint(x: (prev.x + cur.x) / 2, y: (prev.y + cur.y) / 2)
            path.addQuadCurve(to: mid, control: prev)
            if i == n - 1 { path.addQuadCurve(to: cur, control: cur) }
        }
        if closed {
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.closeSubpath()
        }
        return path
    }
}

/// Courbe de session avec remplissage dégradé et repère "maintenant".
public struct SessionCurveView: View {
    public var points: [Double]
    public var nowFraction: Double
    public var accent: Color
    public var showNow: Bool

    public init(points: [Double], nowFraction: Double, accent: Color, showNow: Bool = true) {
        self.points = points
        self.nowFraction = nowFraction
        self.accent = accent
        self.showNow = showNow
    }

    public var body: some View {
        GeometryReader { geo in
            let x = geo.size.width * CGFloat(min(max(nowFraction, 0), 1))
            ZStack(alignment: .topLeading) {
                SessionCurveShape(points: points, closed: true)
                    .fill(LinearGradient(colors: [accent.opacity(0.45), accent.opacity(0.04)], startPoint: .top, endPoint: .bottom))
                SessionCurveShape(points: points)
                    .stroke(accent, style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
                if showNow {
                    // portion déjà vécue, légèrement plus marquée
                    SessionCurveShape(points: points, closed: true)
                        .fill(accent.opacity(0.22))
                        .mask(alignment: .leading) {
                            Rectangle().frame(width: x)
                        }
                    Rectangle()
                        .fill(accent)
                        .frame(width: 1.5, height: geo.size.height)
                        .offset(x: x - 0.75)
                    Circle()
                        .fill(accent)
                        .frame(width: 7, height: 7)
                        .offset(x: x - 3.5, y: yAt(x: x, size: geo.size) - 3.5)
                }
            }
        }
    }

    private func yAt(x: CGFloat, size: CGSize) -> CGFloat {
        let n = points.count
        guard n > 1 else { return size.height }
        let f = min(max(Double(x / max(size.width, 1)), 0), 1) * Double(n - 1)
        let i = min(Int(f), n - 2)
        let t = f - Double(i)
        let v = points[i] * (1 - t) + points[i + 1] * t
        return size.height - 4 - CGFloat(v) * (size.height - 8)
    }
}


// MARK: - Passe 9 : courbes multicolores partagées (app, widgets, Live Activity)

extension TakoColor {
    /// Couleur depuis « #rrggbb » (ou « rrggbb »).
    public static func hex(_ s: String) -> Color {
        var h = s.trimmingCharacters(in: .whitespaces)
        if h.hasPrefix("#") { h.removeFirst() }
        guard h.count >= 6, let v = UInt64(h.prefix(6), radix: 16) else { return .accentColor }
        return Color(red: Double((v >> 16) & 0xff) / 255, green: Double((v >> 8) & 0xff) / 255, blue: Double(v & 0xff) / 255)
    }
}

/// Une courbe par substance, chacune à sa couleur, avec repère « maintenant ».
public struct MultiSessionCurveView: View {
    public var series: [[Double]]
    public var colors: [Color]
    public var nowFraction: Double
    public var showNow: Bool
    public var marker: Color

    public init(series: [[Double]], colors: [Color], nowFraction: Double, showNow: Bool = true, marker: Color = .white) {
        self.series = series; self.colors = colors; self.nowFraction = nowFraction; self.showNow = showNow; self.marker = marker
    }

    public var body: some View {
        GeometryReader { geo in
            let x = geo.size.width * CGFloat(min(max(nowFraction, 0), 1))
            ZStack(alignment: .topLeading) {
                ForEach(Array(series.enumerated()), id: \.offset) { i, pts in
                    let c = i < colors.count ? colors[i] : marker
                    SessionCurveShape(points: pts, closed: true)
                        .fill(LinearGradient(colors: [c.opacity(0.32), c.opacity(0.03)], startPoint: .top, endPoint: .bottom))
                    SessionCurveShape(points: pts)
                        .stroke(c, style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
                }
                if showNow {
                    Rectangle().fill(marker.opacity(0.8)).frame(width: 1.5, height: geo.size.height).offset(x: x - 0.75)
                }
            }
        }
    }
}


// MARK: - Logo (cloche) partagé — app, widgets, Live Activity, montre (v51.3)

/// La cloche du logo TakoLogs, en coordonnées du carré donné (même tracé que l'icône).
public struct TakoBellShape: Shape {
    public init() {}
    public func path(in rect: CGRect) -> Path {
        let n = 64
        let pts: [CGPoint] = (0..<n).map { i in
            let u = Double(i) / Double(n - 1)
            let peakAt = 0.42
            let h = u < peakAt ? CurveMath.smooth(u / peakAt) : CurveMath.smooth((1 - u) / (1 - peakAt))
            return CGPoint(x: rect.minX + (0.17 + 0.66 * u) * rect.width, y: rect.minY + (0.64 - 0.35 * h) * rect.height)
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

/// Pictogramme du logo (la courbe seule), centré et à la taille d'un symbole : remplace « + » et 🐙.
/// Prend la couleur de premier plan courante (`foregroundStyle`).
public struct TakoLogoGlyph: View {
    public var size: CGFloat
    public var weight: CGFloat
    public init(size: CGFloat = 20, weight: CGFloat = 0.13) { self.size = size; self.weight = weight }
    public var body: some View {
        // La cloche occupe 66 % × 35 % de son carré : on l'agrandit (×1,36) et on la recentre.
        let k: CGFloat = 1.36
        TakoBellShape()
            .stroke(style: StrokeStyle(lineWidth: size * weight, lineCap: .round, lineJoin: .round))
            .frame(width: size * k, height: size * k)
            .offset(y: size * k * (0.5 - 0.465))
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}
