import Foundation
import ActivityKit
import SwiftUI
import Combine

/// Gère la Live Activity (écran verrouillé + Dynamic Island) avec la courbe de la session en cours.
@MainActor
final class LiveActivityManager: ObservableObject {
    @Published var enabled: Bool {
        didSet {
            UserDefaults.standard.set(enabled, forKey: "takologs-live-activity")
            if !enabled { Task { await endAll() } }
        }
    }
    @Published private(set) var isRunning = false
    @Published var lastError: String?

    private var timer: Timer?
    private var cancellables = Set<AnyCancellable>()
    private weak var journal: JournalStore?
    private weak var catalog: Catalog?
    private weak var theme: ThemeStore?

    init() {
        if UserDefaults.standard.object(forKey: "takologs-live-activity") == nil {
            enabled = true
        } else {
            enabled = UserDefaults.standard.bool(forKey: "takologs-live-activity")
        }
    }

    #if targetEnvironment(macCatalyst)
    var areActivitiesAvailable: Bool { false }
    #else
    var areActivitiesAvailable: Bool { ActivityAuthorizationInfo().areActivitiesEnabled }
    #endif

    /// À appeler une fois au démarrage : suit le journal et rafraîchit chaque minute.
    func start(journal: JournalStore, catalog: Catalog, theme: ThemeStore) {
        self.journal = journal
        self.catalog = catalog
        self.theme = theme
        cancellables.removeAll()
        journal.$db
            .debounce(for: .milliseconds(400), scheduler: RunLoop.main)
            .sink { [weak self] _ in Task { @MainActor in await self?.refresh() } }
            .store(in: &cancellables)
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            Task { @MainActor in await self?.refresh() }
        }
        MusicEngine.shared.onTick = { [weak self] in Task { @MainActor in await self?.refresh(fast: true) } }
        Task { await refresh() }
    }

    var prefs: UserPrefs?
    private var bpmCache: (Date, Int) = (.distantPast, 0)

    private func phaseLabel(_ code: String) -> String {
        switch code {
        case "wait": return TL("Attente", "Waiting")
        case "onset": return TL("Montée", "Onset")
        case "peak": return TL("Pic", "Peak")
        case "offset": return TL("Descente", "Offset")
        default: return TL("Terminé", "Done")
        }
    }

    private func contentState(for s: LiveSession, now: Date) -> TakoSessionAttributes.ContentState {
        let activeNames = s.items.filter { now < $0.end }.map { $0.ingestion.substanceName }
        var seen = Set<String>()
        let names = activeNames.filter { seen.insert($0.lowercased()).inserted }
        let emojis = names.prefix(3).map { name -> String in
            let sub = catalog?.find(name: name)
            return prefs?.emoji(for: sub, name: name) ?? sub?.emoji ?? "💊"
        }.joined()
        let hue = theme?.effectiveHue ?? 36
        var bpm = s.experience.heartRate.filter { now.timeIntervalSince($0.time) < 1800 }.max(by: { $0.time < $1.time })?.bpm ?? 0
        if bpm == 0 { bpm = bpmCache.1 }
        let music = MusicEngine.shared
        let musicOn = music.current != nil && music.experienceId == s.experience.id
        let hasTracks = !s.experience.tracks.isEmpty
        var state = TakoSessionAttributes.ContentState(
            title: s.experience.title,
            emojis: emojis,
            substances: names.joined(separator: " · "),
            phaseLabel: phaseLabel(s.phaseCode),
            phase: s.phaseCode,
            points: s.curve,
            start: s.start,
            end: s.end,
            nowFraction: s.nowFraction,
            hue: hue,
            count: s.items.count,
            bpm: bpm,
            music: musicOn ? (music.isPlaying ? 2 : 1) : (hasTracks ? 1 : 0),
            trackTitle: musicOn ? (music.current?.title ?? "") : (s.experience.sessionTracks.first?.title ?? ""),
            levels: musicOn && music.isPlaying ? music.compactLevels : [],
            endsLabel: TL("Fin dans", "Ends in")
        )
        // Passe 9 : courbes aux couleurs des substances (sauf si « Unifier les courbes » est activé).
        if !SessionSummary.unified, let catalog, let prefs {
            let series = SessionSummary.series(s, catalog: catalog, prefs: prefs, fallback: TakoColor.accent(hue: hue, dark: true), count: 40)
            let top = Array(series.prefix(3))
            state.seriesPoints = top.map { $0.points.map { ($0 * 1000).rounded() / 1000 } }
            state.seriesColors = top.map { $0.color.toHex() }
        }
        // 51.6 : habillage du thème (cuir pour Hermès / Cuir noir) et accent du thème.
        if let f = theme?.fantasyTheme {
            state.skin = f.id
            state.accentHex = f.forceLight ? f.accentLight : f.accent
            state.skinColors = f.widgetColors
        }
        // 51.9 : l'accent choisi à la main prime (Live Activity et Dynamic Island).
        if let hex = theme?.settings.accentHex { state.accentHex = hex }
        return state
    }

    /// Crée, met à jour ou termine l'activité selon l'état du journal.
    func refresh(fast: Bool = false) async {
        guard enabled, let journal, let catalog, catalog.isLoaded else { return }
        if journal.isDecoy { await endAll(); return }
        if !fast, ProfileStore.shared.healthEnabled, Date().timeIntervalSince(bpmCache.0) > 240 {
            bpmCache = (Date(), await HealthService.shared.latestBPM())
        }
        #if targetEnvironment(macCatalyst)
        return
        #else
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let now = Date()
        guard let session = journal.liveSession(now: now, catalog: catalog) else {
            if fast { return }
            await endAll()
            return
        }
        let state = contentState(for: session, now: now)
        let content = ActivityContent(state: state, staleDate: session.end.addingTimeInterval(300))

        if let current = Activity<TakoSessionAttributes>.activities.first(where: { $0.attributes.experienceId == session.experience.id }) {
            await current.update(content)
            // Termine les éventuelles autres activités.
            for other in Activity<TakoSessionAttributes>.activities where other.id != current.id {
                await other.end(nil, dismissalPolicy: .immediate)
            }
            isRunning = true
            return
        }
        await endAll()
        do {
            _ = try Activity<TakoSessionAttributes>.request(
                attributes: TakoSessionAttributes(experienceId: session.experience.id),
                content: content,
                pushType: nil
            )
            isRunning = true
            lastError = nil
        } catch {
            lastError = error.localizedDescription
            isRunning = false
        }
        #endif
    }

    func endAll() async {
        #if !targetEnvironment(macCatalyst)
        for a in Activity<TakoSessionAttributes>.activities {
            await a.end(nil, dismissalPolicy: .immediate)
        }
        #endif
        isRunning = false
    }
}
