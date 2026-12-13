import SwiftUI

@main
struct TakoLogsApp: App {
    /// Lot 11 : actions rapides de l'icône.
    @UIApplicationDelegateAdaptor(TakoAppDelegate.self) private var appDelegate
    @StateObject private var theme = ThemeStore.shared
    @StateObject private var l10n = L10n.shared
    @StateObject private var catalog = Catalog.shared
    @StateObject private var journal = JournalStore()
    @StateObject private var account = AccountStore()
    @StateObject private var planner = NotificationPlanner()
    @StateObject private var inbox = InboxStore()
    @StateObject private var live = LiveActivityManager()
    @StateObject private var router = Router()
    @StateObject private var addCoordinator = AddCoordinator()
    @StateObject private var prefs = UserPrefs()
    @StateObject private var profile = ProfileStore.shared
    @Environment(\.scenePhase) private var scenePhase

    init() {
        // Lot 01 : le délégué des notifications est installé avant la fin du lancement.
        TakoNotificationDelegate.shared.install()
        TakoFonts.register()
        // Instancie le moteur musical tout de suite : le bouton ▶︎ de la Live Activity peut relancer l'app en arrière-plan.
        _ = MusicEngine.shared
        if TakoFonts.isAvailable {
            let nav = UINavigationBar.appearance()
            if let big = UIFont(name: "JosefinSans-Bold", size: 36) { nav.largeTitleTextAttributes = [.font: big] }
            if let small = UIFont(name: "JosefinSans-Bold", size: 19) { nav.titleTextAttributes = [.font: small] }
            // Lot 02 : Josefin aussi dans les éléments UIKit que SwiftUI utilise (onglets, sélecteurs segmentés, boutons de barre).
            if let tab = UIFont(name: "JosefinSans-SemiBold", size: 11) {
                UITabBarItem.appearance().setTitleTextAttributes([.font: tab], for: .normal)
                UITabBarItem.appearance().setTitleTextAttributes([.font: tab], for: .selected)
            }
            if let seg = UIFont(name: "JosefinSans-SemiBold", size: 14) {
                UISegmentedControl.appearance().setTitleTextAttributes([.font: seg], for: .normal)
                UISegmentedControl.appearance().setTitleTextAttributes([.font: seg], for: .selected)
            }
            if let bar = UIFont(name: "JosefinSans-SemiBold", size: 17) {
                UIBarButtonItem.appearance().setTitleTextAttributes([.font: bar], for: .normal)
                UIBarButtonItem.appearance().setTitleTextAttributes([.font: bar], for: .highlighted)
            }
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(theme)
                .environmentObject(l10n)
                .environmentObject(catalog)
                .environmentObject(journal)
                .environmentObject(account)
                .environmentObject(planner)
                .environmentObject(inbox)
                .environmentObject(live)
                .environmentObject(router)
                .environmentObject(addCoordinator)
                .environmentObject(prefs)
                .environmentObject(profile)
                .task {
                    await catalog.load()
                    planner.inbox = inbox
                    live.prefs = prefs
                    PharmacyStore.shared.journal = journal
                    AppLock.shared.journal = journal
                    CareScheduler.reschedulePharmacy()
                    await CareScheduler.reschedule(journal: journal, catalog: catalog)
                    live.start(journal: journal, catalog: catalog, theme: theme)
                    MusicEngine.shared.sessionQueueProvider = {
                        guard let s = journal.liveSession(catalog: catalog), !s.experience.tracks.isEmpty else { return nil }
                        return (s.experience.sessionTracks, s.experience.id)
                    }
                    WatchBridge.shared.onQuickAdd = { name in quickAdd(name) }
                    WatchBridge.shared.activate()
                    WidgetSync.push(journal: journal, catalog: catalog, prefs: prefs, theme: theme)
                    await account.validateSession()
                    if account.isSignedIn && AppSettings.shared.v.autoSync { await account.sync(journal: journal) }
                    await planner.reschedule(journal: journal, catalog: catalog)
                    // Lien reçu avant que l'interface soit prête (notification, écran verrouillé, Centre de contrôle).
                    if let url = TakoIntentBridge.consumePending() { handle(url) }
                }
                .onReceive(NotificationCenter.default.publisher(for: TakoIntentBridge.openURLNotification)) { n in
                    guard let url = n.object as? URL else { return }
                    TakoIntentBridge.pendingURL = nil
                    handle(url)
                }
                .onReceive(NotificationCenter.default.publisher(for: .takoJournalSaved)) { _ in
                    Task {
                        await planner.reschedule(journal: journal, catalog: catalog)
                        await CareScheduler.reschedule(journal: journal, catalog: catalog)
                    }
                    WidgetSync.push(journal: journal, catalog: catalog, prefs: prefs, theme: theme)
                    if BackupService.shared.isConfigured, let d = journal.exportJSON() { BackupService.shared.backup(d) }
                }
                .onOpenURL { url in handle(url) }
                .onReceive(NotificationCenter.default.publisher(for: .takoOpenTips)) { _ in
                    CareScheduler.openTipsRequested = false
                    router.open(.tips)
                }
                .onReceive(NotificationCenter.default.publisher(for: .takoDeviceShaken)) { _ in AppLock.shared.shakeDetected() }
                .onChange(of: scenePhase) { _, phase in
                    switch phase {
                    case .background: AppLock.shared.didEnterBackground()
                    case .inactive: AppLock.shared.didBecomeInactive()
                    case .active: AppLock.shared.didBecomeActive()
                    @unknown default: break
                    }
                    guard phase == .active else {
                        if phase == .background {
                            journal.flush()
                            WidgetSync.push(journal: journal, catalog: catalog, prefs: prefs, theme: theme)
                        }
                        return
                    }
                    Task {
                        await live.refresh()
                        await planner.refreshAuthorization()
                        await planner.syncDelivered()
                        await planner.reschedule(journal: journal, catalog: catalog)
                        await importHeartRate()
                        WidgetSync.push(journal: journal, catalog: catalog, prefs: prefs, theme: theme)
                    }
                }
        }
    }

    /// Liens takologs:// (widgets, Centre de contrôle, Live Activity, Siri).
    private func handle(_ url: URL) {
        guard url.scheme == "takologs" else { return }
        switch url.host ?? "" {
        case "add":
            if let name = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "name" })?.value {
                addCoordinator.requestAdd(substance: catalog.find(name: name), name: name)
            } else {
                addCoordinator.requestAdd()
            }
        case "session":
            router.tab = .logs
            if let s = journal.liveSession(catalog: catalog) { router.logsPath = NavigationPath(); router.logsPath.append(s.experience.id) }
        case "experience":
            router.tab = .logs
            if let id = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "id" })?.value,
               journal.experience(id: id) != nil {
                router.logsPath = NavigationPath(); router.logsPath.append(id)
            }
        case "logs": router.tab = .logs
        case "stats":
            router.tab = .logs
            router.logsPath = NavigationPath()
            router.logsSegment = 1
        case "newsession":
            router.tab = .logs
            router.logsSegment = 0
            let e = journal.upsert(Experience(title: TL("Session du ", "Session of ") + L10n.shared.longDate(Date())))
            router.logsPath = NavigationPath(); router.logsPath.append(e.id)
        case "note":
            // Ouvre la session en cours (ou la plus récente) pour écrire une note.
            router.tab = .logs
            if let id = journal.liveSession(catalog: catalog)?.experience.id ?? journal.recentExperience()?.id {
                router.logsPath = NavigationPath(); router.logsPath.append(id)
            }
        case "chat": router.tab = .chat
        case "pharmacy": router.open(.pharmacy)
        case "tips": router.open(.tips)
        case "tolerance": router.tab = .logs
        default: router.tab = .home
        }
    }

    /// Ajout rapide depuis la montre : reprend la dernière dose connue.
    private func quickAdd(_ name: String) {
        let sub = catalog.find(name: name)
        let last = prefs.lastDoses[(sub?.name ?? name).lowercased()]
        let ing = Ingestion(substanceName: sub?.name ?? name, slug: sub?.slug, route: last?.route ?? Route.normalize(sub?.doses.first?.route ?? "Orale"),
                            dose: last?.dose, doseUnit: last?.unit ?? sub?.doses.first?.unit ?? "mg", ingestionTime: Date())
        journal.add(ing, to: journal.recentExperience()?.id)
        prefs.recordUse(ing)
    }

    /// Récupère la fréquence cardiaque Santé pour la session en cours.
    private func importHeartRate() async {
        guard profile.healthEnabled, catalog.isLoaded, let s = journal.liveSession(catalog: catalog) else { return }
        let pts = await HealthService.shared.heartRate(from: s.start, to: Date())
        guard !pts.isEmpty, var e = journal.experience(id: s.experience.id) else { return }
        let known = Set(e.heartRate.map { Int($0.time.timeIntervalSince1970 / 300) })
        let fresh = pts.filter { !known.contains(Int($0.time.timeIntervalSince1970 / 300)) }
        guard !fresh.isEmpty else { return }
        e.heartRate = (e.heartRate + fresh).sorted { $0.time < $1.time }
        _ = journal.upsert(e)
    }
}

// MARK: - Navigation

enum AppTab: Hashable {
    case home, substances, logs, chat, more
}

enum AppPage: Hashable {
    case substances
    case substance(String)
    case compare, effects, neuro, harmScale
    case histoire
    case histoireEntry(String)
    case blog
    case blogPost(String)
    case reduction, alerts, alcool, purete, dudit
    case experiences, notes
    case changelog, legal, labs
    case account, settings, inbox, notifications
    case logs, chat
    case pharmacy, tips
    case sevrage
}

@MainActor
final class Router: ObservableObject {
    @Published var tab: AppTab = .home
    @Published var homePath = NavigationPath()
    @Published var substancesPath = NavigationPath()
    @Published var logsPath = NavigationPath()
    @Published var chatPath = NavigationPath()
    @Published var morePath = NavigationPath()
    /// Question à envoyer à Tako (depuis la barre TakoAI de l'accueil).
    @Published var chatDraft: String?
    /// Segment affiché dans Logs (0 journal, 1 statistiques, 2 tolérance, 3 frise).
    @Published var logsSegment = 0

    /// Ouvre une page dans le bon onglet.
    func open(_ page: AppPage) {
        switch page {
        case .logs:
            tab = .logs
        case .chat:
            tab = .chat
        case .substances:
            tab = .substances
        case .substance:
            tab = .substances
            substancesPath.append(page)
        default:
            tab = .more
            morePath.append(page)
        }
    }
}

// MARK: - Ajout rapide d'une prise (équivalent de `requestAdd` du site)

struct AddRequest: Identifiable {
    let id = UUID()
    var substanceName: String?
    var slug: String?
    var dose: Double?
    var unit: String?
    var route: String?
    var editing: Ingestion?
    var experienceId: String?
}

@MainActor
final class AddCoordinator: ObservableObject {
    @Published var request: AddRequest?

    func requestAdd(substance: Substance? = nil, name: String? = nil, dose: Double? = nil, unit: String? = nil, route: String? = nil, experienceId: String? = nil) {
        request = AddRequest(substanceName: substance?.name ?? name, slug: substance?.slug, dose: dose, unit: unit, route: route, editing: nil, experienceId: experienceId)
    }
    func edit(_ ingestion: Ingestion) {
        request = AddRequest(substanceName: ingestion.substanceName, slug: ingestion.slug, dose: ingestion.dose, unit: ingestion.doseUnit,
                             route: ingestion.route, editing: ingestion, experienceId: ingestion.experienceId)
    }
}

// MARK: - Racine

struct RootView: View {
    @EnvironmentObject private var theme: ThemeStore
    @EnvironmentObject private var l10n: L10n
    @EnvironmentObject private var profile: ProfileStore
    @EnvironmentObject private var journal: JournalStore
    @ObservedObject private var lock = AppLock.shared
    /// Lot 12 : intro « Curve » une fois par lancement.
    @State private var showIntro = LaunchIntro.enabled && !LaunchIntro.played

    var body: some View {
        ThemedRoot {
            if profile.onboardingDone {
                MainTabs()
            } else {
                OnboardingView()
                    .transition(.opacity)
            }
        }
        .overlay {
            if showIntro && !lock.isLocked {
                ThemedRoot { LaunchIntro { showIntro = false } }
                    .zIndex(11)
            }
        }
        .overlay {
            if lock.isLocked {
                ThemedRoot { LockScreenView() }
                    .transition(.opacity.combined(with: .scale(scale: 1.04)))
                    .zIndex(10)
            } else if lock.privacyCover {
                ThemedRoot {
                    ZStack { GlassBackground(); TakoLogo(size: 72, vertical: true) }
                }
                .zIndex(9)
            }
        }
        .animation(.smooth(duration: 0.3), value: lock.isLocked)
        .preferredColorScheme(theme.preferredScheme)
        .id(l10n.lang.rawValue + theme.settings.font.rawValue + (journal.isDecoy ? "-alt" : ""))
    }
}

struct MainTabs: View {
    @EnvironmentObject private var router: Router
    @EnvironmentObject private var add: AddCoordinator
    @EnvironmentObject private var catalog: Catalog

    var body: some View {
        TabView(selection: $router.tab) {
            Tab(T("nav.home"), systemImage: "house.fill", value: AppTab.home) {
                NavigationStack(path: $router.homePath) {
                    HomeView()
                        .navigationDestination(for: AppPage.self) { PageRouter(page: $0) }
                }
            }
            Tab(T("nav.substances"), systemImage: "flask.fill", value: AppTab.substances) {
                NavigationStack(path: $router.substancesPath) {
                    SubstancesView()
                        .navigationDestination(for: AppPage.self) { PageRouter(page: $0) }
                }
            }
            Tab(T("nav.logs"), systemImage: "book.closed.fill", value: AppTab.logs) {
                NavigationStack(path: $router.logsPath) {
                    LogsView()
                        .navigationDestination(for: AppPage.self) { PageRouter(page: $0) }
                        .navigationDestination(for: Experience.ID.self) { ExperienceDetailView(experienceId: $0) }
                }
            }
            Tab(T("nav.chat"), systemImage: "sparkles", value: AppTab.chat) {
                NavigationStack(path: $router.chatPath) {
                    ChatView()
                        .navigationDestination(for: AppPage.self) { PageRouter(page: $0) }
                }
            }
            // Onglet « Plus » : icône = mascotte TakoLogs (image modèle, prend la couleur de l'onglet).
            Tab(T("nav.more"), image: "TabLogo", value: AppTab.more) {
                NavigationStack(path: $router.morePath) {
                    MoreView()
                        .navigationDestination(for: AppPage.self) { PageRouter(page: $0) }
                }
            }
        }
        .tabBarMinimizeBehavior(.onScrollDown)
        .tabViewBottomAccessory { QuickAccessory() }
        .sheet(item: $add.request) { req in
            AddIngestionSheet(request: req)
                .presentationDetents([.large])
                .presentationBackground(.clear)
        }
    }
}

/// Accessoire au-dessus de la barre d'onglets (lot 02) :
/// session en cours (mini-courbe + temps écoulé, touche = ouvre la session) ou logo TakoLogs, et un bouton « + ».
struct QuickAccessory: View {
    @EnvironmentObject private var journal: JournalStore
    @EnvironmentObject private var catalog: Catalog
    @EnvironmentObject private var prefs: UserPrefs
    @EnvironmentObject private var add: AddCoordinator
    @EnvironmentObject private var router: Router
    @Environment(\.palette) private var p

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { ctx in
            let session = catalog.isLoaded ? journal.liveSession(now: ctx.date, catalog: catalog) : nil
            HStack(spacing: 10) {
                if let s = session {
                    Button {
                        router.tab = .logs
                        router.logsPath = NavigationPath()
                        router.logsPath.append(s.experience.id)
                    } label: {
                        HStack(spacing: 8) {
                            TakoSessionCurve(combined: s.curve, series: SessionSummary.series(s, catalog: catalog, prefs: prefs, fallback: p.accent),
                                             nowFraction: s.nowFraction, accent: p.accent)
                                .frame(width: 54, height: 22)
                            VStack(alignment: .leading, spacing: 0) {
                                Text(T("active.banner")).font(.tako(.caption, weight: .bold)).lineLimit(1)
                                Text("\(SessionSummary.durationText(ctx.date.timeIntervalSince(s.start))) · " + T("active.until", ["time": L10n.shared.timeString(s.end)]))
                                    .font(.tako(.caption2)).foregroundStyle(p.secondary).lineLimit(1)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(TL("Ouvrir la session en cours", "Open the current session"))
                } else {
                    TakoLogo(size: 22)
                }
                Spacer(minLength: 4)
                Button { add.requestAdd(experienceId: session?.experience.id) } label: {
                    Image(systemName: "plus")
                        .font(.tako(.headline, weight: .bold))
                        .frame(width: 34, height: 34)
                        .background(p.accent.opacity(0.9), in: Circle())
                        .foregroundStyle(.white)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(T("fab.add"))
            }
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity)
        }
    }
}

// MARK: - Menu "Plus"

struct MoreView: View {
    @EnvironmentObject private var inbox: InboxStore
    @EnvironmentObject private var account: AccountStore
    @Environment(\.palette) private var p

    private struct Item: Identifiable {
        var id: String { key }
        var page: AppPage
        var key: String
        var icon: String
    }

    private var groups: [(String, [Item])] {
        [
            (T("nav.groupKnow"), [
                Item(page: .compare, key: "nav.compare", icon: "square.split.2x1.fill"),
                Item(page: .effects, key: "nav.effects", icon: "wand.and.stars"),
                Item(page: .neuro, key: "nav.neuro", icon: "brain.head.profile"),
                Item(page: .harmScale, key: "nav.harm", icon: "chart.bar.xaxis"),
                Item(page: .histoire, key: "nav.histoire", icon: "clock.arrow.circlepath"),
                Item(page: .blog, key: "nav.blog", icon: "newspaper.fill"),
            ]),
            (T("nav.groupHealth"), [
                Item(page: .pharmacy, key: "x.pharmacy", icon: "pills.fill"),
                Item(page: .tips, key: "x.tips", icon: "lightbulb.fill"),
                Item(page: .sevrage, key: "x.sevrage", icon: "leaf.arrow.triangle.circlepath"),
                Item(page: .reduction, key: "nav.reduction", icon: "cross.case.fill"),
                Item(page: .alerts, key: "nav.alerts", icon: "exclamationmark.triangle.fill"),
                Item(page: .alcool, key: "nav.alcool", icon: "wineglass.fill"),
                Item(page: .purete, key: "nav.purete", icon: "scalemass.fill"),
                Item(page: .dudit, key: "dudit.kicker", icon: "checklist"),
            ]),
            (T("nav.groupYou"), [
                Item(page: .experiences, key: "nav.experiences", icon: "text.book.closed.fill"),
                Item(page: .notes, key: "nav.notes", icon: "note.text"),
                Item(page: .inbox, key: "inbox.title", icon: "tray.fill"),
                Item(page: .settings, key: "nav.profile", icon: "paintpalette.fill"),
                Item(page: .account, key: "nav.compte", icon: "person.crop.circle.fill"),
            ]),
            (T("nav.pages"), [
                Item(page: .changelog, key: "nav.changelog", icon: "sparkles.rectangle.stack.fill"),
                Item(page: .labs, key: "nav.labs", icon: "testtube.2"),
                Item(page: .legal, key: "legal.title", icon: "doc.text.fill"),
            ]),
        ]
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                SectionHeader(kicker: T("nav.more"), title: "TakoLogs", subtitle: T("home.subtitle"), icon: "ellipsis")
                ForEach(groups, id: \.0) { group in
                    VStack(alignment: .leading, spacing: 10) {
                        Text(group.0).font(.tako(.footnote, weight: .bold)).foregroundStyle(p.secondary).padding(.leading, 6)
                        GlassEffectContainer(spacing: 10) {
                            VStack(spacing: 8) {
                                ForEach(group.1) { item in
                                    NavigationLink(value: item.page) {
                                        HStack(spacing: 12) {
                                            Image(systemName: item.icon).frame(width: 28).foregroundStyle(p.accent)
                                            Text(item.key == "x.pharmacy" ? TL("Ma pharmacie", "My pharmacy") : (item.key == "x.tips" ? TL("Astuces craving & RdR", "Craving & HR tips") : (item.key == "x.sevrage" ? TL("Sevrage et objectifs", "Quitting & goals") : T(item.key))))
                                                .font(.tako(.body, weight: .semibold))
                                            Spacer()
                                            if item.page == .inbox, inbox.unread > 0 {
                                                Text("\(inbox.unread)").font(.tako(.caption, weight: .bold)).padding(.horizontal, 8).padding(.vertical, 3)
                                                    .background(p.accent, in: Capsule()).foregroundStyle(.white)
                                            }
                                            Image(systemName: "chevron.right").font(.tako(.caption, weight: .bold)).foregroundStyle(p.secondary)
                                        }
                                        .padding(.horizontal, 16).padding(.vertical, 14)
                                        .frame(maxWidth: .infinity)
                                        .glassCard(radius: 20, interactive: true)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                }
            }
            .padding(16)
            .padding(.bottom, 90)
        }
        .takoScreen()
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Routage des pages

struct PageRouter: View {
    let page: AppPage

    var body: some View {
        switch page {
        case .substances: SubstancesView()
        case .substance(let slug): SubstanceDetailView(slug: slug)
        case .compare: CompareView()
        case .effects: EffectsView()
        case .neuro: NeuroView()
        case .harmScale: HarmScaleView()
        case .histoire: HistoireView()
        case .histoireEntry(let slug): HistoireDetailView(slug: slug)
        case .blog: BlogView()
        case .blogPost(let slug): BlogPostView(slug: slug)
        case .reduction: ReductionView()
        case .alerts: AlertsView()
        case .alcool: AlcoolView()
        case .purete: PureteView()
        case .dudit: DuditView()
        case .experiences: ExperiencesView()
        case .notes: NotesView()
        case .changelog: ChangelogView()
        case .legal: LegalView()
        case .labs: LabsView()
        case .account: AccountView()
        case .settings: SettingsView()
        case .inbox: InboxView()
        case .notifications: NotificationSettingsView()
        case .logs: LogsView()
        case .chat: ChatView()
        case .pharmacy: PharmacyView()
        case .tips: TipsView()
        case .sevrage: SevrageView()
        }
    }
}
