import SwiftUI
import Charts

// MARK: - Lot 10 : Sevrage et objectifs (données locales, privées)

struct SevrageGoal: Codable, Identifiable, Hashable {
    enum Kind: String, Codable, CaseIterable { case stop, reduce, pause }
    var id: String = UUID().uuidString
    var substance: String
    var kind: Kind = .stop
    var start: Date = Date()
    /// Objectif en jours (arrêt / pause) ; 0 = sans échéance.
    var targetDays: Int = 30
    /// Pour « réduire » : nombre maximal de jours de consommation par semaine.
    var maxDaysPerWeek: Int = 2
    var why: String = ""
    var active = true
}

struct SevrageEntry: Codable, Identifiable, Hashable {
    var id: String = UUID().uuidString
    var date: Date = Date()
    var goalId: String
    var craving: Int = 0          // 0…10
    var mood: Int = 3             // 1…5
    var used = false
    var note: String = ""
}

@MainActor
final class SevrageStore: ObservableObject {
    static let shared = SevrageStore()
    @Published var goals: [SevrageGoal] = [] { didSet { save() } }
    @Published var entries: [SevrageEntry] = [] { didSet { save() } }

    private struct File: Codable { var goals: [SevrageGoal]; var entries: [SevrageEntry] }
    private var url: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("sevrage.json")
    }

    init() {
        if let d = try? Data(contentsOf: url), let f = try? JSONDecoder().decode(File.self, from: d) {
            goals = f.goals; entries = f.entries
        }
    }

    private func save() {
        if let d = try? JSONEncoder().encode(File(goals: goals, entries: entries)) {
            try? d.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        }
    }

    func entries(for g: SevrageGoal) -> [SevrageEntry] { entries.filter { $0.goalId == g.id }.sorted { $0.date < $1.date } }

    /// Jours depuis la dernière consommation notée (ou depuis le début de l'objectif).
    func streak(_ g: SevrageGoal, journal: JournalStore, now: Date = Date()) -> Int {
        let lastJournal = journal.allIngestions.filter { $0.substanceName.lowercased() == g.substance.lowercased() && $0.ingestionTime >= g.start }
            .map(\.ingestionTime).max()
        let lastEntry = entries(for: g).filter(\.used).map(\.date).max()
        let last = [lastJournal, lastEntry, g.start].compactMap { $0 }.max() ?? g.start
        return max(0, Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: last), to: Calendar.current.startOfDay(for: now)).day ?? 0)
    }

    func usedDaysThisWeek(_ g: SevrageGoal, journal: JournalStore) -> Int {
        let from = Calendar.current.date(byAdding: .day, value: -6, to: Calendar.current.startOfDay(for: Date())) ?? Date()
        let days = journal.allIngestions.filter { $0.substanceName.lowercased() == g.substance.lowercased() && $0.ingestionTime >= from }
            .map { Calendar.current.startOfDay(for: $0.ingestionTime) }
            + entries(for: g).filter { $0.used && $0.date >= from }.map { Calendar.current.startOfDay(for: $0.date) }
        return Set(days).count
    }
}

struct SevrageView: View {
    @ObservedObject private var store = SevrageStore.shared
    @EnvironmentObject private var journal: JournalStore
    @Environment(\.palette) private var p
    @State private var editing: SevrageGoal?
    @State private var logging: SevrageGoal?

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 14) {
                SectionHeader(kicker: TL("Accompagnement", "Support"), title: TL("Sevrage et objectifs", "Quitting & goals"),
                              subtitle: TL("Arrêter, faire une pause ou réduire, à ton rythme et sans jugement.", "Stop, take a break or cut down, at your pace and without judgement."),
                              icon: "leaf.arrow.triangle.circlepath")
                RiskBanner(kind: .caution, title: TL("Certains sevrages demandent un médecin", "Some withdrawals need a doctor"),
                           message: TL("Arrêter brutalement l’alcool, les benzodiazépines, le GHB/GBL ou les opioïdes après un usage régulier peut être dangereux (convulsions, malaises). Parles-en à un médecin ou à un CSAPA avant.",
                                       "Stopping alcohol, benzodiazepines, GHB/GBL or opioids abruptly after regular use can be dangerous (seizures, collapse). Talk to a doctor or an addiction service first."))
                Button { editing = SevrageGoal(substance: ""); Trophies.shared.event(.sevrageGoal) } label: { Label(TL("Nouvel objectif", "New goal"), systemImage: "plus").frame(maxWidth: .infinity) }
                    .buttonStyle(.glassProminent)
                if store.goals.isEmpty {
                    EmptyStateView(icon: "flag.checkered", title: TL("Aucun objectif pour l’instant", "No goal yet"),
                                   message: TL("Choisis une substance et ce que tu veux changer. Tu pourras noter chaque jour tes envies et ton humeur.",
                                               "Pick a substance and what you want to change. You can log cravings and mood each day."))
                }
                ForEach(store.goals) { g in goalCard(g) }
                resources
            }
            .padding(16).padding(.bottom, 90)
        }
        .takoScreen()
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $editing) { GoalEditSheet(goal: $0) }
        .sheet(item: $logging) { DailyEntrySheet(goal: $0) }
    }

    private func goalCard(_ g: SevrageGoal) -> some View {
        let streak = store.streak(g, journal: journal)
        let list = store.entries(for: g)
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(g.substance).font(.tako(.title3, weight: .bold))
                Text(kindLabel(g.kind)).font(.tako(.caption, weight: .bold))
                    .padding(.horizontal, 8).padding(.vertical, 3).glassEffect(.regular.tint(p.accent.opacity(0.3)), in: Capsule())
                Spacer()
                Button { editing = g } label: { Image(systemName: "pencil.circle.fill").font(.tako(.title3)) }.buttonStyle(.plain)
            }
            if g.kind == .reduce {
                let used = store.usedDaysThisWeek(g, journal: journal)
                Text(TL("\(used) jour(s) de consommation sur 7 · objectif ≤ \(g.maxDaysPerWeek)", "\(used) day(s) of use out of 7 · goal ≤ \(g.maxDaysPerWeek)"))
                    .font(.tako(.subheadline, weight: .semibold)).foregroundStyle(used <= g.maxDaysPerWeek ? p.good : p.warn)
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("\(streak)").font(.tako(size: 40, weight: .bold, heading: true)).foregroundStyle(p.accent)
                    Text(TL("jour(s) sans", "day(s) without")).font(.tako(.subheadline))
                }
                if g.targetDays > 0 {
                    ProgressView(value: min(Double(streak) / Double(g.targetDays), 1)) {
                        Text(TL("Objectif : \(g.targetDays) jours", "Goal: \(g.targetDays) days")).font(.tako(.caption))
                    }
                    .tint(p.accent)
                }
            }
            if !g.why.isEmpty { Text("« \(g.why) »").font(.tako(.footnote)).italic().foregroundStyle(p.secondary) }
            if list.count > 1 {
                Chart(list.suffix(30)) { e in
                    LineMark(x: .value("d", e.date, unit: .day), y: .value(TL("envie", "craving"), e.craving)).foregroundStyle(p.warn)
                    PointMark(x: .value("d", e.date, unit: .day), y: .value(TL("envie", "craving"), e.craving)).foregroundStyle(e.used ? p.danger : p.warn)
                }
                .chartYScale(domain: 0...10)
                .frame(height: 100)
                Text(TL("Envie (0–10) · point rouge = jour de consommation", "Craving (0–10) · red dot = day of use")).font(.tako(.caption2)).foregroundStyle(p.secondary)
            }
            if let last = list.last {
                Text(TL("Dernière note : \(L10n.shared.longDate(last.date))", "Last entry: \(L10n.shared.longDate(last.date))")).font(.tako(.caption)).foregroundStyle(p.secondary)
            }
            Button { logging = g } label: { Label(TL("Noter ma journée", "Log my day"), systemImage: "square.and.pencil").frame(maxWidth: .infinity) }
                .buttonStyle(.glass)
        }
        .padding(16).glassCard()
    }

    private var resources: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(TL("Parler à quelqu’un (France, anonyme, 7j/7 de 8 h à 2 h)", "Talk to someone (France, anonymous, daily 8am–2am)"), systemImage: "phone.bubble.fill").font(.tako(.headline))
            resource("Drogues Info Service", "0800231313", "0 800 23 13 13")
            resource("Alcool Info Service", "0980980930", "0 980 980 930")
            resource("Écoute Cannabis", "0980980940", "0 980 980 940")
            resource("Tabac Info Service", "3989", "39 89")
            Text(TL("En cas d’urgence : 15 (SAMU) ou 112.", "Emergency: 15 (SAMU) or 112.")).font(.tako(.footnote, weight: .bold)).foregroundStyle(p.danger)
        }
        .padding(16).glassCard()
    }

    private func resource(_ name: String, _ tel: String, _ display: String) -> some View {
        Link(destination: URL(string: "tel:\(tel)")!) {
            HStack {
                Text(name).font(.tako(.subheadline, weight: .semibold))
                Spacer()
                Text(display).font(.tako(.subheadline)).monospacedDigit()
                Image(systemName: "phone.fill")
            }
        }
        .buttonStyle(.plain)
    }

    func kindLabel(_ k: SevrageGoal.Kind) -> String {
        switch k {
        case .stop: return TL("Arrêt", "Stop")
        case .reduce: return TL("Réduction", "Cut down")
        case .pause: return TL("Pause", "Break")
        }
    }
}

struct GoalEditSheet: View {
    @State var goal: SevrageGoal
    @ObservedObject private var store = SevrageStore.shared
    @EnvironmentObject private var journal: JournalStore
    @Environment(\.dismiss) private var dismiss
    @State private var confirmDelete = false

    private var exists: Bool { store.goals.contains { $0.id == goal.id } }
    private var names: [String] { Array(Set(journal.allIngestions.map(\.substanceName))).sorted() }

    var body: some View {
        NavigationStack {
            Form {
                Section(TL("Substance", "Substance")) {
                    TextField(TL("Nom (ex. Alcool, Cannabis)", "Name (e.g. Alcohol, Cannabis)"), text: $goal.substance)
                    if !names.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack { ForEach(names.prefix(12), id: \.self) { n in TakoChip(text: n, selected: goal.substance == n) { goal.substance = n } } }
                        }
                    }
                }
                Section(TL("Objectif", "Goal")) {
                    Picker(TL("Type", "Type"), selection: $goal.kind) {
                        Text(TL("Arrêt", "Stop")).tag(SevrageGoal.Kind.stop)
                        Text(TL("Pause", "Break")).tag(SevrageGoal.Kind.pause)
                        Text(TL("Réduction", "Cut down")).tag(SevrageGoal.Kind.reduce)
                    }.pickerStyle(.segmented)
                    DatePicker(TL("Début", "Start"), selection: $goal.start, displayedComponents: .date)
                    if goal.kind == .reduce {
                        Stepper(TL("Au plus \(goal.maxDaysPerWeek) jour(s) par semaine", "At most \(goal.maxDaysPerWeek) day(s) a week"), value: $goal.maxDaysPerWeek, in: 0...6)
                    } else {
                        Stepper(goal.targetDays == 0 ? TL("Sans échéance", "No end date") : TL("\(goal.targetDays) jours", "\(goal.targetDays) days"), value: $goal.targetDays, in: 0...365, step: 7)
                    }
                    TextField(TL("Pourquoi c’est important pour toi (facultatif)", "Why it matters to you (optional)"), text: $goal.why, axis: .vertical)
                }
                if exists { Section { Button(T("common.delete"), role: .destructive) { confirmDelete = true } } }
            }
            .scrollContentBackground(.hidden)
            .takoScreen()
            .navigationTitle(exists ? goal.substance : TL("Nouvel objectif", "New goal"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(T("common.cancel")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(T("common.save")) {
                        if let i = store.goals.firstIndex(where: { $0.id == goal.id }) { store.goals[i] = goal } else { store.goals.insert(goal, at: 0) }
                        dismiss()
                    }
                    .disabled(goal.substance.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .confirmationDialog(TL("Supprimer cet objectif et son journal ?", "Delete this goal and its log?"), isPresented: $confirmDelete, titleVisibility: .visible) {
                Button(T("common.delete"), role: .destructive) {
                    store.goals.removeAll { $0.id == goal.id }
                    store.entries.removeAll { $0.goalId == goal.id }
                    dismiss()
                }
            }
        }
    }
}

struct DailyEntrySheet: View {
    let goal: SevrageGoal
    @ObservedObject private var store = SevrageStore.shared
    @Environment(\.dismiss) private var dismiss
    @Environment(\.palette) private var p
    @State private var entry: SevrageEntry

    init(goal: SevrageGoal) {
        self.goal = goal
        _entry = State(initialValue: SevrageEntry(goalId: goal.id))
    }

    var body: some View {
        NavigationStack {
            Form {
                DatePicker(TL("Jour", "Day"), selection: $entry.date, displayedComponents: .date)
                VStack(alignment: .leading) {
                    Text(TL("Envie : \(entry.craving)/10", "Craving: \(entry.craving)/10")).font(.tako(.subheadline, weight: .semibold))
                    Slider(value: Binding(get: { Double(entry.craving) }, set: { entry.craving = Int($0.rounded()) }), in: 0...10, step: 1).tint(p.warn)
                }
                Picker(TL("Humeur", "Mood"), selection: $entry.mood) {
                    ForEach(1...5, id: \.self) { i in Text(["😣", "😕", "😐", "🙂", "😄"][i - 1]).tag(i) }
                }.pickerStyle(.segmented)
                Toggle(TL("J’en ai pris aujourd’hui", "I used today"), isOn: $entry.used)
                if entry.used {
                    Text(TL("Ça arrive. Ce n’est pas un échec : note ce qui s’est passé, ça aide à comprendre.", "It happens. It’s not a failure: note what happened, it helps you understand."))
                        .font(.tako(.footnote)).foregroundStyle(p.secondary)
                }
                TextField(TL("Difficultés, ressentis, ce qui a aidé…", "Struggles, feelings, what helped…"), text: $entry.note, axis: .vertical).lineLimit(3...10)
            }
            .scrollContentBackground(.hidden)
            .takoScreen()
            .navigationTitle(goal.substance)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(T("common.cancel")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button(T("common.save")) { store.entries.append(entry); Haptics.success(); dismiss() } }
            }
        }
    }
}
