import SwiftUI
import UIKit

// MARK: - Utilitaires d'affichage

func fmtNumber(_ v: Double) -> String {
    if v == v.rounded() && abs(v) < 1e9 { return String(Int(v)) }
    let places = min(max(AppSettings.shared.v.maxDecimals, 0), 3)
    if places == 0 { return String(format: "%.0f", v) }
    let s = String(format: "%.\(places)f", v)
    var out = s
    while out.hasSuffix("0") { out.removeLast() }
    if out.hasSuffix(".") { out.removeLast() }
    return out
}

func fmtRange(_ a: [Double]) -> String {
    guard a.count >= 2 else { return a.first.map(formatMinutes) ?? "–" }
    if a[0] == a[1] { return formatMinutes(a[0]) }
    return "\(formatMinutes(a[0])) – \(formatMinutes(a[1]))"
}

struct SubstanceBadge: View {
    var emoji: String
    var color: Color
    var size: CGFloat = 44

    var body: some View {
        let icon = Text(emoji).font(.system(size: size * 0.52)).frame(width: size, height: size)
        if AppSettings.shared.lightRows {
            icon.background(color.opacity(0.28), in: Circle())
                .overlay(Circle().strokeBorder(.white.opacity(0.22), lineWidth: 0.8))
        } else {
            icon.glassEffect(.regular.tint(color.opacity(0.35)), in: Circle())
        }
    }
}

// MARK: - Ligne de substance

struct SubstanceRow: View {
    let s: Substance
    @EnvironmentObject private var catalog: Catalog
    @EnvironmentObject private var prefs: UserPrefs
    @Environment(\.palette) private var p

    var body: some View {
        let lang = L10n.shared.lang
        HStack(spacing: 12) {
            SubstanceBadge(emoji: prefs.emoji(for: s), color: prefs.color(for: s, name: s.name, fallback: catalog.categoryColor(s.category)))
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(prefs.name(for: s)).font(.tako(.headline)).lineLimit(1)
                    if prefs.isFavorite(s.slug) { Image(systemName: "star.fill").font(.tako(.caption)).foregroundStyle(p.warn) }
                }
                Text(s.displayClass(lang)).font(.tako(.caption)).foregroundStyle(p.secondary).lineLimit(1)
            }
            Spacer(minLength: 6)
            Text(catalog.categoryLabel(s.category))
                .font(.tako(.caption2, weight: .bold))
                .padding(.horizontal, 8).padding(.vertical, 4)
                .foregroundStyle(catalog.categoryColor(s.category))
                .background(catalog.categoryColor(s.category).opacity(0.14), in: Capsule())
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassRow(radius: 22)
    }
}

// MARK: - Liste / recherche

struct SubstancesView: View {
    @EnvironmentObject private var catalog: Catalog
    @EnvironmentObject private var prefs: UserPrefs
    @Environment(\.palette) private var p
    @State private var query = ""
    @State private var category: String?
    @State private var favoritesOnly = false
    @State private var shown = 60
    @State private var customOnly = false
    @State private var creating: CustomSubstance?

    private var results: [Substance] {
        var r = catalog.search(query, category: category)
        let hidden = AppSettings.shared.v.hiddenCategories
        if category == nil, !hidden.isEmpty { r = r.filter { !hidden.contains($0.category) } }
        if favoritesOnly { r = r.filter { prefs.isFavorite($0.slug) } }
        if customOnly { r = r.filter { catalog.isCustom($0) } }
        return r
    }

    var body: some View {
        let list = results
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 10) {
                SectionHeader(kicker: T("substances.kicker"), title: T("substances.title"), subtitle: T("substances.subtitle"), icon: "flask.fill")

                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").foregroundStyle(p.secondary)
                    TextField(T("substances.searchPh"), text: $query)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    if !query.isEmpty {
                        Button { query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(p.secondary) }
                            .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 14).padding(.vertical, 12)
                .glassCard(radius: 22)

                // Substances personnalisées (comme PsychonautWiki Journal).
                Button { creating = CustomSubstance(name: query.trimmingCharacters(in: .whitespaces)) } label: {
                    Label(TL("Créer une substance personnalisée", "Create a custom substance"), systemImage: "plus.circle.fill").frame(maxWidth: .infinity)
                }
                .buttonStyle(.glass)

                ScrollView(.horizontal, showsIndicators: false) {
                    GlassEffectContainer(spacing: 8) {
                        HStack(spacing: 8) {
                            TakoChip(text: T("common.all"), selected: category == nil && !favoritesOnly) { category = nil; favoritesOnly = false }
                            TakoChip(text: "★", selected: favoritesOnly) { favoritesOnly.toggle() }
                            TakoChip(text: TL("🧪 Perso", "🧪 Custom"), selected: customOnly) { customOnly.toggle() }
                            ForEach(Catalog.categoryOrder, id: \.self) { c in
                                TakoChip(text: "\(catalog.categoryEmoji(c)) \(catalog.categoryLabel(c))", selected: category == c, color: catalog.categoryColor(c)) {
                                    category = (category == c) ? nil : c
                                }
                            }
                        }
                    }
                }
                .scrollClipDisabled()

                Text(T("common.results", ["n": "\(list.count)"], n: list.count))
                    .font(.tako(.footnote)).foregroundStyle(p.secondary)

                if !catalog.isLoaded {
                    ProgressView().frame(maxWidth: .infinity).padding(30)
                }
                ForEach(list.prefix(shown)) { s in
                    NavigationLink(value: AppPage.substance(s.slug)) { SubstanceRow(s: s) }
                        .buttonStyle(.plain)
                }
                if list.count > shown {
                    Button { shown += 80 } label: {
                        Text(T("substances.more", ["n": "\(list.count - shown)"])).font(.tako(.subheadline, weight: .bold)).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glass)
                }
            }
            .padding(16)
            .padding(.bottom, 90)
        }
        .onChange(of: query) { _, _ in shown = 60 }
        .onChange(of: category) { _, _ in shown = 60 }
        .sheet(item: $creating) { CustomSubstanceSheet(item: $0) }
        .takoScreen()
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Échelle de doses

struct DoseScaleView: View {
    let range: DoseRange
    @Environment(\.palette) private var p

    private struct Seg: Identifiable {
        var id: Int
        var from: Double
        var to: Double
        var level: DoseLevel
    }

    private var top: Double { max(range.heavy * 1.3, range.heavy + 1, 1) }
    private var marks: [(DoseLevel, Double)] {
        [(.threshold, range.threshold), (.light, range.light), (.common, range.common), (.strong, range.strong), (.heavy, range.heavy)]
    }
    private var segs: [Seg] {
        let m = marks
        return m.indices.map { i in
            Seg(id: i, from: m[i].1, to: i + 1 < m.count ? m[i + 1].1 : top, level: m[i].0)
        }
    }

    var body: some View {
        let top = self.top
        VStack(alignment: .leading, spacing: 8) {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Rectangle().fill(p.secondary.opacity(0.15))
                    ForEach(segs) { sg in
                        Rectangle()
                            .fill(sg.level.color)
                            .frame(width: max(0, (sg.to - sg.from) / top) * geo.size.width)
                            .offset(x: sg.from / top * geo.size.width)
                    }
                }
                .clipShape(Capsule())
            }
            .frame(height: 14)

            HStack(alignment: .top, spacing: 2) {
                ForEach(marks, id: \.0) { m in
                    VStack(spacing: 2) {
                        Text(T(m.0.key)).font(.tako(size: 10, weight: .bold)).foregroundStyle(m.0.color)
                        Text(fmtNumber(m.1)).font(.tako(size: 12, weight: .semibold)).monospacedDigit()
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            Text(T("dose.unit", ["unit": range.unit]))
                .font(.tako(.caption2)).foregroundStyle(p.secondary)
        }
    }
}

// MARK: - Courbe théorique d'une substance

struct DurationCurveView: View {
    let params: CurveParams
    var accent: Color
    var height: CGFloat = 90

    @State private var reveal: CGFloat = 1

    var body: some View {
        let n = 64
        let pts: [Double] = (0..<n).map { CurveMath.intensity(params, at: params.total * 1.02 * Double($0) / Double(n - 1)) }
        SessionCurveView(points: pts, nowFraction: 0, accent: accent, showNow: false)
            .frame(height: height)
            .mask(alignment: .leading) {
                GeometryReader { g in Rectangle().frame(width: g.size.width * reveal) }
            }
            .onAppear {
                guard AppSettings.shared.v.curveDrawAnimation, !UIAccessibility.isReduceMotionEnabled else { return }
                reveal = 0
                withAnimation(.easeOut(duration: 1.1)) { reveal = 1 }
            }
    }
}

// MARK: - Fiche substance

struct SubstanceDetailView: View {
    let slug: String
    @EnvironmentObject private var catalog: Catalog
    @EnvironmentObject private var prefs: UserPrefs
    @EnvironmentObject private var add: AddCoordinator
    @Environment(\.palette) private var p
    @State private var pw: PWResult?
    @State private var pwState: PWState = .idle
    @State private var customizing = false
    @State private var sharing = false
    @State private var editingCustom: CustomSubstance?
    @EnvironmentObject private var profile: ProfileStore
    @State private var purityMass = "250"
    @State private var purityPct = "65"
    @State private var durationRoute: String?

    enum PWState { case idle, loading, failed, done }

    var body: some View {
        Group {
            if let s = catalog.substance(slug: slug) {
                content(s)
                    .substanceMood(color: catalog.categoryColor(s.category), chemClass: s.chemicalClass,
                                   danger: s.isHighRisk || catalog.isUltraPotent(s.name))
            } else if !catalog.isLoaded {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                EmptyStateView(icon: "questionmark.circle", title: T("substance.notFound")).padding(16)
            }
        }
        .takoScreen()
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder
    private func content(_ s: Substance) -> some View {
        let lang = L10n.shared.lang
        let catColor = catalog.categoryColor(s.category)
        let text = catalog.subjective[s.slug]?[lang.rawValue] ?? catalog.subjective[s.slug]?["fr"]
        let mech = catalog.mechanism[s.slug]

        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                header(s, lang: lang, color: catColor)

                if let alert = ContentStore.shared.recentAlert(for: s.name) {
                    RiskBanner(kind: .caution, title: T("substance.labWarn"), message: "\(alert.expected) → \(alert.found). \(alert.summary)")
                }
                if catalog.isUltraPotent(s.name) {
                    RiskBanner(kind: .danger, title: T("risk.lethalTitle"), message: T("risk.lethalBody", ["name": s.name]))
                }
                ForEach(profile.medicationWarnings(for: s), id: \.self) { w in
                    RiskBanner(kind: .danger, title: TL("Selon ton profil", "Based on your profile"), message: w)
                }
                if let hint = profile.toleranceHint(for: s.category) {
                    RiskBanner(kind: .info, title: TL("Ta tolérance", "Your tolerance"), message: hint)
                }

                GlassCard {
                    Text(text?.summary ?? s.displaySummary(lang)).font(.tako(.body))
                }

                // Lot 04 : statistiques personnelles (n'apparaît que si la substance est dans ton journal).
                SubstancePersonalStats(substance: s)
                SubstanceReportsCard(substance: s)

                if !s.doses.isEmpty {
                    section(T("substance.dosages"), icon: "scalemass.fill") {
                        VStack(alignment: .leading, spacing: 18) {
                            ForEach(Array(s.doses.enumerated()), id: \.offset) { _, d in
                                VStack(alignment: .leading, spacing: 6) {
                                    Text(Route.label(Route.normalize(d.route, fallback: d.route))).font(.tako(.subheadline, weight: .bold))
                                    DoseScaleView(range: d)
                                }
                            }
                            Text(T("substance.doseDisclaimer")).font(.tako(.caption)).foregroundStyle(p.secondary)
                        }
                    }
                }

                section(T("substance.duration"), icon: "timer") {
                    durationSection(s, accent: SessionSummary.unified ? p.accent : prefs.color(for: s, name: s.name, fallback: catColor))
                }

                let eff = s.displayEffects(lang)
                if !(eff.positive + eff.neutral + eff.negative).isEmpty {
                    section(T("substance.effects"), icon: "wand.and.stars") {
                        VStack(alignment: .leading, spacing: 10) {
                            effectGroup(T("effects.good"), eff.positive, p.good)
                            effectGroup(T("effects.neutral"), eff.neutral, p.warn)
                            effectGroup(T("effects.bad"), eff.negative, p.danger)
                        }
                    }
                }

                if let mech {
                    let phys = mech.bucket("physical", lang), cog = mech.bucket("cognitive", lang), vis = mech.bucket("visual", lang)
                    if !(phys + cog + vis).isEmpty {
                        section(T("substance.effectsSplit"), icon: "square.grid.3x1.below.line.grid.1x2") {
                            VStack(alignment: .leading, spacing: 10) {
                                bucket(T("substance.phys"), phys)
                                bucket(T("substance.cog"), cog)
                                bucket(T("substance.vis"), vis)
                            }
                        }
                    }
                }

                if !(s.interactions.dangerous + s.interactions.caution).isEmpty {
                    section(T("substance.interactions"), icon: "exclamationmark.triangle.fill") {
                        VStack(alignment: .leading, spacing: 10) {
                            if !s.interactions.dangerous.isEmpty {
                                Text(T("substance.dangerous")).font(.tako(.footnote, weight: .bold)).foregroundStyle(p.danger)
                                FlowLayout(spacing: 6) { ForEach(s.interactions.dangerous, id: \.self) { TakoChip(text: $0, color: p.danger) } }
                            }
                            if !s.interactions.caution.isEmpty {
                                Text(T("substance.caution")).font(.tako(.footnote, weight: .bold)).foregroundStyle(p.warn)
                                FlowLayout(spacing: 6) { ForEach(s.interactions.caution, id: \.self) { TakoChip(text: $0, color: p.warn) } }
                            }
                        }
                    }
                }

                section(T("substance.harmRel"), icon: "chart.bar.fill") {
                    HarmRadar(items: [(s.name, catColor, [s.harm.physical, s.harm.dependence, s.harm.social])])
                        .frame(height: 190)
                    VStack(alignment: .leading, spacing: 10) {
                        harmBar(T("harm.physical"), s.harm.physical)
                        harmBar(T("harm.dependence"), s.harm.dependence)
                        harmBar(T("harm.social"), s.harm.social)
                        harmBar(T("substance.global"), s.harm.average, bold: true)
                    }
                }

                if !s.neurotransmitters.isEmpty {
                    section(T("substance.neuro"), icon: "brain.head.profile") {
                        if AppSettings.shared.v.receptorAnimations { SubstanceMechanismAnimation(substance: s) }
                        FlowLayout(spacing: 6) {
                            ForEach(s.neurotransmitters, id: \.self) { n in
                                NavigationLink(value: AppPage.neuro) {
                                    TakoChip(text: catalog.neuro[n]?.label ?? n, color: Color(hex: catalog.neuro[n]?.color ?? "#a87c45"))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }

                if let mech {
                    let m = mech.mechanismParagraphs(lang)
                    if !m.isEmpty {
                        section(T("substance.mechanism"), icon: "atom") {
                            VStack(alignment: .leading, spacing: 8) { ForEach(m, id: \.self) { Text($0).font(.tako(.callout)) } }
                        }
                    }
                    let a = mech.addictionParagraphs(lang)
                    if !a.isEmpty {
                        section(T("substance.addiction"), icon: "arrow.triangle.2.circlepath") {
                            VStack(alignment: .leading, spacing: 8) { ForEach(a, id: \.self) { Text($0).font(.tako(.callout)) } }
                        }
                    }
                    if let ap = mech.appearanceText(lang) {
                        section(T("substance.appearance"), icon: "eye.fill") { Text(ap).font(.tako(.callout)) }
                    }
                }

                if !s.displayRisks(lang).isEmpty {
                    section(T("substance.risks"), icon: "shield.lefthalf.filled") {
                        VStack(alignment: .leading, spacing: 6) {
                            ForEach(s.displayRisks(lang), id: \.self) { r in
                                HStack(alignment: .top, spacing: 8) { Text("•"); Text(r).font(.tako(.callout)) }
                            }
                        }
                    }
                }

                if let text {
                    longText(T("substance.subjective"), text.subjective)
                    longText(T("substance.pharmacology"), text.pharmacology)
                    longText(T("substance.chemistry"), text.chemistry)
                    longText(T("substance.toxicity"), text.toxicity)
                    longText(T("substance.history"), text.history)
                    longText(T("substance.legal"), text.legal)
                }

                purityCalculator(s)
                pwSection(s)

                Text(T("reduction.disclaimer")).font(.tako(.caption)).foregroundStyle(p.secondary).padding(.horizontal, 6)
            }
            .padding(16)
            .padding(.bottom, 90)
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { prefs.toggleFavorite(s.slug) } label: {
                    Image(systemName: prefs.isFavorite(s.slug) ? "star.fill" : "star")
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                if let c = CustomSubstanceStore.shared.item(slug: s.slug) {
                    Button { editingCustom = c } label: { Image(systemName: "slider.horizontal.3") }
                        .accessibilityLabel(TL("Modifier la substance", "Edit substance"))
                } else {
                    Button { customizing = true } label: { Image(systemName: "paintbrush.pointed.fill") }
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button { sharing = true } label: { Image(systemName: "square.and.arrow.up") }
            }
        }
        .sheet(isPresented: $customizing) { CustomizeSubstanceSheet(substance: s).presentationDetents([.medium, .large]) }
        .sheet(item: $editingCustom) { CustomSubstanceSheet(item: $0) }
        .sheet(isPresented: $sharing) {
            let pal = p
            let emoji = prefs.emoji(for: s)
            let color = prefs.color(for: s, name: s.name, fallback: catColor)
            ShareExportSheet(title: s.name, baseName: s.name) {
                SubstanceShareView(s: s, emoji: emoji, color: color, p: pal)
            } document: {
                SubstanceShareView(s: s, emoji: emoji, color: color, p: pal, pdf: true)
            }
        }
        .task(id: s.slug) { await loadPW(s) }
    }

    // MARK: Blocs

    private func header(_ s: Substance, lang: Lang, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 14) {
                SubstanceBadge(emoji: prefs.emoji(for: s), color: prefs.color(for: s, name: s.name, fallback: color), size: 64)
                    .modifier(FloatingBadge())
                    .modifier(CategoryAura(category: s.category))
                VStack(alignment: .leading, spacing: 4) {
                    Text(prefs.name(for: s)).font(.tako(.largeTitle, weight: .bold)).lineLimit(2).minimumScaleFactor(0.6)
                    Text(s.displayClass(lang)).font(.tako(.subheadline)).foregroundStyle(p.secondary)
                }
                Spacer(minLength: 0)
                // 60.0 : sa propre molécule, animée, en haut à droite de la fiche
                SubstanceMoleculeView(slug: s.slug, size: 104)
            }
            let aliases = s.displayAliases(lang)
            if !aliases.isEmpty {
                Text(T("substance.aka", ["names": aliases.prefix(6).joined(separator: ", ")])).font(.tako(.footnote)).foregroundStyle(p.secondary)
            }
            HStack(spacing: 8) {
                TakoChip(text: "\(catalog.categoryEmoji(s.category)) \(catalog.categoryLabel(s.category))", color: color)
                if !s.chemicalClass.isEmpty { TakoChip(text: s.displayChem(lang)) }
            }
            Button { add.requestAdd(substance: s) } label: {
                Label(T("substance.addToLog"), systemImage: "plus.circle.fill").font(.tako(.headline)).frame(maxWidth: .infinity)
            }
            .buttonStyle(.glassProminent)
            .controlSize(.large)
        }
    }

    private func section<C: View>(_ title: String, icon: String, @ViewBuilder _ body: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(title, systemImage: icon).font(.tako(.headline)).foregroundStyle(p.accent)
            body()
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard()
    }

    /// 60.0 : durées propres à la substance, voie par voie (PsychonautWiki), sinon celles de la fiche.
    @ViewBuilder
    private func durationSection(_ s: Substance, accent: Color) -> some View {
        let routes = s.pwRoutes
        let route = routes.contains(durationRoute ?? "") ? durationRoute : PWCurves.table[s.slug].flatMap { PWCurves.defaultRoute($0, hint: s.doses.first.map { Route.normalize($0.route) }) }
        VStack(alignment: .leading, spacing: 10) {
            if routes.count > 1 {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(routes, id: \.self) { r in
                            Button { withAnimation(.snappy) { durationRoute = r } } label: {
                                Text(Route.label(r)).font(.tako(.caption, weight: .bold))
                                    .padding(.horizontal, 12).padding(.vertical, 6)
                                    .foregroundStyle(r == route ? Color.white : p.foreground)
                                    .background(Capsule().fill(r == route ? accent : p.foreground.opacity(0.08)))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            if let route, let ph = PWCurves.phases(slug: s.slug, route: route)?.phases {
                DurationCurveView(params: PWCurves.params(ph) ?? s.curve, accent: accent).id(route)
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], alignment: .leading, spacing: 10) {
                    if let v = ph.onset { durationStat(TL("Délai", "Onset"), fmtRange(v)) }
                    if let v = ph.comeup { durationStat(TL("Montée", "Come-up"), fmtRange(v)) }
                    if let v = ph.peak { durationStat(T("substance.peak"), fmtRange(v)) }
                    if let v = ph.offset { durationStat(TL("Descente", "Offset"), fmtRange(v)) }
                    if let v = ph.total { durationStat(T("substance.total"), fmtRange(v)) }
                    if let v = ph.after { durationStat(T("substance.after"), fmtRange(v)) }
                }
                if let url = s.pwEntry?.url.flatMap(URL.init(string:)) {
                    Link(destination: url) {
                        Label(TL("Durées \(Route.label(route).lowercased()) : ", "\(Route.label(route)) durations: ") + PWCurves.attribution, systemImage: "link")
                            .font(.tako(.caption2)).foregroundStyle(p.secondary)
                    }
                }
            } else {
                DurationCurveView(params: s.curve, accent: accent)
                HStack {
                    durationStat(T("substance.onset"), fmtRange(s.duration.onsetMin))
                    durationStat(T("substance.peak"), fmtRange(s.duration.peakMin))
                    durationStat(T("substance.total"), fmtRange(s.duration.totalMin))
                }
                if let after = s.duration.afterMin {
                    durationStat(T("substance.after"), fmtRange(after))
                }
                Text(TL("Durées types de la famille : pas encore de données propres à cette substance.", "Typical durations for this family: no substance-specific data yet."))
                    .font(.tako(.caption2)).foregroundStyle(p.secondary)
            }
            Text(TL("Estimation théorique, pas une mesure dans ton corps.", "Theoretical estimate, not a measurement in your body."))
                .font(.tako(.caption2)).foregroundStyle(p.secondary.opacity(0.8))
        }
    }

    private func durationStat(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.tako(.caption)).foregroundStyle(p.secondary)
            Text(value).font(.tako(.subheadline, weight: .bold)).monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func effectGroup(_ title: String, _ items: [String], _ color: Color) -> some View {
        Group {
            if !items.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text(title).font(.tako(.footnote, weight: .bold)).foregroundStyle(color)
                    FlowLayout(spacing: 6) { ForEach(items, id: \.self) { TakoChip(text: $0, color: color) } }
                }
            }
        }
    }

    private func bucket(_ title: String, _ items: [String]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.tako(.footnote, weight: .bold))
            if items.isEmpty {
                Text(T("substance.bucketEmpty")).font(.tako(.caption)).foregroundStyle(p.secondary)
            } else {
                FlowLayout(spacing: 6) { ForEach(items, id: \.self) { TakoChip(text: $0) } }
            }
        }
    }

    private func harmBar(_ label: String, _ value: Double, bold: Bool = false) -> some View {
        let color: Color = value < 25 ? p.good : (value < 50 ? p.warn : p.danger)
        return VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(label).font(bold ? .subheadline.weight(.bold) : .subheadline)
                Spacer()
                Text("\(Int(value))").font(.tako(.subheadline, weight: .bold)).monospacedDigit()
            }
            ProgressBar(value: value, color: color)
        }
    }

    @ViewBuilder
    private func longText(_ title: String, _ text: String?) -> some View {
        if let text, !text.isEmpty {
            DisclosureGroup {
                Text(text).font(.tako(.callout)).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 6)
            } label: {
                Text(title).font(.tako(.headline))
            }
            .padding(16)
            .glassCard()
        }
    }

    private func purityCalculator(_ s: Substance) -> some View {
        let mass = Double(purityMass.replacingOccurrences(of: ",", with: ".")) ?? 0
        let pct = min(100, max(0, Double(purityPct.replacingOccurrences(of: ",", with: ".")) ?? 0))
        return section(T("substance.purityTitle"), icon: "percent") {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    VStack(alignment: .leading) {
                        Text(T("substance.purityMass")).font(.tako(.caption)).foregroundStyle(p.secondary)
                        TextField("250", text: $purityMass).keyboardType(.decimalPad).takoField()
                    }
                    VStack(alignment: .leading) {
                        Text(T("substance.purityPct")).font(.tako(.caption)).foregroundStyle(p.secondary)
                        TextField("65", text: $purityPct).keyboardType(.decimalPad).takoField()
                    }
                }
                Text(T("substance.purityOut", ["n": fmtNumber((mass * pct / 100 * 10).rounded() / 10)])).font(.tako(.title3, weight: .bold))
            }
        }
    }

    // MARK: PsychonautWiki

    @ViewBuilder
    private func pwSection(_ s: Substance) -> some View {
        section(T("pw.live"), icon: "dot.radiowaves.left.and.right") {
            switch pwState {
            case .idle, .loading:
                HStack { ProgressView(); Text(T("pw.loading")).font(.tako(.footnote)).foregroundStyle(p.secondary) }
            case .failed:
                Text(T("pw.fail")).font(.tako(.footnote)).foregroundStyle(p.secondary)
            case .done:
                if let pw { PWView(result: pw) }
            }
        }
    }

    private func loadPW(_ s: Substance) async {
        pwState = .loading
        if let r = await PWService.fetch(for: s) { pw = r; pwState = .done } else { pwState = .failed }
    }
}

// MARK: - Contenu PsychonautWiki

struct PWView: View {
    let result: PWResult
    @Environment(\.palette) private var p

    private func range(_ r: PWRange?) -> String {
        guard let r, let a = r.min else { return "–" }
        if let b = r.max, b != a { return "\(fmtNumber(a))–\(fmtNumber(b))" }
        return fmtNumber(a)
    }
    private func dur(_ d: PWDuration?) -> String {
        guard let d, let a = d.min else { return "–" }
        let unit = d.units ?? ""
        if let b = d.max, b != a { return "\(fmtNumber(a))–\(fmtNumber(b)) \(unit)" }
        return "\(fmtNumber(a)) \(unit)"
    }

    var body: some View {
        let s = result.substance
        VStack(alignment: .leading, spacing: 12) {
            if !result.extract.isEmpty {
                Text(result.extract).font(.tako(.callout)).lineLimit(10)
            }
            if let sys = s.systematicName { row(T("pw.chem"), sys) }
            if let c = s.`class` {
                if let ch = c.chemical, !ch.isEmpty { row(T("pw.chem"), ch.joined(separator: ", ")) }
                if let ps = c.psychoactive, !ps.isEmpty { row(T("pw.psycho"), ps.joined(separator: ", ")) }
            }
            if let t = s.tolerance {
                if let v = t.full { row(T("pw.full"), v) }
                if let v = t.half { row(T("pw.half"), v) }
                if let v = t.zero { row(T("pw.zero"), v) }
            }
            if let a = s.addictionPotential { row(T("pw.addiction"), a) }
            if let ct = s.crossTolerances, !ct.isEmpty { row(T("pw.cross"), ct.joined(separator: ", ")) }

            if let roas = s.roas, !roas.isEmpty {
                Text(T("pw.roa")).font(.tako(.subheadline, weight: .bold)).foregroundStyle(p.accent)
                ForEach(roas) { roa in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(roa.name.capitalized).font(.tako(.subheadline, weight: .bold))
                        if let d = roa.dose {
                            let u = d.units ?? ""
                            Text("\(T("pw.threshold")) \(d.threshold.map(fmtNumber) ?? "–") · \(T("pw.light")) \(range(d.light)) · \(T("pw.common")) \(range(d.common)) · \(T("pw.strong")) \(range(d.strong)) · \(T("pw.heavy")) \(d.heavy.map(fmtNumber) ?? "–") \(u)")
                                .font(.tako(.caption)).foregroundStyle(p.secondary)
                        }
                        if let du = roa.duration {
                            Text("\(T("pw.onset")) \(dur(du.onset)) · \(T("pw.comeup")) \(dur(du.comeup)) · \(T("pw.peak")) \(dur(du.peak)) · \(T("pw.offset")) \(dur(du.offset)) · \(T("pw.total")) \(dur(du.total))")
                                .font(.tako(.caption)).foregroundStyle(p.secondary)
                        }
                        if let b = roa.bibiovailabilityText { Text(b).font(.tako(.caption)).foregroundStyle(p.secondary) }
                    }
                }
            }

            interactionGroup(T("pw.dangerous"), s.dangerousInteractions, p.danger)
            interactionGroup(T("pw.unsafe"), s.unsafeInteractions, p.warn)
            interactionGroup(T("pw.uncertain"), s.uncertainInteractions, p.secondary)

            if let imgs = s.images, !imgs.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(imgs.prefix(8)) { im in
                            if let u = URL(string: im.thumb ?? im.image ?? "") {
                                AsyncImage(url: u) { ph in
                                    if let i = ph.image { i.resizable().scaledToFill() } else { Color.gray.opacity(0.15) }
                                }
                                .frame(width: 120, height: 90)
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                            }
                        }
                    }
                }
            }

            if let url = URL(string: s.url ?? "https://psychonautwiki.org/wiki/\(s.name.replacingOccurrences(of: " ", with: "_"))") {
                Link(destination: url) { Label(T("pw.wiki"), systemImage: "safari.fill").font(.tako(.footnote, weight: .bold)) }
            }
        }
    }

    private func row(_ k: String, _ v: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(k).font(.tako(.caption, weight: .bold)).foregroundStyle(p.secondary)
            Text(v).font(.tako(.footnote))
        }
    }

    @ViewBuilder
    private func interactionGroup(_ title: String, _ list: [PWName]?, _ color: Color) -> some View {
        let names = (list ?? []).compactMap(\.name)
        if !names.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text(title).font(.tako(.footnote, weight: .bold)).foregroundStyle(color)
                FlowLayout(spacing: 6) { ForEach(names, id: \.self) { TakoChip(text: $0, color: color) } }
            }
        }
    }
}

private extension PWRoa {
    var bibiovailabilityText: String? {
        guard let b = bioavailability, let a = b.min else { return nil }
        if let m = b.max, m != a { return "\(T("pw.bio")) \(fmtNumber(a))–\(fmtNumber(m)) %" }
        return "\(T("pw.bio")) \(fmtNumber(a)) %"
    }
}

// MARK: - Personnalisation (emoji, surnom, couleur)

struct CustomizeSubstanceSheet: View {
    let substance: Substance
    @EnvironmentObject private var prefs: UserPrefs
    @Environment(\.dismiss) private var dismiss
    @State private var emoji = ""
    @State private var nick = ""
    @State private var color = Color.accentColor

    var body: some View {
        NavigationStack {
            Form {
                Section(T("substance.editEmoji")) {
                    TextField(substance.emoji ?? "💊", text: $emoji)
                }
                Section(T("substance.nick")) {
                    TextField(substance.name, text: $nick)
                }
                Section(T("add.color")) {
                    ColorPicker(T("add.color"), selection: $color, supportsOpacity: false)
                }
            }
            .navigationTitle(T("substance.personnaliser"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(T("common.cancel")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(T("common.save")) {
                        let e = String(emoji.trimmingCharacters(in: .whitespaces).prefix(2))
                        if e.isEmpty { prefs.emojis.removeValue(forKey: substance.slug) } else { prefs.emojis[substance.slug] = e }
                        let n = nick.trimmingCharacters(in: .whitespaces)
                        if n.isEmpty { prefs.nicknames.removeValue(forKey: substance.name) } else { prefs.nicknames[substance.name] = n }
                        prefs.colors[substance.slug] = color.toHex()
                        dismiss()
                    }
                }
            }
            .onAppear {
                emoji = prefs.emojis[substance.slug] ?? ""
                nick = prefs.nicknames[substance.name] ?? ""
                if let hex = prefs.colors[substance.slug] ?? substance.color { color = Color(hex: hex) }
            }
        }
    }
}


/// Animation douce du badge d'une fiche (flotte + halo qui respire).
struct FloatingBadge: ViewModifier {
    @ObservedObject private var settings = AppSettings.shared
    @Environment(\.palette) private var p
    @State private var up = false

    func body(content: Content) -> some View {
        content
            .background(Circle().fill(p.accent.opacity(up ? 0.28 : 0.08)).blur(radius: 14).scaleEffect(up ? 1.25 : 0.95))
            .offset(y: up ? -3 : 2)
            .rotationEffect(.degrees(up ? 3 : -3))
            .onAppear {
                guard settings.v.substanceAnimations, !settings.lite, !UIAccessibility.isReduceMotionEnabled else { return }
                withAnimation(.easeInOut(duration: 2.4).repeatForever(autoreverses: true)) { up = true }
            }
    }
}
