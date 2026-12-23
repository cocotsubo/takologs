import CryptoKit
import SwiftUI

// MARK: - Communauté : sessions partagées en direct et récits publics
//
// Passe 12. Utilise les mêmes comptes et les mêmes adresses que le site (/beta/auth-api.php et /cms-api).
// Rien ne part sans une action de l'utilisateur, et jamais depuis le journal leurre.

/// Décodage tolérant : le serveur renvoie parfois un nombre, parfois un texte.
private struct Loose: Decodable {
    let s: String?
    init(from d: Decoder) throws {
        let c = try d.singleValueContainer()
        if let v = try? c.decode(String.self) { s = v }
        else if let v = try? c.decode(Double.self) { s = v == v.rounded() && abs(v) < 1e15 ? String(Int64(v)) : String(v) }
        else if let v = try? c.decode(Bool.self) { s = v ? "1" : "0" }
        else { s = nil }
    }
}
private extension KeyedDecodingContainer {
    func str(_ k: Key) -> String { ((try? decodeIfPresent(Loose.self, forKey: k)) ?? nil)?.s ?? "" }
    func list<T: Decodable>(_ k: Key) -> [T] { ((try? decodeIfPresent([T].self, forKey: k)) ?? nil) ?? [] }
}

struct SharedSummary: Decodable, Identifiable, Hashable {
    var code: String, title: String, owner: Bool, active: Bool, members: [String]
    var id: String { code }
    enum K: String, CodingKey { case code, title, owner, active, members }
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: K.self)
        code = c.str(.code); title = c.str(.title); owner = c.str(.owner) == "1"; active = c.str(.active) != "0"; members = c.list(.members)
    }
}

struct SharedMember: Decodable, Identifiable, Hashable {
    var id: String, pseudo: String
    enum K: String, CodingKey { case user_id, pseudo }
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: K.self)
        id = c.str(.user_id)
        let n = c.str(.pseudo)
        pseudo = n.isEmpty ? TL("Invité", "Guest") : n
    }
}

struct SharedDose: Decodable, Hashable {
    var userId: String, name: String, dose: Double?, unit: String, route: String, time: Date
    enum K: String, CodingKey { case user_id, substanceName, dose, doseUnit, route, ingestionTime }
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: K.self)
        userId = c.str(.user_id)
        name = c.str(.substanceName)
        dose = Double(c.str(.dose).replacingOccurrences(of: ",", with: "."))
        unit = c.str(.doseUnit); route = c.str(.route)
        guard !name.isEmpty, let t = ISO.parse(c.str(.ingestionTime)) else {
            throw DecodingError.dataCorrupted(.init(codingPath: d.codingPath, debugDescription: "dose"))
        }
        time = t
    }
}

struct SharedNote: Decodable, Hashable {
    var pseudo: String, text: String, time: Date
    enum K: String, CodingKey { case pseudo, text, title, time, created_at }
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: K.self)
        pseudo = c.str(.pseudo)
        text = [c.str(.title), c.str(.text)].filter { !$0.isEmpty }.joined(separator: " · ")
        time = ISO.parse(c.str(.time)) ?? Date(timeIntervalSince1970: Double(c.str(.created_at)) ?? 0)
    }
}

/// Élément illisible ignoré sans faire échouer toute la liste.
private struct Safe<T: Decodable>: Decodable {
    let v: T?
    init(from d: Decoder) throws { v = try? T(from: d) }
}

struct SharedDetail: Decodable, Hashable {
    var code: String, title: String, owner: String, active: Bool
    var members: [SharedMember], doses: [SharedDose], notes: [SharedNote]
    enum K: String, CodingKey { case code, title, owner, active, members, ingestions, notes }
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: K.self)
        code = c.str(.code); title = c.str(.title); owner = c.str(.owner); active = c.str(.active) != "0"
        members = (c.list(.members) as [Safe<SharedMember>]).compactMap(\.v)
        doses = (c.list(.ingestions) as [Safe<SharedDose>]).compactMap(\.v).sorted { $0.time < $1.time }
        notes = (c.list(.notes) as [Safe<SharedNote>]).compactMap(\.v).filter { !$0.text.isEmpty }.sorted { $0.time > $1.time }
    }
}

struct PublicStory: Decodable, Identifiable, Hashable {
    var id: String, pseudo: String, title: String, substance: String, date: String, text: String
    enum K: String, CodingKey { case id, pseudo, title, substance, story_date, text }
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: K.self)
        id = c.str(.id); pseudo = c.str(.pseudo); title = c.str(.title); substance = c.str(.substance); date = c.str(.story_date); text = c.str(.text)
    }
}

/// Lien entre une session du journal et une session partagée (mémorisé sur l'appareil).
struct SharedLink: Codable, Hashable {
    var code: String
    var experienceId: String
    var includeDoses: Bool
    var auto: Bool
    var lastSent: Date?
    /// Empreinte du dernier envoi : évite de renvoyer la même chose.
    var digest: String?
}

@MainActor
final class CommunityStore: ObservableObject {
    static let shared = CommunityStore()

    @Published private(set) var user: AccountUser?
    @Published private(set) var sessions: [SharedSummary] = []
    @Published private(set) var stories: [PublicStory] = []
    @Published private(set) var links: [SharedLink] = []
    @Published private(set) var busy = false
    @Published private(set) var storiesLoaded = false
    /// Code reçu par lien (takologs://join?code=…), proposé mais jamais rejoint tout seul.
    @Published var pendingCode: String?
    @Published private(set) var hiddenStories: Set<String>
    @Published private(set) var hiddenAuthors: Set<String>
    @Published private(set) var myStories: Set<String>

    private var token: String?
    private var pushTask: Task<Void, Never>?
    private let d = UserDefaults.standard
    private let tokenKey = "takologs-community-token", userKey = "takologs-community-user", linksKey = "takologs-community-links"

    var isSignedIn: Bool { token != nil && user != nil }

    private init() {
        hiddenStories = Set(d.stringArray(forKey: "takologs-community-hidden") ?? [])
        hiddenAuthors = Set(d.stringArray(forKey: "takologs-community-hidden-authors") ?? [])
        myStories = Set(d.stringArray(forKey: "takologs-community-mine") ?? [])
        if let x = d.data(forKey: userKey), let u = try? JSONDecoder().decode(AccountUser.self, from: x), let t = Keychain.get(tokenKey) {
            user = u; token = t
        }
        if let x = d.data(forKey: linksKey) { links = (try? JSONDecoder().decode([SharedLink].self, from: x)) ?? [] }
    }

    // MARK: Réseau

    /// Les liens et comptes vivent sur www.takologs.com ; une adresse personnalisée (Réglages › Serveur) est respectée.
    private static var base: String {
        (UserDefaults.standard.string(forKey: ServerConfig.key) ?? ServerConfig.defaultURL).trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
    }

    static func message(for code: String) -> String {
        switch code {
        case "session_introuvable": return TL("Aucune session ouverte avec ce code. Vérifie-le avec la personne qui t’a invité.", "No open session with this code. Check it with the person who invited you.")
        case "pseudo_invalide", "pseudo_pris", "pseudo_introuvable", "soi_meme": return SocialStore.message(code)
        case "pas_membre": return TL("Tu ne fais plus partie de cette session.", "You’re no longer part of this session.")
        case "unauthorized", "invalid_session": return TL("Ta connexion a expiré. Reconnecte-toi.", "Your sign-in expired. Please sign in again.")
        default: return AccountStore.message(for: code)
        }
    }

    private func call<T: Decodable>(_ path: String, _ method: String = "GET", body: [String: Any]? = nil, auth: Bool = true, as: T.Type) async throws -> T {
        guard let url = URL(string: Self.base + path) else { throw NetError.invalid }
        let data: Data, status: Int
        do { (data, status) = try await jsonRequest(url, method: method, body: body, bearer: auth ? token : nil) }
        catch is CancellationError { throw CancellationError() }
        catch let e as URLError where e.code == .cancelled { throw CancellationError() }
        catch { throw NetError.unreachable }
        let fail = try? JSONDecoder().decode(Fail.self, from: data)
        if !(200..<300).contains(status) || fail?.ok == false {
            if status == 401, auth, !path.contains("auth-api") { forgetSession() }
            if let e = fail?.error { throw CommunityError(text: Self.message(for: e)) }
            throw NetError.http(status, "")
        }
        do { return try JSONDecoder().decode(T.self, from: data) } catch { throw NetError.http(status, "") }
    }
    private struct Ack: Decodable {}
    private struct Fail: Decodable { var ok: Bool?; var error: String? }
    struct CommunityError: LocalizedError { var text: String; var errorDescription: String? { text } }

    private func working<T>(_ body: () async throws -> T) async rethrows -> T {
        busy = true; defer { busy = false }
        return try await body()
    }

    // MARK: Compte

    func login(email: String, password: String) async throws {
        struct R: Decodable { struct U: Decodable { var id: String; var email: String?; var name: String? }; var token: String; var user: U }
        try await working {
            let r = try await call("/beta/auth-api.php?action=login", "POST", body: ["email": email.lowercased(), "password": password], auth: false, as: R.self)
            let u = AccountUser(id: r.user.id, email: r.user.email ?? email, name: r.user.name ?? "")
            token = r.token; user = u
            Keychain.set(r.token, for: tokenKey)
            d.set(try? JSONEncoder().encode(u), forKey: userKey)
        }
        try? await refresh()
    }

    func signup(email: String, name: String, password: String) async throws {
        try await working {
            _ = try await call("/beta/auth-api.php?action=signup", "POST", body: ["email": email.lowercased(), "name": name, "password": password], auth: false, as: Ack.self)
        }
        try await login(email: email, password: password)
    }

    func logout() async {
        let t = token
        forgetSession()
        links = []; d.removeObject(forKey: linksKey)
        if let t { _ = try? await call("/beta/auth-api.php?action=logout", "POST", body: ["token": t], auth: false, as: Ack.self) }
    }

    private func forgetSession() {
        token = nil; user = nil; sessions = []
        pushTask?.cancel()
        Keychain.remove(tokenKey)
        d.removeObject(forKey: userKey)
    }

    // MARK: Sessions partagées

    func refresh() async throws {
        guard isSignedIn else { return }
        sessions = try await call("/cms-api/shared/mine", as: [SharedSummary].self)
    }

    func create(title: String, pseudo: String) async throws -> String {
        struct R: Decodable { var code: String }
        let r = try await working { try await call("/cms-api/shared/create", "POST", body: ["title": title, "pseudo": pseudo, "avatar": ""], as: R.self) }
        try? await refresh()
        Trophies.shared.event(.shareSession)
        return r.code
    }

    /// « a1b2c3d4 », « A1B2 C3D4 » ou un lien complet donnent le même code.
    static func normalize(_ raw: String) -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let c = URLComponents(string: s)?.queryItems?.first(where: { $0.name == "code" })?.value { s = c }
        let hex = s.uppercased().filter { $0.isASCII && ($0.isLetter || $0.isNumber) }
        guard hex.count == 8 else { return hex }
        return hex.prefix(4) + "-" + hex.suffix(4)
    }

    func join(code raw: String, pseudo: String) async throws -> String {
        let code = Self.normalize(raw)
        guard code.count == 9 else { throw CommunityError(text: TL("Le code fait 8 caractères, par exemple A1B2-C3D4.", "The code is 8 characters, for example A1B2-C3D4.")) }
        _ = try await working { try await call("/cms-api/shared/join", "POST", body: ["code": code, "pseudo": pseudo], as: Ack.self) }
        try? await refresh()
        Trophies.shared.event(.joinSession)
        return code
    }

    func detail(_ code: String) async throws -> SharedDetail {
        try await call("/cms-api/shared/get?code=\(code)", as: SharedDetail.self)
    }

    func leave(_ code: String) async throws {
        _ = try await working { try await call("/cms-api/shared/leave", "POST", body: ["code": code], as: Ack.self) }
        setLink(nil, code: code)
        sessions.removeAll { $0.code == code }
    }

    func send(note: String, to code: String, pseudo: String) async throws {
        _ = try await call("/cms-api/shared/push", "POST", body: ["code": code, "pseudo": pseudo, "notes": [["text": String(note.prefix(1000)), "time": ISO.string(Date())]]], as: Ack.self)
    }

    // MARK: Envoi des prises

    func link(code: String) -> SharedLink? { links.first { $0.code == code } }
    func link(experience id: String) -> SharedLink? { links.first { $0.experienceId == id } }

    private func setLink(_ l: SharedLink?, code: String) {
        links.removeAll { $0.code == code }
        if let l { links.append(l) }
        d.set(try? JSONEncoder().encode(links), forKey: linksKey)
    }

    private static func rows(_ e: Experience, doses: Bool) -> [[String: Any]] {
        e.sortedIngestions.map { i in
            var r: [String: Any] = ["substanceName": i.substanceName, "route": i.route, "ingestionTime": ISO.string(i.ingestionTime)]
            if doses, let q = i.dose { r["dose"] = q; r["doseUnit"] = i.doseUnit }
            return r
        }
    }

    private static func digest(_ rows: [[String: Any]]) -> String {
        let data = (try? JSONSerialization.data(withJSONObject: rows, options: .sortedKeys)) ?? Data()
        return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    /// Envoie les prises d'une session du journal. Seuls le nom, la voie, l'heure (et la dose si demandé) partent.
    func share(_ e: Experience, code: String, includeDoses: Bool, auto: Bool) async throws {
        let rows = Self.rows(e, doses: includeDoses)
        _ = try await call("/cms-api/shared/push", "POST", body: ["code": code, "ingestions": rows], as: Ack.self)
        setLink(SharedLink(code: code, experienceId: e.id, includeDoses: includeDoses, auto: auto, lastSent: Date(), digest: Self.digest(rows)), code: code)
    }

    /// Retire ses prises de la session partagée (on en reste membre).
    func unshare(code: String) async throws {
        _ = try await call("/cms-api/shared/push", "POST", body: ["code": code, "ingestions": [[String: Any]]()], as: Ack.self)
        setLink(nil, code: code)
    }

    /// Après une modification du journal : met à jour les sessions pour lesquelles l'utilisateur l'a demandé.
    func journalSaved(_ journal: JournalStore) {
        guard isSignedIn, !journal.isDecoy, links.contains(where: \.auto) else { return }
        pushTask?.cancel()
        pushTask = Task { [weak journal] in
            try? await Task.sleep(for: .seconds(2))
            for l in self.links where l.auto {
                guard !Task.isCancelled, let journal, !journal.isDecoy else { continue }
                guard let e = journal.experience(id: l.experienceId) else {
                    // Session supprimée du journal : ses prises sont aussi retirées du partage.
                    try? await self.unshare(code: l.code)
                    continue
                }
                guard Self.digest(Self.rows(e, doses: l.includeDoses)) != l.digest else { continue }
                try? await self.share(e, code: l.code, includeDoses: l.includeDoses, auto: true)
            }
        }
    }

    // MARK: Récits publics

    var visibleStories: [PublicStory] { stories.filter { !hiddenStories.contains($0.id) && !hiddenAuthors.contains($0.pseudo) } }

    func loadStories() async throws {
        stories = try await call("/cms-api/stories", auth: false, as: [PublicStory].self)
        storiesLoaded = true
    }

    func publish(title: String, substance: String, text: String, pseudo: String, date: Date) async throws {
        struct R: Decodable { var id: Int? }
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"
        let r = try await working {
            try await call("/cms-api/stories", "POST", body: ["pseudo": pseudo, "title": title, "substance": substance, "storyDate": f.string(from: date), "text": String(text.prefix(8000))], as: R.self)
        }
        if let id = r.id { myStories.insert(String(id)); d.set(Array(myStories), forKey: "takologs-community-mine") }
        try? await loadStories()
    }

    func deleteStory(_ s: PublicStory) async throws {
        _ = try await call("/cms-api/stories/\(s.id)", "DELETE", as: Ack.self)
        // Le serveur répond « ok » même si le récit n'est pas à nous : on relit la liste.
        try await loadStories()
        if stories.contains(where: { $0.id == s.id }) {
            throw CommunityError(text: TL("Ce récit appartient à un autre compte.", "This story belongs to another account."))
        }
    }

    func hide(_ s: PublicStory, author: Bool) {
        if author { hiddenAuthors.insert(s.pseudo); d.set(Array(hiddenAuthors), forKey: "takologs-community-hidden-authors") }
        else { hiddenStories.insert(s.id); d.set(Array(hiddenStories), forKey: "takologs-community-hidden") }
    }
    func unhideAll() {
        hiddenStories = []; hiddenAuthors = []
        d.removeObject(forKey: "takologs-community-hidden"); d.removeObject(forKey: "takologs-community-hidden-authors")
    }
}

// MARK: - 51.9 : réseau TakoLogs (pseudo, contacts, demandes)

struct SocialPerson: Decodable, Identifiable, Hashable {
    var id: String, username: String, name: String, avatar: String
    /// 51.9 : trophées gagnés, visibles par les autres membres.
    var trophies: [String] = []
    /// 51.9.4 : date (s) de la photo de profil partagée avec les contacts ; 0 = pas de photo.
    var photoAt: Int = 0
    enum K: String, CodingKey { case user_id, username, name, avatar, trophies, photo_at }
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: K.self)
        id = c.str(.user_id); username = c.str(.username); name = c.str(.name); avatar = c.str(.avatar)
        trophies = (try? c.decode([String].self, forKey: .trophies)) ?? []
        photoAt = (try? c.decode(Int.self, forKey: .photo_at)) ?? Int(c.str(.photo_at)) ?? 0
    }
    /// Nom affiché : @pseudo, sinon le prénom du compte.
    var display: String { username.isEmpty ? (name.isEmpty ? TL("Membre", "Member") : name) : "@" + username }
}

struct SocialContacts: Decodable, Hashable {
    var friends: [SocialPerson] = [], incoming: [SocialPerson] = [], outgoing: [SocialPerson] = []
    enum K: String, CodingKey { case friends, incoming, outgoing }
    init() {}
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: K.self)
        friends = (c.list(.friends) as [Safe<SocialPerson>]).compactMap(\.v)
        incoming = (c.list(.incoming) as [Safe<SocialPerson>]).compactMap(\.v)
        outgoing = (c.list(.outgoing) as [Safe<SocialPerson>]).compactMap(\.v)
    }
}

@MainActor
final class SocialStore: ObservableObject {
    static let shared = SocialStore()
    @Published private(set) var username: String = UserDefaults.standard.string(forKey: "takologs-social-username") ?? ""
    @Published private(set) var contacts = SocialContacts()
    @Published private(set) var loaded = false
    private var seenIncoming = Set(UserDefaults.standard.stringArray(forKey: "takologs-social-seen") ?? [])

    var community: CommunityStore { .shared }

    static func message(_ code: String) -> String {
        switch code {
        case "pseudo_invalide": return TL("3 à 20 caractères : lettres minuscules, chiffres, point ou tiret bas.", "3–20 characters: lowercase letters, digits, dot or underscore.")
        case "pseudo_pris": return TL("Ce pseudo est déjà pris.", "This username is taken.")
        case "pseudo_introuvable": return TL("Aucun membre avec ce pseudo.", "No member with this username.")
        case "soi_meme": return TL("C'est toi !", "That's you!")
        default: return AccountStore.message(for: code)
        }
    }

    func refresh() async {
        guard community.isSignedIn else { return }
        struct Me: Decodable { var username: String?; var owner: Bool?; var trophies: [String]?; var photo_at: Int? }
        if let me = try? await community.socialCall("/cms-api/social/me", as: Me.self) {
            username = me.username ?? ""
            UserDefaults.standard.set(username, forKey: "takologs-social-username")
            ThemeShop.shared.setOwner(me.owner ?? false)
            if Set(me.trophies ?? []) != Set(Trophies.shared.unlocked.keys) { await syncTrophies() }
            await syncPhoto(serverAt: me.photo_at ?? 0)
        }
        if let c = try? await community.socialCall("/cms-api/social/contacts", as: SocialContacts.self) {
            let before = contacts.friends.count
            contacts = c
            loaded = true
            notifyNewRequests()
            if loaded, c.friends.count > before, before > 0 { Trophies.shared.event(.contactAdded) }
        }
    }

    /// Nouvelle demande reçue : notification locale (relevée à l'ouverture et en arrière-plan).
    private func notifyNewRequests() {
        let fresh = contacts.incoming.filter { !seenIncoming.contains($0.id) }
        guard !fresh.isEmpty else { return }
        for p in fresh {
            seenIncoming.insert(p.id)
            let c = UNMutableNotificationContent()
            c.title = TL("Demande de contact", "Contact request")
            c.body = TL("\(p.display) veut t'ajouter à ses contacts TakoLogs.", "\(p.display) wants to add you on TakoLogs.")
            c.sound = .default
            c.userInfo["link"] = "takologs://contacts"
            UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "contact-\(p.id)", content: c, trigger: nil))
        }
        UserDefaults.standard.set(Array(seenIncoming), forKey: "takologs-social-seen")
    }

    func setUsername(_ u: String) async throws {
        struct R: Decodable { var username: String? }
        let r = try await community.socialCall("/cms-api/social/username", "POST", body: ["username": u.lowercased()], as: R.self)
        username = r.username ?? u.lowercased()
        UserDefaults.standard.set(username, forKey: "takologs-social-username")
        Trophies.shared.event(.usernameSet)
    }

    func search(_ q: String) async -> [SocialPerson] {
        struct R: Decodable { var results: [SocialPerson]? }
        let enc = q.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? q
        return (try? await community.socialCall("/cms-api/social/search?q=\(enc)", as: R.self))?.results ?? []
    }

    /// Envoie une demande par pseudo ou par identifiant (membre d'une session partagée).
    @discardableResult
    func request(username: String? = nil, userId: String? = nil) async throws -> String {
        struct R: Decodable { var status: String? }
        var body: [String: Any] = [:]
        if let username { body["username"] = username }
        if let userId { body["user_id"] = userId }
        let r = try await community.socialCall("/cms-api/social/request", "POST", body: body, as: R.self)
        Trophies.shared.event(r.status == "accepted" ? .contactAdded : .contactRequest)
        await refresh()
        return r.status ?? "pending"
    }

    func respond(_ p: SocialPerson, accept: Bool) async {
        _ = try? await community.socialCall("/cms-api/social/respond", "POST", body: ["user_id": p.id, "accept": accept], as: SocialAck.self)
        if accept { Trophies.shared.event(.contactAdded) }
        await refresh()
    }

    func remove(_ p: SocialPerson) async {
        _ = try? await community.socialCall("/cms-api/social/remove", "POST", body: ["user_id": p.id], as: SocialAck.self)
        await refresh()
    }

    /// Publie la liste des trophées gagnés sur le profil (visible sur la fiche contact).
    func syncTrophies() async {
        guard community.isSignedIn else { return }
        let ids = Array(Trophies.shared.unlocked.keys).sorted()
        _ = try? await community.socialCall("/cms-api/social/trophies", "POST", body: ["ids": ids], as: SocialAck.self)
    }

    // MARK: 51.9.4 : photo de profil visible par les contacts

    private static let photoHashKey = "takologs-social-photo-hash"
    @Published private(set) var sharePhoto = UserDefaults.standard.object(forKey: "takologs-social-share-photo") as? Bool ?? true

    func setSharePhoto(_ on: Bool) async {
        sharePhoto = on
        UserDefaults.standard.set(on, forKey: "takologs-social-share-photo")
        await syncPhoto(serverAt: on ? 0 : nil, force: !on)
    }

    /// Envoie la photo (256 px) quand elle change, la retire quand on l'efface ou qu'on ne veut plus la montrer.
    /// Seuls les contacts peuvent la télécharger ; contrairement aux messages, elle n'est pas chiffrée de bout en bout.
    func syncPhoto(serverAt: Int? = nil, force: Bool = false) async {
        guard community.isSignedIn else { return }
        let d = UserDefaults.standard
        guard sharePhoto, let img = ProfileStore.shared.avatar, let jpeg = Self.photoJPEG(img) else {
            if force || d.string(forKey: Self.photoHashKey) != nil,
               (try? await community.socialCall("/cms-api/social/photo", "POST", body: ["photo": ""], as: SocialAck.self)) != nil {
                d.removeObject(forKey: Self.photoHashKey)
            }
            return
        }
        let hash = SHA256.hash(data: jpeg).map { String(format: "%02x", $0) }.joined()
        if !force, hash == d.string(forKey: Self.photoHashKey), (serverAt ?? 1) > 0 { return }
        if (try? await community.socialCall("/cms-api/social/photo", "POST", body: ["photo": jpeg.base64EncodedString()], as: SocialAck.self)) != nil {
            d.set(hash, forKey: Self.photoHashKey)
        }
    }

    static func photoJPEG(_ img: UIImage) -> Data? {
        let f = UIGraphicsImageRendererFormat(); f.scale = 1
        let out = UIGraphicsImageRenderer(size: CGSize(width: 256, height: 256), format: f).image { _ in
            img.draw(in: CGRect(x: 0, y: 0, width: 256, height: 256))
        }
        return out.jpegData(compressionQuality: 0.7)
    }

    // MARK: 51.9.4 : alertes TakoApp quand l'app est fermée (notifications web via takologs.com)

    @Published private(set) var pushDevices: Int?

    func refreshPushStatus() async {
        struct R: Decodable { var devices: Int? }
        if let r = try? await community.socialCall("/cms-api/social/push-status", as: R.self) { pushDevices = r.devices ?? 0 }
    }

    /// Lien personnel (valable 30 jours) à ouvrir dans Safari pour installer TakoApp sur l'écran d'accueil.
    func pushSetupURL() async throws -> URL {
        struct R: Decodable { var url: String? }
        let r = try await community.socialCall("/cms-api/social/push-link", "POST", body: [:], as: R.self)
        guard let s = r.url, let u = URL(string: s) else { throw NetError.invalid }
        return u
    }

    func sendPushTest() async -> Int? {
        struct R: Decodable { var sent: Int? }
        return (try? await community.socialCall("/cms-api/social/push-test", "POST", body: [:], as: R.self))?.sent
    }

    func relation(_ userId: String) -> String? {
        if contacts.friends.contains(where: { $0.id == userId }) { return "friend" }
        if contacts.outgoing.contains(where: { $0.id == userId }) { return "pending" }
        if contacts.incoming.contains(where: { $0.id == userId }) { return "incoming" }
        return nil
    }
}

struct SocialAck: Decodable {}

extension CommunityStore {
    /// Appel authentifié pour le réseau (mêmes règles d'erreur que les sessions partagées).
    func socialCall<T: Decodable>(_ path: String, _ method: String = "GET", body: [String: Any]? = nil, as t: T.Type) async throws -> T {
        try await call(path, method, body: body, as: t)
    }

    /// 51.9.4 : téléchargement brut authentifié (photo de profil d'un contact). nil si absent ou refusé.
    func socialData(_ path: String) async -> Data? {
        guard let token, let url = URL(string: Self.base + path),
              let (data, status) = try? await jsonRequest(url, method: "GET", bearer: token, timeout: 20),
              status == 200 else { return nil }
        return data
    }
}
