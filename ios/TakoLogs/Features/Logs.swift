import SwiftUI
import Charts

// MARK: - Journal (4 onglets)

struct LogsView: View {
    @EnvironmentObject private var journal: JournalStore
    @EnvironmentObject private var catalog: Catalog
    @EnvironmentObject private var add: AddCoordinator
    @EnvironmentObject private var router: Router
    @Environment(\.palette) private var p
    @State private var search = ""

    private var tab: Int { router.logsSegment }

    var body: some View {
        VStack(spacing: 0) {
            Picker("", selection: $router.logsSegment) {
                Text(T("logs.tabJournal")).tag(0)
                Text(T("logs.tabStats")).tag(1)
                Text(T("logs.tabTolerance")).tag(2)
                Text(T("logs.tabTimeline")).tag(3)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 16).padding(.top, 8)

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 14) {
                    switch tab {
                    case 0: JournalList(search: $search)
                    case 1: StatsPanel()
                    case 2: TolerancePanel()
                    default: TimelinePanel()
                    }
                }
                .padding(16)
                .padding(.bottom, 90)
            }
        }
        .takoScreen()
        .navigationTitle(T("logs.title"))
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { add.requestAdd() } label: { Image(systemName: "plus") }
            }
        }
    }
}

// MARK: Liste

struct ExperienceRow: View {
    let exp: Experience
    @EnvironmentObject private var catalog: Catalog
    @EnvironmentObject private var prefs: UserPrefs
    @Environment(\.palette) private var p

    private var summary: String {
        exp.sortedIngestions.prefix(6).map { ing -> String in
            let s = catalog.find(name: ing.substanceName)
            return "\(prefs.emoji(for: s, name: ing.substanceName)) \(prefs.displayName(ing.substanceName, substance: s))\(ing.dose.map { " \(fmtNumber($0))\(ing.doseUnit)" } ?? "")"
        }.joined(separator: "  ·  ") + (exp.ingestions.count > 6 ? "  +\(exp.ingestions.count - 6)" : "")
    }

    var body: some View {
        let curve = SessionSummary.cachedCurves(exp, catalog: catalog, prefs: prefs, fallback: p.accent)
        let totals = SessionSummary.totals(exp, catalog: catalog)
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                if exp.favorite { Image(systemName: "star.fill").font(.tako(.caption)).foregroundStyle(p.warn) }
                Text(exp.title).font(.tako(.headline)).lineLimit(1)
                Spacer()
                if let f = exp.feeling { Text(String(repeating: "★", count: f)).font(.tako(.caption)).foregroundStyle(p.warn) }
            }
            HStack(spacing: 6) {
                Text(L10n.shared.longDate(exp.experienceDate))
                if let c = curve { Text("· \(SessionSummary.durationText(c.end.timeIntervalSince(c.start)))") }
                if !exp.location.isEmpty { Label(exp.location, systemImage: "mappin").lineLimit(1) }
            }
            .font(.tako(.caption)).foregroundStyle(p.secondary)
            // Lot 03 : courbe de la session directement dans la liste.
            if let c = curve, c.combined.count > 1 {
                let live = Date() > c.start && Date() < c.end
                TakoSessionCurve(combined: c.combined, series: c.series,
                                 nowFraction: Date().timeIntervalSince(c.start) / max(c.end.timeIntervalSince(c.start), 1),
                                 showNow: live, accent: p.accent)
                    .frame(height: 44)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            // Lot 03 : dose cumulée enregistrée par substance.
            Text(totals.prefix(6).map { t in
                "\(prefs.emoji(for: t.substance, name: t.name)) \(prefs.displayName(t.name, substance: t.substance)) \(SessionSummary.totalText(t))"
            }.joined(separator: "  ·  ") + (totals.count > 6 ? "  +\(totals.count - 6)" : ""))
                .font(.tako(.footnote, weight: .semibold))
                .lineLimit(2)
                .foregroundStyle(p.foreground.opacity(0.85))
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 22, interactive: true)
    }
}

struct JournalList: View {
    @Binding var search: String
    @EnvironmentObject private var journal: JournalStore
    @EnvironmentObject private var add: AddCoordinator
    @Environment(\.palette) private var p

    @EnvironmentObject private var router: Router
    @EnvironmentObject private var catalog: Catalog
    @EnvironmentObject private var prefs: UserPrefs

    @State private var list: [Experience] = []
    @State private var shown = 40
    @State private var uniqueCount = 0
    // Lot 03 : filtres
    @State private var onlyFavorites = false
    @State private var period = 0          // jours ; 0 = tout
    @State private var substanceFilter = ""
    @State private var minHours = 0.0      // durée minimale de la session (h)
    @State private var substanceNames: [String] = []

    /// Filtre recalculé seulement quand le journal, la recherche ou les filtres changent (pas à chaque rendu).
    private func refilter() async {
        let q = norm(search)
        try? await Task.sleep(for: .milliseconds(q.isEmpty ? 0 : 180))
        let all = journal.experiences
        let from = period > 0 ? Date().addingTimeInterval(-Double(period) * 86400) : nil
        let sub = substanceFilter.lowercased()
        list = all.filter { e in
            if onlyFavorites && !e.favorite { return false }
            if let from, e.experienceDate < from && !(e.ingestions.contains { $0.ingestionTime >= from }) { return false }
            if !sub.isEmpty && !e.ingestions.contains(where: { $0.substanceName.lowercased() == sub }) { return false }
            if minHours > 0 {
                let times = e.ingestions.map(\.ingestionTime)
                let span = (times.max() ?? e.experienceDate).timeIntervalSince(times.min() ?? e.experienceDate)
                let dur = SessionSummary.curve(e, catalog: catalog, count: 2).map { $0.end.timeIntervalSince($0.start) } ?? span
                if dur < minHours * 3600 { return false }
            }
            guard !q.isEmpty else { return true }
            // Recherche : titre, notes, notes horodatées, lieu, substances (nom saisi et surnom).
            return norm(e.title).contains(q) || norm(e.notes).contains(q) || norm(e.location).contains(q)
                || e.timedNotes.contains { norm($0.text).contains(q) }
                || e.report.values.contains { norm($0).contains(q) }
                || e.ingestions.contains { norm($0.substanceName).contains(q) || norm($0.notes).contains(q)
                    || norm(prefs.displayName($0.substanceName, substance: catalog.find(name: $0.substanceName))).contains(q) }
        }
        substanceNames = Array(Set(journal.allIngestions.map(\.substanceName))).sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
        uniqueCount = Set(journal.allIngestions.map { $0.substanceName.lowercased() }).count
        shown = 40
    }

    var body: some View {
        let recent = Array(journal.recentIngestions(since: Date().addingTimeInterval(-14 * 86400)))
        LazyVStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                StatTile(value: "\(journal.allIngestions.count)", label: T("logs.entries"), icon: "pills.fill")
                StatTile(value: "\(uniqueCount)", label: T("logs.unique"), icon: "flask.fill")
                StatTile(value: "\(journal.experiences.count)", label: T("logs.experiences"), icon: "book.closed.fill")
            }
            if !recent.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text(T("logs.activity14")).font(.tako(.footnote, weight: .bold)).foregroundStyle(p.secondary)
                    Chart(last14(recent), id: \.0) { item in
                        BarMark(x: .value("d", item.0, unit: .day), y: .value("n", item.1)).foregroundStyle(p.accent.gradient).cornerRadius(4)
                    }
                    .frame(height: 90)
                    .chartYAxis(.hidden)
                }
                .padding(14).glassCard()
            }
            HStack(spacing: 8) {
                Image(systemName: "line.3.horizontal.decrease").foregroundStyle(p.secondary)
                TextField(T("logs.searchPh"), text: $search).textInputAutocapitalization(.never).autocorrectionDisabled()
            }
            .padding(12).glassCard(radius: 20)

            // Lot 03 : nouvelle session + filtres
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    TakoChip(text: TL("Nouvelle session", "New session"), icon: "plus", selected: true) { createSession() }
                    TakoChip(text: TL("Favoris", "Favorites"), icon: "star.fill", selected: onlyFavorites) { onlyFavorites.toggle() }
                    Menu {
                        Picker("", selection: $period) {
                            Text(TL("Toutes les dates", "All dates")).tag(0)
                            Text(TL("7 derniers jours", "Last 7 days")).tag(7)
                            Text(TL("30 derniers jours", "Last 30 days")).tag(30)
                            Text(TL("3 derniers mois", "Last 3 months")).tag(90)
                            Text(TL("12 derniers mois", "Last 12 months")).tag(365)
                        }
                    } label: { filterLabel(period == 0 ? TL("Date", "Date") : TL("\(period) j", "\(period) d"), icon: "calendar", on: period > 0) }
                    Menu {
                        Picker("", selection: $substanceFilter) {
                            Text(TL("Toutes les substances", "All substances")).tag("")
                            ForEach(substanceNames, id: \.self) { n in
                                Text("\(prefs.emoji(for: catalog.find(name: n), name: n)) \(prefs.displayName(n, substance: catalog.find(name: n)))").tag(n)
                            }
                        }
                    } label: { filterLabel(substanceFilter.isEmpty ? TL("Substance", "Substance") : prefs.displayName(substanceFilter, substance: catalog.find(name: substanceFilter)), icon: "flask", on: !substanceFilter.isEmpty) }
                    Menu {
                        Picker("", selection: $minHours) {
                            Text(TL("Toutes les durées", "Any duration")).tag(0.0)
                            Text(TL("Plus de 2 h", "Over 2 h")).tag(2.0)
                            Text(TL("Plus de 6 h", "Over 6 h")).tag(6.0)
                            Text(TL("Plus de 12 h", "Over 12 h")).tag(12.0)
                        }
                    } label: { filterLabel(minHours == 0 ? TL("Durée", "Duration") : "> \(Int(minHours)) h", icon: "timer", on: minHours > 0) }
                    if onlyFavorites || period > 0 || !substanceFilter.isEmpty || minHours > 0 {
                        Button { onlyFavorites = false; period = 0; substanceFilter = ""; minHours = 0 } label: {
                            Image(systemName: "xmark.circle.fill").foregroundStyle(p.secondary)
                        }
                        .accessibilityLabel(TL("Effacer les filtres", "Clear filters"))
                    }
                }
                .padding(.vertical, 2)
            }

            if list.isEmpty {
                EmptyStateView(icon: "book.closed", title: T("logs.empty"))
                Button { add.requestAdd() } label: { Text(T("logs.createFirst")).frame(maxWidth: .infinity) }.buttonStyle(.glassProminent)
            }
            ForEach(list.prefix(shown)) { e in
                NavigationLink(value: e.id) { ExperienceRow(exp: e) }.buttonStyle(.plain)
                    .takoScrollFade()
                    .contextMenu {
                        Button { toggleFavorite(e) } label: {
                            Label(e.favorite ? TL("Retirer des favoris", "Remove from favorites") : TL("Ajouter aux favoris", "Add to favorites"),
                                  systemImage: e.favorite ? "star.slash" : "star")
                        }
                        Button(role: .destructive) { withAnimation { journal.deleteExperience(id: e.id) } } label: { Label(T("common.delete"), systemImage: "trash") }
                    }
            }
            if list.count > shown {
                Button { shown += 60 } label: {
                    Text(TL("Afficher plus (\(list.count - shown) restantes)", "Show more (\(list.count - shown) left)")).frame(maxWidth: .infinity)
                }
                .buttonStyle(.glass)
                .onAppear { shown += 40 }   // défilement infini
            }
        }
        .task(id: "\(journal.revision)|\(search)|\(onlyFavorites)|\(period)|\(substanceFilter)|\(minHours)") { await refilter() }
    }

    private func filterLabel(_ text: String, icon: String, on: Bool) -> some View {
        Label(text, systemImage: icon)
            .font(.tako(.footnote, weight: .semibold))
            .padding(.horizontal, 12).padding(.vertical, 8)
            .glassEffect(on ? .regular.tint(p.accent.opacity(0.6)).interactive() : .regular.interactive(), in: Capsule())
    }

    /// Lot 03 : crée une session vide et l'ouvre (les prises s'ajoutent ensuite depuis la session).
    private func createSession() {
        let e = journal.upsert(Experience(title: TL("Session du ", "Session of ") + L10n.shared.longDate(Date())))
        Haptics.success()
        router.logsPath.append(e.id)
    }

    private func toggleFavorite(_ e: Experience) {
        guard var x = journal.experience(id: e.id) else { return }
        x.favorite.toggle()
        journal.upsert(x)
        Haptics.success()
    }

    private func last14(_ ings: [Ingestion]) -> [(Date, Int)] {
        let cal = Calendar.current
        return (0..<14).map { i -> (Date, Int) in
            let day = cal.startOfDay(for: Date().addingTimeInterval(Double(-i) * 86400))
            return (day, ings.filter { cal.isDate($0.ingestionTime, inSameDayAs: day) }.count)
        }
    }
}

// MARK: Statistiques

struct StatsPanel: View {
    @EnvironmentObject private var journal: JournalStore
    @EnvironmentObject private var catalog: Catalog
    @EnvironmentObject private var prefs: UserPrefs
    @Environment(\.palette) private var p
    @State private var reporting = false
    @State private var span = 30
    @State private var substance = ""
    @State private var route = ""

    private var filtered: [Ingestion] {
        let from = span == 0 ? Date.distantPast : Date().addingTimeInterval(-Double(span) * 86400)
        return journal.allIngestions.filter {
            $0.ingestionTime >= from && (substance.isEmpty || $0.substanceName == substance) && (route.isEmpty || $0.route == route)
        }
    }

    /// Statistiques calculées une fois par changement de filtre / de journal, en un seul passage.
    private struct Computed {
        var data: [Ingestion] = []
        var names: [String] = []
        var byDay: [Date: [Ingestion]] = [:]
        var ranking: [(String, Int)] = []
        var weekday: [(Int, Int)] = (1...7).map { ($0, 0) }
        var hours: [(Int, Int)] = (0..<24).map { ($0, 0) }
        var routes: [(String, Int)] = []
    }
    @State private var c = Computed()

    private func compute() {
        let cal = Calendar.current
        var out = Computed()
        out.data = filtered
        out.names = Array(Set(journal.allIngestions.map(\.substanceName))).sorted()
        var wd = [Int](repeating: 0, count: 8), hr = [Int](repeating: 0, count: 24)
        var rank: [String: Int] = [:], rt: [String: Int] = [:]
        for i in out.data {
            out.byDay[cal.startOfDay(for: i.ingestionTime), default: []].append(i)
            let comps = cal.dateComponents([.weekday, .hour], from: i.ingestionTime)
            wd[comps.weekday ?? 1] += 1
            hr[comps.hour ?? 0] += 1
            rank[i.substanceName, default: 0] += 1
            rt[i.route, default: 0] += 1
        }
        out.weekday = (1...7).map { ($0, wd[$0]) }
        out.hours = (0..<24).map { ($0, hr[$0]) }
        out.ranking = rank.map { ($0.key, $0.value) }.sorted { $0.1 > $1.1 }
        out.routes = rt.map { ($0.key, $0.value) }.sorted { $0.1 > $1.1 }
        c = out
    }

    var body: some View {
        let data = c.data
        let names = c.names
        let byDay = c.byDay
        let ranking = c.ranking
        let weekday = c.weekday
        let hours = c.hours
        let routes = c.routes
        let sym = Calendar.current.shortWeekdaySymbols

        return statsBody(data: data, names: names, byDay: byDay, ranking: ranking, weekday: weekday, hours: hours, routes: routes, sym: sym)
            .task(id: "\(journal.revision)|\(span)|\(substance)|\(route)") { compute() }
    }

    @ViewBuilder
    private func statsBody(data: [Ingestion], names: [String], byDay: [Date: [Ingestion]], ranking: [(String, Int)],
                           weekday: [(Int, Int)], hours: [(Int, Int)], routes: [(String, Int)], sym: [String]) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            // Exports : rapport PDF pour un médecin.
            Button { reporting = true } label: { Label(TL("Rapport pour un médecin (PDF)", "Report for a doctor (PDF)"), systemImage: "stethoscope").frame(maxWidth: .infinity) }
                .buttonStyle(.glass)
                .sheet(isPresented: $reporting) { DoctorReportSheet() }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach([(7, "stats.span7"), (30, "stats.span30"), (90, "stats.span90"), (180, "stats.span6m"), (365, "stats.span1y"), (0, "stats.spanAll")], id: \.0) { s in
                        TakoChip(text: T(s.1), selected: span == s.0) { span = s.0 }
                    }
                }
            }
            HStack {
                Picker(T("stats.filterSubstance"), selection: $substance) {
                    Text(T("stats.allSubstances")).tag("")
                    ForEach(names, id: \.self) { Text($0).tag($0) }
                }
                Picker(T("stats.filterRoute"), selection: $route) {
                    Text(T("stats.allRoutes")).tag("")
                    ForEach(Route.all, id: \.self) { Text(Route.label($0)).tag($0) }
                }
            }
            .pickerStyle(.menu)

            if data.isEmpty {
                EmptyStateView(icon: "chart.bar", title: T("stats.empty"))
            } else {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                    StatTile(value: "\(data.count)", label: T("stats.ingestions"))
                    StatTile(value: "\(byDay.count)", label: T("stats.daysActive"))
                    StatTile(value: String(format: "%.1f", Double(data.count) / Double(max(byDay.count, 1))), label: T("stats.avgPerDay"))
                }

                chartCard(T("stats.overTime")) {
                    Chart {
                        ForEach(byDay.keys.sorted(), id: \.self) { d in
                            BarMark(x: .value("d", d, unit: .day), y: .value("n", byDay[d]?.count ?? 0)).foregroundStyle(p.accent.gradient).cornerRadius(3)
                        }
                    }
                    .frame(height: 140)
                }

                chartCard(T("stats.ranking")) {
                    Chart {
                        ForEach(Array(ranking.prefix(8)), id: \.0) { r in
                            BarMark(x: .value("n", r.1), y: .value("s", r.0)).foregroundStyle(p.accent.gradient).cornerRadius(4)
                                .annotation(position: .trailing) { Text("\(r.1)").font(.tako(.caption2)) }
                        }
                    }
                    .frame(height: CGFloat(min(ranking.count, 8)) * 30 + 20)
                }

                chartCard(T("stats.weekday")) {
                    Chart {
                        ForEach(weekday, id: \.0) { w in
                            BarMark(x: .value("d", sym[w.0 - 1]), y: .value("n", w.1)).foregroundStyle(p.accent.gradient).cornerRadius(4)
                        }
                    }
                    .frame(height: 110)
                }

                chartCard(T("stats.hour")) {
                    Chart {
                        ForEach(hours, id: \.0) { h in
                            BarMark(x: .value("h", h.0), y: .value("n", h.1)).foregroundStyle(p.accent.gradient)
                        }
                    }
                    .frame(height: 110)
                }

                chartCard(T("stats.routes")) {
                    Chart {
                        ForEach(routes, id: \.0) { r in
                            SectorMark(angle: .value("n", r.1), innerRadius: .ratio(0.55), angularInset: 1.5)
                                .foregroundStyle(by: .value("r", Route.label(r.0)))
                                .cornerRadius(4)
                        }
                    }
                    .frame(height: 170)
                }

                heatmap(byDay)
            }
        }
    }

    private func chartCard<C: View>(_ title: String, @ViewBuilder _ c: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.tako(.subheadline, weight: .bold))
            c()
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard()
    }

    /// Calendrier façon « contributions » sur 16 semaines.
    private func heatmap(_ byDay: [Date: [Ingestion]]) -> some View {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let weeks = 16
        let start = cal.date(byAdding: .day, value: -(weeks * 7 - 1), to: today) ?? today
        let maxN = max(1, byDay.values.map(\.count).max() ?? 1)
        return chartCard(T("stats.heatmap")) {
            HStack(alignment: .top, spacing: 3) {
                ForEach(0..<weeks, id: \.self) { w in
                    VStack(spacing: 3) {
                        ForEach(0..<7, id: \.self) { d in
                            let day = cal.date(byAdding: .day, value: w * 7 + d, to: start) ?? start
                            let n = byDay[day]?.count ?? 0
                            RoundedRectangle(cornerRadius: 3, style: .continuous)
                                .fill(n == 0 ? p.secondary.opacity(0.14) : p.accent.opacity(0.25 + 0.75 * Double(n) / Double(maxN)))
                                .aspectRatio(1, contentMode: .fit)
                                .opacity(day > today ? 0 : 1)
                        }
                    }
                }
            }
        }
    }
}

// MARK: Tolérance

struct TolerancePanel: View {
    @EnvironmentObject private var journal: JournalStore
    @EnvironmentObject private var catalog: Catalog
    @Environment(\.palette) private var p

    var body: some View {
        let entries = journal.db.tolerance.sorted { $0.lastTakenDate > $1.lastTakenDate }
        VStack(alignment: .leading, spacing: 12) {
            Text(T("logs.toleranceHint")).font(.tako(.footnote)).foregroundStyle(p.secondary)
            // Lot 05 : limites du suivi de tolérance.
            Text(TL("Ces délais sont des repères généraux par substance, pas une mesure de ta tolérance réelle. Ils ne disent jamais qu’une dose plus forte est sûre : après une pause, reprends plus bas, pas plus haut.",
                    "These delays are general per-substance guides, not a measure of your actual tolerance. They never mean a higher dose is safe: after a break, restart lower, not higher."))
                .font(.tako(.caption)).foregroundStyle(p.secondary)
            if entries.isEmpty { EmptyStateView(icon: "hourglass", title: T("logs.noTolerance")) }
            ForEach(entries) { e in
                let last = ISO.dayDate(e.lastTakenDate) ?? Date()
                let elapsed = max(0, Calendar.current.dateComponents([.day], from: last, to: Calendar.current.startOfDay(for: Date())).day ?? 0)
                let remaining = max(0, e.resetDays - elapsed)
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(e.substanceName).font(.tako(.headline))
                        Spacer()
                        Text(remaining == 0 ? T("logs.tolReset") : T("logs.tolActive", ["n": "\(remaining)"]))
                            .font(.tako(.caption, weight: .bold)).foregroundStyle(remaining == 0 ? p.good : p.warn)
                    }
                    Text(T("logs.lastTaken", ["date": L10n.shared.dateString(last)])).font(.tako(.caption)).foregroundStyle(p.secondary)
                    ProgressBar(value: min(100, Double(elapsed) / Double(max(e.resetDays, 1)) * 100), color: remaining == 0 ? p.good : p.warn)
                    Stepper(value: Binding(get: { e.resetDays }, set: { journal.setResetDays(id: e.id, days: $0) }), in: 1...120) {
                        Text("\(e.resetDays) \(T("logs.resetDays"))").font(.tako(.footnote))
                    }
                }
                .padding(14).glassCard()
            }
        }
    }
}

// MARK: Timeline

struct TimelinePanel: View {
    @EnvironmentObject private var journal: JournalStore
    @EnvironmentObject private var catalog: Catalog
    @EnvironmentObject private var prefs: UserPrefs
    @Environment(\.palette) private var p
    @State private var day: Date?

    private struct Bar: Identifiable {
        var id: String
        var name: String
        var start: Date
        var end: Date
        var color: Color
    }

    private var bars: [Bar] {
        journal.allIngestions.map { ing in
            let s = catalog.find(name: ing.substanceName)
            let m = (s?.curve ?? .fallback).total
            return Bar(id: ing.id, name: prefs.displayName(ing.substanceName, substance: s), start: ing.ingestionTime, end: ing.ingestionTime.addingTimeInterval(m * 60),
                       color: prefs.color(for: ing, substance: s, fallback: Color(hex: "#a87c45")))
        }
    }

    var body: some View {
        let all = bars
        let cal = Calendar.current
        let days = Array(Set(all.map { cal.startOfDay(for: $0.start) })).sorted(by: >).prefix(30)
        let shown = day.map { d in all.filter { cal.isDate($0.start, inSameDayAs: d) } } ?? Array(all.filter { Date().timeIntervalSince($0.start) < 3 * 86400 })
        VStack(alignment: .leading, spacing: 12) {
            Text(T("timeline.subtitle")).font(.tako(.footnote)).foregroundStyle(p.secondary)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    TakoChip(text: T("timeline.allDays"), selected: day == nil) { day = nil }
                    ForEach(Array(days), id: \.self) { d in
                        TakoChip(text: L10n.shared.dateString(d, style: .dateTime.day().month(.abbreviated)), selected: day == d) { day = d }
                    }
                }
            }
            if shown.isEmpty {
                EmptyStateView(icon: "chart.bar.xaxis", title: T("timeline.empty"))
            } else {
                Chart(shown) { b in
                    BarMark(xStart: .value("s", b.start), xEnd: .value("e", b.end), y: .value("n", b.name), height: 16)
                        .foregroundStyle(b.color.gradient).cornerRadius(8)
                }
                .chartXAxis { AxisMarks(values: .automatic(desiredCount: 4)) }
                .frame(height: CGFloat(Set(shown.map(\.name)).count) * 36 + 40)
                .padding(14).glassCard()
                Text(T("timeline.barsHint")).font(.tako(.caption)).foregroundStyle(p.secondary)
            }
        }
    }
}
