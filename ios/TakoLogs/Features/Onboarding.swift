import SwiftUI
import UniformTypeIdentifiers

/// Premier démarrage : bienvenue, prénom, corps, tolérances, traitements, apparence, autorisations, compte, TakoApp, Tako AI, import.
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
    /// 51.9.2 : présent quand l'introduction est revue depuis Réglages (elle se ferme au lieu de terminer l'inscription).
    var onFinish: (() -> Void)? = nil

    @State private var step = 0
    @State private var notifOK = false
    @State private var healthOK = false
    @State private var showAccount = false
    @State private var importing = false
    @State private var pickingFolder = false
    @State private var importMessage: String?
    @State private var settingPIN = false

    private let steps = 11

    var body: some View {
        // 51.9.2 : la cloche du logo au milieu de l'écran, un arrêt par étape (voir CurveJourney.swift).
        CurveJourneyScaffold(stops: stops, step: $step,
                             canGoForward: !(step == 1 && profileStore.name.isEmpty),
                             header: { i in header(i) },
                             controls: { i in controls(i) },
                             footer: { footer })
        .overlay(alignment: .topTrailing) {
            if let onFinish {
                Button { onFinish() } label: { Image(systemName: "xmark").font(.system(size: 15, weight: .bold)).frame(width: 30, height: 30) }
                    .buttonStyle(.glass).buttonBorderShape(.circle)
                    .padding(.trailing, 16).padding(.top, 4)
                    .accessibilityLabel(TL("Fermer l'introduction", "Close the introduction"))
            }
        }
        .takoScreen()
        #if DEBUG
        // Captures : `-tlOnboardStep 8` ouvre directement une étape.
        .onAppear {
            let a = ProcessInfo.processInfo.arguments
            if let i = a.firstIndex(of: "-tlOnboardStep"), i + 1 < a.count, let n = Int(a[i + 1]) { step = min(n, steps - 1) }
        }
        #endif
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
        AppTour.markSeen()   // 51.9.2 : la présentation de mise à jour reprend ce qu'on vient de voir
        if let onFinish { onFinish(); return }
        withAnimation { profileStore.onboardingDone = true }
    }

    /// Un arrêt sur la courbe par étape.
    private var stops: [JourneyStop] {
        [
            .init(icon: "sparkles", label: TL("Bienvenue", "Welcome")),
            .init(icon: "person.fill", label: TL("Prénom", "Name")),
            .init(icon: "figure.stand", label: TL("Repères", "Basics")),
            .init(icon: "chart.bar.fill", label: TL("Tolérance", "Tolerance")),
            .init(icon: "pills.fill", label: TL("Traitements", "Medication")),
            .init(icon: "paintpalette.fill", label: TL("Ton style", "Your style")),
            .init(icon: "checkmark.shield.fill", label: TL("Autorisations", "Permissions")),
            .init(icon: "icloud.fill", label: TL("Compte", "Account")),
            .init(icon: "bubble.left.and.bubble.right.fill", label: "TakoApp", asset: "TabTakoApp"),
            .init(icon: "sparkles", label: "Tako AI"),
            .init(icon: "square.and.arrow.down.fill", label: TL("Import", "Import")),
        ]
    }

    /// Titre et sous-titre de chaque étape, au-dessus de la courbe.
    private func titles(_ i: Int) -> (String, String?) {
        switch i {
        case 1: return (TL("Comment t’appelles-tu ?", "What’s your name?"), TL("Tako s’adressera à toi par ton prénom.", "Tako will call you by your first name."))
        case 2: return (TL("Quelques repères", "A few basics"),
                        TL("Optionnel. Sert à affiner l’alcoolémie, les doses par kilo et les conseils de Tako. Rien ne quitte ton appareil.",
                           "Optional. Used to refine blood alcohol, per-kg doses and Tako’s advice. Nothing leaves your device."))
        case 3: return (TL("Ta tolérance actuelle", "Your current tolerance"),
                        TL("Sur les dernières semaines, pour chaque famille. Tu pourras la changer à tout moment.",
                           "Over the last few weeks, for each family. You can change it anytime."))
        case 4: return (TL("Traitements en cours", "Current medication"),
                        TL("Certains traitements changent complètement les interactions. Coche ceux qui te concernent (facultatif).",
                           "Some medications completely change interactions. Tick those that apply (optional)."))
        case 5: return (TL("Ton style", "Your style"), TL("Couleur du thème et icône de l’app.", "Theme colour and app icon."))
        case 6: return (TL("Autorisations", "Permissions"), TL("Tout est facultatif et modifiable dans Réglages.", "Everything is optional and can be changed in Settings."))
        case 7: return (TL("Compte et sauvegarde", "Account and backup"),
                        TL("Un compte TakoLogs synchronise ton journal avec le site. Tu peux aussi rester 100 % local.",
                           "A TakoLogs account syncs your journal with the website. You can also stay 100% local."))
        case 8: return ("TakoApp",
                        TL("Ta messagerie privée, chiffrée de bout en bout, dans son propre onglet. Tes messages ne sont lisibles que sur ton iPhone et celui de ton contact : ni le serveur ni TakoLogs ne peuvent les lire.",
                           "Your private, end-to-end encrypted messenger, in its own tab. Your messages can only be read on your iPhone and your contact's: neither the server nor TakoLogs can read them."))
        case 9: return (TL("Voici Tako AI", "Meet Tako AI"),
                        TL("Ton assistant de réduction des risques. Tu le retrouves épinglé en haut de l'onglet TakoApp.",
                           "Your harm reduction assistant. You'll find it pinned at the top of the TakoApp tab."))
        default: return (TL("Ton ancien journal", "Your previous journal"),
                         TL("Tu viens de PsychonautWiki Journal ou de Piru ? Importe ton export .json, tout sera converti.",
                            "Coming from PsychonautWiki Journal or Piru? Import your .json export, everything gets converted."))
        }
    }

    @ViewBuilder private func header(_ i: Int) -> some View {
        if i == 0 {
            VStack(spacing: 10) {
                HStack(spacing: 0) {
                    Text("Tako").foregroundStyle(p.foreground)
                    Text("Logs").foregroundStyle(p.accent)
                }
                .font(TakoFonts.heading(46, weight: .bold)).tracking(-0.5)
                Text(TakoPlatform.isMac
                     ? TL("Ton journal privé, une encyclopédie claire, et ta session en direct sur grand écran.",
                          "Your private journal, a clear encyclopedia, and your live session on the big screen.")
                     : TL("Ton journal privé, une encyclopédie claire, et ta session en direct sur la Dynamic Island.",
                          "Your private journal, a clear encyclopedia, and your session live on the Dynamic Island."))
                    .font(.tako(.title3, weight: .semibold)).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity)
        } else {
            let t = titles(i)
            VStack(alignment: .leading, spacing: 8) {
                Text(t.0).font(.tako(.largeTitle)).fixedSize(horizontal: false, vertical: true)
                if let sub = t.1 {
                    Text(sub).font(.tako(.callout)).foregroundStyle(p.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    @ViewBuilder private func controls(_ i: Int) -> some View {
        switch i {
        case 0: welcome
        case 1: name
        case 2: ProfileBodyForm()
        case 3: ToleranceForm()
        case 4: MedicationForm()
        case 5: look
        case 6: permissions
        case 7: accountStep
        case 8: takoApp
        case 9: TakoAISetupCard()
        default: importStep
        }
    }

    // MARK: Étapes

    private var welcome: some View {
        VStack(spacing: 16) {
            Picker(T("common.language"), selection: $l10n.preference) {
                Text(T("common.detectRegion")).tag(LangPref.auto)
                Text(T("common.french")).tag(LangPref.fr)
                Text(T("common.english")).tag(LangPref.en)
            }
            .pickerStyle(.segmented).padding(.horizontal, 16)
            Text(TL("Tes données restent sur ton \(TakoPlatform.device). Pas de pub, pas de pisteur.", "Your data stays on your \(TakoPlatform.device). No ads, no trackers."))
                .font(.tako(.footnote)).foregroundStyle(p.secondary).multilineTextAlignment(.center).padding(.horizontal, 16)
        }
        .frame(maxWidth: .infinity)
    }

    private var name: some View {
        VStack(alignment: .leading, spacing: 16) {
            TextField(TL("Ton prénom", "Your first name"), text: $profileStore.profile.firstName)
                .font(.tako(.title2)).textContentType(.givenName)
                .padding(16).glassCard(radius: 20)
            if !profileStore.name.isEmpty {
                Text(TL("Enchanté, \(profileStore.name) 👋", "Nice to meet you, \(profileStore.name) 👋")).font(.tako(.title3)).foregroundStyle(p.accent)
            }
        }
    }

    private var look: some View {
        VStack(alignment: .leading, spacing: 16) {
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
        VStack(alignment: .leading, spacing: 16) {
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
            if !TakoPlatform.isMac {
            permissionRow(icon: "capsule.portrait.fill", title: "Dynamic Island",
                          detail: TL("La courbe de ta session en direct. Activée par défaut.", "Your live session curve. On by default."),
                          done: true) {}
            }
        }
    }

    /// 51.9.2 : TakoApp, la messagerie chiffrée, et ses réglages (pseudo, notifications).
    private var takoApp: some View {
        VStack(alignment: .leading, spacing: 16) {
            TakoAppShowcase()
            TakoAppSetupCard(onSignIn: { withAnimation { step = 7 } })
        }
    }

    private var accountStep: some View {
        VStack(alignment: .leading, spacing: 16) {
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
                if case .success(let url) = r { backup.setFolder(url); if !journal.isDecoy { backup.backupNow(journal.db) } }
            }
        }
    }

    private var importStep: some View {
        VStack(alignment: .leading, spacing: 16) {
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
            Text(TL("Ces informations restent sur ton \(TakoPlatform.device) et servent uniquement aux alertes d’interaction et à Tako.",
                    "This stays on your \(TakoPlatform.device) and is only used for interaction alerts and Tako."))
                .font(.tako(.caption)).foregroundStyle(p.secondary)
        }
        .padding(16).glassCard()
    }
}
