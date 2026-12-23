import SwiftUI

// MARK: - 51.4 : console d'administration (propriétaire uniquement)
//
// La protection est côté serveur : chaque appel à /app/api/admin/… vérifie que le jeton de session appartient
// à l'un des comptes du propriétaire. Sans ce compte, la console ne montre rien et ne peut rien modifier.

@MainActor
final class AdminStore: ObservableObject {
    static let shared = AdminStore()
    private let tokenKey = "takologs-admin-token"
    private let emailKey = "takologs-admin-email"

    @Published private(set) var token: String?
    @Published private(set) var email: String?
    @Published var overview: [String: Any] = [:]
    @Published var loading = false
    @Published var error: String?

    var signedIn: Bool { token != nil }

    init() {
        token = Keychain.get(tokenKey)
        email = UserDefaults.standard.string(forKey: emailKey)
    }

    func login(email: String, password: String) async {
        error = nil; loading = true
        defer { loading = false }
        let mail = email.trimmingCharacters(in: .whitespaces).lowercased()
        var comps = URLComponents(url: TakoWeb.site.appendingPathComponent("auth-api.php"), resolvingAgainstBaseURL: false)!
        comps.queryItems = [URLQueryItem(name: "action", value: "login")]
        do {
            let (data, _) = try await jsonRequest(comps.url!, body: ["email": mail, "password": password])
            guard let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { throw TakoWeb.Failure(code: "bad_response") }
            guard let t = obj["token"] as? String else { throw TakoWeb.Failure(code: (obj["error"] as? String) ?? "invalid_credentials") }
            token = t
            self.email = mail
            await refresh()
            if overview.isEmpty {
                // Connecté, mais pas un compte du propriétaire : on n'enregistre rien.
                token = nil
                if error == nil { error = TakoWeb.Failure(code: "unauthorized").errorDescription }
                return
            }
            Keychain.set(t, for: tokenKey)
            UserDefaults.standard.set(mail, forKey: emailKey)
            Haptics.success()
        } catch let f as TakoWeb.Failure {
            error = f.code == "invalid_credentials" ? AccountStore.message(for: f.code) : f.errorDescription
        } catch {
            self.error = error.localizedDescription
        }
    }

    func logout() {
        token = nil; overview = [:]
        Keychain.remove(tokenKey)
    }

    func refresh() async {
        guard let token else { return }
        loading = true; defer { loading = false }
        do {
            overview = try await TakoWeb.call("admin/overview", method: "GET", bearer: token)
            error = nil
        } catch let f as TakoWeb.Failure {
            if f.code == "unauthorized" { logout() }
            error = f.errorDescription
        } catch { self.error = error.localizedDescription }
    }

    /// Envoie une action d'administration ; renvoie un message à afficher.
    @discardableResult
    func send(_ path: String, _ body: [String: Any]) async -> String {
        guard let token else { return TakoWeb.Failure(code: "unauthorized").errorDescription ?? "" }
        do {
            let r = try await TakoWeb.call("admin/" + path, body: body, bearer: token)
            Haptics.success()
            await refresh()
            if let sent = r["sent"] as? Int {
                return TL("Envoyé à \(sent) adresse(s), \(r["failed"] as? Int ?? 0) échec(s).", "Sent to \(sent) address(es), \(r["failed"] as? Int ?? 0) failure(s).")
            }
            return TL("Enregistré ✓", "Saved ✓")
        } catch {
            Haptics.warning()
            return error.localizedDescription
        }
    }

    // Accès pratiques à l'aperçu
    var stats: [String: Any] { overview["stats"] as? [String: Any] ?? [:] }
    var seo: [String: Any] { overview["seo"] as? [String: Any] ?? [:] }
    var announcement: [String: Any]? { overview["announcement"] as? [String: Any] }
    var subscribers: [[String: Any]] { overview["subscribers"] as? [[String: Any]] ?? [] }
    var sends: [[String: Any]] { overview["sends"] as? [[String: Any]] ?? [] }
    var posts: [[String: Any]] { overview["posts"] as? [[String: Any]] ?? [] }
}

struct AdminConsoleView: View {
    @ObservedObject private var admin = AdminStore.shared
    @EnvironmentObject private var account: AccountStore
    @Environment(\.palette) private var p
    @State private var email = ""
    @State private var password = ""
    @State private var open: URL?

    var body: some View {
        SettingsPage(kicker: TL("Propriétaire", "Owner"), title: TL("Console admin", "Admin console"), icon: "server.rack") {
            if !admin.signedIn {
                SCard(title: TL("Connexion administrateur", "Admin sign-in")) {
                    Text(TL("Seuls les comptes du propriétaire du site ont accès à cette console. Le serveur vérifie chaque action.",
                            "Only the site owner's accounts can use this console. The server checks every action."))
                        .font(.tako(.caption)).foregroundStyle(p.secondary)
                    TextField(TL("E-mail", "Email"), text: $email)
                        .textFieldStyle(.roundedBorder).keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never).autocorrectionDisabled().textContentType(.username)
                    SecureField(TL("Mot de passe", "Password"), text: $password)
                        .textFieldStyle(.roundedBorder).textContentType(.password)
                    if let e = admin.error { Text(e).font(.tako(.caption, weight: .semibold)).foregroundStyle(p.danger) }
                    Button {
                        Task { await admin.login(email: email, password: password); password = "" }
                    } label: {
                        HStack { if admin.loading { ProgressView() }; Text(TL("Se connecter", "Sign in")).font(.tako(.headline)) }
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glassProminent)
                    .disabled(admin.loading || email.isEmpty || password.count < 8)
                }
                .onAppear { if email.isEmpty { email = admin.email ?? account.user?.email ?? "" } }
            } else {
                AdminDashboard(open: $open)
            }
        }
        .refreshable { await admin.refresh() }
        .task { if admin.signedIn && admin.overview.isEmpty { await admin.refresh() } }
        .sheet(item: $open) { SafariView(url: $0).ignoresSafeArea() }
    }
}

private struct AdminDashboard: View {
    @Binding var open: URL?
    @ObservedObject private var admin = AdminStore.shared
    @Environment(\.palette) private var p

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label(admin.email ?? "", systemImage: "person.badge.key.fill").font(.tako(.footnote, weight: .semibold)).foregroundStyle(p.secondary)
                Spacer()
                if admin.loading { ProgressView() }
                Button { Task { await admin.refresh() } } label: { Image(systemName: "arrow.clockwise") }
            }
            if let e = admin.error { Text(e).font(.tako(.caption)).foregroundStyle(p.danger) }

            SCard(title: TL("Tableau de bord", "Dashboard")) {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 10)], spacing: 10) {
                    stat("person.2.fill", TL("Comptes", "Accounts"), admin.stats["users"])
                    stat("checkmark.seal.fill", TL("Vérifiés", "Verified"), admin.stats["verified"])
                    stat("eye.fill", TL("Visites (jour)", "Visits (today)"), admin.stats["hitsToday"])
                    stat("newspaper.fill", TL("Articles", "Articles"), admin.stats["posts"])
                    stat("link", TL("Sessions part.", "Shared sess."), admin.stats["shared"])
                    stat("bell.fill", TL("Abonnés push", "Push subs"), admin.stats["push"])
                    stat("envelope.fill", TL("Newsletter", "Newsletter"), admin.stats["newsletter"])
                }
            }

            NavigationLink { AdminBlogView() } label: { row("square.and.pencil", TL("Blog (éditeur)", "Blog (editor)"), TL("Écrire, modifier, publier les articles comme sur WordPress", "Write, edit and publish posts like WordPress")) }
            NavigationLink { AdminMediaView() } label: { row("photo.on.rectangle.angled", TL("Médiathèque / fichiers", "Media / files"), TL("Images du site : téléverser, copier le lien, supprimer", "Site images: upload, copy link, delete")) }
            NavigationLink { AdminSEOView() } label: { row("magnifyingglass", TL("SEO et maintenance", "SEO & maintenance"), TL("Titre, description, image de partage, bandeau maintenance", "Title, description, share image, maintenance banner")) }
            NavigationLink { AdminAnnounceView() } label: { row("megaphone.fill", TL("Annonce et notifications", "Announcement & notifications"), TL("Fenêtre d’annonce du site, notification à tous", "Site announcement popup, notification to all")) }
            NavigationLink { AdminNewsletterView() } label: { row("envelope.badge.fill", TL("Newsletter", "Newsletter"), TL("Abonnés, aperçu, envoi test puis envoi à tous", "Subscribers, preview, test send then send to all")) }
            NavigationLink { AdminInjectView() } label: { row("chevron.left.forwardslash.chevron.right", TL("Injection de code (site)", "Code injection (site)"), TL("CSS et JavaScript ajoutés en direct à toutes les pages", "CSS and JavaScript added live to every page")) }
            NavigationLink { AdminLiveConfigView() } label: { row("dot.radiowaves.left.and.right", TL("App en direct", "Live app"), TL("Bandeau, maintenance, version minimale, options : sans mise à jour", "Banner, maintenance, minimum version, flags: no update needed")) }

            SCard(title: TL("Raccourcis", "Shortcuts")) {
                Button { open = URL(string: "https://www.takologs.com/cms-admin") } label: { Label(TL("Admin complète du site (CMS)", "Full site admin (CMS)"), systemImage: "rectangle.and.pencil.and.ellipsis") }
                Button { open = URL(string: "https://dash.cloudflare.com") } label: { Label("Cloudflare", systemImage: "cloud.fill") }
                Button { open = TakoWeb.site } label: { Label("takologs.com", systemImage: "safari.fill") }
            }

            Button(role: .destructive) { admin.logout() } label: {
                Label(TL("Se déconnecter de la console", "Sign out of the console"), systemImage: "rectangle.portrait.and.arrow.right").frame(maxWidth: .infinity)
            }
            .buttonStyle(.glass)
        }
    }

    private func stat(_ icon: String, _ label: String, _ v: Any?) -> some View {
        VStack(spacing: 4) {
            Image(systemName: icon).foregroundStyle(p.accent)
            Text("\((v as? Int) ?? (v as? NSNumber)?.intValue ?? 0)").font(.tako(.title2, weight: .bold)).monospacedDigit()
            Text(label).font(.tako(.caption2)).foregroundStyle(p.secondary).lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(p.accent.opacity(0.1)))
    }

    private func row(_ icon: String, _ title: String, _ info: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon).font(.title3).foregroundStyle(p.accent).frame(width: 30)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.tako(.headline))
                Text(info).font(.tako(.caption)).foregroundStyle(p.secondary)
            }
            Spacer()
            Image(systemName: "chevron.right").foregroundStyle(p.secondary)
        }
        .padding(16).glassCard(radius: 20, interactive: true)
    }
}

// MARK: SEO

private struct AdminSEOView: View {
    @ObservedObject private var admin = AdminStore.shared
    @Environment(\.palette) private var p
    @State private var title = ""
    @State private var desc = ""
    @State private var image = ""
    @State private var maintenance = false
    @State private var msg: String?

    var body: some View {
        SettingsPage(kicker: TL("Console admin", "Admin console"), title: "SEO", icon: "magnifyingglass") {
            SCard(title: TL("Référencement et partage", "Search & sharing")) {
                field(TL("Titre (onglet, Google, partage)", "Title (tab, Google, sharing)"), $title, limit: 70)
                VStack(alignment: .leading, spacing: 4) {
                    Text(TL("Description", "Description")).font(.tako(.caption, weight: .bold)).foregroundStyle(p.secondary)
                    TextEditor(text: $desc).frame(minHeight: 90).scrollContentBackground(.hidden).padding(6)
                        .background(RoundedRectangle(cornerRadius: 12).fill(p.accent.opacity(0.08)))
                    Text("\(desc.count) / 160 \(desc.count > 160 ? TL("· trop long pour Google", "· too long for Google") : "")")
                        .font(.tako(.caption2)).foregroundStyle(desc.count > 160 ? p.warn : p.secondary)
                }
                field(TL("Image de partage (URL)", "Share image (URL)"), $image, limit: 500)
            }
            SCard(title: TL("Aperçu Google", "Google preview")) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("www.takologs.com").font(.system(size: 12)).foregroundStyle(p.secondary)
                    Text(title.isEmpty ? "TakoLogs" : title).font(.system(size: 18)).foregroundStyle(Color(hex: "#1a0dab")).lineLimit(1)
                    Text(desc.isEmpty ? TL("(description)", "(description)") : desc).font(.system(size: 13)).foregroundStyle(Color(white: 0.3)).lineLimit(2)
                }
                .padding(12).frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 12).fill(Color.white))
            }
            SCard(title: TL("Maintenance", "Maintenance")) {
                Toggle(TL("Bandeau « maintenance en cours » sur le site", "“Maintenance in progress” banner on the site"), isOn: $maintenance)
            }
            if let msg { Text(msg).font(.tako(.footnote, weight: .semibold)).foregroundStyle(p.secondary) }
            Button {
                Task { msg = await admin.send("seo", ["title": title, "description": desc, "image": image, "maintenance": maintenance]) }
            } label: { Label(TL("Enregistrer", "Save"), systemImage: "checkmark").frame(maxWidth: .infinity) }
                .buttonStyle(.glassProminent)
        }
        .onAppear {
            title = admin.seo["title"] as? String ?? ""
            desc = admin.seo["description"] as? String ?? ""
            image = admin.seo["image"] as? String ?? ""
            maintenance = admin.seo["maintenance"] as? Bool ?? false
        }
    }

    private func field(_ label: String, _ text: Binding<String>, limit: Int) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.tako(.caption, weight: .bold)).foregroundStyle(p.secondary)
            TextField(label, text: text).textFieldStyle(.roundedBorder).textInputAutocapitalization(.never)
            if text.wrappedValue.count > limit { Text("\(text.wrappedValue.count) / \(limit)").font(.tako(.caption2)).foregroundStyle(p.warn) }
        }
    }
}

// MARK: Annonce et notifications

private struct AdminAnnounceView: View {
    @ObservedObject private var admin = AdminStore.shared
    @Environment(\.palette) private var p
    @State private var aTitle = ""
    @State private var aText = ""
    @State private var aLink = ""
    @State private var aButton = ""
    @State private var aKind = "info"
    @State private var nTitle = ""
    @State private var nText = ""
    @State private var nLink = ""
    @State private var msg: String?
    @State private var confirmNotify = false

    var body: some View {
        SettingsPage(kicker: TL("Console admin", "Admin console"), title: TL("Annonces", "Announcements"), icon: "megaphone.fill") {
            SCard(title: TL("Fenêtre d’annonce du site", "Site announcement popup")) {
                if let a = admin.announcement, let t = a["title"] as? String {
                    Label(TL("En ligne : \(t)", "Live: \(t)"), systemImage: "dot.radiowaves.left.and.right").font(.tako(.caption, weight: .semibold)).foregroundStyle(p.good)
                }
                Picker(TL("Type", "Type"), selection: $aKind) {
                    Text(TL("Info", "Info")).tag("info"); Text(TL("Nouveauté", "New")).tag("nouveaute"); Text(TL("Alerte", "Alert")).tag("alerte")
                }.pickerStyle(.segmented)
                TextField(TL("Titre", "Title"), text: $aTitle).textFieldStyle(.roundedBorder)
                TextField(TL("Texte", "Text"), text: $aText, axis: .vertical).lineLimit(3...6).textFieldStyle(.roundedBorder)
                TextField(TL("Lien (facultatif)", "Link (optional)"), text: $aLink).textFieldStyle(.roundedBorder).textInputAutocapitalization(.never)
                TextField(TL("Texte du bouton (facultatif)", "Button text (optional)"), text: $aButton).textFieldStyle(.roundedBorder)
                HStack {
                    Button { Task { msg = await admin.send("announcement", ["title": aTitle, "text": aText, "link": aLink, "button": aButton, "kind": aKind]) } } label: {
                        Label(TL("Publier", "Publish"), systemImage: "paperplane.fill").frame(maxWidth: .infinity)
                    }.buttonStyle(.glassProminent).disabled(aTitle.isEmpty)
                    Button(role: .destructive) { Task { msg = await admin.send("announcement", ["clear": true]) } } label: {
                        Label(TL("Retirer", "Remove"), systemImage: "xmark").frame(maxWidth: .infinity)
                    }.buttonStyle(.glass)
                }
            }
            SCard(title: TL("Notification à tous (iPhone, Mac et site)", "Notification to everyone (iPhone, Mac and website)")) {
                TextField(TL("Titre", "Title"), text: $nTitle).textFieldStyle(.roundedBorder)
                TextField(TL("Texte", "Text"), text: $nText, axis: .vertical).lineLimit(2...5).textFieldStyle(.roundedBorder)
                TextField(TL("Lien (facultatif)", "Link (optional)"), text: $nLink).textFieldStyle(.roundedBorder).textInputAutocapitalization(.never)
                // Aperçu de la notification iOS
                HStack(alignment: .top, spacing: 10) {
                    Image("PreviewAppIcon").resizable().scaledToFit().frame(width: 34, height: 34).clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    VStack(alignment: .leading, spacing: 2) {
                        HStack { Text("TAKOLOGS").font(.tako(.caption2, weight: .bold)).foregroundStyle(p.secondary); Spacer(); Text(TL("maintenant", "now")).font(.tako(.caption2)).foregroundStyle(p.secondary) }
                        Text(nTitle.isEmpty ? TL("Titre", "Title") : nTitle).font(.tako(.subheadline, weight: .bold))
                        if !nText.isEmpty { Text(nText).font(.tako(.footnote)).lineLimit(4) }
                    }
                }
                .padding(12).background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                Text(TL("Elle s’affiche en notification sur les iPhone et Mac qui ont TakoLogs (à l’ouverture de l’app ou lors de l’actualisation en arrière-plan décidée par iOS : pas instantané sans compte Apple Developer payant), dans la cloche du site et dans la prochaine newsletter.",
                        "It shows as a notification on iPhones and Macs with TakoLogs (when the app opens or during iOS background refresh: not instant without a paid Apple Developer account), in the site's bell and in the next newsletter."))
                    .font(.tako(.caption)).foregroundStyle(p.secondary)
                Button { confirmNotify = true } label: { Label(TL("Envoyer la notification", "Send notification"), systemImage: "bell.badge.fill").frame(maxWidth: .infinity) }
                    .buttonStyle(.glassProminent).disabled(nTitle.isEmpty)
            }
            if let msg { Text(msg).font(.tako(.footnote, weight: .semibold)).foregroundStyle(p.secondary) }
        }
        .confirmationDialog(TL("Envoyer « \(nTitle) » à tous les utilisateurs ?", "Send “\(nTitle)” to all users?"), isPresented: $confirmNotify, titleVisibility: .visible) {
            Button(TL("Envoyer", "Send")) { Task { msg = await admin.send("notify", ["title": nTitle, "text": nText, "link": nLink, "kind": "info"]); nTitle = ""; nText = ""; nLink = ""; await RemoteNotices.check() } }
        }
        .onAppear {
            if let a = admin.announcement {
                aTitle = a["title"] as? String ?? ""; aText = a["text"] as? String ?? ""; aLink = a["link"] as? String ?? ""
                aButton = a["button"] as? String ?? ""; aKind = a["kind"] as? String ?? "info"
            }
        }
    }
}

// MARK: Newsletter

private struct AdminNewsletterView: View {
    @ObservedObject private var admin = AdminStore.shared
    @Environment(\.palette) private var p
    @State private var slug = ""
    @State private var subject = "La newsletter TakoLogs"
    @State private var intro = ""
    @State private var preview: String?
    @State private var msg: String?
    @State private var confirmAll = false
    @State private var busy = false

    private var active: Int { admin.subscribers.filter { ($0["status"] as? String) == "active" }.count }

    var body: some View {
        SettingsPage(kicker: TL("Console admin", "Admin console"), title: TL("Newsletter", "Newsletter"), icon: "envelope.badge.fill") {
            SCard(title: TL("Édition", "Issue")) {
                Picker(TL("Article mis en avant", "Featured article"), selection: $slug) {
                    Text(TL("Le plus récent", "Most recent")).tag("")
                    ForEach(admin.posts.indices, id: \.self) { i in
                        Text(admin.posts[i]["title"] as? String ?? "").tag(admin.posts[i]["slug"] as? String ?? "")
                    }
                }
                TextField(TL("Objet de l’e-mail", "Email subject"), text: $subject).textFieldStyle(.roundedBorder)
                TextField(TL("Phrase d’accroche (facultatif)", "Opening line (optional)"), text: $intro).textFieldStyle(.roundedBorder)
                HStack {
                    Button { Task { await loadPreview() } } label: { Label(TL("Aperçu", "Preview"), systemImage: "eye").frame(maxWidth: .infinity) }
                        .buttonStyle(.glass)
                    Button { Task { busy = true; msg = await admin.send("newsletter/send", payload(test: true)); busy = false } } label: {
                        Label(TL("M’envoyer un test", "Send me a test"), systemImage: "paperplane").frame(maxWidth: .infinity)
                    }.buttonStyle(.glass)
                }
                Button { confirmAll = true } label: {
                    HStack { if busy { ProgressView() }; Label(TL("Envoyer à \(active) abonné(s)", "Send to \(active) subscriber(s)"), systemImage: "paperplane.fill") }.frame(maxWidth: .infinity)
                }
                .buttonStyle(.glassProminent).disabled(active == 0 || busy)
                Text(TL("Envoi par lots de 25 au maximum (limite du service d’e-mail).", "Sent in batches of up to 25 (email service limit)."))
                    .font(.tako(.caption2)).foregroundStyle(p.secondary)
                if let msg { Text(msg).font(.tako(.footnote, weight: .semibold)).foregroundStyle(p.secondary) }
            }
            SCard(title: TL("Abonnés (\(active))", "Subscribers (\(active))")) {
                if admin.subscribers.isEmpty { Text(TL("Personne pour l’instant.", "Nobody yet.")).font(.tako(.caption)).foregroundStyle(p.secondary) }
                ForEach(admin.subscribers.indices, id: \.self) { i in
                    let s = admin.subscribers[i]
                    HStack {
                        Text(s["email"] as? String ?? "").font(.tako(.subheadline)).lineLimit(1)
                        Spacer()
                        Text((s["status"] as? String) == "active" ? (s["source"] as? String ?? "") : TL("désabonné", "unsubscribed"))
                            .font(.tako(.caption2)).foregroundStyle(p.secondary)
                    }
                }
            }
            if !admin.sends.isEmpty {
                SCard(title: TL("Derniers envois", "Recent sends")) {
                    ForEach(admin.sends.indices, id: \.self) { i in
                        let s = admin.sends[i]
                        HStack {
                            Text(((s["test"] as? Int) == 1 ? "🧪 " : "") + (s["subject"] as? String ?? "")).font(.tako(.caption)).lineLimit(1)
                            Spacer()
                            Text("\(s["sent"] as? Int ?? 0) ✓ · \(s["failed"] as? Int ?? 0) ✗").font(.tako(.caption2)).foregroundStyle(p.secondary)
                        }
                    }
                }
            }
        }
        .sheet(isPresented: Binding(get: { preview != nil }, set: { if !$0 { preview = nil } })) {
            NavigationStack {
                HTMLPreview(html: preview ?? "")
                    .ignoresSafeArea(edges: .bottom)
                    .navigationTitle(TL("Aperçu", "Preview")).navigationBarTitleDisplayMode(.inline)
                    .toolbar { ToolbarItem(placement: .confirmationAction) { Button("OK") { preview = nil } } }
            }
        }
        .confirmationDialog(TL("Envoyer « \(subject) » à \(active) abonné(s) ? Cette action ne peut pas être annulée.", "Send “\(subject)” to \(active) subscriber(s)? This can't be undone."), isPresented: $confirmAll, titleVisibility: .visible) {
            Button(TL("Envoyer à tous", "Send to all")) { Task { busy = true; msg = await admin.send("newsletter/send", payload(test: false)); busy = false } }
        }
    }

    private func payload(test: Bool) -> [String: Any] {
        var b: [String: Any] = ["subject": subject, "test": test]
        if !slug.isEmpty { b["slug"] = slug }
        if !intro.isEmpty { b["intro"] = intro }
        return b
    }

    private func loadPreview() async {
        var q = "newsletter/preview?subject=" + (subject.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "")
        if !slug.isEmpty { q += "&slug=" + (slug.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "") }
        if !intro.isEmpty { q += "&intro=" + (intro.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "") }
        do { preview = try await TakoWeb.html(q, bearer: admin.token) } catch { msg = error.localizedDescription }
    }
}

// MARK: Injection de code (site)

private struct AdminInjectView: View {
    @ObservedObject private var admin = AdminStore.shared
    @Environment(\.palette) private var p
    @State private var css = ""
    @State private var js = ""
    @State private var msg: String?
    @State private var confirm = false

    var body: some View {
        SettingsPage(kicker: TL("Console admin", "Admin console"), title: TL("Injection de code", "Code injection"), icon: "chevron.left.forwardslash.chevron.right") {
            SCard {
                Label(TL("Ce code est ajouté à toutes les pages de takologs.com, pour tous les visiteurs, dès l’enregistrement. Une erreur de JavaScript est isolée (try/catch), mais un CSS peut casser l’affichage : garde une copie.",
                         "This code is added to every page of takologs.com, for every visitor, as soon as you save. JavaScript errors are contained (try/catch), but CSS can break the layout: keep a copy."),
                      systemImage: "exclamationmark.triangle.fill")
                    .font(.tako(.caption)).foregroundStyle(p.warn)
            }
            editor("CSS", $css, sample: ":root { --tl-accent: #c8964f; }")
            editor("JavaScript", $js, sample: "console.log('TakoLogs');")
            if let msg { Text(msg).font(.tako(.footnote, weight: .semibold)).foregroundStyle(p.secondary) }
            HStack {
                Button { confirm = true } label: { Label(TL("Mettre en ligne", "Publish"), systemImage: "bolt.fill").frame(maxWidth: .infinity) }
                    .buttonStyle(.glassProminent)
                Button(role: .destructive) { Task { msg = await admin.send("inject", ["css": "", "js": ""]); css = ""; js = "" } } label: {
                    Label(TL("Tout retirer", "Remove all"), systemImage: "trash").frame(maxWidth: .infinity)
                }.buttonStyle(.glass)
            }
        }
        .confirmationDialog(TL("Mettre ce code en ligne sur takologs.com ?", "Publish this code on takologs.com?"), isPresented: $confirm, titleVisibility: .visible) {
            Button(TL("Mettre en ligne", "Publish")) { Task { msg = await admin.send("inject", ["css": css, "js": js]) } }
        }
        .onAppear { css = admin.overview["injectCss"] as? String ?? ""; js = admin.overview["injectJs"] as? String ?? "" }
    }

    private func editor(_ title: String, _ text: Binding<String>, sample: String) -> some View {
        SCard(title: title) {
            ZStack(alignment: .topLeading) {
                TextEditor(text: text)
                    .font(.system(.footnote, design: .monospaced))
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                    .frame(minHeight: 150).scrollContentBackground(.hidden).padding(6)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Color.black.opacity(0.06)))
                if text.wrappedValue.isEmpty {
                    Text(sample).font(.system(.footnote, design: .monospaced)).foregroundStyle(p.secondary.opacity(0.6))
                        .padding(12).allowsHitTesting(false)
                }
            }
            Text("\(text.wrappedValue.count) / 20000").font(.tako(.caption2)).foregroundStyle(p.secondary)
        }
    }
}

// MARK: App en direct

private struct AdminLiveConfigView: View {
    @ObservedObject private var admin = AdminStore.shared
    @ObservedObject private var live = LiveConfig.shared
    @Environment(\.palette) private var p
    @State private var banner = ""
    @State private var bannerLink = ""
    @State private var bannerKind = "info"
    @State private var maintenance = ""
    @State private var minVersion = ""
    @State private var json = "{}"
    @State private var advanced = false
    @State private var msg: String?

    var body: some View {
        SettingsPage(kicker: TL("Console admin", "Admin console"), title: TL("App en direct", "Live app"), icon: "dot.radiowaves.left.and.right") {
            SCard {
                Text(TL("Ces réglages sont lus par toutes les apps TakoLogs au lancement : ils changent l’app sans publier de mise à jour.",
                        "Every TakoLogs app reads these settings at launch: they change the app without shipping an update."))
                    .font(.tako(.caption)).foregroundStyle(p.secondary)
            }
            SCard(title: TL("Bandeau sur l’accueil de l’app", "Banner on the app home")) {
                Picker("", selection: $bannerKind) { Text("Info").tag("info"); Text(TL("Alerte", "Alert")).tag("alert") }.pickerStyle(.segmented)
                TextField(TL("Message (vide = pas de bandeau)", "Message (empty = no banner)"), text: $banner, axis: .vertical).lineLimit(2...4).textFieldStyle(.roundedBorder)
                TextField(TL("Lien au toucher (facultatif)", "Link on tap (optional)"), text: $bannerLink).textFieldStyle(.roundedBorder).textInputAutocapitalization(.never)
            }
            SCard(title: TL("Maintenance et version", "Maintenance & version")) {
                TextField(TL("Message de maintenance (vide = rien)", "Maintenance message (empty = none)"), text: $maintenance).textFieldStyle(.roundedBorder)
                TextField(TL("Version minimale (ex. 51.4)", "Minimum version (e.g. 51.4)"), text: $minVersion).textFieldStyle(.roundedBorder).keyboardType(.decimalPad)
                Text(TL("Sous cette version, l’app propose de se mettre à jour.", "Below this version, the app offers an update."))
                    .font(.tako(.caption2)).foregroundStyle(p.secondary)
            }
            DisclosureGroup(isExpanded: $advanced) {
                TextEditor(text: $json)
                    .font(.system(.footnote, design: .monospaced))
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                    .frame(minHeight: 180).scrollContentBackground(.hidden).padding(6)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Color.black.opacity(0.06)))
                Text(TL("JSON complet (options « flags », etc.). Il remplace les champs ci-dessus s’il est modifié.", "Full JSON (“flags” options, etc.). It overrides the fields above if edited."))
                    .font(.tako(.caption2)).foregroundStyle(p.secondary)
            } label: { Text(TL("JSON avancé", "Advanced JSON")).font(.tako(.headline)) }
                .padding(16).glassCard()
            if let msg { Text(msg).font(.tako(.footnote, weight: .semibold)).foregroundStyle(p.secondary) }
            Button { Task { await save() } } label: { Label(TL("Publier dans les apps", "Publish to apps"), systemImage: "dot.radiowaves.up.forward").frame(maxWidth: .infinity) }
                .buttonStyle(.glassProminent)
        }
        .onAppear { load() }
    }

    private func load() {
        let txt = admin.overview["appConfig"] as? String ?? "{}"
        json = txt
        let o = (try? JSONSerialization.jsonObject(with: Data(txt.utf8))) as? [String: Any] ?? [:]
        banner = o["banner"] as? String ?? ""
        bannerLink = o["bannerLink"] as? String ?? ""
        bannerKind = o["bannerKind"] as? String ?? "info"
        maintenance = o["maintenance"] as? String ?? ""
        minVersion = o["minVersion"] as? String ?? ""
    }

    private func save() async {
        var o: [String: Any]
        if advanced {
            guard let parsed = (try? JSONSerialization.jsonObject(with: Data(json.utf8))) as? [String: Any] else {
                msg = TakoWeb.Failure(code: "invalid_json").errorDescription; return
            }
            o = parsed
        } else {
            o = (try? JSONSerialization.jsonObject(with: Data(json.utf8))) as? [String: Any] ?? [:]
            o["banner"] = banner; o["bannerLink"] = bannerLink; o["bannerKind"] = bannerKind
            o["maintenance"] = maintenance; o["minVersion"] = minVersion
        }
        guard let d = try? JSONSerialization.data(withJSONObject: o, options: [.sortedKeys]), let txt = String(data: d, encoding: .utf8) else { return }
        msg = await admin.send("config", ["json": txt])
        json = txt
        await live.refresh()
    }
}
