import Foundation
import SwiftUI
import WebKit

// MARK: - 51.5 : articles du blog relevés en ligne
//
// Avant, l'app n'affichait que `blog.json` embarqué : un article publié depuis la console n'y apparaissait
// qu'à la mise à jour suivante. Le flux est maintenant relevé sur le CMS (au lancement, au retour au premier
// plan et en tirant pour rafraîchir), gardé en cache pour le hors-ligne, et fusionné avec la copie embarquée.

@MainActor
final class BlogFeed: ObservableObject {
    static let shared = BlogFeed()

    @Published private(set) var posts: [BlogPost]
    @Published private(set) var loading = false
    private var lastFetch: Date?

    private static let endpoint = URL(string: "https://www.takologs.com/cms-api/wp-json/wp/v2/posts?per_page=100")!
    private static var cacheURL: URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("blog-remote-v1.json")
    }

    private init() {
        let bundled = ContentStore.shared.blog
        if let d = try? Data(contentsOf: Self.cacheURL), let cached = try? JSONDecoder().decode([BlogPost].self, from: d) {
            posts = Self.merge(remote: cached, bundled: bundled)
        } else {
            posts = bundled
        }
    }

    func post(slug: String) -> BlogPost? { posts.first { $0.slug == slug } }

    /// Relève le flux (au plus une fois toutes les 2 min, sauf `force`).
    func refresh(force: Bool = false) async {
        if !force, let l = lastFetch, Date().timeIntervalSince(l) < 120 { return }
        guard !loading else { return }
        loading = true; defer { loading = false }
        var req = URLRequest(url: Self.endpoint, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              (resp as? HTTPURLResponse)?.statusCode == 200,
              let arr = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return }
        let remote = arr.compactMap(Self.parse)
        guard !remote.isEmpty else { return }
        lastFetch = Date()
        if let d = try? JSONEncoder().encode(remote) { try? d.write(to: Self.cacheURL, options: .atomic) }
        posts = Self.merge(remote: remote, bundled: ContentStore.shared.blog)
    }

    /// Le site fait foi : un article en ligne remplace la copie embarquée du même slug.
    /// Les articles retirés du site (absents du flux) restent visibles via la copie embarquée.
    private static func merge(remote: [BlogPost], bundled: [BlogPost]) -> [BlogPost] {
        var bySlug: [String: BlogPost] = [:]
        for b in bundled { bySlug[b.slug] = b }
        for var r in remote {
            if let b = bySlug[r.slug] {
                r.kicker = r.kicker ?? b.kicker
                r.quote = b.quote
                r.featured = b.featured
                if (r.cover ?? "").isEmpty { r.cover = b.cover }
            }
            bySlug[r.slug] = r
        }
        return bySlug.values.sorted { $0.date == $1.date ? $0.title < $1.title : $0.date > $1.date }
    }

    private static func parse(_ d: [String: Any]) -> BlogPost? {
        guard let slug = d["slug"] as? String, !slug.isEmpty,
              (d["status"] as? String ?? "published") == "published" else { return nil }
        let title = decodeEntities(((d["title"] as? [String: Any])?["rendered"] as? String) ?? "")
        let html = ((d["content"] as? [String: Any])?["rendered"] as? String) ?? ""
        let excerpt = strip(((d["excerpt"] as? [String: Any])?["rendered"] as? String) ?? "")
        let date = String((d["date"] as? String ?? "").prefix(10))
        let tags = (d["tags"] as? [String]) ?? []
        let words = strip(html).split(whereSeparator: { $0.isWhitespace }).count
        let firstPara = strip(firstParagraph(html))
        var p = BlogPost(slug: slug, title: title.isEmpty ? slug : title, date: date.isEmpty ? ISO.day(Date()) : date,
                         tag: tags.first, kicker: nil, featured: nil, minutes: max(1, words / 200),
                         lead: excerpt.isEmpty ? (firstPara.isEmpty ? nil : String(firstPara.prefix(220))) : excerpt,
                         quote: nil, body: [], cover: d["x_cover"] as? String)
        p.html = html
        return p
    }

    private static func firstParagraph(_ html: String) -> String {
        guard let r = html.range(of: "<p[^>]*>(.*?)</p>", options: [.regularExpression, .caseInsensitive]) else { return "" }
        return String(html[r])
    }

    static func strip(_ html: String) -> String {
        let noTags = html.replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
        return decodeEntities(noTags).replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func decodeEntities(_ s: String) -> String {
        var out = s
        for (k, v) in ["&amp;": "&", "&lt;": "<", "&gt;": ">", "&quot;": "\"", "&#039;": "’", "&#39;": "’", "&rsquo;": "’",
                       "&lsquo;": "‘", "&nbsp;": " ", "&#8217;": "’", "&#8211;": "–", "&#8212;": "—", "&hellip;": "…",
                       "&laquo;": "«", "&raquo;": "»", "&eacute;": "é", "&egrave;": "è", "&agrave;": "à"] {
            out = out.replacingOccurrences(of: k, with: v)
        }
        return out
    }
}

// MARK: - Rendu HTML d'un article (hauteur ajustée au contenu)

struct BlogHTMLView: View {
    let html: String
    @Environment(\.palette) private var p
    @Environment(\.colorScheme) private var scheme
    @State private var height: CGFloat = 300

    var body: some View {
        BlogHTMLWeb(html: html, css: css, height: $height)
            .frame(height: height)
    }

    private var css: String {
        // 51.8 : couleurs résolues dans le mode d'affichage réel de l'écran (un thème sombre forcé alors que l'iPhone est
        // en mode clair donnait du noir sur noir), et couleurs en dur des articles (style="color:#000") neutralisées.
        let traits = UITraitCollection(userInterfaceStyle: scheme == .dark ? .dark : .light)
        let fg = UIColor(p.foreground).resolvedColor(with: traits).hexRGB, ac = UIColor(p.accent).resolvedColor(with: traits).hexRGB
        return """
        :root{color-scheme:\(scheme == .dark ? "dark" : "light")}
        html,body{margin:0;padding:0;background:transparent;-webkit-text-size-adjust:100%}
        body{font:17px/1.6 -apple-system,system-ui;color:\(fg) !important;word-wrap:break-word}
        body *{font-family:inherit !important;color:inherit !important;background-color:transparent !important;max-width:100%}
        body mark{background-color:rgba(255,214,0,.35) !important}
        p{margin:0 0 14px;font-size:17px !important;line-height:1.6 !important}
        h1,h2{font-size:22px;margin:22px 0 10px} h3{font-size:19px;margin:18px 0 8px}
        /* 60.0 : parties en blocs lisibles */
        body{counter-reset:blk}
        body .blk{background-color:rgba(127,127,127,.12) !important;border-radius:22px;padding:16px 18px;margin:0 0 14px}
        body .blk>h1:first-child,body .blk>h2:first-child,body .blk>h3:first-child{margin:0 0 10px;color:\(ac) !important;counter-increment:blk}
        body .blk>h1:first-child::before,body .blk>h2:first-child::before,body .blk>h3:first-child::before{content:counter(blk);display:inline-block;min-width:26px;height:26px;line-height:26px;border-radius:13px;text-align:center;font-size:13px;font-weight:800;margin-right:10px;vertical-align:2px;background-color:\(ac) !important;color:#fff !important}
        body .blk p{line-height:1.7 !important} .blk>*:last-child{margin-bottom:0}
        body .blk.intro{background-color:\(ac)22 !important;border-left:4px solid \(ac);border-radius:18px}
        body .blk.intro p:first-child{font-size:19px !important;font-weight:600}
        body blockquote{background-color:\(ac)1f !important;border-radius:16px;border-left:4px solid \(ac);padding:12px 16px;font-style:italic}
        body li{line-height:1.6} body ul{list-style:none;padding-left:4px} body ul li{position:relative;padding-left:20px} body ul li::before{content:"";position:absolute;left:2px;top:.62em;width:7px;height:7px;border-radius:50%;background-color:\(ac) !important}
        a,a *{color:\(ac) !important} img,video,iframe{max-width:100%;height:auto;border-radius:16px}
        blockquote{border-left:4px solid \(ac);margin:14px 0;padding:4px 14px;opacity:.9}
        ul,ol{padding-left:22px} li{margin:4px 0} table{border-collapse:collapse;width:100%} td,th{border:1px solid rgba(127,127,127,.3);padding:6px}
        """
    }
}

private struct BlogHTMLWeb: UIViewRepresentable {
    let html: String
    let css: String
    @Binding var height: CGFloat

    func makeCoordinator() -> Coordinator { Coordinator(height: $height) }

    func makeUIView(context: Context) -> WKWebView {
        let cfg = WKWebViewConfiguration()
        cfg.userContentController.add(context.coordinator, name: "h")
        let w = WKWebView(frame: .zero, configuration: cfg)
        w.isOpaque = false
        w.backgroundColor = .clear
        w.scrollView.isScrollEnabled = false
        w.navigationDelegate = context.coordinator
        return w
    }

    func updateUIView(_ w: WKWebView, context: Context) {
        let page = """
        <!doctype html><html><head><meta name="viewport" content="width=device-width,initial-scale=1"><style>\(css)</style></head>
        <body>\(html)<script>
        (function(){
          var c=document.body;
          for(var g=0;g<4;g++){var el=[].filter.call(c.children,function(n){return n.tagName!=='SCRIPT'});
            var txt=[].some.call(c.childNodes,function(n){return n.nodeType===3&&n.textContent.trim()});
            if(el.length===1&&!txt&&/^(DIV|ARTICLE|MAIN|SECTION)$/.test(el[0].tagName))c=el[0];else break}
          var nodes=[].slice.call(c.childNodes).filter(function(n){return !(n.nodeType===1&&n.tagName==='SCRIPT')});
          var heads=nodes.filter(function(n){return n.nodeType===1&&/^H[1-3]$/.test(n.tagName)});
          if(!heads.length)return;
          var cur=null,first=true;
          nodes.forEach(function(n){
            var isH=n.nodeType===1&&/^H[1-3]$/.test(n.tagName);
            if(isH||!cur){
              var hasContent=n.nodeType===1||n.textContent.trim();
              if(!isH&&!hasContent)return;
              cur=document.createElement('div');cur.className='blk'+(!isH?' intro':'');
              c.insertBefore(cur,n);
            }
            cur.appendChild(n);
          });
        })();
        function s(){webkit.messageHandlers.h.postMessage(document.documentElement.scrollHeight)}
        window.addEventListener('load',s);new ResizeObserver(s).observe(document.body);
        document.querySelectorAll('img').forEach(function(i){i.addEventListener('load',s)});
        </script></body></html>
        """
        guard context.coordinator.loaded != page else { return }
        context.coordinator.loaded = page
        w.loadHTMLString(page, baseURL: URL(string: "https://www.takologs.com/"))
    }

    final class Coordinator: NSObject, WKScriptMessageHandler, WKNavigationDelegate {
        var height: Binding<CGFloat>
        var loaded = ""
        init(height: Binding<CGFloat>) { self.height = height }

        func userContentController(_ c: WKUserContentController, didReceive m: WKScriptMessage) {
            if let h = m.body as? CGFloat ?? (m.body as? NSNumber).map({ CGFloat($0.doubleValue) }), h > 0, abs(h - height.wrappedValue) > 1 {
                DispatchQueue.main.async { self.height.wrappedValue = h }
            }
        }

        /// Les liens s'ouvrent hors de l'article (Safari ou lien interne de l'app).
        func webView(_ w: WKWebView, decidePolicyFor a: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            if a.navigationType == .linkActivated, let u = a.request.url {
                UIApplication.shared.open(u)
                decisionHandler(.cancel)
            } else {
                decisionHandler(.allow)
            }
        }
    }
}

extension UIColor {
    var hexRGB: String {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        getRed(&r, green: &g, blue: &b, alpha: &a)
        return String(format: "#%02X%02X%02X", Int(max(0, min(1, r)) * 255), Int(max(0, min(1, g)) * 255), Int(max(0, min(1, b)) * 255))
    }
}
