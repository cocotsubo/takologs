import SwiftUI
import Charts

// MARK: - Échelle des dommages (51.2.1)
//
// Inspiré des graphiques de référence (Nutt et al., The Lancet 2007 et 2010 ; Drugz) :
// 1. Classement en barres empilées (toxicité physique + dépendance + dommages sociaux) ;
// 2. Carte dépendance × toxicité (taille du point = dommages sociaux) ;
// 3. Moyennes par famille ;
// 4. Radar pour comparer jusqu'à 3 substances.
// Les scores (0–100) viennent du catalogue TakoLogs.

/// Substances « courantes » montrées par défaut (comme dans les études de Nutt), pour des graphiques lisibles.
private let commonHarmSlugs = ["heroin", "crack", "methamphetamine", "cocaine", "alcohol", "nicotine", "amphetamine", "cannabis",
                               "ghb", "alprazolam", "diazepam", "ketamine", "methadone", "mephedrone", "butane", "khat", "mdma",
                               "lsd", "buprenorphine", "psilocybin-mushrooms", "nitrous", "poppers", "caffeine", "tramadol",
                               "3-mmc", "kratom", "pregabalin", "2c-b", "dmt", "gbl"]

struct HarmScaleView: View {
    @EnvironmentObject private var catalog: Catalog
    @Environment(\.palette) private var p

    enum Mode: String, CaseIterable { case ranking, map, families, compare }
    enum Criterion: String, CaseIterable { case total, physical, dependence, social }

    @State private var mode: Mode = .ranking
    @State private var criterion: Criterion = .total
    @State private var onlyCommon = true
    @State private var category: String?
    @State private var q = ""
    @State private var selected: Substance?
    @State private var compare: [Substance] = []

    private var pool: [Substance] {
        var list = catalog.substances
        if onlyCommon && q.isEmpty && category == nil { list = commonHarmSlugs.compactMap { catalog.substance(slug: $0) } }
        if let category { list = list.filter { $0.category == category } }
        if !q.isEmpty { list = list.filter { norm($0.name).contains(norm(q)) || $0.aliases.contains { norm($0).contains(norm(q)) } } }
        return list
    }

    private func value(_ s: Substance, _ c: Criterion) -> Double {
        switch c {
        case .total: return s.harm.physical + s.harm.dependence + s.harm.social
        case .physical: return s.harm.physical
        case .dependence: return s.harm.dependence
        case .social: return s.harm.social
        }
    }

    var body: some View {
        PageScroll {
            SectionHeader(kicker: T("harm.kicker"), title: T("harm.title"), subtitle: T("harm.subtitle"), icon: "chart.bar.xaxis")

            Picker("", selection: $mode) {
                Text(TL("Classement", "Ranking")).tag(Mode.ranking)
                Text(TL("Carte", "Map")).tag(Mode.map)
                Text(TL("Familles", "Families")).tag(Mode.families)
                Text(TL("Comparer", "Compare")).tag(Mode.compare)
            }
            .pickerStyle(.segmented)

            legend

            if mode != .families { filters }

            switch mode {
            case .ranking: ranking
            case .map: map
            case .families: families
            case .compare: comparer
            }

            if let s = selected, mode != .compare { detail(s) }

            method
        }
        .animation(.smooth, value: mode)
        .animation(.smooth, value: selected)
    }

    // MARK: Légende & filtres

    private let colors: [String: Color] = [
        "physical": Color(hex: "#e4572e"), "dependence": Color(hex: "#7b2ff7"), "social": Color(hex: "#f3a712"),
    ]

    private var legend: some View {
        HStack(spacing: 14) {
            legendItem(colors["physical"]!, T("harm.physical"))
            legendItem(colors["dependence"]!, T("harm.dependence"))
            legendItem(colors["social"]!, T("harm.social"))
        }
        .font(.tako(.caption, weight: .semibold))
    }

    private func legendItem(_ c: Color, _ t: String) -> some View {
        HStack(spacing: 5) { RoundedRectangle(cornerRadius: 3).fill(c).frame(width: 12, height: 12); Text(t) }
    }

    private var filters: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack { Image(systemName: "magnifyingglass").foregroundStyle(p.secondary); TextField(T("common.search"), text: $q) }
                .padding(12).glassCard(radius: 20)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    TakoChip(text: TL("Courantes", "Common"), selected: onlyCommon && category == nil) { onlyCommon = true; category = nil }
                    TakoChip(text: TL("Toutes", "All"), selected: !onlyCommon && category == nil) { onlyCommon = false; category = nil }
                    ForEach(catalog.categories.keys.sorted(), id: \.self) { k in
                        TakoChip(text: "\(catalog.categoryEmoji(k)) \(catalog.categories[k]?.label ?? k)", selected: category == k) {
                            category = category == k ? nil : k
                        }
                    }
                }
            }
        }
    }

    // MARK: 1. Classement (barres empilées)

    private var ranking: some View {
        let list = pool.sorted { value($0, criterion) > value($1, criterion) }.prefix(onlyCommon && category == nil && q.isEmpty ? 30 : 40)
        return VStack(alignment: .leading, spacing: 10) {
            Picker("", selection: $criterion) {
                Text(T("harm.total")).tag(Criterion.total); Text(T("harm.physical")).tag(Criterion.physical)
                Text(T("harm.dependence")).tag(Criterion.dependence); Text(T("harm.social")).tag(Criterion.social)
            }
            .pickerStyle(.segmented)

            let maxV: Double = criterion == .total ? 300 : 100
            VStack(spacing: 6) {
                ForEach(Array(list)) { s in
                    let parts: [(String, Double)] = criterion == .total
                        ? [("physical", s.harm.physical), ("dependence", s.harm.dependence), ("social", s.harm.social)]
                        : [(criterion.rawValue, value(s, criterion))]
                    Button { selected = selected == s ? nil : s } label: {
                        HStack(spacing: 8) {
                            Text(s.name).font(.tako(.caption, weight: selected == s ? .bold : .regular))
                                .lineLimit(1).minimumScaleFactor(0.7)
                                .frame(width: 104, alignment: .trailing)
                            GeometryReader { g in
                                HStack(spacing: 0) {
                                    ForEach(parts, id: \.0) { part in
                                        Rectangle().fill(colors[part.0] ?? p.accent)
                                            .frame(width: max(0, g.size.width * part.1 / maxV))
                                    }
                                }
                                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                            }
                            .frame(height: 14)
                            Text("\(Int(value(s, criterion)))").font(.tako(.caption2, weight: .bold)).monospacedDigit()
                                .frame(width: 28, alignment: .trailing)
                        }
                        .opacity(selected == nil || selected == s ? 1 : 0.4)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(14)
            .glassCard()
            if list.isEmpty { EmptyStateView(icon: "magnifyingglass", title: TL("Aucune substance", "No substance")) }
        }
    }

    // MARK: 2. Carte dépendance × toxicité

    private var map: some View {
        let list = pool.prefix(250)
        return VStack(alignment: .leading, spacing: 8) {
            Chart {
                RectangleMark(xStart: .value("x", 50), xEnd: .value("x", 100), yStart: .value("y", 50), yEnd: .value("y", 100))
                    .foregroundStyle(Color.red.opacity(0.08))
                ForEach(Array(list)) { s in
                    PointMark(x: .value(T("harm.dependence"), s.harm.dependence), y: .value(T("harm.physical"), s.harm.physical))
                        .symbolSize(40 + s.harm.social * 6)
                        .foregroundStyle(catalog.categoryColor(s.category).opacity(selected == nil || selected == s ? 0.85 : 0.3))
                        .annotation(position: .top, spacing: 2) {
                            if list.count <= 40 || selected == s {
                                Text(s.name).font(.system(size: 9, weight: .semibold)).foregroundStyle(p.foreground.opacity(0.8))
                            }
                        }
                }
            }
            .chartXScale(domain: 0...100)
            .chartYScale(domain: 0...100)
            .chartXAxisLabel(T("harm.dependence") + " →")
            .chartYAxisLabel(T("harm.physical") + " →")
            .chartOverlay { proxy in
                GeometryReader { _ in
                    Rectangle().fill(.clear).contentShape(Rectangle())
                        .onTapGesture { loc in
                            guard let (x, y): (Double, Double) = proxy.value(at: loc) else { return }
                            selected = list.min { hypot($0.harm.dependence - x, $0.harm.physical - y) < hypot($1.harm.dependence - x, $1.harm.physical - y) }
                        }
                }
            }
            .frame(height: 360)
            .padding(14)
            .glassCard()
            Text(TL("Plus un point est à droite, plus la substance rend dépendant ; plus il est haut, plus elle est toxique pour le corps. La taille du point montre les dommages pour l'entourage et la société. Touche un point pour le détail.",
                    "Further right = more addictive; higher = more toxic to the body. Point size shows harm to others and society. Tap a point for details."))
                .font(.tako(.caption)).foregroundStyle(p.secondary)
        }
    }

    // MARK: 3. Familles

    private struct FamilyRow: Identifiable {
        var id: String { key }
        var key: String
        var label: String
        var physical: Double
        var dependence: Double
        var social: Double
        var total: Double { physical + dependence + social }
    }

    private var familyRows: [FamilyRow] {
        var out: [FamilyRow] = []
        for (k, v) in Dictionary(grouping: catalog.substances, by: { $0.category }) {
            let n = Double(v.count)
            var ph = 0.0, de = 0.0, so = 0.0
            for s in v { ph += s.harm.physical; de += s.harm.dependence; so += s.harm.social }
            out.append(FamilyRow(key: k, label: "\(catalog.categoryEmoji(k)) \(catalog.categories[k]?.label ?? k)",
                                 physical: ph / n, dependence: de / n, social: so / n))
        }
        return out.sorted { $0.total > $1.total }
    }

    private var familiesChart: some View {
        let rows = familyRows
        let cPh = colors["physical"]!, cDe = colors["dependence"]!, cSo = colors["social"]!
        return Chart(rows) { g in
            BarMark(x: .value("v", g.physical), y: .value("f", g.label)).foregroundStyle(cPh)
            BarMark(x: .value("v", g.dependence), y: .value("f", g.label)).foregroundStyle(cDe)
            BarMark(x: .value("v", g.social), y: .value("f", g.label)).foregroundStyle(cSo)
                .annotation(position: .trailing) { Text(String(Int(g.total))).font(.tako(.caption2, weight: .bold)) }
        }
        .chartXScale(domain: 0...240)
        .frame(height: CGFloat(rows.count) * 34 + 30)
    }

    private var families: some View {
        VStack(alignment: .leading, spacing: 8) {
            familiesChart
                .padding(14)
                .glassCard()
            Text(TL("Moyenne des trois critères pour toutes les substances de chaque famille. Une moyenne cache de grands écarts : regarde chaque substance.",
                    "Average of the three criteria across each family. Averages hide big differences: check each substance."))
                .font(.tako(.caption)).foregroundStyle(p.secondary)
        }
    }

    // MARK: 4. Comparer (radar)

    private var comparer: some View {
        VStack(alignment: .leading, spacing: 12) {
            if compare.isEmpty {
                Text(TL("Choisis jusqu'à 3 substances dans la liste.", "Pick up to 3 substances from the list.")).font(.tako(.subheadline)).foregroundStyle(p.secondary)
            }
            HarmRadar(items: compare.map { ($0.name, catalog.categoryColor($0.category), [$0.harm.physical, $0.harm.dependence, $0.harm.social]) })
                .frame(height: 280)
                .padding(14)
                .glassCard()
            ForEach(compare) { s in
                HStack {
                    Circle().fill(catalog.categoryColor(s.category)).frame(width: 10, height: 10)
                    Text(s.name).font(.tako(.subheadline, weight: .bold))
                    Spacer()
                    Text("\(Int(s.harm.physical)) · \(Int(s.harm.dependence)) · \(Int(s.harm.social))").font(.tako(.caption)).monospacedDigit()
                    Button { compare.removeAll { $0 == s } } label: { Image(systemName: "xmark.circle.fill") }.foregroundStyle(p.secondary)
                }
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 120), spacing: 8)], spacing: 8) {
                ForEach(pool.prefix(60)) { s in
                    let on = compare.contains(s)
                    TakoChip(text: "\(catalog.categoryEmoji(s.category)) \(s.name)", selected: on) {
                        if on { compare.removeAll { $0 == s } } else if compare.count < 3 { compare.append(s) } else { compare = Array(compare.dropFirst()) + [s] }
                    }
                }
            }
        }
    }

    // MARK: Détail

    private func detail(_ s: Substance) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("\(catalog.categoryEmoji(s.category)) \(s.name)").font(.tako(.headline))
                Spacer()
                Button { selected = nil } label: { Image(systemName: "xmark.circle.fill") }.foregroundStyle(p.secondary)
            }
            HStack(spacing: 16) {
                HarmRadar(items: [(s.name, catalog.categoryColor(s.category), [s.harm.physical, s.harm.dependence, s.harm.social])], showLabels: false)
                    .frame(width: 120, height: 120)
                VStack(alignment: .leading, spacing: 8) {
                    gauge(T("harm.physical"), s.harm.physical, colors["physical"]!)
                    gauge(T("harm.dependence"), s.harm.dependence, colors["dependence"]!)
                    gauge(T("harm.social"), s.harm.social, colors["social"]!)
                }
            }
            let rank = (catalog.substances.sorted { value($0, .total) > value($1, .total) }.firstIndex(of: s) ?? 0) + 1
            Text(TL("\(rank)ᵉ sur \(catalog.substances.count) au score total.", "#\(rank) of \(catalog.substances.count) by total score."))
                .font(.tako(.caption)).foregroundStyle(p.secondary)
            HStack {
                NavigationLink(value: AppPage.substance(s.slug)) { Label(TL("Voir la fiche", "Open card"), systemImage: "doc.text") }.buttonStyle(.glass)
                Button { if !compare.contains(s) { compare = Array((compare + [s]).suffix(3)) }; mode = .compare } label: {
                    Label(TL("Comparer", "Compare"), systemImage: "square.split.2x1")
                }.buttonStyle(.glass)
            }
        }
        .padding(16)
        .glassCard()
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }

    private func gauge(_ label: String, _ v: Double, _ c: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack { Text(label).font(.tako(.caption)); Spacer(); Text("\(Int(v))").font(.tako(.caption, weight: .bold)).monospacedDigit() }
            ProgressBar(value: v, color: c)
        }
    }

    private var method: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(TL("Comment lire ces scores", "How to read these scores")).font(.tako(.headline))
            Text(TL("• Toxicité physique : dommages aigus et chroniques pour le corps, risque de surdose.\n• Dépendance : intensité du plaisir, dépendance psychique et physique, sevrage.\n• Dommages sociaux : entourage, violences, coûts pour la santé et la société.\n\nScores de 0 à 100, inspirés des travaux de David Nutt (Lancet 2007, 2010) et adaptés par TakoLogs. Ils décrivent des tendances moyennes : le contexte, la dose, le mélange et la pureté changent tout.",
                    "• Physical harm: acute and chronic body damage, overdose risk.\n• Dependence: pleasure, psychological and physical dependence, withdrawal.\n• Social harm: people around you, violence, health and social costs.\n\nScores 0–100, inspired by David Nutt's work (Lancet 2007, 2010) and adapted by TakoLogs. They describe average trends: context, dose, mixing and purity change everything."))
                .font(.tako(.caption)).foregroundStyle(p.secondary)
        }
        .padding(16)
        .glassCard()
    }
}

// MARK: - Radar 3 axes

struct HarmRadar: View {
    let items: [(name: String, color: Color, values: [Double])]
    var showLabels = true
    @Environment(\.palette) private var p
    @State private var t: CGFloat = 0

    var body: some View {
        Canvas { ctx, size in
            let c = CGPoint(x: size.width / 2, y: size.height / 2 + (showLabels ? 6 : 0))
            let r = min(size.width, size.height) / 2 - (showLabels ? 34 : 6)
            let axes = 3
            func point(_ i: Int, _ v: Double) -> CGPoint {
                let a = CGFloat(i) / CGFloat(axes) * 2 * .pi - .pi / 2
                return CGPoint(x: c.x + r * CGFloat(v / 100) * cos(a), y: c.y + r * CGFloat(v / 100) * sin(a))
            }
            for ring in [25.0, 50, 75, 100] {
                var path = Path()
                for i in 0...axes { let pt = point(i % axes, ring); i == 0 ? path.move(to: pt) : path.addLine(to: pt) }
                ctx.stroke(path, with: .color(p.secondary.opacity(0.25)), lineWidth: 1)
            }
            for i in 0..<axes {
                var path = Path(); path.move(to: c); path.addLine(to: point(i, 100))
                ctx.stroke(path, with: .color(p.secondary.opacity(0.25)), lineWidth: 1)
            }
            if showLabels {
                let labels = [T("harm.physical"), T("harm.dependence"), T("harm.social")]
                for i in 0..<axes {
                    let pt = point(i, 118)
                    ctx.draw(Text(labels[i]).font(.caption2.weight(.semibold)).foregroundColor(p.secondary), at: pt)
                }
            }
            for item in items {
                var path = Path()
                for i in 0...axes {
                    let pt = point(i % axes, item.values[i % axes] * Double(t))
                    i == 0 ? path.move(to: pt) : path.addLine(to: pt)
                }
                ctx.fill(path, with: .color(item.color.opacity(0.25)))
                ctx.stroke(path, with: .color(item.color), style: StrokeStyle(lineWidth: 2.5, lineJoin: .round))
            }
        }
        .onAppear { withAnimation(.spring(response: 0.9, dampingFraction: 0.75)) { t = 1 } }
        .accessibilityElement()
        .accessibilityLabel(items.map { "\($0.name) : \($0.values.map { String(Int($0)) }.joined(separator: ", "))" }.joined(separator: " ; "))
    }
}
