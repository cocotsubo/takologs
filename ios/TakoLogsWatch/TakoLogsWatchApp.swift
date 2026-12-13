import SwiftUI
import WatchConnectivity
import WatchKit

@main
struct TakoLogsWatchApp: App {
    @StateObject private var store = WatchStore()

    init() { TakoFonts.register() }

    var body: some Scene {
        WindowGroup {
            WatchRootView().environmentObject(store).font(TakoFonts.body(15))
        }
    }
}

/// Reçoit l'instantané envoyé par l'iPhone et transmet les ajouts rapides.
@MainActor
final class WatchStore: NSObject, ObservableObject, WCSessionDelegate {
    @Published var snap: WidgetSnapshot
    @Published var sending: String?
    @Published var lastMessage: String?

    private static let key = "takologs-watch-snapshot"

    override init() {
        if let d = UserDefaults.standard.data(forKey: Self.key), let s = try? JSONDecoder().decode(WidgetSnapshot.self, from: d) {
            snap = s
        } else {
            snap = WidgetSnapshot()
        }
        super.init()
        if WCSession.isSupported() {
            WCSession.default.delegate = self
            WCSession.default.activate()
        }
    }

    var accent: Color { TakoColor.accent(hue: snap.hue, dark: true) }

    private func apply(_ context: [String: Any]) {
        guard let d = context["snapshot"] as? Data, let s = try? JSONDecoder().decode(WidgetSnapshot.self, from: d) else { return }
        snap = s
        UserDefaults.standard.set(d, forKey: Self.key)
    }

    func quickAdd(_ name: String) {
        guard WCSession.default.isReachable else {
            lastMessage = snap.tr("Ouvre TakoLogs sur ton iPhone.", "Open TakoLogs on your iPhone.")
            WKInterfaceDevice.current().play(.failure)
            return
        }
        sending = name
        WCSession.default.sendMessage(["add": name], replyHandler: { _ in
            Task { @MainActor in
                self.sending = nil
                self.lastMessage = self.snap.tr("\(name) ajouté ✓", "\(name) added ✓")
                WKInterfaceDevice.current().play(.success)
            }
        }, errorHandler: { _ in
            Task { @MainActor in
                self.sending = nil
                self.lastMessage = self.snap.tr("Échec, réessaie.", "Failed, try again.")
                WKInterfaceDevice.current().play(.failure)
            }
        })
    }

    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        let ctx = session.receivedApplicationContext
        Task { @MainActor in self.apply(ctx) }
    }

    nonisolated func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        Task { @MainActor in self.apply(applicationContext) }
    }
}

// MARK: - Vues

struct WatchRootView: View {
    @EnvironmentObject private var store: WatchStore

    var body: some View {
        TabView {
            WatchSessionPage()
            WatchQuickAddPage()
            WatchTolerancePage()
        }
        .tabViewStyle(.verticalPage)
        .tint(store.accent)
    }
}

struct WatchSessionPage: View {
    @EnvironmentObject private var store: WatchStore

    var body: some View {
        let s = store.snap
        TimelineView(.periodic(from: .now, by: 60)) { ctx in
            if let live = s.live, live.end > ctx.date {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(live.emojis.isEmpty ? "🐙" : String(live.emojis.prefix(2))).font(.title3)
                        Spacer()
                        Text(live.phaseLabel).font(TakoFonts.body(13, weight: .bold)).foregroundStyle(store.accent)
                    }
                    Text(live.title).font(TakoFonts.heading(15)).lineLimit(1)
                    SessionCurveView(points: live.points, nowFraction: live.fraction(at: ctx.date), accent: store.accent)
                        .frame(height: 56)
                    HStack {
                        Text(s.tr("Fin dans", "Ends in")).font(TakoFonts.body(11)).foregroundStyle(.secondary)
                        Spacer()
                        Text(live.end, style: .timer).font(TakoFonts.body(15, weight: .bold).monospacedDigit())
                    }
                }
                .padding(.horizontal, 4)
            } else {
                VStack(spacing: 8) {
                    Image("LogoGlyph").resizable().renderingMode(.template).scaledToFit().frame(width: 44, height: 44).foregroundStyle(store.accent)
                    Text(s.userName.isEmpty ? "TakoLogs" : s.tr("Salut \(s.userName)", "Hi \(s.userName)"))
                        .font(TakoFonts.heading(17))
                    Text(s.tr("Aucune session en cours", "No session running")).font(TakoFonts.body(12)).foregroundStyle(.secondary)
                    if let d = s.lastSessionDate {
                        Text(s.tr("Dernière : ", "Last: ") + d.formatted(.relative(presentation: .named)))
                            .font(TakoFonts.body(11)).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    }
                }
            }
        }
        .containerBackground(store.accent.gradient.opacity(0.25), for: .tabView)
    }
}

struct WatchQuickAddPage: View {
    @EnvironmentObject private var store: WatchStore

    var body: some View {
        let s = store.snap
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                Text(s.tr("Ajout rapide", "Quick add")).font(TakoFonts.heading(16))
                Text(s.tr("Reprend ta dernière dose.", "Uses your last dose.")).font(TakoFonts.body(11)).foregroundStyle(.secondary)
                if s.quick.isEmpty {
                    Text(s.tr("Tes substances fréquentes apparaîtront ici.", "Your frequent substances will show here."))
                        .font(TakoFonts.body(12)).foregroundStyle(.secondary)
                }
                ForEach(s.quick) { q in
                    Button { store.quickAdd(q.name) } label: {
                        HStack {
                            Text(q.emoji)
                            Text(q.name).font(TakoFonts.body(14, weight: .semibold)).lineLimit(1)
                            Spacer()
                            if store.sending == q.name { ProgressView() } else { Image(systemName: "plus.circle.fill").foregroundStyle(store.accent) }
                        }
                    }
                }
                if let m = store.lastMessage { Text(m).font(TakoFonts.body(12, weight: .semibold)).foregroundStyle(store.accent) }
            }
        }
    }
}

struct WatchTolerancePage: View {
    @EnvironmentObject private var store: WatchStore

    var body: some View {
        let s = store.snap
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Text(s.tr("Tolérance", "Tolerance")).font(TakoFonts.heading(16))
                if s.tolerance.isEmpty { Text(s.tr("Rien à suivre.", "Nothing to track.")).font(TakoFonts.body(12)).foregroundStyle(.secondary) }
                ForEach(s.tolerance.prefix(6)) { t in
                    VStack(alignment: .leading, spacing: 3) {
                        HStack {
                            Text(t.name).font(TakoFonts.body(13, weight: .bold)).lineLimit(1)
                            Spacer()
                            Text(t.daysLeft == 0 ? "✓" : s.tr("\(t.daysLeft) j", "\(t.daysLeft) d")).font(TakoFonts.body(12))
                        }
                        ProgressView(value: Double(max(0, t.resetDays - t.daysLeft)), total: Double(max(t.resetDays, 1)))
                    }
                }
                Divider()
                HStack {
                    VStack(alignment: .leading) {
                        Text("\(s.sessions)").font(TakoFonts.heading(18))
                        Text("sessions").font(TakoFonts.body(10)).foregroundStyle(.secondary)
                    }
                    Spacer()
                    VStack(alignment: .trailing) {
                        Text("\(s.ingestions7d)").font(TakoFonts.heading(18))
                        Text(s.tr("prises / 7 j", "doses / 7 d")).font(TakoFonts.body(10)).foregroundStyle(.secondary)
                    }
                }
            }
        }
    }
}
