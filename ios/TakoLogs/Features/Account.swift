import SwiftUI

// MARK: - Compte

struct AccountView: View {
    @EnvironmentObject private var account: AccountStore
    @EnvironmentObject private var journal: JournalStore
    @Environment(\.palette) private var p

    enum Mode { case login, signup, forgot, reset }
    @State private var mode: Mode = .login
    @State private var email = ""
    @State private var name = ""
    @State private var password = ""
    @State private var token = ""
    @State private var message: String?
    @State private var isError = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                SectionHeader(kicker: T("nav.compte"), title: T("profile.account"), subtitle: T("login.private"), icon: "person.crop.circle.fill")
                if account.isSignedIn, let u = account.user { signedIn(u) } else { form }
            }
            .padding(16).padding(.bottom, 90)
        }
        .scrollDismissesKeyboard(.interactively)
        .takoScreen()
        .navigationBarTitleDisplayMode(.inline)
    }

    private func signedIn(_ u: AccountUser) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            GlassCard {
                VStack(alignment: .leading, spacing: 6) {
                    Text(T("profile.signedInAs", ["name": u.name.isEmpty ? u.email : u.name])).font(.tako(.headline))
                    Text(u.email).font(.tako(.footnote)).foregroundStyle(p.secondary)
                    if let d = account.lastSync { Text("\(TL("Dernière synchro", "Last sync")) : \(L10n.shared.dateTimeString(d))").font(.tako(.caption)).foregroundStyle(p.secondary) }
                    if let s = account.syncStatus { Text(s).font(.tako(.caption, weight: .bold)).foregroundStyle(p.accent) }
                }
            }
            Button { Task { await account.sync(journal: journal) } } label: {
                Label(TL("Synchroniser maintenant", "Sync now"), systemImage: "arrow.triangle.2.circlepath").frame(maxWidth: .infinity)
            }.buttonStyle(.glassProminent)
            Button(role: .destructive) { Task { await account.logout() } } label: {
                Label(T("common.signOut"), systemImage: "rectangle.portrait.and.arrow.right").frame(maxWidth: .infinity)
            }.buttonStyle(.glass)
        }
    }

    private var form: some View {
        VStack(alignment: .leading, spacing: 12) {
            GlassCard {
                VStack(alignment: .leading, spacing: 12) {
                    Text(title).font(.tako(.title3, weight: .bold))
                    Text(subtitle).font(.tako(.footnote)).foregroundStyle(p.secondary)
                    if mode != .reset {
                        TextField(T("login.emailPh"), text: $email).keyboardType(.emailAddress).textContentType(.emailAddress)
                            .textInputAutocapitalization(.never).autocorrectionDisabled().takoField()
                    }
                    if mode == .signup { TextField(T("profile.displayNamePh"), text: $name).takoField() }
                    if mode == .reset { TextField(TL("Code du lien reçu par e-mail", "Token from the email link"), text: $token).textInputAutocapitalization(.never).takoField() }
                    if mode != .forgot {
                        TakoPasswordField(text: $password, isNew: mode != .login)
                            .submitLabel(.go)
                            .onSubmit { if !account.busy { Task { await submit() } } }
                            .onChange(of: password) { if isError { message = nil; isError = false } }
                    }
                    if let m = message { Text(m).font(.tako(.footnote, weight: .semibold)).foregroundStyle(isError ? p.danger : p.good) }
                    Button { Task { await submit() } } label: {
                        HStack { if account.busy { ProgressView() }; Text(submitLabel).frame(maxWidth: .infinity) }
                    }
                    .buttonStyle(.glassProminent).disabled(account.busy)
                }
            }
            switch mode {
            case .login:
                link(T("login.switchSignup")) { mode = .signup }
                link(T("login.forgot")) { mode = .forgot }
            case .signup: link(T("login.switchLogin")) { mode = .login }
            case .forgot: link(T("common.back")) { mode = .login }
            case .reset: link(T("common.back")) { mode = .login }
            }
            if mode == .forgot { link(TL("J’ai déjà un code", "I already have a code")) { mode = .reset } }
            Text(T("login.privateBody")).font(.tako(.caption)).foregroundStyle(p.secondary)
        }
    }

    private func link(_ text: String, _ action: @escaping () -> Void) -> some View {
        Button { message = nil; action() } label: { Text(text).font(.tako(.footnote, weight: .bold)).foregroundStyle(p.accent) }
    }

    private var title: String {
        switch mode { case .login: return T("login.login"); case .signup: return T("login.signup"); case .forgot, .reset: return T("login.reset") }
    }
    private var subtitle: String {
        switch mode { case .login: return T("login.loginBody"); case .signup: return T("login.signupBody"); case .forgot: return T("login.resetBody"); case .reset: return T("login.resetConfirm") }
    }
    private var submitLabel: String {
        switch mode { case .login: return T("login.submitLogin"); case .signup: return T("login.submitSignup"); default: return T("common.save") }
    }

    private func checkNewPassword() throws {
        if !PasswordRule.isValid(password) { throw NetError.server("weak_password") }
    }

    private func submit() async {
        message = nil; isError = false
        do {
            switch mode {
            case .login:
                try await account.login(email: email.trimmingCharacters(in: .whitespaces), password: password)
                await account.sync(journal: journal)
            case .signup:
                try checkNewPassword()
                let sent = try await account.signup(email: email.trimmingCharacters(in: .whitespaces), name: name, password: password)
                message = sent ? TL("Compte créé. Vérifie ta boîte mail, puis connecte-toi.", "Account created. Check your inbox, then sign in.") : TL("Compte créé. Tu peux te connecter.", "Account created. You can sign in.")
                mode = .login
            case .forgot:
                try await account.forgot(email: email.trimmingCharacters(in: .whitespaces))
                message = T("login.resetSent")
            case .reset:
                try checkNewPassword()
                try await account.reset(token: token.trimmingCharacters(in: .whitespacesAndNewlines), password: password)
                message = TL("Mot de passe mis à jour.", "Password updated."); mode = .login
            }
        } catch {
            isError = true
            message = (error as? LocalizedError)?.errorDescription ?? T("login.errGeneric")
        }
    }
}

// MARK: - Boîte de réception

struct InboxView: View {
    @EnvironmentObject private var inbox: InboxStore
    @Environment(\.palette) private var p

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    SectionHeader(kicker: T("nav.more"), title: T("inbox.title"), subtitle: nil, icon: "tray.fill")
                    Spacer()
                }
                if inbox.items.isEmpty { EmptyStateView(icon: "tray", title: T("inbox.empty")) }
                else {
                    Button(role: .destructive) { inbox.clear() } label: { Text(T("inbox.clear")).frame(maxWidth: .infinity) }.buttonStyle(.glass)
                }
                ForEach(inbox.items) { i in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            if !i.read { Circle().fill(p.accent).frame(width: 8, height: 8) }
                            Text(i.title).font(.tako(.subheadline, weight: .bold))
                            Spacer()
                            Text(L10n.shared.dateTimeString(i.date)).font(.tako(.caption2)).foregroundStyle(p.secondary)
                        }
                        Text(i.body).font(.tako(.footnote)).foregroundStyle(p.secondary)
                    }
                    .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 20)
                    .swipeActions { Button(role: .destructive) { inbox.remove(i.id) } label: { Image(systemName: "trash") } }
                    .contextMenu { Button(role: .destructive) { inbox.remove(i.id) } label: { Label(T("common.delete"), systemImage: "trash") } }
                }
            }
            .padding(16).padding(.bottom, 90)
        }
        .takoScreen()
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { inbox.markAllRead() }
    }
}

// MARK: - Réglages des notifications

struct NotificationSettingsView: View {
    @AppStorage("takologs-notes-every") private var notesEvery = 60
    @EnvironmentObject private var planner: NotificationPlanner
    @EnvironmentObject private var journal: JournalStore
    @EnvironmentObject private var catalog: Catalog
    @Environment(\.palette) private var p

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                SectionHeader(kicker: T("nav.more"), title: T("notify.enable"), subtitle: nil, icon: "bell.badge.fill")
                GlassCard {
                    VStack(alignment: .leading, spacing: 12) {
                        Toggle(T("notify.enable"), isOn: Binding(
                            get: { planner.enabled },
                            set: { on in
                                if on { Task { await planner.enable(); await planner.reschedule(journal: journal, catalog: catalog) } }
                                else { planner.disable() }
                            }))
                        if planner.enabled && !planner.authorized {
                            Text(TL("Autorise les notifications dans Réglages › TakoLogs.", "Allow notifications in Settings › TakoLogs.")).font(.tako(.caption)).foregroundStyle(p.warn)
                        }
                        Button { Task { await planner.sendTest() } } label: { Text(T("notify.testBtn")).frame(maxWidth: .infinity) }.buttonStyle(.glass)
                    }
                }
                GlassCard {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(T("notify.customize")).font(.tako(.headline))
                        ForEach(NotifyKind.allCases, id: \.self) { k in
                            Toggle(T(k.prefKey), isOn: Binding(get: { planner.isOn(k) }, set: { planner.set(k, $0) }))
                        }
                        if planner.isOn(.notes) {
                            Picker(TL("Rappel de note", "Note reminder"), selection: $notesEvery) {
                                Text("30 min").tag(30); Text("1 h").tag(60); Text("1 h 30").tag(90); Text("2 h").tag(120)
                            }
                            .pickerStyle(.segmented)
                            .onChange(of: notesEvery) { _, _ in Task { await planner.reschedule(journal: journal, catalog: catalog) } }
                        }
                    }
                }
            }
            .padding(16).padding(.bottom, 90)
        }
        .takoScreen()
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: planner.prefs) { _, _ in Task { await planner.reschedule(journal: journal, catalog: catalog) } }
    }
}
