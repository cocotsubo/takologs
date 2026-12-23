import SwiftUI
import UIKit

/// Icône choisie (persistée, et appliquée à l'écran d'accueil iOS).
@MainActor
final class IconStore: ObservableObject {
    static let shared = IconStore()
    @Published private(set) var current: String

    init() {
        current = UserDefaults.standard.string(forKey: "takologs-icon") ?? UIApplication.shared.alternateIconName ?? "AppIcon"
        // 51.2 : l'icône Camel est devenue l'icône principale. Un ancien choix « IconCamel » revient sur l'icône principale.
        if current == "IconCamel" {
            DispatchQueue.main.async { IconStore.shared.apply("AppIcon") }
        }
    }

    var choice: AppIconChoice {
        AppIconChoice.all.first { $0.id == current }
            ?? (UIImage(named: "Preview" + current) != nil ? AppIconChoice(id: current, fr: current, en: current, fantasy: true) : AppIconChoice.all[0])
    }

    func apply(_ id: String) {
        if id != current { Trophies.shared.event(.appIcon) }
        current = id
        UserDefaults.standard.set(id, forKey: "takologs-icon")
        guard UIApplication.shared.supportsAlternateIcons else { return }
        let target: String? = id == "AppIcon" ? nil : id
        guard UIApplication.shared.alternateIconName != target else { return }
        UIApplication.shared.setAlternateIconName(target) { error in
            // 51.8 : iOS refuse parfois le changement pendant une transition (feuille, animation) : on réessaie une fois.
            guard error != nil else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                guard UIApplication.shared.alternateIconName != target else { return }
                UIApplication.shared.setAlternateIconName(target) { _ in }
            }
        }
    }
}

/// Logo complet : l'icône choisie dans les réglages + « TakoLogs ».
struct TakoLogo: View {
    var size: CGFloat = 56
    var showWordmark = true
    var vertical = false
    @Environment(\.palette) private var p
    @ObservedObject private var icons = IconStore.shared
    @ObservedObject private var settings = AppSettings.shared
    @State private var float = false

    var body: some View {
        let icon = Image(icons.choice.preview)
            .resizable().scaledToFit()
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: size * 0.225, style: .continuous))
            .shadow(color: p.accent.opacity(0.35), radius: size * 0.18, y: size * 0.06)
            .offset(y: float ? -size * 0.04 : size * 0.02)
        // Titre en Josefin Sans Bold, plus grand et resserré, comme sur le site.
        let word = HStack(spacing: 0) {
            Text("Tako").foregroundStyle(p.foreground)
            Text("Logs").foregroundStyle(p.accent)
        }
        .font(TakoFonts.heading(size * 0.74, weight: .bold))
        .tracking(-size * 0.012)
        .shadow(color: p.accent.opacity(0.18), radius: 6, y: 2)
        Group {
            if vertical {
                VStack(spacing: size * 0.2) { icon; if showWordmark { word } }
            } else {
                HStack(spacing: size * 0.22) { icon; if showWordmark { word } }
            }
        }
        .onAppear {
            guard settings.v.uiAnimations, !settings.lite, size >= 40 else { return }
            withAnimation(.easeInOut(duration: 2.6).repeatForever(autoreverses: true)) { float = true }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("TakoLogs")
    }
}

/// Icônes de l'app au choix (Réglages et premier démarrage).
struct AppIconChoice: Identifiable {
    var id: String          // nom de l'appiconset ; "AppIcon" = icône principale
    var fr: String
    var en: String
    var fantasy = false
    var label: String { TL(fr, en) }
    var preview: String { "Preview" + id }

    static let all: [AppIconChoice] = [
        // 51.2 : l'icône principale est le logo officiel (Camel). L'ancienne icône Sable devient une alternative.
        .init(id: "AppIcon", fr: "TakoLogs", en: "TakoLogs"),
        .init(id: "IconSand", fr: "Sable", en: "Sand"),
        .init(id: "IconNight", fr: "Nuit", en: "Night"),
        .init(id: "IconMono", fr: "Papier", en: "Paper"),
        .init(id: "IconInk", fr: "Encre", en: "Ink"),
        .init(id: "IconAurora", fr: "Aurore", en: "Aurora"),
        .init(id: "IconOcean", fr: "Océan", en: "Ocean"),
        .init(id: "IconCurve", fr: "Courbe", en: "Curve"),
        .init(id: "IconNoel", fr: "Noël", en: "Christmas", fantasy: true),
        .init(id: "IconLove", fr: "Amour", en: "Love", fantasy: true),
        .init(id: "IconLab", fr: "Labo", en: "Lab", fantasy: true),
        .init(id: "IconOLED", fr: "OLED", en: "OLED", fantasy: true),
        .init(id: "IconHalloween", fr: "Halloween", en: "Halloween", fantasy: true),
        .init(id: "IconNeon", fr: "Néon", en: "Neon", fantasy: true),
        .init(id: "IconGalaxy", fr: "Galaxie", en: "Galaxy", fantasy: true),
        .init(id: "IconEden", fr: "Eden", en: "Eden", fantasy: true),
        .init(id: "IconGTA6", fr: "GTA VI", en: "GTA VI", fantasy: true),
        .init(id: "IconGold", fr: "Gold", en: "Gold", fantasy: true),
        .init(id: "IconBreakingBad", fr: "Breaking Bad", en: "Breaking Bad", fantasy: true),
        .init(id: "IconMatrix", fr: "Matrix", en: "Matrix", fantasy: true),
        .init(id: "IconPride", fr: "Fiertés", en: "Pride", fantasy: true),
        .init(id: "IconMinimal", fr: "Minimal", en: "Minimal", fantasy: true),
        .init(id: "IconAstronaut", fr: "Astronaute", en: "Astronaut", fantasy: true),
        .init(id: "IconLSD", fr: "LSD", en: "LSD", fantasy: true),
        .init(id: "IconSnow", fr: "Neige", en: "Snow", fantasy: true),
        .init(id: "IconWeed", fr: "Weed", en: "Weed", fantasy: true),
        .init(id: "IconCyberpunk", fr: "Cyberpunk", en: "Cyberpunk", fantasy: true),
        .init(id: "IconLeather", fr: "Hermès", en: "Hermès", fantasy: true),
        .init(id: "IconSkeuo", fr: "Skéomorphisme", en: "Skeuomorphism", fantasy: true),
        // 51.8 : icônes des thèmes 51.6 et 51.7, absentes de la liste (le logo de l'app retombait sur l'icône par défaut).
        .init(id: "IconDrank", fr: "Purple Drank", en: "Purple Drank", fantasy: true),
        .init(id: "IconClassic", fr: "iOS classique", en: "Classic iOS", fantasy: true),
        .init(id: "IconAero", fr: "Aero Glass", en: "Aero Glass", fantasy: true),
        .init(id: "IconDune", fr: "Blanc / sable", en: "White / sand", fantasy: true),
        .init(id: "IconFire", fr: "Feu", en: "Fire", fantasy: true),
        .init(id: "IconLeatherBlack", fr: "Cuir noir", en: "Black leather", fantasy: true),
        .init(id: "IconRacer", fr: "Bolide", en: "Racer", fantasy: true),
        .init(id: "IconDusk", fr: "Coucher de soleil", en: "Sunset", fantasy: true),
        .init(id: "IconBliss", fr: "Bliss", en: "Bliss", fantasy: true),
        .init(id: "IconDeveloper", fr: "Développeur", en: "Developer", fantasy: true),
        // 60.0
        .init(id: "IconRetro", fr: "Rétro 1 bit", en: "1-bit Retro", fantasy: true),
        .init(id: "IconLeopard", fr: "Léopard", en: "Leopard", fantasy: true),
        .init(id: "IconEncyclo", fr: "Encyclopédie", en: "Encyclopedia", fantasy: true),
        .init(id: "IconArchives", fr: "Archives", en: "Archives", fantasy: true),
        .init(id: "IconFutur", fr: "Futuriste", en: "Futuristic", fantasy: true),
    ]
}

struct AppIconPicker: View {
    @ObservedObject private var icons = IconStore.shared
    @ObservedObject private var shop = ThemeShop.shared
    @Environment(\.palette) private var p
    @State private var locked: FantasyTheme?

    /// 51.9 : l'icône d'un thème verrouillé est verrouillée avec lui.
    private func lockingTheme(_ icon: AppIconChoice) -> FantasyTheme? {
        guard icon.fantasy, let f = FantasyTheme.all.first(where: { $0.icon == icon.id }), !shop.isUnlocked(f.id) else { return nil }
        return f
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            grid(AppIconChoice.all.filter { !$0.fantasy })
            Text(TL("Fantaisie", "Fun")).font(.tako(.footnote, weight: .bold)).foregroundStyle(p.secondary)
            grid(AppIconChoice.all.filter { $0.fantasy })
        }
        .sheet(item: $locked) { f in ThemeUnlockSheet(theme: f) }
    }

    private func grid(_ list: [AppIconChoice]) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 72), spacing: 12)], spacing: 12) {
            ForEach(list) { icon in
                Button {
                    if let f = lockingTheme(icon) { locked = f; return }
                    icons.apply(icon.id)
                    Haptics.tap()
                } label: {
                    VStack(spacing: 6) {
                        Image(icon.preview).resizable().scaledToFit()
                            .frame(width: 62, height: 62)
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .stroke(p.accent, lineWidth: icons.current == icon.id ? 3 : 0))
                            .shadow(color: .black.opacity(0.15), radius: 4, y: 2)
                            .overlay(alignment: .topTrailing) {
                                if lockingTheme(icon) != nil {
                                    Image(systemName: "lock.fill").font(.system(size: 10, weight: .bold)).foregroundStyle(.white)
                                        .padding(5).background(Circle().fill(.black.opacity(0.55))).offset(x: 4, y: -4)
                                }
                            }
                        Text(icon.label).font(.tako(.caption2, weight: .bold))
                    }
                }
                .buttonStyle(.plain)
            }
        }
    }
}

/// Crédits + lien GitHub (accueil, Réglages, À propos).
struct CreditsCard: View {
    @Environment(\.palette) private var p
    static let github = URL(string: "https://github.com/cocotsubo/takohelp")!

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                TakoLogo(size: 26, showWordmark: false)
                Text(TL("Fait en Europe avec amour de la RDR par Takotsubo", "Made in Europe with love for harm reduction by Takotsubo")).font(.tako(.headline))
            }
            Text(TL("TakoLogs est un outil libre de réduction des risques, pensé par et pour la communauté psychonaute.",
                    "TakoLogs is a free harm reduction tool, made by and for the psychonaut community."))
                .font(.tako(.footnote)).foregroundStyle(p.secondary)
            Link(destination: Self.github) {
                Label(TL("Voir le projet sur GitHub", "View the project on GitHub"), systemImage: "chevron.left.forwardslash.chevron.right")
                    .font(.tako(.footnote, weight: .bold)).frame(maxWidth: .infinity)
            }
            .buttonStyle(.glass)
            // Lot 11 : réseaux sociaux @TakoLogs (adresses à vérifier avant publication, cf. Notion).
            HStack(spacing: 8) {
                ForEach(Self.socials, id: \.0) { item in
                    Link(destination: item.1) {
                        Text(item.0).font(.tako(.caption, weight: .bold)).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glass)
                }
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).glassCard()
    }

    static let socials: [(String, URL)] = [
        ("Instagram", URL(string: "https://www.instagram.com/takologs")!),
        ("X", URL(string: "https://x.com/TakoLogs")!),
        ("TikTok", URL(string: "https://www.tiktok.com/@takologs")!),
    ]
}
