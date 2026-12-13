import Foundation

// MARK: - Modèle pharmacocinétique simplifié (identique au site TakoLogs)
//
// Une prise est décrite par 4 jalons (en minutes depuis la prise) :
//   onset      → début des effets
//   peakStart  → début du pic
//   peakEnd    → fin du pic
//   total      → fin de la durée totale
// L'intensité vaut 0.06 à l'onset, monte en "smoothstep" jusqu'à 1 au pic,
// reste à 1 pendant le plateau puis redescend en "smoothstep" jusqu'à 0.

public struct CurveParams: Codable, Hashable, Sendable {
    public var onset: Double
    public var peakStart: Double
    public var peakEnd: Double
    public var total: Double

    public init(onset: Double, peakStart: Double, peakEnd: Double, total: Double) {
        self.onset = onset
        self.peakStart = peakStart
        self.peakEnd = peakEnd
        self.total = total
    }

    /// Valeurs utilisées par le site quand la substance est inconnue.
    public static let fallback = CurveParams(onset: 30, peakStart: 90, peakEnd: 150, total: 240)

    /// Construit les jalons à partir des fourchettes [min, max] d'une fiche substance.
    public static func from(onsetMin: [Double], peakMin: [Double], totalMin: [Double]) -> CurveParams {
        func mid(_ a: [Double]) -> Double {
            guard a.count >= 2 else { return a.first ?? 0 }
            return (a[0] + a[1]) / 2
        }
        let onset = mid(onsetMin)
        let peakStart = mid(peakMin)
        let totalMid = mid(totalMin)
        let peakHi = peakMin.count >= 2 ? peakMin[1] : (peakMin.first ?? peakStart)
        let totalLo = totalMin.first ?? totalMid
        let peakEnd = min(max(peakStart + 1, (peakHi + totalLo) / 2), totalMid)
        return CurveParams(onset: onset, peakStart: peakStart, peakEnd: peakEnd, total: totalMid)
    }
}

public enum CurveMath {
    @inline(__always)
    public static func smooth(_ x: Double) -> Double {
        let c = min(max(x, 0), 1)
        return c * c * (3 - 2 * c)
    }

    /// Intensité 0…1 `t` minutes après la prise.
    public static func intensity(_ p: CurveParams, at t: Double) -> Double {
        if t <= 0 || t >= p.total { return 0 }
        if t < p.onset { return 0.06 * (t / max(p.onset, 1)) }
        if t < p.peakStart { return 0.06 + 0.94 * smooth((t - p.onset) / max(p.peakStart - p.onset, 1)) }
        if t <= p.peakEnd { return 1 }
        let n = (t - p.peakEnd) / max(p.total - p.peakEnd, 1)
        return max(0, 1 - smooth(n))
    }

    /// Une prise prête à être tracée.
    public struct Item: Sendable {
        public var start: Date
        public var params: CurveParams
        public var amplitude: Double
        public init(start: Date, params: CurveParams, amplitude: Double) {
            self.start = start
            self.params = params
            self.amplitude = amplitude
        }
        public var end: Date { start.addingTimeInterval(params.total * 60) }
    }

    /// Normalise les amplitudes pour que la plus forte vaille `ceiling` (0.88 sur le site).
    public static func normalize(_ amps: [Double], ceiling: Double = 0.88) -> [Double] {
        let m = max(amps.max() ?? 0, 1e-4)
        let k = ceiling / m
        return amps.map { $0 * k }
    }

    /// Valeur cumulée (somme des prises, bornée à 1) à l'instant `date`.
    public static func combined(_ items: [Item], at date: Date) -> Double {
        var sum = 0.0
        for it in items {
            let t = date.timeIntervalSince(it.start) / 60
            sum += intensity(it.params, at: t) * max(0.12, it.amplitude)
        }
        return min(1, sum)
    }

    /// Échantillonne la courbe cumulée entre `from` et `to`.
    public static func samples(_ items: [Item], from: Date, to: Date, count: Int = 48) -> [Double] {
        guard count > 1, to > from else { return Array(repeating: 0, count: max(count, 1)) }
        let span = to.timeIntervalSince(from)
        return (0..<count).map { i in
            let d = from.addingTimeInterval(span * Double(i) / Double(count - 1))
            return combined(items, at: d)
        }
    }

    /// Phase courante pour une prise : "pre", "onset", "peak", "offset", "done".
    public static func phase(_ p: CurveParams, minutesSince t: Double) -> String {
        if t < 0 { return "pre" }
        if t < p.onset { return "wait" }
        if t < p.peakStart { return "onset" }
        if t <= p.peakEnd { return "peak" }
        if t < p.total { return "offset" }
        return "done"
    }
}
