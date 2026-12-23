import SwiftUI

// MARK: - Lecture de la courbe (v51.3)
//
// Superposée à une courbe de session :
//  • repères permanents « Montée », « Pic xx % », « Descente » posés sur la courbe ;
//  • appui long puis glisser : heure, intensité en %, stade de chaque substance (en %)
//    et BPM enregistrés à cet instant (Santé ou saisie manuelle).

/// Une prise telle qu'elle est tracée, avec son nom et sa couleur.
struct CurveInsightEntry: Identifiable {
    let id = UUID()
    var name: String
    var color: Color
    var item: CurveMath.Item
}

struct CurveInsightOverlay: View {
    let points: [Double]
    let start: Date
    let end: Date
    var entries: [CurveInsightEntry] = []
    var heart: [HeartPoint] = []
    var inset: CGFloat = 4          // même marge que SessionCurveShape
    var showMarkers: Bool = true

    @Environment(\.palette) private var p
    @State private var scrub: CGFloat?      // 0…1, nil hors appui
    @State private var pressing = false

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            ZStack(alignment: .topLeading) {
                if showMarkers && scrub == nil { markers(size) }
                if let f = scrub { scrubLayer(f, size) }
            }
            .frame(width: size.width, height: size.height)
            .contentShape(Rectangle())
            .gesture(
                LongPressGesture(minimumDuration: 0.25)
                    .sequenced(before: DragGesture(minimumDistance: 0))
                    .onChanged { v in
                        switch v {
                        case .first(true):
                            if !pressing { pressing = true }
                        case .second(true, let drag):
                            if let drag { scrub = min(max(drag.location.x / max(size.width, 1), 0), 1) }
                            else if scrub == nil { scrub = 0.5 }
                        default: break
                        }
                    }
                    .onEnded { _ in
                        pressing = false
                        withAnimation(.easeOut(duration: 0.2)) { scrub = nil }
                    }
            )
            .sensoryFeedback(.selection, trigger: pressing) { _, new in new }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilitySummary)
        #if DEBUG
        // Captures : `simctl launch … -tlScrub 0.62` affiche la lecture au doigt à 62 % de la courbe.
        .onAppear {
            let a = ProcessInfo.processInfo.arguments
            if let i = a.firstIndex(of: "-tlScrub"), i + 1 < a.count, let v = Double(a[i + 1]) { scrub = CGFloat(v) }
        }
        #endif
    }

    // MARK: Géométrie

    private func y(_ v: Double, _ size: CGSize) -> CGFloat {
        size.height - inset - CGFloat(min(max(v, 0), 1)) * max(size.height - inset * 2, 1)
    }
    private func value(at f: Double) -> Double {
        guard points.count > 1 else { return points.first ?? 0 }
        let x = f * Double(points.count - 1)
        let i = min(Int(x), points.count - 2)
        let r = x - Double(i)
        return points[i] * (1 - r) + points[i + 1] * r
    }
    private func date(at f: Double) -> Date { start.addingTimeInterval(end.timeIntervalSince(start) * f) }

    // MARK: Repères permanents

    private struct Landmarks {
        var peakIndex: Int
        var peak: Double
        var riseIndex: Int?     // mi-montée (50 % du pic) avant le pic
        var fallIndex: Int?     // mi-descente après le pic
    }

    private var landmarks: Landmarks? {
        guard points.count > 2, let peak = points.max(), peak > 0.02, let pi = points.firstIndex(of: peak) else { return nil }
        let half = peak / 2
        let rise = (0..<pi).last { points[$0] <= half }
        let fall = (pi..<points.count).first { points[$0] <= half }
        return Landmarks(peakIndex: pi, peak: peak, riseIndex: rise, fallIndex: fall)
    }

    @ViewBuilder
    private func markers(_ size: CGSize) -> some View {
        if let lm = landmarks {
            let n = CGFloat(points.count - 1)
            let px = size.width * CGFloat(lm.peakIndex) / n
            let py = y(lm.peak, size)
            Circle().fill(p.foreground).frame(width: 7, height: 7)
                .overlay(Circle().stroke(p.background.opacity(0.6), lineWidth: 1.5))
                .position(x: px, y: py)
            tag("\(TL("Pic", "Peak")) \(pct(lm.peak))", systemImage: "arrowtriangle.up.fill", strong: true)
                .position(x: clampX(px, size, 46), y: max(py - 16, 12))
            if let r = lm.riseIndex, r > 0 {
                let rx = size.width * CGFloat(r) / n
                tag(TL("Montée", "Come-up"), systemImage: "arrow.up.right")
                    .position(x: clampX(rx, size, 40), y: min(y(points[r], size) - 14, size.height - 12))
            }
            if let f = lm.fallIndex, f < points.count - 1 {
                let fx = size.width * CGFloat(f) / n
                tag(TL("Descente", "Come-down"), systemImage: "arrow.down.right")
                    .position(x: clampX(fx, size, 44), y: min(y(points[f], size) - 14, size.height - 12))
            }
        }
    }

    private func clampX(_ x: CGFloat, _ size: CGSize, _ half: CGFloat) -> CGFloat { min(max(x, half), size.width - half) }

    private func tag(_ text: String, systemImage: String, strong: Bool = false) -> some View {
        HStack(spacing: 3) {
            Image(systemName: systemImage).font(.system(size: 7, weight: .bold))
            Text(text).font(.tako(.caption2, weight: strong ? .bold : .semibold)).monospacedDigit()
        }
        .padding(.horizontal, 6).padding(.vertical, 2.5)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(Capsule().stroke(p.foreground.opacity(0.12), lineWidth: 0.5))
        .foregroundStyle(p.foreground)
        .fixedSize()
        .allowsHitTesting(false)
    }

    // MARK: Lecture au doigt

    @ViewBuilder
    private func scrubLayer(_ f: CGFloat, _ size: CGSize) -> some View {
        let x = size.width * f
        let v = value(at: Double(f))
        Rectangle().fill(p.foreground.opacity(0.55)).frame(width: 1.5, height: size.height).position(x: x, y: size.height / 2)
        Circle().fill(p.accent).frame(width: 11, height: 11)
            .overlay(Circle().stroke(.white, lineWidth: 2))
            .position(x: x, y: y(v, size))
        // La fiche se place dans le coin haut opposé au doigt, pour ne jamais le cacher.
        card(Double(f), v)
            .frame(width: min(236, size.width * 0.68))
            .padding(6)
            .frame(width: size.width, height: size.height, alignment: f < 0.5 ? .topTrailing : .topLeading)
    }

    private func card(_ f: Double, _ v: Double) -> some View {
        let d = date(at: f)
        let rows = substanceRows(at: d)
        let bpm = nearestBPM(d)
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Text(L10n.shared.timeString(d)).font(.tako(.caption, weight: .bold)).monospacedDigit()
                Spacer(minLength: 4)
                Text(stage(f, v)).font(.tako(.caption2, weight: .semibold)).foregroundStyle(p.accent)
            }
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(pct(v)).font(.tako(.title3, weight: .bold)).monospacedDigit()
                Text(TL("d'intensité", "intensity")).font(.tako(.caption2)).foregroundStyle(p.secondary)
            }
            ForEach(rows.prefix(5), id: \.name) { r in
                HStack(spacing: 5) {
                    Circle().fill(r.color).frame(width: 6, height: 6)
                    Text(r.name).font(.tako(.caption2, weight: .semibold)).lineLimit(1)
                    Spacer(minLength: 2)
                    Text(r.detail).font(.tako(.caption2)).foregroundStyle(p.secondary).monospacedDigit().lineLimit(1)
                }
            }
            if let bpm {
                HStack(spacing: 4) {
                    Image(systemName: "heart.fill").font(.system(size: 9)).foregroundStyle(p.danger)
                    Text("\(bpm.bpm) BPM").font(.tako(.caption2, weight: .bold)).monospacedDigit()
                    Text("· \(L10n.shared.timeString(bpm.time))").font(.tako(.caption2)).foregroundStyle(p.secondary)
                }
            }
        }
        .padding(9)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(p.foreground.opacity(0.12), lineWidth: 0.5))
        .shadow(color: .black.opacity(0.25), radius: 10, y: 4)
        .foregroundStyle(p.foreground)
        .allowsHitTesting(false)
    }

    /// Stade de la courbe cumulée à cet instant.
    private func stage(_ f: Double, _ v: Double) -> String {
        let peak = points.max() ?? 0
        if v < 0.01 { return TL("Sans effet", "No effect") }
        let step = 1.0 / Double(max(points.count - 1, 1))
        let slope = value(at: min(f + step, 1)) - value(at: max(f - step, 0))
        if v >= peak * 0.93 { return TL("Pic", "Peak") }
        if slope > 0.004 { return TL("Montée", "Come-up") }
        if slope < -0.004 { return TL("Descente", "Come-down") }
        return TL("Plateau", "Plateau")
    }

    private struct Row { var name: String; var color: Color; var detail: String }

    /// Stade de chaque prise active, en % de sa phase (montée 40 % = 40 % du chemin vers le pic).
    private func substanceRows(at d: Date) -> [Row] {
        var out: [Row] = []
        var seen = Set<String>()
        for e in entries.sorted(by: { $0.item.start > $1.item.start }) {
            let t = d.timeIntervalSince(e.item.start) / 60
            let ph = CurveMath.phase(e.item.params, minutesSince: t)
            guard ph != "pre", ph != "done", !seen.contains(e.name) else { continue }
            seen.insert(e.name)
            let prog = Int((min(max(CurveMath.phaseProgress(e.item.params, minutesSince: t), 0), 1) * 100).rounded())
            let level = CurveMath.intensity(e.item.params, at: t)
            let detail: String
            switch ph {
            case "wait": detail = TL("Délai \(prog) %", "Onset \(prog) %")
            case "onset": detail = TL("Montée \(Int((level * 100).rounded())) %", "Come-up \(Int((level * 100).rounded())) %")
            case "peak": detail = TL("Pic 100 %", "Peak 100 %")
            default: detail = TL("Descente \(Int((level * 100).rounded())) %", "Come-down \(Int((level * 100).rounded())) %")
            }
            out.append(Row(name: e.name, color: e.color, detail: detail))
        }
        return out
    }

    private func nearestBPM(_ d: Date) -> HeartPoint? {
        guard let best = heart.min(by: { abs($0.time.timeIntervalSince(d)) < abs($1.time.timeIntervalSince(d)) }),
              abs(best.time.timeIntervalSince(d)) <= 12 * 60 else { return nil }
        return best
    }

    private func pct(_ v: Double) -> String { "\(Int((min(max(v, 0), 1) * 100).rounded())) %" }

    private var accessibilitySummary: String {
        guard let lm = landmarks else { return TL("Courbe de session", "Session curve") }
        return TL("Courbe de session, pic à \(pct(lm.peak)) vers \(L10n.shared.timeString(date(at: Double(lm.peakIndex) / Double(max(points.count - 1, 1))))). Appui long pour lire la courbe.",
                  "Session curve, peak at \(pct(lm.peak)) around \(L10n.shared.timeString(date(at: Double(lm.peakIndex) / Double(max(points.count - 1, 1))))). Long-press to read the curve.")
    }
}
