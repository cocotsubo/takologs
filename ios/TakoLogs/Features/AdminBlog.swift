import SwiftUI
import PhotosUI
import WebKit

// MARK: - 51.4 : blog façon WordPress et médiathèque du site, dans la console admin
//
// API : https://www.takologs.com/cms-api/admin/… (jeton de session d'un compte propriétaire, vérifié par le serveur).

enum CMSAdmin {
    static let base = "https://www.takologs.com/cms-api/"

    struct Failure: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    static func request(_ path: String, method: String = "GET", body: [String: Any]? = nil) async throws -> Any {
        guard let token = await MainActor.run(body: { AdminStore.shared.token }) else {
            throw Failure(message: TL("Connecte-toi à la console admin.", "Sign in to the admin console."))
        }
        let (data, status) = try await jsonRequest(URL(string: base + path)!, method: method, body: method == "GET" ? nil : (body ?? [:]),
                                                   bearer: token, timeout: 40)
        if status == 401 { throw Failure(message: TL("Accès refusé : ce compte n’est pas administrateur.", "Access denied: this account is not an admin.")) }
        let obj = try JSONSerialization.jsonObject(with: data)
        if let d = obj as? [String: Any], let e = d["error"] as? String, d["ok"] as? Bool != true, d["id"] == nil {
            throw Failure(message: e)
        }
        return obj
    }

    static func mediaURL(_ id: Int) -> String { base + "media/\(id)" }
}

struct CMSPost: Identifiable, Hashable {
    var id: Int?
    var slug = ""
    var title = ""
    var excerpt = ""
    var content = ""
    var tags = ""
    var cover = ""
    var status = "published"
    var created: Date?
    var updated: Date?

    var key: String { id.map(String.init) ?? "new-\(slug)" }
    var webURL: URL? { slug.isEmpty ? nil : URL(string: "https://www.takologs.com/#/blog/" + slug) }

    init() {}
    init(_ d: [String: Any]) {
        id = (d["id"] as? Int) ?? (d["id"] as? NSNumber)?.intValue
        slug = d["slug"] as? String ?? ""
        title = d["title"] as? String ?? ""
        excerpt = d["excerpt"] as? String ?? ""
        content = d["content"] as? String ?? ""
        tags = d["tags"] as? String ?? ""
        cover = d["cover"] as? String ?? ""
        status = d["status"] as? String ?? "published"
        if let c = (d["created_at"] as? NSNumber)?.doubleValue { created = Date(timeIntervalSince1970: c) }
        if let u = (d["updated_at"] as? NSNumber)?.doubleValue { updated = Date(timeIntervalSince1970: u) }
    }
    var payload: [String: Any] {
        ["title": title, "slug": slug, "excerpt": excerpt, "content": content, "tags": tags, "cover": cover, "status": status]
    }
}

// MARK: Liste des articles

struct AdminBlogView: View {
    @Environment(\.palette) private var p
    @State private var posts: [CMSPost] = []
    @State private var loading = false
    @State private var error: String?
    @State private var query = ""
    @State private var filter = 0        // 0 tous, 1 publiés, 2 brouillons
    @State private var editing: CMSPost?
    @State private var confirmDelete: CMSPost?

    private var shown: [CMSPost] {
        posts.filter { x in
            (filter == 0 || (filter == 1 ? x.status == "published" : x.status == "draft"))
                && (query.isEmpty || x.title.localizedCaseInsensitiveContains(query) || x.tags.localizedCaseInsensitiveContains(query))
        }
        .sorted { ($0.created ?? .distantPast) > ($1.created ?? .distantPast) }
    }

    var body: some View {
        SettingsPage(kicker: TL("Console admin", "Admin console"), title: TL("Articles", "Posts"), icon: "newspaper.fill") {
            HStack {
                Button { editing = CMSPost() } label: { Label(TL("Nouvel article", "New post"), systemImage: "square.and.pencil").frame(maxWidth: .infinity) }
                    .buttonStyle(.glassProminent)
                NavigationLink { AdminMediaView() } label: { Label(TL("Médias", "Media"), systemImage: "photo.on.rectangle.angled") }
                    .buttonStyle(.glass)
            }
            HStack {
                Image(systemName: "magnifyingglass").foregroundStyle(p.secondary)
                TextField(TL("Rechercher un article ou un tag", "Search posts or tags"), text: $query)
            }
            .padding(12).glassCard(radius: 16)
            Picker("", selection: $filter) {
                Text(TL("Tous (\(posts.count))", "All (\(posts.count))")).tag(0)
                Text(TL("Publiés", "Published")).tag(1)
                Text(TL("Brouillons", "Drafts")).tag(2)
            }
            .pickerStyle(.segmented)
            if let error { Text(error).font(.tako(.caption, weight: .semibold)).foregroundStyle(p.danger) }
            if loading && posts.isEmpty { ProgressView().frame(maxWidth: .infinity) }
            ForEach(shown, id: \.key) { post in
                Button { editing = post } label: { row(post) }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button { editing = post } label: { Label(TL("Modifier", "Edit"), systemImage: "pencil") }
                        if let u = post.webURL { ShareLink(item: u) { Label(TL("Partager", "Share"), systemImage: "square.and.arrow.up") } }
                        Button { Task { await toggle(post) } } label: {
                            Label(post.status == "draft" ? TL("Publier", "Publish") : TL("Repasser en brouillon", "Move to drafts"),
                                  systemImage: post.status == "draft" ? "paperplane.fill" : "tray.fill")
                        }
                        Button(role: .destructive) { confirmDelete = post } label: { Label(TL("Supprimer", "Delete"), systemImage: "trash") }
                    }
            }
        }
        .task { if posts.isEmpty { await load() } }
        .refreshable { await load() }
        .sheet(item: Binding(get: { editing.map { IdentifiedPost(post: $0) } }, set: { editing = $0?.post })) { e in
            AdminPostEditor(post: e.post) { await load() }
        }
        .confirmationDialog(TL("Supprimer cet article ?", "Delete this post?"), isPresented: Binding(get: { confirmDelete != nil }, set: { if !$0 { confirmDelete = nil } }), titleVisibility: .visible) {
            Button(TL("Supprimer définitivement", "Delete permanently"), role: .destructive) {
                if let x = confirmDelete, let id = x.id { Task { _ = try? await CMSAdmin.request("admin/posts/\(id)", method: "DELETE"); await load() } }
            }
        }
    }

    private func row(_ x: CMSPost) -> some View {
        HStack(spacing: 12) {
            AsyncImage(url: URL(string: x.cover)) { ph in
                if let i = ph.image { i.resizable().scaledToFill() } else { p.accent.opacity(0.2) }
            }
            .frame(width: 84, height: 56).clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
                Text(x.title).font(.tako(.subheadline, weight: .bold)).lineLimit(2).multilineTextAlignment(.leading)
                HStack(spacing: 6) {
                    Text(x.status == "draft" ? TL("Brouillon", "Draft") : TL("Publié", "Published"))
                        .font(.tako(.caption2, weight: .heavy)).padding(.horizontal, 6).padding(.vertical, 2)
                        .background((x.status == "draft" ? Color.orange : Color.green).opacity(0.2), in: Capsule())
                    if let d = x.created { Text(L10n.shared.dateString(d)).font(.tako(.caption2)).foregroundStyle(p.secondary) }
                }
            }
            Spacer()
            Image(systemName: "chevron.right").foregroundStyle(p.secondary)
        }
        .padding(10).glassCard(radius: 18, interactive: true)
    }

    private func load() async {
        loading = true; defer { loading = false }
        do {
            let r = try await CMSAdmin.request("admin/posts")
            posts = ((r as? [[String: Any]]) ?? []).map(CMSPost.init)
            error = nil
        } catch { self.error = error.localizedDescription }
    }

    private func toggle(_ x: CMSPost) async {
        guard let id = x.id else { return }
        var y = x; y.status = x.status == "draft" ? "published" : "draft"
        _ = try? await CMSAdmin.request("admin/posts/\(id)", method: "PUT", body: y.payload)
        await load()
    }
}

private struct IdentifiedPost: Identifiable { let post: CMSPost; var id: String { post.key } }

// MARK: Éditeur

struct AdminPostEditor: View {
    @State var post: CMSPost
    var onSaved: () async -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.palette) private var p
    @State private var mode = 0                 // 0 visuel, 1 HTML, 2 aperçu
    @State private var editor = RichEditorController()
    @State private var saving = false
    @State private var msg: String?
    @State private var coverItem: PhotosPickerItem?
    @State private var inlineItem: PhotosPickerItem?
    @State private var showMedia = false
    @State private var linkPrompt = false
    @State private var linkURL = "https://"

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    TextField(TL("Titre de l’article", "Post title"), text: $post.title, axis: .vertical)
                        .font(.tako(.title2, weight: .bold))
                    coverCard
                    Picker("", selection: $mode) {
                        Text(TL("Visuel", "Visual")).tag(0); Text("HTML").tag(1); Text(TL("Aperçu", "Preview")).tag(2)
                    }
                    .pickerStyle(.segmented)
                    .onChange(of: mode) { old, _ in if old == 0 { Task { await pullHTML() } } }
                    Group {
                        switch mode {
                        case 0:
                            VStack(spacing: 8) {
                                toolbar
                                RichEditorView(html: post.content, controller: editor)
                                    .frame(minHeight: 420)
                                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                            }
                        case 1:
                            TextEditor(text: $post.content)
                                .font(.system(.footnote, design: .monospaced))
                                .frame(minHeight: 420).padding(8)
                                .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        default:
                            CMSHTMLPreview(html: post.content).frame(minHeight: 480)
                                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        }
                    }
                    seoCard
                    publishCard
                    if let msg { Text(msg).font(.tako(.footnote, weight: .semibold)).foregroundStyle(p.accent) }
                }
                .padding(16)
            }
            .takoScreen()
            .navigationTitle(post.id == nil ? TL("Nouvel article", "New post") : TL("Modifier", "Edit"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(T("common.cancel")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button { Task { await save() } } label: { if saving { ProgressView() } else { Text(TL("Enregistrer", "Save")).bold() } }
                        .disabled(saving || post.title.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onChange(of: coverItem) { _, item in Task { if let url = await upload(item) { post.cover = url } } }
            .onChange(of: inlineItem) { _, item in Task { if let url = await upload(item) { editor.insertImage(url) } } }
            .sheet(isPresented: $showMedia) { AdminMediaView(onPick: { url in post.cover = url; showMedia = false }) }
            .alert(TL("Lien", "Link"), isPresented: $linkPrompt) {
                TextField("https://", text: $linkURL)
                Button("OK") { editor.exec("createLink", linkURL) }
                Button(T("common.cancel"), role: .cancel) {}
            }
        }
    }

    private var toolbar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                tool("bold") { editor.exec("bold") }
                tool("italic") { editor.exec("italic") }
                tool("underline") { editor.exec("underline") }
                tool("textformat.size.larger") { editor.exec("formatBlock", "h2") }
                tool("textformat.size") { editor.exec("formatBlock", "h3") }
                tool("paragraphsign") { editor.exec("formatBlock", "p") }
                tool("list.bullet") { editor.exec("insertUnorderedList") }
                tool("list.number") { editor.exec("insertOrderedList") }
                tool("text.quote") { editor.exec("formatBlock", "blockquote") }
                tool("link") { linkURL = "https://"; linkPrompt = true }
                PhotosPicker(selection: $inlineItem, matching: .images) { toolLabel("photo.badge.plus") }
                tool("minus") { editor.exec("insertHorizontalRule") }
                tool("lightbulb") {
                    editor.insertHTML("<div style=\"border-left:4px solid #B0834B;background:rgba(176,131,75,.10);padding:14px 16px;border-radius:12px;margin:18px 0;\">💡 Ton encadré ici</div><p></p>")
                }
                tool("arrow.uturn.backward") { editor.exec("undo") }
                tool("arrow.uturn.forward") { editor.exec("redo") }
                tool("eraser") { editor.exec("removeFormat") }
            }
        }
    }
    private func tool(_ icon: String, _ action: @escaping () -> Void) -> some View {
        Button(action: { Haptics.tap(); action() }) { toolLabel(icon) }.buttonStyle(.plain)
    }
    private func toolLabel(_ icon: String) -> some View {
        Image(systemName: icon).font(.system(size: 15, weight: .semibold)).frame(width: 38, height: 38)
            .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private var coverCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            ZStack {
                p.accent.opacity(0.15)
                if let u = URL(string: post.cover), !post.cover.isEmpty {
                    AsyncImage(url: u) { ph in if let i = ph.image { i.resizable().scaledToFill() } else { ProgressView() } }
                } else {
                    Label(TL("Image à la une", "Featured image"), systemImage: "photo").foregroundStyle(p.secondary)
                }
            }
            .frame(height: 170).clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            HStack {
                PhotosPicker(selection: $coverItem, matching: .images) { Label(TL("Téléverser", "Upload"), systemImage: "square.and.arrow.up") }
                    .buttonStyle(.glass)
                Button { showMedia = true } label: { Label(TL("Médiathèque", "Library"), systemImage: "photo.on.rectangle") }.buttonStyle(.glass)
                if !post.cover.isEmpty { Button(role: .destructive) { post.cover = "" } label: { Image(systemName: "xmark") }.buttonStyle(.glass) }
            }
        }
    }

    private var seoCard: some View {
        SCard(title: "SEO") {
            TextField(TL("Extrait / meta description", "Excerpt / meta description"), text: $post.excerpt, axis: .vertical).lineLimit(2...5)
            Text("\(post.excerpt.count)/160").font(.tako(.caption2)).foregroundStyle(post.excerpt.count > 160 ? p.danger : p.secondary)
            TextField(TL("Tags (séparés par des virgules)", "Tags (comma separated)"), text: $post.tags)
                .textInputAutocapitalization(.never)
            if post.id == nil {
                TextField(TL("Slug (adresse, auto si vide)", "Slug (auto if empty)"), text: $post.slug)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("takologs.com › blog › \(post.slug.isEmpty ? "…" : post.slug)").font(.system(size: 12)).foregroundStyle(.green)
                Text(post.title.isEmpty ? TL("Titre de l’article", "Post title") : String(post.title.prefix(65)))
                    .font(.system(size: 17)).foregroundStyle(Color(red: 0.55, green: 0.7, blue: 1))
                Text(post.excerpt.isEmpty ? TL("Ajoute un extrait pour Google…", "Add an excerpt for Google…") : String(post.excerpt.prefix(160)))
                    .font(.system(size: 13)).foregroundStyle(p.secondary)
            }
            .padding(10).background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))
        }
    }

    private var publishCard: some View {
        SCard(title: TL("Publication", "Publishing")) {
            Picker(TL("Statut", "Status"), selection: $post.status) {
                Text(TL("Publié", "Published")).tag("published"); Text(TL("Brouillon", "Draft")).tag("draft")
            }
            .pickerStyle(.segmented)
            if let u = post.webURL, post.id != nil {
                HStack {
                    Link(destination: u) { Label(TL("Voir sur le site", "View on site"), systemImage: "safari") }
                    Spacer()
                    ShareLink(item: u) { Label(TL("Partager", "Share"), systemImage: "square.and.arrow.up") }
                }
                .font(.tako(.footnote, weight: .bold))
            }
        }
    }

    private func pullHTML() async {
        if let h = await editor.html() { post.content = h }
    }

    private func save() async {
        saving = true; defer { saving = false }
        if mode == 0 { await pullHTML() }
        do {
            if let id = post.id {
                _ = try await CMSAdmin.request("admin/posts/\(id)", method: "PUT", body: post.payload)
            } else {
                let r = try await CMSAdmin.request("admin/posts", method: "POST", body: post.payload) as? [String: Any]
                post.id = (r?["id"] as? NSNumber)?.intValue
                post.slug = r?["slug"] as? String ?? post.slug
            }
            Haptics.success()
            await BlogFeed.shared.refresh(force: true)
            await onSaved()
            dismiss()
        } catch {
            Haptics.warning()
            msg = error.localizedDescription
        }
    }

    private func upload(_ item: PhotosPickerItem?) async -> String? {
        guard let item, let data = try? await item.loadTransferable(type: Data.self) else { return nil }
        msg = TL("Envoi de l’image…", "Uploading image…")
        guard let jpeg = AdminMediaView.compress(data) else { msg = TL("Image illisible.", "Unreadable image."); return nil }
        do {
            let r = try await CMSAdmin.request("admin/media", method: "POST",
                                               body: ["name": "upload-\(Int(Date().timeIntervalSince1970)).jpg", "mime": "image/jpeg", "data": jpeg.base64EncodedString()]) as? [String: Any]
            msg = nil
            return r?["url"] as? String
        } catch { msg = error.localizedDescription; return nil }
    }
}

// MARK: Éditeur visuel (contenteditable dans une WKWebView)

@MainActor
final class RichEditorController {
    weak var web: WKWebView?
    func exec(_ cmd: String, _ value: String? = nil) {
        let v = value.map { "'" + $0.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "'", with: "\\'") + "'" } ?? "null"
        web?.evaluateJavaScript("document.getElementById('ed').focus();document.execCommand('\(cmd)', false, \(v));")
    }
    func insertHTML(_ html: String) { exec("insertHTML", html) }
    func insertImage(_ url: String) { insertHTML("<p><img src=\"\(url)\" style=\"max-width:100%;border-radius:14px;\"></p>") }
    func html() async -> String? {
        guard let web else { return nil }
        return try? await web.evaluateJavaScript("document.getElementById('ed').innerHTML") as? String
    }
}

struct RichEditorView: UIViewRepresentable {
    let html: String
    let controller: RichEditorController

    func makeUIView(context: Context) -> WKWebView {
        let w = WKWebView()
        w.isOpaque = false
        w.backgroundColor = .clear
        w.scrollView.keyboardDismissMode = .interactive
        controller.web = w
        let body = """
        <!doctype html><html><head><meta name="viewport" content="width=device-width,initial-scale=1">
        <style>
        body{margin:0;font:17px -apple-system,system-ui;color:#F4EADB;background:#221911}
        #ed{min-height:400px;padding:16px;outline:none;line-height:1.6}
        #ed img{max-width:100%;border-radius:14px} a{color:#D9B98A}
        h2{font-size:22px} h3{font-size:19px} blockquote{border-left:4px solid #D9B98A;margin:12px 0;padding:4px 12px;opacity:.9}
        @media (prefers-color-scheme: light){body{color:#2A1E14;background:#FBF6EC}}
        </style></head><body><div id="ed" contenteditable="true">\(html)</div></body></html>
        """
        w.loadHTMLString(body, baseURL: URL(string: "https://www.takologs.com/"))
        return w
    }
    func updateUIView(_ uiView: WKWebView, context: Context) { controller.web = uiView }
}

struct CMSHTMLPreview: UIViewRepresentable {
    let html: String
    func makeUIView(context: Context) -> WKWebView { WKWebView() }
    func updateUIView(_ w: WKWebView, context: Context) {
        let page = """
        <!doctype html><html><head><meta name="viewport" content="width=device-width,initial-scale=1">
        <style>body{margin:0;padding:18px;font:17px -apple-system,system-ui;line-height:1.65;color:#2A1E14;background:#FBF6EC}
        img{max-width:100%;border-radius:14px} a{color:#A07040}</style></head><body>\(html)</body></html>
        """
        w.loadHTMLString(page, baseURL: URL(string: "https://www.takologs.com/"))
    }
}

// MARK: Médiathèque (gestion des fichiers du site)

struct AdminMediaView: View {
    var onPick: ((String) -> Void)? = nil
    @Environment(\.palette) private var p
    @State private var items: [[String: Any]] = []
    @State private var error: String?
    @State private var picker: [PhotosPickerItem] = []
    @State private var busy = false
    @State private var copied: Int?

    var body: some View {
        SettingsPage(kicker: TL("Console admin", "Admin console"), title: TL("Médiathèque", "Media library"), icon: "photo.on.rectangle.angled") {
            PhotosPicker(selection: $picker, maxSelectionCount: 10, matching: .images) {
                Label(busy ? TL("Envoi…", "Uploading…") : TL("Ajouter des images", "Add images"), systemImage: "plus.circle.fill").frame(maxWidth: .infinity)
            }
            .buttonStyle(.glassProminent).disabled(busy)
            Text(TL("Les images sont compressées (JPEG, max ~1,6 Mo) puis servies depuis takologs.com/cms-api/media.", "Images are compressed (JPEG, ~1.6 MB max) and served from takologs.com/cms-api/media."))
                .font(.tako(.caption)).foregroundStyle(p.secondary)
            if let error { Text(error).font(.tako(.caption, weight: .semibold)).foregroundStyle(p.danger) }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 10)], spacing: 10) {
                ForEach(items.indices, id: \.self) { i in
                    let m = items[i]
                    let id = (m["id"] as? NSNumber)?.intValue ?? 0
                    VStack(spacing: 4) {
                        AsyncImage(url: URL(string: CMSAdmin.mediaURL(id))) { ph in
                            if let img = ph.image { img.resizable().scaledToFill() } else { p.accent.opacity(0.15) }
                        }
                        .frame(height: 96).frame(maxWidth: .infinity).clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        Text(copied == id ? TL("Lien copié ✓", "Link copied ✓") : "#\(id) · \((m["ko"] as? NSNumber)?.intValue ?? 0) Ko")
                            .font(.tako(.caption2)).foregroundStyle(p.secondary).lineLimit(1)
                    }
                    .onTapGesture {
                        if let onPick { onPick(CMSAdmin.mediaURL(id)) } else { UIPasteboard.general.string = CMSAdmin.mediaURL(id); copied = id; Haptics.success() }
                    }
                    .contextMenu {
                        Button { UIPasteboard.general.string = CMSAdmin.mediaURL(id) } label: { Label(TL("Copier le lien", "Copy link"), systemImage: "link") }
                        if let u = URL(string: CMSAdmin.mediaURL(id)) { ShareLink(item: u) { Label(TL("Partager", "Share"), systemImage: "square.and.arrow.up") } }
                        Button(role: .destructive) { Task { _ = try? await CMSAdmin.request("admin/media/\(id)", method: "DELETE"); await load() } } label: {
                            Label(TL("Supprimer", "Delete"), systemImage: "trash")
                        }
                    }
                }
            }
        }
        .task { await load() }
        .refreshable { await load() }
        .onChange(of: picker) { _, list in Task { await upload(list) } }
    }

    static func compress(_ data: Data) -> Data? {
        guard var img = UIImage(data: data) else { return nil }
        let maxSide: CGFloat = 1800
        let s = max(img.size.width, img.size.height)
        if s > maxSide {
            let k = maxSide / s
            let size = CGSize(width: img.size.width * k, height: img.size.height * k)
            img = UIGraphicsImageRenderer(size: size).image { _ in img.draw(in: CGRect(origin: .zero, size: size)) }
        }
        var q: CGFloat = 0.85
        var out = img.jpegData(compressionQuality: q)
        while let o = out, o.count > 1_600_000, q > 0.3 { q -= 0.15; out = img.jpegData(compressionQuality: q) }
        return out
    }

    private func load() async {
        do { items = (try await CMSAdmin.request("admin/media") as? [[String: Any]]) ?? []; error = nil }
        catch { self.error = error.localizedDescription }
    }

    private func upload(_ list: [PhotosPickerItem]) async {
        guard !list.isEmpty else { return }
        busy = true; defer { busy = false; picker = [] }
        for item in list {
            guard let d = try? await item.loadTransferable(type: Data.self), let jpeg = Self.compress(d) else { continue }
            do {
                _ = try await CMSAdmin.request("admin/media", method: "POST",
                                               body: ["name": "media-\(Int(Date().timeIntervalSince1970)).jpg", "mime": "image/jpeg", "data": jpeg.base64EncodedString()])
            } catch { self.error = error.localizedDescription }
        }
        await load()
    }
}
