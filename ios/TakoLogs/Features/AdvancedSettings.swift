import SwiftUI
import PhotosUI

struct SettingsPage<C: View>: View {
    let kicker: String
    let title: String
    let icon: String
    @ViewBuilder var content: () -> C
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                SectionHeader(kicker: kicker, title: title, subtitle: nil, icon: icon)
                content()
            }
            .padding(16).padding(.bottom, 90)
        }
        .takoScreen()
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct SCard<C: View>: View {
    var title: String? = nil
    @ViewBuilder var content: () -> C
    @Environment(\.palette) private var p
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let title { Text(title).font(.tako(.headline)).foregroundStyle(p.accent) }
            content()
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).glassCard()
    }
}

/// Liste des réglages avancés (affichée dans Réglages).
struct AdvancedSettingsLinks: View {
    @Environment(\.palette) private var p
    var body: some View {
        VStack(spacing: 8) {
            link(TL("Compte et profil", "Account & profile"), "person.crop.circle.fill") { AccountSettingsView() }
            link(TL("Produits et dosages", "Substances & dosing"), "flask.fill") { ProductSettingsView() }
            link(TL("Partage de session", "Session sharing"), "square.and.arrow.up.fill") { ShareSettingsView() }
            link(TL("Notifications de suivi", "Follow-up notifications"), "bell.badge.fill") { CareSettingsView() }
            link(TL("Animations", "Animations"), "sparkles") { AnimationSettingsView() }
            link(TL("Mode compatibilité et performances", "Compatibility & performance"), "speedometer") { PerformanceSettingsView() }
        }
    }

    private func link<D: View>(_ title: String, _ icon: String, @ViewBuilder _ dest: @escaping () -> D) -> some View {
        NavigationLink { dest() } label: {
            HStack(spacing: 12) {
                Image(systemName: icon).foregroundStyle(p.accent).frame(width: 26)
                Text(title).font(.tako(.body, weight: .semibold))
                Spacer()
                Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(p.secondary)
            }
            .padding(.horizontal, 16).padding(.vertical, 13)
            .glassCard(radius: 18, interactive: true)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Performances

struct PerformanceSettingsView: View {
    @ObservedObject private var s = AppSettings.shared
    @Environment(\.palette) private var p

    var body: some View {
        SettingsPage(kicker: TL("Réglages", "Settings"), title: TL("Performances", "Performance"), icon: "speedometer") {
            SCard(title: TL("Mode compatibilité", "Compatibility mode")) {
                Picker("", selection: $s.v.compat) {
                    Text(TL("Auto", "Auto")).tag(AppSettings.Compat.auto)
                    Text(TL("Activé", "On")).tag(AppSettings.Compat.on)
                    Text(TL("Désactivé", "Off")).tag(AppSettings.Compat.off)
                }.pickerStyle(.segmented)
                Text(TL("Auto : garde le Liquid Glass ; sur les iPhone modestes ou en économie d’énergie, allège les animations et dessine les longues listes avec un verre plus simple. Activé : remplace aussi le verre liquide par un matériau léger.",
                        "Auto: keeps Liquid Glass; on modest iPhones or in Low Power Mode, lightens animations and draws long lists with simpler glass. On: also replaces liquid glass with a light material."))
                    .font(.tako(.caption)).foregroundStyle(p.secondary)
                Label(s.lite ? TL("Actuellement : mode allégé", "Currently: lite mode") : TL("Actuellement : qualité maximale", "Currently: full quality"),
                      systemImage: s.lite ? "leaf.fill" : "sparkles").font(.tako(.footnote, weight: .bold)).foregroundStyle(p.accent)
                if AppSettings.isModestDevice {
                    Text(TL("Cet appareil a 4 Go de mémoire ou moins : le mode Auto allège les animations (le Liquid Glass reste actif).", "This device has 4 GB of memory or less: Auto lightens animations (Liquid Glass stays on)."))
                        .font(.tako(.caption)).foregroundStyle(p.secondary)
                }
            }
            SCard(title: TL("Images par seconde des animations", "Animation frame rate")) {
                Picker("", selection: $s.v.animationFPS) {
                    Text("15").tag(15.0); Text("24").tag(24.0); Text("30").tag(30.0); Text("60").tag(60.0)
                }.pickerStyle(.segmented)
                Text(TL("Courbes qui dansent et récepteurs. Les particules sont gérées par le système. Moins = plus fluide sur les anciens iPhone.", "Dancing curves and receptors. Particles are handled by the system. Lower = smoother on older iPhones."))
                    .font(.tako(.caption)).foregroundStyle(p.secondary)
            }
        }
    }
}

// MARK: - Animations

struct AnimationSettingsView: View {
    @ObservedObject private var s = AppSettings.shared
    @EnvironmentObject private var theme: ThemeStore
    @Environment(\.palette) private var p

    var body: some View {
        SettingsPage(kicker: TL("Réglages", "Settings"), title: TL("Animations", "Animations"), icon: "sparkles") {
            SCard {
                Toggle(TL("Apparition / disparition des éléments", "Elements appearing / disappearing"), isOn: $s.v.uiAnimations)
                Toggle(TL("Animations des récepteurs", "Receptor animations"), isOn: $s.v.receptorAnimations)
                Toggle(TL("Animations des substances", "Substance animations"), isOn: $s.v.substanceAnimations)
                Toggle(TL("Tracé animé des courbes", "Animated curve drawing"), isOn: $s.v.curveDrawAnimation)
                Toggle(TL("Particules des thèmes (neige, cœurs…)", "Theme particles (snow, hearts…)"), isOn: $s.v.particles)
                Toggle(TL("Molécules animées en fond", "Rotating molecules in the background"), isOn: $s.v.moleculeBackground)
                Toggle(TL("Fond aurore animé", "Animated aurora background"), isOn: $theme.settings.auroraBackground)
            }
            SCard(title: TL("Aperçu", "Preview")) {
                ReceptorAnimationView(color: p.accent, action: .release, height: 120)
            }
            Text(TL("Si « Réduire les animations » est activé dans Accessibilité, TakoLogs les coupe automatiquement.",
                    "If Reduce Motion is on in Accessibility, TakoLogs turns animations off automatically."))
                .font(.tako(.caption)).foregroundStyle(p.secondary)
        }
    }
}

// MARK: - Produits

struct ProductSettingsView: View {
    @ObservedObject private var s = AppSettings.shared
    @EnvironmentObject private var catalog: Catalog
    @Environment(\.palette) private var p

    var body: some View {
        SettingsPage(kicker: TL("Réglages", "Settings"), title: TL("Produits", "Substances"), icon: "flask.fill") {
            SCard(title: TL("Saisie des prises", "Logging doses")) {
                Picker(TL("Unité par défaut", "Default unit"), selection: $s.v.preferredUnit) {
                    Text(TL("Celle de la fiche", "From the entry")).tag("")
                    ForEach(["mg", "µg", "g", "ml"], id: \.self) { Text($0).tag($0) }
                }
                Picker(TL("Voie par défaut", "Default route"), selection: $s.v.defaultRoute) {
                    Text(TL("Celle de la fiche", "From the entry")).tag("")
                    ForEach(Route.all, id: \.self) { Text(Route.label($0)).tag($0) }
                }
                VStack(alignment: .leading) {
                    Text(TL("Regrouper dans la même session si moins de \(Int(s.v.sessionGapHours)) h d’écart",
                            "Group into the same session within \(Int(s.v.sessionGapHours)) h")).font(.tako(.subheadline))
                    Slider(value: $s.v.sessionGapHours, in: 2...24, step: 1).tint(p.accent)
                }
            }
            SCard(title: TL("Alertes", "Warnings")) {
                Toggle(TL("Confirmer les doses lourdes", "Confirm heavy doses"), isOn: $s.v.heavyDoseConfirm)
                Toggle(TL("Confirmer les mélanges dangereux", "Confirm dangerous mixes"), isOn: $s.v.dangerousMixConfirm)
                Toggle(TL("Alerte substances ultra-puissantes", "Ultra-potent substance warning"), isOn: $s.v.showUltraPotentWarning)
            }
            SCard(title: TL("Courbe de session", "Session curve")) {
                Toggle(TL("Inclure les traitements de fond (médicaments, effets > 16 h)", "Include background medication (effects > 16 h)"), isOn: $s.v.medsInCurve)
                // Par défaut, chaque courbe prend la couleur de sa substance ; ce réglage les unifie avec la couleur du thème.
                Toggle(TL("Unifier les courbes avec la couleur du thème", "Use the theme colour for all curves"),
                       isOn: Binding(get: { !s.v.curveSubstanceColor }, set: { s.v.curveSubstanceColor = !$0 }))
                Text(TL("Désactivé par défaut : un antidépresseur quotidien étirerait la courbe et la Live Activity sur des jours.",
                        "Off by default: a daily antidepressant would stretch the curve and Live Activity over days."))
                    .font(.tako(.caption)).foregroundStyle(p.secondary)
            }
            SCard(title: TL("Catégories masquées dans la recherche", "Categories hidden from search")) {
                FlowLayout(spacing: 6) {
                    ForEach(Catalog.categoryOrder, id: \.self) { c in
                        let hidden = s.v.hiddenCategories.contains(c)
                        TakoChip(text: "\(catalog.categoryEmoji(c)) \(catalog.categoryLabel(c))", icon: hidden ? "eye.slash" : nil, selected: !hidden) {
                            if hidden { s.v.hiddenCategories.removeAll { $0 == c } } else { s.v.hiddenCategories.append(c) }
                        }
                    }
                }
            }
            NavigationLink { SubstanceColorsView() } label: {
                Label(TL("Couleurs et emojis des substances", "Substance colours and emojis"), systemImage: "paintpalette").frame(maxWidth: .infinity)
            }
            .buttonStyle(.glass)
        }
    }
}

// MARK: - Partage

struct ShareSettingsView: View {
    @ObservedObject private var s = AppSettings.shared
    var body: some View {
        SettingsPage(kicker: TL("Réglages", "Settings"), title: TL("Partage de session", "Session sharing"), icon: "square.and.arrow.up.fill") {
            SCard(title: TL("Contenu des stories et PDF", "Story and PDF content")) {
                Toggle(TL("Doses et voies", "Doses and routes"), isOn: $s.v.shareIncludeDoses)
                Toggle(TL("Notes de session", "Session notes"), isOn: $s.v.shareIncludeNotes)
                Toggle(TL("Courbe", "Curve"), isOn: $s.v.shareIncludeCurve)
                Toggle(TL("Mon prénom", "My first name"), isOn: $s.v.shareIncludeName)
                Toggle(TL("Ma photo de profil", "My profile photo"), isOn: $s.v.shareIncludeAvatar)
            }
            SCard(title: TL("Apparence", "Look")) {
                Toggle(TL("Story toujours en sombre", "Always dark story"), isOn: $s.v.shareDarkStory)
            }
        }
    }
}

// MARK: - Notifications de suivi

struct CareSettingsView: View {
    @State private var prefs = CareScheduler.prefs
    @EnvironmentObject private var journal: JournalStore
    @EnvironmentObject private var catalog: Catalog
    @EnvironmentObject private var planner: NotificationPlanner
    @Environment(\.palette) private var p

    var body: some View {
        SettingsPage(kicker: TL("Réglages", "Settings"), title: TL("Suivi", "Follow-up"), icon: "bell.badge.fill") {
            if !planner.authorized {
                Button { Task { await planner.enable() } } label: { Label(TL("Autoriser les notifications", "Allow notifications"), systemImage: "bell").frame(maxWidth: .infinity) }
                    .buttonStyle(.glassProminent)
            }
            SCard {
                Toggle(TL("« Comment ça va ? » après une session", "“How are you?” after a session"), isOn: $prefs.followUp)
                Toggle(TL("Tolérance revenue", "Tolerance back"), isOn: $prefs.toleranceBack)
                Toggle(TL("Bilan du dimanche soir", "Sunday evening recap"), isOn: $prefs.weeklyRecap)
                Toggle(TL("Rappels de Ma pharmacie", "My pharmacy reminders"), isOn: $prefs.pharmacyReminders)
            }
            SCard(title: TL("Astuces", "Tips")) {
                Toggle(TL("Astuce du jour", "Tip of the day"), isOn: $prefs.dailyTip)
                if prefs.dailyTip { Stepper(TL("À \(prefs.tipHour) h", "At \(prefs.tipHour):00"), value: $prefs.tipHour, in: 7...22) }
                Toggle(TL("Accompagnement craving le soir", "Evening craving support"), isOn: $prefs.cravingSupport)
                if prefs.cravingSupport { Stepper(TL("Vers \(prefs.cravingHour) h 30", "Around \(prefs.cravingHour):30"), value: $prefs.cravingHour, in: 16...23) }
            }
            NavigationLink { NotificationSettingsView() } label: {
                Label(TL("Notifications de phase (montée, pic…)", "Phase notifications (onset, peak…)"), systemImage: "waveform.path.ecg").frame(maxWidth: .infinity)
            }.buttonStyle(.glass)
        }
        .onChange(of: prefs) { _, v in
            CareScheduler.prefs = v
            CareScheduler.reschedulePharmacy()
            Task { await CareScheduler.reschedule(journal: journal, catalog: catalog) }
        }
    }
}

// MARK: - Compte et profil

struct AccountSettingsView: View {
    @EnvironmentObject private var profile: ProfileStore
    @EnvironmentObject private var account: AccountStore
    @EnvironmentObject private var journal: JournalStore
    @ObservedObject private var s = AppSettings.shared
    @Environment(\.palette) private var p
    @State private var photo: PhotosPickerItem?
    @State private var resetSent = false

    var body: some View {
        SettingsPage(kicker: TL("Réglages", "Settings"), title: TL("Compte et profil", "Account & profile"), icon: "person.crop.circle.fill") {
            SCard {
                HStack(spacing: 16) {
                    AvatarView(size: 76)
                    VStack(alignment: .leading, spacing: 8) {
                        PhotosPicker(selection: $photo, matching: .images) {
                            Label(TL("Choisir une photo", "Choose a photo"), systemImage: "photo")
                        }
                        .buttonStyle(.glass)
                        if profile.avatar != nil {
                            Button(role: .destructive) { profile.setAvatar(nil) } label: { Text(TL("Retirer", "Remove")) }.font(.tako(.footnote))
                        }
                    }
                }
                TextField(TL("Ton prénom", "Your first name"), text: $profile.profile.firstName).takoField()
                NavigationLink { ProfileEditView() } label: {
                    Label(TL("Corps, tolérances et traitements", "Body, tolerance and medication"), systemImage: "slider.horizontal.3")
                }
            }
            SCard(title: TL("Compte TakoLogs", "TakoLogs account")) {
                if account.isSignedIn, let u = account.user {
                    Text(u.email).font(.tako(.subheadline, weight: .semibold))
                    Toggle(TL("Synchronisation automatique", "Automatic sync"), isOn: $s.v.autoSync)
                    if let d = account.lastSync { Text(TL("Dernière synchro : ", "Last sync: ") + L10n.shared.dateTimeString(d)).font(.tako(.caption)).foregroundStyle(p.secondary) }
                    Button { Task { await account.sync(journal: journal) } } label: { Label(TL("Synchroniser", "Sync now"), systemImage: "arrow.triangle.2.circlepath") }
                        .buttonStyle(.glass)
                    Button {
                        Task { try? await account.forgot(email: u.email); resetSent = true }
                    } label: { Label(TL("Changer mon mot de passe (lien par e-mail)", "Change password (email link)"), systemImage: "key.fill") }
                    if resetSent { Text(T("login.resetSent")).font(.tako(.caption)).foregroundStyle(p.good) }
                    Button(role: .destructive) { Task { await account.logout() } } label: { Label(T("common.signOut"), systemImage: "rectangle.portrait.and.arrow.right") }
                } else {
                    NavigationLink { AccountView() } label: { Label(TL("Se connecter ou créer un compte", "Sign in or create an account"), systemImage: "person.badge.plus") }
                        .buttonStyle(.glassProminent)
                }
            }
        }
        .onChange(of: photo) { _, item in
            Task {
                if let d = try? await item?.loadTransferable(type: Data.self), let img = UIImage(data: d) { profile.setAvatar(img) }
            }
        }
    }
}
