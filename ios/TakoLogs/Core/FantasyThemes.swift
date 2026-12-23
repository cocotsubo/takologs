import SwiftUI
import UIKit

/// Thèmes fantaisistes : palette complète, particules animées et icône assortie.
struct FantasyTheme: Identifiable, Equatable {
    enum Particles: String { case snow, hearts, bubbles, embers, stars, glitter, neonDust, goldDust, crystals, codeRain, rainbow, smoke, psyche, neonBits,
                                  pixelIcons }
    /// Décor fixe dessiné derrière l'app (une seule fois, donc gratuit pendant le défilement).
    enum Scene: String { case sunset, gold, desert, code, pride, space, snowfield, psy, weed, cyber, leather, pinstripe, drank, aero, dunes, fire,
                               blackLeather, racing, dusk, bliss,
                               retro, leopard, encyclo, archives, futur }
    /// 51.2.1 : matière des cartes. `glass` = Liquid Glass ; les autres remplacent le verre dans toute l'app.
    enum Surface: String { case glass, flat, skeuo, leather, system, aero, blackLeather,
        /// 60.0 : Rétro 1 bit, Encyclopédie, Archives, Futuriste (cartes transparentes).
        pixel, wiki, archive, clear }

    var id: String
    var fr: String
    var en: String
    var emoji: String
    var icon: String
    var forceDark: Bool
    var accent: String
    var accentLight: String
    var bgDark: String
    var bgLight: String
    var fgLight: String
    var blobs: [String]
    var particles: Particles?
    var noAurora = false
    var scene: Scene? = nil
    var surface: Surface = .glass
    /// Thème toujours clair (Skéomorphisme).
    var forceLight = false
    /// Masque le fond de molécules (Minimal, Skéomorphisme).
    var noMolecules = false
    /// 51.6 : police système (SF Pro) au lieu de Josefin, pour le thème iOS classique.
    var systemFont = false
    /// 60.0 : police système d'un autre dessin (chasse fixe pour Rétro 1 bit, empattements pour Archives).
    var fontDesign: Font.Design? = nil

    var name: String { TL(fr, en) }

    /// 51.9 : couleurs du fond des widgets et de la Live Activity (fond du thème puis ses taches de couleur).
    var widgetColors: [String] { forceLight ? [bgLight] + blobs.prefix(2) : [bgDark] + blobs.prefix(3) }

    static let all: [FantasyTheme] = [
        .init(id: "noel", fr: "Noël", en: "Christmas", emoji: "🎄", icon: "IconNoel", forceDark: true,
              accent: "#e8524a", accentLight: "#c8332f", bgDark: "#0d1a14", bgLight: "#f6efe6", fgLight: "#3a1a17",
              blobs: ["#c8332f", "#1f6b46", "#d9a441"], particles: .snow),
        .init(id: "amour", fr: "Amour", en: "Love", emoji: "💗", icon: "IconLove", forceDark: false,
              accent: "#ff6f9f", accentLight: "#e0457b", bgDark: "#22101a", bgLight: "#fff0f5", fgLight: "#5a1f36",
              blobs: ["#ff8fb1", "#ffb3a7", "#e0457b"], particles: .hearts),
        .init(id: "labo", fr: "Laboratoire", en: "Laboratory", emoji: "🧪", icon: "IconLab", forceDark: true,
              accent: "#5ff2d0", accentLight: "#159c85", bgDark: "#061517", bgLight: "#eef8f6", fgLight: "#0f3b3d",
              blobs: ["#1a6f6a", "#2bc4a6", "#7fdc6a"], particles: .bubbles),
        .init(id: "oled", fr: "OLED", en: "OLED", emoji: "⚫️", icon: "IconOLED", forceDark: true,
              accent: "#f2f2f2", accentLight: "#111111", bgDark: "#000000", bgLight: "#000000", fgLight: "#f2f2f2",
              blobs: ["#000000", "#000000", "#000000"], particles: nil, noAurora: true),
        .init(id: "halloween", fr: "Halloween", en: "Halloween", emoji: "🎃", icon: "IconHalloween", forceDark: true,
              accent: "#ff8a2a", accentLight: "#d9620d", bgDark: "#120819", bgLight: "#fbf0e6", fgLight: "#3b1259",
              blobs: ["#5b1d8c", "#ff8a2a", "#2b0d44"], particles: .embers),
        .init(id: "neon", fr: "Néon", en: "Neon", emoji: "🌃", icon: "IconNeon", forceDark: true,
              accent: "#3ff3ff", accentLight: "#0aa6c4", bgDark: "#07051a", bgLight: "#f1efff", fgLight: "#1a0630",
              blobs: ["#ff3ec8", "#3ff3ff", "#6b2cff"], particles: .stars),
        .init(id: "galaxie", fr: "Galaxie", en: "Galaxy", emoji: "🌌", icon: "IconGalaxy", forceDark: true,
              accent: "#b9a2ff", accentLight: "#5b3fc4", bgDark: "#07061a", bgLight: "#efeaff", fgLight: "#241a52",
              blobs: ["#4b2a8c", "#1d3a8a", "#8c2a7a"], particles: .stars),
        // Eden : pop Y2K pailletée, rose bonbon, orange cosmique et lilas, oreilles de chat sur l'icône.
        .init(id: "eden", fr: "Eden", en: "Eden", emoji: "😼", icon: "IconEden", forceDark: false,
              accent: "#ff5fae", accentLight: "#e0237f", bgDark: "#1c0716", bgLight: "#ffeaf5", fgLight: "#4d0f36",
              blobs: ["#ff3e96", "#ff8c46", "#9655ff"], particles: .glitter),
        // Camel : beige camel, crème et cacao, braises discrètes. Sobre, chaud, typé rap français.
        .init(id: "camel", fr: "Camel", en: "Camel", emoji: "🐪", icon: "AppIcon", forceDark: false,   // 51.2 : thème par défaut, icône principale
              accent: "#d6b07e", accentLight: "#9c7142", bgDark: "#1d1611", bgLight: "#f4ebdf", fgLight: "#3a2a1c",
              blobs: ["#c19a6b", "#8a5a3b", "#e8d6bd"], particles: .embers),
        // GTA VI : coucher de soleil sur la côte, néons rose et turquoise, palmiers.
        .init(id: "gta6", fr: "GTA VI", en: "GTA VI", emoji: "🌴", icon: "IconGTA6", forceDark: true,
              accent: "#ff6fb5", accentLight: "#d8347f", bgDark: "#170a2b", bgLight: "#ffeef2", fgLight: "#3d1247",
              blobs: ["#ff4f9a", "#ff9a4d", "#6a35d9"], particles: .neonDust, scene: .sunset),
        // Gold : noir profond, or brossé, poussière d'or.
        .init(id: "gold", fr: "Gold", en: "Gold", emoji: "🏆", icon: "IconGold", forceDark: true,
              accent: "#e9c05a", accentLight: "#a67a16", bgDark: "#0f0b04", bgLight: "#fbf4e1", fgLight: "#3b2a08",
              blobs: ["#b98a24", "#5f430f", "#f0d487"], particles: .goldDust, scene: .gold),
        // Breaking Bad : désert, vert et jaune, cristaux bleus.
        .init(id: "breakingbad", fr: "Breaking Bad", en: "Breaking Bad", emoji: "⚗️", icon: "IconBreakingBad", forceDark: true,
              accent: "#a6cf4a", accentLight: "#4f7d1c", bgDark: "#0c1409", bgLight: "#f5f3df", fgLight: "#22330f",
              blobs: ["#3f7a2c", "#c9a227", "#1c4a38"], particles: .crystals, scene: .desert),
        // Matrix : noir et vert phosphore, pluie de code.
        .init(id: "matrix", fr: "Matrix", en: "Matrix", emoji: "💊", icon: "IconMatrix", forceDark: true,
              accent: "#3dff7c", accentLight: "#0f8a3c", bgDark: "#010502", bgLight: "#eafbf0", fgLight: "#06331a",
              blobs: ["#0b4a22", "#06331a", "#0f6b31"], particles: .codeRain, scene: .code),
        // 51.2.1 — LGBT : drapeau arc-en-ciel en bandes douces, cœurs multicolores.
        .init(id: "pride", fr: "Fiertés", en: "Pride", emoji: "🏳️‍🌈", icon: "IconPride", forceDark: false,
              accent: "#c13cff", accentLight: "#8a1fd1", bgDark: "#140b1f", bgLight: "#fff7fb", fgLight: "#2a1238",
              blobs: ["#ff5a5a", "#ffd23f", "#3fa7ff"], particles: .rainbow, scene: .pride),
        // Minimal : noir et blanc, aplats, contours nets, sans décor. Pensé pour la lisibilité.
        .init(id: "minimal", fr: "Minimal", en: "Minimal", emoji: "◻️", icon: "IconMinimal", forceDark: false,
              accent: "#ffffff", accentLight: "#000000", bgDark: "#000000", bgLight: "#ffffff", fgLight: "#000000",
              blobs: ["#ffffff", "#ffffff", "#ffffff"], particles: nil, noAurora: true, surface: .flat, noMolecules: true),
        // Astronaute : espace profond, planète, étoiles.
        .init(id: "astronaute", fr: "Astronaute", en: "Astronaut", emoji: "🧑‍🚀", icon: "IconAstronaut", forceDark: true,
              accent: "#9fc3ff", accentLight: "#3a63c9", bgDark: "#050818", bgLight: "#eef2ff", fgLight: "#101a3d",
              blobs: ["#1d2b64", "#3a1d64", "#0b3a5a"], particles: .stars, scene: .space),
        // LSD : spirales psychédéliques, couleurs saturées.
        .init(id: "lsd", fr: "LSD", en: "LSD", emoji: "🌀", icon: "IconLSD", forceDark: true,
              accent: "#fff06a", accentLight: "#b85cff", bgDark: "#140720", bgLight: "#fff6ff", fgLight: "#3a0d4d",
              blobs: ["#ff3cac", "#2b86c5", "#00f5a0"], particles: .psyche, scene: .psy),
        // Neige : bleu glacier, collines enneigées, flocons.
        .init(id: "neige", fr: "Neige", en: "Snow", emoji: "❄️", icon: "IconSnow", forceDark: false,
              accent: "#7cc4ff", accentLight: "#2f6fb8", bgDark: "#0b1624", bgLight: "#f2f8ff", fgLight: "#16304d",
              blobs: ["#bfe3ff", "#e6f3ff", "#9cc9f0"], particles: .snow, scene: .snowfield),
        // Weed : verts profonds, feuilles, volutes.
        .init(id: "weed", fr: "Weed", en: "Weed", emoji: "🌿", icon: "IconWeed", forceDark: true,
              accent: "#9be15d", accentLight: "#3f8a1f", bgDark: "#0a1608", bgLight: "#f1f8e8", fgLight: "#1d3a12",
              blobs: ["#2f6b2a", "#6fae3a", "#163d17"], particles: .smoke, scene: .weed),
        // Cyberpunk : néons cyan et magenta, grille, skyline.
        .init(id: "cyberpunk", fr: "Cyberpunk", en: "Cyberpunk", emoji: "🌆", icon: "IconCyberpunk", forceDark: true,
              accent: "#00f0ff", accentLight: "#008ea0", bgDark: "#07010f", bgLight: "#f2eeff", fgLight: "#1a0633",
              blobs: ["#ff2bd6", "#00f0ff", "#5b1aff"], particles: .neonBits, scene: .cyber),
        // Hermès : cuir marron grainé, surpiqûres, orange sellier. (Marque : renommer avant l'App Store.)
        .init(id: "hermes", fr: "Hermès", en: "Hermès", emoji: "👜", icon: "IconLeather", forceDark: true,
              accent: "#f37021", accentLight: "#c4520f", bgDark: "#2a160a", bgLight: "#f3e4cf", fgLight: "#3b1f0c",
              blobs: ["#8a4b23", "#5c2f14", "#b06a35"], particles: nil, noAurora: true, scene: .leather, surface: .leather, noMolecules: true),
        // Skéomorphisme : l'esprit des interfaces d'iOS 6 (fond rayé, cellules blanches brillantes, bleu glossy).
        .init(id: "skeuo", fr: "Skéomorphisme", en: "Skeuomorphism", emoji: "📱", icon: "IconSkeuo", forceDark: false,
              accent: "#2f6fd6", accentLight: "#2a62c4", bgDark: "#c5ccd4", bgLight: "#c5ccd4", fgLight: "#1d2430",
              blobs: ["#c5ccd4", "#c5ccd4", "#c5ccd4"], particles: nil, noAurora: true, scene: .pinstripe, surface: .skeuo,
              forceLight: true, noMolecules: true),
        // 51.6 — Purple Drank : violet profond, gobelet, bulles qui remontent.
        .init(id: "purpledrank", fr: "Purple Drank", en: "Purple Drank", emoji: "🥤", icon: "IconDrank", forceDark: true,
              accent: "#c08cff", accentLight: "#7a2fd1", bgDark: "#12061f", bgLight: "#f6eeff", fgLight: "#2c0b4d",
              blobs: ["#6a1fb5", "#b04dff", "#2a0a4a"], particles: .bubbles, scene: .drank),
        // 51.6 — iOS classique : blanc / noir et bleu système, cellules groupées, police SF, comme les apps d'Apple.
        .init(id: "ios", fr: "iOS classique", en: "Classic iOS", emoji: "🔵", icon: "IconClassic", forceDark: false,
              accent: "#0a84ff", accentLight: "#007aff", bgDark: "#000000", bgLight: "#f2f2f7", fgLight: "#000000",
              blobs: ["#f2f2f7", "#f2f2f7", "#f2f2f7"], particles: nil, noAurora: true, surface: .system,
              noMolecules: true, systemFont: true),
        // 51.6 — Aero Glass : verre bleuté brillant et fond d'écran lumineux, façon Windows 7.
        .init(id: "aero", fr: "Aero Glass", en: "Aero Glass", emoji: "🪟", icon: "IconAero", forceDark: false,
              accent: "#5fc8ff", accentLight: "#1565c0", bgDark: "#0b2a4a", bgLight: "#dcefff", fgLight: "#0a2540",
              blobs: ["#3fa9f5", "#7fe0c8", "#1e5aa8"], particles: nil, scene: .aero, surface: .aero, forceLight: true, noMolecules: true),
        // 51.6 — Blanc / sable : blanc chaud, dunes douces, accent sable.
        .init(id: "sable", fr: "Blanc / sable", en: "White / sand", emoji: "🏝️", icon: "IconDune", forceDark: false,
              accent: "#d2ab7c", accentLight: "#a27843", bgDark: "#1c1712", bgLight: "#fffdf8", fgLight: "#3a2c1c",
              blobs: ["#efe2cc", "#e2cfae", "#fff6e6"], particles: nil, noAurora: true, scene: .dunes, forceLight: true),
        // 51.6 — Feu : braises, flammes en bas de l'écran, orange et rouge.
        .init(id: "feu", fr: "Feu", en: "Fire", emoji: "🔥", icon: "IconFire", forceDark: true,
              accent: "#ff7a2f", accentLight: "#d9430f", bgDark: "#140603", bgLight: "#fff1e8", fgLight: "#3b0f05",
              blobs: ["#ff3d00", "#ff9a1f", "#7a0c00"], particles: .embers, scene: .fire),
        // 51.6 — Cuir noir : cuir pleine fleur noir, surpiqûre ivoire, accent or pâle.
        .init(id: "cuirnoir", fr: "Cuir noir", en: "Black leather", emoji: "🖤", icon: "IconLeatherBlack", forceDark: true,
              accent: "#d6b98a", accentLight: "#8c6a3a", bgDark: "#0c0b0a", bgLight: "#efeae2", fgLight: "#1a1714",
              blobs: ["#2b2826", "#151312", "#3a3633"], particles: nil, noAurora: true, scene: .blackLeather, surface: .blackLeather, noMolecules: true),
        // 51.9 — Développeur : cuir noir et accent cyan.
        .init(id: "developpeur", fr: "Développeur", en: "Developer", emoji: "🧑‍💻", icon: "IconDeveloper", forceDark: true,
              accent: "#4fd6d6", accentLight: "#1d8a91", bgDark: "#0b0c0c", bgLight: "#e8eeee", fgLight: "#121a1a",
              blobs: ["#1f2a2b", "#111415", "#233536"], particles: nil, noAurora: true, scene: .blackLeather, surface: .blackLeather, noMolecules: true),
        // 51.6 — Bolide : rouge course, éclairs jaunes, damier d'arrivée (inspiré des voitures de course, sans personnage).
        .init(id: "bolide", fr: "Bolide", en: "Racer", emoji: "🏎️", icon: "IconRacer", forceDark: true,
              accent: "#ffcf26", accentLight: "#d3121f", bgDark: "#1a0306", bgLight: "#fff2ee", fgLight: "#3d0a0f",
              blobs: ["#d3121f", "#ffb000", "#7a0010"], particles: .embers, scene: .racing),
        // 51.6 — Coucher de soleil : ciel orangé et violet, soleil sur l'horizon, reflets sur la mer.
        .init(id: "coucher", fr: "Coucher de soleil", en: "Sunset", emoji: "🌅", icon: "IconDusk", forceDark: true,
              accent: "#ffb45c", accentLight: "#d8592a", bgDark: "#1d0f2e", bgLight: "#fff1e4", fgLight: "#3d1a24",
              blobs: ["#ff7a59", "#ffb45c", "#7b4bb3"], particles: nil, noAurora: true, scene: .dusk),
        // 51.6 — Bliss : colline verte sous un ciel bleu et quelques nuages (hommage aux fonds d'écran des années 2000).
        .init(id: "bliss", fr: "Bliss", en: "Bliss", emoji: "🏞️", icon: "IconBliss", forceDark: false,
              accent: "#5aa9ff", accentLight: "#1f5fbf", bgDark: "#0d2442", bgLight: "#e6f2ff", fgLight: "#0f2a4a",
              blobs: ["#4aa3ff", "#5cbf4a", "#ffffff"], particles: nil, noAurora: true, scene: .bliss, forceLight: true, noMolecules: true),
        // 60.0 — Rétro 1 bit : gris tramé, pixel art original qui dérive lentement, cartes « fenêtres » à ombre dure.
        .init(id: "retro", fr: "Rétro 1 bit", en: "1-bit Retro", emoji: "🖱️", icon: "IconRetro", forceDark: false,
              accent: "#111111", accentLight: "#111111", bgDark: "#dcdcdc", bgLight: "#dcdcdc", fgLight: "#000000",
              blobs: ["#ffffff", "#9a9a9a", "#000000"], particles: .pixelIcons, noAurora: true, scene: .retro, surface: .pixel,
              forceLight: true, noMolecules: true, fontDesign: .monospaced),
        // 60.0 — Léopard : fond fauve à rosettes, paillettes dorées.
        .init(id: "leopard", fr: "Léopard", en: "Leopard", emoji: "🐆", icon: "IconLeopard", forceDark: true,
              accent: "#f0c070", accentLight: "#a8661f", bgDark: "#1c1108", bgLight: "#fbf1e2", fgLight: "#3a2410",
              blobs: ["#c98a3a", "#6b4320", "#e8c27a"], particles: .goldDust, noAurora: true, scene: .leopard, noMolecules: true),
        // 60.0 — Encyclopédie : page claire quadrillée, liens violets, blocs nets (inspiré des wikis de réduction des risques).
        .init(id: "encyclo", fr: "Encyclopédie", en: "Encyclopedia", emoji: "📚", icon: "IconEncyclo", forceDark: false,
              accent: "#9d8cff", accentLight: "#5a4fcf", bgDark: "#12131c", bgLight: "#f5f6fa", fgLight: "#1d1f2b",
              blobs: ["#5a4fcf", "#2fa4d8", "#ffffff"], particles: nil, noAurora: true, scene: .encyclo, surface: .wiki,
              forceLight: true, noMolecules: true, systemFont: true),
        // 60.0 — Archives : vieux registre sombre, encre dorée, double filet (inspiré des bibliothèques de témoignages).
        .init(id: "archives", fr: "Archives", en: "Archives", emoji: "🗄️", icon: "IconArchives", forceDark: true,
              accent: "#d9b26f", accentLight: "#8a6a2f", bgDark: "#14100a", bgLight: "#f3ead8", fgLight: "#2a2116",
              blobs: ["#3b2a17", "#5a4426", "#2a2016"], particles: nil, noAurora: true, scene: .archives, surface: .archive,
              noMolecules: true, fontDesign: .serif),
        // 60.0 — Futuriste : tout transparent, filets fins, horizon lumineux. Le plus épuré possible.
        .init(id: "futur", fr: "Futuriste", en: "Futuristic", emoji: "🛸", icon: "IconFutur", forceDark: true,
              accent: "#7fe7ff", accentLight: "#0a84ff", bgDark: "#030509", bgLight: "#030509", fgLight: "#ffffff",
              blobs: ["#030509", "#0b1a26", "#7fe7ff"], particles: nil, noAurora: true, scene: .futur, surface: .clear,
              noMolecules: true, systemFont: true),
    ]

    static func find(_ id: String?) -> FantasyTheme? { all.first { $0.id == id } }

    func palette(dark: Bool, glassTint: Double) -> Palette {
        let d = forceLight ? false : (dark || forceDark)
        let acc = Color(hex: d ? accent : accentLight)
        let bg = Color(hex: d ? bgDark : bgLight)
        let fg = d ? Color(white: (surface == .flat || surface == .system || surface == .clear) ? 1 : 0.94) : Color(hex: fgLight)
        // Minimal : texte secondaire plus contrasté (lisibilité).
        let secondary = fg.opacity(surface == .flat || surface == .pixel ? 0.74 : 0.62)
        return Palette(
            accent: acc, accentSoft: acc.opacity(0.18),
            foreground: fg, secondary: secondary, background: bg,
            blob1: Color(hex: blobs[0]).opacity(d ? 0.55 : 0.45),
            blob2: Color(hex: blobs[1]).opacity(d ? 0.45 : 0.40),
            blob3: Color(hex: blobs[2]).opacity(d ? 0.45 : 0.35),
            glassTint: acc.opacity(0.08 + 0.3 * glassTint),
            good: Color(red: 0.30, green: 0.72, blue: 0.45),
            warn: Color(red: 0.95, green: 0.70, blue: 0.22),
            danger: Color(red: 0.95, green: 0.36, blue: 0.32),
            isDark: d)
    }
}

// MARK: - Sélecteur de thème fantaisiste

struct FantasyThemePicker: View {
    @EnvironmentObject private var theme: ThemeStore
    @ObservedObject private var icons = IconStore.shared
    @Environment(\.palette) private var p
    @State private var alsoIcon = true
    @ObservedObject private var shop = ThemeShop.shared
    @State private var locked: FantasyTheme?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    item(nil, emoji: "✨", name: TL("Classique", "Classic"), colors: [p.accent, p.accent.opacity(0.4)])
                    ForEach(FantasyTheme.all) { f in
                        item(f, emoji: f.emoji, name: f.name, colors: f.blobs.map { Color(hex: $0) })
                    }
                }
                .padding(.vertical, 4)
            }
            .scrollClipDisabled()
            Toggle(TL("Changer aussi l’icône de l’app", "Also change the app icon"), isOn: $alsoIcon).font(.tako(.footnote))
        }
        .sheet(item: $locked) { f in ThemeUnlockSheet(theme: f) { select(f) } }
    }

    private func select(_ f: FantasyTheme?) {
        withAnimation(.smooth) { theme.settings.fantasy = f?.id }
        Trophies.shared.event(.theme)
        if alsoIcon { icons.apply(f?.icon ?? "AppIcon") }
    }

    private func item(_ f: FantasyTheme?, emoji: String, name: String, colors: [Color]) -> some View {
        let selected = theme.settings.fantasy == f?.id
        return Button {
            if let f, !shop.isUnlocked(f.id) { locked = f; return }
            select(f)
            Haptics.tap()
        } label: {
            VStack(spacing: 6) {
                Text(emoji).font(.title)
                    .frame(width: 64, height: 64)
                    .background(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(p.accent, lineWidth: selected ? 3 : 0))
                    .overlay(alignment: .topTrailing) { if let f { ThemeLockBadge(id: f.id).offset(x: 4, y: -4) } }
                Text(name).font(.tako(.caption2, weight: .bold)).lineLimit(1)
            }
            .frame(width: 76)
        }
        .buttonStyle(.plain)
    }
}
