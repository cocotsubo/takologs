import Foundation

// MARK: - Modèle des courbes (aligné sur PsychonautWiki Journal / Piru)
//
// Les fiches donnent, comme PsychonautWiki, des DURÉES : délai (onset), durée du pic, durée totale.
// Comme PW Journal, une prise suit 4 phases successives :
//   délai   0 → onset          : rien ne se passe encore (intensité 0)
//   montée  onset → peakStart  : l'intensité monte jusqu'au pic
//   pic     peakStart → peakEnd: plateau
//   descente peakEnd → total   : retour à 0
// Les fiches n'ont pas de durée de montée / descente séparée : le temps restant
// (total − délai − pic) est partagé 1/4 montée, 3/4 descente, proportion moyenne
// observée sur PsychonautWiki (LSD, MDMA, cocaïne, kétamine, 2C-B…).
// Chaque durée est prise au milieu de sa fourchette, comme PW Journal par défaut.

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
    public static let fallback = CurveParams.from(onsetMin: [30], peakMin: [90], totalMin: [240])

    /// Part du temps hors délai et hors pic consacrée à la montée (le reste est la descente).
    public static let comeupShare = 0.25

    /// Construit les jalons à partir des fourchettes [min, max] d'une fiche substance.
    /// `peakMin` est la DURÉE du pic (sens PsychonautWiki), pas l'heure à laquelle il commence.
    public static func from(onsetMin: [Double], peakMin: [Double], totalMin: [Double]) -> CurveParams {
        func mid(_ a: [Double]) -> Double {
            guard a.count >= 2 else { return max(a.first ?? 0, 0) }
            return max((a[0] + a[1]) / 2, 0)
        }
        let total = max(mid(totalMin), 2)
        // Délai : au plus 40 % de la durée totale (fiches incohérentes, ex. antidépresseurs).
        let onset = min(mid(onsetMin), total * 0.4)
        let active = total - onset
        // Pic : au plus 70 % du temps actif, pour garder une montée et une descente visibles.
        let peak = min(max(mid(peakMin), 0), active * 0.7)
        let rest = active - peak
        let comeup = rest * comeupShare
        let peakStart = onset + max(comeup, 0.5)
        let peakEnd = min(peakStart + peak, total - 0.5)
        return CurveParams(onset: onset, peakStart: peakStart, peakEnd: max(peakEnd, peakStart), total: total)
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
        if t <= 0 || t >= p.total || t <= p.onset { return 0 }   // délai : rien encore, comme PW Journal
        if t < p.peakStart { return smooth((t - p.onset) / max(p.peakStart - p.onset, 0.5)) }
        if t <= p.peakEnd { return 1 }
        let n = (t - p.peakEnd) / max(p.total - p.peakEnd, 0.5)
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

    /// v51.3 : les amplitudes sont ABSOLUES (palier de dose de la fiche → 0…1, voir Catalog.amplitude).
    /// On ne les étire plus pour que la plus forte touche le haut : une dose légère reste basse.
    /// On réduit seulement, uniformément, si une prise dépasse `ceiling` (dose au-delà de « lourde »).
    public static func normalize(_ amps: [Double], ceiling: Double = 0.88) -> [Double] {
        let m = amps.max() ?? 0
        guard m > ceiling, m > 0 else { return amps }
        let k = ceiling / m
        return amps.map { $0 * k }
    }

    /// Valeur cumulée à l'instant `date`.
    /// v51.3 : union « probabiliste » 1 − Π(1 − aᵢ·Iᵢ) au lieu d'une somme coupée à 1 :
    /// deux prises qui se chevauchent montent plus haut qu'une seule, sans jamais écraser la courbe en plateau.
    public static func combined(_ items: [Item], at date: Date) -> Double {
        var rest = 1.0
        for it in items {
            let t = date.timeIntervalSince(it.start) / 60
            let v = intensity(it.params, at: t) * min(max(0.03, it.amplitude), 1)
            rest *= 1 - min(v, 0.995)
        }
        return min(1, max(0, 1 - rest))
    }

    /// Progression 0…1 dans la phase en cours (montée, pic ou descente) — pour l'afficher en %.
    public static func phaseProgress(_ p: CurveParams, minutesSince t: Double) -> Double {
        switch phase(p, minutesSince: t) {
        case "wait": return t / max(p.onset, 0.5)
        case "onset": return (t - p.onset) / max(p.peakStart - p.onset, 0.5)
        case "peak": return (t - p.peakStart) / max(p.peakEnd - p.peakStart, 0.5)
        case "offset": return (t - p.peakEnd) / max(p.total - p.peakEnd, 0.5)
        default: return 1
        }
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
