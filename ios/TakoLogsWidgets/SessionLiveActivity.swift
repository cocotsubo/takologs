import ActivityKit
import WidgetKit
import SwiftUI
import AppIntents

/// Live Activity : courbe de la session en cours sur l'écran verrouillé et la Dynamic Island.
struct SessionLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: TakoSessionAttributes.self) { context in
            LockScreenSessionView(state: context.state)
                .font(TakoFonts.body(13))
                .background {
                    if let l = WidgetSkin.leather(context.state.skin) { LeatherSkinView(l, cornerRadius: 24, inset: 6) }
                    else if let cols = WidgetSkin.gradient(context.state.skinColors) {
                        LinearGradient(colors: cols.map { $0.opacity(0.92) }, startPoint: .topLeading, endPoint: .bottomTrailing)
                    }
                }
                .activityBackgroundTint(WidgetSkin.leather(context.state.skin).map { $0.bottom } ?? Color.black.opacity(0.42))
                .activitySystemActionForegroundColor(.white)
                .widgetURL(URL(string: "takologs://session"))
        } dynamicIsland: { context in
            let s = context.state
            let accent = WidgetSkin.accent(hex: s.accentHex, hue: s.hue, dark: true)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    EmojiBadge(emojis: s.emojis, accent: accent, size: 44)
                        .padding(.leading, 6)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    VStack(alignment: .trailing, spacing: 4) {
                        PhasePill(label: s.phaseLabel, accent: accent)
                        Text(timerInterval: remainingRange(s.end), countsDown: true)
                            .font(TakoFonts.body(17, weight: .bold).monospacedDigit())
                            .multilineTextAlignment(.trailing)
                            .frame(width: 84, alignment: .trailing)
                    }
                    .padding(.trailing, 6)
                }
                DynamicIslandExpandedRegion(.center) {
                    VStack(spacing: 2) {
                        Text(s.title).font(TakoFonts.heading(15)).lineLimit(1).minimumScaleFactor(0.75)
                        Text(s.substances).font(TakoFonts.body(12)).foregroundStyle(.secondary).lineLimit(1)
                    }
                    .padding(.top, 4)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing: 10) {
                        CurveBlock(state: s, accent: accent, height: 50)
                        if s.music > 0 { MusicRow(state: s, accent: accent) }
                    }
                    .padding(.horizontal, 8)
                    .padding(.top, 6)
                }
            } compactLeading: {
                if s.emojis.isEmpty { TakoLogoGlyph(size: 16).foregroundStyle(accent).padding(.leading, 2) }
                else { Text(firstEmoji(s.emojis)).font(.callout).padding(.leading, 2) }
            } compactTrailing: {
                Text(timerInterval: remainingRange(s.end), countsDown: true)
                    .font(TakoFonts.body(12, weight: .semibold).monospacedDigit())
                    .frame(maxWidth: 48)
                    .foregroundStyle(accent)
            } minimal: {
                if s.emojis.isEmpty { TakoLogoGlyph(size: 14).foregroundStyle(accent) } else { Text(firstEmoji(s.emojis)).font(.caption) }
            }
            .keylineTint(accent)
            .widgetURL(URL(string: "takologs://session"))
        }
    }
}

// MARK: - Helpers

private func remainingRange(_ end: Date) -> ClosedRange<Date> {
    let now = Date()
    return now...max(now, end)
}

private func firstEmoji(_ s: String) -> String {
    guard let c = s.first else { return "" }
    return String(c)
}

private struct EmojiBadge: View {
    let emojis: String
    let accent: Color
    var size: CGFloat
    var body: some View {
        Group {
            if emojis.isEmpty { TakoLogoGlyph(size: size * 0.55).foregroundStyle(accent) }
            else { Text(String(emojis.prefix(2))).font(.system(size: size * 0.48)).lineLimit(1).minimumScaleFactor(0.5) }
        }
            .frame(width: size, height: size)
            .background(accent.opacity(0.22), in: Circle())
    }
}

private struct PhasePill: View {
    let label: String
    let accent: Color
    var body: some View {
        Text(label)
            .font(TakoFonts.body(12, weight: .bold))
            .padding(.horizontal, 10).padding(.vertical, 4)
            .background(accent.opacity(0.24), in: Capsule())
            .foregroundStyle(accent)
            .lineLimit(1)
    }
}

// MARK: - Bloc courbe (avec danse si la musique joue)

private struct CurveBlock: View {
    let state: TakoSessionAttributes.ContentState
    let accent: Color
    var height: CGFloat

    var body: some View {
        let pts = state.music == 2 ? CurveDance.apply(state.points, levels: state.levels, phase: state.nowFraction * 40) : state.points
        VStack(spacing: 8) {
            ZStack(alignment: .bottom) {
                if state.music == 2 && !state.levels.isEmpty {
                    // Égaliseur discret derrière la courbe
                    HStack(alignment: .bottom, spacing: 3) {
                        ForEach(Array(state.levels.enumerated()), id: \.offset) { _, l in
                            Capsule().fill(accent.opacity(0.18)).frame(height: max(3, height * 0.55 * l))
                        }
                    }
                    .frame(height: height, alignment: .bottom)
                }
                LiveCurve(state: state, points: pts, accent: accent)
            }
            .frame(height: height)
            ProgressView(timerInterval: state.start...max(state.start, state.end), countsDown: false) {
                EmptyView()
            } currentValueLabel: {
                EmptyView()
            }
            .progressViewStyle(.linear)
            .tint(accent)
        }
    }
}

private struct MusicRow: View {
    let state: TakoSessionAttributes.ContentState
    let accent: Color
    var body: some View {
        HStack(spacing: 10) {
            Button(intent: ToggleSessionMusicIntent()) {
                Image(systemName: state.music == 2 ? "pause.fill" : "play.fill")
                    .font(.system(size: 15, weight: .bold))
                    .frame(width: 34, height: 34)
                    .background(accent, in: Circle())
                    .foregroundStyle(.black)
            }
            .buttonStyle(.plain)
            VStack(alignment: .leading, spacing: 1) {
                Text(state.music == 2 ? "♪ " + (state.trackTitle.isEmpty ? "Musique" : state.trackTitle) : state.trackTitle)
                    .font(TakoFonts.body(13, weight: .semibold))
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
    }
}

// MARK: - Écran verrouillé (hauteur max ≈ 160 pt : tout est dimensionné pour tenir)

private struct LockScreenSessionView: View {
    let state: TakoSessionAttributes.ContentState

    var body: some View {
        let accent = WidgetSkin.accent(hex: state.accentHex, hue: state.hue, dark: true)
        let pts = state.music == 2 ? CurveDance.apply(state.points, levels: state.levels, phase: state.nowFraction * 40) : state.points
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 10) {
                EmojiBadge(emojis: state.emojis, accent: accent, size: 30)
                VStack(alignment: .leading, spacing: 0) {
                    Text(state.substances.isEmpty ? state.title : state.substances)
                        .font(TakoFonts.heading(14))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Text(state.title)
                        .font(TakoFonts.body(11))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 6)
                PhasePill(label: state.phaseLabel, accent: accent)
            }

            ZStack(alignment: .bottom) {
                if state.music == 2 && !state.levels.isEmpty {
                    HStack(alignment: .bottom, spacing: 3) {
                        ForEach(Array(state.levels.enumerated()), id: \.offset) { _, l in
                            Capsule().fill(accent.opacity(0.2)).frame(height: max(2, 30 * l))
                        }
                    }
                }
                LiveCurve(state: state, points: pts, accent: accent)
                ProgressView(timerInterval: state.start...max(state.start, state.end), countsDown: false) {
                    EmptyView()
                } currentValueLabel: {
                    EmptyView()
                }
                .progressViewStyle(.linear)
                .tint(accent)
                .scaleEffect(x: 1, y: 0.6, anchor: .bottom)
                .opacity(0.9)
            }
            .frame(height: 46)

            HStack(alignment: .center, spacing: 10) {
                if state.music > 0 {
                    Button(intent: ToggleSessionMusicIntent()) {
                        Image(systemName: state.music == 2 ? "pause.fill" : "play.fill")
                            .font(.system(size: 11, weight: .bold))
                            .frame(width: 24, height: 24)
                            .background(accent, in: Circle())
                            .foregroundStyle(.black)
                    }
                    .buttonStyle(.plain)
                    Text(state.trackTitle)
                        .font(TakoFonts.body(11, weight: .semibold))
                        .lineLimit(1)
                        .frame(maxWidth: 110, alignment: .leading)
                } else {
                    Label("\(state.count)", systemImage: "pills.fill")
                        .font(TakoFonts.body(11, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
                if state.bpm > 0 {
                    Label("\(state.bpm)", systemImage: "heart.fill")
                        .font(TakoFonts.body(11, weight: .semibold))
                        .foregroundStyle(.pink)
                }
                Spacer(minLength: 4)
                Text(state.endsLabel)
                    .font(TakoFonts.body(10, weight: .semibold))
                    .foregroundStyle(.secondary)
                Text(timerInterval: remainingRange(state.end), countsDown: true)
                    .font(TakoFonts.body(13, weight: .bold).monospacedDigit())
                    .multilineTextAlignment(.trailing)
                    .frame(width: 62, alignment: .trailing)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }
}


/// Passe 9 : courbe de la Live Activity aux couleurs des substances.
/// Pendant la lecture de musique, on garde une seule courbe qui « danse ».
private struct LiveCurve: View {
    let state: TakoSessionAttributes.ContentState
    let points: [Double]
    let accent: Color

    var body: some View {
        let colors = state.seriesColors.map(TakoColor.hex)
        if state.music == 2 || state.seriesPoints.isEmpty {
            SessionCurveView(points: points, nowFraction: state.nowFraction, accent: colors.count == 1 ? colors[0] : accent)
        } else if state.seriesPoints.count == 1 {
            SessionCurveView(points: points, nowFraction: state.nowFraction, accent: colors.first ?? accent)
        } else {
            MultiSessionCurveView(series: state.seriesPoints, colors: colors, nowFraction: state.nowFraction, marker: .white)
        }
    }
}
