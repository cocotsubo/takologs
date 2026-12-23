import WidgetKit
import SwiftUI
import AppIntents

// MARK: - Données

struct TakoEntry: TimelineEntry {
    let date: Date
    let snap: WidgetSnapshot
}

struct TakoProvider: TimelineProvider {
    func placeholder(in context: Context) -> TakoEntry { TakoEntry(date: .now, snap: .preview) }
    func getSnapshot(in context: Context, completion: @escaping (TakoEntry) -> Void) {
        let s = WidgetSnapshot.load()
        completion(TakoEntry(date: .now, snap: context.isPreview && s.sessions == 0 ? .preview : s))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<TakoEntry>) -> Void) {
        // 51.7 : chaque rafraîchissement de widget est aussi une occasion de relever les notifications admin.
        Task {
            await NoticePoller.check()
            buildTimeline(completion)
        }
    }
    private func buildTimeline(_ completion: @escaping (Timeline<TakoEntry>) -> Void) {
        let s = WidgetSnapshot.load()
        var entries: [TakoEntry] = []
        let now = Date()
        if let live = s.live, live.end > now {
            // Une entrée toutes les 10 min jusqu'à la fin de la session : le repère « maintenant » avance seul.
            var d = now
            while d < live.end && entries.count < 60 {
                entries.append(TakoEntry(date: d, snap: s))
                d = d.addingTimeInterval(600)
            }
            entries.append(TakoEntry(date: live.end, snap: s))
            completion(Timeline(entries: entries, policy: .after(live.end.addingTimeInterval(60))))
        } else {
            completion(Timeline(entries: [TakoEntry(date: now, snap: s)], policy: .after(now.addingTimeInterval(1800))))
        }
    }
}

extension WidgetSnapshot {
    static var preview: WidgetSnapshot {
        var s = WidgetSnapshot()
        s.userName = "Laurent"
        s.sessions = 12; s.ingestions7d = 4; s.activeDays30 = 6
        let pts = (0..<48).map { i -> Double in let x = Double(i) / 47; return max(0, sin(min(1, x * 1.4) * .pi)) * 0.85 }
        s.live = .init(experienceId: "", title: "Samedi soir", emojis: "🍄", substances: "Psilocybine", phase: "peak", phaseLabel: "Pic",
                       points: pts, start: Date().addingTimeInterval(-5400), end: Date().addingTimeInterval(9000), count: 1)
        s.tolerance = [.init(name: "MDMA", daysLeft: 40, resetDays: 90), .init(name: "LSD", daysLeft: 3, resetDays: 14)]
        return s
    }
}

private func accent(_ s: WidgetSnapshot, _ scheme: ColorScheme) -> Color {
    WidgetSkin.accent(hex: s.accentHex, hue: s.hue, dark: scheme == .dark || WidgetSkin.leather(s.skin) != nil || s.skinDark == true)
}

/// 51.6 : fond du widget selon le thème (cuir grainé avec surpiqûre pour Hermès et Cuir noir).
@ViewBuilder
private func skinBackground(_ s: WidgetSnapshot, _ a: Color, soft: Bool = false) -> some View {
    if let leather = WidgetSkin.leather(s.skin) {
        LeatherSkinView(leather, cornerRadius: 22, inset: 6)
    } else if let cols = WidgetSkin.gradient(s.skinColors) {
        // 51.9 : chaque thème habille aussi ses widgets (dégradé du thème + lueur de l'accent).
        ZStack {
            LinearGradient(colors: cols, startPoint: .topLeading, endPoint: .bottomTrailing)
            RadialGradient(colors: [a.opacity(0.28), .clear], center: .topTrailing, startRadius: 0, endRadius: 220)
        }
    } else if soft {
        a.opacity(0.08)
    } else {
        LinearGradient(colors: [a.opacity(0.22), a.opacity(0.05)], startPoint: .top, endPoint: .bottom)
    }
}

// MARK: - Widget « Session »

struct SessionWidgetView: View {
    let entry: TakoEntry
    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let s = entry.snap
        let a = accent(s, scheme)
        Group {
            if let live = s.live, live.end > entry.date {
                liveView(live, a)
            } else {
                idleView(s, a)
            }
        }
        .containerBackground(for: .widget) { skinBackground(s, a) }
        .environment(\.colorScheme, WidgetSkin.leather(s.skin) != nil ? .dark : (s.skinDark.map { $0 ? .dark : .light } ?? scheme))
    }

    @ViewBuilder
    private func liveView(_ live: WidgetSnapshot.Live, _ a: Color) -> some View {
        VStack(alignment: .leading, spacing: family == .systemSmall ? 6 : 10) {
            HStack(spacing: 8) {
                if live.emojis.isEmpty { TakoLogoGlyph(size: 20).foregroundStyle(a) } else { Text(String(live.emojis.prefix(2))).font(.title3) }
                VStack(alignment: .leading, spacing: 0) {
                    Text(live.phaseLabel).font(TakoFonts.body(11, weight: .bold)).foregroundStyle(a)
                    Text(live.title).font(TakoFonts.heading(family == .systemSmall ? 13 : 15)).lineLimit(1)
                }
                Spacer(minLength: 0)
                if family != .systemSmall {
                    Text(live.end, style: .timer).font(TakoFonts.body(15, weight: .bold).monospacedDigit())
                        .multilineTextAlignment(.trailing).frame(width: 80, alignment: .trailing)
                }
            }
            SessionCurveView(points: live.points, nowFraction: live.fraction(at: entry.date), accent: a)
            if family != .systemSmall {
                Text(live.substances).font(TakoFonts.body(11)).foregroundStyle(.secondary).lineLimit(1)
            } else {
                Text(live.end, style: .timer).font(TakoFonts.body(12, weight: .bold).monospacedDigit())
            }
        }
        .widgetURL(URL(string: "takologs://session"))
    }

    @ViewBuilder
    private func idleView(_ s: WidgetSnapshot, _ a: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image("LogoGlyph").resizable().scaledToFit().frame(width: 22, height: 22).foregroundStyle(a)
                Spacer()
                if family != .systemSmall {
                    Button(intent: AddSubstanceIntent()) {
                        Label(s.tr("Ajouter", "Add"), image: "takologs.curve").font(TakoFonts.body(12, weight: .bold))
                    }
                    .tint(a)
                }
            }
            Spacer(minLength: 0)
            Text(s.userName.isEmpty ? "TakoLogs" : s.tr("Salut \(s.userName)", "Hi \(s.userName)"))
                .font(TakoFonts.heading(family == .systemSmall ? 15 : 18)).lineLimit(1)
            if let d = s.lastSessionDate {
                Text(s.tr("Dernière session", "Last session") + " · " + d.formatted(.relative(presentation: .named)))
                    .font(TakoFonts.body(11)).foregroundStyle(.secondary).lineLimit(2)
            } else {
                Text(s.tr("Aucune session pour l'instant", "No session yet")).font(TakoFonts.body(11)).foregroundStyle(.secondary)
            }
            if family != .systemSmall {
                HStack(spacing: 14) {
                    stat("\(s.sessions)", s.tr("sessions", "sessions"))
                    stat("\(s.ingestions7d)", s.tr("prises / 7 j", "doses / 7 d"))
                    stat("\(s.activeDays30)", s.tr("jours actifs / 30 j", "active days / 30 d"))
                }
                .padding(.top, 4)
            }
        }
        .widgetURL(URL(string: "takologs://home"))
    }

    private func stat(_ v: String, _ l: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(v).font(TakoFonts.heading(17)).monospacedDigit()
            Text(l).font(TakoFonts.body(10)).foregroundStyle(.secondary).lineLimit(1)
        }
    }
}

struct SessionWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "TakoSessionWidget", provider: TakoProvider()) { SessionWidgetView(entry: $0).font(TakoFonts.body(13)) }
            .configurationDisplayName("Session")
            .description("La courbe de la session en cours, ou ton résumé.")
            .supportedFamilies([.systemSmall, .systemMedium])
    }
}

// MARK: - Widget « Tolérance »

struct ToleranceWidgetView: View {
    let entry: TakoEntry
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let s = entry.snap
        let a = accent(s, scheme)
        VStack(alignment: .leading, spacing: 8) {
            Label(s.tr("Tolérance", "Tolerance"), systemImage: "hourglass").font(TakoFonts.heading(14)).foregroundStyle(a)
            if s.tolerance.isEmpty {
                Text(s.tr("Rien à suivre.", "Nothing to track.")).font(TakoFonts.body(12)).foregroundStyle(.secondary)
                Spacer(minLength: 0)
            }
            ForEach(s.tolerance.prefix(4)) { t in
                VStack(alignment: .leading, spacing: 3) {
                    HStack {
                        Text(t.name).font(TakoFonts.body(12, weight: .bold)).lineLimit(1)
                        Spacer()
                        Text(t.daysLeft == 0 ? s.tr("revenue", "back") : s.tr("\(t.daysLeft) j", "\(t.daysLeft) d"))
                            .font(TakoFonts.body(11, weight: .semibold)).foregroundStyle(t.daysLeft == 0 ? .green : .orange)
                    }
                    ProgressView(value: Double(max(0, t.resetDays - t.daysLeft)), total: Double(max(t.resetDays, 1)))
                        .tint(t.daysLeft == 0 ? .green : a)
                }
            }
        }
        .containerBackground(for: .widget) { skinBackground(s, a, soft: true) }
        .environment(\.colorScheme, WidgetSkin.leather(s.skin) != nil ? .dark : (s.skinDark.map { $0 ? .dark : .light } ?? scheme))
        .widgetURL(URL(string: "takologs://tolerance"))
    }
}

struct ToleranceWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "TakoToleranceWidget", provider: TakoProvider()) { ToleranceWidgetView(entry: $0).font(TakoFonts.body(13)) }
            .configurationDisplayName("Tolérance")
            .description("Le retour de ta tolérance, substance par substance.")
            .supportedFamilies([.systemMedium, .systemLarge])
    }
}

// MARK: - Écran verrouillé

struct LockWidgetView: View {
    let entry: TakoEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        let s = entry.snap
        switch family {
        case .accessoryCircular:
            if let live = s.live, live.end > entry.date {
                Gauge(value: live.fraction(at: entry.date)) {
                    if live.emojis.isEmpty { TakoLogoGlyph(size: 14) } else { Text(String(live.emojis.prefix(1))) }
                } currentValueLabel: {
                    if live.emojis.isEmpty { TakoLogoGlyph(size: 18) } else { Text(String(live.emojis.prefix(1))) }
                }
                .gaugeStyle(.accessoryCircularCapacity)
                .widgetURL(URL(string: "takologs://session"))
            } else {
                ZStack {
                    AccessoryWidgetBackground()
                    TakoLogoGlyph(size: 28)
                }
                .widgetURL(URL(string: "takologs://add"))
            }
        case .accessoryRectangular:
            if let live = s.live, live.end > entry.date {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 4) {
                        Text(live.phaseLabel).font(TakoFonts.body(12, weight: .bold))
                        Spacer(minLength: 0)
                        Text(live.end, style: .timer).font(TakoFonts.body(12, weight: .semibold).monospacedDigit())
                            .multilineTextAlignment(.trailing).frame(width: 56, alignment: .trailing)
                    }
                    SessionCurveView(points: live.points, nowFraction: live.fraction(at: entry.date), accent: .primary)
                }
                .widgetURL(URL(string: "takologs://session"))
            } else {
                VStack(alignment: .leading, spacing: 1) {
                    Text("TakoLogs").font(TakoFonts.heading(13))
                    if let d = s.lastSessionDate {
                        Text(d, style: .relative).font(TakoFonts.body(12))
                        Text(s.tr("depuis la dernière session", "since last session")).font(TakoFonts.body(10)).foregroundStyle(.secondary)
                    } else {
                        Text(s.tr("Touchez pour ajouter", "Tap to add")).font(TakoFonts.body(12))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .widgetURL(URL(string: "takologs://add"))
            }
        default:
            if let live = s.live, live.end > entry.date {
                Text("\(live.emojis.prefix(1)) \(live.phaseLabel) · ") + Text(live.end, style: .timer)
            } else {
                Text(s.tr("TakoLogs · \(s.sessions) sessions", "TakoLogs · \(s.sessions) sessions"))
            }
        }
    }
}

struct LockScreenWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "TakoLockWidget", provider: TakoProvider()) { entry in
            LockWidgetView(entry: entry).font(TakoFonts.body(13)).containerBackground(for: .widget) { Color.clear }
        }
        .configurationDisplayName("TakoLogs")
        .description("Session en cours ou ajout rapide, sur l'écran verrouillé.")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

// MARK: - Centre de contrôle

struct AddSubstanceControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.takohelp.takologs.control.add") {
            ControlWidgetButton(action: AddSubstanceIntent()) {
                Label("Ajouter une prise", image: "takologs.curve")
            }
        }
        .displayName("Ajouter une substance")
        .description("Ouvre TakoLogs sur l'ajout d'une prise.")
    }
}

struct OpenSessionControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.takohelp.takologs.control.session") {
            ControlWidgetButton(action: OpenSessionIntent()) {
                Label("Session en cours", systemImage: "waveform.path.ecg")
            }
        }
        .displayName("Session en cours")
        .description("Ouvre la session en cours.")
    }
}

struct TakoChatControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.takohelp.takologs.control.chat") {
            ControlWidgetButton(action: OpenTakoChatIntent()) {
                Label("Demander à Tako", systemImage: "sparkles")
            }
        }
        .displayName("Demander à Tako")
        .description("Ouvre l'assistant Tako.")
    }
}
