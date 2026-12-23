import SwiftUI

// MARK: - Contacts TakoLogs (réseau social léger)
//
// Pseudo public, recherche, demandes envoyées / reçues et liste d'amis.
// Les données vivent sur takologs.com (/cms-api/social/*), liées au compte TakoLogs.

struct ContactsView: View {
    @ObservedObject private var social = SocialStore.shared
    @ObservedObject private var community = CommunityStore.shared
    @EnvironmentObject private var router: Router
    @Environment(\.palette) private var p

    @State private var pseudo = ""
    @State private var query = ""
    @State private var results: [SocialPerson] = []
    @State private var busy = false
    @State private var message: String?
    @State private var card: SocialPerson?

    var body: some View {
        PageScroll {
            SectionHeader(kicker: TL("Réseau TakoLogs", "TakoLogs network"),
                          title: TL("Contacts", "Contacts"),
                          subtitle: TL("Ajoute les personnes avec qui tu partages tes sessions. Rien n'est public : seul ton pseudo est visible.",
                                       "Add the people you share sessions with. Nothing is public: only your username is visible."),
                          icon: "person.crop.circle.badge.plus")

            if !community.isSignedIn {
                GlassCard {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(TL("Connecte-toi à ton compte TakoLogs pour créer un pseudo et ajouter des contacts.",
                                "Sign in to your TakoLogs account to create a username and add contacts."))
                            .font(.tako(.subheadline))
                        Button { router.open(.accountHub) } label: {
                            Label(TL("Se connecter", "Sign in"), systemImage: "person.crop.circle")
                        }
                        .buttonStyle(.borderedProminent).tint(p.accent)
                    }
                }
            } else {
                usernameCard
                if let message { Text(message).font(.tako(.footnote)).foregroundStyle(p.secondary) }
                if !social.username.isEmpty {
                    searchCard
                    if !social.contacts.incoming.isEmpty {
                        section(TL("Demandes reçues", "Requests received"), icon: "tray.and.arrow.down.fill") {
                            ForEach(social.contacts.incoming) { person in
                                row(person) {
                                    Button { Task { await social.respond(person, accept: true) } } label: { Image(systemName: "checkmark.circle.fill").font(.title2) }
                                        .tint(p.accent)
                                    Button { Task { await social.respond(person, accept: false) } } label: { Image(systemName: "xmark.circle").font(.title2) }
                                        .tint(p.secondary)
                                }
                            }
                        }
                    }
                    section(TL("Mes contacts", "My contacts") + " · \(social.contacts.friends.count)", icon: "person.2.fill") {
                        if social.contacts.friends.isEmpty {
                            Text(TL("Pas encore de contact. Cherche un pseudo, ou ajoute un membre depuis une session partagée.",
                                    "No contacts yet. Search a username, or add a member from a shared session."))
                                .font(.tako(.footnote)).foregroundStyle(p.secondary)
                        }
                        ForEach(social.contacts.friends) { person in
                            row(person) {
                                Menu {
                                    Button(role: .destructive) { Task { await social.remove(person) } } label: {
                                        Label(TL("Retirer des contacts", "Remove contact"), systemImage: "person.badge.minus")
                                    }
                                } label: { Image(systemName: "ellipsis.circle").font(.title3) }
                            }
                        }
                    }
                    if !social.contacts.outgoing.isEmpty {
                        section(TL("En attente", "Pending"), icon: "hourglass") {
                            ForEach(social.contacts.outgoing) { person in
                                row(person) {
                                    Button { Task { await social.remove(person) } } label: {
                                        Text(TL("Annuler", "Cancel")).font(.tako(.caption, weight: .bold))
                                    }
                                    .buttonStyle(.bordered)
                                }
                            }
                        }
                    }
                }
            }
        }
        .refreshable { await social.refresh() }
        .sheet(item: $card) { ContactCard(person: $0) }
        .task { await social.refresh(); if pseudo.isEmpty { pseudo = social.username } }
    }

    // MARK: Pseudo

    private var usernameCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 10) {
                Label(social.username.isEmpty ? TL("Choisis ton pseudo", "Choose your username") : TL("Ton pseudo", "Your username"),
                      systemImage: "at").font(.tako(.headline)).foregroundStyle(p.accent)
                HStack {
                    Text("@").foregroundStyle(p.secondary)
                    TextField("tako.fan", text: $pseudo)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                        .onChange(of: pseudo) { _, v in
                            let clean = v.lowercased().filter { $0.isLetter && $0.isASCII || $0.isNumber || $0 == "_" || $0 == "." }
                            if clean != v { pseudo = String(clean.prefix(20)) }
                        }
                    Button {
                        Task { await save() }
                    } label: {
                        if busy { ProgressView() } else { Text(TL("Enregistrer", "Save")).font(.tako(.footnote, weight: .bold)) }
                    }
                    .buttonStyle(.borderedProminent).tint(p.accent)
                    .disabled(busy || pseudo.count < 3 || pseudo == social.username)
                }
                .padding(10).glassRow(radius: 14)
                Text(TL("3 à 20 caractères : lettres minuscules, chiffres, point ou tiret bas. Les autres membres te trouvent avec.",
                        "3–20 characters: lowercase letters, digits, dot or underscore. Other members find you with it."))
                    .font(.tako(.caption)).foregroundStyle(p.secondary)
            }
        }
    }

    private func save() async {
        busy = true; defer { busy = false }
        do { try await social.setUsername(pseudo); message = TL("Pseudo enregistré : @\(social.username)", "Username saved: @\(social.username)") }
        catch { message = error.localizedDescription }
    }

    // MARK: Recherche

    private var searchCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 10) {
                Label(TL("Ajouter un contact", "Add a contact"), systemImage: "magnifyingglass").font(.tako(.headline)).foregroundStyle(p.accent)
                HStack {
                    TextField(TL("Pseudo", "Username"), text: $query)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                        .onSubmit { Task { await runSearch() } }
                    Button { Task { await runSearch() } } label: { Image(systemName: "arrow.right.circle.fill").font(.title2) }
                        .tint(p.accent).disabled(query.trimmingCharacters(in: .whitespaces).count < 2)
                }
                .padding(10).glassRow(radius: 14)
                ForEach(results) { person in
                    row(person) { relationButton(person) }
                }
                if results.isEmpty, query.count >= 3 {
                    Button { Task { await send(username: query) } } label: {
                        Label(TL("Envoyer une demande à @\(query.lowercased())", "Send a request to @\(query.lowercased())"), systemImage: "paperplane.fill")
                            .font(.tako(.footnote, weight: .bold))
                    }
                    .buttonStyle(.bordered).tint(p.accent)
                }
            }
        }
    }

    private func runSearch() async {
        let q = query.trimmingCharacters(in: .whitespaces).trimmingCharacters(in: CharacterSet(charactersIn: "@"))
        guard q.count >= 2 else { return }
        results = await social.search(q)
        if results.isEmpty { message = TL("Aucun résultat pour « \(q) ».", "No results for “\(q)”.") } else { message = nil }
    }

    private func send(username: String? = nil, userId: String? = nil) async {
        do {
            let s = try await social.request(username: username?.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "@ ")), userId: userId)
            message = s == "accepted" ? TL("Vous êtes maintenant en contact.", "You're now connected.") : TL("Demande envoyée.", "Request sent.")
        } catch { message = error.localizedDescription }
    }

    @ViewBuilder private func relationButton(_ person: SocialPerson) -> some View {
        switch social.relation(person.id) {
        case "friend": Label(TL("Contact", "Contact"), systemImage: "checkmark").font(.tako(.caption, weight: .bold)).foregroundStyle(p.accent)
        case "pending": Text(TL("Envoyée", "Sent")).font(.tako(.caption, weight: .bold)).foregroundStyle(p.secondary)
        case "incoming":
            Button { Task { await social.respond(person, accept: true) } } label: { Text(TL("Accepter", "Accept")).font(.tako(.caption, weight: .bold)) }
                .buttonStyle(.borderedProminent).tint(p.accent)
        default:
            if person.id == community.user?.id {
                Text(TL("Toi", "You")).font(.tako(.caption)).foregroundStyle(p.secondary)
            } else {
                Button { Task { await send(userId: person.id) } } label: { Image(systemName: "person.badge.plus").font(.title3) }
                    .tint(p.accent)
            }
        }
    }

    // MARK: Briques

    private func section<C: View>(_ title: String, icon: String, @ViewBuilder _ c: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(title, systemImage: icon).font(.tako(.headline)).foregroundStyle(p.accent)
            c()
        }
    }

    private func row<T: View>(_ person: SocialPerson, @ViewBuilder trailing: () -> T) -> some View {
        HStack(spacing: 12) {
            ContactAvatar(person: person, size: 38)
            VStack(alignment: .leading, spacing: 2) {
                Text(person.display).font(.tako(.subheadline, weight: .bold))
                if !person.username.isEmpty, !person.name.isEmpty {
                    Text(person.name).font(.tako(.caption)).foregroundStyle(p.secondary)
                }
                if !person.trophies.isEmpty {
                    HStack(spacing: 2) {
                        ForEach(Array(TrophyBadges.list(person.trophies).prefix(6))) { Text($0.emoji).font(.caption) }
                        Text("\(person.trophies.count) 🏆").font(.tako(.caption2, weight: .bold)).foregroundStyle(p.secondary).padding(.leading, 4)
                    }
                }
            }
            Spacer()
            trailing()
        }
        .padding(.horizontal, 12).padding(.vertical, 10).glassRow(radius: 16)
        .contentShape(Rectangle())
        .onTapGesture { card = person }
    }
}

/// Avatar d'un contact : initiale sur un dégradé tiré de son identifiant (ou emoji d'avatar choisi).
struct ContactAvatar: View {
    var person: SocialPerson
    var size: CGFloat = 36
    /// 51.9.4 : photo de profil du contact (cache disque), sinon pastille colorée avec initiale ou emoji.
    @State private var photo: UIImage?

    init(person: SocialPerson, size: CGFloat = 36) {
        self.person = person; self.size = size
        _photo = State(initialValue: person.photoAt > 0 ? ContactPhotoCache.shared.cached(person.id, person.photoAt) : nil)
    }

    var body: some View {
        let hue = Double(abs(person.id.hashValue % 360)) / 360
        let letter = String((person.username.isEmpty ? person.name : person.username).prefix(1)).uppercased()
        ZStack {
            Circle().fill(LinearGradient(colors: [Color(hue: hue, saturation: 0.55, brightness: 0.85), Color(hue: hue, saturation: 0.7, brightness: 0.5)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
            Text(person.avatar.count == 1 || (person.avatar.unicodeScalars.first?.properties.isEmoji ?? false) && person.avatar.count <= 2 ? person.avatar : (letter.isEmpty ? "🐙" : letter))
                .font(.system(size: size * 0.45, weight: .bold, design: .rounded)).foregroundStyle(.white)
            if let photo {
                Image(uiImage: photo).resizable().scaledToFill()
                    .frame(width: size, height: size).clipShape(Circle())
                    .transition(.opacity)
            }
        }
        .frame(width: size, height: size)
        .task(id: "\(person.id)-\(person.photoAt)") {
            guard person.photoAt > 0 else { photo = nil; return }
            if let c = ContactPhotoCache.shared.cached(person.id, person.photoAt) { photo = c; return }
            let img = await ContactPhotoCache.shared.load(person.id, person.photoAt)
            withAnimation(.easeOut(duration: 0.25)) { photo = img }
        }
    }
}

/// 51.9.4 : photos des contacts gardées dans Caches (clé : membre + date de la photo, l'ancienne version est effacée).
@MainActor
final class ContactPhotoCache {
    static let shared = ContactPhotoCache()
    private var mem: [String: UIImage] = [:]
    private var loading: [String: Task<UIImage?, Never>] = [:]
    private var failed = Set<String>()
    private let dir: URL = {
        let d = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("ContactPhotos", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }()

    private func prefix(_ id: String) -> String { String(id.filter { $0.isLetter || $0.isNumber || $0 == "_" }) + "-" }
    private func file(_ id: String, _ at: Int) -> URL { dir.appendingPathComponent(prefix(id) + "\(at).jpg") }

    func cached(_ id: String, _ at: Int) -> UIImage? {
        let k = prefix(id) + "\(at)"
        if let i = mem[k] { return i }
        if let d = try? Data(contentsOf: file(id, at)), let i = UIImage(data: d) { mem[k] = i; return i }
        return nil
    }

    func load(_ id: String, _ at: Int) async -> UIImage? {
        if let i = cached(id, at) { return i }
        let k = prefix(id) + "\(at)"
        guard !failed.contains(k) else { return nil }
        if let t = loading[k] { return await t.value }
        let t = Task<UIImage?, Never> { @MainActor [dir] in
            let enc = id.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? id
            guard let d = await CommunityStore.shared.socialData("/cms-api/social/photo?user_id=\(enc)"), let img = UIImage(data: d) else { return nil }
            let p = self.prefix(id)
            for f in (try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? [] where f.hasPrefix(p) {
                try? FileManager.default.removeItem(at: dir.appendingPathComponent(f))
            }
            try? d.write(to: self.file(id, at), options: .atomic)
            return img
        }
        loading[k] = t
        let img = await t.value
        loading[k] = nil
        if let img { mem[k] = img } else { failed.insert(k) }
        return img
    }
}

/// Bouton « Ajouter » posé à côté d'un membre de session partagée.
struct AddContactChip: View {
    var userId: String
    @ObservedObject private var social = SocialStore.shared
    @Environment(\.palette) private var p
    @State private var sent = false

    var body: some View {
        if userId.isEmpty || userId == CommunityStore.shared.user?.id { EmptyView() }
        else {
            switch social.relation(userId) {
            case "friend": Image(systemName: "person.fill.checkmark").font(.caption).foregroundStyle(p.accent)
            case "pending": Image(systemName: "hourglass").font(.caption).foregroundStyle(p.secondary)
            default:
                Button {
                    Task { if (try? await social.request(userId: userId)) != nil { sent = true } }
                } label: {
                    Image(systemName: sent ? "checkmark" : "person.badge.plus").font(.caption.bold())
                }
                .buttonStyle(.plain).foregroundStyle(p.accent)
                .accessibilityLabel(TL("Ajouter aux contacts", "Add to contacts"))
            }
        }
    }
}


// MARK: - Fiche contact (trophées visibles)

enum TrophyBadges {
    /// Trophées connus de cette version, dans l'ordre du catalogue.
    static func list(_ ids: [String]) -> [Trophy] {
        let set = Set(ids)
        return Trophies.all.filter { set.contains($0.id) }
    }
}

struct ContactCard: View {
    let person: SocialPerson
    @Environment(\.dismiss) private var dismiss
    @Environment(\.palette) private var p

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    ContactAvatar(person: person, size: 84)
                    VStack(spacing: 4) {
                        Text(person.display).font(.tako(.title2, weight: .bold))
                        if !person.username.isEmpty, !person.name.isEmpty {
                            Text(person.name).font(.tako(.subheadline)).foregroundStyle(p.secondary)
                        }
                    }
                    let list = TrophyBadges.list(person.trophies)
                    VStack(alignment: .leading, spacing: 10) {
                        Label(TL("Trophées · \(list.count) sur \(Trophies.all.count)", "Trophies · \(list.count) of \(Trophies.all.count)"), systemImage: "trophy.fill")
                            .font(.tako(.headline)).foregroundStyle(p.accent)
                        if list.isEmpty {
                            Text(TL("Pas encore de trophée affiché.", "No trophies shown yet.")).font(.tako(.footnote)).foregroundStyle(p.secondary)
                        } else {
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 10)], spacing: 10) {
                                ForEach(list) { t in
                                    VStack(spacing: 4) {
                                        Text(t.emoji).font(.system(size: 30))
                                        Text(t.title).font(.tako(.caption2, weight: .bold)).lineLimit(2).multilineTextAlignment(.center)
                                    }
                                    .frame(maxWidth: .infinity).padding(10).glassCard(radius: 16)
                                }
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(20)
            }
            .takoScreen()
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button(TL("Fermer", "Close")) { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }
}
