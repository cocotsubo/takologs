import CryptoKit
import Foundation
import SwiftUI
import UIKit
import UserNotifications

// MARK: - 51.9.1 : TakoApp, la messagerie privée chiffrée de bout en bout
//
// Chaque appareil garde une clé privée X25519 dans le Trousseau et publie sa clé publique.
// Un message est chiffré avec une clé de conversation dérivée (HKDF) de l'accord de clés
// entre les deux correspondants, puis scellé en ChaChaPoly. Le serveur ne stocke que le chiffré
// (60 jours au plus) : il ne peut lire ni les messages ni les pièces jointes.
// L'historique déchiffré est gardé sur l'iPhone (protection de fichier, hors iCloud).
//
// Limites assumées, dites à l'utilisateur dans l'écran Sécurité :
//   • une clé par appareil : changer d'iPhone rend illisibles les anciens messages chiffrés ;
//   • l'empreinte des clés se compare de vive voix (pas de vérification automatique) ;
//   • la réception se fait par relève (app ouverte, toutes les 5 s dans une conversation,
//     et en arrière-plan), pas en push.

private extension KeyedDecodingContainer {
    /// Valeur texte tolérante (le serveur renvoie parfois des nombres).
    func chatStr(_ k: Key) -> String {
        if let s = ((try? decodeIfPresent(String.self, forKey: k)) ?? nil) { return s }
        if let i = ((try? decodeIfPresent(Int.self, forKey: k)) ?? nil) { return String(i) }
        if let d = ((try? decodeIfPresent(Double.self, forKey: k)) ?? nil) { return String(d) }
        return ""
    }
}

struct ChatMessage: Identifiable, Hashable, Codable {
    var id: Int
    var sender: String
    var recipient: String
    var kind: String        // text | photo | file (les « reaction » ne sont pas gardées comme messages)
    var name: String
    var date: Date
    /// Contenu déchiffré : texte, ou nom d'origine pour une pièce jointe.
    var text: String = ""
    /// Fichier local déchiffré (photo / fichier).
    var fileName: String?
    var failed = false
    var readAt: Date?
    /// 51.9.2 : réactions, par identifiant d'auteur → emoji (une réaction par personne, comme WhatsApp).
    var reactions: [String: String]?

    var isPhoto: Bool { kind == "photo" }
    var isFile: Bool { kind == "file" }
    /// 60.0 : message vocal (AAC chiffré) et session partagée (résumé JSON chiffré).
    var isVoice: Bool { kind == "voice" }
    var isSession: Bool { kind == "session" }
    /// Durée d'un vocal, lue dans son nom (« vocal-37.m4a »).
    var voiceDuration: Int {
        let digits = name.split(separator: "-").last.map { $0.prefix { $0.isNumber } } ?? ""
        return Int(digits) ?? 0
    }

    /// Réactions regroupées pour l'affichage : emoji et nombre, dans un ordre stable.
    var reactionSummary: [(emoji: String, count: Int)] {
        let all = (reactions ?? [:]).values.filter { !$0.isEmpty }
        let counts = Dictionary(all.map { ($0, 1) }, uniquingKeysWith: +)
        return counts.sorted { $0.value == $1.value ? $0.key < $1.key : $0.value > $1.value }.map { ($0.key, $0.value) }
    }
    var fileURL: URL? { fileName.map { ChatStore.mediaFolder.appendingPathComponent($0) } }

    /// Aperçu d'une ligne pour la liste des conversations.
    var preview: String {
        if failed { return TL("Message illisible", "Unreadable message") }
        if isPhoto { return "📷 " + TL("Photo", "Photo") }
        if isFile { return "📎 " + (name.isEmpty ? TL("Fichier", "File") : name) }
        if isVoice { return "🎤 " + TL("Message vocal", "Voice message") + (voiceDuration > 0 ? " (\(voiceDuration / 60):\(String(format: "%02d", voiceDuration % 60)))" : "") }
        if isSession { return "📊 " + TL("Session partagée", "Shared session") + (SharedSessionCard.decode(text).map { " : " + $0.title } ?? "") }
        return text
    }
}

private struct RawMessage: Decodable {
    var id = 0, sender = "", recipient = "", kind = "text", name = "", body = ""
    var created_at: Double = 0, read_at: Double = 0
    enum K: String, CodingKey { case id, sender, recipient, kind, name, body, created_at, read_at }
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: K.self)
        id = Int(c.chatStr(.id)) ?? Int(Double(c.chatStr(.id)) ?? 0)
        sender = c.chatStr(.sender); recipient = c.chatStr(.recipient)
        kind = c.chatStr(.kind); name = c.chatStr(.name); body = c.chatStr(.body)
        created_at = Double(c.chatStr(.created_at)) ?? 0
        read_at = Double(c.chatStr(.read_at)) ?? 0
    }
}

/// Clés et chiffrement.
enum ChatCrypto {
    private static let privKey = "takologs-chat-private-key"

    /// Clé privée de cet appareil (créée au premier usage).
    static func myKey() -> Curve25519.KeyAgreement.PrivateKey {
        if let s = Keychain.get(privKey), let d = Data(base64Encoded: s),
           let k = try? Curve25519.KeyAgreement.PrivateKey(rawRepresentation: d) { return k }
        let k = Curve25519.KeyAgreement.PrivateKey()
        Keychain.set(k.rawRepresentation.base64EncodedString(), for: privKey)
        return k
    }

    static var myPublicKey: String { myKey().publicKey.rawRepresentation.base64EncodedString() }

    /// Empreinte lisible d'une clé publique (à comparer de vive voix).
    static func fingerprint(_ base64: String) -> String {
        guard let d = Data(base64Encoded: base64) else { return "—" }
        let hex = SHA256.hash(data: d).prefix(8).map { String(format: "%02X", $0) }.joined()
        var groups: [String] = []
        var i = hex.startIndex
        while i < hex.endIndex {
            let j = hex.index(i, offsetBy: 4, limitedBy: hex.endIndex) ?? hex.endIndex
            groups.append(String(hex[i..<j])); i = j
        }
        return groups.joined(separator: " ")
    }

    /// Clé symétrique d'une conversation, dérivée de l'accord X25519 (identique des deux côtés).
    static func conversationKey(peerPublicKey: String) throws -> SymmetricKey {
        guard let raw = Data(base64Encoded: peerPublicKey),
              let peer = try? Curve25519.KeyAgreement.PublicKey(rawRepresentation: raw) else {
            throw TakoWeb.Failure(code: "cle_invalide")
        }
        let shared = try myKey().sharedSecretFromKeyAgreement(with: peer)
        return shared.hkdfDerivedSymmetricKey(using: SHA256.self, salt: Data("takologs-chat-v1".utf8),
                                              sharedInfo: Data(), outputByteCount: 32)
    }

    static func seal(_ data: Data, key: SymmetricKey) throws -> String {
        try ChaChaPoly.seal(data, using: key).combined.base64EncodedString()
    }

    static func open(_ base64: String, key: SymmetricKey) throws -> Data {
        guard let d = Data(base64Encoded: base64) else { throw TakoWeb.Failure(code: "message_illisible") }
        return try ChaChaPoly.open(try ChaChaPoly.SealedBox(combined: d), using: key)
    }
}

@MainActor
final class ChatStore: ObservableObject {
    static let shared = ChatStore()
    static let appName = "TakoApp"
    static let maxAttachment = 600_000

    /// Messages déchiffrés par identifiant de contact, du plus ancien au plus récent.
    @Published private(set) var threads: [String: [ChatMessage]] = [:]
    @Published private(set) var unread: [String: Int] = [:]
    @Published private(set) var sending = false
    @Published var lastError: String?
    /// 51.9.2 : discussion affichée à l'écran (pas de notification pour elle).
    var openPeer: String?
    /// Réactions proposées (appui long), dans l'ordre de la palette.
    static let quickReactions = ["❤️", "😂", "😮", "😢", "🙏", "👍"]
    private var foregroundPoll: Task<Void, Never>?
    /// 51.9.4 : durée (s) pendant laquelle l'app se dit « ouverte » au serveur : il n'envoie pas d'alerte web en double.
    private var appActiveFor = 0
    /// 51.9.3 : temps de grâce accordé par iOS juste après la sortie de l'app.
    private var graceTask: UIBackgroundTaskIdentifier = .invalid

    private var keys: [String: SymmetricKey] = [:]
    private var pubKeys: [String: String] = [:]
    private var lastSeenId = UserDefaults.standard.integer(forKey: "takologs-chat-last-id")
    private var fetchedUpTo = UserDefaults.standard.integer(forKey: "takologs-chat-fetched")
    private var publishedKey = UserDefaults.standard.string(forKey: "takologs-chat-pub") ?? ""
    private var refreshing = false

    private var community: CommunityStore { .shared }
    var me: String { community.user?.id ?? "" }
    var totalUnread: Int { unread.values.reduce(0, +) }

    private init() { loadCache() }

    /// Dossier de TakoApp (historique et pièces jointes déchiffrées), hors sauvegarde iCloud.
    nonisolated static var mediaFolder: URL {
        var u = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("ChatMedia", isDirectory: true)
        if !FileManager.default.fileExists(atPath: u.path) {
            try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
            var v = URLResourceValues(); v.isExcludedFromBackup = true
            try? u.setResourceValues(v)
        }
        return u
    }

    private static var cacheURL: URL { mediaFolder.appendingPathComponent("threads.json") }

    /// Conversations triées par dernier message (les plus récentes en haut).
    func conversations(with people: [SocialPerson]) -> [SocialPerson] {
        people.sorted { a, b in
            let da = threads[a.id]?.last?.date ?? .distantPast
            let db = threads[b.id]?.last?.date ?? .distantPast
            return da == db ? a.display < b.display : da > db
        }
    }

    // MARK: Historique local

    private func loadCache() {
        guard let d = try? Data(contentsOf: Self.cacheURL),
              let t = try? JSONDecoder().decode([String: [ChatMessage]].self, from: d) else { return }
        threads = t
    }

    private func saveCache() {
        guard let d = try? JSONEncoder().encode(threads) else { return }
        try? d.write(to: Self.cacheURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    /// Fusionne des messages dans un fil (sans doublon, triés).
    private func merge(_ list: [ChatMessage], into peer: String) {
        var byId = Dictionary((threads[peer] ?? []).map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        for m in list {
            if let old = byId[m.id], !old.failed, m.failed { continue }
            var m = m
            if let old = byId[m.id], m.readAt == nil { m.readAt = old.readAt }
            if let old = byId[m.id], m.reactions == nil { m.reactions = old.reactions }
            byId[m.id] = m
        }
        threads[peer] = byId.values.sorted { $0.id < $1.id }
    }

    // MARK: Clés

    /// Publie la clé publique de cet appareil (une fois, et à chaque changement).
    func publishKeyIfNeeded() async {
        guard community.isSignedIn else { return }
        let mine = ChatCrypto.myPublicKey
        guard mine != publishedKey else { return }
        if (try? await community.socialCall("/cms-api/social/key", "POST", body: ["pubkey": mine], as: SocialAck.self)) != nil {
            publishedKey = mine
            UserDefaults.standard.set(mine, forKey: "takologs-chat-pub")
        }
    }

    func publicKey(of userId: String, fresh: Bool = false) async -> String? {
        if !fresh, let k = pubKeys[userId] { return k }
        struct R: Decodable { var pubkey: String? }
        guard let r = try? await community.socialCall("/cms-api/social/key?user_id=\(userId)", as: R.self),
              let k = r.pubkey, !k.isEmpty else { return pubKeys[userId] }
        if pubKeys[userId] != k { keys[userId] = nil }
        pubKeys[userId] = k
        return k
    }

    func fingerprint(of userId: String) -> String? { pubKeys[userId].map(ChatCrypto.fingerprint) }

    private func key(for userId: String, fresh: Bool = false) async -> SymmetricKey? {
        if !fresh, let k = keys[userId] { return k }
        guard let pub = await publicKey(of: userId, fresh: fresh),
              let k = try? ChatCrypto.conversationKey(peerPublicKey: pub) else { return nil }
        keys[userId] = k
        return k
    }

    // MARK: Envoi

    func send(text: String, to userId: String) async {
        let body = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty else { return }
        await send(data: Data(body.utf8), kind: "text", name: "", to: userId)
    }

    /// Photo réduite (1600 px max, JPEG) avant chiffrement, pour rester sous la limite.
    func send(photo data: Data, to userId: String) async {
        guard let img = UIImage(data: data) else { lastError = TL("Image illisible.", "Unreadable image."); return }
        var side: CGFloat = 1600, quality: CGFloat = 0.72
        var out = Self.jpeg(img, maxSide: side, quality: quality)
        while (out?.count ?? .max) > Self.maxAttachment, side > 500 {
            side *= 0.8; quality = max(0.45, quality - 0.08)
            out = Self.jpeg(img, maxSide: side, quality: quality)
        }
        guard let jpg = out else { lastError = TL("Image illisible.", "Unreadable image."); return }
        await send(data: jpg, kind: "photo", name: "photo.jpg", to: userId)
    }

    private static func jpeg(_ img: UIImage, maxSide: CGFloat, quality: CGFloat) -> Data? {
        let s = img.size
        guard s.width > 0, s.height > 0 else { return nil }
        let scale = min(1, maxSide / max(s.width, s.height))
        let size = CGSize(width: (s.width * scale).rounded(), height: (s.height * scale).rounded())
        let fmt = UIGraphicsImageRendererFormat(); fmt.scale = 1
        let r = UIGraphicsImageRenderer(size: size, format: fmt).image { _ in img.draw(in: CGRect(origin: .zero, size: size)) }
        return r.jpegData(compressionQuality: quality)
    }

    func send(file url: URL, to userId: String) async {
        let needs = url.startAccessingSecurityScopedResource()
        defer { if needs { url.stopAccessingSecurityScopedResource() } }
        guard let d = try? Data(contentsOf: url) else {
            lastError = TL("Fichier illisible.", "Unreadable file.")
            return
        }
        await send(data: d, kind: "file", name: url.lastPathComponent, to: userId)
    }

    /// 51.9.2 : réagit à un message (emoji vide = retirer sa réaction). La réaction est chiffrée comme un message.
    /// Retoucher la même réaction la retire, comme dans WhatsApp.
    func react(_ emoji: String, to m: ChatMessage, peer: String) async {
        guard !me.isEmpty, !m.failed else { return }
        let current = m.reactions?[me] ?? ""
        let next = current == emoji ? "" : emoji
        // Affichage immédiat, avant la réponse du serveur.
        if let i = threads[peer]?.firstIndex(where: { $0.id == m.id }) {
            var r = threads[peer]?[i].reactions ?? [:]
            r[me] = next.isEmpty ? nil : next
            threads[peer]?[i].reactions = r.isEmpty ? nil : r
            saveCache()
        }
        Haptics.tap()
        guard let payload = try? JSONSerialization.data(withJSONObject: ["t": m.id, "e": next]) else { return }
        await send(data: payload, kind: "reaction", name: "", to: peer, quiet: true)
    }

    // MARK: 60.0 : vocaux, sessions, appels

    /// Message vocal enregistré (AAC). La durée voyage dans le nom, chiffré comme les autres noms de fichiers.
    func send(voice url: URL, duration: Int, to userId: String) async {
        guard let d = try? Data(contentsOf: url) else { lastError = TL("Enregistrement illisible.", "Unreadable recording."); return }
        await send(data: d, kind: "voice", name: "vocal-\(max(1, duration)).m4a", to: userId)
    }

    /// Résumé d'une session (titre, horaires, prises), chiffré de bout en bout comme un message.
    func send(session card: SharedSessionCard, to userId: String) async {
        guard let d = try? JSONEncoder().encode(card) else { return }
        await send(data: d, kind: "session", name: "", to: userId)
    }

    /// Signalisation d'un appel (offre, réponse, fin), chiffrée. Seul « ring:audio / ring:video » est lisible
    /// par le serveur, pour faire sonner l'autre téléphone.
    @discardableResult
    func sendCall(_ object: [String: Any], ring: String = "", to userId: String) async -> Bool {
        guard let d = try? JSONSerialization.data(withJSONObject: object) else { return false }
        return await send(data: d, kind: "call", name: ring, to: userId, quiet: true, clearName: true, refreshAfter: false)
    }

    /// Appels qui sonnent pour moi (moins de 50 s).
    func pendingRings() async -> [(id: Int, user: String, video: Bool, at: Date)] {
        struct G: Decodable {
            var id = 0, user_id = "", video = false, created_at: Double = 0
            enum K: String, CodingKey { case id, user_id, video, created_at }
            init(from d: Decoder) throws {
                let c = try d.container(keyedBy: K.self)
                id = Int(c.chatStr(.id)) ?? 0; user_id = c.chatStr(.user_id)
                video = (try? c.decode(Bool.self, forKey: .video)) ?? false
                created_at = Double(c.chatStr(.created_at)) ?? 0
            }
        }
        struct R: Decodable { var rings: [G]? }
        guard community.isSignedIn, let r = try? await community.socialCall("/cms-api/social/ring", as: R.self) else { return [] }
        return (r.rings ?? []).map { ($0.id, $0.user_id, $0.video, Date(timeIntervalSince1970: $0.created_at)) }
    }

    @discardableResult
    private func send(data: Data, kind: String, name: String, to userId: String, quiet: Bool = false,
                      clearName: Bool = false, refreshAfter: Bool = true) async -> Bool {
        guard data.count <= Self.maxAttachment else {
            lastError = TL("Fichier trop lourd : 600 Ko maximum.", "File too large: 600 KB maximum.")
            return false
        }
        await publishKeyIfNeeded()
        guard let k = await key(for: userId, fresh: true) else {
            lastError = TL("Cette personne n'a pas encore ouvert \(Self.appName) sur la dernière version de l'app. Le message n'est pas parti.",
                           "This person hasn't opened \(Self.appName) on the latest app version yet. The message wasn't sent.")
            return false
        }
        if !quiet { sending = true }
        defer { if !quiet { sending = false } }
        do {
            let sealed = try ChatCrypto.seal(data, key: k)
            // 51.9.2 : le nom d'origine d'une pièce jointe est chiffré lui aussi (le serveur ne voyait que lui en clair).
            // 56 octets au plus : une fois scellé et en base64 (« enc: » compris), il tient dans les 120 caractères du serveur.
            var shortName = name
            while shortName.utf8.count > 56 { shortName.removeLast() }
            let sealedName = name.isEmpty || clearName ? name : "enc:" + (try ChatCrypto.seal(Data(shortName.utf8), key: k))
            _ = try await community.socialCall("/cms-api/social/send", "POST",
                                               body: ["user_id": userId, "kind": kind, "name": sealedName, "body": sealed], as: SocialAck.self)
            if !quiet { Haptics.tap() }
            if refreshAfter { await refresh(with: userId, force: true) }
            return true
        } catch {
            if kind != "call" { lastError = error.localizedDescription }
            return false
        }
    }

    /// Supprime un message : pour tout le monde si c'est le mien, sinon seulement sur cet iPhone.
    func delete(_ m: ChatMessage, peer: String) async {
        if m.sender == me {
            _ = try? await community.socialCall("/cms-api/social/delete-message", "POST", body: ["id": m.id], as: SocialAck.self)
        }
        hidden.insert(m.id)
        threads[peer]?.removeAll { $0.id == m.id }
        if let u = m.fileURL { try? FileManager.default.removeItem(at: u) }
        saveCache()
    }

    /// Messages effacés localement (ne reviennent pas à la relève suivante).
    private var hidden: Set<Int> {
        get { Set(UserDefaults.standard.array(forKey: "takologs-chat-hidden") as? [Int] ?? []) }
        set { UserDefaults.standard.set(Array(newValue), forKey: "takologs-chat-hidden") }
    }

    /// Efface la conversation sur cet appareil.
    func clear(peer: String) {
        let list = threads[peer] ?? []
        hidden.formUnion(list.map(\.id))
        for m in list { if let u = m.fileURL { try? FileManager.default.removeItem(at: u) } }
        threads[peer] = []
        saveCache()
    }

    // MARK: Réception

    /// Relève une conversation (ou toutes, pour la liste, les badges et les notifications).
    func refresh(with userId: String? = nil, force: Bool = false) async {
        guard community.isSignedIn else { return }
        if refreshing && !force { return }
        refreshing = true; defer { refreshing = false }
        await publishKeyIfNeeded()
        struct R: Decodable { var messages: [RawMessage]? }
        // 51.9.2 : `known` = dernier message déjà déchiffré ici. Le serveur renvoie les plus anciens sans leur
        // chiffré : la relève toutes les 5 s ne retélécharge plus les photos, seulement l'état « lu » et les nouveautés.
        // Une discussion : dernier message déchiffré de ce fil. Relève générale : dernier identifiant reçu par une
        // relève générale (un fil ouvert peut avoir avancé plus loin que les autres, qui n'ont pas encore été relus).
        let scope = userId.map { [$0] } ?? Array(threads.keys)
        let localMax = scope.flatMap { threads[$0] ?? [] }.filter { !$0.failed }.map(\.id).max() ?? 0
        let knownMax = userId == nil ? min(fetchedUpTo, localMax) : localMax
        var path = "/cms-api/social/messages?limit=150&known=\(knownMax)"
        if let userId { path += "&user_id=\(userId)" }
        guard let r = try? await community.socialCall(path, as: R.self), let raw = r.messages else { return }
        let me = self.me
        let hidden = self.hidden
        var byPeer: [String: [ChatMessage]] = [:]
        var reactionsIn: [(peer: String, target: Int, author: String, emoji: String)] = []
        var retried = Set<String>()
        var callSignals: [(object: [String: Any], peer: String, id: Int)] = []
        for m in raw where !hidden.contains(m.id) {
            let peer = m.sender == me ? m.recipient : m.sender
            let read = m.read_at > 0 ? Date(timeIntervalSince1970: m.read_at) : nil
            // Réaction : appliquée au message visé, jamais affichée comme une bulle.
            if m.kind == "reaction" {
                guard !m.body.isEmpty, let k = await key(for: peer),
                      let d = try? ChatCrypto.open(m.body, key: k),
                      let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else { continue }
                let target = (o["t"] as? Int) ?? Int("\(o["t"] ?? "")") ?? 0
                if target > 0 { reactionsIn.append((peer, target, m.sender, String(describing: o["e"] ?? ""))) }
                continue
            }
            // 60.0 : signalisation d'appel, transmise au gestionnaire d'appels, jamais affichée en bulle.
            if m.kind == "call" {
                guard m.sender != me, !m.body.isEmpty, Date().timeIntervalSince1970 - m.created_at < 90,
                      let k = await key(for: peer), let d = try? ChatCrypto.open(m.body, key: k),
                      let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else { continue }
                callSignals.append((o, peer, m.id))
                continue
            }
            // Déjà déchiffré : on ne met à jour que l'état « lu ».
            if var known = threads[peer]?.first(where: { $0.id == m.id }), !known.failed {
                known.readAt = read ?? known.readAt
                byPeer[peer, default: []].append(known)
                continue
            }
            // Chiffré retiré par le serveur (déjà vu ici, mais effacé de ce téléphone entre-temps) : on passe.
            if m.body.isEmpty { continue }
            var msg = ChatMessage(id: m.id, sender: m.sender, recipient: m.recipient, kind: m.kind, name: m.name,
                                  date: Date(timeIntervalSince1970: m.created_at), readAt: read)
            var data: Data?
            if let k = await key(for: peer) { data = try? ChatCrypto.open(m.body, key: k) }
            // La clé du correspondant a pu changer (réinstallation) : on la relit une fois.
            if data == nil, !retried.contains(peer) {
                retried.insert(peer)
                if let k = await key(for: peer, fresh: true) { data = try? ChatCrypto.open(m.body, key: k) }
            }
            // Nom de pièce jointe chiffré (« enc:… ») ; les anciens messages l'avaient en clair.
            var plainName = m.name
            if m.name.hasPrefix("enc:"), let k = await key(for: peer),
               let d = try? ChatCrypto.open(String(m.name.dropFirst(4)), key: k), let n = String(data: d, encoding: .utf8) {
                plainName = n
            } else if m.name.hasPrefix("enc:") {
                plainName = m.kind == "photo" ? "photo.jpg" : TL("Fichier", "File")
            }
            msg.name = plainName
            if let data {
                if m.kind == "text" || m.kind == "session" {
                    msg.text = String(data: data, encoding: .utf8) ?? ""
                } else {
                    // Extension nettoyée (le nom vient du correspondant) : lettres et chiffres seulement.
                    let ext = String((plainName as NSString).pathExtension.filter { $0.isASCII && ($0.isLetter || $0.isNumber) }.prefix(8))
                    let file = "\(m.id).\(ext.isEmpty ? (m.kind == "photo" ? "jpg" : m.kind == "voice" ? "m4a" : "dat") : ext)"
                    let url = Self.mediaFolder.appendingPathComponent(file)
                    if !FileManager.default.fileExists(atPath: url.path) {
                        try? data.write(to: url, options: .completeFileProtectionUntilFirstUserAuthentication)
                    }
                    msg.fileName = file
                    msg.text = plainName
                }
            } else {
                msg.failed = true
                msg.text = TL("Message illisible sur cet appareil (clé différente).", "Unreadable on this device (different key).")
            }
            byPeer[peer, default: []].append(msg)
        }
        for (peer, list) in byPeer { merge(list, into: peer) }
        if !callSignals.isEmpty { CallCenter.shared.receive(callSignals) }
        if userId == nil, let top = raw.map(\.id).max(), top > fetchedUpTo {
            fetchedUpTo = top
            UserDefaults.standard.set(top, forKey: "takologs-chat-fetched")
        }
        // Réactions, dans l'ordre d'arrivée : la plus récente de chaque personne gagne.
        for r in reactionsIn {
            guard let i = threads[r.peer]?.firstIndex(where: { $0.id == r.target }) else { continue }
            var map = threads[r.peer]?[i].reactions ?? [:]
            map[r.author] = r.emoji.isEmpty ? nil : r.emoji
            threads[r.peer]?[i].reactions = map.isEmpty ? nil : map
        }
        // Messages supprimés par leur auteur : retirés aussi d'ici (dans la fenêtre relue).
        let regular = raw.filter { $0.kind != "reaction" && $0.kind != "call" }
        if let userId, let minId = regular.map(\.id).min(), raw.count < 150 {
            let alive = Set(regular.map(\.id))
            threads[userId]?.removeAll { $0.id >= minId && !alive.contains($0.id) && $0.sender == userId }
        }
        saveCache()
        await refreshUnread(notify: userId == nil)
    }

    // MARK: Relève au premier plan

    /// 51.9.2 : tant que l'app est ouverte, relève les nouveaux messages toutes les 15 s pour notifier
    /// sans attendre la prochaine ouverture (pas de push APNs). Arrêtée en arrière-plan.
    func startForegroundPolling() {
        endGrace()
        appActiveFor = 20
        foregroundPoll?.cancel()
        foregroundPoll = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(15))
                if Task.isCancelled { break }
                await self?.refresh()
            }
        }
    }

    func stopForegroundPolling() {
        foregroundPoll?.cancel()
        foregroundPoll = nil
        appActiveFor = 0
    }

    /// 51.9.3 : en quittant l'app, iOS laisse encore une trentaine de secondes. On continue de relever les messages
    /// pendant ce temps : une réponse arrive souvent juste après qu'on a posé le téléphone.
    func backgroundGrace() {
        stopForegroundPolling()
        guard graceTask == .invalid else { return }
        graceTask = UIApplication.shared.beginBackgroundTask(withName: "takoapp-grace") { [weak self] in
            MainActor.assumeIsolated { self?.endGrace() }
        }
        foregroundPoll = Task { @MainActor [weak self] in
            for i in 0..<3 {
                try? await Task.sleep(for: .seconds(8))
                if Task.isCancelled { return }
                // Dernier relevé : le serveur reprend aussitôt les alertes web.
                self?.appActiveFor = i < 2 ? 10 : 0
                await self?.refresh()
            }
            self?.endGrace()
        }
    }

    private func endGrace() {
        guard graceTask != .invalid else { return }
        UIApplication.shared.endBackgroundTask(graceTask)
        graceTask = .invalid
    }

    func refreshUnread(notify: Bool) async {
        struct U: Decodable {
            var user_id = ""; var count = 0; var last_id = 0
            enum K: String, CodingKey { case user_id, count, last_id }
            init(from d: Decoder) throws {
                let c = try d.container(keyedBy: K.self)
                user_id = c.chatStr(.user_id)
                count = Int(c.chatStr(.count)) ?? 0
                last_id = Int(c.chatStr(.last_id)) ?? 0
            }
        }
        struct R: Decodable { var unread: [U]? }
        guard let r = try? await community.socialCall("/cms-api/social/unread?app=1&for=\(appActiveFor)&hide=\(AppLock.shared.prefs.hideNotificationContent ? 1 : 0)", as: R.self), let list = r.unread else { return }
        var counts = Dictionary(list.map { ($0.user_id, $0.count) }, uniquingKeysWith: +)
        // La discussion affichée est lue au fil de l'eau : pas de pastille pour elle.
        if let openPeer { counts[openPeer] = nil }
        unread = counts
        // Pastille de l'icône de l'app = messages non lus (comme une messagerie).
        try? await UNUserNotificationCenter.current().setBadgeCount(totalUnread)
        let newest = list.map(\.last_id).max() ?? 0
        let wasSeen = lastSeenId
        if newest > lastSeenId { lastSeenId = newest; UserDefaults.standard.set(newest, forKey: "takologs-chat-last-id") }
        // Premier relevé : on prend le repère sans notifier d'un coup tout l'historique non lu.
        // 51.9.3 : le repère est marqué pris même s'il n'y avait aucun non-lu ; avant, le tout premier message
        // reçu après une boîte vide ne sonnait jamais.
        let ready = UserDefaults.standard.bool(forKey: "takologs-chat-notify-ready")
        if !ready { UserDefaults.standard.set(true, forKey: "takologs-chat-notify-ready") }
        guard notify, ready || wasSeen > 0 else { return }
        for u in list where u.last_id > wasSeen && u.user_id != openPeer {
            await notifyNewMessages(from: u.user_id, count: u.count, since: wasSeen, lastId: u.last_id)
        }
    }

    /// Notification locale d'un contact, avec l'aperçu déchiffré sur l'iPhone (le serveur ne voit jamais le texte).
    func notifyNewMessages(from peer: String, count: Int, since: Int, lastId: Int) async {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional
                || settings.authorizationStatus == .ephemeral else { return }
        let who = SocialStore.shared.contacts.friends.first { $0.id == peer }
        let fresh = (threads[peer] ?? []).filter { $0.id > since && $0.sender == peer }
        let c = UNMutableNotificationContent()
        c.title = who?.display ?? Self.appName
        if let last = fresh.last, !last.failed {
            c.body = fresh.count > 1 ? "\(last.preview)\n" + TL("+\(fresh.count - 1) autre(s) message(s)", "+\(fresh.count - 1) more") : last.preview
        } else {
            c.body = count > 1 ? TL("\(count) nouveaux messages", "\(count) new messages") : TL("Nouveau message", "New message")
        }
        c.subtitle = Self.appName
        // Réglage « Masquer le contenu des notifications » (Sécurité) : ni nom ni texte sur l'écran verrouillé.
        if AppLock.shared.prefs.hideNotificationContent {
            c.title = Self.appName
            c.subtitle = ""
            c.body = TL("Nouveau message", "New message")
        }
        c.sound = .default
        c.threadIdentifier = "takoapp-\(peer)"
        c.userInfo["link"] = "takologs://messages?user=\(peer)"
        c.userInfo["kind"] = "message"
        c.userInfo["peer"] = peer
        if #available(iOS 15.0, *) { c.interruptionLevel = .active; c.relevanceScore = 0.8 }
        // Une seule notification par discussion : la nouvelle remplace la précédente.
        center.removeDeliveredNotifications(withIdentifiers: ["takoapp-\(peer)"])
        try? await center.add(UNNotificationRequest(identifier: "takoapp-\(peer)", content: c, trigger: nil))
    }

    /// À l'ouverture d'une discussion : retire ses notifications et met à jour la pastille.
    func didOpen(peer: String?) {
        openPeer = peer
        guard let peer else { return }
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: ["takoapp-\(peer)"])
        unread[peer] = nil
        Task { try? await UNUserNotificationCenter.current().setBadgeCount(totalUnread) }
    }

    /// Session partagée en cours d'un contact (pour la suivre en direct).
    func presence(_ userId: String) async -> (code: String, title: String)? {
        struct S: Decodable {
            var code = ""; var title = ""
            enum K: String, CodingKey { case code, title }
            init(from d: Decoder) throws { let c = try d.container(keyedBy: K.self); code = c.chatStr(.code); title = c.chatStr(.title) }
        }
        struct R: Decodable { var session: S? }
        guard let r = try? await community.socialCall("/cms-api/social/presence?user_id=\(userId)", as: R.self),
              let s = r.session, !s.code.isEmpty else { return nil }
        return (s.code, s.title)
    }
}
