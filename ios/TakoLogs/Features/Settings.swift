import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @EnvironmentObject private var theme: ThemeStore
    @EnvironmentObject private var l10n: L10n
    @EnvironmentObject private var journal: JournalStore
    @EnvironmentObject private var prefs: UserPrefs
    @EnvironmentObject private var live: LiveActivityManager
    @EnvironmentObject private var account: AccountStore
    @Environment(\.palette) private var p

    @State private var photo: PhotosPickerItem?
    @State private var showImporter = false
    @State private var importMessage: String?
    @State private var exportURL: URL?
    @State private var confirmErase = false
    @EnvironmentObject private var profile: ProfileStore
    @ObservedObject private var backup = BackupService.shared
    @State private var pickingFolder = false
    @State private var restoreAsk = false
    @State private var serverStatus: String?
    @State private var serverURL = UserDefaults.standard.string(forKey: ServerConfig.key) ?? UserDefaults.standard.string(forKey: ServerConfig.detectedKey) ?? ServerConfig.defaultURL

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                SectionHeader(kicker: T("profile.settingsTitle"), title: T("profile.title"), subtitle: T("profile.subtitle"), icon: "paintpalette.fill")
                profileSection
                NavigationLink { PrivacyView() } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "lock.shield.fill").font(.title2).foregroundStyle(p.accent)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(TL("Confidentialité et verrouillage", "Privacy & lock")).font(.tako(.headline))
                            Text(TL("Code, \(AppLock.shared.biometryName), journal leurre, ce qui est partagé", "Passcode, \(AppLock.shared.biometryName), decoy journal, what is shared"))
                                .font(.tako(.caption)).foregroundStyle(p.secondary)
                        }
                        Spacer()
                        Image(systemName: "chevron.right").foregroundStyle(p.secondary)
                    }
                    .padding(16).glassCard(interactive: true)
                }
                .buttonStyle(.plain)
                card(TL("Réglages avancés", "Advanced settings"), icon: "gearshape.2.fill") { AdvancedSettingsLinks() }
                card(TL("Thèmes fantaisie", "Fun themes"), icon: "wand.and.stars") { FantasyThemePicker() }
                themeSection
                iconSection
                glassSection
                wallpaperSection
                languageSection
                liveSection
                healthSection
                dataSection
                backupSection
                serverSection
                CreditsCard()
                Button(role: .destructive) { theme.reset() } label: { Label(T("common.reset") + " – " + T("common.theme"), systemImage: "arrow.counterclockwise").frame(maxWidth: .infinity) }
                    .buttonStyle(.glass)
            }
            .padding(16)
            .padding(.bottom, 90)
        }
        .takoScreen()
        .navigationBarTitleDisplayMode(.inline)
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [.json, .plainText, .data]) { result in
            switch result {
            case .success(let url):
                let ok = url.startAccessingSecurityScopedResource()
                defer { if ok { url.stopAccessingSecurityScopedResource() } }
                do {
                    let data = try Data(contentsOf: url)
                    let n = try journal.importFile(data: data)
                    importMessage = T("profile.importOk", ["n": "\(n)"])
                } catch {
                    importMessage = (error as? LocalizedError)?.errorDescription ?? T("profile.importBad")
                }
            case .failure:
                importMessage = T("profile.importBad")
            }
        }
        .alert(importMessage ?? "", isPresented: Binding(get: { importMessage != nil }, set: { if !$0 { importMessage = nil } })) {
            Button("OK", role: .cancel) {}
        }
        .confirmationDialog(TL("Effacer tout le journal de cet appareil ?", "Erase the entire journal on this device?"), isPresented: $confirmErase, titleVisibility: .visible) {
            Button(T("common.delete"), role: .destructive) { journal.eraseAll() }
        }
        .onChange(of: photo) { _, item in
            Task {
                if let data = try? await item?.loadTransferable(type: Data.self), let img = UIImage(data: data) {
                    theme.setWallpaper(img)
                }
            }
        }
    }

    // MARK: Thème

    private var themeSection: some View {
        let s = theme.settings
        return card(T("profile.appearance"), icon: "paintpalette") {
            Picker(T("common.theme"), selection: binding(\.appearance)) {
                Text(TL("Système", "System")).tag(AppearanceMode.system)
                Text(T("common.auto")).tag(AppearanceMode.auto)
                Text(T("common.light")).tag(AppearanceMode.light)
                Text(T("common.dark")).tag(AppearanceMode.dark)
            }
            .pickerStyle(.segmented)

            Text(T("common.color")).font(.tako(.footnote, weight: .bold)).foregroundStyle(p.secondary)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 74), spacing: 10)], spacing: 10) {
                ForEach(ThemeStore.presets) { pr in
                    Button {
                        theme.settings.fantasy = nil; theme.settings.hue = pr.hue
                        theme.settings.accentHex = nil
                        theme.settings.background1Hex = nil; theme.settings.background2Hex = nil; theme.settings.background3Hex = nil
                        Haptics.tap()
                    } label: {
                        VStack(spacing: 4) {
                            Text(pr.emoji).font(.tako(.title2))
                            Text(pr.name).font(.tako(.caption2, weight: .bold))
                        }
                        .frame(maxWidth: .infinity).padding(.vertical, 10)
                        .glassEffect(.regular.tint(TakoColor.hsl(max(pr.hue, 0), pr.hue < 0 ? 0 : 0.6, 0.55).opacity(0.5)), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(p.accent, lineWidth: (s.hue == pr.hue && s.accentHex == nil) ? 2 : 0))
                    }
                    .buttonStyle(.plain)
                }
            }

            Text(T("common.customHue")).font(.tako(.footnote, weight: .bold)).foregroundStyle(p.secondary)
            Slider(value: Binding(get: { max(theme.settings.hue, 0) }, set: { theme.settings.hue = $0; theme.settings.accentHex = nil }), in: 0...360)
                .tint(p.accent)

            Toggle(TL("Couleur d’accent libre", "Free accent colour"), isOn: Binding(
                get: { theme.settings.accentHex != nil },
                set: { on in theme.settings.accentHex = on ? p.accent.toHex() : nil }))
            if theme.settings.accentHex != nil {
                ColorPicker(TL("Accent", "Accent"), selection: hexBinding(\.accentHex, fallback: p.accent), supportsOpacity: false)
            }

            Toggle(TL("Fond personnalisé (aurore)", "Custom background (aurora)"), isOn: Binding(
                get: { theme.settings.background1Hex != nil },
                set: { on in
                    if on {
                        theme.settings.background1Hex = p.blob1.toHex(); theme.settings.background2Hex = p.blob2.toHex(); theme.settings.background3Hex = p.blob3.toHex()
                    } else {
                        theme.settings.background1Hex = nil; theme.settings.background2Hex = nil; theme.settings.background3Hex = nil
                    }
                }))
            if theme.settings.background1Hex != nil {
                ColorPicker(TL("Fond 1", "Background 1"), selection: hexBinding(\.background1Hex, fallback: p.blob1), supportsOpacity: false)
                ColorPicker(TL("Fond 2", "Background 2"), selection: hexBinding(\.background2Hex, fallback: p.blob2), supportsOpacity: false)
                ColorPicker(TL("Fond 3", "Background 3"), selection: hexBinding(\.background3Hex, fallback: p.blob3), supportsOpacity: false)
            }

            labeledSlider(TL("Intensité des couleurs", "Colour vibrance"), value: binding(\.vibrance), range: 0.4...1.4)
        }
    }

    private var glassSection: some View {
        card("Liquid Glass", icon: "circle.hexagongrid.fill") {
            Toggle(TL("Verre transparent (Clear)", "Clear glass"), isOn: binding(\.clearGlass))
            labeledSlider(TL("Teinte du verre", "Glass tint"), value: binding(\.glassTint), range: 0...1)
            labeledSlider(TL("Arrondi des cartes", "Card corner radius"), value: binding(\.cornerRadius), range: 10...40)
            // Passe 7 : la police est toujours Josefin Sans ; le sélecteur est remplacé par un diagnostic.
            FontDiagnosticView()
            Toggle(TL("Fond aurore animé", "Aurora background"), isOn: binding(\.auroraBackground))
            Toggle(T("profile.motion"), isOn: binding(\.reduceMotion))
        }
    }

    private var wallpaperSection: some View {
        card(TL("Fond d’écran", "Wallpaper"), icon: "photo.fill") {
            HStack {
                PhotosPicker(selection: $photo, matching: .images) {
                    Label(TL("Choisir une photo", "Choose a photo"), systemImage: "photo.on.rectangle").frame(maxWidth: .infinity)
                }
                .buttonStyle(.glass)
                if theme.settings.hasWallpaper {
                    Button(role: .destructive) { theme.setWallpaper(nil) } label: { Image(systemName: "trash") }.buttonStyle(.glass)
                }
            }
            if theme.settings.hasWallpaper {
                labeledSlider(TL("Flou", "Blur"), value: binding(\.wallpaperBlur), range: 0...40)
                labeledSlider(TL("Opacité", "Opacity"), value: binding(\.wallpaperOpacity), range: 0.1...1)
            }
        }
    }

    // MARK: Langue / Live Activity

    private var languageSection: some View {
        card(T("common.language"), icon: "globe") {
            Picker(T("common.language"), selection: $l10n.preference) {
                Text(T("common.detectRegion")).tag(LangPref.auto)
                Text(T("common.french")).tag(LangPref.fr)
                Text(T("common.english")).tag(LangPref.en)
            }
            .pickerStyle(.segmented)
            Text(T("profile.regionNote")).font(.tako(.caption)).foregroundStyle(p.secondary)
            TextField(T("profile.displayNamePh"), text: $prefs.displayName).takoField()
        }
    }

    private var liveSection: some View {
        card(TL("Dynamic Island & notifications", "Dynamic Island & notifications"), icon: "capsule.portrait.fill") {
            Toggle(TL("Live Activity (courbe sur l’écran verrouillé et la Dynamic Island)", "Live Activity (curve on Lock Screen and Dynamic Island)"), isOn: $live.enabled)
            if !live.areActivitiesAvailable {
                Text(TL("Les activités en direct sont désactivées dans Réglages › TakoLogs.", "Live Activities are disabled in Settings › TakoLogs.")).font(.tako(.caption)).foregroundStyle(p.warn)
            }
            if let e = live.lastError { Text(e).font(.tako(.caption)).foregroundStyle(p.danger) }
            NavigationLink(value: AppPage.notifications) {
                Label(T("notify.customize"), systemImage: "bell.badge.fill")
            }
        }
    }

    // MARK: Données

    // MARK: Profil, icône, santé, sauvegarde

    private var profileSection: some View {
        card(profile.greeting, icon: "person.crop.circle.fill") {
            NavigationLink { AccountSettingsView() } label: {
                HStack(spacing: 12) {
                    AvatarView(size: 52)
                    VStack(alignment: .leading) {
                        Text(profile.name.isEmpty ? TL("Ton profil", "Your profile") : profile.name).font(.tako(.headline))
                        Text(TL("Photo, compte, synchronisation", "Photo, account, sync")).font(.tako(.caption)).foregroundStyle(p.secondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.right").foregroundStyle(p.secondary)
                }
            }
            .buttonStyle(.plain)
            TextField(TL("Ton prénom", "Your first name"), text: $profile.profile.firstName).takoField()
            NavigationLink { ProfileEditView() } label: {
                Label(TL("Corps, tolérances et traitements", "Body, tolerance and medication"), systemImage: "slider.horizontal.3")
            }
            NavigationLink { SubstanceColorsView() } label: {
                Label(TL("Couleurs et emojis des substances", "Substance colours and emojis"), systemImage: "paintpalette")
            }
            Button { profile.onboardingDone = false } label: {
                Label(TL("Revoir l’écran de bienvenue", "Replay the welcome screens"), systemImage: "sparkles")
            }
        }
    }

    private var iconSection: some View {
        card(TL("Icône de l’app", "App icon"), icon: "app.badge.fill") { AppIconPicker() }
    }

    private var healthSection: some View {
        card(TL("Santé", "Health"), icon: "heart.fill") {
            Toggle(TL("Fréquence cardiaque depuis Santé", "Heart rate from Health"), isOn: Binding(
                get: { profile.healthEnabled },
                set: { on in
                    if on { Task { profile.healthEnabled = await HealthService.shared.requestAccess() } } else { profile.healthEnabled = false }
                }))
            Text(TL("Le pouls s’affiche sur la courbe, dans la session et dans la Live Activity. Rien n’est envoyé au serveur.",
                    "Your pulse shows on the curve, in the session and in the Live Activity. Nothing is sent to the server."))
                .font(.tako(.caption)).foregroundStyle(p.secondary)
        }
    }

    private var backupSection: some View {
        card(TL("Sauvegarde iCloud", "iCloud backup"), icon: "icloud.fill") {
            Text(TL("TakoLogs écrit une copie du journal dans le dossier choisi (iCloud Drive conseillé) après chaque modification, et garde 14 jours d’historique.",
                    "TakoLogs writes a copy of your journal to the chosen folder (iCloud Drive recommended) after every change, keeping 14 days of history."))
                .font(.tako(.caption)).foregroundStyle(p.secondary)
            Button { pickingFolder = true } label: {
                Label(backup.folderName.map { TL("Dossier : \($0)", "Folder: \($0)") } ?? TL("Choisir un dossier iCloud Drive", "Choose an iCloud Drive folder"),
                      systemImage: backup.isConfigured ? "checkmark.icloud.fill" : "folder.badge.plus").frame(maxWidth: .infinity)
            }.buttonStyle(.glass)
            if backup.isConfigured {
                HStack {
                    Button { if let d = journal.exportJSON() { backup.backup(d) } } label: { Label(TL("Sauvegarder", "Back up now"), systemImage: "arrow.up.to.line").frame(maxWidth: .infinity) }
                        .buttonStyle(.glass)
                    Button { restoreAsk = true } label: { Label(TL("Restaurer", "Restore"), systemImage: "arrow.down.to.line").frame(maxWidth: .infinity) }
                        .buttonStyle(.glass)
                }
                if let d = backup.lastBackup { Text(TL("Dernière sauvegarde : ", "Last backup: ") + L10n.shared.dateTimeString(d)).font(.tako(.caption)).foregroundStyle(p.secondary) }
                Button(role: .destructive) { backup.clear() } label: { Text(TL("Arrêter la sauvegarde", "Stop backing up")) }.font(.tako(.footnote))
            }
            if let e = backup.lastError { Text(e).font(.tako(.caption)).foregroundStyle(p.danger) }
        }
        .fileImporter(isPresented: $pickingFolder, allowedContentTypes: [.folder]) { r in
            if case .success(let url) = r { backup.setFolder(url); if let d = journal.exportJSON() { backup.backup(d) } }
        }
        .confirmationDialog(TL("Fusionner la sauvegarde avec le journal actuel ?", "Merge the backup into the current journal?"), isPresented: $restoreAsk, titleVisibility: .visible) {
            Button(TL("Fusionner", "Merge")) {
                if let d = backup.latestBackupData(), let db = try? JSONDecoder().decode(JournalDB.self, from: d) { journal.merge(db); importMessage = TL("Sauvegarde restaurée.", "Backup restored.") }
            }
        }
    }

    private var dataSection: some View {
        card(T("profile.data"), icon: "externaldrive.fill") {
            Text(T("profile.dataHint")).font(.tako(.caption)).foregroundStyle(p.secondary)
            Menu {
                ForEach(ExportFormat.allCases) { f in
                    Button(f.label) { exportURL = writeTemp(f.fileName, JournalExporter.data(f, journal: journal)) }
                }
            } label: {
                Label(TL("Exporter le journal…", "Export journal…"), systemImage: "square.and.arrow.up").font(.tako(.footnote, weight: .bold)).frame(maxWidth: .infinity)
            }
            .buttonStyle(.glass)
            if let url = exportURL {
                ShareLink(item: url) { Label(url.lastPathComponent, systemImage: "square.and.arrow.up.fill").frame(maxWidth: .infinity) }.buttonStyle(.glassProminent)
            }
            Button { showImporter = true } label: { Label(T("profile.import"), systemImage: "square.and.arrow.down").frame(maxWidth: .infinity) }.buttonStyle(.glass)
            Text(TL("Import accepté : TakoLogs, PsychonautWiki Journal et Piru (.json non chiffré).",
                    "Accepted imports: TakoLogs, PsychonautWiki Journal and Piru (unencrypted .json).")).font(.tako(.caption)).foregroundStyle(p.secondary)
            Button(role: .destructive) { confirmErase = true } label: { Label(T("profile.dangerZone"), systemImage: "trash").frame(maxWidth: .infinity) }.buttonStyle(.glass)
        }
    }

    private var serverSection: some View {
        card(TL("Serveur TakoLogs", "TakoLogs server"), icon: "server.rack") {
            TextField("https://www.takologs.com", text: $serverURL)
                .textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.URL).takoField()
                .onSubmit { UserDefaults.standard.set(serverURL, forKey: ServerConfig.key) }
            HStack {
                Button(T("common.save")) { UserDefaults.standard.set(serverURL, forKey: ServerConfig.key) }.buttonStyle(.glass)
                Button {
                    serverStatus = TL("Recherche…", "Searching…")
                    Task {
                        if let found = await ServerConfig.detect() {
                            serverURL = found
                            serverStatus = TL("✓ Serveur trouvé : \(found)", "✓ Server found: \(found)")
                        } else {
                            serverStatus = TL("Aucun serveur TakoLogs ne répond (takologs.com, takohelp.com). Vérifie que auth-api.php est bien en ligne.",
                                              "No TakoLogs server responds (takologs.com, takohelp.com). Check that auth-api.php is online.")
                        }
                    }
                } label: { Label(TL("Détecter", "Detect"), systemImage: "antenna.radiowaves.left.and.right") }.buttonStyle(.glass)
            }
            if let serverStatus { Text(serverStatus).font(.tako(.caption, weight: .semibold)).foregroundStyle(p.accent) }
            Text(TL("Sert au compte, à la synchronisation, à TakoAI et à PsychonautWiki (proxy).", "Used for the account, sync, TakoAI and PsychonautWiki (proxy).")).font(.tako(.caption)).foregroundStyle(p.secondary)
        }
    }

    // MARK: Helpers

    private func writeTemp(_ name: String, _ data: Data) -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        try? data.write(to: url, options: .atomic)
        return url
    }

    private func binding<V>(_ kp: WritableKeyPath<ThemeSettings, V>) -> Binding<V> {
        Binding(get: { theme.settings[keyPath: kp] }, set: { theme.settings[keyPath: kp] = $0 })
    }

    private func hexBinding(_ kp: WritableKeyPath<ThemeSettings, String?>, fallback: Color) -> Binding<Color> {
        Binding(get: { Color(hex: theme.settings[keyPath: kp] ?? fallback.toHex()) },
                set: { theme.settings[keyPath: kp] = $0.toHex() })
    }

    private func labeledSlider(_ label: String, value: Binding<Double>, range: ClosedRange<Double>) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.tako(.footnote, weight: .bold)).foregroundStyle(p.secondary)
            Slider(value: value, in: range).tint(p.accent)
        }
    }

    private func card<C: View>(_ title: String, icon: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(title, systemImage: icon).font(.tako(.headline)).foregroundStyle(p.accent)
            content()
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).glassCard()
    }
}
