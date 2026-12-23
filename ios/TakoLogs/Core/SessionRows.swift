import SwiftUI

/// Passe 12 : tout ce qu'affiche une ligne de la liste des sessions, calculé une seule fois puis gardé en mémoire.
/// Le défilement ne fait plus que dessiner : ni tri, ni recherche de fiche, ni date, ni courbe à recalculer.
struct SessionRowModel: Equatable, Identifiable {
    struct Line: Equatable { var points: [Double]; var color: Color }
    struct Curve: Equatable { var lines: [Line]; var start: Date; var end: Date }
    var id: String
    var title: String
    var favorite: Bool
    var stars: String
    var date: String
    var location: String
    var totals: String
    var curve: Curve?
}

@MainActor
enum SessionRows {
    /// Réglages dont dépend l'affichage : si l'un change, les lignes sont recalculées.
    private struct Context: Equatable {
        var prefs: Int, catalog: Int, unified: Bool, lang: Lang, accent: Color
    }
    private static var context: Context?
    private static var cache: [String: (exp: Experience, row: SessionRowModel)] = [:]

    static func row(_ exp: Experience, catalog: Catalog, prefs: UserPrefs, accent: Color) -> SessionRowModel {
        let ctx = Context(prefs: prefs.version, catalog: catalog.version, unified: SessionSummary.unified, lang: L10n.shared.lang, accent: accent)
        if ctx != context { context = ctx; cache.removeAll(keepingCapacity: true) }
        // Comparaison quasi gratuite tant que la session n'a pas changé (tableaux partagés en mémoire).
        if let hit = cache[exp.id], hit.exp == exp { return hit.row }
        let row = make(exp, catalog: catalog, prefs: prefs, accent: accent)
        cache[exp.id] = (exp, row)
        return row
    }

    private static func make(_ exp: Experience, catalog: Catalog, prefs: UserPrefs, accent: Color) -> SessionRowModel {
        let ings = exp.sortedIngestions
        let totals = SessionSummary.totals(exp, catalog: catalog)
        var curve: SessionRowModel.Curve?
        if let c = SessionSummary.curve(exp, catalog: catalog, count: 40) {
            let series = SessionSummary.unified ? [] :
                SessionSummary.series(ings.map { ($0, catalog.find(name: $0.substanceName)) }, from: c.start, to: c.end,
                                      catalog: catalog, prefs: prefs, fallback: accent, count: 40)
            let lines: [SessionRowModel.Line] = series.count > 1
                ? series.map { .init(points: $0.points, color: $0.color) }
                : [.init(points: c.points, color: series.first?.color ?? accent)]
            curve = .init(lines: lines, start: c.start, end: c.end)
        }
        let hasVape = ings.contains { $0.vapeTag != nil }
        let duration = curve.map { " · " + SessionSummary.durationText($0.end.timeIntervalSince($0.start)) } ?? ""
        return SessionRowModel(
            id: exp.id, title: exp.title, favorite: exp.favorite,
            stars: exp.feeling.map { String(repeating: "★", count: min(max($0, 0), 5)) } ?? "",
            date: L10n.shared.longDate(exp.experienceDate) + duration,
            location: exp.location,
            totals: totals.prefix(6).map { t in
                // 51.5 : la vape est affichée comme telle (elle est enregistrée en nicotine inhalée).
                hasVape && t.substance?.slug == "nicotine"
                    ? "💨 Vape \(SessionSummary.totalText(t))"
                    : "\(prefs.emoji(for: t.substance, name: t.name)) \(prefs.displayName(t.name, substance: t.substance)) \(SessionSummary.totalText(t))"
            }.joined(separator: "  ·  ") + (totals.count > 6 ? "  +\(totals.count - 6)" : ""),
            curve: curve)
    }
}

/// Courbes d'une ligne, dessinées en une seule passe.
struct RowCurveView: View, Equatable {
    let curve: SessionRowModel.Curve

    var body: some View {
        let now = Date()
        let live = now > curve.start && now < curve.end
        let fraction = now.timeIntervalSince(curve.start) / max(curve.end.timeIntervalSince(curve.start), 1)
        Canvas { g, size in
            let rect = CGRect(origin: .zero, size: size)
            for l in curve.lines {
                let strong = curve.lines.count == 1
                g.fill(SessionCurveShape(points: l.points, closed: true).path(in: rect),
                       with: .linearGradient(Gradient(colors: [l.color.opacity(strong ? 0.45 : 0.30), l.color.opacity(0.03)]),
                                             startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
                g.stroke(SessionCurveShape(points: l.points).path(in: rect), with: .color(l.color),
                         style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
            }
            if live, let c = curve.lines.first?.color {
                g.fill(Path(CGRect(x: size.width * fraction - 0.75, y: 0, width: 1.5, height: size.height)), with: .color(c))
            }
        }
    }
}

/// Recherche et filtres de la liste, hors du fil d'affichage. Les textes normalisés sont gardés d'une recherche à l'autre.
actor SessionSearch {
    static let shared = SessionSearch()
    private var texts: [String: (exp: Experience, text: String)] = [:]

    struct Query: Equatable {
        var text = ""
        var favorites = false
        var days = 0
        var substance = ""
        var minHours = 0.0
    }

    func run(_ q: Query, in all: [Experience], names: [String: String], catalog: Catalog) -> [Experience] {
        let needle = norm(q.text)
        let from = q.days > 0 ? Date().addingTimeInterval(-Double(q.days) * 86400) : nil
        let sub = q.substance.lowercased()
        return all.filter { e in
            if q.favorites && !e.favorite { return false }
            if let from, e.experienceDate < from && !(e.ingestions.contains { $0.ingestionTime >= from }) { return false }
            if !sub.isEmpty && !e.ingestions.contains(where: { $0.substanceName.lowercased() == sub }) { return false }
            if q.minHours > 0 {
                let times = e.ingestions.map(\.ingestionTime)
                let end = e.ingestions.map { $0.ingestionTime.addingTimeInterval($0.curveParams(catalog.find(name: $0.substanceName)).total * 60) }.max()
                let span = (end ?? e.experienceDate).timeIntervalSince(times.min() ?? e.experienceDate)
                if span < q.minHours * 3600 { return false }
            }
            return needle.isEmpty || text(of: e).contains(needle) || e.ingestions.contains { norm(names[$0.substanceName] ?? "").contains(needle) }
        }
    }

    /// Titre, notes, lieu, notes horodatées, compte rendu, substances.
    private func text(of e: Experience) -> String {
        if let hit = texts[e.id], hit.exp == e { return hit.text }
        var parts = [e.title, e.notes, e.location]
        parts += e.timedNotes.map(\.text)
        parts += e.report.values
        for i in e.ingestions { parts.append(i.substanceName); parts.append(i.notes) }
        let t = norm(parts.joined(separator: "\n"))
        texts[e.id] = (e, t)
        return t
    }
}
