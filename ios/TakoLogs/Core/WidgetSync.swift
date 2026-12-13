import Foundation
import WidgetKit

/// Écrit l'instantané lu par les widgets / l'Apple Watch, puis demande leur rafraîchissement.
@MainActor
enum WidgetSync {
    private static var lastSignature = ""

    static func snapshot(journal: JournalStore, catalog: Catalog, prefs: UserPrefs, theme: ThemeStore) -> WidgetSnapshot {
        var s = WidgetSnapshot()
        let now = Date()
        s.userName = ProfileStore.shared.name
        s.hue = theme.effectiveHue
        s.french = L10n.shared.lang == .fr
        if catalog.isLoaded, let live = journal.liveSession(now: now, catalog: catalog) {
            var seen = Set<String>()
            let names = live.items.map(\.ingestion.substanceName).filter { seen.insert($0.lowercased()).inserted }
            let emojis = names.prefix(3).map { prefs.emoji(for: catalog.find(name: $0)) }.joined()
            s.live = .init(experienceId: live.experience.id, title: live.experience.title, emojis: emojis,
                           substances: names.joined(separator: " · "), phase: live.phaseCode, phaseLabel: phaseLabel(live.phaseCode),
                           points: live.curve, start: live.start, end: live.end, count: live.items.count)
        }
        let all = journal.allIngestions
        s.sessions = journal.experiences.count
        s.ingestions7d = all.filter { now.timeIntervalSince($0.ingestionTime) < 7 * 86400 }.count
        s.activeDays30 = Set(all.filter { now.timeIntervalSince($0.ingestionTime) < 30 * 86400 }.map { ISO.day($0.ingestionTime) }).count
        if let last = journal.experiences.first {
            s.lastSessionDate = last.sortedIngestions.last?.ingestionTime ?? last.experienceDate
            s.lastSessionTitle = last.title
            s.lastSessionEmojis = last.sortedIngestions.prefix(3).map { prefs.emoji(for: catalog.find(name: $0.substanceName)) }.joined()
        }
        let cal = Calendar.current
        s.tolerance = journal.db.tolerance.compactMap { t in
            guard let d = ISO.dayDate(t.lastTakenDate) else { return nil }
            let elapsed = max(0, cal.dateComponents([.day], from: d, to: cal.startOfDay(for: now)).day ?? 0)
            return .init(name: t.substanceName, daysLeft: max(0, t.resetDays - elapsed), resetDays: t.resetDays)
        }
        .sorted { $0.daysLeft > $1.daysLeft }
        s.quick = prefs.usage.sorted { $0.value > $1.value }.prefix(6).compactMap { k, _ in
            let sub = catalog.find(name: k)
            return .init(name: sub?.name ?? k, emoji: prefs.emoji(for: sub), slug: sub?.slug)
        }
        return s
    }

    static func push(journal: JournalStore, catalog: Catalog, prefs: UserPrefs, theme: ThemeStore) {
        var s = snapshot(journal: journal, catalog: catalog, prefs: prefs, theme: theme)
        let sig = (try? JSONEncoder().encode({ () -> WidgetSnapshot in var c = s; c.updatedAt = .distantPast; return c }())).map { $0.base64EncodedString() } ?? ""
        guard sig != lastSignature else { return }
        lastSignature = sig
        s.updatedAt = Date()
        s.save()
        WidgetCenter.shared.reloadAllTimelines()
        WatchBridge.shared.send(s)
    }

    static func phaseLabel(_ code: String) -> String {
        switch code {
        case "wait": return TL("Attente", "Waiting")
        case "onset": return TL("Montée", "Onset")
        case "peak": return TL("Pic", "Peak")
        case "offset": return TL("Descente", "Come-down")
        default: return TL("Terminé", "Done")
        }
    }
}
