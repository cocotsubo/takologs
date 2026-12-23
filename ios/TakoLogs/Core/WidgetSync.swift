import Foundation
import WidgetKit

/// Écrit l'instantané lu par les widgets / l'Apple Watch, puis demande leur rafraîchissement.
@MainActor
enum WidgetSync {
    private static var lastSignature = Data()

    static func snapshot(journal: JournalStore, catalog: Catalog, prefs: UserPrefs, theme: ThemeStore) -> WidgetSnapshot {
        var s = WidgetSnapshot()
        let now = Date()
        s.userName = ProfileStore.shared.name
        s.hue = theme.effectiveHue
        if let f = theme.fantasyTheme {
            s.skin = f.id
            s.accentHex = f.forceLight ? f.accentLight : f.accent
            s.skinColors = f.widgetColors
            s.skinDark = f.forceDark ? true : (f.forceLight ? false : nil)
        }
        // 51.9 : la couleur d'accent choisie à la main prime aussi dans les widgets (comme dans l'app).
        if let hex = theme.settings.accentHex { s.accentHex = hex }
        s.french = L10n.shared.lang == .fr
        if catalog.isLoaded, let live = journal.liveSession(now: now, catalog: catalog) {
            var seen = Set<String>()
            let names = live.items.map(\.ingestion.substanceName).filter { seen.insert($0.lowercased()).inserted }
            let emojis = names.prefix(3).map { prefs.emoji(for: catalog.find(name: $0)) }.joined()
            s.live = .init(experienceId: live.experience.id, title: live.experience.title, emojis: emojis,
                           substances: names.joined(separator: " · "), phase: live.phaseCode, phaseLabel: phaseLabel(live.phaseCode),
                           points: live.curve, start: live.start, end: live.end, count: live.items.count)
        }
        s.sessions = journal.experiences.count
        s.ingestions7d = journal.recentIngestions(since: now.addingTimeInterval(-7 * 86400)).count
        s.activeDays30 = Set(journal.recentIngestions(since: now.addingTimeInterval(-30 * 86400)).map { Calendar.current.startOfDay(for: $0.ingestionTime) }).count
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
        if catalog.isLoaded {
            // 51.6 — catalogue pour la montre : fréquentes d'abord, puis le reste par ordre alphabétique.
            let rank = prefs.usage
            let subs = catalog.substances.sorted { a, b in
                let ua = rank[a.name.lowercased()] ?? rank[a.name] ?? 0, ub = rank[b.name.lowercased()] ?? rank[b.name] ?? 0
                return ua != ub ? ua > ub : a.name.localizedCaseInsensitiveCompare(b.name) == .orderedAscending
            }
            s.picks = subs.prefix(160).map { sub in
                let last = prefs.lastDoses[sub.name.lowercased()]
                var seen = Set<String>()
                let routes = sub.doses.compactMap { d -> WidgetSnapshot.PickRoute? in
                    let r = Route.normalize(d.route)
                    guard seen.insert(r).inserted else { return nil }
                    return .init(route: r, unit: d.unit, light: d.light, common: d.common, strong: d.strong)
                }
                let used = (rank[sub.name.lowercased()] ?? rank[sub.name] ?? 0) > 0
                return .init(name: sub.name, emoji: prefs.emoji(for: sub), category: sub.category, routes: routes,
                             lastRoute: last?.route, lastDose: last?.dose, lastUnit: last?.unit, frequent: used)
            }
        }
        return s
    }

    static func push(journal: JournalStore, catalog: Catalog, prefs: UserPrefs, theme: ThemeStore) {
        var s = snapshot(journal: journal, catalog: catalog, prefs: prefs, theme: theme)
        let sig = (try? JSONEncoder().encode({ () -> WidgetSnapshot in var c = s; c.updatedAt = .distantPast; return c }())) ?? Data()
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
