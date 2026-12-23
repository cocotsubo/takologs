import SwiftUI
import UIKit
import SafariServices
import WebKit

// MARK: - 51.4 : liens avec takologs.com (API de l'app, site intégré, configuration en direct)

enum TakoWeb {
    static let site = URL(string: "https://www.takologs.com")!
    static let newsletterPage = URL(string: "https://www.takologs.com/app/newsletter/")!
    static let appPage = URL(string: "https://www.takologs.com/app/")!

    static func api(_ path: String) -> URL { URL(string: "https://www.takologs.com/app/api/" + path)! }

    static var appVersion: String {
        let i = Bundle.main.infoDictionary
        return "TakoLogs \(i?["CFBundleShortVersionString"] as? String ?? "?") (\(i?["CFBundleVersion"] as? String ?? "?")) iOS \(UIDevice.current.systemVersion)"
    }
    static var device: String {
        var s = utsname(); uname(&s)
        let id = withUnsafePointer(to: &s.machine) { $0.withMemoryRebound(to: CChar.self, capacity: 1) { String(cString: $0) } }
        return "\(UIDevice.current.model) (\(id))"
    }

    struct Failure: LocalizedError {
        let code: String
        var errorDescription: String? {
            switch code {
            case "unauthorized": return TL("Accès refusé : connecte-toi avec ton compte administrateur.", "Access denied: sign in with your admin account.")
            case "too_many": return TL("Trop d’envois en peu de temps. Réessaie dans une heure.", "Too many messages. Try again in an hour.")
            case "message_too_short": return TL("Ton message est trop court.", "Your message is too short.")
            case "invalid_email": return TL("Adresse e-mail invalide.", "Invalid email address.")
            case "invalid_json": return TL("Le JSON n’est pas valide.", "The JSON is not valid.")
            case "unreachable": return TL("Serveur injoignable. Vérifie ta connexion.", "Server unreachable. Check your connection.")
            default: return TL("Erreur du serveur (\(code)).", "Server error (\(code)).")
            }
        }
    }

    /// Requête JSON vers l'API de l'app. Lève `Failure` si le serveur répond ok:false.
    @discardableResult
    static func call(_ path: String, method: String = "POST", body: [String: Any]? = nil, bearer: String? = nil) async throws -> [String: Any] {
        let data: Data
        do {
            (data, _) = try await jsonRequest(api(path), method: method, body: method == "GET" ? nil : (body ?? [:]), bearer: bearer, timeout: 30)
        } catch { throw Failure(code: "unreachable") }
        guard let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { throw Failure(code: "bad_response") }
        let ok = (obj["ok"] as? Bool) ?? ((obj["ok"] as? NSNumber)?.boolValue ?? false)
        if !ok { throw Failure(code: (obj["error"] as? String) ?? "unknown") }
        return obj
    }

    /// HTML d'une page protégée (aperçu de la newsletter).
    static func html(_ path: String, bearer: String?) async throws -> String {
        var req = URLRequest(url: api(path), timeoutInterval: 30)
        if let bearer { req.setValue("Bearer \(bearer)", forHTTPHeaderField: "Authorization") }
        let (data, resp) = try await URLSession.shared.data(for: req)
        if (resp as? HTTPURLResponse)?.statusCode == 401 { throw Failure(code: "unauthorized") }
        return String(data: data, encoding: .utf8) ?? ""
    }
}

/// Safari intégré (site, newsletter, articles).
struct SafariView: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> SFSafariViewController {
        let c = SFSafariViewController.Configuration()
        c.entersReaderIfAvailable = false
        let vc = SFSafariViewController(url: url, configuration: c)
        vc.preferredControlTintColor = UIColor(ThemeStore.shared.palette(dark: false).accent)
        return vc
    }
    func updateUIViewController(_ vc: SFSafariViewController, context: Context) {}
}

/// Affiche du HTML local (aperçu d'un e-mail).
struct HTMLPreview: UIViewRepresentable {
    let html: String
    func makeUIView(context: Context) -> WKWebView {
        let w = WKWebView()
        w.isOpaque = false
        w.backgroundColor = .clear
        return w
    }
    func updateUIView(_ w: WKWebView, context: Context) { w.loadHTMLString(Self.fitted(html), baseURL: TakoWeb.site) }

    /// 51.5 : largeur de l'écran et médias contenus, pour qu'un article ne sorte pas du cadre.
    static func fitted(_ html: String) -> String {
        let head = "<meta name=\"viewport\" content=\"width=device-width,initial-scale=1\"><style>html,body{max-width:100%;overflow-x:hidden;word-wrap:break-word;overflow-wrap:anywhere}img,video,iframe,table,pre{max-width:100%!important;height:auto}pre{white-space:pre-wrap}</style>"
        if html.range(of: "<head>", options: .caseInsensitive) != nil {
            return html.replacingOccurrences(of: "<head>", with: "<head>" + head, options: .caseInsensitive)
        }
        return head + html
    }
}

extension URL: @retroactive Identifiable { public var id: String { absoluteString } }

// MARK: Configuration en direct

/// Lue au lancement sur https://www.takologs.com/app/config.json (modifiable depuis la console admin).
/// Exemple : {"banner":"Nouvelle version !","bannerLink":"https://www.takologs.com/app/","bannerKind":"info",
///            "minVersion":"51.4","accent":"#C8964F","flags":{"newsletter":true}}
@MainActor
final class LiveConfig: ObservableObject {
    static let shared = LiveConfig()
    @Published private(set) var raw: [String: Any] = [:]
    @Published private(set) var loadedAt: Date?

    var banner: String? { (raw["banner"] as? String).flatMap { $0.isEmpty ? nil : $0 } }
    var bannerLink: URL? { (raw["bannerLink"] as? String).flatMap(URL.init(string:)) }
    var bannerKind: String { raw["bannerKind"] as? String ?? "info" }
    var bannerId: String { String((banner ?? "").hashValue) }
    var maintenance: String? { (raw["maintenance"] as? String).flatMap { $0.isEmpty ? nil : $0 } }
    var minVersion: String? { raw["minVersion"] as? String }
    func flag(_ name: String, default def: Bool = true) -> Bool { ((raw["flags"] as? [String: Any])?[name] as? Bool) ?? def }

    var needsUpdate: Bool {
        guard let min = minVersion, let cur = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String else { return false }
        return cur.compare(min, options: .numeric) == .orderedAscending
    }

    func refresh() async {
        guard let url = URL(string: "https://www.takologs.com/app/config.json") else { return }
        var req = URLRequest(url: url, timeoutInterval: 10)
        req.cachePolicy = .reloadIgnoringLocalCacheData
        guard let (data, _) = try? await URLSession.shared.data(for: req),
              let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return }
        raw = obj
        loadedAt = Date()
    }

    var prettyJSON: String {
        guard let d = try? JSONSerialization.data(withJSONObject: raw, options: [.prettyPrinted, .sortedKeys]) else { return "{}" }
        return String(data: d, encoding: .utf8) ?? "{}"
    }
}

/// Bandeau d'annonce sur l'accueil, piloté par la configuration en direct.
struct LiveBannerView: View {
    @ObservedObject private var cfg = LiveConfig.shared
    @AppStorage("takologs-live-banner-dismissed") private var dismissed = ""
    @Environment(\.palette) private var p
    @State private var open: URL?

    var body: some View {
        VStack(spacing: 10) {
            if let m = cfg.maintenance {
                row(icon: "wrench.and.screwdriver.fill", text: m, color: p.warn, link: nil, closable: false)
            }
            if cfg.needsUpdate {
                row(icon: "arrow.down.app.fill", text: TL("Une nouvelle version de TakoLogs est disponible.", "A new version of TakoLogs is available."), color: p.accent, link: TakoWeb.appPage, closable: false)
            }
            if let b = cfg.banner, dismissed != cfg.bannerId {
                row(icon: cfg.bannerKind == "alert" ? "exclamationmark.triangle.fill" : "megaphone.fill", text: b,
                    color: cfg.bannerKind == "alert" ? p.danger : p.accent, link: cfg.bannerLink, closable: true)
            }
        }
        .task { if cfg.loadedAt == nil { await cfg.refresh() } }
        .sheet(item: $open) { SafariView(url: $0).ignoresSafeArea() }
    }

    private func row(icon: String, text: String, color: Color, link: URL?, closable: Bool) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon).foregroundStyle(color).font(.tako(.headline))
            Text(text).font(.tako(.subheadline, weight: .semibold)).frame(maxWidth: .infinity, alignment: .leading)
            if link != nil { Image(systemName: "arrow.up.right").font(.tako(.caption, weight: .bold)).foregroundStyle(p.secondary) }
            if closable {
                Button { withAnimation { dismissed = cfg.bannerId } } label: {
                    Image(systemName: "xmark").font(.tako(.caption, weight: .bold)).foregroundStyle(p.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(TL("Masquer", "Hide"))
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(color.opacity(0.14)))
        .contentShape(Rectangle())
        .onTapGesture { if let link { open = link } }
    }
}
