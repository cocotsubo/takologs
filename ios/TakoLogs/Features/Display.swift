import SwiftUI

// MARK: - 51.3 : couleur d'accent et affichage personnalisé

/// Choix manuel de la couleur d'accent. S'applique par-dessus n'importe quel thème (Camel, Néon, Skéomorphisme…).
struct AccentColorCard: View {
    @EnvironmentObject private var theme: ThemeStore
    @Environment(\.palette) private var p

    static let swatches: [(String, String)] = [
        ("#C8964F", "Camel"), ("#D9774B", TL("Terracotta", "Terracotta")), ("#E0B44A", TL("Or", "Gold")),
        ("#3E9B6B", TL("Forêt", "Forest")), ("#2F8FB8", TL("Océan", "Ocean")), ("#3D6FE0", TL("Bleu", "Blue")),
        ("#7B5CE0", TL("Violet", "Violet")), ("#C452B5", TL("Magenta", "Magenta")), ("#E0526E", TL("Rose", "Pink")),
        ("#D9433B", TL("Rouge", "Red")), ("#8A8F98", TL("Gris", "Grey")), ("#111111", TL("Noir", "Black")),
    ]

    private var current: Binding<Color> {
        Binding(get: { theme.settings.accentHex.map { Color(hex: $0) } ?? p.accent },
                set: { theme.settings.accentHex = $0.toHex() })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "eyedropper.halffull").foregroundStyle(p.accent)
                Text(TL("Couleur d’accent", "Accent colour")).font(.tako(.headline))
                Spacer()
                if theme.settings.accentHex != nil {
                    Button(TL("Celle du thème", "Theme colour")) {
                        withAnimation(.smooth) { theme.settings.accentHex = nil }
                        Haptics.tap()
                    }
                    .font(.tako(.caption, weight: .bold))
                }
            }
            Text(TL("Boutons, icônes, courbes et liens prennent cette couleur, quel que soit le thème choisi.",
                    "Buttons, icons, curves and links use this colour, whatever theme you pick."))
                .font(.tako(.caption)).foregroundStyle(p.secondary)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 44), spacing: 10)], spacing: 10) {
                ForEach(Self.swatches, id: \.0) { sw in
                    let on = theme.settings.accentHex?.uppercased() == sw.0.uppercased()
                    Button {
                        withAnimation(.smooth) { theme.settings.accentHex = sw.0 }
                        Haptics.tap()
                    } label: {
                        Circle().fill(Color(hex: sw.0))
                            .frame(width: 40, height: 40)
                            .overlay(Circle().stroke(Color.white.opacity(0.7), lineWidth: on ? 3 : 0).padding(3))
                            .overlay(Circle().stroke(p.foreground.opacity(on ? 0.6 : 0.12), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(sw.1)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            ColorPicker(TL("Autre couleur…", "Other colour…"), selection: current, supportsOpacity: false)
                .font(.tako(.subheadline, weight: .semibold))
            HStack(spacing: 8) {
                Capsule().fill(p.accent).frame(width: 70, height: 30)
                    .overlay(Text("Aa").font(.tako(.caption, weight: .bold)).foregroundStyle(.white))
                Capsule().fill(p.accent.opacity(0.18)).frame(width: 70, height: 30)
                    .overlay(Text("Aa").font(.tako(.caption, weight: .bold)).foregroundStyle(p.accent))
                Image(systemName: "heart.fill").foregroundStyle(p.accent)
                Text(theme.settings.accentHex ?? TL("Couleur du thème", "Theme colour"))
                    .font(.system(.caption, design: .monospaced)).foregroundStyle(p.secondary)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard()
    }
}

/// Page « Affichage personnalisé » : tout ce qui change la façon dont l'app s'affiche, au même endroit.
struct DisplaySettingsView: View {
    @ObservedObject private var s = AppSettings.shared
    @EnvironmentObject private var theme: ThemeStore
    @EnvironmentObject private var journal: JournalStore
    @Environment(\.palette) private var p

    private let sizes: [(Int, String)] = [(-2, TL("Très petit", "Extra small")), (-1, TL("Petit", "Small")), (0, TL("iOS", "iOS")),
                                          (1, TL("Grand", "Large")), (2, TL("Très grand", "Extra large")), (3, TL("Énorme", "Huge"))]

    var body: some View {
        SettingsPage(kicker: TL("Mon TakoLogs", "My TakoLogs"), title: TL("Affichage personnalisé", "Custom display"), icon: "textformat.size") {
            AccentColorCard()

            SCard(title: TL("Texte", "Text")) {
                Text(TL("Taille du texte", "Text size")).font(.tako(.subheadline, weight: .semibold))
                Picker("", selection: $s.v.textSize) {
                    ForEach(sizes, id: \.0) { Text($0.1).tag($0.0) }
                }
                .pickerStyle(.menu)
                Toggle(TL("Texte en gras", "Bold text"), isOn: $s.v.boldText)
                Toggle(TL("Contraste renforcé (texte secondaire plus foncé)", "Higher contrast (darker secondary text)"), isOn: $s.v.highContrast)
                Text(TL("Aperçu : Le journal reste sur ton \(TakoPlatform.device).", "Preview: your journal stays on your \(TakoPlatform.device)."))
                    .font(.tako(.body)).foregroundStyle(p.secondary)
            }

            SCard(title: TL("Couleurs et surfaces", "Colours & surfaces")) {
                Picker(TL("Apparence", "Appearance"), selection: $theme.settings.appearance) {
                    Text(TL("Système", "System")).tag(AppearanceMode.system)
                    Text(TL("Auto", "Auto")).tag(AppearanceMode.auto)
                    Text(TL("Clair", "Light")).tag(AppearanceMode.light)
                    Text(TL("Sombre", "Dark")).tag(AppearanceMode.dark)
                }
                .pickerStyle(.segmented)
                slider(TL("Intensité des couleurs", "Colour vibrance"), value: $theme.settings.vibrance, range: 0.4...1.4, format: { String(format: "%.0f %%", $0 * 100) })
                slider(TL("Teinte du verre", "Glass tint"), value: $theme.settings.glassTint, range: 0...1, format: { String(format: "%.0f %%", $0 * 100) })
                slider(TL("Arrondi des cartes", "Card corner radius"), value: $theme.settings.cornerRadius, range: 10...40, format: { "\(Int($0)) pt" })
                Toggle(TL("Verre transparent (Clear)", "Clear glass"), isOn: $theme.settings.clearGlass)
                Toggle(TL("Fond aurore animé", "Animated aurora background"), isOn: $theme.settings.auroraBackground)
            }

            SCard(title: TL("Accueil et sessions", "Home & sessions")) {
                Toggle(TL("Message de bienvenue avec ton prénom", "Welcome message with your name"), isOn: $s.v.homeGreeting)
                slider(TL("Hauteur de la courbe d’une session", "Session curve height"), value: $s.v.curveHeight, range: 90...260, format: { "\(Int($0)) pt" })
                Toggle(TL("Courbe à la couleur de la substance", "Curve in the substance colour"), isOn: $s.v.curveSubstanceColor)
                Stepper(TL("Décimales des doses : \(s.v.maxDecimals)", "Dose decimals: \(s.v.maxDecimals)"), value: $s.v.maxDecimals, in: 0...3)
                Toggle(TL("Mode discret : masquer les doses dans les sessions", "Discreet mode: hide doses in sessions"), isOn: $s.v.discreetDoses)
            }

            SCard(title: TL("Mouvement et retours", "Motion & feedback")) {
                Toggle(TL("Animation de lancement", "Launch animation"), isOn: $s.v.launchIntro)
                Toggle(TL("Animations de l’interface", "Interface animations"), isOn: $s.v.uiAnimations)
                Toggle(TL("Molécules en fond", "Molecules in the background"), isOn: $s.v.moleculeBackground)
                Toggle(TL("Particules des thèmes", "Theme particles"), isOn: $s.v.particles)
                Toggle(TL("Retour haptique (vibrations)", "Haptic feedback"), isOn: $s.v.haptics)
                Toggle(TL("Clignotement des fiches dangereuses", "Flash on dangerous cards"), isOn: $s.v.dangerFlash)
                Toggle(TL("Fiches teintées à la couleur de la molécule", "Cards tinted with the molecule colour"), isOn: $s.v.substanceTint)
            }

            SCard(title: TL("Mode démonstration", "Demo mode")) {
                Toggle(TL("Afficher un journal de démonstration", "Show a demo journal"), isOn: Binding(
                    get: { s.v.demoMode },
                    set: { on in s.v.demoMode = on; journal.setDemo(on); Haptics.success() }))
                Text(TL("Pour présenter l’app (capture, salon, proche, structure de RdR) : 45 jours de données factices et sobres — café, thé, un verre au dîner, CBD, sommeil, antidouleurs, sevrage tabagique. Ton vrai journal reste caché et intact, la synchronisation et le partage sont coupés. La démo s’arrête aussi au prochain lancement.",
                        "To show the app (screenshots, events, friends, harm-reduction services): 45 days of sober fake data. Your real journal stays hidden and untouched; sync and sharing are off. The demo also ends at next launch."))
                    .font(.tako(.caption)).foregroundStyle(p.secondary)
                if s.v.demoMode {
                    Button { journal.setDemo(false); journal.setDemo(true); Haptics.tap() } label: {
                        Label(TL("Générer d’autres données", "Generate new data"), systemImage: "dice.fill")
                    }
                }
            }

            SCard(title: TL("Aller plus loin", "Go further")) {
                link(TL("Thèmes, icône et fond d’écran", "Themes, icon & wallpaper"), "paintbrush.fill") { SettingsView(part: .customize) }
                link(TL("Couleurs et emojis des substances", "Substance colours and emojis"), "paintpalette") { SubstanceColorsView() }
                link(TL("Animations en détail", "Animations in detail"), "sparkles") { AnimationSettingsView() }
                link(TL("Mode compatibilité et performances", "Compatibility & performance"), "speedometer") { PerformanceSettingsView() }
            }

            Button(role: .destructive) {
                withAnimation(.smooth) {
                    s.v.textSize = 0; s.v.boldText = false; s.v.highContrast = false; s.v.haptics = true
                    s.v.launchIntro = true; s.v.curveHeight = 130; s.v.maxDecimals = 2; s.v.discreetDoses = false
                    s.v.homeGreeting = true; theme.settings.accentHex = nil
                }
            } label: {
                Label(TL("Rétablir l’affichage par défaut", "Reset display to default"), systemImage: "arrow.counterclockwise").frame(maxWidth: .infinity)
            }
            .buttonStyle(.glass)
        }
    }

    private func slider(_ title: String, value: Binding<Double>, range: ClosedRange<Double>, format: @escaping (Double) -> String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title).font(.tako(.subheadline, weight: .semibold))
                Spacer()
                Text(format(value.wrappedValue)).font(.tako(.caption)).foregroundStyle(p.secondary).monospacedDigit()
            }
            Slider(value: value, in: range).tint(p.accent)
        }
    }

    private func link<D: View>(_ title: String, _ icon: String, @ViewBuilder _ dest: @escaping () -> D) -> some View {
        NavigationLink { dest() } label: {
            HStack(spacing: 12) {
                Image(systemName: icon).foregroundStyle(p.accent).frame(width: 26)
                Text(title).font(.tako(.subheadline, weight: .semibold))
                Spacer()
                Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(p.secondary)
            }
            .padding(.vertical, 4)
        }
        .buttonStyle(.plain)
    }
}
