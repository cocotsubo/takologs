import SwiftUI
import UIKit

/// Icône choisie (persistée, et appliquée à l'écran d'accueil iOS).
@MainActor
final class IconStore: ObservableObject {
    static let shared = IconStore()
    @Published private(set) var current: String

    init() {
        current = UserDefaults.standard.string(forKey: "takologs-icon") ?? UIApplication.shared.alternateIconName ?? "AppIcon"
    }

    var choice: AppIconChoice { AppIconChoice.all.first { $0.id == current } ?? AppIconChoice.all[0] }

    func apply(_ id: String) {
        current = id
        UserDefaults.standard.set(id, forKey: "takologs-icon")
        guard UIApplication.shared.supportsAlternateIcons else { return }
        let target: String? = id == "AppIcon" ? nil : id
        guard UIApplication.shared.alternateIconName != target else { return }
        UIApplication.shared.setAlternateIconName(target) { _ in }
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
        .init(id: "AppIcon", fr: "Sable", en: "Sand"),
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
    ]
}

struct AppIconPicker: View {
    @ObservedObject private var icons = IconStore.shared
    @Environment(\.palette) private var p

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            grid(AppIconChoice.all.filter { !$0.fantasy })
            Text(TL("Fantaisie", "Fun")).font(.tako(.footnote, weight: .bold)).foregroundStyle(p.secondary)
            grid(AppIconChoice.all.filter { $0.fantasy })
        }
    }

    private func grid(_ list: [AppIconChoice]) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 72), spacing: 12)], spacing: 12) {
            ForEach(list) { icon in
                Button {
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
                Text(TL("Un projet de Corentin D.", "A project by Corentin D.")).font(.tako(.headline))
            }
            Text(TL("Bravo et merci à Corentin D. pour la création de TakoLogs — un outil libre, pensé par et pour la communauté psychonaute.",
                    "Congrats and thanks to Corentin D. for creating TakoLogs — a free tool made by and for the psychonaut community."))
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
