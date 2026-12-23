import SwiftUI

/// Lot 03 : calculs partagés pour résumer une session (liste des Logs, accueil, détail).
/// Une seule source pour la courbe et les cumuls, pour que toutes les pages affichent la même chose.
enum SessionSummary {

    /// Courbe théorique de la session (estimation à partir des fiches, pas une mesure dans le corps).
    static func curve(_ exp: Experience, catalog: Catalog, count: Int = 64) -> (points: [Double], start: Date, end: Date)? {
        let items: [(Ingestion, Substance?, CurveParams)] = exp.sortedIngestions.map { i in
            let s = catalog.find(name: i.substanceName)
            return (i, s, i.curveParams(s))
        }
        guard let start = items.map({ $0.0.ingestionTime }).min(),
              let end = items.map({ $0.0.ingestionTime.addingTimeInterval($0.2.total * 60) }).max(), end > start else { return nil }
        let amps = CurveMath.normalize(items.map { catalog.amplitude($0.1, dose: $0.0.dose, unit: $0.0.doseUnit, route: $0.0.route) })
        let ci = zip(items, amps).map { CurveMath.Item(start: $0.0.ingestionTime, params: $0.2, amplitude: $1) }
        return (CurveMath.samples(ci, from: start, to: end, count: count), start, end)
    }

    struct Total: Identifiable {
        var id: String { key }
        var key: String
        var name: String
        var ingestion: Ingestion      // première prise (pour l'emoji et la couleur)
        var substance: Substance?
        var count: Int
        var total: Double?            // nil si une prise n'a pas de dose
        var unit: String
        var mixedUnits: Bool
    }

    /// Dose cumulée enregistrée par substance (dans l'ordre de première prise).
    static func totals(_ exp: Experience, catalog: Catalog) -> [Total] {
        var out: [Total] = []
        for ing in exp.sortedIngestions {
            let s = catalog.find(name: ing.substanceName)
            let key = (s?.slug ?? ing.substanceName).lowercased()
            if let i = out.firstIndex(where: { $0.key == key }) {
                out[i].count += 1
                if out[i].unit.lowercased() != ing.doseUnit.lowercased() { out[i].mixedUnits = true }
                if let t = out[i].total, let d = ing.dose { out[i].total = t + d } else { out[i].total = nil }
            } else {
                out.append(Total(key: key, name: ing.substanceName, ingestion: ing, substance: s, count: 1,
                                 total: ing.dose, unit: ing.doseUnit, mixedUnits: false))
            }
        }
        return out
    }

    static func totalText(_ t: Total) -> String {
        guard !t.mixedUnits, let total = t.total else { return "\(t.count)×" }
        return "\(fmtNumber(total)) \(t.unit)" + (t.count > 1 ? " (\(t.count)×)" : "")
    }

    /// Lot 05 : couleur de la courbe d'une session (couleur de la substance s'il n'y en a qu'une et si le réglage est actif).
    @MainActor
    static func curveColor(_ exp: Experience, catalog: Catalog, prefs: UserPrefs, fallback: Color) -> Color {
        guard AppSettings.shared.v.curveSubstanceColor else { return fallback }
        let t = totals(exp, catalog: catalog)
        guard t.count == 1 else { return fallback }
        return prefs.color(for: t[0].ingestion, substance: t[0].substance, fallback: fallback)
    }

    /// Durée lisible : « 1 h 20 », « 45 min ».
    static func durationText(_ seconds: TimeInterval) -> String {
        let m = Int((seconds / 60).rounded())
        if m < 60 { return "\(m) min" }
        let h = m / 60, r = m % 60
        return r == 0 ? "\(h) h" : "\(h) h \(String(format: "%02d", r))"
    }
}

// MARK: - Courbes aux couleurs des substances (passe 5)

extension SessionSummary {
    struct CurveSeries: Identifiable {
        var id: String
        var points: [Double]
        var color: Color
    }

    /// Réglages avancés › « Unifier les courbes avec la couleur du thème ».
    @MainActor static var unified: Bool { !AppSettings.shared.v.curveSubstanceColor }

    /// Une courbe par substance (mêmes amplitudes relatives que la courbe cumulée), à la couleur de la substance.
    @MainActor
    static func series(_ ings: [(Ingestion, Substance?)], from: Date, to: Date, catalog: Catalog, prefs: UserPrefs,
                       fallback: Color, count: Int = 64) -> [CurveSeries] {
        guard to > from, !ings.isEmpty else { return [] }
        let amps = CurveMath.normalize(ings.map { catalog.amplitude($0.1, dose: $0.0.dose, unit: $0.0.doseUnit, route: $0.0.route) })
        var keys: [String] = []
        var items: [String: [CurveMath.Item]] = [:]
        var first: [String: (Ingestion, Substance?)] = [:]
        for (i, pair) in ings.enumerated() {
            let key = (pair.1?.slug ?? pair.0.substanceName).lowercased()
            if items[key] == nil { keys.append(key); first[key] = pair }
            items[key, default: []].append(CurveMath.Item(start: pair.0.ingestionTime, params: pair.0.curveParams(pair.1), amplitude: amps[i]))
        }
        return keys.compactMap { k in
            guard let f = first[k], let its = items[k] else { return nil }
            return CurveSeries(id: k, points: CurveMath.samples(its, from: from, to: to, count: count),
                               color: prefs.color(for: f.0, substance: f.1, fallback: fallback))
        }
    }

    /// Courbes d'une session en cours.
    @MainActor
    static func series(_ live: LiveSession, catalog: Catalog, prefs: UserPrefs, fallback: Color, count: Int = 48) -> [CurveSeries] {
        series(live.items.map { ($0.ingestion, $0.substance) }, from: live.start, to: live.end, catalog: catalog, prefs: prefs, fallback: fallback, count: count)
    }

    /// Courbes d'une session du journal, mises en cache (liste des Logs : calcul une seule fois par version de la session).
    @MainActor private static var cache: [String: (combined: [Double], series: [CurveSeries], start: Date, end: Date)] = [:]

    @MainActor
    static func cachedCurves(_ exp: Experience, catalog: Catalog, prefs: UserPrefs, fallback: Color, count: Int = 48)
        -> (combined: [Double], series: [CurveSeries], start: Date, end: Date)? {
        let key = "\(exp.id)|\(exp.ingestions.hashValue)|\(prefs.version)|\(catalog.version)|\(unified)|\(fallback)|\(count)"
        if let hit = cache[key] { return hit }
        guard let c = curve(exp, catalog: catalog, count: count) else { return nil }
        let pairs = exp.sortedIngestions.map { ($0, catalog.find(name: $0.substanceName)) }
        let v = (combined: c.points, series: series(pairs, from: c.start, to: c.end, catalog: catalog, prefs: prefs, fallback: fallback, count: count),
                 start: c.start, end: c.end)
        if cache.count > 2000 { cache.removeAll(keepingCapacity: true) }
        cache[key] = v
        return v
    }
}

/// Courbe de session : une couleur par substance, ou la couleur du thème si l'unification est activée.
struct TakoSessionCurve: View {
    var combined: [Double]
    var series: [SessionSummary.CurveSeries]
    var nowFraction: Double
    var showNow: Bool = true
    var accent: Color
    @Environment(\.palette) private var p

    var body: some View {
        if SessionSummary.unified || series.isEmpty {
            SessionCurveView(points: combined, nowFraction: nowFraction, accent: accent, showNow: showNow)
        } else if series.count == 1, let s = series.first {
            SessionCurveView(points: combined, nowFraction: nowFraction, accent: s.color, showNow: showNow)
        } else {
            GeometryReader { geo in
                let x = geo.size.width * CGFloat(min(max(nowFraction, 0), 1))
                ZStack(alignment: .topLeading) {
                    ForEach(series) { s in
                        SessionCurveShape(points: s.points, closed: true)
                            .fill(LinearGradient(colors: [s.color.opacity(0.30), s.color.opacity(0.02)], startPoint: .top, endPoint: .bottom))
                        SessionCurveShape(points: s.points)
                            .stroke(s.color, style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
                    }
                    if showNow {
                        Rectangle().fill(p.foreground.opacity(0.75)).frame(width: 1.5, height: geo.size.height).offset(x: x - 0.75)
                    }
                }
            }
        }
    }
}
