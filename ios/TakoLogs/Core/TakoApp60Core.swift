import SwiftUI
import UIKit
import UserNotifications
import WidgetKit

// MARK: - 60.0 : alertes des sessions suivies

/// Sessions partagées suivies : une notification à chaque nouvelle prise d'un autre membre.
/// Le serveur envoie aussi une alerte web (TakoApp) quand l'app est fermée ; ici, la relève de l'app ouverte.
@MainActor
final class SessionWatch: ObservableObject {
    static let shared = SessionWatch()
    @Published private(set) var codes: Set<String>
    private var seen: [String: [String]]
    private var loop: Task<Void, Never>?
    private let codesKey = "takologs-watch-codes", seenKey = "takologs-watch-seen"

    private init() {
        codes = Set(UserDefaults.standard.stringArray(forKey: codesKey) ?? [])
        seen = (UserDefaults.standard.dictionary(forKey: seenKey) as? [String: [String]]) ?? [:]
    }

    func isWatching(_ code: String) -> Bool { codes.contains(code.uppercased()) }

    private func persist() {
        UserDefaults.standard.set(Array(codes), forKey: codesKey)
        UserDefaults.standard.set(seen, forKey: seenKey)
    }

    func toggle(code raw: String) async {
        let code = raw.uppercased()
        let on = !codes.contains(code)
        struct R: Decodable {}
        do {
            _ = try await CommunityStore.shared.socialCall("/cms-api/shared/watch", "POST", body: ["code": code, "on": on], as: SocialAck.self)
        } catch {
            ChatStore.shared.lastError = TL("Impossible de suivre cette session pour l'instant.", "Can't follow this session right now.")
            return
        }
        if on {
            codes.insert(code)
            _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])
            await prime(code)
        } else {
            codes.remove(code); seen[code] = nil
        }
        persist()
        Haptics.success()
    }

    /// Les prises déjà là ne sonnent pas : seules les suivantes déclenchent une alerte.
    private func prime(_ code: String) async {
        guard let d = try? await CommunityStore.shared.detail(code) else { return }
        seen[code] = d.doses.map(Self.key)
    }

    private static func key(_ d: SharedDose) -> String { "\(d.userId)|\(d.name.lowercased())|\(Int(d.time.timeIntervalSince1970))" }

    func sync() async {
        struct R: Decodable { var codes: [String]? }
        guard CommunityStore.shared.isSignedIn,
              let r = try? await CommunityStore.shared.socialCall("/cms-api/shared/watching", as: R.self), let list = r.codes else { return }
        let fresh = Set(list.map { $0.uppercased() })
        for c in fresh.subtracting(codes) { await prime(c) }
        codes = fresh
        persist()
    }

    func start() {
        loop?.cancel()
        loop = Task { @MainActor in
            await sync()
            while !Task.isCancelled {
                await check()
                try? await Task.sleep(for: .seconds(30))
            }
        }
    }

    func stop() { loop?.cancel(); loop = nil }

    func check() async {
        guard CommunityStore.shared.isSignedIn, !codes.isEmpty else { return }
        let me = CommunityStore.shared.user?.id ?? ""
        for code in codes {
            guard let d = try? await CommunityStore.shared.detail(code) else { continue }
            var known = Set(seen[code] ?? [])
            let fresh = d.doses.filter { !known.contains(Self.key($0)) }
            for dose in fresh { known.insert(Self.key(dose)) }
            seen[code] = Array(known)
            if !d.active { codes.remove(code) }
            let recent = fresh.filter { $0.userId != me && Date().timeIntervalSince($0.time) < 3 * 3600 }
            if let last = recent.last {
                let who = d.members.first { $0.id == last.userId }?.pseudo ?? TL("Un membre", "A member")
                await notify(code: code, title: d.title, who: who, what: last.name, more: recent.count - 1)
            }
        }
        persist()
    }

    private func notify(code: String, title: String, who: String, what: String, more: Int) async {
        let center = UNUserNotificationCenter.current()
        let s = await center.notificationSettings()
        guard s.authorizationStatus == .authorized || s.authorizationStatus == .provisional else { return }
        let c = UNMutableNotificationContent()
        if AppLock.shared.prefs.hideNotificationContent {
            c.title = "TakoLogs"
            c.body = TL("Nouvelle prise dans une session suivie", "New dose in a followed session")
        } else {
            c.title = title.isEmpty ? TL("Session partagée", "Shared session") : title
            c.body = TL("\(who) a ajouté \(what)", "\(who) added \(what)") + (more > 0 ? TL(" (+\(more))", " (+\(more))") : "")
        }
        c.sound = .default
        c.threadIdentifier = "takoshare-\(code)"
        c.userInfo["link"] = "takologs://shared?code=\(code)"
        try? await center.add(UNNotificationRequest(identifier: "takoshare-\(code)-\(Int(Date().timeIntervalSince1970))", content: c, trigger: nil))
    }
}

// MARK: - 60.0 : raccourcis vers les contacts

/// Contacts épinglés (accueil, appui long sur l'icône, widget), sinon les plus fréquents.
@MainActor
enum ContactShortcuts {
    private static let key = "takologs-pinned-contacts"
    static var pinned: [String] { UserDefaults.standard.stringArray(forKey: key) ?? [] }
    static func isPinned(_ id: String) -> Bool { pinned.contains(id) }

    static func togglePin(_ id: String) {
        var list = pinned
        if let i = list.firstIndex(of: id) { list.remove(at: i) } else { list.insert(id, at: 0) }
        UserDefaults.standard.set(Array(list.prefix(8)), forKey: key)
        Haptics.success()
        refresh()
        NotificationCenter.default.post(name: .takoContactShortcutsChanged, object: nil)
    }

    /// Contacts à montrer : épinglés d'abord, puis suggestions (discussions récentes).
    static func top(_ n: Int) -> [SocialPerson] {
        let friends = SocialStore.shared.contacts.friends
        return Array(ContactSuggestions.ranked(friends).prefix(n))
    }

    /// Met à jour l'appui long sur l'icône et le widget.
    static func refresh() {
        let people = top(4)
        // Appui long sur l'icône : 2 actions déclarées + 2 contacts (iOS en montre 4).
        // Sans contact, les places libres reprennent « Créer une session » puis « Note de session ».
        var items: [UIApplicationShortcutItem] = people.prefix(2).map { p in
            UIApplicationShortcutItem(type: "com.takohelp.takologs.contact", localizedTitle: p.display,
                                      localizedSubtitle: TL("Message TakoApp", "TakoApp message"),
                                      icon: UIApplicationShortcutIcon(systemImageName: "bubble.left.and.text.bubble.right.fill"),
                                      userInfo: ["user": p.id as NSString])
        }
        let fillers: [(String, String, String)] = [
            ("com.takohelp.takologs.newsession", TL("Créer une session", "New session"), "square.and.pencil"),
            ("com.takohelp.takologs.note", TL("Note de session", "Session note"), "note.text.badge.plus"),
        ]
        for f in fillers where items.count < 2 {
            items.append(UIApplicationShortcutItem(type: f.0, localizedTitle: f.1, localizedSubtitle: nil,
                                                   icon: UIApplicationShortcutIcon(systemImageName: f.2), userInfo: nil))
        }
        UIApplication.shared.shortcutItems = items
        // Widget « Contacts »
        let list = people.map { p -> WidgetContact in
            let letter = String((p.username.isEmpty ? p.name : p.username).prefix(1)).uppercased()
            var hasPhoto = false
            if p.photoAt > 0, let img = ContactPhotoCache.shared.cached(p.id, p.photoAt), let u = ContactsShare.photoURL(p.id) {
                let size = CGSize(width: 120, height: 120)
                let fmt = UIGraphicsImageRendererFormat(); fmt.scale = 1
                let small = UIGraphicsImageRenderer(size: size, format: fmt).image { _ in
                    let s = img.size, r = max(size.width / s.width, size.height / s.height)
                    let w = s.width * r, h = s.height * r
                    img.draw(in: CGRect(x: (size.width - w) / 2, y: (size.height - h) / 2, width: w, height: h))
                }
                if let d = small.jpegData(compressionQuality: 0.8) { try? d.write(to: u, options: .atomic); hasPhoto = true }
            }
            return WidgetContact(id: p.id, display: p.display, initial: letter.isEmpty ? "🐙" : letter,
                                 hue: Double(abs(stableHash(p.id)) % 360) / 360, hasPhoto: hasPhoto)
        }
        if list != ContactsShare.load() {
            ContactsShare.save(list)
            WidgetCenter.shared.reloadTimelines(ofKind: "TakoContactsWidget")
        }
    }

    static func stableHash(_ s: String) -> Int {
        var h = 5381
        for b in s.utf8 { h = ((h << 5) &+ h) &+ Int(b) }
        return h
    }
}

extension Notification.Name {
    static let takoContactShortcutsChanged = Notification.Name("takoContactShortcutsChanged")
}

/// Bloc d'accueil : contacts en un geste (message, appel vocal ou vidéo à l'appui long).
struct HomeContactsBlock: View {
    @ObservedObject private var social = SocialStore.shared
    @ObservedObject private var community = CommunityStore.shared
    @EnvironmentObject private var router: Router
    @Environment(\.palette) private var p
    @State private var tick = 0

    var body: some View {
        let people = ContactShortcuts.top(6)
        if community.isSignedIn && !people.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label(TL("Contacts", "Contacts"), systemImage: "bubble.left.and.text.bubble.right.fill")
                        .font(.tako(.headline)).foregroundStyle(p.accent)
                    Spacer()
                    Button { router.open(.messages) } label: { Text(TL("TakoApp", "TakoApp")).font(.tako(.caption, weight: .bold)) }
                        .buttonStyle(.plain).foregroundStyle(p.secondary)
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 14) {
                        ForEach(people) { person in
                            Button { open(person) } label: {
                                VStack(spacing: 6) {
                                    ZStack(alignment: .topTrailing) {
                                        ContactAvatar(person: person, size: 54)
                                        if let n = ChatStore.shared.unread[person.id], n > 0 {
                                            Text("\(min(n, 99))").font(.system(size: 11, weight: .bold)).foregroundStyle(.white)
                                                .padding(.horizontal, 5).padding(.vertical, 1).background(Capsule().fill(.red)).offset(x: 4, y: -2)
                                        } else if ContactShortcuts.isPinned(person.id) {
                                            Image(systemName: "pin.fill").font(.system(size: 9, weight: .bold)).foregroundStyle(.white)
                                                .padding(4).background(Circle().fill(p.accent)).offset(x: 3, y: -2)
                                        }
                                    }
                                    Text(person.display).font(.tako(.caption2, weight: .semibold)).foregroundStyle(p.foreground).lineLimit(1).frame(width: 64)
                                }
                            }
                            .buttonStyle(.plain)
                            .contextMenu {
                                Button { open(person) } label: { Label(TL("Message", "Message"), systemImage: "bubble.left.fill") }
                                Button { CallCenter.shared.start(peer: person.id, video: false) } label: { Label(TL("Appel vocal", "Voice call"), systemImage: "phone.fill") }
                                Button { CallCenter.shared.start(peer: person.id, video: true) } label: { Label(TL("Appel vidéo", "Video call"), systemImage: "video.fill") }
                                Button { ContactShortcuts.togglePin(person.id); tick += 1 } label: {
                                    Label(ContactShortcuts.isPinned(person.id) ? TL("Désépingler", "Unpin") : TL("Épingler", "Pin"), systemImage: ContactShortcuts.isPinned(person.id) ? "pin.slash" : "pin")
                                }
                            }
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
            .padding(16)
            .glassCard(radius: 22)
            .id(tick)
            .onReceive(NotificationCenter.default.publisher(for: .takoContactShortcutsChanged)) { _ in tick += 1 }
            .task { ContactShortcuts.refresh() }
        }
    }

    private func open(_ person: SocialPerson) {
        router.tab = .chat
        router.chatPath = NavigationPath()
        router.chatPath.append(AppPage.conversation(person.id))
    }
}
