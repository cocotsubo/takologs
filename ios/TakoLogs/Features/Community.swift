import CoreImage.CIFilterBuiltins
import SwiftUI

// MARK: - Page Communauté

struct CommunityView: View {
    @ObservedObject private var store = CommunityStore.shared
    @EnvironmentObject private var profile: ProfileStore
    @Environment(\.palette) private var p
    @State private var tab = 0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                SectionHeader(kicker: TL("Communauté", "Community"), title: TL("Partage", "Sharing"),
                              subtitle: TL("Suis une session à plusieurs, ou lis les récits des autres.", "Follow a session together, or read other people’s stories."), icon: "person.2.fill")
                Picker("", selection: $tab) {
                    Text(TL("Sessions à plusieurs", "Shared sessions")).tag(0)
                    Text(TL("Récits publics", "Public stories")).tag(1)
                }
                .pickerStyle(.segmented)
                if tab == 1 { StoriesSection() }
                else if store.isSignedIn { SharedSessionsSection() }
                else { CommunityLoginCard() }
            }
            .padding(16).padding(.bottom, 90)
        }
        .scrollDismissesKeyboard(.interactively)
        .takoScreen()
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let u = store.user {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Section(u.email) {
                            Button(role: .destructive) { Task { await store.logout() } } label: { Label(T("common.signOut"), systemImage: "rectangle.portrait.and.arrow.right") }
                        }
                    } label: { Image(systemName: "person.crop.circle") }
                    .accessibilityLabel(T("profile.account"))
                }
            }
        }
    }
}

private func errorText(_ e: Error) -> String? {
    e is CancellationError ? nil : ((e as? LocalizedError)?.errorDescription ?? T("login.errGeneric"))
}

private struct ErrorLine: View {
    let text: String?
    @Environment(\.palette) private var p
    var body: some View {
        if let text { Text(text).font(.tako(.footnote, weight: .semibold)).foregroundStyle(p.danger) }
    }
}

// MARK: Connexion

struct CommunityLoginCard: View {
    @ObservedObject private var store = CommunityStore.shared
    @Environment(\.palette) private var p
    @State private var signup = false
    @State private var email = ""
    @State private var name = ""
    @State private var password = ""
    @State private var error: String?

    var body: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                Text(signup ? TL("Créer un compte", "Create an account") : TL("Se connecter", "Sign in")).font(.tako(.title3, weight: .bold))
                Text(TL("C’est le compte du site takologs.com. Il sert seulement au partage : ton journal reste sur ton \(TakoPlatform.device).",
                        "This is your takologs.com account. It is only used for sharing: your journal stays on your \(TakoPlatform.device)."))
                    .font(.tako(.footnote)).foregroundStyle(p.secondary)
                if signup { TextField(TL("Pseudo visible par les autres", "Nickname others will see"), text: $name).textContentType(.nickname).takoField() }
                TextField(T("login.emailPh"), text: $email).keyboardType(.emailAddress).textContentType(.username)
                    .textInputAutocapitalization(.never).autocorrectionDisabled().takoField()
                TakoPasswordField(text: $password, isNew: signup)
                    .submitLabel(.go)
                    .onSubmit { if canSubmit { Task { await submit() } } }
                    .onChange(of: password) { if !password.isEmpty { error = nil } }
                ErrorLine(text: error)
                Button { Task { await submit() } } label: {
                    HStack { if store.busy { ProgressView() }; Text(signup ? TL("Créer mon compte", "Create my account") : TL("Se connecter", "Sign in")) }.frame(maxWidth: .infinity)
                }
                .buttonStyle(.glassProminent)
                .disabled(!canSubmit)
                Button { signup.toggle(); error = nil } label: {
                    Text(signup ? TL("J’ai déjà un compte", "I already have an account") : TL("Pas encore de compte ? En créer un", "No account yet? Create one"))
                        .font(.tako(.footnote, weight: .bold)).foregroundStyle(p.accent)
                }
            }
        }
    }

    private var canSubmit: Bool {
        !(store.busy || email.isEmpty || password.isEmpty || (signup && name.trimmingCharacters(in: .whitespaces).isEmpty))
    }

    private func submit() async {
        error = nil
        let mail = email.trimmingCharacters(in: .whitespaces)
        do {
            if signup { try await store.signup(email: mail, name: name.trimmingCharacters(in: .whitespaces), password: password) }
            else { try await store.login(email: mail, password: password) }
            password = ""
            Haptics.success()
        } catch { self.error = errorText(error) }
    }
}

// MARK: Liste des sessions partagées

private struct SharedSessionsSection: View {
    @ObservedObject private var store = CommunityStore.shared
    @EnvironmentObject private var profile: ProfileStore
    @Environment(\.palette) private var p
    @State private var code = ""
    @State private var title = ""
    @State private var error: String?
    @EnvironmentObject private var router: Router

    private var pseudo: String { profile.name.isEmpty ? (store.user?.name ?? "") : profile.name }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            GlassCard {
                VStack(alignment: .leading, spacing: 10) {
                    Text(TL("Rejoindre avec un code", "Join with a code")).font(.tako(.headline, weight: .bold))
                    HStack(spacing: 8) {
                        TextField("A1B2-C3D4", text: $code).textInputAutocapitalization(.characters).autocorrectionDisabled()
                            .font(.system(.body, design: .monospaced)).takoField().submitLabel(.join).onSubmit { run(join) }
                        Button(TL("Rejoindre", "Join")) { run(join) }.buttonStyle(.glassProminent).disabled(code.isEmpty || store.busy)
                    }
                    Text(TL("Les membres verront ton pseudo « \(pseudo) ». Tes prises ne sont envoyées que si tu le choisis ensuite.",
                            "Members will see your nickname “\(pseudo)”. Your doses are only sent if you choose to afterwards."))
                        .font(.tako(.caption)).foregroundStyle(p.secondary)
                }
            }
            GlassCard {
                VStack(alignment: .leading, spacing: 10) {
                    Text(TL("Créer une session vide", "Create an empty session")).font(.tako(.headline, weight: .bold))
                    HStack(spacing: 8) {
                        TextField(TL("Nom de la session", "Session name"), text: $title).takoField()
                        Button(TL("Créer", "Create")) { run(create) }.buttonStyle(.glassProminent)
                            .disabled(title.trimmingCharacters(in: .whitespaces).isEmpty || store.busy)
                    }
                    Text(TL("Pour partager une session de ton journal, ouvre-la puis touche l’icône à deux personnes.",
                            "To share a session from your journal, open it and tap the two-people icon."))
                        .font(.tako(.caption)).foregroundStyle(p.secondary)
                }
            }
            ErrorLine(text: error)
            Text(TL("Mes sessions partagées", "My shared sessions")).font(.tako(.title3, weight: .bold))
            if store.sessions.isEmpty {
                EmptyStateView(icon: "person.2", title: TL("Aucune session partagée", "No shared session"),
                               message: TL("Crée-en une, ou rejoins celle d’un proche avec son code.", "Create one, or join a friend’s with their code."))
            }
            ForEach(store.sessions) { s in
                NavigationLink(value: AppPage.sharedSession(s.code)) {
                    HStack(spacing: 12) {
                        Image(systemName: s.owner ? "star.circle.fill" : "person.2.circle.fill").font(.title2).foregroundStyle(p.accent)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(s.title.isEmpty ? s.code : s.title).font(.tako(.body, weight: .bold)).lineLimit(1)
                            Text(s.members.joined(separator: ", ")).font(.tako(.caption)).foregroundStyle(p.secondary).lineLimit(1)
                        }
                        Spacer()
                        Image(systemName: "chevron.right").font(.tako(.caption, weight: .bold)).foregroundStyle(p.secondary)
                    }
                    .padding(14).glassRow()
                }
                .buttonStyle(.plain)
            }
        }
        .task { run { try await store.refresh() } }
        .onAppear(perform: takePending)
        .onChange(of: store.pendingCode) { takePending() }
    }

    private func takePending() {
        if let c = store.pendingCode { code = c; store.pendingCode = nil }
    }
    private func run(_ f: @escaping () async throws -> Void) {
        error = nil
        Task { do { try await f() } catch { self.error = errorText(error) } }
    }
    private func join() async throws { let c = try await store.join(code: code, pseudo: pseudo); code = ""; Haptics.success(); router.open(.sharedSession(c)) }
    private func create() async throws {
        let c = try await store.create(title: title.trimmingCharacters(in: .whitespaces), pseudo: pseudo)
        title = ""; Haptics.success(); router.open(.sharedSession(c))
    }
}

// MARK: - Session partagée en direct

struct SharedSessionView: View {
    let code: String
    @ObservedObject private var store = CommunityStore.shared
    @EnvironmentObject private var journal: JournalStore
    @EnvironmentObject private var catalog: Catalog
    @EnvironmentObject private var profile: ProfileStore
    @Environment(\.palette) private var p
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase

    @State private var detail: SharedDetail?
    @State private var graph: Graph?
    @State private var error: String?
    @State private var note = ""
    @State private var inviting = false
    @State private var confirmLeave = false
    @State private var sharing: Experience?
    @ObservedObject private var watch = SessionWatch.shared   // 60.0

    private struct Graph { var start: Date; var end: Date; var series: [SessionSummary.CurveSeries] }
    private var pseudo: String { profile.name.isEmpty ? (store.user?.name ?? "") : profile.name }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let d = detail { content(d) }
                else if error == nil { ProgressView().frame(maxWidth: .infinity).padding(40) }
                ErrorLine(text: error)
            }
            .padding(16).padding(.bottom, 90)
        }
        .scrollDismissesKeyboard(.interactively)
        .takoScreen()
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            // 60.0 : une notification à chaque prise ajoutée par un autre membre
            ToolbarItem(placement: .topBarTrailing) {
                Button { Task { await watch.toggle(code: code) } } label: {
                    Image(systemName: watch.isWatching(code) ? "bell.badge.fill" : "bell")
                }
                .accessibilityLabel(watch.isWatching(code) ? TL("Ne plus être prévenu des prises", "Stop dose alerts") : TL("Me prévenir de chaque prise", "Alert me on each dose"))
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button { inviting = true } label: { Image(systemName: "person.badge.plus") }.accessibilityLabel(TL("Inviter", "Invite"))
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button(role: .destructive) { confirmLeave = true } label: { Image(systemName: "rectangle.portrait.and.arrow.right") }
                    .accessibilityLabel(TL("Quitter la session", "Leave session"))
            }
        }
        .confirmationDialog(TL("Quitter cette session ?", "Leave this session?"), isPresented: $confirmLeave, titleVisibility: .visible) {
            Button(TL("Quitter et retirer mes prises", "Leave and remove my doses"), role: .destructive) {
                Task { do { try await store.leave(code); dismiss() } catch { self.error = errorText(error) } }
            }
        } message: {
            Text(TL("Tes prises seront retirées du serveur. Les messages déjà envoyés restent visibles pour les autres.",
                    "Your doses will be removed from the server. Messages you already sent stay visible to others."))
        }
        .sheet(isPresented: $inviting) { InviteSheet(code: code) }
        .sheet(item: $sharing) { e in ShareWithOthersSheet(experienceId: e.id, code: code) }
        // Rafraîchi toutes les 10 s, seulement quand la page est affichée et l'app active.
        .task(id: phase) {
            guard phase == .active else { return }
            while !Task.isCancelled {
                await load()
                try? await Task.sleep(for: .seconds(10))
            }
        }
        .onChange(of: sharing) { _, v in if v == nil { Task { await load() } } }
    }

    private func load() async {
        do {
            let d = try await store.detail(code)
            if d != detail { detail = d; graph = makeGraph(d) }
            error = nil
        } catch { self.error = errorText(error) ?? self.error }
    }

    private static let hues = ["#ff6fb5", "#4fc3f7", "#ffb74d", "#81c784", "#ba9cff", "#ff8a65", "#4dd0e1", "#dce775"]
    private func color(_ userId: String, _ d: SharedDetail) -> Color {
        Color(hex: Self.hues[(d.members.firstIndex { $0.id == userId } ?? 7) % Self.hues.count])
    }

    /// Une courbe par membre, sur le même axe de temps.
    private func makeGraph(_ d: SharedDetail) -> Graph? {
        // Seules les prises des dernières 48 h avant la plus récente : évite un axe illisible.
        guard let last = d.doses.last?.time else { return nil }
        let doses = d.doses.filter { last.timeIntervalSince($0.time) < 48 * 3600 }
        let subs = doses.map { catalog.find(name: $0.name) }
        let amps = CurveMath.normalize(zip(doses, subs).map { catalog.amplitude($1, dose: $0.dose, unit: $0.unit, route: $0.route) })
        guard let start = doses.first?.time,
              let end = zip(doses, subs).map({ $0.time.addingTimeInterval(($1?.curve(route: $0.route) ?? .fallback).total * 60) }).max(), end > start else { return nil }
        var items: [String: [CurveMath.Item]] = [:]
        for (i, x) in doses.enumerated() { items[x.userId, default: []].append(.init(start: x.time, params: subs[i]?.curve(route: x.route) ?? .fallback, amplitude: amps[i])) }
        return Graph(start: start, end: end, series: items.keys.sorted().map {
            SessionSummary.CurveSeries(id: $0, points: CurveMath.samples(items[$0]!, from: start, to: end, count: 72), color: color($0, d))
        })
    }

    @ViewBuilder private func content(_ d: SharedDetail) -> some View {
        SectionHeader(kicker: TL("Session partagée", "Shared session"), title: d.title.isEmpty ? d.code : d.title, subtitle: nil, icon: "person.2.fill")
        FlowLayout(spacing: 8) {
            ForEach(d.members) { m in
                HStack(spacing: 6) {
                    Circle().fill(color(m.id, d)).frame(width: 10, height: 10)
                    Text(m.pseudo).font(.tako(.footnote, weight: .bold))
                    if m.id == d.owner { Image(systemName: "star.fill").font(.caption2).foregroundStyle(p.warn) }
                    AddContactChip(userId: m.id)
                }
                .padding(.horizontal, 12).padding(.vertical, 8).glassRow(radius: 16)
            }
        }

        if let g = graph {
            GlassCard {
                VStack(alignment: .leading, spacing: 8) {
                    TimelineView(.periodic(from: .now, by: 60)) { ctx in
                        let f = ctx.date.timeIntervalSince(g.start) / g.end.timeIntervalSince(g.start)
                        MemberCurves(series: g.series, now: (0...1).contains(f) ? f : nil)
                    }
                    .frame(height: 130)
                    HStack { Text(L10n.shared.timeString(g.start)); Spacer(); Text(L10n.shared.timeString(g.end)) }
                        .font(.tako(.caption2)).foregroundStyle(p.secondary)
                    Text(TL("Estimation générale : elle ne dit pas comment va la personne. En cas de malaise, appelle le 15 ou le 112.",
                            "General estimate: it doesn’t tell how the person is doing. In an emergency, call your local number (112 in Europe)."))
                        .font(.tako(.caption)).foregroundStyle(p.secondary)
                }
            }
        }

        myShare(d)

        Text(TL("Prises partagées", "Shared doses")).font(.tako(.title3, weight: .bold))
        if d.doses.isEmpty {
            Text(TL("Personne n’a encore partagé de prise.", "Nobody has shared a dose yet.")).font(.tako(.footnote)).foregroundStyle(p.secondary)
        }
        LazyVStack(spacing: 8) {
            ForEach(Array(d.doses.reversed().enumerated()), id: \.offset) { _, x in
                HStack(spacing: 10) {
                    RoundedRectangle(cornerRadius: 3).fill(color(x.userId, d)).frame(width: 5, height: 34)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(x.name).font(.tako(.body, weight: .bold))
                        Text([d.members.first { $0.id == x.userId }?.pseudo ?? TL("Ancien membre", "Former member"),
                              x.dose.map { "\(fmtNumber($0)) \(x.unit)" }, x.route.isEmpty ? nil : Route.label(Route.normalize(x.route))]
                            .compactMap { $0 }.joined(separator: " · "))
                            .font(.tako(.caption)).foregroundStyle(p.secondary)
                    }
                    Spacer()
                    Text(L10n.shared.dateTimeString(x.time)).font(.tako(.caption)).foregroundStyle(p.secondary)
                }
                .padding(12).glassRow()
            }
        }

        Text(TL("Messages", "Messages")).font(.tako(.title3, weight: .bold))
        HStack(spacing: 8) {
            TextField(TL("Comment ça va ? De l’eau, une pause…", "How are you? Water, a break…"), text: $note, axis: .vertical).lineLimit(1...4).takoField()
            Button { sendNote() } label: { Image(systemName: "paperplane.fill").frame(width: 24, height: 24) }
                .buttonStyle(.glassProminent).disabled(note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .accessibilityLabel(TL("Envoyer", "Send"))
        }
        LazyVStack(spacing: 8) {
            ForEach(Array(d.notes.enumerated()), id: \.offset) { _, n in
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(n.pseudo).font(.tako(.footnote, weight: .bold)).foregroundStyle(p.accent)
                        Spacer()
                        Text(L10n.shared.dateTimeString(n.time)).font(.tako(.caption2)).foregroundStyle(p.secondary)
                    }
                    Text(n.text).font(.tako(.body)).frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(12).glassRow()
            }
        }
    }

    @ViewBuilder private func myShare(_ d: SharedDetail) -> some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 10) {
                if let l = store.link(code: code), let e = journal.experience(id: l.experienceId) {
                    Label(TL("Tu partages « \(e.title) »", "You share “\(e.title)”"), systemImage: "checkmark.circle.fill").font(.tako(.subheadline, weight: .bold))
                    Text((l.auto ? TL("Mise à jour automatique", "Automatic updates") : TL("Mise à jour manuelle", "Manual updates")) + " · "
                         + (l.includeDoses ? TL("doses visibles", "doses visible") : TL("doses masquées", "doses hidden")))
                        .font(.tako(.caption)).foregroundStyle(p.secondary)
                    Button { sharing = e } label: { Text(TL("Modifier le partage", "Change sharing")).frame(maxWidth: .infinity) }.buttonStyle(.glass)
                } else {
                    Text(TL("Tu ne partages rien ici", "You share nothing here")).font(.tako(.subheadline, weight: .bold))
                    let recent = Array(journal.experiences.lazy.filter { !$0.ingestions.isEmpty }.prefix(5))
                    if recent.isEmpty {
                        Text(TL("Ajoute une prise à ton journal pour pouvoir la partager.", "Add a dose to your journal to share it.")).font(.tako(.caption)).foregroundStyle(p.secondary)
                    } else {
                        Menu {
                            ForEach(recent) { e in Button(e.title.isEmpty ? L10n.shared.longDate(e.experienceDate) : e.title) { sharing = e } }
                        } label: { Text(TL("Partager une session de mon journal", "Share a session from my journal")).frame(maxWidth: .infinity) }
                        .buttonStyle(.glassProminent)
                    }
                }
            }
        }
    }

    private func sendNote() {
        let t = note.trimmingCharacters(in: .whitespacesAndNewlines)
        note = ""
        Task {
            do { try await store.send(note: t, to: code, pseudo: pseudo); Haptics.success(); await load() }
            catch { if note.isEmpty { note = t }; self.error = errorText(error) }
        }
    }
}

/// Courbes superposées des membres, dessinées en une passe.
private struct MemberCurves: View {
    var series: [SessionSummary.CurveSeries]
    var now: Double?
    @Environment(\.palette) private var p

    var body: some View {
        Canvas { g, size in
            for s in series where s.points.count > 1 {
                var line = Path()
                for (i, v) in s.points.enumerated() {
                    let pt = CGPoint(x: size.width * CGFloat(i) / CGFloat(s.points.count - 1), y: size.height - 2 - (size.height - 6) * CGFloat(min(max(v, 0), 1)))
                    i == 0 ? line.move(to: pt) : line.addLine(to: pt)
                }
                var area = line
                area.addLine(to: CGPoint(x: size.width, y: size.height)); area.addLine(to: CGPoint(x: 0, y: size.height)); area.closeSubpath()
                g.fill(area, with: .color(s.color.opacity(0.14)))
                g.stroke(line, with: .color(s.color), style: StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round))
            }
            if let now { g.fill(Path(CGRect(x: size.width * now - 0.75, y: 0, width: 1.5, height: size.height)), with: .color(p.foreground.opacity(0.75))) }
        }
        .accessibilityLabel(TL("Courbes des membres", "Members’ curves"))
    }
}

// MARK: - Invitation

struct InviteSheet: View {
    let code: String
    @Environment(\.palette) private var p
    @Environment(\.dismiss) private var dismiss

    private var link: String { "takologs://join?code=\(code)" }
    private var message: String {
        TL("Rejoins ma session sur TakoLogs : Plus › Communauté, code \(code)\n\(link)", "Join my session on TakoLogs: More › Community, code \(code)\n\(link)")
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    if let img = Self.qr(link) {
                        Image(uiImage: img).interpolation(.none).resizable().scaledToFit().frame(width: 210, height: 210)
                            .padding(14).background(.white, in: RoundedRectangle(cornerRadius: 22))
                            .accessibilityLabel(TL("QR code d’invitation", "Invitation QR code"))
                    }
                    Text(code).font(.system(.largeTitle, design: .monospaced, weight: .bold)).textSelection(.enabled)
                    ShareLink(item: message) { Label(TL("Envoyer l’invitation", "Send the invitation"), systemImage: "square.and.arrow.up").frame(maxWidth: .infinity) }
                        .buttonStyle(.glassProminent)
                    Text(TL("À scanner avec l’appareil photo. Toute personne qui a ce code peut voir la session : ne le donne qu’à des proches.",
                            "Scan it with the Camera app. Anyone with this code can see the session: only give it to people you trust."))
                        .font(.tako(.footnote)).foregroundStyle(p.secondary).multilineTextAlignment(.center)
                }
                .padding(20)
            }
            .takoScreen()
            .navigationTitle(TL("Inviter", "Invite")).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(T("common.close")) { dismiss() } } }
        }
        .presentationDetents([.large])
    }

    private static func qr(_ s: String) -> UIImage? {
        let f = CIFilter.qrCodeGenerator()
        f.message = Data(s.utf8)
        f.correctionLevel = "M"
        guard let out = f.outputImage?.transformed(by: .init(scaleX: 8, y: 8)), let cg = CIContext().createCGImage(out, from: out.extent) else { return nil }
        return UIImage(cgImage: cg)
    }
}

// MARK: - Partager une session du journal

struct ShareWithOthersSheet: View {
    let experienceId: String
    /// Session partagée déjà choisie (nil : on en crée une, ou on reprend celle déjà liée).
    var code: String? = nil
    @ObservedObject private var store = CommunityStore.shared
    @EnvironmentObject private var journal: JournalStore
    @EnvironmentObject private var profile: ProfileStore
    @Environment(\.palette) private var p
    @Environment(\.dismiss) private var dismiss
    @State private var doses = false
    @State private var auto = false
    @State private var working = false
    @State private var error: String?
    @State private var invite: String?

    private var existing: SharedLink? { code.flatMap { store.link(code: $0) } ?? (code == nil ? store.link(experience: experienceId) : nil) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if !store.isSignedIn { CommunityLoginCard() }
                    else if let e = journal.experience(id: experienceId), !journal.isDecoy { form(e) }
                }
                .padding(16)
            }
            .scrollDismissesKeyboard(.interactively)
            .takoScreen()
            .navigationTitle(TL("Partager à plusieurs", "Share together")).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(T("common.close")) { dismiss() } } }
            .sheet(isPresented: Binding(get: { invite != nil }, set: { if !$0 { invite = nil } })) { InviteSheet(code: invite ?? "") }
        }
        .onAppear { if let l = existing { doses = l.includeDoses; auto = l.auto } }
    }

    @ViewBuilder private func form(_ e: Experience) -> some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                Text(e.title.isEmpty ? L10n.shared.longDate(e.experienceDate) : e.title).font(.tako(.title3, weight: .bold))
                Text(TL("Sera envoyé : le titre de la session, ton pseudo, le nom des substances, la voie et l’heure. Tes notes, photos, humeur et lieu restent sur ton \(TakoPlatform.device).",
                        "Will be sent: the session title, your nickname, substance names, route and time. Your notes, photos, mood and place stay on your \(TakoPlatform.device)."))
                    .font(.tako(.footnote)).foregroundStyle(p.secondary)
                Toggle(TL("Montrer aussi les doses", "Also show doses"), isOn: $doses)
                Toggle(TL("Mettre à jour automatiquement", "Update automatically"), isOn: $auto)
                Text(TL("Automatique : chaque prise ajoutée, modifiée ou supprimée dans cette session est envoyée aux membres.",
                        "Automatic: every dose added, changed or deleted in this session is sent to members."))
                    .font(.tako(.caption)).foregroundStyle(p.secondary)
            }
        }
        ErrorLine(text: error)
        Button { run { try await send(e) } } label: {
            HStack { if working { ProgressView() }; Text(existing != nil ? TL("Mettre à jour le partage", "Update sharing") : (code != nil ? TL("Partager dans cette session", "Share in this session") : TL("Créer la session partagée", "Create the shared session"))) }
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.glassProminent).disabled(working)
        if let l = existing {
            Button { invite = l.code } label: { Label(TL("Inviter (code \(l.code))", "Invite (code \(l.code))"), systemImage: "person.badge.plus").frame(maxWidth: .infinity) }.buttonStyle(.glass)
            Button(role: .destructive) { run { try await store.unshare(code: l.code); dismiss() } } label: { Text(TL("Arrêter de partager mes prises", "Stop sharing my doses")).frame(maxWidth: .infinity) }
                .buttonStyle(.glass).disabled(working)
        }
        Text(TL("La session partagée se retrouve dans Plus › Communauté.", "Find the shared session in More › Community.")).font(.tako(.caption)).foregroundStyle(p.secondary)
    }

    private func send(_ e: Experience) async throws {
        if let c = existing?.code ?? code {
            try await store.share(e, code: c, includeDoses: doses, auto: auto)
            Haptics.success(); dismiss()
        } else {
            let pseudo = profile.name.isEmpty ? (store.user?.name ?? "") : profile.name
            let c = try await store.create(title: e.title.isEmpty ? L10n.shared.longDate(e.experienceDate) : e.title, pseudo: pseudo)
            try await store.share(e, code: c, includeDoses: doses, auto: auto)
            Haptics.success(); invite = c
        }
    }
    private func run(_ f: @escaping () async throws -> Void) {
        error = nil; working = true
        Task { do { try await f() } catch { self.error = errorText(error) }; working = false }
    }
}

// MARK: - Récits publics

private struct StoriesSection: View {
    @ObservedObject private var store = CommunityStore.shared
    @Environment(\.palette) private var p
    @State private var error: String?
    @State private var writing = false
    @State private var deleting: PublicStory?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button { writing = true } label: { Label(TL("Écrire un récit", "Write a story"), systemImage: "square.and.pencil").frame(maxWidth: .infinity) }.buttonStyle(.glassProminent)
            RiskBanner(kind: .info, title: TL("Témoignages non vérifiés", "Unverified stories"),
                       message: TL("Ce sont des vécus personnels, pas des conseils ni des doses à suivre.", "These are personal experiences, not advice or doses to follow."))
            ErrorLine(text: error)
            if store.storiesLoaded && store.visibleStories.isEmpty {
                EmptyStateView(icon: "text.book.closed", title: TL("Aucun récit pour l’instant", "No stories yet"), message: TL("Le premier peut être le tien.", "Yours could be the first."))
            } else if !store.storiesLoaded && error == nil { ProgressView().frame(maxWidth: .infinity).padding(30) }
            LazyVStack(spacing: 10) {
                ForEach(store.visibleStories) { s in StoryCard(story: s, mine: store.isSignedIn && store.myStories.contains(s.id)) { deleting = s } }
            }
            if !store.hiddenStories.isEmpty || !store.hiddenAuthors.isEmpty {
                Button(TL("Réafficher les récits masqués", "Show hidden stories again")) { store.unhideAll() }.font(.tako(.footnote, weight: .bold)).foregroundStyle(p.accent)
            }
        }
        .task { await act { try await store.loadStories() } }
        .sheet(isPresented: $writing) { StoryEditor() }
        .confirmationDialog(TL("Supprimer ton récit ?", "Delete your story?"), isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), titleVisibility: .visible) {
            Button(T("common.delete"), role: .destructive) { if let s = deleting { Task { await act { try await store.deleteStory(s) } } } }
        }
    }
    private func act(_ f: () async throws -> Void) async { error = nil; do { try await f() } catch { self.error = errorText(error) } }
}

private struct StoryCard: View {
    let story: PublicStory
    let mine: Bool
    var onDelete: () -> Void
    @Environment(\.palette) private var p
    @State private var open = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(story.title).font(.tako(.headline, weight: .bold))
                    Text([story.pseudo, story.substance, String(story.date.prefix(10))].filter { !$0.isEmpty }.joined(separator: " · ")).font(.tako(.caption)).foregroundStyle(p.secondary)
                }
                Spacer()
                Menu {
                    if mine { Button(role: .destructive, action: onDelete) { Label(T("common.delete"), systemImage: "trash") } }
                    Button { CommunityStore.shared.hide(story, author: false) } label: { Label(TL("Masquer ce récit", "Hide this story"), systemImage: "eye.slash") }
                    if !mine { Button { CommunityStore.shared.hide(story, author: true) } label: { Label(TL("Masquer cet auteur", "Hide this author"), systemImage: "person.slash") } }
                } label: { Image(systemName: "ellipsis").frame(width: 36, height: 30).contentShape(Rectangle()) }
                .accessibilityLabel(TL("Options du récit", "Story options"))
            }
            Text(story.text).font(.tako(.body)).lineLimit(open ? nil : 6).frame(maxWidth: .infinity, alignment: .leading)
            if story.text.count > 260 {
                Button(open ? TL("Réduire", "Less") : TL("Lire la suite", "Read more")) { open.toggle() }.font(.tako(.footnote, weight: .bold)).foregroundStyle(p.accent)
            }
        }
        .padding(16).glassRow()
    }
}

struct StoryEditor: View {
    @ObservedObject private var store = CommunityStore.shared
    @EnvironmentObject private var profile: ProfileStore
    @Environment(\.palette) private var p
    @Environment(\.dismiss) private var dismiss
    @State private var pseudo = ""
    @State private var title = ""
    @State private var substance = ""
    @State private var text = ""
    @State private var confirming = false
    @State private var error: String?

    private var ready: Bool { ![pseudo, title, text].contains { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty } }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if !store.isSignedIn { CommunityLoginCard() } else {
                        RiskBanner(kind: .caution, title: TL("Visible par tout le monde", "Visible to everyone"),
                                   message: TL("N’écris ni vrai nom, ni lieu précis, ni rien qui permette de reconnaître quelqu’un.", "Don’t include real names, exact places, or anything that could identify someone."))
                        TextField(TL("Pseudo affiché", "Displayed nickname"), text: $pseudo).takoField()
                        TextField(TL("Titre", "Title"), text: $title).takoField()
                        TextField(TL("Substance (facultatif)", "Substance (optional)"), text: $substance).takoField()
                        TextField(TL("Ton récit", "Your story"), text: $text, axis: .vertical).lineLimit(8...20).takoField()
                        Text("\(text.count) / 8000").font(.tako(.caption)).foregroundStyle(text.count > 8000 ? p.danger : p.secondary)
                        ErrorLine(text: error)
                        Button { confirming = true } label: { HStack { if store.busy { ProgressView() }; Text(TL("Publier", "Publish")) }.frame(maxWidth: .infinity) }
                            .buttonStyle(.glassProminent).disabled(!ready || store.busy || text.count > 8000)
                    }
                }
                .padding(16)
            }
            .scrollDismissesKeyboard(.interactively)
            .takoScreen()
            .navigationTitle(TL("Nouveau récit", "New story")).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(T("common.close")) { dismiss() } } }
            .confirmationDialog(TL("Publier ce récit pour tout le monde ?", "Publish this story for everyone?"), isPresented: $confirming, titleVisibility: .visible) {
                Button(TL("Publier", "Publish")) {
                    Task {
                        error = nil
                        do { try await store.publish(title: title, substance: substance, text: text, pseudo: pseudo, date: Date()); Haptics.success(); dismiss() }
                        catch { self.error = errorText(error) }
                    }
                }
            } message: { Text(TL("Tu pourras le supprimer depuis cet iPhone.", "You can delete it from this iPhone.")) }
        }
    }
}
