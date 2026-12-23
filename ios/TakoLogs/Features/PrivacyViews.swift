import SwiftUI

// MARK: - Écran de verrouillage

struct LockScreenView: View {
    @ObservedObject private var lock = AppLock.shared
    @EnvironmentObject private var profile: ProfileStore
    @Environment(\.palette) private var p
    @State private var code = ""
    @State private var shake: CGFloat = 0
    private let length = 6

    var body: some View {
        VStack(spacing: 26) {
            Spacer()
            TakoLogo(size: 64, vertical: true)
            Text(profile.name.isEmpty ? TL("Entre ton code", "Enter your passcode") : TL("Re-bonjour \(profile.name)", "Welcome back \(profile.name)"))
                .font(.tako(.title3))
            HStack(spacing: 14) {
                ForEach(0..<length, id: \.self) { i in
                    Circle()
                        .fill(i < code.count ? p.accent : Color.clear)
                        .overlay(Circle().stroke(p.accent, lineWidth: 1.5))
                        .frame(width: 14, height: 14)
                }
            }
            .modifier(ShakeEffect(animatableData: shake))
            keypad
            Spacer()
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { GlassBackground() }
        .task {
            if lock.prefs.biometrics { await lock.unlockWithBiometrics() }
        }
    }

    private var keypad: some View {
        let keys = ["1", "2", "3", "4", "5", "6", "7", "8", "9", "bio", "0", "del"]
        return LazyVGrid(columns: Array(repeating: GridItem(.fixed(78), spacing: 22), count: 3), spacing: 16) {
            ForEach(keys, id: \.self) { k in
                Button { press(k) } label: {
                    Group {
                        switch k {
                        case "bio": Image(systemName: lock.biometryName == "Touch ID" ? "touchid" : "faceid").font(.title2)
                        case "del": Image(systemName: "delete.left").font(.title3)
                        default: Text(k).font(.tako(size: 30, weight: .semibold, heading: true))
                        }
                    }
                    .frame(width: 74, height: 74)
                    .glassEffect(.regular.interactive(), in: Circle())
                }
                .buttonStyle(.plain)
                .opacity(k == "bio" && !(lock.prefs.biometrics && lock.canUseBiometrics) ? 0 : 1)
                .disabled(k == "bio" && !(lock.prefs.biometrics && lock.canUseBiometrics))
            }
        }
    }

    private func press(_ k: String) {
        switch k {
        case "bio": Task { await lock.unlockWithBiometrics() }
        case "del": if !code.isEmpty { code.removeLast() }
        default:
            guard code.count < length else { return }
            code.append(k)
            Haptics.tap()
            if code.count >= 4 {
                let r = lock.check(code)
                if r != .wrong {
                    withAnimation(.smooth) { lock.unlock(r) }
                    code = ""
                } else if code.count == length {
                    withAnimation(.default) { shake += 1 }
                    Haptics.warning()
                    code = ""
                }
            }
        }
    }
}

struct ShakeEffect: GeometryEffect {
    var animatableData: CGFloat
    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: 10 * sin(animatableData * .pi * 4), y: 0))
    }
}

/// Saisie d'un nouveau code (deux fois).
struct PINSetupSheet: View {
    var title: String
    var onDone: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.palette) private var p
    @State private var first = ""
    @State private var second = ""
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    SecureField(TL("Code (4 à 6 chiffres)", "Code (4–6 digits)"), text: $first).keyboardType(.numberPad)
                    SecureField(TL("Confirmer le code", "Confirm the code"), text: $second).keyboardType(.numberPad)
                } footer: {
                    if let error { Text(error).foregroundStyle(p.danger) }
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(T("common.cancel")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(T("common.save")) {
                        let digits = first.filter(\.isNumber)
                        guard digits.count >= 4, digits.count <= 6, digits == first else { error = TL("4 à 6 chiffres.", "4–6 digits."); return }
                        guard first == second else { error = TL("Les deux codes ne correspondent pas.", "The codes don’t match."); return }
                        onDone(first)
                        dismiss()
                    }
                }
            }
        }
    }
}

// MARK: - Confidentialité

struct PrivacyView: View {
    @ObservedObject private var lock = AppLock.shared
    @EnvironmentObject private var journal: JournalStore
    @EnvironmentObject private var account: AccountStore
    @Environment(\.palette) private var p
    @State private var settingPIN = false
    @State private var settingDecoy = false
    @State private var confirmWipe = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                SectionHeader(kicker: TL("Réglages", "Settings"), title: TL("Confidentialité", "Privacy"),
                              subtitle: TL("Ce que TakoLogs garde, où, et comment le protéger.", "What TakoLogs keeps, where, and how to protect it."), icon: "lock.shield.fill")

                explain
                lockCard
                decoyCard
                optionsCard
                dataCard
            }
            .padding(16).padding(.bottom, 90)
        }
        .takoScreen()
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $settingPIN) {
            PINSetupSheet(title: TL("Code de verrouillage", "Lock code")) { pin in
                lock.setPIN(pin); lock.prefs.enabled = true
            }
        }
        .sheet(isPresented: $settingDecoy) {
            PINSetupSheet(title: TL("Code du journal leurre", "Decoy journal code")) { pin in
                if lock.check(pin) == .real { return }
                lock.setDecoyPIN(pin); lock.prefs.decoyEnabled = true
            }
        }
        .confirmationDialog(TL("Effacer définitivement toutes les données de cet iPhone ?", "Permanently erase all data on this iPhone?"),
                            isPresented: $confirmWipe, titleVisibility: .visible) {
            Button(TL("Tout effacer", "Erase everything"), role: .destructive) {
                journal.eraseAll()
                PharmacyStore.shared.items = []
                UserDefaults.standard.removeObject(forKey: "takologs-chat-history-v1")
                ProfileStore.shared.setAvatar(nil)
                Haptics.warning()
            }
        }
    }

    private func card<C: View>(_ title: String, _ icon: String, @ViewBuilder _ c: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(title, systemImage: icon).font(.tako(.headline)).foregroundStyle(p.accent)
            c()
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).glassCard()
    }

    private func point(_ icon: String, _ title: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon).foregroundStyle(p.accent).frame(width: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.tako(.subheadline, weight: .bold))
                Text(text).font(.tako(.footnote)).foregroundStyle(p.secondary)
            }
        }
    }

    private var explain: some View {
        card(TL("En bref", "In short"), "info.circle.fill") {
            point("iphone", TL("Tout reste sur ton \(TakoPlatform.device)", "Everything stays on your \(TakoPlatform.device)"),
                  TL("Journal, profil, pharmacie, photos et réglages sont stockés dans l’app, chiffrés par iOS (protection des données) dès que l’iPhone est verrouillé.",
                     "Journal, profile, pharmacy, photos and settings live in the app, encrypted by iOS (Data Protection) whenever the iPhone is locked."))
            point("person.crop.circle.badge.checkmark", TL("Compte : seulement si tu le choisis", "Account: only if you choose"),
                  TL("Sans compte, rien n’est envoyé. Avec un compte, ton journal est copié sur le serveur TakoLogs pour la synchronisation.",
                     "Without an account, nothing is sent. With one, your journal is copied to the TakoLogs server for syncing."))
            point("sparkles", TL("TakoAI", "TakoAI"),
                  TL("Ta question est envoyée au serveur TakoLogs puis au modèle d’IA (xAI). Tu choisis ci-dessous si ton profil et ta session y sont joints. Le mode leurre n’envoie jamais ton vrai journal.",
                     "Your question goes to the TakoLogs server and then to the AI model (xAI). Below, you choose whether your profile and session are attached."))
            point("heart.fill", TL("Santé", "Health"),
                  TL("La fréquence cardiaque est lue localement, jamais envoyée.", "Heart rate is read locally, never sent."))
            point("eye.slash.fill", TL("Aucun pisteur", "No trackers"),
                  TL("Pas de publicité, pas d’analytics, pas de SDK tiers.", "No ads, no analytics, no third-party SDKs."))
            point("music.note", TL("Musique et images", "Music and images"),
                  TL("La recherche musicale interroge l’API publique d’Apple (iTunes) ; les photos d’articles viennent de Wikipédia. Seuls les mots cherchés sont transmis.",
                     "Music search queries Apple’s public iTunes API; article photos come from Wikipedia. Only search terms are sent."))
        }
    }

    private var lockCard: some View {
        card(TL("Verrouillage", "Lock"), "lock.fill") {
            Toggle(TL("Verrouiller TakoLogs", "Lock TakoLogs"), isOn: Binding(
                get: { lock.prefs.enabled && lock.hasPIN },
                set: { on in if on { settingPIN = true } else { lock.disable() } }))
            if lock.prefs.enabled && lock.hasPIN {
                if lock.canUseBiometrics {
                    Toggle(TL("Déverrouiller avec \(lock.biometryName)", "Unlock with \(lock.biometryName)"), isOn: $lock.prefs.biometrics)
                }
                Picker(TL("Verrouiller", "Lock"), selection: $lock.prefs.delay) {
                    Text(TL("Immédiatement", "Immediately")).tag(AppLock.Delay.immediate)
                    Text(TL("Après 1 min", "After 1 min")).tag(AppLock.Delay.oneMinute)
                    Text(TL("Après 5 min", "After 5 min")).tag(AppLock.Delay.fiveMinutes)
                    Text(TL("Après 15 min", "After 15 min")).tag(AppLock.Delay.fifteen)
                }
                Button(TL("Changer le code", "Change code")) { settingPIN = true }
                Button(TL("Verrouiller maintenant", "Lock now")) { lock.lockNow() }
            }
            Text(TL("Le code est haché (SHA-256 salé) et rangé dans le Trousseau iOS. En cas d’oubli : désinstaller l’app efface aussi les données.",
                    "The code is hashed (salted SHA-256) and kept in the iOS Keychain. If you forget it, deleting the app also erases the data."))
                .font(.tako(.caption)).foregroundStyle(p.secondary)
        }
    }

    private var decoyCard: some View {
        card(TL("Journal leurre", "Decoy journal"), "theatermasks.fill") {
            Text(TL("Un second code ouvre un faux journal (vitamines, café, compléments). Ton vrai journal n’est alors ni affiché, ni chargé, ni synchronisé, et la Live Activity disparaît.",
                    "A second code opens a fake journal (vitamins, coffee, supplements). Your real journal is then not shown, loaded or synced, and the Live Activity disappears."))
                .font(.tako(.footnote)).foregroundStyle(p.secondary)
            Toggle(TL("Activer le journal leurre", "Enable decoy journal"), isOn: Binding(
                get: { lock.prefs.decoyEnabled && lock.hasDecoyPIN },
                set: { on in if on { settingDecoy = true } else { lock.prefs.decoyEnabled = false; lock.setDecoyPIN(nil) } }))
            if lock.prefs.decoyEnabled {
                Toggle(TL("Secouer l’iPhone affiche le leurre", "Shake to show the decoy"), isOn: $lock.prefs.shakeToDecoy)
                if journal.isDecoy {
                    Label(TL("Journal leurre affiché. Verrouille puis entre ton vrai code pour revenir.", "Decoy shown. Lock, then enter your real code to go back."), systemImage: "theatermasks")
                        .font(.tako(.footnote, weight: .bold)).foregroundStyle(p.accent)
                }
            }
            if !(lock.prefs.enabled && lock.hasPIN) {
                Text(TL("Active d’abord le verrouillage : le leurre s’ouvre avec son propre code.", "Turn on the lock first: the decoy opens with its own code."))
                    .font(.tako(.caption)).foregroundStyle(p.warn)
            }
        }
    }

    private var optionsCard: some View {
        card(TL("Discrétion", "Discretion"), "eye.slash.fill") {
            Toggle(TL("Masquer le contenu des notifications", "Hide notification content"), isOn: $lock.prefs.hideNotificationContent)
            Toggle(TL("Flouter l’app dans le sélecteur d’apps", "Blur the app in the app switcher"), isOn: $lock.prefs.blurInSwitcher)
            Toggle(TL("TakoAI peut voir mon profil", "TakoAI can see my profile"), isOn: $lock.prefs.aiSharesProfile)
            Toggle(TL("TakoAI peut voir ma session et mon journal récent", "TakoAI can see my session and recent journal"), isOn: $lock.prefs.aiSharesJournal)
        }
    }

    private var dataCard: some View {
        card(TL("Tes données", "Your data"), "externaldrive.fill") {
            Text(TL("Tu peux exporter ton journal à tout moment (Réglages › Données). Pour supprimer ton compte serveur, écris à l’adresse indiquée dans les mentions légales.",
                    "You can export your journal anytime (Settings › Data). To delete your server account, use the contact in the legal notice."))
                .font(.tako(.footnote)).foregroundStyle(p.secondary)
            NavigationLink(value: AppPage.legal) { Label(T("legal.title"), systemImage: "doc.text") }
            Button(role: .destructive) { confirmWipe = true } label: {
                Label(TL("Effacer toutes mes données de cet iPhone", "Erase all my data from this iPhone"), systemImage: "trash").frame(maxWidth: .infinity)
            }
            .buttonStyle(.glass)
        }
    }
}
