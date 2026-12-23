import Foundation
import SwiftUI

// MARK: - Modèles du catalogue (1 383 fiches issues du site)

struct DoseRange: Codable, Hashable {
    var route: String
    var threshold: Double
    var light: Double
    var common: Double
    var strong: Double
    var heavy: Double
    var unit: String

    enum CodingKeys: String, CodingKey { case route, threshold, light, common, strong, heavy, unit }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        route = (try? c.decodeIfPresent(String.self, forKey: .route)) ?? "Orale"
        threshold = c.lenientDouble(.threshold) ?? 0
        light = c.lenientDouble(.light) ?? 0
        common = c.lenientDouble(.common) ?? 0
        strong = c.lenientDouble(.strong) ?? 0
        heavy = c.lenientDouble(.heavy) ?? 0
        unit = (try? c.decodeIfPresent(String.self, forKey: .unit)) ?? "mg"
    }
}

extension DoseRange {
    /// Substances personnalisées : doses saisies par l'utilisateur.
    init(route: String, threshold: Double, light: Double, common: Double, strong: Double, heavy: Double, unit: String) {
        self.route = route; self.threshold = threshold; self.light = light
        self.common = common; self.strong = strong; self.heavy = heavy; self.unit = unit
    }
}

struct DurationRanges: Codable, Hashable {
    var onsetMin: [Double]
    var peakMin: [Double]
    var totalMin: [Double]
    var afterMin: [Double]?
}

struct EffectLists: Codable, Hashable {
    var positive: [String]
    var neutral: [String]
    var negative: [String]
    init(positive: [String] = [], neutral: [String] = [], negative: [String] = []) {
        self.positive = positive; self.neutral = neutral; self.negative = negative
    }
}

struct InteractionLists: Codable, Hashable {
    var dangerous: [String]
    var caution: [String]
}

struct HarmScores: Codable, Hashable {
    var physical: Double
    var dependence: Double
    var social: Double
    var average: Double { ((physical + dependence + social) / 3).rounded() }
}

struct SubstanceEN: Codable, Hashable {
    var name: String?
    var aliases: [String]?
    var summary: String?
    var psychoactiveClass: String?
    var chemicalClass: String?
    var effects: EffectLists?
    var riskNotes: [String]?
}

struct Substance: Codable, Identifiable, Hashable {
    var slug: String
    var name: String
    var aliases: [String]
    var category: String
    var chemicalClass: String
    var psychoactiveClass: String
    var summary: String
    var doses: [DoseRange]
    var duration: DurationRanges
    var effects: EffectLists
    var neurotransmitters: [String]
    var interactions: InteractionLists
    var harm: HarmScores
    var riskNotes: [String]
    var color: String?
    var emoji: String?
    var en: SubstanceEN?

    var id: String { slug }

    static func == (a: Substance, b: Substance) -> Bool { a.slug == b.slug }
    func hash(into h: inout Hasher) { h.combine(slug) }

    /// 60.0 : durées PsychonautWiki de la voie habituelle quand elles existent (sinon celles de la fiche).
    var curve: CurveParams { curve(route: nil) }

    // Localisation (FR = valeurs de base, EN = surcharge quand elle existe)
    func displayName(_ l: Lang) -> String { l == .en ? (en?.name ?? name) : name }
    func displayAliases(_ l: Lang) -> [String] { l == .en ? (en?.aliases ?? aliases) : aliases }
    func displaySummary(_ l: Lang) -> String { l == .en ? (en?.summary ?? summary) : summary }
    func displayClass(_ l: Lang) -> String { l == .en ? (en?.psychoactiveClass ?? psychoactiveClass) : psychoactiveClass }
    func displayChem(_ l: Lang) -> String { l == .en ? (en?.chemicalClass ?? chemicalClass) : chemicalClass }
    func displayEffects(_ l: Lang) -> EffectLists { l == .en ? (en?.effects ?? effects) : effects }
    func displayRisks(_ l: Lang) -> [String] { l == .en ? (en?.riskNotes ?? riskNotes) : riskNotes }
}

struct CategoryInfo: Codable, Hashable {
    var label: String
    var color: String
    var tint: String
    var emoji: String
}

struct NeuroInfo: Codable, Hashable {
    var label: String
    var color: String
    var role: String
}

struct SubjectiveText: Codable, Hashable {
    var summary: String?
    var subjective: String?
    var pharmacology: String?
    var chemistry: String?
    var history: String?
    var toxicity: String?
    var legal: String?
}

struct MechanismEntry: Codable, Hashable {
    var mechanism: JSONValue?
    var addiction: JSONValue?
    var appearance: JSONValue?
    var form: JSONValue?
    var buckets: JSONValue?

    private func list(_ v: JSONValue?, _ l: Lang) -> [String] {
        guard let node = v?[l.rawValue] ?? v?["fr"] else { return [] }
        if case .array(let a) = node { return a.compactMap { $0.stringValue } }
        if let s = node.stringValue { return [s] }
        return []
    }
    func mechanismParagraphs(_ l: Lang) -> [String] { list(mechanism, l) }
    func addictionParagraphs(_ l: Lang) -> [String] { list(addiction, l) }
    func appearanceText(_ l: Lang) -> String? { list(appearance, l).first }
    func formText(_ l: Lang) -> String? { list(form, l).first }
    /// name : "physical", "cognitive" ou "visual"
    func bucket(_ name: String, _ l: Lang) -> [String] { list(buckets?[name], l) }
}

// MARK: - Routes d'administration

enum Route {
    static let all = ["Orale", "Insufflée", "Fumée", "Vaporisée", "Inhalée", "Sublinguale", "Buccale",
                      "Intraveineuse", "Intramusculaire", "Sous-cutanée", "Rectale", "Transdermique"]

    private static let alias: [String: String] = [
        "oral": "Orale", "orale": "Orale", "po": "Orale",
        "insufflated": "Insufflée", "insufflee": "Insufflée", "intranasale": "Insufflée", "nasal": "Insufflée",
        "snort": "Insufflée", "snorted": "Insufflée",
        "smoked": "Fumée", "fumee": "Fumée", "smoke": "Fumée",
        "vaporized": "Vaporisée", "vaporised": "Vaporisée", "vaporisee": "Vaporisée", "vaped": "Vaporisée",
        "inhaled": "Inhalée", "inhalee": "Inhalée", "inhalation": "Inhalée",
        "sublingual": "Sublinguale", "buccal": "Buccale",
        "intravenous": "Intraveineuse", "iv": "Intraveineuse", "iuv": "Intraveineuse",
        "intramuscular": "Intramusculaire", "im": "Intramusculaire",
        "subcutaneous": "Sous-cutanée", "sc": "Sous-cutanée",
        "rectal": "Rectale", "boof": "Rectale", "transdermal": "Transdermique", "patch": "Transdermique",
    ]

    private static func key(_ s: String) -> String {
        let folded = s.lowercased().folding(options: .diacriticInsensitive, locale: nil)
        return String(folded.unicodeScalars.filter { ("a"..."z").contains(Character($0)) || ("0"..."9").contains(Character($0)) || $0 == "." })
    }

    /// Ramène n'importe quelle écriture ("snorted", "IV", "orale (séché)"…) à une route standard.
    /// Passe 12 : résultats mémorisés (appelée pour chaque prise et chaque dose de fiche).
    private static var memo: [String: String] = [:]
    private static let memoLock = NSLock()

    static func normalize(_ raw: String, fallback: String = "Orale") -> String {
        let id = fallback + "|" + raw
        memoLock.lock()
        if let hit = memo[id] { memoLock.unlock(); return hit }
        memoLock.unlock()
        let v = computeNormalized(raw, fallback: fallback)
        memoLock.lock()
        if memo.count > 2000 { memo.removeAll() }
        memo[id] = v
        memoLock.unlock()
        return v
    }

    private static func computeNormalized(_ raw: String, fallback: String) -> String {
        let k = key(raw)
        if k.isEmpty { return fallback }
        if let a = alias[k] { return a }
        if k.hasPrefix("iv") || k.contains("intraven") { return "Intraveineuse" }
        if k.contains("intramusc") { return "Intramusculaire" }
        if k.contains("insuffl") || k.contains("intranas") { return "Insufflée" }
        if let r = all.first(where: { key($0) == k }) { return r }
        for r in all where k.hasPrefix(key(r)) { return r }
        return fallback
    }

    static func label(_ route: String) -> String {
        L10n.shared.t("route.\(route)") == "route.\(route)" ? route : L10n.shared.t("route.\(route)")
    }
}

enum DoseLevel: String, CaseIterable {
    case threshold, light, common, strong, heavy

    var color: Color {
        switch self {
        case .threshold: return Color(red: 0.54, green: 0.54, blue: 0.48)
        case .light: return Color(red: 0.24, green: 0.54, blue: 0.37)
        case .common: return Color(red: 0.31, green: 0.50, blue: 0.79)
        case .strong: return Color(red: 0.79, green: 0.60, blue: 0.18)
        case .heavy: return Color(red: 0.79, green: 0.31, blue: 0.31)
        }
    }
    var key: String { "dose.\(rawValue)" }
}

// MARK: - Catalogue

final class Catalog: ObservableObject {
    static let shared = Catalog()

    @Published private(set) var substances: [Substance] = []
    @Published private(set) var categories: [String: CategoryInfo] = [:]
    @Published private(set) var neuro: [String: NeuroInfo] = [:]
    @Published private(set) var subjective: [String: [String: SubjectiveText]] = [:]
    @Published private(set) var mechanism: [String: MechanismEntry] = [:]
    @Published private(set) var isLoaded = false

    private var bySlug: [String: Substance] = [:]
    /// Change à chaque reconstruction de l'index (clé des lignes mises en cache).
    private(set) var version = 0
    /// Passe 12 : textes de recherche normalisés une seule fois (avant : ~400 fiches renormalisées à chaque lettre).
    private struct SearchKeys { var names: [String]; var aliases: [String]; var extra: String }
    private var searchKeys: [String: SearchKeys] = [:]
    private var searchKeysLang: Lang?
    private var byNorm: [String: Substance] = [:]
    /// Fiches du site (sans les substances personnalisées).
    private var baseSubstances: [Substance] = []
    /// Substances personnalisées (préfixe de slug « custom- »).
    private var customSubstances: [Substance] = []

    static let categoryOrder = ["psychedelic", "empathogen", "stimulant", "cannabinoid", "dissociative",
                                "depressant", "opioid", "deliriant", "nootropic", "medication", "misc"]

    /// Charge tous les JSON embarqués (hors du thread principal).
    func load() async {
        if isLoaded { return }
        let result = await Task.detached(priority: .userInitiated) { () -> ([Substance], [String: CategoryInfo], [String: NeuroInfo], [String: [String: SubjectiveText]], [String: MechanismEntry]) in
            func read<T: Decodable>(_ name: String, _ type: T.Type) -> T? {
                guard let url = Bundle.main.url(forResource: name, withExtension: "json"),
                      let data = try? Data(contentsOf: url) else { return nil }
                return try? JSONDecoder().decode(T.self, from: data)
            }
            return (read("substances", [Substance].self) ?? [],
                    read("categories", [String: CategoryInfo].self) ?? [:],
                    read("neurotransmitters", [String: NeuroInfo].self) ?? [:],
                    read("subjective", [String: [String: SubjectiveText]].self) ?? [:],
                    read("mechanism", [String: MechanismEntry].self) ?? [:])
        }.value
        baseSubstances = result.0
        substances = result.0
        categories = result.1
        neuro = result.2
        subjective = result.3
        mechanism = result.4
        customSubstances = CustomSubstanceStore.loadSubstances()
        rebuildIndex()
        isLoaded = true
    }

    /// Les substances personnalisées passent AVANT les fiches du site pour un même nom (c'est ton choix qui compte).
    private func rebuildIndex() {
        substances = customSubstances + baseSubstances
        bySlug = Dictionary(substances.map { ($0.slug, $0) }, uniquingKeysWith: { a, _ in a })
        var map: [String: Substance] = [:]
        for s in substances {
            for n in [s.name] + s.aliases + (s.en.map { [$0.name ?? ""] + ($0.aliases ?? []) } ?? []) {
                let k = norm(n)
                if !k.isEmpty, map[k] == nil { map[k] = s }
            }
        }
        byNorm = map
        searchKeys = [:]
        version &+= 1
        findLock.lock(); findCache.removeAll(); findLock.unlock()
    }

    /// Remplace la liste des substances personnalisées (appelé par CustomSubstanceStore).
    func setCustom(_ list: [Substance]) {
        customSubstances = list
        guard isLoaded else { return }
        rebuildIndex()
    }

    func isCustom(_ s: Substance) -> Bool { s.slug.hasPrefix("custom-") }

    func substance(slug: String) -> Substance? { bySlug[slug] }

    /// Retrouve une fiche par nom, alias ou slug (équivalent de `K()` du site).
    private var findCache: [String: Substance?] = [:]
    private let findLock = NSLock()
    private var colorCache: [String: Color] = [:]

    func find(name: String) -> Substance? {
        findLock.lock(); defer { findLock.unlock() }
        if let hit = findCache[name] { return hit }
        let k = norm(name)
        let v: Substance? = k.isEmpty ? nil : (byNorm[k] ?? bySlug[k])
        if isLoaded { findCache[name] = v }
        return v
    }

    func categoryLabel(_ key: String) -> String { L10n.shared.t("cat.\(key)") }
    func categoryColor(_ key: String) -> Color {
        if let c = colorCache[key] { return c }
        let c = Color(hex: categories[key]?.color ?? "#a87c45")
        if isLoaded { colorCache[key] = c }
        return c
    }
    func categoryEmoji(_ key: String) -> String { categories[key]?.emoji ?? "•" }

    // MARK: Recherche (scores identiques au site)

    private func keys(for s: Substance) -> SearchKeys {
        let l = L10n.shared.lang
        if searchKeysLang != l { searchKeys = [:]; searchKeysLang = l }
        if let k = searchKeys[s.slug] { return k }
        let k = SearchKeys(names: [norm(s.name), norm(s.en?.name ?? "")],
                           aliases: (s.aliases + (s.en?.aliases ?? [])).map(norm),
                           extra: norm([s.chemicalClass, s.psychoactiveClass, categoryLabel(s.category), s.displayClass(l)].joined(separator: " ")))
        searchKeys[s.slug] = k
        return k
    }

    private func score(_ s: Substance, _ q: String) -> Int {
        let n = q
        let k = keys(for: s)
        let names = k.names, aliases = k.aliases
        if names.contains(n) { return 0 }
        if names.contains(where: { !$0.isEmpty && $0.hasPrefix(n) }) { return 1 }
        if aliases.contains(n) { return 2 }
        if names.contains(where: { !$0.isEmpty && $0.contains(n) }) { return 3 }
        if aliases.contains(where: { $0.hasPrefix(n) }) { return 4 }
        if aliases.contains(where: { $0.contains(n) }) { return 5 }
        if k.extra.contains(n) { return 6 }
        return -1
    }

    func search(_ query: String, category: String? = nil, limit: Int? = nil) -> [Substance] {
        let q = norm(query)
        var list: [Substance]
        if q.isEmpty {
            list = substances
        } else {
            list = substances.compactMap { s -> (Substance, Int)? in
                let sc = score(s, q)
                return sc >= 0 ? (s, sc) : nil
            }
            .sorted { $0.1 < $1.1 }
            .map { $0.0 }
        }
        if let category { list = list.filter { $0.category == category } }
        if let limit { return Array(list.prefix(limit)) }
        return list
    }

    // MARK: Doses

    func doseRange(for s: Substance?, route: String, unit: String?) -> DoseRange? {
        guard let s, !s.doses.isEmpty else { return nil }
        let r = Route.normalize(route)
        // v51.3 : à voie égale, on préfère une fourchette dont l'unité est la même OU convertible (mg ↔ g ↔ µg).
        let compatible: (DoseRange) -> Bool = { d in unit.map { Self.convert(1, from: $0, to: d.unit) != nil } ?? true }
        return s.doses.first { Route.normalize($0.route) == r && $0.unit == unit }
            ?? s.doses.first { Route.normalize($0.route) == r && compatible($0) }
            ?? s.doses.first { Route.normalize($0.route) == r }
            ?? s.doses.first { $0.unit == unit }
            ?? s.doses.first(where: compatible)
            ?? s.doses.first
    }

    // MARK: Unités (v51.3)

    /// Facteur vers le mg pour les unités de masse ; nil pour les autres (verre, mL, bouffée…).
    static func massFactor(_ unit: String) -> Double? {
        switch unit.trimmingCharacters(in: .whitespaces).lowercased() {
        case "µg", "μg", "ug", "mcg", "microgramme", "microgrammes": return 0.001
        case "mg", "milligramme", "milligrammes": return 1
        case "g", "gramme", "grammes": return 1000
        case "kg": return 1_000_000
        default: return nil
        }
    }

    /// Convertit une dose d'une unité à l'autre (nil si les unités ne sont pas comparables).
    static func convert(_ dose: Double, from: String, to: String) -> Double? {
        let a = from.trimmingCharacters(in: .whitespaces).lowercased(), b = to.trimmingCharacters(in: .whitespaces).lowercased()
        if a == b || a.isEmpty || b.isEmpty { return dose }
        guard let fa = Self.massFactor(a), let fb = Self.massFactor(b) else { return nil }
        return dose * fa / fb
    }

    /// Dose exprimée dans l'unité de sa fourchette (nil si non convertible).
    private func doseIn(_ r: DoseRange, dose: Double, unit: String) -> Double? { Self.convert(dose, from: unit, to: r.unit) }

    func doseLevel(_ s: Substance?, dose: Double?, unit: String, route: String) -> DoseLevel? {
        guard let raw = dose, raw > 0, let r = doseRange(for: s, route: route, unit: unit), let dose = doseIn(r, dose: raw, unit: unit) else { return nil }
        if dose >= r.heavy { return .heavy }
        if dose >= r.strong { return .strong }
        if dose >= r.common { return .common }
        if dose >= r.light { return .light }
        if dose >= r.threshold { return .threshold }
        return nil
    }

    func isHeavy(_ s: Substance?, dose: Double?, unit: String, route: String) -> Bool {
        guard let raw = dose, let r = doseRange(for: s, route: route, unit: unit), let dose = doseIn(r, dose: raw, unit: unit) else { return false }
        return r.heavy > 0 && dose >= r.heavy
    }

    /// Intensité ressentie typique d'une classe à palier égal (une dose « commune » de stimulant
    /// se ressent plus qu'une dose « commune » d'anxiolytique). Sert à rendre les courbes comparables entre elles.
    static func perceivedWeight(_ s: Substance?) -> Double {
        switch s?.category ?? "" {
        case "psychedelic", "dissociative", "empathogen", "deliriant", "stimulant": return 1.0
        case "opioid": return 0.92
        case "cannabinoid": return 0.85
        case "depressant": return 0.78
        case "medication": return 0.65
        case "nootropic": return 0.45
        default: return 0.75
        }
    }

    /// Amplitude d'une prise, 0…~1.2, sur une échelle ABSOLUE (v51.3).
    /// La dose est convertie dans l'unité de la fiche, puis placée entre les paliers
    /// seuil 12 % · léger 30 % · commun 55 % · fort 80 % · lourd 100 % (interpolation logarithmique,
    /// comme la perception des doses), puis pondérée par la classe de la substance.
    func amplitude(_ s: Substance?, dose: Double?, unit: String, route: String) -> Double {
        guard let raw = dose, raw > 0, let r = doseRange(for: s, route: route, unit: unit),
              let d = doseIn(r, dose: raw, unit: unit) else { return 0.45 * Self.perceivedWeight(s) }
        var pts: [(dose: Double, level: Double)] = []
        for m in [(r.threshold, 0.12), (r.light, 0.30), (r.common, 0.55), (r.strong, 0.80), (r.heavy, 1.0)]
        where m.0 > 0 && m.0 > (pts.last?.dose ?? 0) { pts.append((m.0, m.1)) }
        guard let first = pts.first, let last = pts.last else { return 0.45 * Self.perceivedWeight(s) }
        var level: Double
        if d <= first.dose {
            level = first.level * d / first.dose
        } else if d >= last.dose {
            level = min(1.25, last.level + 0.2 * log2(d / last.dose))
        } else {
            level = first.level
            for i in 0..<(pts.count - 1) where d >= pts[i].dose && d < pts[i + 1].dose {
                let f = log(d / pts[i].dose) / log(pts[i + 1].dose / pts[i].dose)
                level = pts[i].level + f * (pts[i + 1].level - pts[i].level)
            }
        }
        return max(0.03, level * Self.perceivedWeight(s))
    }

    func curve(forName name: String) -> CurveParams {
        find(name: name)?.curve ?? .fallback
    }

    // MARK: Interactions

    private func matches(_ text: String, _ other: Substance) -> Bool {
        let n = norm(text)
        let l = L10n.shared.lang
        let cands = [other.name, other.en?.name ?? ""] + other.aliases + [categoryLabel(other.category), other.displayClass(l)]
        return cands.contains { !$0.isEmpty && n.contains(norm($0)) }
    }
    private func matchesUnknown(_ text: String, _ name: String) -> Bool {
        let r = norm(name)
        return r.count >= 3 && norm(text).contains(r)
    }

    struct Interaction: Hashable {
        enum Level { case dangerous, caution }
        var other: String
        var level: Level
        var note: String
    }

    /// Interaction la plus grave entre deux substances (nil si aucune connue).
    func interaction(_ a: String, _ b: String) -> Interaction? {
        if norm(a) == norm(b) { return nil }
        let sa = find(name: a), sb = find(name: b)
        var best: Interaction?
        func offer(_ level: Interaction.Level, _ note: String, _ other: String) {
            if best?.level == .dangerous { return }
            if best == nil || level == .dangerous { best = Interaction(other: other, level: level, note: note) }
        }
        if let sa {
            for e in sa.interactions.dangerous where sb.map({ matches(e, $0) }) ?? matchesUnknown(e, b) { offer(.dangerous, e, b) }
            for e in sa.interactions.caution where sb.map({ matches(e, $0) }) ?? matchesUnknown(e, b) { offer(.caution, e, b) }
        }
        if let sb {
            for e in sb.interactions.dangerous where sa.map({ matches(e, $0) }) ?? matchesUnknown(e, a) { offer(.dangerous, e, a) }
            for e in sb.interactions.caution where sa.map({ matches(e, $0) }) ?? matchesUnknown(e, a) { offer(.caution, e, a) }
        }
        return best
    }

    /// Toutes les interactions notables d'une liste de substances (paires uniques).
    func interactions(among names: [String]) -> [(a: String, b: String, i: Interaction)] {
        var out: [(a: String, b: String, i: Interaction)] = []
        let uniq = Array(Set(names.map { $0 })).sorted()
        for i in 0..<uniq.count {
            for j in (i + 1)..<max(i + 1, uniq.count) {
                if let x = interaction(uniq[i], uniq[j]) { out.append((a: uniq[i], b: uniq[j], i: x)) }
            }
        }
        return out.sorted { ($0.i.level == .dangerous ? 0 : 1) < ($1.i.level == .dangerous ? 0 : 1) }
    }

    /// Substances à très haut risque (létales à très faible dose) — déclenche l'alerte `risk.lethal*`.
    func isUltraPotent(_ name: String) -> Bool {
        let n = norm(name)
        let keys = ["nitazene", "fentanyl", "carfentanil", "isotonitazene", "metonitazene", "protonitazene", "etonitazene", "u-47700", "sufentanil", "remifentanil"]
        return keys.contains { n.contains($0) }
    }
}

// MARK: - Couleurs hex

extension Color {
    init(hex: String) {
        var s = hex.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("#") { s.removeFirst() }
        if s.count == 3 { s = s.map { "\($0)\($0)" }.joined() }
        var v: UInt64 = 0
        Scanner(string: s).scanHexInt64(&v)
        let r = Double((v >> 16) & 0xFF) / 255
        let g = Double((v >> 8) & 0xFF) / 255
        let b = Double(v & 0xFF) / 255
        self = Color(red: r, green: g, blue: b)
    }

    /// Hex "#rrggbb" approximatif (sRGB) pour la sauvegarde dans le journal.
    func toHex() -> String {
        let ui = UIColor(self)
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        ui.getRed(&r, green: &g, blue: &b, alpha: &a)
        func c(_ v: CGFloat) -> Int { min(255, max(0, Int((v * 255).rounded()))) }   // couleurs étendues (P3) bornées
        return String(format: "#%02x%02x%02x", c(r), c(g), c(b))
    }
}
