import SwiftUI

/// Feuille « Ajouter une substance » : recherche, favoris, substance personnalisée, voie, dose, heure,
/// avertissements (mélange dangereux, dose lourde, ultra-puissant) et choix de la session.
struct AddIngestionSheet: View {
    let request: AddRequest

    @EnvironmentObject private var catalog: Catalog
    @EnvironmentObject private var journal: JournalStore
    @EnvironmentObject private var prefs: UserPrefs
    @EnvironmentObject private var profile: ProfileStore
    @EnvironmentObject private var router: Router
    @Environment(\.dismiss) private var dismiss
    @Environment(\.palette) private var p

    @State private var query = ""
    @State private var energyPreset: EnergyDrink?   // 51.7
    @State private var picked: Substance?
    @State private var customName = ""
    @State private var route = "Orale"
    @State private var doseText = ""
    @State private var unit = "mg"
    @State private var time = Date()
    @State private var notes = ""
    // 60.0 : prise étalée dans le temps (ex. un verre de 21 h à 21 h 30)
    @State private var spread = false
    @State private var endTime = Date()
    @State private var targetExperience: String?   // nil = automatique
    @State private var forceNew = false
    @State private var confirmDanger = false
    @State private var started = false
    @State private var confirmDeleteIngestion = false
    // 51.4 : associations et vape
    // 51.5 : une seule feuille à la fois (plusieurs .sheet sur la même vue pouvaient ne pas s'ouvrir).
    private enum Extra: Identifiable {
        case combo(SubstanceCombo), vape, editor
        var id: String { switch self { case .combo(let c): return "c-\(c.id)"; case .vape: return "vape"; case .editor: return "editor" } }
    }
    @State private var extra: Extra?

    private var isEditing: Bool { request.editing != nil }
    private var nameValue: String { picked?.name ?? customName.trimmingCharacters(in: .whitespaces) }
    private var doseValue: Double? { Double(doseText.replacingOccurrences(of: ",", with: ".")) }

    private var dangerPairs: [(a: String, b: String, i: Catalog.Interaction)] {
        guard !nameValue.isEmpty else { return [] }
        let now = time
        var names = journal.activeIngestions(now: now, catalog: catalog).map(\.ingestion.substanceName)
        if let id = targetExperience, let e = journal.experience(id: id) { names += e.ingestions.map(\.substanceName) }
        names = Array(Set(names.map { $0 }))
        return catalog.interactions(among: names + [nameValue]).filter { $0.a == nameValue || $0.b == nameValue }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if picked == nil && customName.isEmpty && !isEditing {
                        pickerSection
                    } else {
                        formSection
                    }
                }
                .padding(16)
                .padding(.bottom, 40)
            }
            .scrollDismissesKeyboard(.interactively)
            .takoScreen()
            .navigationTitle(isEditing ? T("add.edit") : T("add.title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(T("common.cancel")) { dismiss() } }
            }
            .task {
                await setup()
                #if DEBUG
                if ProcessInfo.processInfo.arguments.contains("-tlVapeAuto") { extra = .vape }
                #endif
            }
        }
        .alert(T("add.dangerTitle"), isPresented: $confirmDanger) {
            Button(T("add.addAnyway"), role: .destructive) { commit() }
            Button(T("common.cancel"), role: .cancel) {}
        } message: {
            Text(T("add.dangerBody"))
        }
        .sheet(item: $extra) { e in
            switch e {
            case .combo(let c): ComboAddSheet(combo: c, experienceId: request.experienceId) { finishExtra($0) }
            case .vape: VapeSheet(experienceId: request.experienceId) { finishExtra($0) }
            case .editor: ComboEditorSheet()
            }
        }
    }

    // MARK: Sélection

    private var pickerSection: some View {
        let results = query.isEmpty ? [] : catalog.search(query, limit: 30)
        let frequent = prefs.usage.sorted { $0.value > $1.value }.prefix(8).compactMap { catalog.find(name: $0.key) }
        let favs = prefs.favorites.compactMap { catalog.substance(slug: $0) }
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(p.secondary)
                TextField(T("add.searchPh"), text: $query)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
            }
            .padding(14).glassCard(radius: 22)

            if query.isEmpty {
                QuickHistoryStrip { s, name, dose, u, r in
                    if let s { choose(s) } else { customName = name }
                    route = Route.normalize(r); unit = u
                    doseText = dose.map(fmtNumber) ?? ""
                    Haptics.tap()
                }
            }
            if query.isEmpty || "vape vapoteuse puff cigarette electronique joint association".contains(query.lowercased()) {
                ComboStrip(onCombo: { extra = .combo($0) }, onVape: { extra = .vape }, onCreate: { extra = .editor })
            }
            if query.isEmpty || EnergyDrink.searchWords.contains(query.lowercased().trimmingCharacters(in: .whitespaces)) {
                EnergyDrinkStrip { d in
                    if let caf = catalog.substance(slug: "caffeine") ?? catalog.find(name: "Caféine") {
                        energyPreset = d; choose(caf); route = "Orale"
                    }
                }
            }

            if !query.isEmpty {
                let q = query.trimmingCharacters(in: .whitespaces)
                Button { customName = q; route = "Orale" } label: {
                    Label(T("add.custom", ["q": q]), systemImage: "plus.circle.fill")
                        .font(.tako(.subheadline, weight: .bold)).frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.glass)
                if results.isEmpty { Text(T("add.none")).font(.tako(.footnote)).foregroundStyle(p.secondary) }
                ForEach(results) { s in rowButton(s) }
            } else {
                if !favs.isEmpty {
                    Text(T("add.favorites")).font(.tako(.footnote, weight: .bold)).foregroundStyle(p.secondary)
                    ForEach(favs.prefix(8)) { s in rowButton(s) }
                }
                if !frequent.isEmpty {
                    Text(T("add.frequent")).font(.tako(.footnote, weight: .bold)).foregroundStyle(p.secondary)
                    ForEach(Array(frequent)) { s in rowButton(s) }
                }
                Text(T("add.customHint")).font(.tako(.footnote)).foregroundStyle(p.secondary)
            }
        }
    }

    private func rowButton(_ s: Substance) -> some View {
        Button { choose(s) } label: { SubstanceRow(s: s) }.buttonStyle(.plain)
    }

    private func choose(_ s: Substance) {
        picked = s
        customName = ""
        let last = prefs.lastDoses[s.name.lowercased()]
        let st = AppSettings.shared.v
        route = Route.normalize(last?.route ?? (st.defaultRoute.isEmpty ? nil : st.defaultRoute) ?? s.doses.first?.route ?? "Orale")
        if let d = catalog.doseRange(for: s, route: route, unit: last?.unit) { unit = last?.unit ?? d.unit } else { unit = last?.unit ?? "mg" }
        if last == nil, !st.preferredUnit.isEmpty, s.doses.contains(where: { $0.unit == st.preferredUnit }) { unit = st.preferredUnit }
        if let l = last { doseText = fmtNumber(l.dose) }
        // 60.0 : médicaments en association (Izalgi, Lamaline…) : on compte en gélules / comprimés.
        if last == nil, s.doses.isEmpty, s.category == "medication" {
            unit = s.summary.lowercased().contains("gélule") ? "gélule" : "comprimé"
        }
        Haptics.tap()
    }

    // MARK: Formulaire

    private var formSection: some View {
        let s = picked
        let range = catalog.doseRange(for: s, route: route, unit: unit)
        let level = catalog.doseLevel(s, dose: doseValue, unit: unit, route: route)
        let routes = (s?.doses.map { Route.normalize($0.route) } ?? []) + Route.all
        let uniqueRoutes = routes.reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
        let units = Array(Set((s?.doses.map(\.unit) ?? []) + ["mg", "µg", "g", "ml", "cl", "unité", "gélule", "comprimé"])).sorted()

        return VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                SubstanceBadge(emoji: prefs.emoji(for: s), color: s.map { catalog.categoryColor($0.category) } ?? p.accent, size: 52)
                VStack(alignment: .leading, spacing: 2) {
                    if s == nil {
                        TextField(T("add.name"), text: $customName).font(.tako(.title3, weight: .bold))
                    } else {
                        Text(prefs.name(for: s!)).font(.tako(.title3, weight: .bold))
                    }
                    if let s { Text(s.displayClass(L10n.shared.lang)).font(.tako(.caption)).foregroundStyle(p.secondary) }
                }
                Spacer()
                if !isEditing {
                    Button { picked = nil; customName = ""; doseText = "" } label: { Image(systemName: "arrow.uturn.backward") }
                        .buttonStyle(.glass)
                }
            }

            ForEach(profile.medicationWarnings(for: s), id: \.self) { w in
                RiskBanner(kind: .danger, title: TL("Selon ton profil", "Based on your profile"), message: w)
            }
            if let s, let hint = profile.toleranceHint(for: s.category) {
                RiskBanner(kind: .info, title: TL("Ta tolérance", "Your tolerance"), message: hint)
            }
            if AppSettings.shared.v.showUltraPotentWarning, catalog.isUltraPotent(nameValue) {
                RiskBanner(kind: .danger, title: T("risk.lethalTitle"), message: T("risk.lethalBody", ["name": nameValue]))
            }
            ForEach(Array(dangerPairs.enumerated()), id: \.offset) { _, pair in
                let other = pair.a == nameValue ? pair.b : pair.a
                RiskBanner(kind: pair.i.level == .dangerous ? .danger : .caution,
                           title: pair.i.level == .dangerous ? T("add.dangerWith", ["other": other]) : T("add.cautionWith", ["other": other]),
                           message: pair.i.note)
            }

            if s?.slug == "alcohol" {
                AlcoholDrinkCard(doseText: $doseText, unit: $unit, notes: $notes)
            }
            if s?.slug == "caffeine" {
                if energyPreset == nil { CoffeeCard(doseText: $doseText, unit: $unit, notes: $notes) }
                EnergyDrinkCard(doseText: $doseText, unit: $unit, notes: $notes, preset: energyPreset)
            }
            if let slug = s?.slug, ["cannabis", "thc", "cannabis-oil"].contains(slug) {
                CannabisFormCard(route: $route, notes: $notes)
            }

            GlassCard {
                VStack(alignment: .leading, spacing: 12) {
                    Text(T("add.route")).font(.tako(.footnote, weight: .bold)).foregroundStyle(p.secondary)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(uniqueRoutes, id: \.self) { r in
                                TakoChip(text: Route.label(r), selected: route == r) {
                                    route = r
                                    if let d = catalog.doseRange(for: s, route: r, unit: nil) { unit = d.unit }
                                }
                            }
                        }
                    }

                    Text(T("add.dose")).font(.tako(.footnote, weight: .bold)).foregroundStyle(p.secondary)
                    HStack(spacing: 10) {
                        TextField("0", text: $doseText)
                            .keyboardType(.decimalPad)
                            .font(.tako(size: 34, weight: .bold, heading: true))
                            .monospacedDigit()
                        Picker(T("add.unit"), selection: $unit) {
                            ForEach(units, id: \.self) { Text($0).tag($0) }
                        }
                        .pickerStyle(.menu)
                    }

                    if let range {
                        DoseScaleView(range: range)
                        if let level {
                            Text(T(level.key)).font(.tako(.footnote, weight: .bold)).foregroundStyle(level.color)
                        }
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                ForEach([DoseLevel.light, .common, .strong], id: \.self) { l in
                                    let v: Double = l == .light ? range.light : (l == .common ? range.common : range.strong)
                                    TakoChip(text: "\(T(l.key)) \(fmtNumber(v))", color: l.color) { doseText = fmtNumber(v) }
                                }
                                if let last = prefs.lastDoses[nameValue.lowercased()] {
                                    TakoChip(text: T("add.lastUsedChip", ["n": fmtNumber(last.dose), "unit": last.unit])) {
                                        doseText = fmtNumber(last.dose); unit = last.unit
                                    }
                                }
                            }
                        }
                    }
                    if catalog.isHeavy(s, dose: doseValue, unit: unit, route: route), let range {
                        RiskBanner(kind: .danger, title: T("risk.heavyTitle"),
                                   message: T("add.exceedsHeavy", ["n": fmtNumber(range.heavy), "unit": range.unit]))
                    }
                }
            }

            GlassCard {
                VStack(alignment: .leading, spacing: 10) {
                    DatePicker(spread ? TL("Début", "Start") : T("add.time"), selection: $time, in: ...Date().addingTimeInterval(3600), displayedComponents: [.date, .hourAndMinute])
                    // 60.0 : prise sur un intervalle (la courbe s'étale entre le début et la fin).
                    Toggle(isOn: $spread.animation(.snappy)) {
                        Label(TL("Prise étalée dans le temps", "Spread over time"), systemImage: "arrow.left.and.right")
                            .font(.tako(.subheadline))
                    }
                    .onChange(of: spread) { _, on in if on, endTime <= time { endTime = time.addingTimeInterval(30 * 60) } }
                    if spread {
                        DatePicker(TL("Fin", "End"), selection: $endTime, in: time.addingTimeInterval(60)..., displayedComponents: [.date, .hourAndMinute])
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                ForEach([15, 30, 45, 60, 90, 120], id: \.self) { m in
                                    TakoChip(text: m < 60 ? "\(m) min" : (m % 60 == 0 ? "\(m / 60) h" : "\(m / 60) h \(m % 60)"),
                                             selected: abs(endTime.timeIntervalSince(time) - Double(m * 60)) < 30) {
                                        endTime = time.addingTimeInterval(Double(m * 60))
                                    }
                                }
                            }
                        }
                        Text(TL("Ex. un verre bu de \(L10n.shared.timeString(time)) à \(L10n.shared.timeString(endTime)) : la courbe monte plus doucement et dure plus longtemps.",
                                "E.g. a drink from \(L10n.shared.timeString(time)) to \(L10n.shared.timeString(endTime)): the curve rises more slowly and lasts longer."))
                            .font(.tako(.caption2)).foregroundStyle(p.secondary)
                    }
                    TextField(T("add.notesPh"), text: $notes, axis: .vertical).lineLimit(2...5)
                        .padding(10).background(.thinMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
            }

            if !isEditing { sessionPicker }

            Button { attemptCommit() } label: {
                Text(isEditing ? T("add.save") : T("add.add")).font(.tako(.headline)).frame(maxWidth: .infinity)
            }
            .buttonStyle(.glassProminent).controlSize(.large)
            .disabled(nameValue.isEmpty)

            if let e = request.editing {
                Button(role: .destructive) { confirmDeleteIngestion = true } label: {
                    Label(TL("Supprimer cette prise", "Delete this dose"), systemImage: "trash").frame(maxWidth: .infinity)
                }
                .buttonStyle(.glass).controlSize(.large)
                .confirmationDialog(TL("Supprimer cette prise ?", "Delete this dose?"), isPresented: $confirmDeleteIngestion, titleVisibility: .visible) {
                    Button(T("common.delete"), role: .destructive) { journal.deleteIngestion(id: e.id); Haptics.warning(); dismiss() }
                }
            }
        }
    }

    private var sessionPicker: some View {
        let exps = journal.experiences.prefix(15)
        let auto = journal.recentExperience(now: time)
        return GlassCard {
            VStack(alignment: .leading, spacing: 8) {
                Text(T("picker.title")).font(.tako(.footnote, weight: .bold)).foregroundStyle(p.secondary)
                Picker("", selection: Binding(get: { forceNew ? "__new" : (targetExperience ?? auto?.id ?? "__new") },
                                              set: { v in
                    if v == "__new" { forceNew = true; targetExperience = nil } else { forceNew = false; targetExperience = v }
                })) {
                    Text(T("picker.new")).tag("__new")
                    ForEach(Array(exps)) { e in Text("\(e.title) · \(L10n.shared.dateString(e.experienceDate))").tag(e.id) }
                }
                .pickerStyle(.menu)
            }
        }
    }

    // MARK: Actions

    private func setup() async {
        guard !started else { return }
        started = true
        if let e = request.editing {
            picked = catalog.find(name: e.substanceName) ?? e.slug.flatMap { catalog.substance(slug: $0) }
            if picked == nil { customName = e.substanceName }
            route = e.route; unit = e.doseUnit; time = e.ingestionTime; notes = e.notes
            if let end = e.endTime { spread = true; endTime = end }
            if let d = e.dose { doseText = fmtNumber(d) }
            return
        }
        targetExperience = request.experienceId
        if let slug = request.slug, let s = catalog.substance(slug: slug) { choose(s) }
        else if let n = request.substanceName {
            if let s = catalog.find(name: n) { choose(s) } else { customName = n }
        }
        if let r = request.route { route = Route.normalize(r) }
        if let u = request.unit { unit = u }
        if let d = request.dose { doseText = fmtNumber(d) }
    }

    private func attemptCommit() {
        let st = AppSettings.shared.v
        let danger = st.dangerousMixConfirm && dangerPairs.contains(where: { $0.i.level == .dangerous })
        let heavy = st.heavyDoseConfirm && catalog.isHeavy(picked, dose: doseValue, unit: unit, route: route)
        if danger || heavy {
            Haptics.warning()
            confirmDanger = true
        } else {
            commit()
        }
    }

    /// Après une association ou une vape : on ferme la feuille et on ouvre la session pour voir le résultat.
    private func finishExtra(_ experienceId: String) {
        dismiss()
        guard request.experienceId == nil else { return }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(450))
            router.tab = .logs
            router.logsPath = NavigationPath()
            router.logsPath.append(experienceId)
        }
    }

    private func commit() {
        let name = nameValue
        guard !name.isEmpty else { return }
        if var e = request.editing {
            e.substanceName = name; e.slug = picked?.slug; e.route = route
            e.dose = doseValue; e.doseUnit = unit; e.ingestionTime = time; e.notes = notes
            e.endTime = spread && endTime > time ? endTime : nil
            journal.update(e)
        } else {
            let ing = Ingestion(experienceId: nil, substanceName: name, slug: picked?.slug, route: route, dose: doseValue,
                                doseUnit: unit, color: prefs.colors[picked?.slug ?? name], ingestionTime: time, notes: notes,
                                endTime: spread && endTime > time ? endTime : nil)
            let target: String? = forceNew ? nil : (targetExperience ?? journal.recentExperience(now: time)?.id)
            journal.add(ing, to: target)
            prefs.recordUse(ing)
            Trophies.shared.event(.addIngestion)
            if picked?.slug == "alcohol" { Trophies.shared.event(.alcohol) }
            if picked?.slug == "caffeine", notes.contains(" × ") { Trophies.shared.event(.energyDrink) }
        }
        Haptics.success()
        dismiss()
    }
}
