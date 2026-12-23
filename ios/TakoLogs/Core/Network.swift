import Foundation
import Security
import CommonCrypto
import SwiftUI
import UIKit

// MARK: - Configuration serveur

enum ServerConfig {
    static let key = "takologs-server-url"
    static let detectedKey = "takologs-server-detected"
    static let defaultURL = "https://www.takologs.com"
    /// Adresses essayées automatiquement si celle choisie ne répond pas.
    static let candidates = ["https://www.takologs.com", "https://takologs.com", "https://takohelp.com", "https://www.takohelp.com"]

    static var baseURL: URL {
        let s = UserDefaults.standard.string(forKey: key) ?? UserDefaults.standard.string(forKey: detectedKey) ?? defaultURL
        return URL(string: s.trimmingCharacters(in: CharacterSet(charactersIn: "/ ")) + "/") ?? URL(string: defaultURL + "/")!
    }
    static func endpoint(_ file: String) -> URL { baseURL.appendingPathComponent(file) }

    /// Teste une adresse : auth-api.php doit répondre du JSON (même une erreur « invalid_session »).
    static func probe(_ base: String) async -> Bool {
        guard let url = URL(string: base.trimmingCharacters(in: CharacterSet(charactersIn: "/ ")) + "/auth-api.php?action=session&token=probe") else { return false }
        var req = URLRequest(url: url, timeoutInterval: 8)
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        guard let (data, _) = try? await URLSession.shared.data(for: req),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return false }
        return obj["ok"] != nil
    }

    /// Trouve un serveur TakoLogs qui répond (adresse personnalisée d'abord), et le mémorise.
    @discardableResult
    static func detect() async -> String? {
        var list = candidates
        if let custom = UserDefaults.standard.string(forKey: key) { list.insert(custom, at: 0) }
        for c in list where await probe(c) {
            UserDefaults.standard.set(c, forKey: detectedKey)
            if UserDefaults.standard.string(forKey: key) != nil && UserDefaults.standard.string(forKey: key) != c {
                UserDefaults.standard.removeObject(forKey: key)
            }
            return c
        }
        return nil
    }
}

/// Conserve POST + corps lors d'une redirection (http → https, sans www → www…).
final class KeepMethodRedirect: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest) async -> URLRequest? {
        guard let original = task.originalRequest, var r = Optional(request) else { return request }
        r.httpMethod = original.httpMethod
        r.httpBody = original.httpBody
        for (k, v) in original.allHTTPHeaderFields ?? [:] { r.setValue(v, forHTTPHeaderField: k) }
        return r
    }
}

enum NetError: LocalizedError {
    case server(String)
    case invalid
    case http(Int, String)
    case unreachable
    var errorDescription: String? {
        switch self {
        case .server(let code): return AccountStore.message(for: code)
        case .invalid: return T("login.errUnexpected")
        case .http(let code, let snippet):
            return TL("Le serveur a répondu autre chose que prévu (HTTP \(code)). Vérifie l’adresse dans Réglages › Serveur. ",
                      "The server answered unexpectedly (HTTP \(code)). Check the address in Settings › Server. ") + snippet
        case .unreachable:
            return TL("Impossible de joindre le serveur TakoLogs. Vérifie ta connexion, ou l’adresse dans Réglages › Serveur.",
                      "Can’t reach the TakoLogs server. Check your connection, or the address in Settings › Server.")
        }
    }
}

func jsonRequest(_ url: URL, method: String = "POST", body: [String: Any]? = nil, rawBody: Data? = nil, bearer: String? = nil, timeout: TimeInterval = 25) async throws -> (Data, Int) {
    var req = URLRequest(url: url, timeoutInterval: timeout)
    req.httpMethod = method
    req.setValue("application/json", forHTTPHeaderField: "Content-Type")
    req.setValue("application/json", forHTTPHeaderField: "Accept")
    req.setValue("TakoLogs-iOS/1.0", forHTTPHeaderField: "User-Agent")
    if let bearer { req.setValue("Bearer \(bearer)", forHTTPHeaderField: "Authorization") }
    if let rawBody { req.httpBody = rawBody }
    else if let body { req.httpBody = try JSONSerialization.data(withJSONObject: body) }
    let (data, resp) = try await URLSession.shared.data(for: req, delegate: KeepMethodRedirect())
    return (data, (resp as? HTTPURLResponse)?.statusCode ?? 0)
}

// MARK: - Trousseau (jeton de session)

enum Keychain {
    private static let service = "com.takohelp.takologs"
    static func set(_ value: String, for key: String) {
        let data = Data(value.utf8)
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: key]
        SecItemDelete(q as CFDictionary)
        var add = q
        add[kSecValueData as String] = data
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        SecItemAdd(add as CFDictionary, nil)
    }
    static func get(_ key: String) -> String? {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: key,
                                kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data else { return nil }
        return String(data: d, encoding: .utf8)
    }
    static func remove(_ key: String) {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: key]
        SecItemDelete(q as CFDictionary)
    }
}

// MARK: - Compte (auth-api.php) + synchronisation du journal (journal-api.php)

struct AccountUser: Codable, Hashable {
    var id: String
    var email: String
    var name: String
}

@MainActor
final class AccountStore: ObservableObject {
    @Published private(set) var user: AccountUser?
    @Published private(set) var token: String?
    @Published var busy = false
    @Published var syncStatus: String?
    @Published var lastSync: Date?

    private let tokenKey = "takologs-session-token"
    private let userKey = "takologs-session-user"

    var isSignedIn: Bool { token != nil && user != nil }

    init() {
        token = Keychain.get(tokenKey)
        if let d = UserDefaults.standard.data(forKey: userKey) { user = try? JSONDecoder().decode(AccountUser.self, from: d) }
        if user == nil { token = nil }
        let t = UserDefaults.standard.double(forKey: "takologs-last-sync")
        if t > 0 { lastSync = Date(timeIntervalSince1970: t) }
    }

    nonisolated static func message(for code: String) -> String {
        switch code {
        case "invalid_credentials": return T("login.errCreds")
        case "email_taken": return T("login.errExists")
        case "weak_password": return T("login.errPassword")
        case "too_many_attempts", "too_many_signups", "too_many_requests": return T("login.errRate")
        case "token_expired", "invalid_token": return T("login.resetExpired")
        case "invalid_email": return TL("Adresse e-mail invalide.", "Invalid email address.")
        case "invalid_name": return TL("Indique un prénom ou pseudo (1 à 80 caractères).", "Enter a name (1–80 characters).")
        case "missing": return TL("Remplis tous les champs.", "Please fill in all fields.")
        case "invalid_input": return TL("Lien ou mot de passe invalide.", "Invalid link or password.")
        case "email_not_verified": return TL("Confirme d’abord ton adresse e-mail (lien reçu par mail).", "Please verify your email first (link sent by email).")
        case "missing_resend_key": return TL("Le serveur ne peut pas envoyer d’e-mail (clé Resend manquante).", "The server can’t send emails (missing Resend key).")
        default: return T("login.errGeneric")
        }
    }

    private func call(_ action: String, _ body: [String: Any], retried: Bool = false) async throws -> [String: Any] {
        var comps = URLComponents(url: ServerConfig.endpoint("auth-api.php"), resolvingAgainstBaseURL: false)!
        comps.queryItems = [URLQueryItem(name: "action", value: action)]
        let data: Data, status: Int
        do {
            (data, status) = try await jsonRequest(comps.url!, body: body)
        } catch {
            // Serveur injoignable : on cherche une autre adresse puis on réessaie une fois.
            if await ServerConfig.detect() != nil, !retried { return try await call(action, body, retried: true) }
            throw NetError.unreachable
        }
        guard let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            if !retried, await ServerConfig.detect() != nil { return try await call(action, body, retried: true) }
            let snippet = String(data: data.prefix(120), encoding: .utf8)?.replacingOccurrences(of: "\n", with: " ") ?? ""
            throw NetError.http(status, snippet.hasPrefix("<") ? "" : snippet)
        }
        let ok = (obj["ok"] as? Bool) ?? ((obj["ok"] as? NSNumber)?.boolValue ?? false)
        if !ok { throw NetError.server((obj["error"] as? String) ?? "unknown") }
        return obj
    }

    private func store(token: String, user: AccountUser) {
        self.token = token
        self.user = user
        Keychain.set(token, for: tokenKey)
        if let d = try? JSONEncoder().encode(user) { UserDefaults.standard.set(d, forKey: userKey) }
    }

    private func parseUser(_ obj: [String: Any]) -> AccountUser? {
        guard let u = obj["user"] as? [String: Any] else { return nil }
        let email = (u["email"] as? String) ?? ""
        // 51.4 : le serveur des comptes renvoie un id numérique.
        let id = (u["id"] as? String) ?? (u["id"] as? NSNumber).map { "\($0)" } ?? email
        return AccountUser(id: id, email: email, name: (u["name"] as? String) ?? email)
    }

    func login(email: String, password: String) async throws {
        busy = true; defer { busy = false }
        let mail = email.trimmingCharacters(in: .whitespaces).lowercased()
        // 51.4 : les comptes TakoLogs (site et app) sont gérés par le serveur takologs-beta, qui reçoit le mot de passe
        // en HTTPS et le hache lui-même. tako-api relaie la demande. Avant, l'app dérivait une clé PBKDF2 pour tako-api,
        // dont la base ne contenait aucun des vrais comptes : la connexion échouait toujours.
        do {
            let obj = try await call("login", ["email": mail, "password": password])
            if let t = obj["token"] as? String, let u = parseUser(obj) { store(token: t, user: u); return }
        } catch NetError.server(let code) where code != "invalid_credentials" && code != "missing" {
            throw NetError.server(code)
        } catch NetError.server {
            // invalid_credentials / missing : on tente l'ancien compte « KDF » de tako-api (comptes créés par l'app 51.2.1).
        }
        let k = try await call("get-kdf", ["email": mail])
        guard let kdf = k["kdf"] as? [String: Any], let salt = kdf["salt"] as? String,
              let iter = (kdf["iter"] as? Int) ?? (kdf["iter"] as? NSNumber)?.intValue,
              let saltData = Data(base64Encoded: salt),
              let dk = PasswordKDF.derive(password, salt: saltData, iterations: iter) else { throw NetError.invalid }
        let obj = try await call("login", ["email": mail, "dk": dk.base64EncodedString()])
        guard let t = obj["token"] as? String, let u = parseUser(obj) else { throw NetError.invalid }
        store(token: t, user: u)
    }

    /// Retourne true si l'e-mail de vérification est parti.
    @discardableResult
    func signup(email: String, name: String, password: String) async throws -> Bool {
        busy = true; defer { busy = false }
        let n = name.trimmingCharacters(in: .whitespaces)
        let finalName = n.isEmpty ? (ProfileStore.shared.name.isEmpty ? String(email.split(separator: "@").first ?? "Tako") : ProfileStore.shared.name) : n
        guard password.count >= 8 else { throw NetError.server("weak_password") }
        // 51.4 : inscription sur le serveur des comptes TakoLogs (le même que le site).
        let obj = try await call("signup", ["email": email.trimmingCharacters(in: .whitespaces).lowercased(), "name": finalName, "password": password])
        return (obj["emailSent"] as? Bool) ?? false
    }

    func forgot(email: String) async throws {
        busy = true; defer { busy = false }
        _ = try await call("forgot-password", ["email": email])
    }

    func reset(token: String, password: String) async throws {
        busy = true; defer { busy = false }
        guard password.count >= 8 else { throw NetError.server("weak_password") }
        _ = try await call("reset-password", ["token": token, "password": password])
    }

    func verify(token: String) async throws {
        _ = try await call("verify-email", ["token": token])
    }

    func logout() async {
        if let token { _ = try? await call("logout", ["token": token]) }
        self.token = nil
        user = nil
        Keychain.remove(tokenKey)
        UserDefaults.standard.removeObject(forKey: userKey)
    }

    /// Vérifie que le jeton est toujours valide (au lancement).
    func validateSession() async {
        guard let token else { return }
        var comps = URLComponents(url: ServerConfig.endpoint("auth-api.php"), resolvingAgainstBaseURL: false)!
        comps.queryItems = [URLQueryItem(name: "action", value: "session"), URLQueryItem(name: "token", value: token)]
        guard let (data, status) = try? await jsonRequest(comps.url!, method: "GET") else { return }
        if status == 401 { await logout(); return }
        if let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any], let u = parseUser(obj) { user = u }
    }

    // MARK: Synchronisation du journal

    /// Récupère le journal serveur, le fusionne avec le local, puis renvoie le résultat fusionné au serveur.
    func sync(journal: JournalStore) async {
        guard let token, !journal.isDecoy else { return }
        syncStatus = TL("Synchronisation…", "Syncing…")
        do {
            let (data, status) = try await jsonRequest(ServerConfig.endpoint("journal-api.php"), method: "GET", bearer: token)
            // 51.4 : la synchro du journal (tako-api) ne reconnaît pas encore les sessions du serveur des comptes.
            // On ne déconnecte plus : le compte reste ouvert, seule la synchro est indisponible.
            if status == 401 {
                syncStatus = TL("Synchro du journal indisponible pour l’instant (ton compte reste connecté).", "Journal sync unavailable for now (you stay signed in).")
                return
            }
            if let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any],
               let remote = obj["journal"] as? [String: Any], !remote.isEmpty,
               let rdata = try? JSONSerialization.data(withJSONObject: remote),
               let remoteDB = try? JSONDecoder().decode(JournalDB.self, from: rdata) {
                journal.merge(remoteDB, lastSync: lastSync)
            }
            journal.flush()
            let snapshot = journal.db
            let payload = try await Task.detached(priority: .utility) { () throws -> Data in
                struct Body: Encodable { var token: String; var journal: JournalDB; var updatedAt: Int }
                return try JSONEncoder().encode(Body(token: token, journal: snapshot, updatedAt: Int(Date().timeIntervalSince1970)))
            }.value
            let (_, st2) = try await jsonRequest(ServerConfig.endpoint("journal-api.php"), rawBody: payload, bearer: token)
            guard (200..<300).contains(st2) else { throw NetError.invalid }
            lastSync = Date()
            UserDefaults.standard.set(lastSync!.timeIntervalSince1970, forKey: "takologs-last-sync")
            syncStatus = TL("Synchronisé", "Synced")
        } catch {
            syncStatus = TL("Échec de la synchronisation", "Sync failed")
        }
    }
}

// MARK: - PsychonautWiki (fiche "live")

struct PWRange: Codable, Hashable { var min: Double?; var max: Double? }
struct PWDuration: Codable, Hashable { var min: Double?; var max: Double?; var units: String? }
struct PWDose: Codable, Hashable {
    var units: String?
    var threshold: Double?
    var light: PWRange?
    var common: PWRange?
    var strong: PWRange?
    var heavy: Double?
}
struct PWDurations: Codable, Hashable {
    var onset: PWDuration?
    var comeup: PWDuration?
    var peak: PWDuration?
    var offset: PWDuration?
    var total: PWDuration?
    var afterglow: PWDuration?
}
struct PWRoa: Codable, Hashable, Identifiable {
    var name: String
    var dose: PWDose?
    var duration: PWDurations?
    var bioavailability: PWRange?
    var id: String { name }
}
struct PWName: Codable, Hashable { var name: String? }
struct PWClass: Codable, Hashable { var chemical: [String]?; var psychoactive: [String]? }
struct PWTolerance: Codable, Hashable { var full: String?; var half: String?; var zero: String? }
struct PWImage: Codable, Hashable, Identifiable { var image: String?; var thumb: String?; var id: String { image ?? thumb ?? "" } }
struct PWReagentInfo: Codable, Hashable { var name: String?; var shortName: String? }
struct PWColor: Codable, Hashable { var name: String? }
struct PWReagentResult: Codable, Hashable, Identifiable {
    var isPositive: Bool?
    var description: String?
    var reagent: PWReagentInfo?
    var startColors: [PWColor]?
    var endColors: [PWColor]?
    var id: String { (reagent?.name ?? "") + (description ?? "") }
}
struct PWReagents: Codable, Hashable { var results: [PWReagentResult]? }
struct PWSubstance: Codable, Hashable {
    var name: String
    var url: String?
    var commonNames: [String]?
    var systematicName: String?
    var addictionPotential: String?
    var toxicity: [String]?
    var crossTolerances: [String]?
    var `class`: PWClass?
    var tolerance: PWTolerance?
    var dangerousInteractions: [PWName]?
    var unsafeInteractions: [PWName]?
    var uncertainInteractions: [PWName]?
    var images: [PWImage]?
    var roas: [PWRoa]?
    var reagents: PWReagents?
}

struct PWResult {
    var substance: PWSubstance
    var extract: String
}

enum PWService {
    private static let query = """
    query ($q: String) {
      substances(query: $q) {
        name url commonNames systematicName addictionPotential toxicity crossTolerances
        class { chemical psychoactive }
        tolerance { full half zero }
        dangerousInteractions { name }
        unsafeInteractions { name }
        uncertainInteractions { name }
        images { image thumb }
        roas {
          name
          dose { units threshold light { min max } common { min max } strong { min max } heavy }
          duration {
            onset { min max units } comeup { min max units } peak { min max units }
            offset { min max units } total { min max units } afterglow { min max units }
          }
          bioavailability { min max }
        }
        reagents { results { isPositive description reagent { name shortName } startColors { name } endColors { name } } }
      }
    }
    """

    private static var cache: [String: (Date, PWResult)] = [:]

    private struct GQLResponse: Decodable {
        struct DataBox: Decodable { var substances: [PWSubstance]? }
        var data: DataBox?
    }

    private static func graphql(_ q: String) async -> [PWSubstance] {
        let body: [String: Any] = ["query": query, "variables": ["q": q]]
        // 1) API publique directe  2) via le proxy pw-api.php du site
        if let url = URL(string: "https://api.psychonautwiki.org/"),
           let (data, st) = try? await jsonRequest(url, body: body), (200..<300).contains(st),
           let r = try? JSONDecoder().decode(GQLResponse.self, from: data), let s = r.data?.substances, !s.isEmpty { return s }
        var proxied = body
        proxied["kind"] = "graphql"
        if let (data, st) = try? await jsonRequest(ServerConfig.endpoint("pw-api.php"), body: proxied), (200..<300).contains(st),
           let r = try? JSONDecoder().decode(GQLResponse.self, from: data), let s = r.data?.substances, !s.isEmpty { return s }
        return []
    }

    private static func extract(_ title: String) async -> String {
        var comps = URLComponents(string: "https://psychonautwiki.org/w/api.php")!
        comps.queryItems = [
            .init(name: "action", value: "query"), .init(name: "prop", value: "extracts"), .init(name: "exintro", value: "1"),
            .init(name: "explaintext", value: "1"), .init(name: "redirects", value: "1"), .init(name: "titles", value: title),
            .init(name: "format", value: "json"), .init(name: "origin", value: "*"),
        ]
        if let (data, st) = try? await jsonRequest(comps.url!, method: "GET"), (200..<300).contains(st),
           let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let pages = (obj["query"] as? [String: Any])?["pages"] as? [String: Any],
           let first = pages.values.first as? [String: Any], let ex = first["extract"] as? String {
            let t = ex.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
            if t.count > 40 { return t }
        }
        if let (data, _) = try? await jsonRequest(ServerConfig.endpoint("pw-api.php"), body: ["kind": "extract", "title": title]),
           let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any], let ex = obj["extract"] as? String, ex.count > 40 { return ex }
        return ""
    }

    /// Cherche la fiche PsychonautWiki d'une substance (essaie nom, alias, slug).
    static func fetch(for s: Substance) async -> PWResult? {
        if let c = cache[s.slug], Date().timeIntervalSince(c.0) < 3600 { return c.1 }
        var names: [String] = []
        func add(_ n: String?) {
            let t = (n ?? "").trimmingCharacters(in: .whitespaces)
            if !t.isEmpty, !names.contains(where: { $0.lowercased() == t.lowercased() }) { names.append(t) }
        }
        add(s.en?.name); add(s.name)
        s.aliases.forEach { add($0) }
        add(s.slug.replacingOccurrences(of: "-", with: " "))
        let tries = Array(names.prefix(6))
        for q in tries {
            let found = await graphql(q)
            if found.isEmpty { continue }
            let lower = tries.map { $0.lowercased() }
            let pick = found.first { lower.contains($0.name.lowercased()) }
                ?? found.first { ($0.commonNames ?? []).contains { lower.contains($0.lowercased()) } }
                ?? found[0]
            let ex = await extract(pick.name)
            let res = PWResult(substance: pick, extract: ex)
            cache[s.slug] = (Date(), res)
            return res
        }
        return nil
    }

    static func moleculeURL(for name: String) -> URL? {
        var comps = URLComponents(url: ServerConfig.endpoint("mol-api.php"), resolvingAgainstBaseURL: false)
        comps?.queryItems = [URLQueryItem(name: "q", value: name)]
        return comps?.url
    }
}

// MARK: - TakoAI (ai-send.php, la clé xAI reste côté serveur)

struct ChatTurn: Codable, Hashable, Identifiable {
    var id: String = UUID().uuidString
    var role: String        // user | assistant
    var content: String
    var imageData: Data? = nil
}

enum AIService {
    static func systemPrompt(digest: String) -> String {
        let fr = L10n.shared.lang == .fr
        return [
            fr ? "Tu es TakoAI, assistant de TakoLogs. Tu réponds à N’IMPORTE QUELLE question (science, quotidien, blagues, l’app, les substances) en plus du journal."
               : "You are TakoAI, TakoLogs assistant. You answer ANY question (science, everyday, jokes, the app, substances) as well as the journal.",
            fr ? "Pas de conseil médical, jamais d’incitation. Réponds en français naturel, concis. Pas de JSON ni de fences markdown."
               : "No medical advice, never encourage use. Natural English, concise. No JSON or markdown fences.",
            digest,
        ].joined(separator: "\n")
    }

    /// Envoie la conversation à ai-send.php et renvoie le texte de la réponse.
    static func reply(history: [ChatTurn], digest: String, userKey: String = "") async throws -> String {
        var msgs: [[String: Any]] = [["role": "system", "content": systemPrompt(digest: digest)]]
        for t in history.suffix(12) {
            if let img = t.imageData, t.role == "user" {
                let b64 = img.base64EncodedString()
                msgs.append(["role": "user", "content": [
                    ["type": "text", "text": t.content],
                    ["type": "image_url", "image_url": ["url": "data:image/jpeg;base64,\(b64)"]],
                ]])
            } else {
                msgs.append(["role": t.role, "content": t.content])
            }
        }
        var body: [String: Any] = ["model": "grok-3", "messages": msgs]
        if userKey.hasPrefix("xai-") { body["apiKey"] = userKey }
        let (data, st) = try await jsonRequest(ServerConfig.endpoint("ai-send.php"), body: body, timeout: 45)
        guard (200..<300).contains(st),
              let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let choices = obj["choices"] as? [[String: Any]],
              let text = (choices.first?["message"] as? [String: Any])?["content"] as? String,
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw NetError.invalid }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// Réduit une photo à 960 px max et la compresse en JPEG (comme le site).
func downscaledJPEG(_ image: UIImage, maxSide: CGFloat = 960, quality: CGFloat = 0.72) -> Data? {
    let size = image.size
    let k = min(1, maxSide / max(size.width, size.height))
    let target = CGSize(width: (size.width * k).rounded(), height: (size.height * k).rounded())
    let renderer = UIGraphicsImageRenderer(size: target)
    let img = renderer.image { _ in image.draw(in: CGRect(origin: .zero, size: target)) }
    return img.jpegData(compressionQuality: quality)
}


// MARK: - Dérivation du mot de passe (format du Worker tako-api)
//
// Le serveur stocke « pbkdf2$<itérations>$<sel base64>$<clé base64> » et compare la clé à la connexion.
// PBKDF2-HMAC-SHA256, mot de passe en UTF-8, sel de 16 octets, clé de 32 octets.
enum PasswordKDF {
    static let iterations = 310_000

    static func derive(_ password: String, salt: Data, iterations: Int, length: Int = 32) -> Data? {
        let pw = Array(password.utf8)
        var out = [UInt8](repeating: 0, count: length)
        let status = salt.withUnsafeBytes { s -> Int32 in
            pw.withUnsafeBufferPointer { p in
                p.baseAddress!.withMemoryRebound(to: Int8.self, capacity: pw.count) { pp in
                    CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2), pp, pw.count,
                                         s.bindMemory(to: UInt8.self).baseAddress, salt.count,
                                         CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), UInt32(iterations),
                                         &out, length)
                }
            }
        }
        return status == kCCSuccess ? Data(out) : nil
    }

    static func makeHash(_ password: String) -> String? {
        var salt = [UInt8](repeating: 0, count: 16)
        guard SecRandomCopyBytes(kSecRandomDefault, salt.count, &salt) == errSecSuccess,
              let dk = derive(password, salt: Data(salt), iterations: iterations) else { return nil }
        return "pbkdf2$\(iterations)$\(Data(salt).base64EncodedString())$\(dk.base64EncodedString())"
    }
}
