import SwiftUI
import UIKit

// MARK: - Réglages de thème (entièrement personnalisables)

enum AppearanceMode: String, CaseIterable, Codable {
    case system, auto, light, dark
}

enum FontStyle: String, CaseIterable, Codable {
    case site, rounded, standard, serif, mono

    var design: Font.Design {
        switch self {
        case .site: return .default
        case .rounded: return .rounded
        case .standard: return .default
        case .serif: return .serif
        case .mono: return .monospaced
        }
    }
}

struct ThemeSettings: Codable, Equatable {
    var appearance: AppearanceMode = .system
    /// Teinte 0…360 ; -1 = monochrome (comme le mode "mono" du site).
    var hue: Double = 36
    /// Couleur d'accent personnalisée (#rrggbb) — prioritaire sur la teinte si renseignée.
    var accentHex: String? = nil
    /// Couleurs de fond (aurore) personnalisées — sinon dérivées de la teinte.
    var background1Hex: String? = nil
    var background2Hex: String? = nil
    var background3Hex: String? = nil
    /// Intensité de la couleur (0.4 – 1.4).
    var vibrance: Double = 1.0
    /// Teinte du verre (0 = verre transparent, 1 = verre très coloré).
    var glassTint: Double = 0.35
    /// "Clear" = verre plus transparent, "Regular" = verre standard iOS 26.
    var clearGlass: Bool = false
    var cornerRadius: Double = 26
    var font: FontStyle = .site
    var auroraBackground: Bool = true
    var reduceMotion: Bool = false
    var wallpaperBlur: Double = 14
    var wallpaperOpacity: Double = 0.45
    var hasWallpaper: Bool = false
    /// Thème fantaisiste (noel, amour, labo, oled…) ; nil = thème classique.
    var fantasy: String? = nil
}

struct ThemePreset: Identifiable {
    var id: String
    var name: String
    var hue: Double
    var emoji: String
}

/// Palette résolue pour un mode clair/sombre donné.
struct Palette {
    var accent: Color
    var accentSoft: Color
    var foreground: Color
    var secondary: Color
    var background: Color
    var blob1: Color
    var blob2: Color
    var blob3: Color
    var glassTint: Color
    var good: Color
    var warn: Color
    var danger: Color
    var isDark: Bool
}

private struct PaletteKey: EnvironmentKey {
    static let defaultValue: Palette = ThemeStore.makePalette(ThemeSettings(), dark: false)
}
private struct RadiusKey: EnvironmentKey { static let defaultValue: CGFloat = 26 }
private struct FontStyleKey: EnvironmentKey { static let defaultValue: FontStyle = .rounded }

extension EnvironmentValues {
    var palette: Palette {
        get { self[PaletteKey.self] }
        set { self[PaletteKey.self] = newValue }
    }
    var cardRadius: CGFloat {
        get { self[RadiusKey.self] }
        set { self[RadiusKey.self] = newValue }
    }
    var fontStyle: FontStyle {
        get { self[FontStyleKey.self] }
        set { self[FontStyleKey.self] = newValue }
    }
}

final class ThemeStore: ObservableObject {
    static let shared = ThemeStore()
    private static let key = "takologs-theme-settings-v1"

    @Published var settings: ThemeSettings {
        didSet { save() }
    }
    @Published var wallpaper: UIImage?

    static let presets: [ThemePreset] = [
        ThemePreset(id: "sand", name: "Sable", hue: 36, emoji: "🏜️"),
        ThemePreset(id: "clay", name: "Terracotta", hue: 16, emoji: "🧱"),
        ThemePreset(id: "sea", name: "Océan", hue: 205, emoji: "🌊"),
        ThemePreset(id: "forest", name: "Forêt", hue: 140, emoji: "🌲"),
        ThemePreset(id: "violet", name: "Violet", hue: 275, emoji: "🔮"),
        ThemePreset(id: "rose", name: "Rose", hue: 330, emoji: "🌸"),
        ThemePreset(id: "gold", name: "Or", hue: 48, emoji: "✨"),
        ThemePreset(id: "mono", name: "Mono", hue: -1, emoji: "◐"),
    ]

    /// Thème par défaut de l'app (51.2).
    static let defaultFantasy = "camel"

    init() {
        if let data = UserDefaults.standard.data(forKey: Self.key),
           let s = Self.decodeMerged(data) {
            settings = s
        } else {
            var s = ThemeSettings()
            // Reprend la teinte du site si elle a été importée.
            if let h = UserDefaults.standard.object(forKey: "takologs-accent-hue") as? Double { s.hue = h }
            // 51.2 : Camel est le thème par défaut (son icône est le logo officiel).
            else { s.fantasy = Self.defaultFantasy }
            settings = s
        }
        // 51.2 : passe une fois sur Camel ceux qui n'avaient jamais touché au thème (Sable d'origine, sans accent ni fond).
        if !UserDefaults.standard.bool(forKey: "takologs-default-camel-v1") {
            UserDefaults.standard.set(true, forKey: "takologs-default-camel-v1")
            let untouched = ThemeSettings()
            if settings.fantasy == nil, settings.hue == untouched.hue, settings.accentHex == nil,
               settings.background1Hex == nil, !settings.hasWallpaper {
                settings.fantasy = Self.defaultFantasy
            }
        }
        // v3 (passe 5) : Josefin partout. Un ancien choix « Arrondie / Standard / Serif / Mono » mettait tout le texte
        // en police système (seuls quelques titres restaient en Josefin). On repasse une fois sur la police TakoLogs ;
        // l'utilisateur peut toujours rechoisir une autre police ensuite dans Réglages › Apparence.
        if !UserDefaults.standard.bool(forKey: "takologs-font-josefin-v3") {
            UserDefaults.standard.set(true, forKey: "takologs-font-josefin-v3")
            UserDefaults.standard.set(true, forKey: "takologs-font-site-v2")
            settings.font = .site
        }
        wallpaper = Self.loadWallpaper()
    }

    /// Lot 01 : fusionne le thème enregistré avec les valeurs par défaut.
    /// Avant, un réglage ajouté par une mise à jour faisait échouer le décodage et le thème repartait à zéro.
    static func decodeMerged(_ data: Data) -> ThemeSettings? {
        if let s = try? JSONDecoder().decode(ThemeSettings.self, from: data) { return s }
        guard let saved = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let defData = try? JSONEncoder().encode(ThemeSettings()),
              var merged = try? JSONSerialization.jsonObject(with: defData) as? [String: Any] else { return nil }
        for (k, val) in saved where merged[k] != nil || !(val is NSNull) { merged[k] = val }
        guard let out = try? JSONSerialization.data(withJSONObject: merged) else { return nil }
        return try? JSONDecoder().decode(ThemeSettings.self, from: out)
    }

    private func save() {
        if let data = try? JSONEncoder().encode(settings) {
            UserDefaults.standard.set(data, forKey: Self.key)
        }
    }

    // MARK: Fond d'écran personnalisé

    private static var wallpaperURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("wallpaper.jpg")
    }
    private static func loadWallpaper() -> UIImage? {
        guard let data = try? Data(contentsOf: wallpaperURL) else { return nil }
        return UIImage(data: data)
    }
    func setWallpaper(_ image: UIImage?) {
        if let image, let data = image.jpegData(compressionQuality: 0.85) {
            try? data.write(to: Self.wallpaperURL, options: .atomic)
            wallpaper = image
            settings.hasWallpaper = true
        } else {
            try? FileManager.default.removeItem(at: Self.wallpaperURL)
            wallpaper = nil
            settings.hasWallpaper = false
        }
    }

    func reset() {
        var s = ThemeSettings()
        s.fantasy = Self.defaultFantasy
        settings = s
        setWallpaper(nil)
    }

    // MARK: Résolution du mode clair / sombre

    var fantasyTheme: FantasyTheme? { FantasyTheme.find(settings.fantasy) }
    /// Raccourci pour l'arrière-plan (particules).
    var fantasy: FantasyTheme? { fantasyTheme }
    var isOLED: Bool { settings.fantasy == "oled" }

    var preferredScheme: ColorScheme? {
        if fantasyTheme?.forceDark == true { return .dark }
        if fantasyTheme?.forceLight == true { return .light }
        switch settings.appearance {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        case .auto:
            let h = Calendar.current.component(.hour, from: Date())
            return (h >= 19 || h < 7) ? .dark : .light
        }
    }

    /// Teinte effective (déduite de la couleur personnalisée si définie).
    var effectiveHue: Double {
        if isOLED { return -1 }
        if let hex = settings.accentHex ?? fantasyTheme?.accent {
            var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
            UIColor(Color(hex: hex)).getRed(&r, green: &g, blue: &b, alpha: &a)
            var h: CGFloat = 0, s: CGFloat = 0, v: CGFloat = 0
            UIColor(red: r, green: g, blue: b, alpha: a).getHue(&h, saturation: &s, brightness: &v, alpha: &a)
            return Double(h) * 360
        }
        return settings.hue
    }

    // MARK: Palette (mêmes formules HSL que les variables CSS du site)

    func palette(dark: Bool) -> Palette {
        var pal: Palette
        if let f = fantasyTheme {
            pal = f.palette(dark: dark, glassTint: settings.glassTint)
            // 51.3 : la couleur d'accent choisie à la main s'applique aussi sur les thèmes (Camel, Néon…).
            // Avant, un thème ignorait complètement l'accent personnalisé.
            if let hex = settings.accentHex {
                let acc = Color(hex: hex)
                pal.accent = acc
                pal.accentSoft = acc.opacity(0.18)
                pal.glassTint = acc.opacity(0.08 + 0.3 * settings.glassTint)
            }
        } else {
            pal = Self.makePalette(settings, dark: dark)
        }
        // 51.3 : contraste renforcé (Affichage personnalisé).
        if AppSettings.shared.v.highContrast {
            pal.secondary = pal.foreground.opacity(0.86)
        }
        return pal
    }

    static func makePalette(_ st: ThemeSettings, dark: Bool) -> Palette {
        let mono = st.hue < 0 && st.accentHex == nil
        var h = max(st.hue, 0)
        if let hex = st.accentHex {
            var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
            UIColor(Color(hex: hex)).getRed(&r, green: &g, blue: &b, alpha: &a)
            var hh: CGFloat = 0, ss: CGFloat = 0, vv: CGFloat = 0
            UIColor(red: r, green: g, blue: b, alpha: a).getHue(&hh, saturation: &ss, brightness: &vv, alpha: &a)
            h = Double(hh) * 360
        }
        let v = st.vibrance
        func sat(_ s: Double) -> Double { mono ? 0 : min(1, s * v) }

        let accent: Color
        if let hex = st.accentHex { accent = Color(hex: hex) }
        else if mono { accent = dark ? Color(white: 0.94) : Color(white: 0.07) }
        else { accent = dark ? TakoColor.hsl(h, sat(0.52), 0.58) : TakoColor.hsl(h, sat(0.38), 0.48) }

        let bg = dark ? TakoColor.hsl(h, sat(0.28), 0.08) : TakoColor.hsl(h, sat(0.52), 0.91)
        let fg = dark ? TakoColor.hsl(h, sat(0.40), 0.92) : TakoColor.hsl(h, sat(0.35), 0.27)
        let sec = dark ? TakoColor.hsl(h, sat(0.20), 0.70) : TakoColor.hsl(h, sat(0.25), 0.42)

        let b1: Color = st.background1Hex.map { Color(hex: $0) }
            ?? (dark ? TakoColor.hsl(h, sat(0.42), 0.38, 0.55) : TakoColor.hsl(h, sat(0.46), 0.63, 0.55))
        let b2: Color = st.background2Hex.map { Color(hex: $0) }
            ?? (dark ? TakoColor.hsl(h - 20, sat(0.51), 0.46, 0.40) : TakoColor.hsl(h - 20, sat(0.58), 0.64, 0.45))
        let b3: Color = st.background3Hex.map { Color(hex: $0) }
            ?? (dark ? TakoColor.hsl(h, sat(0.35), 0.27, 0.60) : TakoColor.hsl(h, sat(0.44), 0.54, 0.45))

        return Palette(
            accent: accent,
            accentSoft: accent.opacity(0.18),
            foreground: fg,
            secondary: sec,
            background: bg,
            blob1: b1, blob2: b2, blob3: b3,
            glassTint: accent.opacity(0.10 + 0.35 * st.glassTint),
            good: Color(red: 0.24, green: 0.54, blue: 0.37),
            warn: Color(red: 0.79, green: 0.60, blue: 0.18),
            danger: Color(red: 0.79, green: 0.29, blue: 0.25),
            isDark: dark
        )
    }
}

// MARK: - Police

extension Font {
    /// Police de l'app : celles du site (Josefin Sans / Nunito Sans) ou un style système au choix.
    /// Passe 7 : Josefin Sans est imposée partout (demande explicite), quel que soit l'ancien réglage « Police ».
    /// (Si les fichiers de police manquaient, TakoFonts retombe sur la police système arrondie.)
    static func tako(_ style: Font.TextStyle, weight: Font.Weight? = nil) -> Font {
        TakoFonts.site(style, weight: weight)
    }

    static func tako(size: CGFloat, weight: Font.Weight = .regular, heading: Bool = false) -> Font {
        heading ? TakoFonts.heading(size, weight: weight) : TakoFonts.body(size, weight: weight)
    }
}
