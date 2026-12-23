import SwiftUI
import WidgetKit
import UserNotifications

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
                .trophyToasts()
                .partyMode()
                .takoCalls()   // 60.0 : écran d'appel TakoApp par-dessus tout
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
                    #if targetEnvironment(macCatalyst)
                    MacWindow.configure()
                    #endif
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
                    WatchBridge.shared.onAdd = { name, dose, unit, route, time in watchAdd(name, dose: dose, unit: unit, route: route, time: time) }
                    WatchBridge.shared.activate()
                    WidgetSync.push(journal: journal, catalog: catalog, prefs: prefs, theme: theme)
                    await account.validateSession()
                    if account.isSignedIn && AppSettings.shared.isCloud && AppSettings.shared.v.autoSync { await account.sync(journal: journal) }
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
                    // Jamais le journal leurre : il remplaçait la vraie sauvegarde.
                    if !journal.isDecoy { BackupService.shared.schedule(journal.db) }
                    CommunityStore.shared.journalSaved(journal)
                    Trophies.shared.evaluate(journal)
                }
                .onOpenURL { url in handle(url) }
                #if DEBUG
                // Captures automatiques : `simctl launch … -tlOpen takologs://more`.
                .task {
                    let a = ProcessInfo.processInfo.arguments
                    if let i = a.firstIndex(of: "-tlTheme"), i + 1 < a.count { ThemeStore.shared.settings.fantasy = a[i + 1] }
                    // 60.0 : journal de démonstration pour les captures (`-tlDemo`), `-tlDemoOpen` ouvre la dernière session à plusieurs prises.
                    if a.contains("-tlDemo") {
                        journal.setDemo(true)
                        AppSettings.shared.v.demoMode = true
                        if a.contains("-tlDemoOpen"),
                           let e = journal.experiences.sorted(by: { $0.experienceDate > $1.experienceDate }).first(where: { $0.ingestions.count >= 3 }) {
                            router.tab = .logs; router.logsPath = NavigationPath(); router.logsPath.append(e.id)
                        }
                    }
                    if let i = a.firstIndex(of: "-tlOpen"), i + 1 < a.count, let u = URL(string: a[i + 1]) {
                        try? await Task.sleep(for: .seconds(1.5))
                        handle(u)
                    }
                    // 51.9.2 : test de la notification TakoApp (`-tlNotifyFrom <id>`), même chemin que la relève.
                    if let i = a.firstIndex(of: "-tlNotifyFrom"), i + 1 < a.count {
                        try? await Task.sleep(for: .seconds(10))
                        await ChatStore.shared.notifyNewMessages(from: a[i + 1], count: 1, since: 0, lastId: 1)
                        try? await Task.sleep(for: .seconds(1))
                        let center = UNUserNotificationCenter.current()
                        let status = await center.notificationSettings().authorizationStatus.rawValue
                        let list = await center.deliveredNotifications().map { "\($0.request.identifier) | \($0.request.content.title) | \($0.request.content.body) | \($0.request.content.userInfo["link"] ?? "")" }
                        let out = "auth=\(status)\n" + list.joined(separator: "\n")
                        try? out.write(to: FileManager.default.temporaryDirectory.appendingPathComponent("tl-notif-test.txt"), atomically: true, encoding: .utf8)
                        // Le test ne laisse rien dans le Centre de notifications.
                        try? await Task.sleep(for: .seconds(8))
                        center.removeDeliveredNotifications(withIdentifiers: ["takoapp-\(a[i + 1])"])
                    }
                }
                #endif
                .onReceive(NotificationCenter.default.publisher(for: .takoOpenTips)) { _ in
                    CareScheduler.openTipsRequested = false
                    router.open(.tips)
                }
                .onReceive(NotificationCenter.default.publisher(for: .takoDeviceShaken)) { _ in AppLock.shared.shakeDetected() }
                .onChange(of: scenePhase) { _, phase in
                    switch phase {
                    case .background: AppLock.shared.didEnterBackground()
                    case .inactive: AppLock.shared.didBecomeInactive()
                    case .active:
                        AppLock.shared.didBecomeActive()
                        // 51.6 : iOS garde une image en cache des contrôles (écran verrouillé) : on les redessine
                        // pour que le bouton « Ajouter » affiche le logo et non un rond vide.
                        ControlCenter.shared.reloadAllControls()
                        Task { await BlogFeed.shared.refresh() }
                        Task { await SocialStore.shared.refresh() }   // 51.9 : demandes de contact
                        Task { await ChatStore.shared.refresh() }     // 51.9.1 : messages privés
                        ChatStore.shared.startForegroundPolling()     // 51.9.2 : notifications pendant l'usage
                        CallCenter.shared.startRingPolling()          // 60.0 : appels entrants, app ouverte
                        SessionWatch.shared.start()                   // 60.0 : prises des sessions suivies
                        ContactShortcuts.refresh()                    // 60.0 : contacts (icône, widget)
                        Task { await ThemeShop.shared.loadProducts() }   // 51.9 : achats de thèmes
                    @unknown default: break
                    }
                    guard phase == .active else {
                        if phase == .background {
                            CallCenter.shared.stopRingPolling()
                            SessionWatch.shared.stop()
                            ChatStore.shared.backgroundGrace()   // 51.9.3 : relève encore ~25 s après la sortie
                            journal.flush()
                            BackupService.shared.finishPending()
                            WidgetSync.push(journal: journal, catalog: catalog, prefs: prefs, theme: theme)
                            RemoteNotices.schedule()   // 51.7 : redemande une relève d'arrière-plan à chaque sortie
                        }
                        return
                    }
                    Task { await RemoteNotices.check(); RemoteNotices.schedule() }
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
        // 51.2.1
        case "more": router.tab = .more; router.morePath = NavigationPath()
        case "takoday": router.morePath = NavigationPath(); router.open(.takoDay)
        case "changelog": router.morePath = NavigationPath(); router.open(.changelog)
        case "about": router.morePath = NavigationPath(); router.open(.about)
        case "tour": AppTour.replay(); NotificationCenter.default.post(name: .takoReplayTour, object: nil)
        case "intro": NotificationCenter.default.post(name: .takoReplayIntro, object: nil)
        case "contacts": router.morePath = NavigationPath(); router.open(.contacts)
        case "messages":
            router.tab = .chat; router.chatPath = NavigationPath()
            if let u = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "user" })?.value, !u.isEmpty {
                router.chatPath.append(AppPage.conversation(u))
            }
        case "trophies": router.morePath = NavigationPath(); router.open(.trophies)
        // 60.0 : session partagée suivie (notification d'une nouvelle prise), Salon, appel
        case "shared":
            guard !journal.isDecoy,
                  let code = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "code" })?.value else { return }
            router.morePath = NavigationPath()
            router.open(.sharedSession(code))
        case "substance":
            if let slug = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "slug" })?.value, !slug.isEmpty {
                router.substancesPath = NavigationPath()
                router.open(.substance(slug))
            } else { router.tab = .substances }
        case "salon":
            router.tab = .chat; router.chatPath = NavigationPath(); router.chatPath.append(AppPage.salon)
        case "call":
            let q = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems
            router.tab = .chat; router.chatPath = NavigationPath()
            if let u = q?.first(where: { $0.name == "user" })?.value, !u.isEmpty {
                router.chatPath.append(AppPage.conversation(u))
                if q?.first(where: { $0.name == "start" })?.value == "1" {
                    CallCenter.shared.start(peer: u, video: q?.first(where: { $0.name == "video" })?.value == "1")
                }
            }
        case "blog":
            router.morePath = NavigationPath()
            if let slug = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "slug" })?.value { router.open(.blogPost(slug)) }
            else { router.open(.blog) }
        case "labs": router.morePath = NavigationPath(); router.open(.labs)
        case "takocloud": router.morePath = NavigationPath(); router.open(.takoCloud)
        case "harm": router.morePath = NavigationPath(); router.open(.harmScale)
        case "account": router.morePath = NavigationPath(); router.open(.accountHub)
        case "settings": router.morePath = NavigationPath(); router.open(.appSettings)
        case "customize": router.morePath = NavigationPath(); router.open(.customize)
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
        case "chat": router.openTakoAI()
        case "pharmacy": router.open(.pharmacy)
        case "tips": router.open(.tips)
        case "community": if !journal.isDecoy { router.open(.community) }
        case "join":
            // Le code est proposé dans la page : on ne rejoint jamais une session sans un appui.
            guard !journal.isDecoy else { return }
            CommunityStore.shared.pendingCode = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "code" }?.value
            router.morePath = NavigationPath()
            router.open(.community)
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

    /// 51.6 — ajout détaillé depuis l'Apple Watch.
    private func watchAdd(_ name: String, dose: Double?, unit: String?, route: String?, time: Date) {
        let sub = catalog.find(name: name)
        let ing = Ingestion(substanceName: sub?.name ?? name, slug: sub?.slug,
                            route: route ?? Route.normalize(sub?.doses.first?.route ?? "Orale"),
                            dose: dose, doseUnit: unit ?? sub?.doses.first?.unit ?? "mg", ingestionTime: time)
        journal.add(ing, to: journal.recentExperience(now: time)?.id)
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
    case community
    case sharedSession(String)
    // 51.2.1
    case accountHub, customize, appSettings, takoCloud, takoDay, developer
    // 51.4
    case display, contact, newsletter, admin
    // 51.7
    case about
    // 51.9
    case contacts, trophies, messages, conversation(String)
    // 60.0
    case salon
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
    /// 51.9.2 : une discussion TakoApp est ouverte (on masque la barre d'onglets et sa pastille flottante).
    @Published var inConversation = false

    /// 51.9.2 : ouvre la discussion Tako AI (épinglée dans TakoApp).
    func openTakoAI() {
        tab = .chat
        chatPath = NavigationPath()
        chatPath.append(AppPage.chat)
    }

    /// Ouvre une page dans le bon onglet.
    func open(_ page: AppPage) {
        switch page {
        case .logs:
            tab = .logs
        case .chat:
            openTakoAI()
        case .messages:
            // 51.9.2 : la messagerie est la racine de l'onglet TakoApp.
            tab = .chat
            chatPath = NavigationPath()
        case .conversation, .salon:
            tab = .chat
            chatPath.append(page)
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
    /// 51.9.1 : présentation animée après une mise à jour (rejouable depuis Réglages).
    /// 51.9.2 : l'introduction du premier lancement se revoit aussi depuis Réglages, par-dessus l'app.
    @State private var cover: RootCover?
    private enum RootCover: String, Identifiable { case tour, intro; var id: String { rawValue } }

    var body: some View {
        ThemedRoot {
            if profile.onboardingDone {
                MainTabs()
            } else {
                OnboardingView()
                    .transition(.opacity)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .takoReplayTour)) { _ in
            Trophies.shared.event(.onboardingReplay)
            cover = .tour
        }
        .onReceive(NotificationCenter.default.publisher(for: .takoReplayIntro)) { _ in
            Trophies.shared.event(.onboardingReplay)
            cover = .intro
        }
        .fullScreenCover(item: $cover) { c in
            ThemedRoot {
                switch c {
                case .tour: AppTourView { cover = nil }
                case .intro: OnboardingView(onFinish: { cover = nil })
                }
            }
        }
        .task {
            guard profile.onboardingDone, AppTour.shouldShow else { return }
            try? await Task.sleep(for: .seconds(2.4))
            if !lock.isLocked, cover == nil { cover = .tour }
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
    @EnvironmentObject private var theme: ThemeStore
    @ObservedObject private var takoApp = ChatStore.shared

    private var skeuo: Bool { theme.fantasy?.surface == .skeuo }

    var body: some View {
        let _ = (TakoFonts.helvetica = skeuo)
        let _ = (TakoFonts.systemUI = theme.fantasy?.systemFont == true)
        let _ = (TakoFonts.designUI = theme.fantasy?.fontDesign)
        TabView(selection: $router.tab) {
            Tab(T("nav.home"), systemImage: "house.fill", value: AppTab.home) {
                NavigationStack(path: $router.homePath) {
                    HomeView()
                        .skeuoChrome()
                        .navigationDestination(for: AppPage.self) { PageRouter(page: $0).skeuoChrome() }
                }
            }
            Tab(T("nav.substances"), systemImage: "flask.fill", value: AppTab.substances) {
                NavigationStack(path: $router.substancesPath) {
                    SubstancesView()
                        .skeuoChrome()
                        .navigationDestination(for: AppPage.self) { PageRouter(page: $0).skeuoChrome() }
                }
            }
            Tab(T("nav.logs"), systemImage: "book.closed.fill", value: AppTab.logs) {
                NavigationStack(path: $router.logsPath) {
                    LogsView()
                        .skeuoChrome()
                        .navigationDestination(for: AppPage.self) { PageRouter(page: $0).skeuoChrome() }
                        .navigationDestination(for: Experience.ID.self) { ExperienceDetailView(experienceId: $0).skeuoChrome() }
                }
            }
            // 51.9.2 : onglet TakoApp (bulle + courbe TakoLogs). La messagerie est à la racine, avec la discussion
            // Tako AI épinglée en haut ; Tako AI s'ouvre par-dessus (router.openTakoAI()).
            Tab(ChatStore.appName, image: "TabTakoApp", value: AppTab.chat) {
                NavigationStack(path: $router.chatPath) {
                    MessagesHubView()
                        .skeuoChrome()
                        .navigationDestination(for: AppPage.self) { PageRouter(page: $0).skeuoChrome() }
                }
            }
            .badge(takoApp.totalUnread)
            // Onglet « Plus » : icône = mascotte TakoLogs (image modèle, prend la couleur de l'onglet).
            Tab(T("nav.more"), image: "TabLogo", value: AppTab.more) {
                NavigationStack(path: $router.morePath) {
                    MoreView()
                        .skeuoChrome()
                        .navigationDestination(for: AppPage.self) { PageRouter(page: $0).skeuoChrome() }
                }
            }
        }
        .tabBarMinimizeBehavior(skeuo ? .never : .onScrollDown)
        // 51.3 : en Skéomorphisme, la barre d'onglets système est masquée mais son accessoire Liquid Glass restait
        // affiché (capsule sombre par-dessus la barre iOS 6). L'accessoire n'est posé que hors Skéomorphisme.
        .modifier(SystemBottomAccessory(enabled: !skeuo, visible: !router.inConversation))
        // Thème Skéomorphisme : barre d'onglets façon iOS 6 à la place de la barre Liquid Glass.
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if skeuo && !router.inConversation {
                VStack(spacing: 0) {
                    QuickAccessory()
                        .frame(height: 50)
                        .padding(.horizontal, 12)
                        .background(LinearGradient(colors: [Color(white: 0.93), Color(white: 0.80)], startPoint: .top, endPoint: .bottom))
                        .overlay(alignment: .top) { Rectangle().fill(Color(white: 0.6)).frame(height: 1) }
                    SkeuoTabBar(selection: $router.tab, items: [
                        (AppTab.home, T("nav.home"), "house.fill", false),
                        (AppTab.substances, T("nav.substances"), "flask.fill", false),
                        (AppTab.logs, T("nav.logs"), "book.closed.fill", false),
                        (AppTab.chat, ChatStore.appName, "TabTakoApp", true),
                        (AppTab.more, T("nav.more"), "TabLogo", true),
                    ])
                }
            }
        }
        .onAppear { Skeuo.applyAppearance(skeuo) }
        .onChange(of: skeuo) { _, on in Skeuo.applyAppearance(on) }
        .sheet(item: $add.request) { req in
            AddIngestionSheet(request: req)
                .presentationDetents([.large])
                .presentationBackground(.clear)
        }
    }
}

/// 51.3 : accessoire système de la barre d'onglets, retiré quand le thème dessine sa propre barre.
private struct SystemBottomAccessory: ViewModifier {
    let enabled: Bool
    /// 51.9.2 : faux dans une discussion TakoApp, pour que la pastille ne recouvre pas la barre de saisie.
    /// On passe par `isEnabled` (et non par un `if`) pour ne pas recréer la TabView et ses piles de navigation.
    var visible: Bool = true
    func body(content: Content) -> some View {
        if enabled {
            if #available(iOS 26.1, macCatalyst 26.1, *) {
                content.tabViewBottomAccessory(isEnabled: visible) { QuickAccessory() }
            } else {
                content.tabViewBottomAccessory { QuickAccessory() }
            }
        } else {
            content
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
                    TakoLogoGlyph(size: 19)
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

// MARK: - Menu "Plus" : voir Features/MoreHub.swift (51.2.1)

// MARK: - Routage des pages

struct PageRouter: View {
    let page: AppPage

    var body: some View {
        switch page {
        case .substances: SubstancesView()
        case .substance(let slug): SubstanceDetailView(slug: slug)
        case .compare: CompareView().trophy(.compare)
        case .effects: EffectsView().trophy(.effectsRead)
        case .neuro: NeuroView().trophy(.neuroRead)
        case .harmScale: HarmScaleView().trophy(.harmRead)
        case .histoire: HistoireView().trophy(.histoireRead)
        case .histoireEntry(let slug): HistoireDetailView(slug: slug)
        case .blog: BlogView()
        case .blogPost(let slug): BlogPostView(slug: slug).trophy(.blogRead)
        case .reduction: ReductionView().trophy(.reductionRead)
        case .alerts: AlertsView().trophy(.alertsRead)
        case .alcool: AlcoolView()
        case .purete: PureteView()
        case .dudit: DuditView()
        case .experiences: ExperiencesView()
        case .notes: NotesView()
        case .changelog: ChangelogView().trophy(.changelogRead)
        case .about: AboutTakoLogsView().trophy(.aboutRead)
        case .contacts: ContactsView()
        case .messages: MessagesHubView()
        case .conversation(let id): ConversationView(userId: id)
        case .salon: SalonView()
        case .trophies: TrophiesView().trophy(.trophiesRead)
        case .legal: LegalView()
        case .labs: LabsView().trophy(.labsRead)
        case .account: AccountView()
        case .settings: SettingsView()
        case .inbox: InboxView().trophy(.inboxRead)
        case .notifications: NotificationSettingsView()
        case .logs: LogsView()
        case .chat: ChatView()
        case .pharmacy: PharmacyView()
        case .tips: TipsView().trophy(.tipsRead)
        case .sevrage: SevrageView()
        case .community: CommunityView().trophy(.communityRead)
        case .sharedSession(let code): SharedSessionView(code: code)
        case .accountHub: AccountHubView()
        case .customize: SettingsView(part: .customize).trophy(.customizeHome)
        case .appSettings: SettingsView(part: .settings)
        case .takoCloud: TakoCloudView().trophy(.cloudRead)
        case .takoDay: TakoDayView().trophy(.takoDay)
        case .developer: DeveloperView()
        case .display: DisplaySettingsView()
        case .contact: ContactView()
        case .newsletter: NewsletterView()
        case .admin: AdminConsoleView()
        }
    }
}
