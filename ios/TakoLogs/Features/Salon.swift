import PhotosUI
import SwiftUI
import UIKit

// MARK: - 60.0 : Salon, le fil public de TakoApp
//
// Tous les membres avec un pseudo peuvent publier : texte, photo, session (sans doses par défaut),
// temps fort (une note de session) ou trophée. Les publications sont publiques : rien n'y est chiffré.
// Modération : signalement (masquée automatiquement après 3 signalements), blocage local d'un auteur,
// suppression par l'auteur ou l'équipe.

struct SalonPost: Decodable, Identifiable, Hashable {
    var id: Int
    var author: SocialPerson
    var kind: String
    var text: String
    var payload: String
    var date: Date
    var hidden: Bool
    var reports: Int
    var likes: Int
    var liked: Bool
    var hasPhoto: Bool
    var mine: Bool
    enum K: String, CodingKey { case id, author, kind, text, payload, created_at, hidden, reports, likes, liked, has_photo, mine }
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: K.self)
        func s(_ k: K) -> String {
            if let v = try? c.decode(String.self, forKey: k) { return v }
            if let v = try? c.decode(Int.self, forKey: k) { return String(v) }
            if let v = try? c.decode(Double.self, forKey: k) { return String(v) }
            return ""
        }
        id = (try? c.decode(Int.self, forKey: .id)) ?? Int(s(.id)) ?? 0
        author = try c.decode(SocialPerson.self, forKey: .author)
        kind = s(.kind); text = s(.text); payload = s(.payload)
        date = Date(timeIntervalSince1970: Double(s(.created_at)) ?? 0)
        hidden = (try? c.decode(Bool.self, forKey: .hidden)) ?? false
        reports = (try? c.decode(Int.self, forKey: .reports)) ?? 0
        likes = (try? c.decode(Int.self, forKey: .likes)) ?? 0
        liked = (try? c.decode(Bool.self, forKey: .liked)) ?? false
        hasPhoto = (try? c.decode(Bool.self, forKey: .has_photo)) ?? false
        mine = (try? c.decode(Bool.self, forKey: .mine)) ?? false
    }
    var card: SharedSessionCard? { kind == "session" ? SharedSessionCard.decode(payload) : nil }
    var trophy: Trophy? { kind == "trophy" ? Trophies.all.first { $0.id == payload } : nil }
}

@MainActor
final class SalonStore: ObservableObject {
    static let shared = SalonStore()
    @Published private(set) var posts: [SalonPost] = []
    @Published private(set) var admin = false
    @Published private(set) var loading = false
    @Published private(set) var reachedEnd = false
    @Published var error: String?
    @Published private(set) var blocked: Set<String>
    @Published var rulesAccepted: Bool { didSet { UserDefaults.standard.set(rulesAccepted, forKey: "takologs-salon-rules") } }
    private var photos: [Int: UIImage] = [:]
    private var avatars: [String: UIImage] = [:]
    private var avatarMiss = Set<String>()

    private init() {
        blocked = Set(UserDefaults.standard.stringArray(forKey: "takologs-salon-blocked") ?? [])
        rulesAccepted = UserDefaults.standard.bool(forKey: "takologs-salon-rules")
    }

    private struct Feed: Decodable { var posts: [SalonPost]?; var admin: Bool? }
    private struct Likes: Decodable { var likes: Int? }

    func load(mode: String = "", more: Bool = false) async {
        guard CommunityStore.shared.isSignedIn, !loading else { return }
        loading = true; defer { loading = false }
        let before = more ? (posts.last?.id ?? 0) : 0
        do {
            let f = try await CommunityStore.shared.socialCall("/cms-api/social/salon/feed?limit=25&before=\(before)&mode=\(mode)", as: Feed.self)
            let list = f.posts ?? []
            posts = more ? posts + list.filter { n in !posts.contains { $0.id == n.id } } : list
            reachedEnd = list.count < 25
            admin = f.admin ?? false
            error = nil
        } catch {
            self.error = TL("Le Salon ne répond pas. Réessaie dans un instant.", "The Salon isn't responding. Try again shortly.")
        }
    }

    var visible: [SalonPost] { posts.filter { !blocked.contains($0.author.id) } }

    func post(kind: String, text: String, payload: String = "", photo: Data? = nil) async -> Bool {
        var body: [String: Any] = ["kind": kind, "text": text, "payload": payload]
        if let photo { body["photo"] = photo.base64EncodedString() }
        do {
            _ = try await CommunityStore.shared.socialCall("/cms-api/social/salon/post", "POST", body: body, as: SocialAck.self)
            Haptics.success()
            await load()
            return true
        } catch {
            let m = String(describing: error)
            self.error = m.contains("pseudo") ? TL("Choisis d'abord un pseudo dans ton profil TakoApp.", "Pick a username in your TakoApp profile first.")
                : m.contains("trop") ? TL("Tu as beaucoup publié : réessaie dans une heure.", "You've posted a lot: try again in an hour.")
                : TL("La publication n'a pas pu être envoyée.", "The post couldn't be sent.")
            return false
        }
    }

    func toggleLike(_ post: SalonPost) async {
        guard let i = posts.firstIndex(of: post) else { return }
        let on = !post.liked
        posts[i].liked = on; posts[i].likes += on ? 1 : -1
        Haptics.tap()
        if let r = try? await CommunityStore.shared.socialCall("/cms-api/social/salon/like", "POST", body: ["id": post.id, "on": on], as: Likes.self),
           let n = r.likes, let j = posts.firstIndex(where: { $0.id == post.id }) {
            posts[j].likes = n
        }
    }

    func delete(_ post: SalonPost) async {
        _ = try? await CommunityStore.shared.socialCall("/cms-api/social/salon/delete", "POST", body: ["id": post.id], as: SocialAck.self)
        posts.removeAll { $0.id == post.id }
    }

    func report(_ post: SalonPost, reason: String) async {
        _ = try? await CommunityStore.shared.socialCall("/cms-api/social/salon/report", "POST", body: ["id": post.id, "reason": reason], as: SocialAck.self)
        posts.removeAll { $0.id == post.id }
        Haptics.success()
    }

    func moderate(_ post: SalonPost, hide: Bool) async {
        _ = try? await CommunityStore.shared.socialCall("/cms-api/social/salon/moderate", "POST", body: ["id": post.id, "hide": hide], as: SocialAck.self)
        if let i = posts.firstIndex(where: { $0.id == post.id }) { posts[i].hidden = hide }
    }

    func block(_ userId: String) {
        blocked.insert(userId)
        UserDefaults.standard.set(Array(blocked), forKey: "takologs-salon-blocked")
        Haptics.success()
    }

    func unblockAll() {
        blocked = []
        UserDefaults.standard.set([String](), forKey: "takologs-salon-blocked")
    }

    func photo(_ id: Int) async -> UIImage? {
        if let i = photos[id] { return i }
        guard let d = await CommunityStore.shared.socialData("/cms-api/social/salon/photo?id=\(id)"), let i = UIImage(data: d) else { return nil }
        photos[id] = i
        return i
    }

    func avatar(_ p: SocialPerson) async -> UIImage? {
        guard p.photoAt > 0 else { return nil }
        let k = "\(p.id)-\(p.photoAt)"
        if let i = avatars[k] { return i }
        if let i = ContactPhotoCache.shared.cached(p.id, p.photoAt) { avatars[k] = i; return i }
        guard !avatarMiss.contains(k) else { return nil }
        guard let d = await CommunityStore.shared.socialData("/cms-api/social/salon/avatar?user_id=\(p.id)"), let i = UIImage(data: d) else {
            avatarMiss.insert(k); return nil
        }
        avatars[k] = i
        return i
    }

    /// Photo réencodée (sans métadonnées ni position), 1280 px au plus, assez légère pour le serveur.
    static func prepare(_ data: Data) -> Data? {
        guard let img = UIImage(data: data) else { return nil }
        var side: CGFloat = 1280
        while side >= 480 {
            let scale = min(1, side / max(img.size.width, img.size.height))
            let size = CGSize(width: (img.size.width * scale).rounded(), height: (img.size.height * scale).rounded())
            let fmt = UIGraphicsImageRendererFormat(); fmt.scale = 1; fmt.opaque = true
            let out = UIGraphicsImageRenderer(size: size, format: fmt).image { _ in img.draw(in: CGRect(origin: .zero, size: size)) }
            for q in [0.78, 0.62, 0.48] {
                if let j = out.jpegData(compressionQuality: q), j.count * 4 / 3 < 410_000 { return j }
            }
            side -= 240
        }
        return nil
    }
}

struct SalonAvatar: View {
    var person: SocialPerson
    var size: CGFloat
    @State private var img: UIImage?
    @Environment(\.palette) private var p
    var body: some View {
        ZStack {
            if let img {
                Image(uiImage: img).resizable().scaledToFill()
            } else {
                Circle().fill(LinearGradient(colors: [p.accent, p.accent.opacity(0.55)], startPoint: .topLeading, endPoint: .bottomTrailing))
                Text(String(person.username.prefix(1)).uppercased()).font(.system(size: size * 0.42, weight: .bold, design: .rounded))
                    .foregroundStyle(ChatInk.on(p.accent, dark: false))
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .task(id: person.photoAt) { img = await SalonStore.shared.avatar(person) }
    }
}

struct SalonView: View {
    @ObservedObject private var store = SalonStore.shared
    @ObservedObject private var community = CommunityStore.shared
    @EnvironmentObject private var router: Router
    @Environment(\.palette) private var p
    @State private var composing = false
    @State private var mode = ""
    @State private var reporting: SalonPost?

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 14) {
                if !community.isSignedIn {
                    note(TL("Connecte-toi pour voir le Salon et y publier.", "Sign in to see and post in the Salon."), icon: "person.crop.circle")
                } else {
                    if store.admin {
                        Picker("", selection: $mode) {
                            Text(TL("Fil", "Feed")).tag("")
                            Text(TL("À modérer", "To review")).tag("hidden")
                            Text(TL("Les miennes", "Mine")).tag("mine")
                        }
                        .pickerStyle(.segmented)
                    }
                    Button { composing = true } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "square.and.pencil").font(.system(size: 18, weight: .semibold)).foregroundStyle(p.accent)
                            Text(TL("Partage un moment, une photo, une session…", "Share a moment, a photo, a session…"))
                                .font(.tako(.subheadline)).foregroundStyle(p.secondary)
                            Spacer()
                        }
                        .padding(16).glassCard(radius: 20)
                    }
                    .buttonStyle(.plain)
                    if let e = store.error { note(e, icon: "exclamationmark.triangle") }
                    if store.visible.isEmpty && !store.loading {
                        note(TL("Rien pour l'instant. Lance le Salon avec la première publication !", "Nothing yet. Start the Salon with the first post!"), icon: "sparkles")
                    }
                    ForEach(store.visible) { post in
                        SalonPostView(post: post, admin: store.admin, report: { reporting = post })
                    }
                    if !store.reachedEnd && !store.visible.isEmpty {
                        ProgressView().frame(maxWidth: .infinity).padding()
                            .task { await store.load(mode: mode, more: true) }
                    }
                }
            }
            .padding(.horizontal, 14).padding(.top, 8).padding(.bottom, 100)
        }
        .takoScreen()
        .navigationTitle(TL("Salon", "Salon"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button { store.rulesAccepted = false } label: { Label(TL("Règles du Salon", "Salon rules"), systemImage: "list.bullet.rectangle") }
                    if !store.blocked.isEmpty {
                        Button { store.unblockAll() } label: { Label(TL("Débloquer tout le monde (\(store.blocked.count))", "Unblock everyone (\(store.blocked.count))"), systemImage: "person.crop.circle.badge.checkmark") }
                    }
                } label: { Image(systemName: "ellipsis") }
            }
        }
        .refreshable { await store.load(mode: mode) }
        .task { await store.load(mode: mode) }
        .onChange(of: mode) { _, m in Task { await store.load(mode: m) } }
        .sheet(isPresented: $composing) { SalonComposer() }
        .sheet(isPresented: Binding(get: { community.isSignedIn && !store.rulesAccepted }, set: { _ in })) { SalonRules() }
        .confirmationDialog(TL("Signaler cette publication", "Report this post"), isPresented: Binding(get: { reporting != nil }, set: { if !$0 { reporting = nil } }), titleVisibility: .visible) {
            ForEach([(TL("Contenu choquant ou haineux", "Shocking or hateful"), "haine"),
                     (TL("Vente ou trafic", "Selling or dealing"), "vente"),
                     (TL("Mise en danger", "Endangering"), "danger"),
                     (TL("Harcèlement", "Harassment"), "harcelement"),
                     (TL("Spam", "Spam"), "spam")], id: \.1) { label, code in
                Button(label, role: .destructive) { if let r = reporting { Task { await store.report(r, reason: code) } }; reporting = nil }
            }
        }
    }

    private func note(_ text: String, icon: String) -> some View {
        Label(text, systemImage: icon).font(.tako(.subheadline)).foregroundStyle(p.secondary)
            .padding(16).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 20)
    }
}

private struct SalonPostView: View {
    var post: SalonPost
    var admin: Bool
    var report: () -> Void
    @ObservedObject private var store = SalonStore.shared
    @Environment(\.palette) private var p
    @State private var photo: UIImage?
    @State private var zoom: UIImage?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                SalonAvatar(person: post.author, size: 38)
                VStack(alignment: .leading, spacing: 1) {
                    Text("@" + post.author.username).font(.tako(.subheadline, weight: .bold)).foregroundStyle(p.foreground)
                    Text(kindLabel + " · " + post.date.formatted(.relative(presentation: .named)))
                        .font(.tako(.caption2)).foregroundStyle(p.secondary)
                }
                Spacer()
                if post.hidden {
                    Label(TL("Masquée", "Hidden"), systemImage: "eye.slash").font(.tako(.caption2, weight: .bold)).foregroundStyle(.orange)
                }
                Menu {
                    if post.mine || admin {
                        Button(role: .destructive) { Task { await store.delete(post) } } label: { Label(TL("Supprimer", "Delete"), systemImage: "trash") }
                    }
                    if admin {
                        Button { Task { await store.moderate(post, hide: !post.hidden) } } label: {
                            Label(post.hidden ? TL("Rendre visible", "Unhide") : TL("Masquer", "Hide"), systemImage: post.hidden ? "eye" : "eye.slash")
                        }
                    }
                    if !post.mine {
                        Button(role: .destructive, action: report) { Label(TL("Signaler", "Report"), systemImage: "flag") }
                        Button(role: .destructive) { store.block(post.author.id) } label: { Label(TL("Ne plus voir @\(post.author.username)", "Hide @\(post.author.username)"), systemImage: "person.crop.circle.badge.xmark") }
                    }
                } label: {
                    Image(systemName: "ellipsis").font(.system(size: 16, weight: .semibold)).foregroundStyle(p.secondary).frame(width: 32, height: 32).contentShape(Rectangle())
                }
            }
            if let t = post.trophy {
                HStack(spacing: 12) {
                    Text(t.emoji).font(.system(size: 34))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(TL("Trophée débloqué", "Trophy unlocked")).font(.tako(.caption2, weight: .bold)).foregroundStyle(p.accent)
                        Text(t.title).font(.tako(.headline))
                    }
                }
                .padding(12).frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(p.accent.opacity(0.12)))
            }
            if post.kind == "highlight", !post.payload.isEmpty {
                HStack(alignment: .top, spacing: 10) {
                    Rectangle().fill(p.accent).frame(width: 3).clipShape(Capsule())
                    Text(post.payload).font(.tako(.callout).italic()).foregroundStyle(p.foreground)
                }
                .padding(.vertical, 2)
            }
            if !post.text.isEmpty {
                Text(post.text).font(.tako(.body)).foregroundStyle(p.foreground).textSelection(.enabled)
            }
            if post.hasPhoto {
                Group {
                    if let photo {
                        Image(uiImage: photo).resizable().scaledToFit()
                            .onTapGesture { zoom = photo }
                    } else {
                        RoundedRectangle(cornerRadius: 16).fill(p.foreground.opacity(0.06)).frame(height: 220).overlay(ProgressView())
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .task { photo = await store.photo(post.id) }
            }
            if let card = post.card {
                SessionCardView(card: card, ink: p.foreground, compact: true)
                    .padding(12).frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(p.foreground.opacity(0.05)))
            }
            HStack(spacing: 6) {
                Button { Task { await store.toggleLike(post) } } label: {
                    Label("\(post.likes)", systemImage: post.liked ? "heart.fill" : "heart")
                        .font(.tako(.subheadline, weight: .bold)).foregroundStyle(post.liked ? .pink : p.secondary)
                        .contentTransition(.numericText())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(post.liked ? TL("Je n'aime plus", "Unlike") : TL("J'aime", "Like"))
                Spacer()
                if admin && post.reports > 0 {
                    Label("\(post.reports)", systemImage: "flag.fill").font(.tako(.caption, weight: .bold)).foregroundStyle(.orange)
                }
            }
        }
        .padding(14)
        .glassCard(radius: 20)
        .fullScreenCover(item: Binding(get: { zoom.map { ZoomImage(image: $0) } }, set: { zoom = $0?.image })) { z in
            ZStack(alignment: .topTrailing) {
                Color.black.ignoresSafeArea()
                Image(uiImage: z.image).resizable().scaledToFit().frame(maxWidth: .infinity, maxHeight: .infinity)
                Button { zoom = nil } label: { Image(systemName: "xmark").font(.system(size: 17, weight: .bold)).foregroundStyle(.white).frame(width: 44, height: 44) }
                    .glassEffect(.regular.interactive(), in: Circle()).padding()
            }
        }
    }

    private var kindLabel: String {
        switch post.kind {
        case "photo": return TL("Photo", "Photo")
        case "session": return TL("Session", "Session")
        case "highlight": return TL("Temps fort", "Highlight")
        case "trophy": return TL("Trophée", "Trophy")
        default: return TL("Message", "Post")
        }
    }
}

private struct ZoomImage: Identifiable { let image: UIImage; var id: ObjectIdentifier { ObjectIdentifier(image) } }

struct SalonRules: View {
    @ObservedObject private var store = SalonStore.shared
    @Environment(\.palette) private var p
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text(TL("Le Salon est public : tous les membres de TakoLogs voient ce que tu publies, avec ton pseudo. Rien n'y est chiffré, contrairement à tes discussions.",
                            "The Salon is public: every TakoLogs member sees what you post, with your username. Nothing here is encrypted, unlike your chats."))
                    rule("hand.raised.fill", TL("Bienveillance : pas de haine, pas de harcèlement, pas de moquerie.", "Kindness: no hate, harassment or mockery."))
                    rule("cart.badge.minus", TL("Aucune vente, aucun échange, aucun contact pour se procurer quoi que ce soit.", "No selling, trading or sourcing of any kind."))
                    rule("cross.case.fill", TL("Réduction des risques : partage ce qui protège, jamais d'incitation.", "Harm reduction: share what protects, never encourage."))
                    rule("eye.slash.fill", TL("Pas de visages ni d'infos privées d'autres personnes sans leur accord. Les photos sont nettoyées (position, appareil) avant l'envoi.", "No faces or private info of others without consent. Photos are stripped (location, device) before upload."))
                    rule("flag.fill", TL("Signale ce qui pose problème : une publication signalée plusieurs fois est masquée en attendant l'équipe.", "Report problems: a post reported several times is hidden until the team reviews it."))
                    Text(TL("Les sessions sont publiées sans doses, sauf si tu choisis de les montrer. Les publications sont effacées au bout de 6 mois.",
                            "Sessions are posted without doses unless you choose to show them. Posts are deleted after 6 months."))
                        .foregroundStyle(p.secondary)
                    Button { store.rulesAccepted = true } label: { Text(TL("J'ai compris", "Got it")).frame(maxWidth: .infinity) }
                        .buttonStyle(.glassProminent).tint(p.accent).padding(.top, 6)
                }
                .font(.tako(.callout))
                .padding(22)
            }
            .takoScreen()
            .navigationTitle(TL("Bienvenue dans le Salon", "Welcome to the Salon"))
            .navigationBarTitleDisplayMode(.inline)
        }
        .interactiveDismissDisabled()
        .presentationDetents([.large])
    }

    private func rule(_ icon: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon).foregroundStyle(p.accent).frame(width: 24)
            Text(text)
        }
    }
}

struct SalonComposer: View {
    @EnvironmentObject private var journal: JournalStore
    @ObservedObject private var store = SalonStore.shared
    @ObservedObject private var trophies = Trophies.shared
    @Environment(\.dismiss) private var dismiss
    @Environment(\.palette) private var p
    @State private var kind = "text"
    @State private var text = ""
    @State private var photoItem: PhotosPickerItem?
    @State private var photo: Data?
    @State private var experienceId: String?
    @State private var includeDoses = false
    @State private var highlight: String?
    @State private var trophyId: String?
    @State private var sending = false

    private var recent: [Experience] { Array(journal.experiences.sorted { $0.experienceDate > $1.experienceDate }.prefix(20)) }
    private var notes: [(String, String)] {
        recent.prefix(8).flatMap { e in e.timedNotes.compactMap { n -> (String, String)? in
            let t = [n.title, n.text].filter { !$0.isEmpty }.joined(separator: " · ")
            return t.isEmpty ? nil : (n.id, String(t.prefix(400)))
        } }
    }
    private var myTrophies: [Trophy] { Trophies.all.filter { trophies.isUnlocked($0) } }

    private var ready: Bool {
        switch kind {
        case "photo": return photo != nil
        case "session": return experienceId != nil
        case "highlight": return highlight != nil
        case "trophy": return trophyId != nil
        default: return !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            chip("text", TL("Texte", "Text"), "text.alignleft")
                            chip("photo", TL("Photo", "Photo"), "photo")
                            chip("session", TL("Session", "Session"), "waveform.path.ecg.rectangle")
                            chip("highlight", TL("Temps fort", "Highlight"), "quote.opening")
                            chip("trophy", TL("Trophée", "Trophy"), "trophy")
                        }
                    }
                    switch kind {
                    case "photo":
                        PhotosPicker(selection: $photoItem, matching: .images) {
                            Group {
                                if let photo, let img = UIImage(data: photo) {
                                    Image(uiImage: img).resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                                } else {
                                    Label(TL("Choisir une photo", "Choose a photo"), systemImage: "photo.badge.plus").frame(maxWidth: .infinity).frame(height: 160)
                                        .glassCard(radius: 18)
                                }
                            }
                        }
                        .buttonStyle(.plain)
                    case "session":
                        Toggle(TL("Montrer les doses", "Show doses"), isOn: $includeDoses).tint(p.accent)
                        VStack(spacing: 0) {
                            ForEach(recent) { e in
                                Button { experienceId = e.id } label: {
                                    HStack {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(e.title.isEmpty ? TL("Session", "Session") : e.title).font(.tako(.subheadline, weight: .bold))
                                            Text(L10n.shared.longDate(e.experienceDate)).font(.tako(.caption)).foregroundStyle(p.secondary)
                                        }
                                        Spacer()
                                        Image(systemName: experienceId == e.id ? "checkmark.circle.fill" : "circle").foregroundStyle(experienceId == e.id ? p.accent : p.secondary)
                                    }
                                    .padding(.vertical, 8).contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 14).glassCard(radius: 18)
                    case "highlight":
                        if notes.isEmpty {
                            Text(TL("Écris des notes dans tes sessions pour pouvoir en partager un temps fort.", "Write notes in your sessions to share a highlight."))
                                .font(.tako(.subheadline)).foregroundStyle(p.secondary)
                        }
                        ForEach(notes, id: \.0) { n in
                            Button { highlight = n.1 } label: {
                                HStack(alignment: .top) {
                                    Text(n.1).font(.tako(.subheadline)).foregroundStyle(p.foreground).lineLimit(4).multilineTextAlignment(.leading)
                                    Spacer()
                                    Image(systemName: highlight == n.1 ? "checkmark.circle.fill" : "circle").foregroundStyle(highlight == n.1 ? p.accent : p.secondary)
                                }
                                .padding(12).glassCard(radius: 16)
                            }
                            .buttonStyle(.plain)
                        }
                    case "trophy":
                        if myTrophies.isEmpty {
                            Text(TL("Débloque un trophée pour le partager ici.", "Unlock a trophy to share it here.")).font(.tako(.subheadline)).foregroundStyle(p.secondary)
                        }
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 10)], spacing: 10) {
                            ForEach(myTrophies) { t in
                                Button { trophyId = t.id } label: {
                                    VStack(spacing: 4) {
                                        Text(t.emoji).font(.system(size: 30))
                                        Text(t.title).font(.tako(.caption2, weight: .semibold)).lineLimit(2).multilineTextAlignment(.center)
                                    }
                                    .padding(8).frame(maxWidth: .infinity, minHeight: 86)
                                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(trophyId == t.id ? p.accent : p.foreground.opacity(0.12), lineWidth: trophyId == t.id ? 2.5 : 1))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    default: EmptyView()
                    }
                    TextField(kind == "text" ? TL("Qu'as-tu envie de partager ?", "What would you like to share?") : TL("Ajoute un mot (facultatif)", "Add a caption (optional)"),
                              text: $text, axis: .vertical)
                        .lineLimit(3...10)
                        .padding(14).glassCard(radius: 18)
                    Text(TL("Public : tous les membres verront cette publication avec ton pseudo.", "Public: every member will see this post with your username."))
                        .font(.tako(.caption)).foregroundStyle(p.secondary)
                    if let e = store.error { Text(e).font(.tako(.caption, weight: .semibold)).foregroundStyle(.orange) }
                }
                .padding(20)
            }
            .takoScreen()
            .navigationTitle(TL("Publier", "New post"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(T("common.cancel")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    if sending { ProgressView() } else { Button(TL("Publier", "Post")) { send() }.disabled(!ready) }
                }
            }
            .onChange(of: photoItem) { _, item in
                guard let item else { return }
                Task { if let d = try? await item.loadTransferable(type: Data.self) { photo = SalonStore.prepare(d) } }
            }
        }
    }

    private func chip(_ id: String, _ label: String, _ icon: String) -> some View {
        Button { kind = id; Haptics.tap() } label: {
            Label(label, systemImage: icon).font(.tako(.subheadline, weight: .semibold))
                .foregroundStyle(kind == id ? ChatInk.on(p.accent, dark: p.isDark) : p.foreground)
                .padding(.horizontal, 14).padding(.vertical, 9)
                .background(Capsule().fill(kind == id ? p.accent : Color.clear))
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: Capsule())
    }

    private func send() {
        var payload = ""
        switch kind {
        case "session":
            guard let id = experienceId, let e = journal.experience(id: id) else { return }
            var card = SharedSessionCard.from(e, includeDoses: includeDoses)
            card.code = nil
            card.location = ""
            payload = (try? JSONEncoder().encode(card)).flatMap { String(data: $0, encoding: .utf8) } ?? ""
        case "highlight": payload = highlight ?? ""
        case "trophy": payload = trophyId ?? ""
        default: break
        }
        sending = true
        Task {
            let ok = await store.post(kind: kind, text: text.trimmingCharacters(in: .whitespacesAndNewlines), payload: payload,
                                      photo: kind == "photo" ? photo : nil)
            sending = false
            if ok { dismiss() }
        }
    }
}

/// Ligne épinglée « Salon » dans TakoApp.
struct SalonRow: View {
    @Environment(\.palette) private var p
    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle().fill(LinearGradient(colors: [p.accent.opacity(0.9), p.accent.opacity(0.45)], startPoint: .topLeading, endPoint: .bottomTrailing))
                Image(systemName: "person.3.fill").font(.system(size: 20, weight: .semibold)).foregroundStyle(ChatInk.on(p.accent, dark: false))
            }
            .frame(width: 54, height: 54)
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(TL("Salon", "Salon")).font(.tako(.headline))
                    Text(TL("public", "public")).font(.tako(.caption2, weight: .bold)).foregroundStyle(p.accent)
                        .padding(.horizontal, 6).padding(.vertical, 1).background(Capsule().fill(p.accent.opacity(0.14)))
                    Spacer()
                }
                Text(TL("Photos, sessions et temps forts de la communauté", "Photos, sessions and highlights from the community"))
                    .font(.tako(.subheadline)).foregroundStyle(p.secondary).lineLimit(1)
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .contentShape(Rectangle())
    }
}
