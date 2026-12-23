import PhotosUI
import SwiftUI
import UniformTypeIdentifiers
import UserNotifications

// MARK: - 51.9.1 : TakoApp — messagerie privée entre contacts (chiffrée de bout en bout)

/// Liste des discussions (façon messagerie : la plus récente en haut, aperçu, heure, non-lus).
struct MessagesHubView: View {
    @ObservedObject private var chat = ChatStore.shared
    @ObservedObject private var social = SocialStore.shared
    @ObservedObject private var community = CommunityStore.shared
    @EnvironmentObject private var router: Router
    @Environment(\.palette) private var p
    @State private var search = ""
    @State private var picking = false
    @State private var aiTurns: [ChatTurn] = []
    @State private var aiDate: Date?
    @State private var editingProfile = false
    @State private var showWallpapers = false

    private var people: [SocialPerson] {
        let all = chat.conversations(with: social.contacts.friends)
        let q = search.lowercased().trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return all }
        return all.filter {
            $0.display.lowercased().contains(q) || $0.name.lowercased().contains(q)
                || (chat.threads[$0.id] ?? []).contains { $0.text.lowercased().contains(q) }
        }
    }

    /// 51.9.2 : Tako AI, discussion épinglée en haut de TakoApp (visible même sans compte ni contact).
    private var showTakoAI: Bool {
        let q = search.lowercased().trimmingCharacters(in: .whitespaces)
        return q.isEmpty || "tako ai".contains(q) || aiTurns.contains { $0.content.lowercased().contains(q) }
    }

    private var hasContacts: Bool { community.isSignedIn && !social.contacts.friends.isEmpty }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header.padding(.horizontal, 16).padding(.bottom, 12)
                LazyVStack(spacing: 0) {
                    if showTakoAI {
                        NavigationLink(value: AppPage.chat) { takoAIRow }
                            .buttonStyle(.plain)
                    }
                    // 60.0 : le Salon, fil public de la communauté
                    if community.isSignedIn && search.isEmpty {
                        if showTakoAI { Divider().padding(.leading, 82) }
                        NavigationLink(value: AppPage.salon) { SalonRow() }
                            .buttonStyle(.plain)
                    }
                    if hasContacts {
                        ForEach(Array(people.enumerated()), id: \.element.id) { i, person in
                            if i > 0 || showTakoAI || (community.isSignedIn && search.isEmpty) { Divider().padding(.leading, 82) }
                            NavigationLink(value: AppPage.conversation(person.id)) { row(person) }
                                .buttonStyle(.plain)
                                .contextMenu {
                                    Button { CallCenter.shared.start(peer: person.id, video: false) } label: { Label(TL("Appel vocal", "Voice call"), systemImage: "phone.fill") }
                                    Button { CallCenter.shared.start(peer: person.id, video: true) } label: { Label(TL("Appel vidéo", "Video call"), systemImage: "video.fill") }
                                    Button { ContactShortcuts.togglePin(person.id) } label: {
                                        Label(ContactShortcuts.isPinned(person.id) ? TL("Retirer des raccourcis", "Remove from shortcuts") : TL("Ajouter aux raccourcis", "Add to shortcuts"), systemImage: "pin")
                                    }
                                    Button(role: .destructive) { chat.clear(peer: person.id) } label: {
                                        Label(TL("Effacer la discussion sur cet iPhone", "Clear chat on this iPhone"), systemImage: "trash")
                                    }
                                }
                        }
                    }
                }
                .glassCard(radius: 22)
                .padding(.horizontal, 12)
                if !community.isSignedIn {
                    emptyCard(TL("Connecte-toi pour écrire à tes contacts.", "Sign in to message your contacts."),
                              button: TL("Se connecter", "Sign in"), icon: "person.crop.circle") { router.open(.accountHub) }
                        .padding(.top, 14)
                } else if social.contacts.friends.isEmpty {
                    emptyCard(TL("Ajoute un contact pour commencer une discussion.", "Add a contact to start a chat."),
                              button: TL("Mes contacts", "My contacts"), icon: "person.crop.circle.badge.plus") { router.open(.contacts) }
                        .padding(.top, 14)
                } else {
                    Label(TL("Chiffrés de bout en bout avec des clés de 256 bits : ni TakoLogs ni le serveur ne peuvent lire tes messages.",
                             "End-to-end encrypted with 256-bit keys: neither TakoLogs nor the server can read your messages."), systemImage: "lock.fill")
                        .font(.tako(.caption2)).foregroundStyle(p.secondary)
                        .frame(maxWidth: .infinity).padding(.top, 14).padding(.horizontal, 24)
                        .multilineTextAlignment(.center)
                }
            }
            .padding(.top, 8).padding(.bottom, 100)
        }
        .takoScreen()
        .navigationTitle(ChatStore.appName)
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $search, prompt: TL("Rechercher", "Search"))
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button { router.open(.contacts) } label: { Image(systemName: "person.2") }
                    .accessibilityLabel(TL("Mes contacts", "My contacts"))
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button { showWallpapers = true } label: { Image(systemName: "photo.artframe") }
                    .accessibilityLabel(TL("Fond des discussions", "Chat wallpaper"))
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button { picking = true } label: { Image(systemName: "square.and.pencil") }
                    .accessibilityLabel(TL("Nouvelle discussion", "New chat"))
                    .disabled(social.contacts.friends.isEmpty)
            }
        }
        .sheet(isPresented: $picking) { newChatSheet }
        .sheet(isPresented: $editingProfile) { TakoAppProfileSheet() }
        .sheet(isPresented: $showWallpapers) { ChatWallpaperPicker(peer: nil, peerName: nil) }
        #if DEBUG
        .onAppear { if ProcessInfo.processInfo.arguments.contains("-tlProfileSheet") { editingProfile = true } }
        #endif
        .onAppear {
            aiTurns = ChatView.loadHistory()
            aiDate = UserDefaults.standard.object(forKey: ChatView.lastActivityKey) as? Date
        }
        .task {
            await askNotificationsOnce()
            await social.refresh(); await chat.refresh()
        }
        .onChange(of: router.tab) { _, tab in if tab == .chat { Task { await askNotificationsOnce() } } }
        .refreshable { await social.refresh(); await chat.refresh() }
    }

    /// Demande l'autorisation des notifications à la première visite de TakoApp, pour être prévenu des messages.
    private func askNotificationsOnce() async {
        // La TabView charge les onglets d'avance : on ne demande que si TakoApp est vraiment à l'écran.
        guard router.tab == .chat else { return }
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-tlProfileSheet") { return }
        #endif
        let center = UNUserNotificationCenter.current()
        guard await center.notificationSettings().authorizationStatus == .notDetermined else { return }
        _ = try? await center.requestAuthorization(options: [.alert, .sound, .badge])
    }

    private var takoAIRow: some View {
        let last = aiTurns.last
        let preview: String = {
            guard let last else { return TL("Pose-moi tes questions, je réponds 24 h/24.", "Ask me anything, any time.") }
            let text = String(ChatView.markdown(last.content).characters).replacingOccurrences(of: "\n", with: " ")
            return last.role == "user" ? TL("Toi : ", "You: ") + text : text
        }()
        return HStack(spacing: 12) {
            TakoAIAvatar(size: 54)
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text("Tako AI").font(.tako(.headline)).lineLimit(1)
                    Image(systemName: "checkmark.seal.fill").font(.system(size: 12)).foregroundStyle(p.accent)
                    Spacer()
                    if let aiDate { Text(ChatDates.short(aiDate)).font(.tako(.caption2)).foregroundStyle(p.secondary) }
                }
                HStack(spacing: 4) {
                    Text(preview).font(.tako(.subheadline)).foregroundStyle(p.secondary).lineLimit(1)
                    Spacer()
                    Image(systemName: "pin.fill").font(.system(size: 11)).foregroundStyle(p.secondary)
                        .accessibilityLabel(TL("Épinglée", "Pinned"))
                }
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .contentShape(Rectangle())
    }

    private var header: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle().fill(LinearGradient(colors: [p.accent, p.accent.opacity(0.6)], startPoint: .topLeading, endPoint: .bottomTrailing))
                Image("TabTakoApp").renderingMode(.template).resizable().scaledToFit().frame(width: 26, height: 26)
                    .foregroundStyle(ChatInk.on(p.accent, dark: false))
            }
            .frame(width: 44, height: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(ChatStore.appName).font(.tako(.title2, weight: .bold))
                Text(TL("Tes discussions privées et Tako AI", "Your private chats and Tako AI")).font(.tako(.caption)).foregroundStyle(p.secondary)
            }
            Spacer()
            // 51.9.4 : sa propre photo ; la toucher ouvre « Mon profil » (photo, prénom, pseudo, alertes).
            Button { editingProfile = true } label: {
                AvatarView(size: 46)
                    .overlay(alignment: .bottomTrailing) {
                        Image(systemName: "pencil").font(.system(size: 9, weight: .heavy)).foregroundStyle(.white)
                            .frame(width: 19, height: 19)
                            .background(Circle().fill(p.accent))
                            .overlay(Circle().stroke(.white, lineWidth: 1.5))
                            .offset(x: 3, y: 3)
                    }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(TL("Modifier mon profil", "Edit my profile"))
        }
    }

    private func emptyCard(_ text: String, button: String, icon: String, action: @escaping () -> Void) -> some View {
        VStack(spacing: 14) {
            Image(systemName: "lock.bubble").font(.system(size: 44)).foregroundStyle(p.accent)
            Text(text).font(.tako(.subheadline)).multilineTextAlignment(.center)
            Button(action: action) { Label(button, systemImage: icon) }
                .buttonStyle(.glassProminent).tint(p.accent)
        }
        .frame(maxWidth: .infinity).padding(24).glassCard(radius: 22).padding(.horizontal, 16)
    }

    private func row(_ person: SocialPerson) -> some View {
        let last = chat.threads[person.id]?.last
        let n = chat.unread[person.id] ?? 0
        return HStack(spacing: 12) {
            ContactAvatar(person: person, size: 54)
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline) {
                    Text(person.display).font(.tako(.headline)).lineLimit(1)
                    Spacer()
                    if let last {
                        Text(ChatDates.short(last.date)).font(.tako(.caption2, weight: n > 0 ? .bold : .regular))
                            .foregroundStyle(n > 0 ? p.accent : p.secondary)
                    }
                }
                HStack(spacing: 4) {
                    if let last, last.sender == chat.me { ReadTicks(read: last.readAt != nil, color: p.secondary) }
                    Text(last?.preview ?? TL("Touchez pour écrire", "Tap to write"))
                        .font(.tako(.subheadline)).foregroundStyle(p.secondary).lineLimit(1)
                    Spacer()
                    if n > 0 {
                        Text("\(n)").font(.tako(.caption2, weight: .bold)).foregroundStyle(ChatInk.on(p.accent, dark: false))
                            .frame(minWidth: 20, minHeight: 20).padding(.horizontal, 4)
                            .background(Capsule().fill(p.accent))
                    }
                }
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .contentShape(Rectangle())
    }

    private var newChatSheet: some View {
        NavigationStack {
            List(social.contacts.friends) { person in
                Button {
                    picking = false
                    router.chatPath.append(AppPage.conversation(person.id))
                } label: {
                    HStack(spacing: 12) {
                        ContactAvatar(person: person, size: 40)
                        Text(person.display).font(.tako(.subheadline, weight: .bold)).foregroundStyle(p.foreground)
                    }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .navigationTitle(TL("Nouvelle discussion", "New chat"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(T("common.cancel")) { picking = false } } }
        }
        .presentationDetents([.medium, .large])
    }
}

/// Avatar de Tako AI : la courbe TakoLogs sur un rond à l'accent du thème, avec une étincelle.
struct TakoAIAvatar: View {
    var size: CGFloat
    @Environment(\.palette) private var p
    var body: some View {
        ZStack {
            Circle().fill(LinearGradient(colors: [p.accent, p.accent.opacity(0.55)], startPoint: .topLeading, endPoint: .bottomTrailing))
            TakoLogoGlyph(size: size * 0.5).foregroundStyle(ChatInk.on(p.accent, dark: false))
        }
        .frame(width: size, height: size)
        .overlay(alignment: .bottomTrailing) {
            Image(systemName: "sparkles").font(.system(size: max(8, size * 0.2), weight: .bold)).foregroundStyle(p.accent)
                .padding(max(2, size * 0.05))
                .background(Circle().fill(p.background))
                .offset(x: size * 0.04, y: size * 0.04)
        }
        .accessibilityHidden(true)
    }
}

// MARK: Dates

enum ChatDates {
    /// Heure si aujourd'hui, « Hier », jour de la semaine (7 jours), sinon date courte.
    static func short(_ d: Date) -> String {
        let cal = Calendar.current
        if cal.isDateInToday(d) { return L10n.shared.timeString(d) }
        if cal.isDateInYesterday(d) { return TL("Hier", "Yesterday") }
        if let days = cal.dateComponents([.day], from: cal.startOfDay(for: d), to: cal.startOfDay(for: Date())).day, days < 7 {
            return d.formatted(.dateTime.weekday(.wide)).capitalized
        }
        return d.formatted(.dateTime.day().month(.twoDigits).year(.twoDigits))
    }

    /// Séparateur de jour dans une discussion.
    static func day(_ d: Date) -> String {
        let cal = Calendar.current
        if cal.isDateInToday(d) { return TL("Aujourd'hui", "Today") }
        if cal.isDateInYesterday(d) { return TL("Hier", "Yesterday") }
        return d.formatted(.dateTime.weekday(.wide).day().month(.wide)).capitalized
    }
}

/// Coches d'envoi : une coche = envoyé, deux coches à l'accent = lu.
struct ReadTicks: View {
    var read: Bool
    var color: Color
    var readColor: Color = Color(hex: "#53BDEB")
    var body: some View {
        ZStack(alignment: .leading) {
            Image(systemName: "checkmark")
            if read { Image(systemName: "checkmark").offset(x: 5) }
        }
        .font(.system(size: 10, weight: .bold))
        .foregroundStyle(read ? readColor : color)
        .frame(width: read ? 17 : 12, alignment: .leading)
        .accessibilityLabel(read ? TL("Lu", "Read") : TL("Envoyé", "Sent"))
    }
}

// MARK: Discussion

struct ConversationView: View {
    let userId: String
    @ObservedObject private var chat = ChatStore.shared
    @ObservedObject private var social = SocialStore.shared
    @EnvironmentObject private var router: Router
    @Environment(\.palette) private var p

    @State private var draft = ""
    @State private var photo: PhotosPickerItem?
    @State private var showPhotos = false
    @State private var pickingFile = false
    @State private var live: (code: String, title: String)?
    @State private var showInfo = false
    @State private var viewer: URL?
    @State private var reactionsFor: ChatMessage?
    @State private var poll: Task<Void, Never>?
    @FocusState private var typing: Bool
    // 60.0 : vocaux, sessions, fonds, appels
    @StateObject private var recorder = ChatVoiceRecorder()
    @State private var pickingSession = false
    @State private var showWallpaper = false
    @State private var openCard: SharedSessionCard?
    @ObservedObject private var walls = ChatWallpapers.shared
    @ObservedObject private var watch = SessionWatch.shared

    private var person: SocialPerson? { social.contacts.friends.first { $0.id == userId } }
    private var messages: [ChatMessage] { chat.threads[userId] ?? [] }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 4) {
                    encryptionNotice.padding(.bottom, 8)
                    ForEach(Array(messages.enumerated()), id: \.element.id) { i, m in
                        if i == 0 || !Calendar.current.isDate(messages[i - 1].date, inSameDayAs: m.date) {
                            daySeparator(m.date)
                        }
                        let grouped = i > 0 && messages[i - 1].sender == m.sender
                            && m.date.timeIntervalSince(messages[i - 1].date) < 120
                        bubble(m, tail: !grouped)
                            .padding(.top, grouped ? 0 : 4)
                            .id(m.id)
                    }
                    Color.clear.frame(height: 4).id("bottom")
                }
                .padding(.horizontal, 10).padding(.top, 8)
            }
            .scrollDismissesKeyboard(.interactively)
            .defaultScrollAnchor(.bottom)
            .scrollEdgeEffectStyle(.soft, for: .top)
            // 51.9.2 : fond du thème de l'utilisateur (dégradé, fond d'écran perso…) + petits motifs à l'accent,
            // sans aplat opaque : les bulles en verre se teintent de ce qu'il y a derrière.
            .background(ChatWallpaperView(peer: userId))
            .takoScreen()
            .safeAreaInset(edge: .top, spacing: 0) { if let live { liveBanner(live) } }
            .safeAreaInset(edge: .bottom, spacing: 0) { composer }
            .onChange(of: messages.last?.id) { _, _ in
                withAnimation(.easeOut(duration: 0.25)) { proxy.scrollTo("bottom", anchor: .bottom) }
            }
            .onChange(of: typing) { _, on in
                if on { DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { withAnimation { proxy.scrollTo("bottom", anchor: .bottom) } } }
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        // 60.0 : plus de bande en haut : la barre est transparente, le contact et les boutons flottent
        // dans des bulles Liquid Glass, et la discussion défile dessous (fondu doux du bord).
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Button { showInfo = true } label: {
                    HStack(spacing: 8) {
                        if let person { ContactAvatar(person: person, size: 30) }
                        VStack(alignment: .leading, spacing: 0) {
                            Text(person?.display ?? TL("Discussion", "Chat")).font(.tako(.subheadline, weight: .bold)).foregroundStyle(p.foreground).lineLimit(1)
                            Text(live != nil ? TL("en session", "in a session") : TL("chiffré de bout en bout", "end-to-end encrypted"))
                                .font(.tako(.caption2)).foregroundStyle(live != nil ? p.accent : p.secondary).lineLimit(1)
                        }
                    }
                    .padding(.leading, 4).padding(.trailing, 12).padding(.vertical, 4)
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .glassEffect(.regular.interactive(), in: Capsule())
                .accessibilityLabel((person?.display ?? TL("Discussion", "Chat")) + TL(", infos du contact", ", contact info"))
            }
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button { CallCenter.shared.start(peer: userId, video: true) } label: { Image(systemName: "video.fill") }
                    .accessibilityLabel(TL("Appel vidéo", "Video call"))
                Button { CallCenter.shared.start(peer: userId, video: false) } label: { Image(systemName: "phone.fill") }
                    .accessibilityLabel(TL("Appel vocal", "Voice call"))
                Menu {
                    if let live {
                        Button { router.open(.sharedSession(live.code)) } label: { Label(TL("Voir sa session", "See their session"), systemImage: "dot.radiowaves.left.and.right") }
                        Button { Task { await watch.toggle(code: live.code) } } label: {
                            Label(watch.isWatching(live.code) ? TL("Ne plus être prévenu de ses prises", "Stop dose alerts") : TL("Me prévenir de chaque prise", "Alert me on each dose"),
                                  systemImage: watch.isWatching(live.code) ? "bell.slash" : "bell.badge")
                        }
                    }
                    Button { pickingSession = true } label: { Label(TL("Partager une session", "Share a session"), systemImage: "waveform.path.ecg.rectangle") }
                    Button { showWallpaper = true } label: { Label(TL("Fond d'écran", "Wallpaper"), systemImage: "photo.artframe") }
                    Button { ContactShortcuts.togglePin(userId) } label: {
                        Label(ContactShortcuts.isPinned(userId) ? TL("Retirer des raccourcis", "Remove from shortcuts") : TL("Ajouter aux raccourcis", "Add to shortcuts"),
                              systemImage: ContactShortcuts.isPinned(userId) ? "pin.slash" : "pin")
                    }
                    Button { showInfo = true } label: { Label(TL("Infos et sécurité", "Info & security"), systemImage: "lock.shield") }
                    Button(role: .destructive) { chat.clear(peer: userId) } label: { Label(TL("Effacer la discussion", "Clear chat"), systemImage: "trash") }
                } label: { Image(systemName: "ellipsis") }
            }
        }
        .toolbar(.hidden, for: .tabBar)
        .sheet(isPresented: $pickingSession) { SessionPickerSheet(peer: userId) }
        .sheet(isPresented: $showWallpaper) { ChatWallpaperPicker(peer: userId, peerName: person?.display) }
        .sheet(item: $openCard) { SessionCardSheet(card: $0, from: person?.display ?? TL("ton contact", "your contact")) }
        .onChange(of: recorder.reachedLimit) { _, hit in if hit { finishVoice() } }
        .sheet(isPresented: $showInfo) { infoSheet }
        .sheet(item: $reactionsFor) { reactionSheet($0) }
        .fullScreenCover(item: Binding(get: { viewer.map(IdentifiedURL.init) }, set: { viewer = $0?.url })) { PhotoViewer(url: $0.url) }
        .photosPicker(isPresented: $showPhotos, selection: $photo, matching: .images)
        .fileImporter(isPresented: $pickingFile, allowedContentTypes: [.item]) { result in
            if case .success(let url) = result { Task { await chat.send(file: url, to: userId) } }
        }
        .onChange(of: photo) { _, item in
            guard let item else { return }
            Task {
                if let d = try? await item.loadTransferable(type: Data.self) { await chat.send(photo: d, to: userId) }
                photo = nil
            }
        }
        .task {
            await chat.refresh(with: userId, force: true)
            live = await chat.presence(userId)
        }
        .onAppear {
            // Relève toutes les 5 s tant que la discussion est ouverte.
            poll?.cancel()
            poll = Task { @MainActor in
                var tick = 0
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(5))
                    if Task.isCancelled { break }
                    await chat.refresh(with: userId)
                    tick += 1
                    if tick % 6 == 0 { live = await chat.presence(userId) }
                }
            }
        }
        .onAppear { router.inConversation = true; chat.didOpen(peer: userId) }
        .onDisappear { poll?.cancel(); poll = nil; router.inConversation = false; chat.didOpen(peer: nil) }
        .alert(TL("Message non envoyé", "Message not sent"), isPresented: Binding(get: { chat.lastError != nil }, set: { if !$0 { chat.lastError = nil } })) {
            Button("OK") { chat.lastError = nil }
        } message: { Text(chat.lastError ?? "") }
    }

    // MARK: Briques

    private var encryptionNotice: some View {
        Label {
            Text(TL("Les messages et les fichiers sont chiffrés de bout en bout. Personne en dehors de cette discussion, pas même TakoLogs, ne peut les lire.",
                    "Messages and files are end-to-end encrypted. No one outside this chat, not even TakoLogs, can read them."))
        } icon: {
            Image(systemName: "lock.fill").foregroundStyle(p.accent)
        }
        .font(.tako(.caption2)).multilineTextAlignment(.center)
        .foregroundStyle(p.foreground.opacity(0.8))
        .padding(.horizontal, 14).padding(.vertical, 10)
        .chatGlass(RoundedRectangle(cornerRadius: 16, style: .continuous), tint: p.accent.opacity(0.14))
        .padding(.horizontal, 28)
    }

    private func daySeparator(_ d: Date) -> some View {
        Text(ChatDates.day(d))
            .font(.tako(.caption2, weight: .bold)).foregroundStyle(p.foreground.opacity(0.75))
            .padding(.horizontal, 12).padding(.vertical, 6)
            .chatGlass(Capsule())
            .padding(.vertical, 8)
    }

    private func liveBanner(_ s: (code: String, title: String)) -> some View {
        Button { router.open(.sharedSession(s.code)) } label: {
            HStack(spacing: 10) {
                Circle().fill(p.accent).frame(width: 8, height: 8)
                Text(TL("Session en cours : ", "Live session: ") + (s.title.isEmpty ? s.code : s.title))
                    .font(.tako(.caption, weight: .bold)).foregroundStyle(p.foreground).lineLimit(1)
                Spacer(minLength: 4)
                Text(TL("Voir", "View")).font(.tako(.caption, weight: .bold)).foregroundStyle(p.accent)
            }
            .padding(.horizontal, 16).padding(.vertical, 10)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .chatGlass(Capsule(), tint: p.accent.opacity(0.18), interactive: true)
        .padding(.horizontal, 12).padding(.top, 4).padding(.bottom, 2)
    }

    private func bubble(_ m: ChatMessage, tail: Bool) -> some View {
        let mine = m.sender == chat.me
        // 51.9.2 : bulles en Liquid Glass. Les miennes sont teintées à l'accent du thème, celles du contact
        // prennent la teinte de verre du thème. L'encre suit la clarté de l'accent (texte sombre sur un jaune).
        let ink: Color = mine ? ChatInk.on(p.accent, dark: p.isDark) : p.foreground
        let darkInk = ChatInk.isDarkInk(on: p.accent, dark: p.isDark)
        let readTick = darkInk ? Color(hex: "#0A5E8C") : Color(hex: "#9BE1FF")
        let w = BubbleShape.tailWidth
        let summary = m.reactionSummary
        return HStack(alignment: .bottom, spacing: 0) {
            if mine { Spacer(minLength: 56) }
            VStack(alignment: .trailing, spacing: 3) {
                content(m, ink: ink)
                HStack(spacing: 4) {
                    Text(L10n.shared.timeString(m.date)).font(.system(size: 11)).foregroundStyle(ink.opacity(0.72))
                    if mine { ReadTicks(read: m.readAt != nil, color: ink.opacity(0.72), readColor: readTick) }
                }
            }
            .padding(.horizontal, m.isPhoto ? 4 : 11).padding(.top, m.isPhoto ? 4 : (m.isVoice || m.isSession ? 10 : 8)).padding(.bottom, 6)
            .padding(.leading, mine ? 0 : w).padding(.trailing, mine ? w : 0)
            .chatGlass(BubbleShape(mine: mine, tail: tail), tint: mine ? p.accent.opacity(p.isDark ? 0.85 : 0.8) : nil)
            // 51.9.2 : réactions sous la bulle, à cheval sur le bord, comme dans les messageries.
            .overlay(alignment: mine ? .bottomTrailing : .bottomLeading) {
                if !summary.isEmpty {
                    reactionChip(m, summary: summary).offset(x: mine ? -(w + 8) : (w + 8), y: 17)
                }
            }
            // Double-toucher = ❤️ (retoucher deux fois la retire).
            .onTapGesture(count: 2) { if !m.failed { Task { await chat.react("❤️", to: m, peer: userId) } } }
            .contextMenu {
                if !m.failed {
                    ControlGroup {
                        ForEach(ChatStore.quickReactions, id: \.self) { e in
                            Button { Task { await chat.react(e, to: m, peer: userId) } } label: {
                                Text(m.reactions?[chat.me] == e ? "\(e)✓" : e)
                            }
                        }
                    }
                    .controlGroupStyle(.palette)
                }
                if !m.isPhoto && !m.isFile && !m.isVoice && !m.isSession && !m.failed {
                    Button { UIPasteboard.general.string = m.text } label: { Label(TL("Copier", "Copy"), systemImage: "doc.on.doc") }
                }
                if let u = m.fileURL { ShareLink(item: u) { Label(TL("Partager", "Share"), systemImage: "square.and.arrow.up") } }
                Button(role: .destructive) { Task { await chat.delete(m, peer: userId) } } label: {
                    Label(mine ? TL("Supprimer pour tous", "Delete for everyone") : TL("Supprimer pour moi", "Delete for me"), systemImage: "trash")
                }
            }
            if !mine { Spacer(minLength: 56) }
        }
        .padding(.bottom, summary.isEmpty ? 0 : 18)
    }

    private func reactionChip(_ m: ChatMessage, summary: [(emoji: String, count: Int)]) -> some View {
        let total = summary.reduce(0) { $0 + $1.count }
        return Button { reactionsFor = m } label: {
            HStack(spacing: 1) {
                ForEach(Array(summary.prefix(3).enumerated()), id: \.offset) { _, r in Text(r.emoji).font(.system(size: 14)) }
                if total > 1 {
                    Text("\(total)").font(.tako(.caption2, weight: .bold)).foregroundStyle(p.foreground.opacity(0.8)).padding(.leading, 2)
                }
            }
            .padding(.horizontal, 7).padding(.vertical, 3)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .chatGlass(Capsule(), interactive: true)
        .accessibilityLabel(TL("Réactions : ", "Reactions: ") + summary.map { "\($0.emoji) \($0.count)" }.joined(separator: ", "))
    }

    /// Qui a réagi, et retrait de sa propre réaction.
    private func reactionSheet(_ m0: ChatMessage) -> some View {
        let m = messages.first { $0.id == m0.id } ?? m0
        let list = (m.reactions ?? [:]).sorted { a, _ in a.key == chat.me }
        return NavigationStack {
            List {
                ForEach(list, id: \.key) { entry in
                    let mineReaction = entry.key == chat.me
                    Button {
                        if mineReaction { Task { await chat.react(entry.value, to: m, peer: userId) }; reactionsFor = nil }
                    } label: {
                        HStack(spacing: 12) {
                            if !mineReaction, let person { ContactAvatar(person: person, size: 36) }
                            VStack(alignment: .leading, spacing: 2) {
                                Text(mineReaction ? TL("Toi", "You") : (person?.display ?? TL("Contact", "Contact")))
                                    .font(.tako(.subheadline, weight: .bold)).foregroundStyle(p.foreground)
                                if mineReaction {
                                    Text(TL("Touche pour retirer", "Tap to remove")).font(.tako(.caption)).foregroundStyle(p.secondary)
                                }
                            }
                            Spacer()
                            Text(entry.value).font(.system(size: 26))
                        }
                    }
                    .buttonStyle(.plain)
                    .listRowBackground(Color.clear)
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .navigationTitle(TL("Réactions", "Reactions"))
            .navigationBarTitleDisplayMode(.inline)
        }
        .presentationDetents([.height(240), .medium])
    }

    @ViewBuilder private func content(_ m: ChatMessage, ink: Color) -> some View {
        if m.isVoice, let u = m.fileURL {
            VoiceBubbleContent(url: u, seconds: m.voiceDuration, ink: ink)
        } else if m.isSession, let card = SharedSessionCard.decode(m.text) {
            Button { openCard = card } label: { SessionCardView(card: card, ink: ink) }
                .buttonStyle(.plain)
        } else if m.isPhoto, let u = m.fileURL, let img = UIImage(contentsOfFile: u.path) {
            Image(uiImage: img).resizable().scaledToFill()
                .frame(width: 230, height: min(300, 230 * img.size.height / max(1, img.size.width)))
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .onTapGesture { viewer = u }
        } else if m.isFile, let u = m.fileURL {
            ShareLink(item: u) {
                HStack(spacing: 10) {
                    Image(systemName: "doc.fill").font(.title2)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(m.name.isEmpty ? TL("Fichier", "File") : m.name).font(.tako(.footnote, weight: .bold)).lineLimit(2)
                        Text(ByteCountFormatter.string(fromByteCount: Int64((try? u.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0), countStyle: .file))
                            .font(.tako(.caption2)).opacity(0.75)
                    }
                }
                .foregroundStyle(ink)
                .padding(8)
                .background(RoundedRectangle(cornerRadius: 10).fill(ink.opacity(0.1)))
            }
        } else {
            Text(m.text)
                .font(.tako(.callout))
                .italic(m.failed)
                .foregroundStyle(m.failed ? ink.opacity(0.6) : ink)
                .textSelection(.enabled)
                .frame(minWidth: 40, alignment: .leading)
        }
    }

    /// 51.9.2 : barre de saisie flottante en Liquid Glass, sans fond : le bas de la discussion reste transparent
    /// et les messages défilent derrière.
    private var composer: some View {
        let empty = draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let sendInk = ChatInk.on(p.accent, dark: p.isDark)
        return GlassEffectContainer(spacing: 8) {
            if recorder.recording {
                VoiceRecordingBar(recorder: recorder, onCancel: { recorder.cancel() }, onSend: finishVoice)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            } else {
            HStack(alignment: .bottom, spacing: 8) {
                attachMenu
                HStack(alignment: .bottom, spacing: 2) {
                    TextField(TL("Message", "Message"), text: $draft, axis: .vertical)
                        .lineLimit(1...5)
                        .focused($typing)
                        .foregroundStyle(p.foreground)
                        .padding(.leading, 16).padding(.vertical, 11)
                    if empty {
                        Button { showPhotos = true } label: {
                            Image(systemName: "camera.fill").font(.system(size: 17)).foregroundStyle(p.foreground.opacity(0.7))
                                .frame(width: 42, height: 44).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(TL("Photo", "Photo"))
                    }
                }
                .padding(.trailing, empty ? 2 : 14)
                .frame(minHeight: 44)
                .chatGlass(RoundedRectangle(cornerRadius: 22, style: .continuous))
                if empty {
                    Button { Task { if !(await recorder.start()) { chat.lastError = TL("Autorise le micro pour TakoLogs dans Réglages pour envoyer un vocal.", "Allow the microphone for TakoLogs in Settings to send voice messages.") } } } label: {
                        Image(systemName: "mic.fill").font(.system(size: 18, weight: .semibold)).foregroundStyle(p.foreground)
                            .frame(width: 44, height: 44).contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .chatGlass(Circle(), interactive: true)
                    .accessibilityLabel(TL("Enregistrer un vocal", "Record a voice message"))
                    .transition(.scale.combined(with: .opacity))
                }
                if !empty {
                    Button {
                        let t = draft; draft = ""
                        Task { await chat.send(text: t, to: userId) }
                    } label: {
                        Group {
                            if chat.sending { ProgressView().tint(sendInk) } else {
                                Image(systemName: "paperplane.fill").font(.system(size: 16, weight: .semibold)).foregroundStyle(sendInk)
                            }
                        }
                        .frame(width: 44, height: 44).contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .chatGlass(Circle(), tint: p.accent.opacity(0.9), interactive: true)
                    .disabled(chat.sending)
                    .accessibilityLabel(TL("Envoyer", "Send"))
                    .transition(.scale.combined(with: .opacity))
                }
            }
            .animation(.spring(duration: 0.3), value: empty)
            }
        }
        .animation(.spring(duration: 0.3), value: recorder.recording)
        .tint(p.accent)
        .padding(.horizontal, 12).padding(.top, 6).padding(.bottom, 8)
    }

    private func finishVoice() {
        guard let r = recorder.stop() else { return }
        Task {
            await chat.send(voice: r.url, duration: r.seconds, to: userId)
            try? FileManager.default.removeItem(at: r.url)
        }
    }

    private var attachMenu: some View {
        Menu {
                Button { showPhotos = true } label: { Label(TL("Photos", "Photos"), systemImage: "photo.on.rectangle") }
                Button { pickingFile = true } label: { Label(TL("Document", "Document"), systemImage: "doc") }
                Button { pickingSession = true } label: { Label(TL("Une de mes sessions", "One of my sessions"), systemImage: "waveform.path.ecg.rectangle") }
                Button { Task { _ = await recorder.start() } } label: { Label(TL("Message vocal", "Voice message"), systemImage: "mic") }
                if let live {
                    Button { draft += (draft.isEmpty ? "" : " ") + TL("Je regarde ta session « \(live.title.isEmpty ? live.code : live.title) »", "Looking at your session “\(live.title.isEmpty ? live.code : live.title)”") } label: {
                        Label(TL("Parler de sa session", "Mention their session"), systemImage: "dot.radiowaves.left.and.right")
                    }
                }
            } label: {
                Image(systemName: "plus").font(.system(size: 19, weight: .semibold)).foregroundStyle(p.foreground)
                    .frame(width: 44, height: 44).contentShape(Circle())
            }
            .chatGlass(Circle(), interactive: true)
            .accessibilityLabel(TL("Joindre", "Attach"))
    }

    private var infoSheet: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    if let person {
                        ContactAvatar(person: person, size: 96)
                        Text(person.display).font(.tako(.title2, weight: .bold))
                        if !person.name.isEmpty, !person.username.isEmpty { Text(person.name).foregroundStyle(p.secondary) }
                        if !person.trophies.isEmpty {
                            HStack(spacing: 4) { ForEach(Array(TrophyBadges.list(person.trophies).prefix(8))) { Text($0.emoji) } }
                        }
                    }
                    if let live {
                        Button { showInfo = false; router.open(.sharedSession(live.code)) } label: {
                            Label(TL("Voir sa session en cours", "See their live session"), systemImage: "dot.radiowaves.left.and.right").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.glassProminent).tint(p.accent)
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        Label(TL("Chiffrement", "Encryption"), systemImage: "lock.shield").font(.tako(.headline)).foregroundStyle(p.accent)
                        Text(TL("Empreinte de ton contact", "Your contact's fingerprint")).font(.tako(.caption, weight: .bold)).foregroundStyle(p.secondary)
                        Text(chat.fingerprint(of: userId) ?? "—").font(.system(.callout, design: .monospaced))
                        Text(TL("Ton empreinte", "Your fingerprint")).font(.tako(.caption, weight: .bold)).foregroundStyle(p.secondary)
                        Text(ChatCrypto.fingerprint(ChatCrypto.myPublicKey)).font(.system(.callout, design: .monospaced))
                        Text(TL("Comparez ces empreintes de vive voix : si elles correspondent des deux côtés, personne ne s'est glissé entre vous.",
                                "Compare these fingerprints in person: if they match on both sides, nobody is in between."))
                            .font(.tako(.caption)).foregroundStyle(p.secondary)
                    }
                    .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 18)
                    // 51.9.2 : comment c'est chiffré, sans exagération.
                    VStack(alignment: .leading, spacing: 8) {
                        Label(TL("Comment c'est chiffré", "How it's encrypted"), systemImage: "key.fill").font(.tako(.headline)).foregroundStyle(p.accent)
                        Text(TL("Ton iPhone crée une clé privée qui reste dans son Trousseau et ne le quitte jamais. Avec la clé publique de ton contact, il calcule une clé de conversation de 256 bits (X25519 puis HKDF-SHA256) que vous êtes seuls à connaître. Chaque message, photo ou fichier, et le nom des fichiers, est chiffré et authentifié (ChaCha20-Poly1305) avant de partir.",
                                "Your iPhone creates a private key that stays in its Keychain and never leaves it. With your contact's public key, it computes a 256-bit conversation key (X25519 then HKDF-SHA256) that only the two of you know. Every message, photo or file, and file names, are encrypted and authenticated (ChaCha20-Poly1305) before leaving."))
                            .font(.tako(.caption)).fixedSize(horizontal: false, vertical: true)
                        Text(TL("Ce sont des algorithmes modernes et éprouvés, ceux des messageries chiffrées et du protocole TLS 1.3 qui protège le web. Le serveur ne voit que qui écrit à qui et quand.",
                                "These are modern, proven algorithms, the ones used by encrypted messengers and by TLS 1.3, which protects the web. The server only sees who writes to whom and when."))
                            .font(.tako(.caption)).foregroundStyle(p.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 18)
                    Text(TL("Les messages restent 60 jours au plus sur le serveur (chiffrés), et sont gardés sur cet iPhone. Pièces jointes : 600 Ko maximum. Réception à l'ouverture de l'app, toutes les 5 s dans une discussion ouverte, et en arrière-plan quand iOS le permet.",
                            "Messages stay at most 60 days on the server (encrypted) and are kept on this iPhone. Attachments: 600 KB max. Delivery when the app opens, every 5 s in an open chat, and in the background when iOS allows."))
                        .font(.tako(.caption)).foregroundStyle(p.secondary)
                }
                .padding(20)
            }
            .takoScreen()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(TL("OK", "OK")) { showInfo = false } } }
        }
        .presentationDetents([.medium, .large])
    }
}

/// Bulle avec petite pointe du côté de l'expéditeur.
/// 51.9.2 : la pointe est dessinée DANS le cadre (marge `tailWidth` du côté de la pointe) et fusionnée au corps,
/// pour que le Liquid Glass, qui se découpe sur la forme, ne la coupe pas.
struct BubbleShape: Shape {
    static let tailWidth: CGFloat = 6
    var mine: Bool
    var tail: Bool
    func path(in rect: CGRect) -> Path {
        let w = Self.tailWidth
        let r = CGRect(x: mine ? rect.minX : rect.minX + w, y: rect.minY, width: max(0, rect.width - w), height: rect.height)
        let body = Path(roundedRect: r, cornerRadius: min(18, r.height / 2), style: .continuous)
        guard tail else { return body }
        var t = Path()
        if mine {
            t.move(to: CGPoint(x: r.maxX - 12, y: r.maxY))
            t.addQuadCurve(to: CGPoint(x: r.maxX + w, y: r.maxY), control: CGPoint(x: r.maxX - 1, y: r.maxY))
            t.addQuadCurve(to: CGPoint(x: r.maxX, y: r.maxY - 14), control: CGPoint(x: r.maxX, y: r.maxY - 3))
            t.addLine(to: CGPoint(x: r.maxX - 12, y: r.maxY - 14))
        } else {
            t.move(to: CGPoint(x: r.minX + 12, y: r.maxY))
            t.addQuadCurve(to: CGPoint(x: r.minX - w, y: r.maxY), control: CGPoint(x: r.minX + 1, y: r.maxY))
            t.addQuadCurve(to: CGPoint(x: r.minX, y: r.maxY - 14), control: CGPoint(x: r.minX, y: r.maxY - 3))
            t.addLine(to: CGPoint(x: r.minX + 12, y: r.maxY - 14))
        }
        t.closeSubpath()
        return body.union(t)
    }
}

/// Encre lisible sur une surface teintée à l'accent (bulle à moi, bouton d'envoi, pastille de non-lus).
enum ChatInk {
    /// Texte sombre si l'accent est clair (jaune, citron, cyan…), blanc sinon.
    static func isDarkInk(on accent: Color, dark: Bool) -> Bool {
        // Sur un thème sombre le verre teinté laisse passer un peu de noir : il faut un accent plus clair
        // pour basculer en encre sombre.
        accent.chatLuminance > (dark ? 0.5 : 0.36)
    }
    static func on(_ accent: Color, dark: Bool) -> Color {
        isDarkInk(on: accent, dark: dark) ? Color.black.opacity(0.86) : .white
    }
}

extension Color {
    /// Luminance relative (0 = noir, 1 = blanc), selon la formule WCAG.
    var chatLuminance: Double {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        guard UIColor(self).getRed(&r, green: &g, blue: &b, alpha: &a) else { return 0.5 }
        func lin(_ c: CGFloat) -> Double {
            let v = min(1, max(0, Double(c)))
            return v <= 0.03928 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(b)
    }
}

/// 51.9.2 : matière de TakoApp. Liquid Glass teinté selon le thème, comme `glassCard`, mais sur n'importe
/// quelle forme (bulle, capsule, cercle). Le verre est gardé sur tous les thèmes (cuir, Aero, iOS…) ; seuls
/// Minimal (aplat lisible) et Skéomorphisme (iOS 6), conçus sans verre, et le mode « verre mat » gardent leur rendu.
private struct ChatGlass<S: Shape>: ViewModifier {
    @Environment(\.palette) private var p
    @EnvironmentObject private var theme: ThemeStore
    @ObservedObject private var settings = AppSettings.shared
    var shape: S
    var tint: Color?
    var interactive: Bool

    func body(content: Content) -> some View {
        if let surface = theme.fantasy?.surface, surface == .flat || surface == .skeuo {
            let flat = surface == .flat
            content
                .background(shape.fill(tint ?? Color.clear))
                .background(shape.fill(p.background))
                .overlay(shape.stroke(p.foreground.opacity(flat ? 0.9 : 0.18), lineWidth: flat ? 1.5 : 0.7).allowsHitTesting(false))
                .shadow(color: .black.opacity(flat ? 0 : 0.18), radius: 2, y: 1)
        } else if let surface = theme.fantasy?.surface, [.pixel, .wiki, .archive, .clear].contains(surface) {
            // 60.0 : bulles assorties aux nouvelles matières.
            let fill: Color = surface == .pixel ? .white : surface == .wiki ? (p.isDark ? Color(hex: "#1b1d2a") : .white)
                : surface == .archive ? Color(hex: "#1f1910") : .clear
            let line: Color = surface == .pixel ? .black : surface == .archive ? Color(hex: "#8a7046").opacity(0.7) : p.foreground.opacity(0.22)
            content
                .background(shape.fill((tint ?? .clear).opacity(surface == .clear ? 0.5 : 1)))
                .background(shape.fill(fill))
                .overlay(shape.stroke(line, lineWidth: surface == .pixel ? 1.6 : 0.7).allowsHitTesting(false))
        } else if settings.matteGlass {
            content
                .background(shape.fill((tint ?? p.glassTint.opacity(0.12))))
                .background(shape.fill(.ultraThinMaterial))
                .overlay(shape.stroke(Color.white.opacity(p.isDark ? 0.10 : 0.45), lineWidth: 0.6).allowsHitTesting(false))
        } else {
            let base: Glass = theme.settings.clearGlass ? .clear : .regular
            let glass = base.tint(tint ?? p.glassTint.opacity(theme.settings.glassTint))
            content.glassEffect(interactive ? glass.interactive() : glass, in: shape)
        }
    }
}

extension View {
    func chatGlass<S: Shape>(_ shape: S, tint: Color? = nil, interactive: Bool = false) -> some View {
        modifier(ChatGlass(shape: shape, tint: tint, interactive: interactive))
    }
}

/// Motifs discrets de discussion, teintés à l'accent, posés sur le fond du thème (aucun aplat opaque).
struct ChatWallpaper: View {
    var accent: Color
    var dark: Bool
    var body: some View {
        ZStack {
            Canvas { ctx, size in
                let symbols = ["drop", "leaf", "sparkle", "heart", "moon", "music.note", "star", "bubble.left"]
                var i = 0
                var y: CGFloat = 12
                while y < size.height {
                    var x: CGFloat = (Int(y / 54) % 2 == 0) ? 14 : 40
                    while x < size.width {
                        if let s = ctx.resolveSymbol(id: i % symbols.count) {
                            ctx.draw(s, at: CGPoint(x: x, y: y))
                        }
                        i += 1; x += 54
                    }
                    y += 54
                }
            } symbols: {
                ForEach(0..<8, id: \.self) { i in
                    Image(systemName: ["drop", "leaf", "sparkle", "heart", "moon", "music.note", "star", "bubble.left"][i])
                        .font(.system(size: 14)).foregroundStyle(accent.opacity(dark ? 0.10 : 0.13)).tag(i)
                }
            }
        }
        .ignoresSafeArea()
    }
}

struct IdentifiedURL: Identifiable { let url: URL; var id: String { url.path } }

/// Photo en plein écran (pincer pour zoomer, glisser vers le bas pour fermer).
struct PhotoViewer: View {
    let url: URL
    @Environment(\.dismiss) private var dismiss
    @State private var zoom: CGFloat = 1
    @State private var drag: CGSize = .zero

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea().opacity(1 - min(0.6, abs(drag.height) / 400))
            if let img = UIImage(contentsOfFile: url.path) {
                Image(uiImage: img).resizable().scaledToFit()
                    .scaleEffect(zoom)
                    .offset(drag)
                    .gesture(MagnifyGesture().onChanged { zoom = max(1, $0.magnification) }.onEnded { _ in withAnimation { zoom = max(1, min(zoom, 4)) } })
                    .simultaneousGesture(DragGesture().onChanged { if zoom == 1 { drag = $0.translation } }
                        .onEnded { v in if abs(v.translation.height) > 140 { dismiss() } else { withAnimation { drag = .zero } } })
                    .onTapGesture(count: 2) { withAnimation { zoom = zoom > 1 ? 1 : 2.5 } }
            }
            VStack {
                GlassEffectContainer {
                    HStack {
                        Button { dismiss() } label: { Image(systemName: "xmark").font(.title3.bold()).frame(width: 30, height: 30) }
                            .buttonStyle(.glass).buttonBorderShape(.circle)
                        Spacer()
                        ShareLink(item: url) { Image(systemName: "square.and.arrow.up").font(.title3.bold()).frame(width: 30, height: 30) }
                            .buttonStyle(.glass).buttonBorderShape(.circle)
                    }
                }
                .tint(.white)
                Spacer()
            }
            .padding(.horizontal, 8)
        }
        .statusBarHidden()
    }
}
