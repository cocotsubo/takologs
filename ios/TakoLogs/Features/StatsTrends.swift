import SwiftUI

// MARK: - 51.4 : espace « Tendances » des statistiques

struct StatsTrendsCard: View {
    let all: [Ingestion]
    /// Fenêtre en jours (0 = tout l'historique, ramené à 90 jours pour la comparaison).
    let span: Int
    @EnvironmentObject private var catalog: Catalog
    @EnvironmentObject private var prefs: UserPrefs
    @Environment(\.palette) private var p

    private struct Row: Identifiable {
        var id: String { name }
        var name: String
        var count: Int
        var previous: Int
        var lastUse: Date
        var daysWithout: Int        // jours depuis la dernière prise
        var longestBreak: Int       // plus longue pause dans la période (jours)
        var change: Double? { previous == 0 ? nil : Double(count - previous) / Double(previous) }
    }

    private func compute() -> (rows: [Row], cleanDays: Int, periodDays: Int, streak: Int) {
        let cal = Calendar.current
        let now = Date()
        let days = span == 0 ? 90 : span
        let from = cal.startOfDay(for: now.addingTimeInterval(-Double(days - 1) * 86400))
        let prevFrom = from.addingTimeInterval(-Double(days) * 86400)
        let cur = all.filter { $0.ingestionTime >= from && $0.ingestionTime <= now }
        let prev = all.filter { $0.ingestionTime >= prevFrom && $0.ingestionTime < from }
        let curBy = Dictionary(grouping: cur, by: \.substanceName)
        let prevBy = Dictionary(grouping: prev, by: \.substanceName)
        let lastBy = Dictionary(grouping: all, by: \.substanceName).mapValues { $0.map(\.ingestionTime).max() ?? .distantPast }
        var rows: [Row] = []
        for (name, list) in curBy {
            let daysSet = Set(list.map { cal.startOfDay(for: $0.ingestionTime) }).sorted()
            var longest = 0
            var cursor = from
            for d in daysSet + [cal.startOfDay(for: now).addingTimeInterval(86400)] {
                let gap = cal.dateComponents([.day], from: cursor, to: d).day ?? 0
                longest = max(longest, gap)
                cursor = d.addingTimeInterval(86400)
            }
            let last = lastBy[name] ?? now
            rows.append(Row(name: name, count: list.count, previous: prevBy[name]?.count ?? 0, lastUse: last,
                            daysWithout: cal.dateComponents([.day], from: cal.startOfDay(for: last), to: cal.startOfDay(for: now)).day ?? 0,
                            longestBreak: longest))
        }
        // Substances utilisées avant la période et plus du tout depuis : affichées dans « jours sans ».
        for (name, last) in lastBy where curBy[name] == nil && last > now.addingTimeInterval(-365 * 86400) {
            rows.append(Row(name: name, count: 0, previous: prevBy[name]?.count ?? 0, lastUse: last,
                            daysWithout: cal.dateComponents([.day], from: cal.startOfDay(for: last), to: cal.startOfDay(for: now)).day ?? 0,
                            longestBreak: days))
        }
        let usedDays = Set(cur.map { cal.startOfDay(for: $0.ingestionTime) })
        var streak = 0
        var d = cal.startOfDay(for: now)
        while !usedDays.contains(d) && streak < days { streak += 1; d = d.addingTimeInterval(-86400) }
        return (rows, days - usedDays.count, days, streak)
    }

    var body: some View {
        let r = compute()
        let used = r.rows.filter { $0.count > 0 }.sorted { $0.count > $1.count }
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label(TL("Tendances", "Trends"), systemImage: "chart.line.uptrend.xyaxis").font(.tako(.headline))
                Spacer()
                Text(TL("\(r.periodDays) derniers jours", "last \(r.periodDays) days")).font(.tako(.caption)).foregroundStyle(p.secondary)
            }
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                tile("\(r.cleanDays)", TL("jours sans aucune prise", "days with no dose"), "leaf.fill", .green)
                tile("\(r.streak)", TL("jours sans prise d’affilée", "dose-free days in a row"), "flame.fill", .orange)
            }
            if !used.isEmpty {
                section(TL("Les plus utilisées", "Most used"), rows: Array(used.prefix(3)))
                if used.count > 3 {
                    section(TL("Les moins utilisées", "Least used"), rows: Array(used.suffix(3).reversed()))
                }
            }
            let rising = used.filter { ($0.change ?? 0) >= 0.25 && $0.count >= 3 }
            let falling = r.rows.filter { $0.previous >= 2 && Double($0.count) <= Double($0.previous) * 0.75 }
            if !rising.isEmpty || !falling.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text(TL("Évolution vs période précédente", "Change vs previous period")).font(.tako(.footnote, weight: .bold)).foregroundStyle(p.secondary)
                    ForEach(rising.prefix(3)) { x in evolution(x, up: true) }
                    ForEach(falling.prefix(3)) { x in evolution(x, up: false) }
                }
            }
            VStack(alignment: .leading, spacing: 6) {
                Text(TL("Jours sans…", "Days without…")).font(.tako(.footnote, weight: .bold)).foregroundStyle(p.secondary)
                ForEach(r.rows.sorted { $0.daysWithout > $1.daysWithout }.prefix(6)) { x in
                    HStack {
                        Text("\(prefs.emoji(for: catalog.find(name: x.name), name: x.name)) \(x.name)").font(.tako(.subheadline, weight: .semibold))
                        Spacer()
                        VStack(alignment: .trailing, spacing: 1) {
                            Text(x.daysWithout == 0 ? TL("aujourd’hui", "today") : TL("\(x.daysWithout) j sans", "\(x.daysWithout) d without"))
                                .font(.tako(.subheadline, weight: .bold)).foregroundStyle(x.daysWithout >= 7 ? .green : p.foreground).monospacedDigit()
                            Text(TL("plus longue pause : \(x.longestBreak) j", "longest break: \(x.longestBreak) d"))
                                .font(.tako(.caption2)).foregroundStyle(p.secondary)
                        }
                    }
                }
            }
        }
        .padding(14).glassCard()
    }

    private func tile(_ v: String, _ label: String, _ icon: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Image(systemName: icon).foregroundStyle(color)
            Text(v).font(.tako(size: 28, weight: .bold, heading: true)).monospacedDigit()
            Text(label).font(.tako(.caption)).foregroundStyle(p.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(color.opacity(0.1), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func section(_ title: String, rows: [Row]) -> some View {
        let maxC = max(rows.map(\.count).max() ?? 1, 1)
        return VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.tako(.footnote, weight: .bold)).foregroundStyle(p.secondary)
            ForEach(rows) { x in
                let s = catalog.find(name: x.name)
                HStack(spacing: 8) {
                    Text(prefs.emoji(for: s, name: x.name))
                    Text(x.name).font(.tako(.subheadline, weight: .semibold)).lineLimit(1)
                    GeometryReader { g in
                        Capsule().fill(s.map { catalog.categoryColor($0.category) } ?? p.accent)
                            .frame(width: max(6, g.size.width * CGFloat(x.count) / CGFloat(maxC)), height: 8)
                            .frame(maxHeight: .infinity)
                    }
                    Text("\(x.count)×").font(.tako(.caption, weight: .bold)).monospacedDigit()
                }
                .frame(height: 22)
            }
        }
    }

    private func evolution(_ x: Row, up: Bool) -> some View {
        HStack {
            Image(systemName: up ? "arrow.up.right" : "arrow.down.right").foregroundStyle(up ? p.danger : .green)
            Text(x.name).font(.tako(.subheadline, weight: .semibold))
            Spacer()
            Text("\(x.previous) → \(x.count)").font(.tako(.caption, weight: .bold)).monospacedDigit().foregroundStyle(p.secondary)
        }
    }
}
