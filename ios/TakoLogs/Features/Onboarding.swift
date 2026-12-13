import SwiftUI
import UniformTypeIdentifiers

/// Premier démarrage : bienvenue, prénom, corps, tolérances, traitements, apparence, autorisations, compte, import.
struct OnboardingView: View {
    @EnvironmentObject private var profileStore: ProfileStore
    @EnvironmentObject private var theme: ThemeStore
    @EnvironmentObject private var l10n: L10n
    @EnvironmentObject private var planner: NotificationPlanner
    @EnvironmentObject private var journal: JournalStore
    @EnvironmentObject private var catalog: Catalog
    @EnvironmentObject private var account: AccountStore
    @ObservedObject private var backup = BackupService.shared
    @Environment(\.palette) private var p

    @State private var step = 0
    @State private var notifOK = false
    @State private var healthOK = false
    @State private var showAccount = false
    @State private var importing = false
    @State private var pickingFolder = false
    @State private var importMessage: String?
    @State private var settingPIN = false

    private let steps = 9

    var body: some View {
        VStack(spacing: 0) {
            ProgressView(value: Double(step), total: Double(steps - 1))
                .tint(p.accent)
                .padding(.horizontal, 24).padding(.top, 12)
                .opacity(step == 0 ? 0 : 1)

            TabView(selection: $step) {
                welcome.tag(0)
                name.tag(1)
                body2.tag(2)
                tolerance.tag(3)
                meds.tag(4)
                look.tag(5)
                permissions.tag(6)
                accountStep.tag(7)
                importStep.tag(8)
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .animation(.snappy, value: step)

            footer
        }
        .takoScreen()
        .sheet(isPresented: $showAccount) { NavigationStack { AccountView() } }
        .sheet(isPresented: $settingPIN) {
            PINSetupSheet(title: TL("Code de verrouillage", "Lock code")) { pin in
                AppLock.shared.setPIN(pin); AppLock.shared.prefs.enabled = true
            }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json, .data]) { r in
            if case .success(let url) = r {
                let ok = url.startAccessingSecurityScopedResource()
                defer { if ok { url.stopAccessingSecurityScopedResource() } }
                do {
                    let n = try journal.importFile(data: Data(contentsOf: url))
                    importMessage = T("profile.importOk", ["n": "\(n)"])
                } catch {
                    importMessage = (error as? LocalizedError)?.errorDescription ?? T("profile.importBad")
                }
            }
        }
    }

    // MARK: Pied de page

    private var footer: some View {
        HStack(spacing: 12) {
            if step > 0 {
                Button { step -= 1 } label: { Image(systemName: "chevron.left").frame(width: 44, height: 44) }
                    .buttonStyle(.glass)
            }
            Button {
                if step < steps - 1 { step += 1 } else { finish() }
            } label: {
                Text(step == 0 ? TL("Commencer", "Get started") : (step == steps - 1 ? TL("C’est parti", "Let’s go") : TL("Continuer", "Continue")))
                    .font(.tako(.headline)).frame(maxWidth: .infinity).frame(height: 44)
            }
            .buttonStyle(.glassProminent)
            .disabled(step == 1 && profileStore.name.isEmpty)
        }
        .padding(.horizontal, 24).padding(.bottom, 20).padding(.top, 8)
    }

    private func finish() {
        Haptics.success()
        withAnimation { profileStore.onboardingDone = true }
    }

    private func page<C: View>(_ title: String, _ subtitle: String? = nil, @ViewBuilder _ content: () -> C) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text(title).font(.tako(.largeTitle)).fixedSize(horizontal: false, vertical: true)
                if let subtitle { Text(subtitle).font(.tako(.callout)).foregroundStyle(p.secondary) }
                content()
            }
            .padding(24)
            .frame(maxWidth: 560, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
    }

    // MARK: Étapes

    private var welcome: some View {
        VStack(spacing: 26) {
            Spacer()
            TakoLogo(size: 96, vertical: true)
            Text(TL("Ton journal privé, une encyclopédie claire, et ta session en direct sur la Dynamic Island.",
                    "Your private journal, a clear encyclopedia, and your session live on the Dynamic Island."))
                .font(.tako(.title3, weight: .semibold)).multilineTextAlignment(.center).padding(.horizontal, 30)
            Picker(T("common.language"), selection: $l10n.preference) {
                Text(T("common.detectRegion")).tag(LangPref.auto)
                Text(T("common.french")).tag(LangPref.fr)
                Text(T("common.english")).tag(LangPref.en)
            }
            .pickerStyle(.segmented).padding(.horizontal, 40)
            Text(TL("Tes données restent sur ton iPhone. Pas de pub, pas de pisteur.", "Your data stays on your iPhone. No ads, no trackers."))
                .font(.tako(.footnote)).foregroundStyle(p.secondary).multilineTextAlignment(.center).padding(.horizontal, 40)
            Spacer()
        }
    }

    private var name: some View {
        page(TL("Comment t’appelles-tu ?", "What’s your name?"), TL("Tako s’adressera à toi par ton prénom.", "Tako will call you by your first name.")) {
            TextField(TL("Ton prénom", "Your first name"), text: $profileStore.profile.firstName)
                .font(.tako(.title2)).textContentType(.givenName)
                .padding(16).glassCard(radius: 20)
            if !profileStore.name.isEmpty {
                Text(TL("Enchanté, \(profileStore.name) 👋", "Nice to meet you, \(profileStore.name) 👋")).font(.tako(.title3)).foregroundStyle(p.accent)
            }
        }
    }

    private var body2: some View {
        page(TL("Quelques repères", "A few basics"),
             TL("Optionnel. Sert à affiner l’alcoolémie, les doses par kilo et les conseils de Tako. Rien ne quitte ton appareil.",
                "Optional. Used to refine blood alcohol, per-kg doses and Tako’s advice. Nothing leaves your device.")) {
            ProfileBodyForm()
        }
    }

    private var tolerance: some View {
        page(TL("Ta tolérance actuelle", "Your current tolerance"),
             TL("Sur les dernières semaines, pour chaque famille. Tu pourras la changer à tout moment.",
                "Over the last few weeks, for each family. You can change it anytime.")) {
            ToleranceForm()
        }
    }

    private var meds: some View {
        page(TL("Traitements en cours", "Current medication"),
             TL("Certains traitements changent complètement les interactions. Coche ceux qui te concernent (facultatif).",
                "Some medications completely change interactions. Tick those that apply (optional).")) {
            MedicationForm()
        }
    }

    private var look: some View {
        page(TL("Ton style", "Your style"), TL("Couleur du thème et icône de l’app.", "Theme colour and app icon.")) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 74), spacing: 10)], spacing: 10) {
                ForEach(ThemeStore.presets) { pr in
                    Button { theme.settings.fantasy = nil; theme.settings.hue = pr.hue; theme.settings.accentHex = nil; Haptics.tap() } label: {
                        VStack(spacing: 4) { Text(pr.emoji).font(.title2); Text(pr.name).font(.tako(.caption2, weight: .bold)) }
                            .frame(maxWidth: .infinity).padding(.vertical, 10)
                            .glassEffect(.regular.tint(TakoColor.hsl(max(pr.hue, 0), pr.hue < 0 ? 0 : 0.6, 0.55).opacity(0.5)),
                                         in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(p.accent, lineWidth: theme.settings.hue == pr.hue ? 2 : 0))
                    }.buttonStyle(.plain)
                }
            }
            Picker(T("common.theme"), selection: $theme.settings.appearance) {
                Text(TL("Système", "System")).tag(AppearanceMode.system)
                Text(T("common.light")).tag(AppearanceMode.light)
                Text(T("common.dark")).tag(AppearanceMode.dark)
            }.pickerStyle(.segmented)
            Text(TL("Icône", "Icon")).font(.tako(.headline)).padding(.top, 6)
            AppIconPicker()
        }
    }

    private var permissions: some View {
        page(TL("Autorisations", "Permissions"), TL("Tout est facultatif et modifiable dans Réglages.", "Everything is optional and can be changed in Settings.")) {
            permissionRow(icon: "bell.badge.fill", title: TL("Notifications de phase", "Phase notifications"),
                          detail: TL("Montée, pic, descente, hydratation, mélanges à risque.", "Onset, peak, come-down, hydration, risky mixes."),
                          done: notifOK || planner.authorized) {
                Task { await planner.enable(); await planner.refreshAuthorization(); notifOK = planner.authorized }
            }
            permissionRow(icon: "heart.fill", title: TL("Fréquence cardiaque (Santé)", "Heart rate (Health)"),
                          detail: TL("Affiche ton pouls sur la courbe et dans la Live Activity.", "Shows your pulse on the curve and in the Live Activity."),
                          done: healthOK) {
                Task { healthOK = await HealthService.shared.requestAccess(); profileStore.healthEnabled = healthOK }
            }
            permissionRow(icon: "lock.fill", title: TL("Verrouiller avec un code / \(AppLock.shared.biometryName)", "Lock with a code / \(AppLock.shared.biometryName)"),
                          detail: TL("Protège ton journal. Un journal leurre est aussi possible (Réglages › Confidentialité).", "Protects your journal. A decoy journal is also available (Settings › Privacy)."),
                          done: AppLock.shared.prefs.enabled && AppLock.shared.hasPIN) { settingPIN = true }
            permissionRow(icon: "capsule.portrait.fill", title: "Dynamic Island",
                          detail: TL("La courbe de ta session en direct. Activée par défaut.", "Your live session curve. On by default."),
                          done: true) {}
        }
    }

    private var accountStep: some View {
        page(TL("Compte et sauvegarde", "Account and backup"),
             TL("Un compte TakoLogs synchronise ton journal avec le site. Tu peux aussi rester 100 % local.",
                "A TakoLogs account syncs your journal with the website. You can also stay 100% local.")) {
            if account.isSignedIn, let u = account.user {
                Label(T("profile.signedInAs", ["name": u.name.isEmpty ? u.email : u.name]), systemImage: "checkmark.seal.fill")
                    .font(.tako(.headline)).foregroundStyle(p.good)
            } else {
                Button { showAccount = true } label: {
                    Label(TL("Créer un compte ou se connecter", "Create an account or sign in"), systemImage: "person.crop.circle.badge.plus").frame(maxWidth: .infinity)
                }.buttonStyle(.glassProminent)
                Text(TL("Ou appuie sur Continuer pour rester sans compte.", "Or tap Continue to stay without an account."))
                    .font(.tako(.footnote)).foregroundStyle(p.secondary)
            }
            Divider().padding(.vertical, 4)
            Label(TL("Sauvegarde iCloud", "iCloud backup"), systemImage: "icloud.fill").font(.tako(.headline))
            Text(TL("Choisis un dossier dans iCloud Drive : TakoLogs y enregistre une copie de ton journal après chaque modification.",
                    "Pick a folder in iCloud Drive: TakoLogs saves a copy of your journal there after every change."))
                .font(.tako(.footnote)).foregroundStyle(p.secondary)
            Button { pickingFolder = true } label: {
                Label(backup.folderName.map { TL("Dossier : \($0)", "Folder: \($0)") } ?? TL("Choisir un dossier iCloud Drive", "Choose an iCloud Drive folder"),
                      systemImage: backup.isConfigured ? "checkmark.icloud.fill" : "folder.badge.plus").frame(maxWidth: .infinity)
            }.buttonStyle(.glass)
            .fileImporter(isPresented: $pickingFolder, allowedContentTypes: [.folder]) { r in
                if case .success(let url) = r { backup.setFolder(url); if let d = journal.exportJSON() { backup.backup(d) } }
            }
        }
    }

    private var importStep: some View {
        page(TL("Ton ancien journal", "Your previous journal"),
             TL("Tu viens de PsychonautWiki Journal ou de Piru ? Importe ton export .json, tout sera converti.",
                "Coming from PsychonautWiki Journal or Piru? Import your .json export, everything gets converted.")) {
            importCard("PsychonautWiki Journal", TL("Réglages › Exporter le journal", "Settings › Export journal"))
            importCard("Piru", TL("Réglages › Appareils et sauvegarde › Exporter (non chiffré)", "Settings › Devices & backup › Export (unencrypted)"))
            importCard("TakoLogs (site)", TL("Profil › Exporter le journal (JSON)", "Profile › Export journal (JSON)"))
            if let m = importMessage { Text(m).font(.tako(.headline)).foregroundStyle(p.accent) }
            Text(TL("Prêt·e, \(profileStore.name) ?", "Ready, \(profileStore.name)?")).font(.tako(.title2)).padding(.top, 10)
        }
    }

    private func importCard(_ title: String, _ how: String) -> some View {
        Button { importing = true } label: {
            HStack(spacing: 12) {
                Image(systemName: "square.and.arrow.down.fill").font(.title3).foregroundStyle(p.accent)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.tako(.headline))
                    Text(how).font(.tako(.caption)).foregroundStyle(p.secondary)
                }
                Spacer()
            }
            .padding(14).glassCard(radius: 20, interactive: true)
        }
        .buttonStyle(.plain)
    }

    private func permissionRow(icon: String, title: String, detail: String, done: Bool, action: @escaping () -> Void) -> some View {
        HStack(spacing: 14) {
            Image(systemName: icon).font(.title2).foregroundStyle(p.accent).frame(width: 34)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.tako(.headline))
                Text(detail).font(.tako(.footnote)).foregroundStyle(p.secondary)
            }
            Spacer()
            if done {
                Image(systemName: "checkmark.circle.fill").font(.title2).foregroundStyle(p.good)
            } else {
                Button(TL("Activer", "Enable"), action: action).buttonStyle(.glassProminent)
            }
        }
        .padding(14).glassCard(radius: 20)
    }
}

// MARK: - Formulaires réutilisés (onboarding + Réglages › Profil)

struct ProfileBodyForm: View {
    @EnvironmentObject private var store: ProfileStore
    @Environment(\.palette) private var p

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            numberRow(TL("Poids", "Weight"), unit: "kg", value: $store.profile.weightKg, range: 30...200)
            numberRow(TL("Taille", "Height"), unit: "cm", value: $store.profile.heightCm, range: 120...220)
            Text(TL("Sexe (pour l’alcoolémie)", "Sex (for blood alcohol)")).font(.tako(.footnote, weight: .bold)).foregroundStyle(p.secondary)
            Picker("", selection: $store.profile.sex) {
                Text(TL("—", "—")).tag("")
                Text(TL("Homme", "Male")).tag("m")
                Text(TL("Femme", "Female")).tag("f")
                Text(TL("Autre", "Other")).tag("x")
            }.pickerStyle(.segmented)
            Text(TL("Âge", "Age")).font(.tako(.footnote, weight: .bold)).foregroundStyle(p.secondary)
            Picker("", selection: $store.profile.ageRange) {
                Text("—").tag("")
                Text("18–24").tag("18-24")
                Text("25–34").tag("25-34")
                Text("35–49").tag("35-49")
                Text("50+").tag("50+")
            }.pickerStyle(.segmented)
            if let b = store.profile.bmi {
                Text(String(format: TL("IMC ≈ %.1f", "BMI ≈ %.1f"), b)).font(.tako(.caption)).foregroundStyle(p.secondary)
            }
        }
        .padding(16).glassCard()
    }

    private func numberRow(_ label: String, unit: String, value: Binding<Double>, range: ClosedRange<Double>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(label).font(.tako(.headline))
                Spacer()
                Text(value.wrappedValue > 0 ? "\(Int(value.wrappedValue)) \(unit)" : "—").font(.tako(.title3)).monospacedDigit()
            }
            Slider(value: Binding(get: { value.wrappedValue > 0 ? value.wrappedValue : (range.lowerBound + range.upperBound) / 2.6 },
                                  set: { value.wrappedValue = $0.rounded() }), in: range)
                .tint(p.accent)
        }
    }
}

struct ToleranceForm: View {
    @EnvironmentObject private var store: ProfileStore
    @Environment(\.palette) private var p

    var body: some View {
        VStack(spacing: 10) {
            ForEach(ToleranceFamily.all) { f in
                VStack(alignment: .leading, spacing: 8) {
                    Text("\(f.emoji)  \(f.label)").font(.tako(.headline))
                    Picker("", selection: Binding(get: { store.profile.tolerance[f.id] ?? 0 }, set: { store.profile.tolerance[f.id] = $0 })) {
                        ForEach(ToleranceLevel.allCases) { Text($0.label).tag($0.rawValue) }
                    }
                    .pickerStyle(.segmented)
                }
                .padding(14).glassCard(radius: 20)
            }
        }
    }
}

struct MedicationForm: View {
    @EnvironmentObject private var store: ProfileStore
    @Environment(\.palette) private var p

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(MedicationFlag.all) { m in
                Toggle(m.label, isOn: Binding(
                    get: { store.profile.medications.contains(m.id) },
                    set: { on in
                        if on { if !store.profile.medications.contains(m.id) { store.profile.medications.append(m.id) } }
                        else { store.profile.medications.removeAll { $0 == m.id } }
                    }))
                .font(.tako(.body))
            }
            Text(TL("Ces informations restent sur ton iPhone et servent uniquement aux alertes d’interaction et à Tako.",
                    "This stays on your iPhone and is only used for interaction alerts and Tako."))
                .font(.tako(.caption)).foregroundStyle(p.secondary)
        }
        .padding(16).glassCard()
    }
}
