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
                VStack(alignment: .leading, spacing: 14) {
                    switch tab {
                    case 0:
                        TakoDayRail()
                        LogsSharedSessions()
                        JournalList(search: $search)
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

struct ExperienceRow: View, Equatable {
    let row: SessionRowModel
    @Environment(\.palette) private var p

    nonisolated static func == (a: ExperienceRow, b: ExperienceRow) -> Bool { a.row == b.row }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                if row.favorite { Image(systemName: "star.fill").font(.tako(.caption)).foregroundStyle(p.warn) }
                Text(row.title).font(.tako(.headline)).lineLimit(1)
                Spacer()
                if !row.stars.isEmpty { Text(row.stars).font(.tako(.caption)).foregroundStyle(p.warn) }
            }
            HStack(spacing: 6) {
                Text(row.date).lineLimit(1)
                if !row.location.isEmpty { Label(row.location, systemImage: "mappin").lineLimit(1) }
            }
            .font(.tako(.caption)).foregroundStyle(p.secondary)
            // Lot 03 : courbe de la session directement dans la liste.
            if let c = row.curve {
                RowCurveView(curve: c).frame(height: 44).allowsHitTesting(false).accessibilityHidden(true)
            }
            // Lot 03 : dose cumulée enregistrée par substance.
            if !row.totals.isEmpty {
                Text(row.totals).font(.tako(.footnote, weight: .semibold)).lineLimit(2).foregroundStyle(p.foreground.opacity(0.85))
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassRow(radius: 22)
    }
}

/// Chiffres et activité en haut de la liste (recalculés seulement quand le journal change).
private struct JournalHeader: View, Equatable {
    var entries: Int, unique: Int, sessions: Int
    var activity: [Int]          // 14 jours, du plus récent au plus ancien
    @Environment(\.palette) private var p

    nonisolated static func == (a: JournalHeader, b: JournalHeader) -> Bool {
        a.entries == b.entries && a.unique == b.unique && a.sessions == b.sessions && a.activity == b.activity
    }

    var body: some View {
        HStack(spacing: 10) {
            StatTile(value: "\(entries)", label: T("logs.entries"), icon: "pills.fill")
            StatTile(value: "\(unique)", label: T("logs.unique"), icon: "flask.fill")
            StatTile(value: "\(sessions)", label: T("logs.experiences"), icon: "book.closed.fill")
        }
        if activity.contains(where: { $0 > 0 }) {
            let today = Calendar.current.startOfDay(for: Date())
            VStack(alignment: .leading, spacing: 6) {
                Text(T("logs.activity14")).font(.tako(.footnote, weight: .bold)).foregroundStyle(p.secondary)
                Chart(Array(activity.enumerated()), id: \.offset) { i, n in
                    BarMark(x: .value("d", Calendar.current.date(byAdding: .day, value: -i, to: today) ?? today, unit: .day), y: .value("n", n))
                        .foregroundStyle(p.accent.gradient).cornerRadius(4)
                }
                .frame(height: 90)
                .chartYAxis(.hidden)
            }
            .padding(14).glassCard()
        }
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
    @State private var loaded = false
    @State private var uniqueCount = 0
    @State private var activity: [Int] = []
    @State private var summaryRevision = -1
    // Lot 03 : filtres
    @State private var onlyFavorites = false
    @State private var period = 0          // jours ; 0 = tout
    @State private var substanceFilter = ""
    @State private var minHours = 0.0      // durée minimale de la session (h)
    @State private var substanceNames: [String] = []

    /// Filtre recalculé seulement quand le journal, la recherche ou les filtres changent (pas à chaque rendu),
    /// et hors du fil d'affichage : la saisie et le défilement ne s'arrêtent plus.
    private func refilter() async {
        if summaryRevision != journal.revision { summarize() }
        let q = SessionSearch.Query(text: search, favorites: onlyFavorites, days: period, substance: substanceFilter, minHours: minHours)
        let all = journal.experiences
        guard q != SessionSearch.Query() else { list = all; loaded = true; return }
        if !search.isEmpty {
            try? await Task.sleep(for: .milliseconds(150))
            if Task.isCancelled { return }
        }
        let names = Dictionary(uniqueKeysWithValues: substanceNames.map { ($0, prefs.displayName($0, substance: catalog.find(name: $0))) })
        let found = await SessionSearch.shared.run(q, in: all, names: names, catalog: catalog)
        if Task.isCancelled { return }
        list = found
        loaded = true
    }

    private func summarize() {
        summaryRevision = journal.revision
        let names = Set(journal.allIngestions.map(\.substanceName))
        substanceNames = names.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
        uniqueCount = Set(names.map { $0.lowercased() }).count
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        var days = [Int](repeating: 0, count: 14)
        for i in journal.recentIngestions(since: today.addingTimeInterval(-15 * 86400)) {
            let n = cal.dateComponents([.day], from: cal.startOfDay(for: i.ingestionTime), to: today).day ?? -1
            if days.indices.contains(n) { days[n] += 1 }
        }
        activity = days
    }

    var body: some View {
        LazyVStack(alignment: .leading, spacing: 14) {
            JournalHeader(entries: journal.allIngestions.count, unique: uniqueCount, sessions: journal.experiences.count, activity: activity).equatable()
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

            if loaded && list.isEmpty {
                EmptyStateView(icon: "book.closed", title: T("logs.empty"))
                Button { add.requestAdd() } label: { Text(T("logs.createFirst")).frame(maxWidth: .infinity) }.buttonStyle(.glassProminent)
            }
            // Toutes les sessions : la pile « lazy » ne crée que les lignes visibles.
            ForEach(list) { e in
                NavigationLink(value: e.id) {
                    ExperienceRow(row: SessionRows.row(e, catalog: catalog, prefs: prefs, accent: p.accent)).equatable()
                }
                .buttonStyle(.plain)
                .takoScrollFade()
                .contextMenu {
                    Button { toggleFavorite(e) } label: {
                        Label(e.favorite ? TL("Retirer des favoris", "Remove from favorites") : TL("Ajouter aux favoris", "Add to favorites"),
                              systemImage: e.favorite ? "star.slash" : "star")
                    }
                    Button(role: .destructive) { withAnimation { journal.deleteExperience(id: e.id) } } label: { Label(T("common.delete"), systemImage: "trash") }
                }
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

                // 51.4 : tendances (plus / moins utilisées, jours sans, évolution).
                StatsTrendsCard(all: journal.allIngestions, span: span)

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
        LazyVStack(alignment: .leading, spacing: 12) {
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

    @State private var days: [Date] = []
    @State private var shown: [Bar] = []

    /// Passe 12 : seules les prises du jour choisi (ou des 3 derniers jours) deviennent des barres,
    /// au lieu de tout le journal à chaque rendu.
    private func compute() {
        let cal = Calendar.current
        var seen = Set<Date>(), recentDays: [Date] = []
        for i in journal.allIngestions.reversed() {
            let d = cal.startOfDay(for: i.ingestionTime)
            if seen.insert(d).inserted { recentDays.append(d); if recentDays.count == 30 { break } }
        }
        days = recentDays
        let picked: [Ingestion]
        if let day { picked = journal.recentIngestions(since: day).prefix { cal.isDate($0.ingestionTime, inSameDayAs: day) } }
        else { picked = Array(journal.recentIngestions(since: Date().addingTimeInterval(-3 * 86400))) }
        shown = picked.map { ing in
            let s = catalog.find(name: ing.substanceName)
            let m = ing.curveParams(s).total
            return Bar(id: ing.id, name: prefs.displayName(ing.substanceName, substance: s), start: ing.ingestionTime, end: ing.ingestionTime.addingTimeInterval(m * 60),
                       color: prefs.color(for: ing, substance: s, fallback: Color(hex: "#a87c45")))
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(T("timeline.subtitle")).font(.tako(.footnote)).foregroundStyle(p.secondary)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    TakoChip(text: T("timeline.allDays"), selected: day == nil) { day = nil }
                    ForEach(days, id: \.self) { d in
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
        .task(id: "\(journal.revision)|\(day?.timeIntervalSince1970 ?? 0)|\(prefs.version)|\(catalog.version)") { compute() }
    }
}


// MARK: - 51.5 : sessions partagées directement dans les logs

/// Avant, les sessions à plusieurs n'étaient accessibles que dans Plus › Communauté.
struct LogsSharedSessions: View {
    @ObservedObject private var store = CommunityStore.shared
    @EnvironmentObject private var router: Router
    @Environment(\.palette) private var p
    @AppStorage("takologs-logs-shared-open") private var open = true

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Button { withAnimation(.smooth) { open.toggle() } } label: {
                    HStack(spacing: 6) {
                        Label(TL("Sessions partagées", "Shared sessions"), systemImage: "person.2.fill").font(.tako(.headline))
                        if !store.sessions.isEmpty {
                            Text("\(store.sessions.count)").font(.tako(.caption, weight: .bold)).padding(.horizontal, 7).padding(.vertical, 2)
                                .background(p.accent.opacity(0.2), in: Capsule())
                        }
                        Image(systemName: open ? "chevron.up" : "chevron.down").font(.tako(.caption, weight: .bold)).foregroundStyle(p.secondary)
                    }
                }
                .buttonStyle(.plain)
                Spacer()
                Button { router.logsPath.append(AppPage.community) } label: {
                    Label(store.isSignedIn ? TL("Rejoindre / créer", "Join / create") : TL("Se connecter", "Sign in"), systemImage: "plus")
                        .font(.tako(.caption, weight: .bold))
                }
                .buttonStyle(.glass)
            }
            if open {
                if !store.isSignedIn {
                    Text(TL("Connecte-toi pour suivre une session à plusieurs avec tes proches.", "Sign in to follow a session together with friends."))
                        .font(.tako(.footnote)).foregroundStyle(p.secondary)
                } else if store.sessions.isEmpty {
                    Text(TL("Aucune session partagée. Ouvre une session puis touche l’icône à deux personnes, ou rejoins celle d’un proche avec son code.",
                            "No shared session. Open a session and tap the two-people icon, or join a friend’s with their code."))
                        .font(.tako(.footnote)).foregroundStyle(p.secondary)
                } else {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(store.sessions) { s in
                                Button { router.logsPath.append(AppPage.sharedSession(s.code)) } label: {
                                    VStack(alignment: .leading, spacing: 4) {
                                        HStack(spacing: 6) {
                                            Image(systemName: s.owner ? "star.circle.fill" : "person.2.circle.fill").foregroundStyle(p.accent)
                                            if s.active { Circle().fill(.green).frame(width: 7, height: 7) }
                                        }
                                        Text(s.title.isEmpty ? s.code : s.title).font(.tako(.subheadline, weight: .bold)).lineLimit(1)
                                        Text(s.members.isEmpty ? s.code : s.members.joined(separator: ", "))
                                            .font(.tako(.caption)).foregroundStyle(p.secondary).lineLimit(1)
                                    }
                                    .frame(width: 170, alignment: .leading)
                                    .padding(12).glassCard(radius: 20, interactive: true)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .scrollClipDisabled()
                }
            }
        }
        .task { if store.isSignedIn { try? await store.refresh() } }
    }
}
