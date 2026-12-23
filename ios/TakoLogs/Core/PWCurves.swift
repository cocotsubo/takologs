import Foundation

// MARK: - 60.0 : une courbe propre à chaque substance, par voie (PsychonautWiki)
//
// Avant la 60.0, beaucoup de fiches partageaient les durées types de leur catégorie
// (tous les dissociatifs avaient la même courbe). `pw-durations.json` reprend, pour chaque
// fiche reconnue sur PsychonautWiki, les durées publiées PAR VOIE : délai (onset), montée
// (comeup), pic (peak), descente (offset), total et après-effets (afterglow), en minutes.
// Source : api.psychonautwiki.org — contenu sous licence CC BY-SA 4.0.
// Les fiches absentes de PsychonautWiki gardent leurs durées d'origine.

enum PWCurves {
    struct Phases: Decodable, Hashable, Sendable {
        var onset: [Double]?
        var comeup: [Double]?
        var peak: [Double]?
        var offset: [Double]?
        var total: [Double]?
        var after: [Double]?
    }
    struct Entry: Decodable, Hashable, Sendable {
        var pw: String
        var url: String?
        var roas: [String: Phases]?
        var tolerance: [String: String]?
        var cross: [String]?
        var dangerous: [String]?
        var unsafe: [String]?
        var uncertain: [String]?
    }
    private struct File: Decodable { var source: String?; var substances: [String: Entry] }

    static let attribution = "PsychonautWiki · CC BY-SA 4.0"

    /// Fiches par slug (chargé une fois, à la première demande).
    static let table: [String: Entry] = {
        guard let url = Bundle.main.url(forResource: "pw-durations", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let f = try? JSONDecoder().decode(File.self, from: data) else { return [:] }
        return f.substances
    }()

    /// Voies voisines quand la voie exacte n'est pas documentée.
    private static let neighbours: [String: [String]] = [
        "Fumée": ["Vaporisée", "Inhalée"], "Vaporisée": ["Fumée", "Inhalée"], "Inhalée": ["Vaporisée", "Fumée"],
        "Sublinguale": ["Buccale"], "Buccale": ["Sublinguale"],
        "Intramusculaire": ["Sous-cutanée"], "Sous-cutanée": ["Intramusculaire"],
    ]
    private static let preferred = ["Orale", "Insufflée", "Fumée", "Vaporisée", "Sublinguale", "Inhalée",
                                    "Buccale", "Intraveineuse", "Intramusculaire", "Rectale", "Transdermique"]

    private static func mid(_ a: [Double]?) -> Double? {
        guard let a, let first = a.first else { return nil }
        return a.count >= 2 ? (first + a[1]) / 2 : first
    }

    /// Jalons de courbe à partir des phases PsychonautWiki (comme PW Journal : délai → montée → pic → descente).
    static func params(_ ph: Phases) -> CurveParams? {
        if let on = mid(ph.onset), let cu = mid(ph.comeup), let pk = mid(ph.peak), let off = mid(ph.offset) {
            let onset = max(on, 0)
            let peakStart = onset + max(cu, 0.5)
            let peakEnd = peakStart + max(pk, 0.5)
            return CurveParams(onset: onset, peakStart: peakStart, peakEnd: peakEnd, total: peakEnd + max(off, 0.5))
        }
        if let total = ph.total, !total.isEmpty {
            return CurveParams.from(onsetMin: ph.onset ?? [0], peakMin: ph.peak ?? [], totalMin: total)
        }
        return nil
    }

    /// Voie retenue pour une fiche quand aucune voie n'est précisée.
    static func defaultRoute(_ e: Entry, hint: String?) -> String? {
        guard let roas = e.roas, !roas.isEmpty else { return nil }
        if let hint, roas[hint] != nil { return hint }
        return preferred.first { roas[$0] != nil } ?? roas.keys.sorted().first
    }

    /// Phases documentées pour `slug` et `route` (voie exacte, voisine, puis voie par défaut).
    static func phases(slug: String, route: String?, hint: String? = nil) -> (route: String, phases: Phases)? {
        guard let e = table[slug], let roas = e.roas, !roas.isEmpty else { return nil }
        if let route {
            let r = Route.normalize(route)
            if let ph = roas[r] { return (r, ph) }
            for n in neighbours[r] ?? [] { if let ph = roas[n] { return (n, ph) } }
        }
        guard let d = defaultRoute(e, hint: hint), let ph = roas[d] else { return nil }
        return (d, ph)
    }

    static func curve(slug: String, route: String?, hint: String? = nil) -> CurveParams? {
        guard let p = phases(slug: slug, route: route, hint: hint) else { return nil }
        return params(p.phases)
    }
}

extension Substance {
    /// 60.0 : courbe pour une voie donnée — durées PsychonautWiki de la voie si elles existent, sinon la fiche.
    func curve(route: String?) -> CurveParams {
        PWCurves.curve(slug: slug, route: route, hint: doses.first.map { Route.normalize($0.route) })
            ?? CurveParams.from(onsetMin: duration.onsetMin, peakMin: duration.peakMin, totalMin: duration.totalMin)
    }
    /// Voies documentées sur PsychonautWiki pour cette fiche (pour le sélecteur de la fiche).
    var pwRoutes: [String] {
        guard let roas = PWCurves.table[slug]?.roas else { return [] }
        let order = Route.all
        return roas.keys.sorted { (order.firstIndex(of: $0) ?? 99) < (order.firstIndex(of: $1) ?? 99) }
    }
    var pwEntry: PWCurves.Entry? { PWCurves.table[slug] }
}

extension CurveParams {
    /// 60.0 : prise étalée sur `minutes` (ex. un verre bu de 21 h à 21 h 30).
    /// Somme de petites prises réparties sur l'intervalle : le pic commence plus tard,
    /// la fin recule d'autant, le plateau se raccourcit (il disparaît si l'intervalle dépasse le pic).
    func spread(by minutes: Double) -> CurveParams {
        guard minutes > 0.5 else { return self }
        let ps = peakStart + minutes
        return CurveParams(onset: onset, peakStart: ps, peakEnd: max(peakEnd, ps), total: total + minutes)
    }
}

extension Ingestion {
    /// Durée de la prise en minutes (0 = prise ponctuelle).
    var spreadMinutes: Double {
        guard let end = endTime else { return 0 }
        return max(0, end.timeIntervalSince(ingestionTime) / 60)
    }
    /// 60.0 : jalons propres à la substance, à la voie et à la durée de la prise.
    func curveParams(_ s: Substance?) -> CurveParams {
        (s?.curve(route: route) ?? .fallback).spread(by: spreadMinutes)
    }
}
