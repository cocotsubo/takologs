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

    var picks: [WidgetSnapshot.Pick] {
        if let p = snap.picks, !p.isEmpty { return p }
        return snap.quick.map { .init(name: $0.name, emoji: $0.emoji, category: "", routes: [], lastRoute: nil, lastDose: nil, lastUnit: nil, frequent: true) }
    }

    /// 51.6 — ajout détaillé. Si l'iPhone n'est pas joignable, l'ajout part dans la file WatchConnectivity
    /// et sera enregistré dès que TakoLogs se réveille sur l'iPhone.
    @discardableResult
    func add(_ name: String, dose: Double?, unit: String?, route: String?, time: Date) -> Bool {
        var m: [String: Any] = ["add": name, "detailed": true, "id": UUID().uuidString, "time": time.timeIntervalSince1970]
        if let dose { m["dose"] = dose }
        if let unit { m["unit"] = unit }
        if let route { m["route"] = route }
        let label = dose.map { "\(name) · \(Self.fmt($0)) \(unit ?? "")" } ?? name
        guard WCSession.isSupported(), WCSession.default.activationState == .activated else {
            lastMessage = snap.tr("Montre pas encore liée à l'iPhone.", "Watch not linked to iPhone yet.")
            WKInterfaceDevice.current().play(.failure)
            return false
        }
        WKInterfaceDevice.current().play(.success)
        if WCSession.default.isReachable {
            sending = name
            WCSession.default.sendMessage(m, replyHandler: { _ in
                Task { @MainActor in self.sending = nil; self.lastMessage = self.snap.tr("\(label) ajouté ✓", "\(label) added ✓") }
            }, errorHandler: { _ in
                WCSession.default.transferUserInfo(m)
                Task { @MainActor in self.sending = nil; self.lastMessage = self.snap.tr("\(label) en attente de l'iPhone", "\(label) queued for iPhone") }
            })
        } else {
            WCSession.default.transferUserInfo(m)
            lastMessage = snap.tr("\(label) en attente de l'iPhone", "\(label) queued for iPhone")
        }
        return true
    }

    static func fmt(_ v: Double) -> String {
        v == v.rounded() ? String(Int(v)) : String(format: v < 1 ? "%.2f" : "%.1f", v).replacingOccurrences(of: ".", with: ",")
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
    @State private var path: [WatchRoute] = []

    var body: some View {
        NavigationStack(path: $path) {
            TabView {
                WatchSessionPage()
                WatchQuickAddPage()
                WatchTolerancePage()
            }
            .tabViewStyle(.verticalPage)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { path.append(.picker) } label: { Image(systemName: "plus").font(.body.bold()).foregroundStyle(.white) }
                        .accessibilityLabel(store.snap.tr("Ajouter une prise", "Add a dose"))
                }
            }
            .navigationDestination(for: WatchRoute.self) { r in
                switch r {
                case .picker: WatchSubstancePicker(path: $path)
                case .dose(let name): WatchDoseView(pickName: name, path: $path)
                }
            }
        }
        .tint(store.accent)
        #if DEBUG
        .onAppear {
            // Aperçu développeur : -demoRoute picker | dose:<nom>
            let args = ProcessInfo.processInfo.arguments
            if let i = args.firstIndex(of: "-demoRoute"), i + 1 < args.count {
                let v = args[i + 1]
                path = v == "picker" ? [.picker] : [.picker, .dose(String(v.dropFirst(5)))]
            }
        }
        #endif
    }
}

enum WatchRoute: Hashable { case picker, dose(String) }

// MARK: - 51.6 : ajout guidé (substance → dose à la Couronne → Ajouter)

struct WatchSubstancePicker: View {
    @EnvironmentObject private var store: WatchStore
    @Binding var path: [WatchRoute]
    @State private var query = ""

    var body: some View {
        let s = store.snap
        let all = store.picks.filter { query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) }
        let freq = all.filter(\.frequent)
        let rest = all.filter { !$0.frequent }
        List {
            if !freq.isEmpty {
                Section(s.tr("Fréquentes", "Frequent")) { ForEach(freq) { row($0) } }
            }
            Section(freq.isEmpty ? s.tr("Substances", "Substances") : s.tr("Toutes", "All")) {
                ForEach(rest) { row($0) }
            }
            if all.isEmpty {
                Text(s.tr("Ouvre TakoLogs sur l'iPhone pour charger la liste.", "Open TakoLogs on iPhone to load the list."))
                    .font(TakoFonts.body(12)).foregroundStyle(.secondary)
            }
        }
        .searchable(text: $query, prompt: s.tr("Chercher", "Search"))
        .navigationTitle(s.tr("Ajouter", "Add"))
    }

    private func row(_ p: WidgetSnapshot.Pick) -> some View {
        Button { path.append(.dose(p.name)) } label: {
            HStack(spacing: 8) {
                Text(p.emoji).font(.title3)
                VStack(alignment: .leading, spacing: 1) {
                    Text(p.name).font(TakoFonts.body(15, weight: .semibold)).lineLimit(1)
                    if let d = p.lastDose {
                        Text(store.snap.tr("Dernière : ", "Last: ") + WatchStore.fmt(d) + " " + (p.lastUnit ?? ""))
                            .font(TakoFonts.body(11)).foregroundStyle(.secondary)
                    } else if !p.category.isEmpty {
                        Text(p.category).font(TakoFonts.body(11)).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
            }
        }
    }
}

struct WatchDoseView: View {
    @EnvironmentObject private var store: WatchStore
    let pickName: String
    @Binding var path: [WatchRoute]

    @State private var routeIndex = 0
    @State private var dose: Double = 0
    @State private var withDose = true
    @State private var minutesAgo = 0
    @State private var ready = false
    @State private var done = false

    private var pick: WidgetSnapshot.Pick? { store.picks.first { $0.name == pickName } }
    private var routes: [WidgetSnapshot.PickRoute] { pick?.routes ?? [] }
    private var route: WidgetSnapshot.PickRoute? { routes.indices.contains(routeIndex) ? routes[routeIndex] : nil }
    private var unit: String { route?.unit ?? pick?.lastUnit ?? "mg" }
    private var step: Double {
        let ref = max(route?.common ?? 0, pick?.lastDose ?? 0, 1)
        for st in [0.01, 0.05, 0.1, 0.5, 1, 2.5, 5, 10, 25, 50] where ref / st <= 40 { return st }
        return 100
    }
    private var maxDose: Double { max((route?.strong ?? 0) * 2.5, (pick?.lastDose ?? 0) * 3, step * 60) }

    private var level: (String, Color)? {
        guard let r = route, r.common > 0, withDose, dose > 0 else { return nil }
        let s = store.snap
        if dose < r.light { return (s.tr("Seuil", "Threshold"), .gray) }
        if dose < r.common { return (s.tr("Léger", "Light"), .green) }
        if dose < r.strong { return (s.tr("Commun", "Common"), .yellow) }
        if dose < r.strong * 1.5 { return (s.tr("Fort", "Strong"), .orange) }
        return (s.tr("Très fort", "Heavy"), .red)
    }

    var body: some View {
        let s = store.snap
        ScrollView {
            VStack(spacing: 8) {
                HStack {
                    Text(pick?.emoji ?? "💊").font(.title2)
                    Text(pickName).font(TakoFonts.heading(16)).lineLimit(1).minimumScaleFactor(0.7)
                    Spacer(minLength: 0)
                }
                if routes.count > 1 {
                    Picker(s.tr("Voie", "Route"), selection: $routeIndex) {
                        ForEach(routes.indices, id: \.self) { i in Text(routes[i].route).tag(i) }
                    }
                    .frame(height: 44)
                } else if let r = route {
                    Text(r.route).font(TakoFonts.body(12)).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
                }

                if withDose {
                    VStack(spacing: 2) {
                        Text(WatchStore.fmt(dose)).font(TakoFonts.heading(34).monospacedDigit())
                            .contentTransition(.numericText(value: dose))
                        Text(unit + (level.map { " · " + $0.0 } ?? "")).font(TakoFonts.body(12, weight: .semibold))
                            .foregroundStyle(level?.1 ?? .secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                    .background(RoundedRectangle(cornerRadius: 14).fill(.white.opacity(0.08)))
                    .focusable()
                    .digitalCrownRotation($dose, from: 0, through: maxDose, by: step, sensitivity: .medium, isContinuous: false, isHapticFeedbackEnabled: true)
                    HStack(spacing: 4) {
                        Button { dose = max(0, dose - step) } label: { Image(systemName: "minus") }
                        Button { dose = min(maxDose, dose + step) } label: { Image(systemName: "plus") }
                    }
                    if let r = route, r.common > 0 {
                        HStack(spacing: 4) {
                            preset(s.tr("Léger", "Light"), r.light)
                            preset(s.tr("Commun", "Common"), r.common)
                            preset(s.tr("Fort", "Strong"), r.strong)
                        }
                    }
                    Text(s.tr("Tourne la Couronne pour régler", "Turn the Crown to adjust")).font(TakoFonts.body(10)).foregroundStyle(.secondary)
                }
                Toggle(s.tr("Indiquer la dose", "Set a dose"), isOn: $withDose).font(TakoFonts.body(13))

                Picker(s.tr("Quand", "When"), selection: $minutesAgo) {
                    Text(s.tr("Maintenant", "Now")).tag(0)
                    Text(s.tr("Il y a 15 min", "15 min ago")).tag(15)
                    Text(s.tr("Il y a 30 min", "30 min ago")).tag(30)
                    Text(s.tr("Il y a 1 h", "1 h ago")).tag(60)
                    Text(s.tr("Il y a 2 h", "2 h ago")).tag(120)
                }
                .frame(height: 44)

                Button {
                    let ok = store.add(pickName, dose: withDose && dose > 0 ? dose : nil, unit: unit, route: route?.route ?? pick?.lastRoute,
                                       time: Date().addingTimeInterval(-Double(minutesAgo) * 60))
                    if ok {
                        withAnimation { done = true }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.1) { path.removeAll() }
                    }
                } label: {
                    Label(done ? s.tr("Ajouté", "Added") : s.tr("Ajouter", "Add"), systemImage: done ? "checkmark.circle.fill" : "plus.circle.fill")
                        .font(TakoFonts.body(16, weight: .bold)).frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .disabled(done)
            }
        }
        .navigationTitle(s.tr("Dose", "Dose"))
        .onAppear(perform: setup)
    }

    private func preset(_ label: String, _ v: Double) -> some View {
        Button { withAnimation { dose = v } } label: { Text(label).font(TakoFonts.body(11, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.6) }
            .buttonStyle(.bordered)
    }

    private func setup() {
        guard !ready else { return }
        ready = true
        if let lr = pick?.lastRoute, let i = routes.firstIndex(where: { $0.route == lr }) { routeIndex = i }
        if let d = pick?.lastDose { dose = d } else if let c = route?.common, c > 0 { dose = c } else { dose = step * 10 }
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
                        if live.emojis.isEmpty { TakoLogoGlyph(size: 20).foregroundStyle(store.accent) } else { Text(String(live.emojis.prefix(2))).font(.title3) }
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
                    NavigationLink(value: WatchRoute.picker) {
                        Label(s.tr("Redoser / ajouter", "Redose / add"), systemImage: "plus.circle.fill")
                            .font(TakoFonts.body(13, weight: .bold)).frame(maxWidth: .infinity)
                    }
                }
                .padding(.horizontal, 4)
            } else {
                VStack(spacing: 8) {
                    Image("LogoGlyph").resizable().renderingMode(.template).scaledToFit().frame(width: 44, height: 44).foregroundStyle(store.accent)
                    Text(s.userName.isEmpty ? "TakoLogs" : s.tr("Salut \(s.userName)", "Hi \(s.userName)"))
                        .font(TakoFonts.heading(17))
                    Text(s.tr("Aucune session en cours", "No session running")).font(TakoFonts.body(12)).foregroundStyle(.secondary)
                    NavigationLink(value: WatchRoute.picker) {
                        Label(s.tr("Ajouter une prise", "Add a dose"), systemImage: "plus.circle.fill")
                            .font(TakoFonts.body(14, weight: .bold)).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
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
                    Button {
                        if let p = store.picks.first(where: { $0.name == q.name }), let d = p.lastDose {
                            store.add(q.name, dose: d, unit: p.lastUnit, route: p.lastRoute, time: Date())
                        } else { store.quickAdd(q.name) }
                    } label: {
                        HStack {
                            Text(q.emoji)
                            Text(q.name).font(TakoFonts.body(14, weight: .semibold)).lineLimit(1)
                            Spacer()
                            if store.sending == q.name { ProgressView() } else { Image(systemName: "plus.circle.fill").foregroundStyle(store.accent) }
                        }
                    }
                }
                NavigationLink(value: WatchRoute.picker) {
                    Label(s.tr("Autre substance…", "Other substance…"), systemImage: "list.bullet")
                        .font(TakoFonts.body(14, weight: .semibold))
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
