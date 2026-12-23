import Foundation

enum Lang: String, CaseIterable, Codable {
    case fr, en
    private static let frLocale = Locale(identifier: "fr_FR")
    private static let enLocale = Locale(identifier: "en_GB")
    var locale: Locale { self == .fr ? Self.frLocale : Self.enLocale }
}

enum LangPref: String, CaseIterable, Codable {
    case auto, fr, en
}

/// Traductions FR / EN extraites du site (≈ 790 clés) + règles de sélection de langue du site :
/// français si l'appareil est en français / région France / fuseau Europe/Paris, sinon anglais.
final class L10n: ObservableObject {
    static let shared = L10n()

    private static let prefKey = "takologs-lang"

    @Published var preference: LangPref {
        didSet { UserDefaults.standard.set(preference.rawValue, forKey: Self.prefKey); refreshLang() }
    }

    private let tables: [Lang: [String: String]]

    /// Passe 12 : mémorisée. Avant, chaque texte affiché relisait le fuseau horaire et les langues du système.
    private(set) var lang: Lang = .fr

    private func refreshLang() {
        switch preference {
        case .fr: lang = .fr
        case .en: lang = .en
        case .auto: lang = Self.detect()
        }
    }

    init() {
        let raw = UserDefaults.standard.string(forKey: Self.prefKey) ?? "auto"
        preference = LangPref(rawValue: raw) ?? .auto
        func load(_ name: String) -> [String: String] {
            guard let url = Bundle.main.url(forResource: name, withExtension: "json"),
                  let data = try? Data(contentsOf: url),
                  let dict = try? JSONDecoder().decode([String: String].self, from: data) else { return [:] }
            return dict
        }
        tables = [.fr: load("i18n_fr"), .en: load("i18n_en")]
        refreshLang()
        for name in [NSLocale.currentLocaleDidChangeNotification, .NSSystemTimeZoneDidChange] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                guard let self else { return }
                let old = self.lang
                self.refreshLang()
                if self.lang != old { self.objectWillChange.send() }
            }
        }
    }

    static func detect() -> Lang {
        if TimeZone.current.identifier == "Europe/Paris" { return .fr }
        for id in Locale.preferredLanguages {
            let norm = id.replacingOccurrences(of: "_", with: "-")
            if norm.lowercased().hasPrefix("fr") { return .fr }
            let parts = norm.split(separator: "-")
            if parts.count >= 2, parts.last?.uppercased() == "FR" { return .fr }
        }
        return .en
    }

    /// Traduit une clé ("nav.home"). `n` active le pluriel (`clé_plural`) quand n ≠ 1.
    func t(_ key: String, _ args: [String: String] = [:], n: Int? = nil) -> String {
        var text: String?
        if let n, n != 1 { text = tables[lang]?[key + "_plural"] }
        if text == nil { text = tables[lang]?[key] }
        if text == nil { text = tables[.fr]?[key] }
        var out = text ?? key
        for (k, v) in args { out = out.replacingOccurrences(of: "{\(k)}", with: v) }
        return out
    }

    /// Choisit entre deux textes selon la langue courante.
    func pick(fr: String, en: String) -> String { lang == .fr ? fr : en }

    func dateString(_ d: Date, style: Date.FormatStyle = .dateTime.day().month(.abbreviated).year()) -> String {
        d.formatted(style.locale(lang.locale))
    }
    func dateTimeString(_ d: Date) -> String {
        d.formatted(.dateTime.day().month(.abbreviated).hour().minute().locale(lang.locale))
    }
    func timeString(_ d: Date) -> String {
        d.formatted(.dateTime.hour().minute().locale(lang.locale))
    }
    func longDate(_ d: Date) -> String {
        let s = d.formatted(.dateTime.weekday(.wide).day().month(.wide).year().locale(lang.locale)); return s.prefix(1).uppercased() + s.dropFirst()
    }
}

/// Durée lisible : "45 min", "2 h", "2 h 30".
func formatMinutes(_ m: Double) -> String {
    if m < 60 { return "\(Int(m.rounded())) min" }
    let h = Int(m / 60)
    let r = Int((m.truncatingRemainder(dividingBy: 60)).rounded())
    return r == 0 ? "\(h) h" : "\(h) h \(r)"
}

/// Normalisation de texte (minuscules, sans accents) — équivalent de `G()` du site.
func norm(_ s: String) -> String {
    s.trimmingCharacters(in: .whitespacesAndNewlines).lowercased().folding(options: .diacriticInsensitive, locale: .current)
}

/// Raccourci global : traduit une clé avec la langue courante.
/// (RootView est reconstruit quand la langue change, donc l'appel reste toujours à jour.)
func T(_ key: String, _ args: [String: String] = [:], n: Int? = nil) -> String {
    L10n.shared.t(key, args, n: n)
}
/// Choisit entre deux textes selon la langue courante.
func TL(_ fr: String, _ en: String) -> String { L10n.shared.lang == .fr ? fr : en }

/// Appareil courant (version Mac : Mac Catalyst).
enum TakoPlatform {
    #if targetEnvironment(macCatalyst)
    static let isMac = true
    static let device = "Mac"
    #else
    static let isMac = false
    static let device = "iPhone"
    #endif
}
