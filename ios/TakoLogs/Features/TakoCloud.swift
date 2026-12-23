import SwiftUI
import PhotosUI
import UniformTypeIdentifiers
import QuickLook

// MARK: - TakoCloud (51.2.1)
//
// Un gestionnaire de fichiers façon iCloud Drive, dans une fenêtre de bureau.
// Deux emplacements :
//   • « Sur cet iPhone » : dossier privé de l'app, rien ne quitte l'appareil.
//   • « TakoCloud » : fichiers stockés sur le serveur TakoLogs (files-api.php), seulement en mode TakoCloud et connecté.

struct CloudItem: Identifiable, Hashable {
    var name: String
    var isFolder: Bool
    var size: Int
    var modified: Date
    var id: String { (isFolder ? "d:" : "f:") + name }

    var ext: String { (name as NSString).pathExtension.lowercased() }
    var symbol: String {
        if isFolder { return "folder.fill" }
        switch ext {
        case "pdf": return "doc.richtext.fill"
        case "jpg", "jpeg", "png", "heic", "gif", "webp": return "photo.fill"
        case "mp3", "m4a", "wav", "aac": return "waveform"
        case "mp4", "mov": return "film.fill"
        case "json", "csv", "txt", "md": return "doc.text.fill"
        case "zip": return "doc.zipper"
        default: return "doc.fill"
        }
    }
    var tint: Color {
        if isFolder { return Color(hex: "#5aa9f8") }
        switch ext {
        case "pdf": return Color(hex: "#e5534b")
        case "jpg", "jpeg", "png", "heic", "gif", "webp": return Color(hex: "#3fb27f")
        case "mp3", "m4a", "wav", "aac": return Color(hex: "#e0569b")
        case "json", "csv": return Color(hex: "#d9a441")
        default: return Color(hex: "#8a94a6")
        }
    }
}

@MainActor
final class TakoCloudStore: ObservableObject {
    enum Place: String { case device, cloud }

    @Published var place: Place = AppSettings.shared.isCloud ? .cloud : .device
    @Published private(set) var path: [String] = []
    @Published private(set) var items: [CloudItem] = []
    @Published private(set) var used: Int = 0
    @Published private(set) var quota: Int = 0
    @Published var busy = false
    @Published var error: String?
    private var forward: [[String]] = []

    static let defaultFolders = ["Documents", "Exports", "Photos", "Rapports"]

    // MARK: Local

    nonisolated static var localRoot: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("TakoCloud", isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true,
                                                     attributes: [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication])
            for f in defaultFolders { try? FileManager.default.createDirectory(at: dir.appendingPathComponent(f), withIntermediateDirectories: true) }
        }
        return dir
    }

    private var localDir: URL { path.reduce(Self.localRoot) { $0.appendingPathComponent($1, isDirectory: true) } }
    private var relPath: String { path.joined(separator: "/") }

    /// Nom sûr : un seul segment, pas caché.
    static func clean(_ name: String) -> String? {
        let n = name.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: "\\", with: "-").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !n.isEmpty, !n.hasPrefix("."), n.count <= 120 else { return nil }
        return n
    }

    // MARK: Navigation

    var title: String { path.last ?? (place == .cloud ? "TakoCloud" : TL("Sur cet iPhone", "On this iPhone")) }
    var canGoBack: Bool { !path.isEmpty }
    var canGoForward: Bool { !forward.isEmpty }

    func open(_ folder: CloudItem) { guard folder.isFolder else { return }; forward = []; path.append(folder.name); Task { await refresh() } }
    func back() { guard let last = path.popLast() else { return }; forward.append(path + [last]); Task { await refresh() } }
    func goForward() { guard let next = forward.popLast() else { return }; path = next; Task { await refresh() } }
    func goTo(_ newPath: [String]) { forward = []; path = newPath; Task { await refresh() } }
    func switchPlace(_ p: Place) { place = p; path = []; forward = []; Task { await refresh() } }

    // MARK: Opérations

    func refresh() async {
        error = nil
        if place == .device {
            let fm = FileManager.default
            let urls = (try? fm.contentsOfDirectory(at: localDir, includingPropertiesForKeys: [.isDirectoryKey, .fileSizeKey, .contentModificationDateKey], options: [.skipsHiddenFiles])) ?? []
            items = urls.map { u in
                let v = try? u.resourceValues(forKeys: [.isDirectoryKey, .fileSizeKey, .contentModificationDateKey])
                return CloudItem(name: u.lastPathComponent, isFolder: v?.isDirectory ?? false, size: v?.fileSize ?? 0, modified: v?.contentModificationDate ?? Date())
            }.sorted(by: Self.order)
            used = Self.folderSize(Self.localRoot)
            quota = 0
            return
        }
        guard let token = Self.token else { items = []; error = TL("Connecte-toi à ton compte TakoLogs pour utiliser TakoCloud.", "Sign in to your TakoLogs account to use TakoCloud."); return }
        busy = true; defer { busy = false }
        var comps = URLComponents(url: ServerConfig.endpoint("files-api.php"), resolvingAgainstBaseURL: false)!
        comps.queryItems = [.init(name: "action", value: "list"), .init(name: "path", value: relPath)]
        do {
            let (data, status) = try await jsonRequest(comps.url!, method: "GET", bearer: token)
            let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any] ?? [:]
            guard (200..<300).contains(status), let list = obj["items"] as? [[String: Any]] else { throw Self.fail(obj, status) }
            items = list.map { d in
                CloudItem(name: d["name"] as? String ?? "?", isFolder: (d["type"] as? String) == "folder",
                          size: d["size"] as? Int ?? 0, modified: Date(timeIntervalSince1970: d["modified"] as? Double ?? 0))
            }.sorted(by: Self.order)
            used = obj["used"] as? Int ?? 0
            quota = obj["quota"] as? Int ?? 0
        } catch { self.error = (error as? LocalizedError)?.errorDescription ?? TL("TakoCloud ne répond pas.", "TakoCloud is not responding.") }
    }

    func makeFolder(_ raw: String) async {
        guard let name = Self.clean(raw) else { error = TL("Nom invalide.", "Invalid name."); return }
        if place == .device {
            try? FileManager.default.createDirectory(at: localDir.appendingPathComponent(name), withIntermediateDirectories: false)
        } else {
            await post(["action": "mkdir", "path": relPath, "name": name])
        }
        await refresh()
    }

    func rename(_ item: CloudItem, to raw: String) async {
        guard let name = Self.clean(raw), name != item.name else { return }
        if place == .device {
            try? FileManager.default.moveItem(at: localDir.appendingPathComponent(item.name), to: localDir.appendingPathComponent(name))
        } else {
            await post(["action": "rename", "path": (path + [item.name]).joined(separator: "/"), "name": name])
        }
        await refresh()
    }

    func delete(_ item: CloudItem) async {
        if place == .device {
            try? FileManager.default.removeItem(at: localDir.appendingPathComponent(item.name))
        } else {
            await post(["action": "delete", "path": (path + [item.name]).joined(separator: "/")])
        }
        await refresh()
    }

    /// Ajoute des fichiers (copiés : l'original n'est pas modifié).
    func add(data: Data, name raw: String) async {
        guard let name = Self.clean(raw) else { return }
        if place == .device {
            var dest = localDir.appendingPathComponent(name)
            var i = 1
            let stem = (name as NSString).deletingPathExtension, ext = (name as NSString).pathExtension
            while FileManager.default.fileExists(atPath: dest.path) {
                i += 1; dest = localDir.appendingPathComponent("\(stem) (\(i))" + (ext.isEmpty ? "" : ".\(ext)"))
            }
            try? data.write(to: dest, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        } else {
            guard let token = Self.token else { return }
            guard data.count <= 25 * 1024 * 1024 else { error = TL("Fichier trop lourd (25 Mo maximum).", "File too large (25 MB max)."); return }
            busy = true; defer { busy = false }
            let boundary = "Tako-\(UUID().uuidString)"
            var body = Data()
            func field(_ k: String, _ v: String) { body.append(Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"\(k)\"\r\n\r\n\(v)\r\n".utf8)) }
            field("action", "upload"); field("path", relPath)
            body.append(Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"\(name.replacingOccurrences(of: "\"", with: ""))\"\r\nContent-Type: application/octet-stream\r\n\r\n".utf8))
            body.append(data); body.append(Data("\r\n--\(boundary)--\r\n".utf8))
            var req = URLRequest(url: ServerConfig.endpoint("files-api.php"), timeoutInterval: 120)
            req.httpMethod = "POST"
            req.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            req.setValue("TakoLogs-iOS/1.0", forHTTPHeaderField: "User-Agent")
            do {
                let (d, resp) = try await URLSession.shared.upload(for: req, from: body)
                let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
                if !(200..<300).contains(status) { throw Self.fail((try? JSONSerialization.jsonObject(with: d) as? [String: Any]) ?? [:], status) }
            } catch { self.error = (error as? LocalizedError)?.errorDescription ?? TL("Envoi impossible.", "Upload failed.") }
        }
        await refresh()
    }

    /// Copie locale lisible (aperçu, partage).
    func localURL(for item: CloudItem) async -> URL? {
        if place == .device { return localDir.appendingPathComponent(item.name) }
        guard let token = Self.token else { return nil }
        var comps = URLComponents(url: ServerConfig.endpoint("files-api.php"), resolvingAgainstBaseURL: false)!
        comps.queryItems = [.init(name: "action", value: "download"), .init(name: "path", value: (path + [item.name]).joined(separator: "/"))]
        guard let (data, status) = try? await jsonRequest(comps.url!, method: "GET", bearer: token, timeout: 120), (200..<300).contains(status) else {
            error = TL("Téléchargement impossible.", "Download failed."); return nil
        }
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("TakoCloud-\(UUID().uuidString.prefix(6))", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent(item.name)
        try? data.write(to: url, options: .atomic)
        return url
    }

    // MARK: Aides

    private func post(_ body: [String: Any]) async {
        guard let token = Self.token else { return }
        busy = true; defer { busy = false }
        do {
            let (data, status) = try await jsonRequest(ServerConfig.endpoint("files-api.php"), body: body, bearer: token)
            if !(200..<300).contains(status) { throw Self.fail((try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:], status) }
        } catch { self.error = (error as? LocalizedError)?.errorDescription ?? TL("TakoCloud ne répond pas.", "TakoCloud is not responding.") }
    }

    private static var token: String? { Keychain.get("takologs-session-token") }

    private struct Failure: LocalizedError { var errorDescription: String? }
    private static func fail(_ obj: [String: Any], _ status: Int) -> Error {
        let code = obj["error"] as? String ?? ""
        let msg: String
        switch code {
        case "invalid_session", "missing_token": msg = TL("Session expirée : reconnecte-toi.", "Session expired: sign in again.")
        case "quota_exceeded": msg = TL("Ton espace TakoCloud est plein (200 Mo).", "Your TakoCloud space is full (200 MB).")
        case "file_too_large": msg = TL("Fichier trop lourd (25 Mo maximum).", "File too large (25 MB max).")
        case "exists": msg = TL("Un élément porte déjà ce nom.", "An item with this name already exists.")
        case "invalid_name": msg = TL("Nom invalide.", "Invalid name.")
        default: msg = status == 404 && code.isEmpty
            ? TL("TakoCloud n’est pas encore installé sur le serveur (files-api.php).", "TakoCloud isn’t installed on the server yet (files-api.php).")
            : TL("Erreur TakoCloud (\(code.isEmpty ? "\(status)" : code)).", "TakoCloud error (\(code.isEmpty ? "\(status)" : code)).")
        }
        return Failure(errorDescription: msg)
    }

    private static func order(_ a: CloudItem, _ b: CloudItem) -> Bool {
        a.isFolder != b.isFolder ? a.isFolder : a.name.localizedStandardCompare(b.name) == .orderedAscending
    }

    nonisolated static func folderSize(_ url: URL) -> Int {
        guard let e = FileManager.default.enumerator(at: url, includingPropertiesForKeys: [.fileSizeKey]) else { return 0 }
        var t = 0
        for case let u as URL in e { t += (try? u.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0 }
        return t
    }
}

// MARK: - Vue

struct TakoCloudView: View {
    @StateObject private var store = TakoCloudStore()
    @EnvironmentObject private var account: AccountStore
    @Environment(\.palette) private var p
    @Environment(\.dismiss) private var dismiss
    @Environment(\.horizontalSizeClass) private var hSize
    @State private var grid = true
    @State private var search = ""
    @State private var importing = false
    @State private var photoItems: [PhotosPickerItem] = []
    @State private var pickingPhotos = false
    @State private var newFolder = false
    @State private var newName = ""
    @State private var renaming: CloudItem?
    @State private var deleting: CloudItem?
    @State private var preview: URL?
    @State private var share: URL?
    @State private var selected: CloudItem.ID?

    var body: some View {
        ZStack {
            GoldenGateBackdrop()
            VStack(spacing: 0) {
                titleBar
                Divider().opacity(0.4)
                HStack(spacing: 0) {
                    if hSize == .regular { sidebar.frame(width: 190); Divider().opacity(0.4) }
                    VStack(spacing: 0) {
                        if hSize != .regular { compactPlaces }
                        content
                        statusBar
                    }
                }
            }
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.white.opacity(0.35), lineWidth: 0.8))
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .shadow(color: .black.opacity(0.35), radius: 30, y: 18)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
        }
        .toolbar(.hidden, for: .navigationBar)
        .task { await store.refresh() }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.item], allowsMultipleSelection: true) { r in
            guard case .success(let urls) = r else { return }
            Task {
                for u in urls {
                    let ok = u.startAccessingSecurityScopedResource()
                    defer { if ok { u.stopAccessingSecurityScopedResource() } }
                    if let d = try? Data(contentsOf: u) { await store.add(data: d, name: u.lastPathComponent) }
                }
            }
        }
        .photosPicker(isPresented: $pickingPhotos, selection: $photoItems, matching: .images)
        .onChange(of: photoItems) { _, items in
            guard !items.isEmpty else { return }
            Task {
                for (i, it) in items.enumerated() {
                    if let d = try? await it.loadTransferable(type: Data.self) {
                        let stamp = Date().formatted(.iso8601.year().month().day().time(includingFractionalSeconds: false)).replacingOccurrences(of: ":", with: "-")
                        await store.add(data: d, name: "Photo \(stamp)\(items.count > 1 ? "-\(i + 1)" : "").jpg")
                    }
                }
                photoItems = []
            }
        }
        .alert(TL("Nouveau dossier", "New folder"), isPresented: $newFolder) {
            TextField(TL("Nom", "Name"), text: $newName)
            Button(TL("Créer", "Create")) { let n = newName; Task { await store.makeFolder(n) }; newName = "" }
            Button(T("common.cancel"), role: .cancel) { newName = "" }
        }
        .alert(TL("Renommer", "Rename"), isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField(TL("Nom", "Name"), text: $newName)
            Button(TL("Renommer", "Rename")) { if let it = renaming { let n = newName; Task { await store.rename(it, to: n) } }; renaming = nil }
            Button(T("common.cancel"), role: .cancel) { renaming = nil }
        }
        .confirmationDialog(TL("Supprimer « \(deleting?.name ?? "") » ?", "Delete “\(deleting?.name ?? "")”?"),
                            isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), titleVisibility: .visible) {
            Button(T("common.delete"), role: .destructive) { if let it = deleting { Task { await store.delete(it) } }; deleting = nil }
        } message: { Text(deleting?.isFolder == true ? TL("Le dossier et tout son contenu seront supprimés.", "The folder and everything in it will be deleted.") : TL("Cette action est définitive.", "This can’t be undone.")) }
        .quickLookPreview($preview)
        .sheet(item: Binding(get: { share.map { ShareURL(url: $0) } }, set: { share = $0?.url })) { s in ActivityView(items: [s.url]) }
    }

    // MARK: Barre de titre

    private var titleBar: some View {
        HStack(spacing: 10) {
            HStack(spacing: 7) {
                trafficLight("#ff5f57", "xmark") { dismiss() }
                trafficLight("#febc2e", "minus") { dismiss() }
                trafficLight("#28c840", "plus") { grid.toggle() }
            }
            HStack(spacing: 2) {
                Button { store.back() } label: { Image(systemName: "chevron.left").frame(width: 26, height: 26) }.disabled(!store.canGoBack)
                Button { store.goForward() } label: { Image(systemName: "chevron.right").frame(width: 26, height: 26) }.disabled(!store.canGoForward)
            }
            .font(.system(size: 14, weight: .semibold))
            .buttonStyle(.plain)
            Text(store.title).font(.tako(.headline, weight: .bold)).lineLimit(1)
            Spacer(minLength: 4)
            if store.busy { ProgressView().controlSize(.small) }
            Button { grid.toggle() } label: { Image(systemName: grid ? "list.bullet" : "square.grid.2x2") }.buttonStyle(.plain)
            Menu {
                Button { newFolder = true } label: { Label(TL("Nouveau dossier", "New folder"), systemImage: "folder.badge.plus") }
                Button { importing = true } label: { Label(TL("Importer des fichiers", "Import files"), systemImage: "doc.badge.plus") }
                Button { pickingPhotos = true } label: { Label(TL("Importer des photos", "Import photos"), systemImage: "photo.badge.plus") }
            } label: { Image(systemName: "plus.circle.fill").font(.title3) }
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .foregroundStyle(p.foreground)
    }

    private func trafficLight(_ hex: String, _ symbol: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Circle().fill(Color(hex: hex)).frame(width: 13, height: 13)
                .overlay(Circle().strokeBorder(Color.black.opacity(0.15), lineWidth: 0.5))
                .overlay(Image(systemName: symbol).font(.system(size: 7, weight: .black)).foregroundStyle(.black.opacity(0.45)))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(symbol == "xmark" ? TL("Fermer", "Close") : (symbol == "minus" ? TL("Réduire", "Minimize") : TL("Changer de vue", "Switch view")))
    }

    // MARK: Barre latérale

    private var sidebar: some View {
        List {
            Section(TL("Emplacements", "Locations")) {
                placeRow(.cloud, "TakoCloud", "icloud.fill")
                placeRow(.device, TL("Sur cet iPhone", "On this iPhone"), "iphone")
            }
            Section(TL("Favoris", "Favorites")) {
                ForEach(TakoCloudStore.defaultFolders, id: \.self) { f in
                    Button { store.goTo([f]) } label: { Label(f, systemImage: "folder") }
                }
            }
        }
        .listStyle(.sidebar)
        .scrollContentBackground(.hidden)
    }

    private func placeRow(_ place: TakoCloudStore.Place, _ title: String, _ icon: String) -> some View {
        Button { store.switchPlace(place) } label: {
            Label(title, systemImage: icon).fontWeight(store.place == place ? .bold : .regular)
        }
    }

    private var compactPlaces: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                TakoChip(text: "TakoCloud", icon: "icloud.fill", selected: store.place == .cloud) { store.switchPlace(.cloud) }
                TakoChip(text: TL("Sur cet iPhone", "On this iPhone"), icon: "iphone", selected: store.place == .device) { store.switchPlace(.device) }
                ForEach(TakoCloudStore.defaultFolders, id: \.self) { f in
                    TakoChip(text: f, icon: "folder", selected: store.path == [f]) { store.goTo([f]) }
                }
            }
            .padding(.horizontal, 12).padding(.vertical, 8)
        }
    }

    // MARK: Contenu

    private var filtered: [CloudItem] {
        search.isEmpty ? store.items : store.items.filter { $0.name.localizedCaseInsensitiveContains(search) }
    }

    @ViewBuilder
    private var content: some View {
        VStack(spacing: 0) {
            HStack {
                Image(systemName: "magnifyingglass").foregroundStyle(p.secondary)
                TextField(TL("Rechercher", "Search"), text: $search).textInputAutocapitalization(.never)
            }
            .padding(8).background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 9))
            .padding(.horizontal, 12).padding(.top, 6)
            if !store.path.isEmpty { breadcrumb }
            if let e = store.error {
                cloudNotice(e)
            }
            ScrollView {
                if filtered.isEmpty && store.error == nil {
                    VStack(spacing: 8) {
                        Image(systemName: "folder").font(.system(size: 40)).foregroundStyle(Color(hex: "#5aa9f8"))
                        Text(TL("Dossier vide", "Empty folder")).font(.tako(.headline))
                        Text(TL("Touche + pour ajouter des fichiers, des photos ou un dossier.", "Tap + to add files, photos or a folder.")).font(.tako(.caption)).foregroundStyle(p.secondary)
                    }
                    .frame(maxWidth: .infinity).padding(.top, 60)
                } else if grid {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 92), spacing: 14)], spacing: 18) {
                        ForEach(filtered) { item in
                            gridCell(item)
                        }
                    }
                    .padding(14)
                } else {
                    LazyVStack(spacing: 0) {
                        ForEach(filtered) { item in
                            listRow(item)
                            Divider().opacity(0.3)
                        }
                    }
                    .padding(.horizontal, 12)
                }
            }
            .refreshable { await store.refresh() }
        }
    }

    private var breadcrumb: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 4) {
                Button(store.place == .cloud ? "TakoCloud" : TL("iPhone", "iPhone")) { store.goTo([]) }
                ForEach(Array(store.path.enumerated()), id: \.offset) { i, seg in
                    Image(systemName: "chevron.right").font(.caption2).foregroundStyle(p.secondary)
                    Button(seg) { store.goTo(Array(store.path.prefix(i + 1))) }
                }
            }
            .font(.tako(.caption, weight: .semibold))
            .padding(.horizontal, 14).padding(.top, 6)
        }
    }

    private func cloudNotice(_ e: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(e, systemImage: "exclamationmark.icloud.fill").font(.tako(.footnote, weight: .semibold)).foregroundStyle(p.warn)
            if store.place == .cloud && !account.isSignedIn {
                NavigationLink(value: AppPage.account) { Label(TL("Se connecter", "Sign in"), systemImage: "person.crop.circle") }
                    .buttonStyle(.glass).font(.tako(.footnote))
            }
        }
        .padding(12).frame(maxWidth: .infinity, alignment: .leading)
        .background(p.warn.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
        .padding(.horizontal, 12).padding(.top, 8)
    }

    private func gridCell(_ item: CloudItem) -> some View {
        VStack(spacing: 6) {
            Image(systemName: item.symbol)
                .font(.system(size: item.isFolder ? 50 : 40))
                .foregroundStyle(item.tint.gradient)
                .frame(height: 58)
                .shadow(color: .black.opacity(0.15), radius: 3, y: 2)
            Text(item.name).font(.tako(.caption, weight: .semibold)).lineLimit(2).multilineTextAlignment(.center)
                .padding(.horizontal, 4).padding(.vertical, 1)
                .background(selected == item.id ? Color.accentColor.opacity(0.85) : .clear, in: RoundedRectangle(cornerRadius: 4))
                .foregroundStyle(selected == item.id ? .white : p.foreground)
            if !item.isFolder { Text(Self.size(item.size)).font(.tako(.caption2)).foregroundStyle(p.secondary) }
        }
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { activate(item) }
        .onTapGesture { if selected == item.id { activate(item) } else { selected = item.id } }
        .contextMenu { menu(item) }
    }

    private func listRow(_ item: CloudItem) -> some View {
        HStack(spacing: 12) {
            Image(systemName: item.symbol).font(.title2).foregroundStyle(item.tint.gradient).frame(width: 34)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.name).font(.tako(.subheadline, weight: .semibold)).lineLimit(1)
                Text(L10n.shared.dateTimeString(item.modified) + (item.isFolder ? "" : " · " + Self.size(item.size)))
                    .font(.tako(.caption2)).foregroundStyle(p.secondary)
            }
            Spacer()
            if item.isFolder { Image(systemName: "chevron.right").font(.caption).foregroundStyle(p.secondary) }
        }
        .padding(.vertical, 9)
        .contentShape(Rectangle())
        .onTapGesture { activate(item) }
        .contextMenu { menu(item) }
    }

    @ViewBuilder
    private func menu(_ item: CloudItem) -> some View {
        Button { activate(item) } label: { Label(TL("Ouvrir", "Open"), systemImage: "arrow.up.forward.app") }
        if !item.isFolder {
            Button { Task { share = await store.localURL(for: item) } } label: { Label(TL("Partager", "Share"), systemImage: "square.and.arrow.up") }
        }
        Button { newName = item.name; renaming = item } label: { Label(TL("Renommer", "Rename"), systemImage: "pencil") }
        Button(role: .destructive) { deleting = item } label: { Label(T("common.delete"), systemImage: "trash") }
    }

    private func activate(_ item: CloudItem) {
        if item.isFolder { selected = nil; store.open(item) }
        else { Task { preview = await store.localURL(for: item) } }
    }

    private var statusBar: some View {
        HStack {
            Text("\(store.items.count) " + TL(store.items.count > 1 ? "éléments" : "élément", store.items.count > 1 ? "items" : "item"))
            Spacer()
            if store.quota > 0 {
                Text(TL("\(Self.size(max(store.quota - store.used, 0))) disponibles sur \(Self.size(store.quota))", "\(Self.size(max(store.quota - store.used, 0))) free of \(Self.size(store.quota))"))
            } else {
                Text(TL("\(Self.size(store.used)) sur cet iPhone · privé", "\(Self.size(store.used)) on this iPhone · private"))
            }
        }
        .font(.tako(.caption2)).foregroundStyle(p.secondary)
        .padding(.horizontal, 14).padding(.vertical, 8)
        .background(Color.primary.opacity(0.04))
    }

    static func size(_ b: Int) -> String { ByteCountFormatter.string(fromByteCount: Int64(b), countStyle: .file) }
}

private struct ShareURL: Identifiable { var url: URL; var id: String { url.absoluteString } }

struct ActivityView: UIViewControllerRepresentable {
    var items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController { UIActivityViewController(activityItems: items, applicationActivities: nil) }
    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}

// MARK: - Fond « Golden Gate »

/// Baie au coucher du soleil, brume et pont suspendu orange : le fond d'écran de la fenêtre TakoCloud. Dessiné une fois.
struct GoldenGateBackdrop: View {
    var body: some View {
        Canvas { g, s in
            let w = s.width, h = s.height
            g.fill(Path(CGRect(origin: .zero, size: s)), with: .linearGradient(
                Gradient(stops: [.init(color: Color(hex: "#2b3a67"), location: 0), .init(color: Color(hex: "#a45a7a"), location: 0.38),
                                 .init(color: Color(hex: "#f29a5b"), location: 0.6), .init(color: Color(hex: "#f7c56b"), location: 0.68),
                                 .init(color: Color(hex: "#3b5d7a"), location: 0.7), .init(color: Color(hex: "#16283d"), location: 1)]),
                startPoint: .zero, endPoint: CGPoint(x: 0, y: h)))
            // Soleil bas.
            let sun = CGRect(x: w * 0.62, y: h * 0.56, width: w * 0.22, height: w * 0.22)
            g.fill(Path(ellipseIn: sun), with: .radialGradient(Gradient(colors: [Color(hex: "#fff2c2"), Color(hex: "#ffb36b").opacity(0)]),
                                                                center: CGPoint(x: sun.midX, y: sun.midY), startRadius: 0, endRadius: sun.width * 0.6))
            // Collines.
            var hills = Path()
            hills.move(to: CGPoint(x: 0, y: h * 0.7))
            hills.addCurve(to: CGPoint(x: w * 0.35, y: h * 0.66), control1: CGPoint(x: w * 0.1, y: h * 0.6), control2: CGPoint(x: w * 0.25, y: h * 0.62))
            hills.addLine(to: CGPoint(x: w * 0.35, y: h * 0.7)); hills.addLine(to: CGPoint(x: 0, y: h * 0.7)); hills.closeSubpath()
            g.fill(hills, with: .color(Color(hex: "#3a2f4a").opacity(0.85)))
            // Pont : tours, câbles, tablier.
            let orange = Color(hex: "#c0362c")
            let deckY = h * 0.68
            let t1 = w * 0.22, t2 = w * 0.78, towerTop = h * 0.34
            for tx in [t1, t2] {
                for dx in [-w * 0.018, w * 0.018] {
                    g.fill(Path(CGRect(x: tx + dx - 3, y: towerTop, width: 6, height: deckY - towerTop + h * 0.04)), with: .color(orange))
                }
                for k in 0..<4 {
                    let y = towerTop + CGFloat(k) * (deckY - towerTop) / 4 + 6
                    g.fill(Path(CGRect(x: tx - w * 0.022, y: y, width: w * 0.044, height: 4)), with: .color(orange))
                }
            }
            var cable = Path()
            cable.move(to: CGPoint(x: -w * 0.1, y: deckY - h * 0.08))
            cable.addQuadCurve(to: CGPoint(x: t1, y: towerTop + 4), control: CGPoint(x: t1 * 0.5, y: deckY - h * 0.02))
            cable.addQuadCurve(to: CGPoint(x: t2, y: towerTop + 4), control: CGPoint(x: w / 2, y: deckY + h * 0.06))
            cable.addQuadCurve(to: CGPoint(x: w * 1.1, y: deckY - h * 0.08), control: CGPoint(x: (t2 + w) / 2, y: deckY - h * 0.02))
            g.stroke(cable, with: .color(orange), lineWidth: 2.5)
            // Suspentes.
            var x = t1 + 8
            while x < t2 - 4 {
                let u = (x - t1) / (t2 - t1)
                let cy = towerTop + 4 + (deckY + h * 0.06 - towerTop - 4) * 4 * u * (1 - u) * 0.5 + (u * (1 - u)) * 0
                g.stroke(Path { $0.move(to: CGPoint(x: x, y: min(cy, deckY))); $0.addLine(to: CGPoint(x: x, y: deckY)) }, with: .color(orange.opacity(0.7)), lineWidth: 0.8)
                x += 9
            }
            g.fill(Path(CGRect(x: 0, y: deckY, width: w, height: 5)), with: .color(Color(hex: "#8e2a22")))
            // Brume.
            g.fill(Path(CGRect(x: 0, y: deckY + 2, width: w, height: h * 0.08)), with: .linearGradient(
                Gradient(colors: [Color.white.opacity(0.35), Color.white.opacity(0)]), startPoint: CGPoint(x: 0, y: deckY), endPoint: CGPoint(x: 0, y: deckY + h * 0.08)))
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
