import SwiftUI

// MARK: - TakoDay (51.2.1)
//
// Ton journal raconté en stories : hier, 7 jours, mois, 3 mois, année, depuis le début.
// Tout est calculé sur l'appareil à partir du journal ; rien n'est envoyé.

enum TakoDayPeriod: String, CaseIterable, Identifiable {
    case yesterday, week, month, quarter, year, all
    var id: String { rawValue }

    var title: String {
        switch self {
        case .yesterday: return TL("Hier", "Yesterday")
        case .week: return TL("7 jours", "7 days")
        case .month: return TL("Le mois", "Month")
        case .quarter: return TL("3 mois", "3 months")
        case .year: return TL("L'année", "Year")
        case .all: return TL("Depuis le début", "All time")
        }
    }
    var emoji: String {
        switch self {
        case .yesterday: return "🌙"
        case .week: return "📆"
        case .month: return "🗓️"
        case .quarter: return "🍂"
        case .year: return "🎆"
        case .all: return "🐙"
        }
    }
    var colors: [Color] {
        switch self {
        case .yesterday: return [Color(hex: "#3a2a6b"), Color(hex: "#c45a9a")]
        case .week: return [Color(hex: "#0353a4"), Color(hex: "#00b4d8")]
        case .month: return [Color(hex: "#a8693a"), Color(hex: "#f2b880")]
        case .quarter: return [Color(hex: "#8a3b12"), Color(hex: "#e9a03b")]
        case .year: return [Color(hex: "#1f4d1c"), Color(hex: "#7ee8b5")]
        case .all: return [Color(hex: "#2a0a4a"), Color(hex: "#ff00c8")]
        }
    }

    /// Intervalle couvert (nil = tout le journal).
    func range(now: Date = Date()) -> DateInterval? {
        let cal = Calendar.current
        let today = cal.startOfDay(for: now)
        switch self {
        case .yesterday: return DateInterval(start: cal.date(byAdding: .day, value: -1, to: today)!, end: today)
        case .week: return DateInterval(start: cal.date(byAdding: .day, value: -7, to: today)!, end: now)
        case .month: return DateInterval(start: cal.date(byAdding: .month, value: -1, to: today)!, end: now)
        case .quarter: return DateInterval(start: cal.date(byAdding: .month, value: -3, to: today)!, end: now)
        case .year: return DateInterval(start: cal.date(byAdding: .year, value: -1, to: today)!, end: now)
        case .all: return nil
        }
    }
}

/// Résumé calculé pour une période.
struct TakoDaySummary {
    struct Top: Identifiable { var id: String { name }; var name: String; var emoji: String; var count: Int; var color: Color }

    var period: TakoDayPeriod
    var sessions = 0
    var doses = 0
    var substances = 0
    var top: [Top] = []
    var hours = [Int](repeating: 0, count: 24)
    var weekdays = [Int](repeating: 0, count: 7)
    var daysInPeriod = 1
    var activeDays = 0
    var longestBreak = 0
    var nightDoses = 0
    var redoses = 0
    var firstDate: Date?

    var cleanDays: Int { max(0, daysInPeriod - activeDays) }
    var busiestHour: Int? { hours.max() ?? 0 > 0 ? hours.firstIndex(of: hours.max()!) : nil }
    var busiestWeekday: Int? { weekdays.max() ?? 0 > 0 ? weekdays.firstIndex(of: weekdays.max()!) : nil }

    @MainActor
    static func make(_ period: TakoDayPeriod, journal: JournalStore, catalog: Catalog, prefs: UserPrefs) -> TakoDaySummary {
        var s = TakoDaySummary(period: period)
        let cal = Calendar.current
        let range = period.range()
        let all = journal.db.experiences.flatMap { e in e.ingestions.map { (e.id, $0) } }
        let inRange = all.filter { range?.contains($0.1.ingestionTime) ?? true }
        s.doses = inRange.count
        s.sessions = Set(inRange.map(\.0)).count
        let first = all.map(\.1.ingestionTime).min()
        s.firstDate = first
        let start = range?.start ?? first ?? Date()
        let end = range?.end ?? Date()
        s.daysInPeriod = max(1, (cal.dateComponents([.day], from: cal.startOfDay(for: start), to: end).day ?? 0) + (period == .yesterday ? 0 : 1))
        if period == .yesterday { s.daysInPeriod = 1 }

        var counts: [String: Int] = [:]
        var days = Set<Date>()
        var lastBySub: [String: Date] = [:]
        for (_, i) in inRange.sorted(by: { $0.1.ingestionTime < $1.1.ingestionTime }) {
            counts[i.substanceName, default: 0] += 1
            let h = cal.component(.hour, from: i.ingestionTime)
            s.hours[h] += 1
            s.weekdays[(cal.component(.weekday, from: i.ingestionTime) + 5) % 7] += 1 // lundi = 0
            if h < 6 { s.nightDoses += 1 }
            days.insert(cal.startOfDay(for: i.ingestionTime))
            if let last = lastBySub[i.substanceName], i.ingestionTime.timeIntervalSince(last) < 4 * 3600 { s.redoses += 1 }
            lastBySub[i.substanceName] = i.ingestionTime
        }
        s.activeDays = days.count
        s.substances = counts.count
        s.top = counts.sorted { $0.value > $1.value }.prefix(5).map { name, n in
            let sub = catalog.find(name: name)
            return Top(name: prefs.displayName(name, substance: sub), emoji: prefs.emoji(for: sub, name: name), count: n,
                       color: sub.map { catalog.categoryColor($0.category) } ?? .white)
        }
        // Plus longue pause (jours sans prise) dans la période.
        let sortedDays = ([cal.startOfDay(for: start)] + days.sorted() + [cal.startOfDay(for: end)]).sorted()
        for (a, b) in zip(sortedDays, sortedDays.dropFirst()) {
            let gap = (cal.dateComponents([.day], from: a, to: b).day ?? 0) - 1
            s.longestBreak = max(s.longestBreak, gap)
        }
        return s
    }
}

// MARK: - Bulles (en haut du journal)

struct TakoDayRail: View {
    @EnvironmentObject private var journal: JournalStore
    @Environment(\.palette) private var p
    @AppStorage("takologs-takoday-seen") private var seenRaw = ""
    @State private var open: TakoDayPeriod?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("TakoDay").font(TakoFonts.heading(20))
                Text(TL("ton résumé en stories", "your recap as stories")).font(.tako(.caption)).foregroundStyle(p.secondary)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 14) {
                    ForEach(TakoDayPeriod.allCases) { period in
                        Button { open = period } label: { bubble(period) }
                            .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 4).padding(.horizontal, 2)
            }
        }
        .fullScreenCover(item: $open) { period in
            TakoDayPlayer(start: period)
        }
    }

    private func bubble(_ period: TakoDayPeriod) -> some View {
        let seen = seenRaw.split(separator: ",").contains(Substring(period.rawValue + Self.stamp))
        return VStack(spacing: 6) {
            ZStack {
                Circle()
                    .stroke(seen ? AnyShapeStyle(p.secondary.opacity(0.4)) : AnyShapeStyle(AngularGradient(colors: period.colors + [period.colors[0]], center: .center)), lineWidth: 3)
                    .frame(width: 66, height: 66)
                Circle().fill(LinearGradient(colors: period.colors, startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 56, height: 56)
                Text(period.emoji).font(.system(size: 26))
            }
            Text(period.title).font(.tako(.caption2, weight: .semibold)).lineLimit(1)
        }
        .frame(width: 74)
        .accessibilityLabel("TakoDay " + period.title)
    }

    /// Une story est « vue » pour la journée en cours.
    static var stamp: String { "@" + String(Int(Calendar.current.startOfDay(for: Date()).timeIntervalSince1970)) }
}

// MARK: - Lecteur de stories

struct TakoDayPlayer: View {
    let start: TakoDayPeriod
    @EnvironmentObject private var journal: JournalStore
    @EnvironmentObject private var catalog: Catalog
    @EnvironmentObject private var prefs: UserPrefs
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("takologs-takoday-seen") private var seenRaw = ""

    @State private var period: TakoDayPeriod = .yesterday
    @State private var summary: TakoDaySummary?
    @State private var index = 0
    @State private var progress: Double = 0
    @State private var paused = false
    @State private var forward = true
    @State private var drag: CGFloat = 0

    private let slideDuration: Double = 5.5
    private let tick = Timer.publish(every: 0.05, on: .main, in: .common).autoconnect()

    private var slides: [Slide] {
        guard let s = summary else { return [] }
        if s.doses == 0 { return [.intro, .empty, .outro] }
        var out: [Slide] = [.intro, .totals, .top]
        if s.busiestHour != nil { out.append(.rhythm) }
        out.append(.breaks)
        if s.nightDoses > 0 || s.redoses > 0 { out.append(.care) }
        out.append(.outro)
        return out
    }

    enum Slide: Hashable { case intro, totals, top, rhythm, breaks, care, empty, outro }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                StoryBackground(colors: period.colors, seed: index, animated: !reduceMotion)
                    .ignoresSafeArea()

                if let s = summary, slides.indices.contains(index) {
                    slideView(slides[index], s)
                        .id("\(period.rawValue)-\(index)")
                        .transition(.asymmetric(
                            insertion: .move(edge: forward ? .trailing : .leading).combined(with: .opacity).combined(with: .scale(scale: 0.94)),
                            removal: .move(edge: forward ? .leading : .trailing).combined(with: .opacity)))
                        .padding(.horizontal, 28)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }

                // Zones de tap : gauche = précédent, droite = suivant ; appui long = pause.
                HStack(spacing: 0) {
                    Color.clear.contentShape(Rectangle()).frame(width: geo.size.width * 0.33).onTapGesture { previous() }
                    Color.clear.contentShape(Rectangle()).onTapGesture { next() }
                }
                .simultaneousGesture(LongPressGesture(minimumDuration: 0.25).onChanged { _ in paused = true }.onEnded { _ in paused = false })

                VStack(spacing: 10) {
                    HStack(spacing: 4) {
                        ForEach(slides.indices, id: \.self) { i in
                            GeometryReader { g in
                                Capsule().fill(.white.opacity(0.3))
                                    .overlay(alignment: .leading) {
                                        Capsule().fill(.white).frame(width: g.size.width * (i < index ? 1 : (i == index ? progress : 0)))
                                    }
                            }
                            .frame(height: 3)
                        }
                    }
                    HStack {
                        Text("\(period.emoji) TakoDay · \(period.title)").font(.tako(.subheadline, weight: .bold))
                        Spacer()
                        Button { dismiss() } label: { Image(systemName: "xmark").font(.headline).padding(8) }
                            .accessibilityLabel(TL("Fermer", "Close"))
                    }
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(TakoDayPeriod.allCases) { pr in
                                Button { switchTo(pr) } label: {
                                    Text(pr.title).font(.tako(.caption, weight: .semibold))
                                        .padding(.horizontal, 10).padding(.vertical, 5)
                                        .background(Capsule().fill(.white.opacity(pr == period ? 0.35 : 0.12)))
                                }
                            }
                        }
                    }
                    Spacer()
                }
                .padding(.horizontal, 14).padding(.top, 8)
                .foregroundStyle(.white)
            }
            .offset(y: max(0, drag))
            .scaleEffect(1 - min(max(drag, 0), 300) / 1500)
            .gesture(DragGesture().onChanged { drag = $0.translation.height }.onEnded { v in
                if v.translation.height > 120 { dismiss() } else { withAnimation(.spring) { drag = 0 } }
            })
        }
        .preferredColorScheme(.dark)
        .statusBarHidden()
        .onAppear { switchTo(start) }
        .onReceive(tick) { _ in
            guard !paused, summary != nil else { return }
            progress += 0.05 / slideDuration
            if progress >= 1 { next() }
        }
    }

    // MARK: Navigation

    private func switchTo(_ p: TakoDayPeriod) {
        withAnimation(.smooth(duration: 0.45)) {
            period = p
            summary = TakoDaySummary.make(p, journal: journal, catalog: catalog, prefs: prefs)
            index = 0
            progress = 0
        }
        let key = p.rawValue + TakoDayRail.stamp
        var seen = seenRaw.split(separator: ",").map(String.init).filter { $0.hasSuffix(TakoDayRail.stamp) }
        if !seen.contains(key) { seen.append(key) }
        seenRaw = seen.joined(separator: ",")
    }

    private func next() {
        if index + 1 < slides.count {
            forward = true
            withAnimation(.spring(response: 0.55, dampingFraction: 0.86)) { index += 1; progress = 0 }
        } else if let i = TakoDayPeriod.allCases.firstIndex(of: period), i + 1 < TakoDayPeriod.allCases.count {
            forward = true
            switchTo(TakoDayPeriod.allCases[i + 1])
        } else {
            dismiss()
        }
    }

    private func previous() {
        forward = false
        withAnimation(.spring(response: 0.55, dampingFraction: 0.86)) {
            if index > 0 { index -= 1 }
            progress = 0
        }
    }

    // MARK: Slides

    @ViewBuilder
    private func slideView(_ slide: Slide, _ s: TakoDaySummary) -> some View {
        switch slide {
        case .intro:
            VStack(spacing: 18) {
                Text(period.emoji).font(.system(size: 90))
                Text(introTitle).font(TakoFonts.heading(40)).multilineTextAlignment(.center)
                Text(rangeText(s)).font(.tako(.headline)).opacity(0.8)
            }
        case .totals:
            VStack(spacing: 22) {
                Text(TL("En chiffres", "By the numbers")).font(.tako(.headline)).opacity(0.8)
                BigStat(value: s.sessions, label: TL("sessions", "sessions"))
                HStack(spacing: 30) {
                    BigStat(value: s.doses, label: TL("prises", "doses"), small: true)
                    BigStat(value: s.substances, label: TL("substances", "substances"), small: true)
                }
                if s.daysInPeriod > 1 {
                    Text(TL("Actif \(s.activeDays) jour(s) sur \(s.daysInPeriod)", "Active \(s.activeDays) of \(s.daysInPeriod) days")).font(.tako(.subheadline)).opacity(0.85)
                }
            }
        case .top:
            VStack(alignment: .leading, spacing: 16) {
                Text(TL("Ton podium", "Your top")).font(TakoFonts.heading(34))
                let maxC = Double(s.top.first?.count ?? 1)
                ForEach(Array(s.top.enumerated()), id: \.element.id) { i, t in
                    AnimatedBar(rank: i + 1, emoji: t.emoji, name: t.name, count: t.count, fraction: Double(t.count) / maxC, color: t.color, delay: Double(i) * 0.15)
                }
            }
        case .rhythm:
            VStack(spacing: 18) {
                Text(TL("Ton rythme", "Your rhythm")).font(TakoFonts.heading(34))
                HourDial(hours: s.hours)
                    .frame(width: 230, height: 230)
                if let h = s.busiestHour {
                    Text(TL("Le plus souvent vers \(h) h", "Most often around \(h):00")).font(.tako(.headline))
                }
                if let d = s.busiestWeekday, s.daysInPeriod >= 7 {
                    Text(TL("Jour le plus chargé : ", "Busiest day: ") + Calendar.current.weekdaySymbols[(d + 1) % 7].capitalized)
                        .font(.tako(.subheadline)).opacity(0.85)
                }
            }
        case .breaks:
            VStack(spacing: 18) {
                Text("🌿").font(.system(size: 70))
                if s.daysInPeriod > 1 {
                    BigStat(value: s.cleanDays, label: TL("jours sans prise", "days without use"))
                    Text(TL("Plus longue pause : \(s.longestBreak) jour(s)", "Longest break: \(s.longestBreak) day(s)")).font(.tako(.headline))
                } else {
                    Text(TL("Une journée à la fois.", "One day at a time.")).font(TakoFonts.heading(30))
                }
                Text(TL("Les pauses font baisser la tolérance et les risques.", "Breaks lower tolerance and risk.")).font(.tako(.subheadline)).opacity(0.85).multilineTextAlignment(.center)
            }
        case .care:
            VStack(alignment: .leading, spacing: 16) {
                Text(TL("Prends soin de toi", "Look after yourself")).font(TakoFonts.heading(32))
                if s.redoses > 0 {
                    careLine("arrow.triangle.2.circlepath", TL("\(s.redoses) redose(s) en moins de 4 h. Attendre le pic avant de reprendre évite les surdoses.", "\(s.redoses) redose(s) within 4 h. Waiting for the peak before redosing prevents overdoses."))
                }
                if s.nightDoses > 0 {
                    careLine("moon.zzz.fill", TL("\(s.nightDoses) prise(s) entre minuit et 6 h. Le manque de sommeil amplifie la descente.", "\(s.nightDoses) dose(s) between midnight and 6 am. Lack of sleep makes the comedown worse."))
                }
                careLine("drop.fill", TL("Pense à boire de l'eau, manger et ne pas consommer seul·e.", "Remember water, food and not using alone."))
            }
        case .empty:
            VStack(spacing: 18) {
                Text("🕊️").font(.system(size: 90))
                Text(TL("Aucune prise", "No doses")).font(TakoFonts.heading(38))
                Text(TL("Rien dans ton journal pour cette période. Une belle pause !", "Nothing in your journal for this period. A nice break!"))
                    .font(.tako(.headline)).multilineTextAlignment(.center).opacity(0.85)
            }
        case .outro:
            VStack(spacing: 18) {
                Image("TabLogo").resizable().renderingMode(.template).scaledToFit().frame(width: 90)
                Text(TL("À bientôt", "See you soon")).font(TakoFonts.heading(38))
                Text(TL("Ton journal reste privé, sur ton appareil.", "Your journal stays private, on your device.")).font(.tako(.subheadline)).opacity(0.85)
                if let i = TakoDayPeriod.allCases.firstIndex(of: period), i + 1 < TakoDayPeriod.allCases.count {
                    Text(TL("Suivant : ", "Next: ") + TakoDayPeriod.allCases[i + 1].title + " →").font(.tako(.footnote, weight: .bold)).opacity(0.7)
                }
            }
        }
    }

    private var introTitle: String {
        switch period {
        case .yesterday: return TL("Ta journée d'hier", "Your yesterday")
        case .week: return TL("Ta semaine", "Your week")
        case .month: return TL("Ton mois", "Your month")
        case .quarter: return TL("Tes 3 derniers mois", "Your last 3 months")
        case .year: return TL("Ton année", "Your year")
        case .all: return TL("Ton histoire TakoLogs", "Your TakoLogs story")
        }
    }

    private func rangeText(_ s: TakoDaySummary) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: L10n.shared.lang == .en ? "en" : "fr")
        f.setLocalizedDateFormatFromTemplate("d MMM yyyy")
        if let r = period.range() {
            return period == .yesterday ? f.string(from: r.start) : f.string(from: r.start) + " – " + f.string(from: r.end)
        }
        return s.firstDate.map { TL("Depuis le ", "Since ") + f.string(from: $0) } ?? ""
    }

    private func careLine(_ icon: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon).font(.title3).frame(width: 30)
            Text(text).font(.tako(.body))
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(.white.opacity(0.14)))
    }
}

// MARK: - Briques animées

private struct StoryBackground: View {
    let colors: [Color]
    let seed: Int
    let animated: Bool
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !animated)) { tl in
            let t = animated ? tl.date.timeIntervalSinceReferenceDate : 0
            Canvas { ctx, size in
                ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(Gradient(colors: colors), startPoint: .zero, endPoint: CGPoint(x: size.width, y: size.height)))
                ctx.addFilter(.blur(radius: 60))
                for i in 0..<4 {
                    let k = Double(i + seed)
                    let x = size.width * (0.5 + 0.4 * sin(t * 0.25 + k * 1.7))
                    let y = size.height * (0.5 + 0.4 * cos(t * 0.2 + k * 2.3))
                    let r = size.width * 0.45
                    ctx.fill(Path(ellipseIn: CGRect(x: x - r / 2, y: y - r / 2, width: r, height: r)),
                             with: .color((i % 2 == 0 ? colors.last! : colors.first!).opacity(0.55)))
                }
            }
        }
    }
}

private struct BigStat: View {
    let value: Int
    let label: String
    var small = false
    @State private var shown = 0.0
    var body: some View {
        VStack(spacing: 2) {
            Text("\(Int(shown))")
                .font(TakoFonts.heading(small ? 48 : 92))
                .contentTransition(.numericText(value: shown))
            Text(label).font(.tako(small ? .subheadline : .title3, weight: .semibold)).opacity(0.85)
        }
        .onAppear { withAnimation(.easeOut(duration: 1.1)) { shown = Double(value) } }
    }
}

private struct AnimatedBar: View {
    let rank: Int
    let emoji: String
    let name: String
    let count: Int
    let fraction: Double
    let color: Color
    let delay: Double
    @State private var grow = false
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("\(rank). \(emoji) \(name)").font(.tako(.headline)).lineLimit(1)
                Spacer()
                Text("\(count)×").font(.tako(.headline))
            }
            GeometryReader { g in
                Capsule().fill(.white.opacity(0.15))
                    .overlay(alignment: .leading) {
                        Capsule().fill(LinearGradient(colors: [.white, color], startPoint: .leading, endPoint: .trailing))
                            .frame(width: grow ? g.size.width * max(0.06, fraction) : 0)
                    }
            }
            .frame(height: 12)
        }
        .opacity(grow ? 1 : 0)
        .offset(y: grow ? 0 : 20)
        .onAppear { withAnimation(.spring(response: 0.7, dampingFraction: 0.8).delay(delay)) { grow = true } }
    }
}

/// Cadran 24 h : un rayon par heure, longueur = nombre de prises.
private struct HourDial: View {
    let hours: [Int]
    @State private var t: CGFloat = 0
    var body: some View {
        Canvas { ctx, size in
            let c = CGPoint(x: size.width / 2, y: size.height / 2)
            let inner = size.width * 0.18, outer = size.width * 0.48
            let m = CGFloat(hours.max() ?? 1)
            ctx.stroke(Path(ellipseIn: CGRect(x: c.x - inner, y: c.y - inner, width: inner * 2, height: inner * 2)), with: .color(.white.opacity(0.4)), lineWidth: 1)
            for h in 0..<24 {
                let a = CGFloat(h) / 24 * 2 * .pi - .pi / 2
                let len = (outer - inner) * (m > 0 ? CGFloat(hours[h]) / m : 0) * t
                var p = Path()
                p.move(to: CGPoint(x: c.x + inner * cos(a), y: c.y + inner * sin(a)))
                p.addLine(to: CGPoint(x: c.x + (inner + max(2, len)) * cos(a), y: c.y + (inner + max(2, len)) * sin(a)))
                ctx.stroke(p, with: .color(.white.opacity(hours[h] > 0 ? 0.95 : 0.25)), style: StrokeStyle(lineWidth: 7, lineCap: .round))
            }
            for (h, label) in [(0, "0h"), (6, "6h"), (12, "12h"), (18, "18h")] {
                let a = CGFloat(h) / 24 * 2 * .pi - .pi / 2
                ctx.draw(Text(label).font(.caption2).foregroundColor(.white.opacity(0.7)),
                         at: CGPoint(x: c.x + inner * 0.62 * cos(a), y: c.y + inner * 0.62 * sin(a)))
            }
        }
        .onAppear { withAnimation(.spring(response: 1.1, dampingFraction: 0.75)) { t = 1 } }
    }
}

/// Entrée depuis le menu Plus : ouvre directement le lecteur.
struct TakoDayView: View {
    @Environment(\.palette) private var p
    @State private var open: TakoDayPeriod?
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                SectionHeader(kicker: TL("Journal", "Journal"), title: "TakoDay",
                              subtitle: TL("Ton résumé en stories animées. Touche à droite pour avancer, à gauche pour revenir, appuie longuement pour mettre en pause, glisse vers le bas pour fermer.",
                                           "Your recap as animated stories. Tap right to advance, left to go back, hold to pause, swipe down to close."),
                              icon: "play.rectangle.on.rectangle.fill")
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 12)], spacing: 12) {
                    ForEach(TakoDayPeriod.allCases) { pr in
                        Button { open = pr } label: {
                            VStack(alignment: .leading, spacing: 10) {
                                Text(pr.emoji).font(.system(size: 40))
                                Text(pr.title).font(.tako(.headline))
                            }
                            .foregroundStyle(.white)
                            .padding(18)
                            .frame(maxWidth: .infinity, minHeight: 130, alignment: .bottomLeading)
                            .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(LinearGradient(colors: pr.colors, startPoint: .topLeading, endPoint: .bottomTrailing)))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(16).padding(.bottom, 90)
        }
        .takoScreen()
        .fullScreenCover(item: $open) { TakoDayPlayer(start: $0) }
    }
}
