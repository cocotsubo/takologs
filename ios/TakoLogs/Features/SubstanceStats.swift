import SwiftUI
import Charts

/// Lot 04 : statistiques personnelles dans la fiche d'une substance (calculées à partir de ton journal uniquement).
struct SubstancePersonalStats: View {
    let substance: Substance
    @EnvironmentObject private var journal: JournalStore
    @EnvironmentObject private var catalog: Catalog
    @EnvironmentObject private var prefs: UserPrefs
    @EnvironmentObject private var router: Router
    @Environment(\.palette) private var p

    private var ings: [Ingestion] {
        journal.allIngestions.filter { i in
            i.slug == substance.slug || catalog.find(name: i.substanceName)?.slug == substance.slug
        }.sorted { $0.ingestionTime < $1.ingestionTime }
    }

    var body: some View {
        let list = ings
        let color = prefs.color(for: substance, name: substance.name, fallback: catalog.categoryColor(substance.category))
        if !list.isEmpty {
            let sessions = Array(Set(list.compactMap(\.experienceId)))
            let units = Set(list.compactMap { $0.dose == nil ? nil : $0.doseUnit.lowercased() })
            let doses = list.compactMap(\.dose)
            VStack(alignment: .leading, spacing: 12) {
                Label(TL("Mes statistiques", "My stats"), systemImage: "chart.bar.xaxis").font(.tako(.headline))
                HStack(spacing: 10) {
                    StatTile(value: "\(sessions.count)", label: TL("sessions", "sessions"), icon: "book.closed.fill")
                    StatTile(value: "\(list.count)", label: TL("prises", "doses"), icon: "pills.fill")
                    if units.count == 1, !doses.isEmpty, let u = units.first {
                        StatTile(value: "\(fmtNumber(doses.reduce(0, +) / Double(doses.count))) \(u)", label: TL("dose moyenne", "average dose"), icon: "scalemass.fill")
                    }
                }
                if let first = list.first?.ingestionTime, let last = list.last?.ingestionTime {
                    Text(TL("Première fois : \(L10n.shared.longDate(first)) · dernière : \(L10n.shared.longDate(last))",
                            "First time: \(L10n.shared.longDate(first)) · last: \(L10n.shared.longDate(last))"))
                        .font(.tako(.caption)).foregroundStyle(p.secondary)
                }
                // Tendance : prises par mois sur 6 mois.
                let months = monthly(list)
                Chart(months, id: \.0) { m in
                    BarMark(x: .value("m", m.0, unit: .month), y: .value("n", m.1)).foregroundStyle(color.gradient).cornerRadius(4)
                }
                .frame(height: 90)
                .chartYAxis(.hidden)
                // Dernières sessions
                let recent = journal.experiences.filter { e in sessions.contains(e.id) }.prefix(4)
                ForEach(Array(recent)) { e in
                    Button {
                        router.tab = .logs
                        router.logsPath = NavigationPath()
                        router.logsPath.append(e.id)
                    } label: {
                        HStack {
                            Text(e.title).font(.tako(.footnote, weight: .semibold)).lineLimit(1)
                            Spacer()
                            Text(L10n.shared.longDate(e.experienceDate)).font(.tako(.caption2)).foregroundStyle(p.secondary)
                            Image(systemName: "chevron.right").font(.tako(.caption2)).foregroundStyle(p.secondary)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                Text(TL("Ces chiffres viennent seulement de ce que tu as noté. Ils ne disent rien d’une dose « sûre ».",
                        "These numbers only come from what you logged. They say nothing about a “safe” dose."))
                    .font(.tako(.caption2)).foregroundStyle(p.secondary)
            }
            .padding(16).frame(maxWidth: .infinity, alignment: .leading).glassCard()
        }
    }

    private func monthly(_ list: [Ingestion]) -> [(Date, Int)] {
        let cal = Calendar.current
        let start = cal.date(from: cal.dateComponents([.year, .month], from: Date())) ?? Date()
        return (0..<6).reversed().compactMap { i -> (Date, Int)? in
            guard let m = cal.date(byAdding: .month, value: -i, to: start) else { return nil }
            return (m, list.filter { cal.isDate($0.ingestionTime, equalTo: m, toGranularity: .month) }.count)
        }
    }
}

/// Lot 04 : petite animation thématique autour du badge selon la famille (sobre, informative).
/// Éclairs pour les stimulants, « Zzz » pour les dépresseurs, spirales pour les psychédéliques…
struct CategoryAura: ViewModifier {
    let category: String
    @ObservedObject private var settings = AppSettings.shared
    @State private var phase = false

    private var symbol: String? {
        switch category {
        case "stimulant": return "bolt.fill"
        case "depressant", "opioid", "medication": return "zzz"
        case "psychedelic": return "hurricane"
        case "dissociative": return "snowflake"
        case "empathogen": return "heart.fill"
        case "cannabinoid": return "leaf.fill"
        case "nootropic": return "brain"
        default: return nil
        }
    }

    func body(content: Content) -> some View {
        content.overlay(alignment: .topTrailing) {
            if let symbol, settings.v.substanceAnimations, !settings.lite, !UIAccessibility.isReduceMotionEnabled {
                ZStack {
                    ForEach(0..<3, id: \.self) { i in
                        Image(systemName: symbol)
                            .font(.system(size: 9 + CGFloat(i) * 3, weight: .bold))
                            .foregroundStyle(.secondary)
                            .opacity(phase ? 0 : 0.85)
                            .offset(x: CGFloat(i) * 7 + (phase ? 6 : 0), y: phase ? -18 - CGFloat(i) * 6 : 0)
                            .animation(.easeOut(duration: 2.2).repeatForever(autoreverses: false).delay(Double(i) * 0.5), value: phase)
                    }
                }
                .offset(x: 10, y: -4)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
                .onAppear { phase = true }
            }
        }
    }
}

/// Lot 09 : récits publics liés à la substance (source et année toujours affichées).
struct SubstanceReportsCard: View {
    let substance: Substance
    @Environment(\.palette) private var p
    @Environment(\.openURL) private var openURL
    @State private var expanded: String?

    var body: some View {
        let list = ContentStore.shared.reports.filter { r in
            r.slug == substance.slug || norm(r.substance) == norm(substance.name) || norm(r.substance) == norm(substance.en?.name ?? "-")
        }.sorted { ($0.year ?? 0) > ($1.year ?? 0) }
        if !list.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Label(TL("Récits d’expériences (\(list.count))", "Experience reports (\(list.count))"), systemImage: "text.book.closed.fill").font(.tako(.headline))
                ForEach(list.prefix(5)) { r in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(r.title).font(.tako(.subheadline, weight: .semibold))
                        Text("\(r.source)\(r.year.map { " · \($0)" } ?? "")\(r.author.map { " · \($0)" } ?? "")")
                            .font(.tako(.caption)).foregroundStyle(p.secondary)
                        if let t = r.body ?? r.excerpt, !t.isEmpty {
                            Text(t).font(.tako(.footnote)).lineLimit(expanded == r.id ? nil : 3)
                                .onTapGesture { withAnimation(.smooth) { expanded = expanded == r.id ? nil : r.id } }
                        }
                        if let u = r.url, let url = URL(string: u) {
                            Button { openURL(url) } label: { Label(TL("Source", "Source"), systemImage: "arrow.up.right.square").font(.tako(.caption, weight: .bold)) }
                                .buttonStyle(.plain).foregroundStyle(p.accent)
                        }
                    }
                    .padding(.vertical, 4)
                }
                Text(TL("Le vécu d’une autre personne ne prédit pas le tien (dose, produit, contexte et corps différents).",
                        "Someone else’s experience doesn’t predict yours (different dose, product, setting and body)."))
                    .font(.tako(.caption2)).foregroundStyle(p.secondary)
            }
            .padding(16).frame(maxWidth: .infinity, alignment: .leading).glassCard()
        }
    }
}
