import SwiftUI

// MARK: - Carte « session en cours »

struct LiveSessionCard: View {
    let session: LiveSession
    @EnvironmentObject private var catalog: Catalog
    @EnvironmentObject private var prefs: UserPrefs
    @EnvironmentObject private var add: AddCoordinator
    @Environment(\.palette) private var p
    var onOpen: () -> Void

    var body: some View {
        let hue = p.accent
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label(T("home.liveTitle"), systemImage: "waveform.path.ecg").font(.tako(.subheadline, weight: .bold)).foregroundStyle(hue)
                Spacer()
                Text(WidgetSync.phaseLabel(session.phaseCode)).font(.tako(.caption, weight: .bold))
                    .padding(.horizontal, 10).padding(.vertical, 4).glassEffect(.regular.tint(hue.opacity(0.3)), in: Capsule())
            }
            let series = SessionSummary.series(session, catalog: catalog, prefs: prefs, fallback: hue, count: session.curve.count)
            Group {
                if (MusicEngine.shared.isPlaying && MusicEngine.shared.experienceId == session.experience.id) || SessionSummary.unified || series.count < 2 {
                    DancingCurveView(points: session.curve, nowFraction: session.nowFraction,
                                     accent: SessionSummary.unified || series.isEmpty ? hue : series[0].color, experienceId: session.experience.id)
                } else {
                    TakoSessionCurve(combined: session.curve, series: series, nowFraction: session.nowFraction, accent: hue)
                }
            }
                .frame(height: 120)
            HStack {
                Text(L10n.shared.timeString(session.start)).font(.tako(.caption2)).foregroundStyle(p.secondary)
                Spacer()
                // Lot 03 : temps écoulé, mis à jour chaque minute.
                TimelineView(.periodic(from: .now, by: 60)) { ctx in
                    Text(TL("depuis \(SessionSummary.durationText(ctx.date.timeIntervalSince(session.start)))",
                            "\(SessionSummary.durationText(ctx.date.timeIntervalSince(session.start))) in"))
                        .font(.tako(.caption2, weight: .bold)).foregroundStyle(hue)
                }
                Spacer()
                Text(T("active.until", ["time": L10n.shared.timeString(session.end)])).font(.tako(.caption2)).foregroundStyle(p.secondary)
            }
            FlowLayout(spacing: 6) {
                ForEach(session.items) { it in
                    TakoChip(text: "\(prefs.emoji(for: it.substance, name: it.ingestion.substanceName)) \(prefs.displayName(it.ingestion.substanceName, substance: it.substance))\(it.ingestion.dose.map { " \(fmtNumber($0))\(it.ingestion.doseUnit)" } ?? "")",
                             color: prefs.color(for: it.ingestion, substance: it.substance, fallback: hue))
                }
            }
            // Lot 03 : actions rapides (ajouter une prise à cette session, ouvrir pour écrire une note).
            HStack(spacing: 10) {
                Button(action: onOpen) {
                    Text(T("home.liveOpen")).font(.tako(.subheadline, weight: .bold)).frame(maxWidth: .infinity)
                }
                .buttonStyle(.glass)
                Button { add.requestAdd(experienceId: session.experience.id) } label: { TakoLogoGlyph(size: 18).frame(width: 22, height: 22).foregroundStyle(.white) }
                    .buttonStyle(.glassProminent)
                    .accessibilityLabel(TL("Ajouter une prise à la session", "Add a dose to the session"))
                Button(action: onOpen) { Image(systemName: "square.and.pencil").font(.tako(.headline)) }
                    .buttonStyle(.glass)
                    .accessibilityLabel(TL("Ajouter une note", "Add a note"))
            }
        }
        .padding(16)
        .glassCard(tint: hue.opacity(0.18))
    }
}

// MARK: - Lot 11 : blocs de l'accueil affichés / masqués

final class HomeLayout: ObservableObject {
    static let shared = HomeLayout()
    @Published var hidden: Set<String> { didSet { UserDefaults.standard.set(Array(hidden), forKey: "takologs-home-hidden") } }
    /// 51.9.4 : ordre des blocs, choisi en les faisant glisser dans « Personnaliser l'accueil ».
    @Published var order: [String] { didSet { UserDefaults.standard.set(order, forKey: "takologs-home-order") } }
    init() {
        hidden = Set(UserDefaults.standard.stringArray(forKey: "takologs-home-hidden") ?? [])
        order = Self.normalized(UserDefaults.standard.stringArray(forKey: "takologs-home-order") ?? [])
    }
    func shows(_ k: String) -> Bool { !hidden.contains(k) }

    static let defaultOrder = ["quick", "contacts", "care", "stats", "alerts", "blog", "tools", "news", "reports", "nearby", "credits"]
    /// Garde l'ordre enregistré, retire les blocs disparus et ajoute les nouveaux à la fin.
    static func normalized(_ saved: [String]) -> [String] {
        var out: [String] = []
        for k in saved where defaultOrder.contains(k) && !out.contains(k) { out.append(k) }
        // 60.0 : les raccourcis contacts arrivent juste sous les actions rapides.
        if !out.isEmpty && !out.contains("contacts") { out.insert("contacts", at: (out.firstIndex(of: "quick").map { $0 + 1 }) ?? 0) }
        for k in defaultOrder where !out.contains(k) { out.append(k) }
        return out
    }
    var visibleOrder: [String] { order.filter(shows) }
    var isDefaultOrder: Bool { order == Self.defaultOrder }
    func move(from: IndexSet, to: Int) { order.move(fromOffsets: from, toOffset: to) }
    func resetOrder() { order = Self.defaultOrder }
    static func label(_ k: String) -> String { blocks.first { $0.0 == k }.map { TL($0.1, $0.2) } ?? k }

    static let blocks: [(String, String, String)] = [
        ("quick", "Actions rapides", "Quick actions"), ("contacts", "Contacts TakoApp", "TakoApp contacts"), ("reports", "Récits d’expériences", "Experience reports"),
        ("nearby", "Analyser un produit / CAARUD", "Drug checking / services"), ("care", "Pharmacie et soins", "Pharmacy and care"),
        ("stats", "Statistiques", "Stats"), ("alerts", "Alertes labo", "Lab alerts"), ("blog", "Blog", "Blog"),
        ("tools", "Outils", "Tools"), ("news", "Actualités", "News"), ("credits", "Crédits", "Credits"),
    ]
}

struct HomeLayoutSheet: View {
    @ObservedObject private var layout = HomeLayout.shared
    @AppStorage("takologs-hide-live-bar") private var hideLiveBar = false
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            Form {
                Section(footer: Text(TL("Désactivée, la session en cours s’affiche comme une carte dans l’accueil au lieu de rester suspendue en haut.",
                                        "When off, the current session shows as a card in the home page instead of staying pinned on top."))) {
                    Toggle(TL("Barre de session suspendue en haut", "Pinned session bar on top"), isOn: Binding(get: { !hideLiveBar }, set: { hideLiveBar = !$0 }))
                }
                Section {
                    ForEach(layout.order, id: \.self) { k in
                        Toggle(HomeLayout.label(k), isOn: Binding(get: { layout.shows(k) },
                                                                  set: { on in if on { layout.hidden.remove(k) } else { layout.hidden.insert(k) } }))
                    }
                    .onMove { layout.move(from: $0, to: $1) }
                } header: {
                    Text(TL("Blocs de l’accueil", "Home blocks"))
                } footer: {
                    Text(TL("Fais glisser ≡ pour déplacer un bloc ; décoche-le pour le masquer.", "Drag ≡ to move a block; untick it to hide it."))
                }
                if !layout.isDefaultOrder {
                    Section {
                        Button { withAnimation(.smooth) { layout.resetOrder() } } label: {
                            Label(TL("Rétablir l’ordre d’origine", "Restore default order"), systemImage: "arrow.uturn.backward")
                        }
                    }
                }
            }
            // 51.9.4 : poignées de déplacement toujours visibles.
            .environment(\.editMode, .constant(.active))
            .scrollContentBackground(.hidden)
            .takoScreen()
            .navigationTitle(TL("Personnaliser l’accueil", "Customize home"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(T("common.close")) { dismiss() } } }
        }
    }
}

// MARK: - Session en cours épinglée (haut de l'accueil)

/// Bandeau compact, toujours visible en haut de l'accueil ; se déplie en carte complète.
struct PinnedLiveSession: View {
    let session: LiveSession
    var onOpen: () -> Void
    @EnvironmentObject private var add: AddCoordinator
    @EnvironmentObject private var catalog: Catalog
    @EnvironmentObject private var prefs: UserPrefs
    @Environment(\.palette) private var p
    @State private var expanded = false

    var body: some View {
        if expanded {
            VStack(spacing: 6) {
                LiveSessionCard(session: session, onOpen: onOpen)
                collapseButton
            }
        } else {
            HStack(spacing: 10) {
                Button(action: onOpen) {
                    HStack(spacing: 10) {
                        TakoSessionCurve(combined: session.curve, series: SessionSummary.series(session, catalog: catalog, prefs: prefs, fallback: p.accent),
                                         nowFraction: session.nowFraction, accent: p.accent)
                            .frame(width: 72, height: 34)
                        VStack(alignment: .leading, spacing: 1) {
                            HStack(spacing: 6) {
                                Circle().fill(p.accent).frame(width: 7, height: 7)
                                Text(T("home.liveTitle")).font(.tako(.subheadline, weight: .bold)).lineLimit(1)
                            }
                            HStack(spacing: 4) {
                                // Chrono en direct (sans recharger la vue).
                                Text(session.start, style: .timer).monospacedDigit()
                                Text("· \(WidgetSync.phaseLabel(session.phaseCode))")
                            }
                            .font(.tako(.caption)).foregroundStyle(p.secondary).lineLimit(1)
                        }
                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                Button { add.requestAdd(experienceId: session.experience.id) } label: {
                    TakoLogoGlyph(size: 20).frame(width: 36, height: 36).foregroundStyle(.white)
                }
                .buttonStyle(.glassProminent)
                .accessibilityLabel(TL("Ajouter une prise à la session", "Add a dose to the session"))
                Button { withAnimation(.smooth) { expanded = true } } label: {
                    Image(systemName: "chevron.down").font(.tako(.footnote, weight: .bold)).frame(width: 30, height: 36)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(TL("Déplier la session", "Expand the session"))
            }
            .padding(.horizontal, 12).padding(.vertical, 8)
            .glassCard(radius: 24, tint: p.accent.opacity(0.18), interactive: true)
            .contextMenu {
                Button { UserDefaults.standard.set(true, forKey: "takologs-hide-live-bar") } label: {
                    Label(TL("Ne plus suspendre cette barre", "Stop pinning this bar"), systemImage: "pin.slash")
                }
            }
        }
    }

    private var collapseButton: some View {
        Button { withAnimation(.smooth) { expanded = false } } label: {
            Label(TL("Réduire", "Collapse"), systemImage: "chevron.up").font(.tako(.caption, weight: .bold)).padding(.horizontal, 14).padding(.vertical, 6)
        }
        .buttonStyle(.glass)
    }
}

// MARK: - Couverture d'article (photo Wikipédia de la substance, sinon visuel généré)

@MainActor
final class CoverCache {
    static let shared = CoverCache()
    private var urls: [String: URL?] = [:]

    func url(for key: String) async -> URL? {
        if let u = urls[key] { return u }
        let title = key.replacingOccurrences(of: " ", with: "_")
        var found: URL?
        for lang in ["en", "fr"] {
            guard let enc = title.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
                  let api = URL(string: "https://\(lang).wikipedia.org/api/rest_v1/page/summary/\(enc)"),
                  let (d, _) = try? await URLSession.shared.data(from: api),
                  let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else { continue }
            // Passe 12 : miniature de 960 px. L'original pouvait dépasser 4000 px et figer le défilement au décodage.
            let original = o["originalimage"] as? [String: Any]
            let width = (original?["width"] as? NSNumber)?.intValue ?? 0
            let thumb = (o["thumbnail"] as? [String: Any])?["source"] as? String
            let src = width > 960 ? (thumb?.replacingOccurrences(of: #"/\d+px-"#, with: "/960px-", options: .regularExpression) ?? original?["source"] as? String)
                                  : (original?["source"] as? String ?? thumb)
            if let src, let u = URL(string: src) { found = u; break }
        }
        urls[key] = found
        return found
    }
}

struct BlogCover: View {
    let post: BlogPost
    var height: CGFloat = 150
    @EnvironmentObject private var catalog: Catalog
    @Environment(\.palette) private var p
    @State private var url: URL?

    private var substance: Substance? {
        let words = (post.title + " " + (post.tag ?? "")).components(separatedBy: CharacterSet(charactersIn: " ,:;!?«»()’'"))
        for w in words where w.count >= 3 { if let s = catalog.find(name: w) { return s } }
        return nil
    }

    var body: some View {
        let s = substance
        let color = s.map { catalog.categoryColor($0.category) } ?? p.accent
        // 51.5 : l'image passe en overlay d'un cadre de taille fixe. Avant, une couverture en
        // « scaledToFill » imposait sa propre largeur et faisait déborder la carte de l'article.
        Color.clear
        .frame(maxWidth: .infinity)
        .frame(height: height)
        .overlay {
        ZStack {
            LinearGradient(colors: [color.opacity(0.75), color.opacity(0.25), p.accent.opacity(0.35)], startPoint: .topLeading, endPoint: .bottomTrailing)
            if let url {
                AsyncImage(url: url) { ph in
                    if let i = ph.image { i.resizable().scaledToFill() } else { Color.clear }
                }
            } else if let s, let mol = PWService.moleculeURL(for: s.en?.name ?? s.name) {
                AsyncImage(url: mol) { ph in
                    if let i = ph.image { i.resizable().scaledToFit().padding(24).blendMode(.multiply).opacity(0.8) } else { Text(s.emoji ?? "🧪").font(.system(size: 54)) }
                }
            } else {
                Text(s?.emoji ?? "📰").font(.system(size: 54))
            }
        }
        }
        .clipped()
        .contentShape(Rectangle())
        .task(id: post.slug) {
            if let c = post.cover, let u = URL(string: c) { url = u; return }
            guard let s else { return }
            url = await CoverCache.shared.url(for: s.en?.name ?? s.name)
        }
    }
}

// MARK: - Accueil

struct HomeView: View {
    @EnvironmentObject private var catalog: Catalog
    @EnvironmentObject private var journal: JournalStore
    @EnvironmentObject private var router: Router
    @EnvironmentObject private var add: AddCoordinator
    @EnvironmentObject private var prefs: UserPrefs
    @EnvironmentObject private var profile: ProfileStore
    @ObservedObject private var pharmacy = PharmacyStore.shared
    @Environment(\.palette) private var p
    @State private var query = ""
    @FocusState private var searching: Bool
    @ObservedObject private var layout = HomeLayout.shared
    @ObservedObject private var blogFeed = BlogFeed.shared
    @AppStorage("takologs-hide-live-bar") private var hideLiveBar = false
    @State private var customizing = false

    var body: some View {
        let hits = query.isEmpty ? [] : catalog.search(query, limit: 6)
        ScrollView {
            // Passe 12 : blocs créés quand ils arrivent à l'écran (avant : toute la page d'un coup).
            LazyVStack(alignment: .leading, spacing: 18) {
                // En-tête : logo complet + salutation + barre TakoAI
                VStack(spacing: 14) {
                    TakoLogo(size: 64, vertical: true)
                        .padding(.top, 6)
                        // 51.9.1 : 3 secondes sur le logo = mode fête.
                        .onLongPressGesture(minimumDuration: 3) { PartyMode.shared.toggle() }
                        .partyBounce()
                    if AppSettings.shared.v.homeGreeting {
                        HStack(spacing: 10) {
                            AvatarView(size: 34)
                            Text(profile.greeting).font(.tako(.title3)).foregroundStyle(p.secondary)
                        }
                    }
                    aiBar
                    // 51.4 : bandeau piloté depuis la console admin (configuration en direct).
                    LiveBannerView()
                }
                .frame(maxWidth: .infinity)

                if !query.isEmpty {
                    Button { askTako() } label: {
                        Label(TL("Demander à TakoAI : « \(query) »", "Ask TakoAI: “\(query)”"), systemImage: "sparkles")
                            .font(.tako(.subheadline, weight: .bold)).frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .buttonStyle(.glassProminent)
                    ForEach(hits) { s in
                        NavigationLink(value: AppPage.substance(s.slug)) { SubstanceRow(s: s) }.buttonStyle(.plain)
                    }
                } else {
                    Group {
                        liveBlock.takoAppear(0)
                        // Lot 11 / 51.9.4 : blocs masquables et déplaçables (bouton « Personnaliser l'accueil » en bas).
                        ForEach(Array(layout.visibleOrder.enumerated()), id: \.element) { i, key in
                            homeBlock(key).takoAppear(min(i + 1, 8))
                        }
                        Button { customizing = true } label: {
                            Label(TL("Déplacer et masquer les blocs", "Move and hide blocks"), systemImage: "arrow.up.arrow.down.square").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.glass)
                    }
                }
            }
            .padding(16)
            .padding(.bottom, 90)
        }
        .scrollDismissesKeyboard(.interactively)
        // Session en cours épinglée en haut de l'accueil : reste visible pendant le défilement et se met à jour en direct.
        .safeAreaInset(edge: .top, spacing: 0) { pinnedLive }
        .sheet(isPresented: $customizing) { HomeLayoutSheet().presentationDetents([.medium, .large]) }
        #if DEBUG
        .onAppear { if ProcessInfo.processInfo.arguments.contains("-tlHomeLayout") { customizing = true } }
        #endif
        .takoScreen()
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .navigationBar)
    }

    @ViewBuilder
    private func homeBlock(_ key: String) -> some View {
        switch key {
        case "quick": quickActions
        case "contacts": if !journal.isDecoy { HomeContactsBlock() }   // 60.0
        case "care": careBlock
        case "stats": statsBlock
        case "alerts": alertsBlock
        case "blog": blogBlock
        case "tools": toolsBlock
        case "news": newsBlock
        case "reports": reportsBlock
        case "nearby": nearbyBlock
        case "credits": CreditsCard()
        default: EmptyView()
        }
    }

    // MARK: Lot 09 / 11 — récits récents et structures proches

    @ViewBuilder
    private var reportsBlock: some View {
        let reports = ContentStore.shared.latestReports
        if !reports.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label(TL("Récits d’expériences", "Experience reports"), systemImage: "text.book.closed.fill").font(.tako(.headline))
                    Spacer()
                    Button(TL("Tout voir", "See all")) { router.open(.experiences) }.font(.tako(.footnote, weight: .bold))
                }
                ForEach(reports) { r in
                    Button { router.open(.experiences) } label: {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(r.title).font(.tako(.subheadline, weight: .semibold)).lineLimit(1)
                            Text("\(r.substance) · \(r.source)\(r.year.map { " · \($0)" } ?? "")")
                                .font(.tako(.caption)).foregroundStyle(p.secondary).lineLimit(1)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                Text(TL("Récits publics : chaque source et son année sont indiquées. Une expérience ne prédit pas la tienne.",
                        "Public reports: each source and year is shown. Someone else’s experience doesn’t predict yours."))
                    .font(.tako(.caption2)).foregroundStyle(p.secondary)
            }
            .padding(16).glassCard()
        }
    }

    private var nearbyBlock: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(TL("Analyser un produit, parler à quelqu’un", "Get a product tested, talk to someone"), systemImage: "mappin.and.ellipse").font(.tako(.headline))
            Text(TL("Les CAARUD et CSAPA proposent écoute, matériel et parfois l’analyse de produits. Vérifie leurs services avant de te déplacer.",
                    "CAARUD and CSAPA services offer support, supplies and sometimes drug checking. Check their services before going."))
                .font(.tako(.footnote)).foregroundStyle(p.secondary)
            HStack(spacing: 10) {
                Link(destination: URL(string: "maps://?q=CAARUD")!) { Label(TL("CAARUD proches", "Nearby CAARUD"), systemImage: "map").frame(maxWidth: .infinity) }
                    .buttonStyle(.glass)
                Link(destination: URL(string: "maps://?q=CSAPA")!) { Label(TL("CSAPA proches", "Nearby CSAPA"), systemImage: "map").frame(maxWidth: .infinity) }
                    .buttonStyle(.glass)
            }
            .font(.tako(.footnote, weight: .bold))
        }
        .padding(16).glassCard()
    }

    private var pinnedLive: some View {
        TimelineView(.periodic(from: .now, by: 15)) { ctx in
            if !hideLiveBar, catalog.isLoaded, let live = journal.liveSession(now: ctx.date, catalog: catalog) {
                PinnedLiveSession(session: live) {
                    router.open(.logs); router.logsPath = NavigationPath(); router.logsPath.append(live.experience.id)
                }
                .padding(.horizontal, 12).padding(.top, 4).padding(.bottom, 6)
                .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
    }

    // MARK: Barre TakoAI

    private var aiBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "sparkles").foregroundStyle(p.accent)
            TextField(T("home.searchPh"), text: $query)
                .focused($searching)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
                .submitLabel(.send)
                .onSubmit { askTako() }
            if !query.isEmpty {
                Button { query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(p.secondary) }.buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 14)
        .glassEffect(.regular.tint(p.accent.opacity(0.12)).interactive(), in: Capsule())
    }

    private func askTako() {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return }
        router.chatDraft = q
        query = ""
        router.openTakoAI()   // 51.9.2 : Tako AI est une discussion de TakoApp
    }

    // MARK: Blocs

    private var liveBlock: some View {
        TimelineView(.periodic(from: .now, by: 30)) { ctx in
            if catalog.isLoaded, let live = journal.liveSession(now: ctx.date, catalog: catalog) {
                if hideLiveBar {
                    // 51.5 : barre suspendue désactivée → carte dans le flux de l'accueil.
                    LiveSessionCard(session: live) {
                        router.open(.logs); router.logsPath = NavigationPath(); router.logsPath.append(live.experience.id)
                    }
                } else {
                    EmptyView()   // affichée épinglée en haut (pinnedLive)
                }
            } else {
                HStack(spacing: 14) {
                    Image(systemName: "moon.stars.fill").font(.title2).foregroundStyle(p.accent)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(T("home.liveEmpty")).font(.tako(.headline))
                        if let last = journal.experiences.first {
                            Text(TL("Dernière : ", "Last: ") + last.title).font(.tako(.caption)).foregroundStyle(p.secondary).lineLimit(1)
                        }
                    }
                    Spacer()
                    Button { add.requestAdd() } label: { TakoLogoGlyph(size: 22).frame(width: 40, height: 40).foregroundStyle(.white) }
                        .buttonStyle(.glassProminent)
                        .accessibilityLabel(T("fab.add"))
                }
                .padding(16).glassCard()
            }
        }
    }

    private var quickActions: some View {
        let items: [(String, String, () -> Void)] = [
            (TL("Ajouter", "Add"), "tako.logo", { add.requestAdd() }),
            ("TakoAI", "sparkles", { router.openTakoAI() }),
            (TL("Journal", "Journal"), "book.closed.fill", { router.tab = .logs }),
            (TL("Comparer", "Compare"), "square.split.2x1.fill", { router.homePath.append(AppPage.compare) }),
        ]
        return VStack(alignment: .leading, spacing: 10) {
            blockTitle(TL("Actions rapides", "Quick actions"))
            HStack(spacing: 10) {
                ForEach(items, id: \.0) { it in
                    Button(action: it.2) {
                        VStack(spacing: 6) {
                            Group {
                                // v51.3 : « Ajouter » porte le logo TakoLogs au lieu du « + ».
                                if it.1 == "tako.logo" { TakoLogoGlyph(size: 24) } else { Image(systemName: it.1).font(.title3) }
                            }
                            .foregroundStyle(p.accent).frame(height: 26)
                            Text(it.0).font(.tako(.caption, weight: .bold)).lineLimit(1).minimumScaleFactor(0.8)
                        }
                        .frame(maxWidth: .infinity).padding(.vertical, 14)
                        .glassCard(radius: 20, interactive: true)
                    }
                    .buttonStyle(.plain)
                }
            }
            // 51.9 : actions rapides créées par l'utilisateur (une prise en un appui).
            QuickButtonsRow()
            let favs = prefs.favorites.compactMap { catalog.substance(slug: $0) }
            let frequent = favs.isEmpty ? prefs.usage.sorted { $0.value > $1.value }.prefix(6).compactMap { catalog.find(name: $0.key) } : Array(favs.prefix(6))
            if !frequent.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(frequent) { s in
                            TakoChip(text: "\(prefs.emoji(for: s)) \(prefs.name(for: s))", icon: "plus",
                                     color: prefs.color(for: s, name: s.name, fallback: p.accent)) { add.requestAdd(substance: s) }
                        }
                    }
                }
                .scrollClipDisabled()
            }
        }
    }

    /// Astuce du jour + prochaine prise de Ma pharmacie.
    private var careBlock: some View {
        let tip = Tips.ofTheDay()
        let pharma = pharmacy
        let next = pharma.visibleItems.filter(\.active).compactMap { i in pharma.nextDose(i).map { (i, $0) } }.min { $0.1 < $1.1 }
        return HStack(alignment: .top, spacing: 10) {
            NavigationLink(value: AppPage.tips) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(TL("ASTUCE", "TIP")).font(.tako(.caption2, weight: .heavy)).foregroundStyle(p.accent)
                    Text("\(tip.emoji) \(tip.title)").font(.tako(.subheadline, weight: .bold)).lineLimit(2).multilineTextAlignment(.leading)
                    Text(tip.body).font(.tako(.caption)).foregroundStyle(p.secondary).lineLimit(3).multilineTextAlignment(.leading)
                }
                .padding(14).frame(maxWidth: .infinity, minHeight: 130, alignment: .topLeading).glassCard(radius: 22, interactive: true)
            }
            .buttonStyle(.plain)
            NavigationLink(value: AppPage.pharmacy) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(TL("MA PHARMACIE", "MY PHARMACY")).font(.tako(.caption2, weight: .heavy)).foregroundStyle(p.accent)
                    if let n = next {
                        let item = n.0, date = n.1
                        Text("\(item.emoji) \(item.name)").font(.tako(.subheadline, weight: .bold)).lineLimit(1)
                        Text(TL("Prochaine prise ", "Next dose ") + L10n.shared.timeString(date)).font(.tako(.caption)).foregroundStyle(p.secondary)
                        Text(TL("Stock : ", "Stock: ") + fmtNumber(item.stock)).font(.tako(.caption, weight: .semibold)).foregroundStyle(item.isLow ? p.danger : p.secondary)
                    } else {
                        Text(TL("Ajoute tes traitements et scanne tes boîtes.", "Add your medication and scan your boxes.")).font(.tako(.caption)).foregroundStyle(p.secondary).multilineTextAlignment(.leading)
                        Image(systemName: "barcode.viewfinder").font(.title2).foregroundStyle(p.accent)
                    }
                }
                .padding(14).frame(maxWidth: .infinity, minHeight: 130, alignment: .topLeading).glassCard(radius: 22, interactive: true)
            }
            .buttonStyle(.plain)
        }
    }

    private var statsBlock: some View {
        let days = Set(journal.recentIngestions(since: Date().addingTimeInterval(-30 * 86400)).map { Calendar.current.startOfDay(for: $0.ingestionTime) }).count
        return LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
            StatTile(value: "\(journal.experiences.count)", label: TL("sessions", "sessions"), icon: "book.closed.fill")
            StatTile(value: "\(days)", label: TL("jours actifs / 30 j", "active days / 30 d"), icon: "calendar")
            StatTile(value: "\(catalog.substances.count)", label: TL("fiches", "entries"), icon: "flask.fill")
        }
    }

    private var alertsBlock: some View {
        let alerts = ContentStore.shared.latestAlerts
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                blockTitle(T("home.cardsAlerts"))
                Spacer()
                NavigationLink(value: AppPage.alerts) { Text(T("home.cardsAlertsMore")).font(.tako(.caption, weight: .bold)) }
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(alerts) { a in
                        let c: Color = (a.level == "critical" || a.level == "high") ? p.danger : (a.level == "warn" ? p.warn : p.accent)
                        NavigationLink(value: AppPage.alerts) {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(L10n.shared.dateString(a.parsedDate)).font(.tako(.caption2, weight: .bold)).foregroundStyle(c)
                                Text("\(a.expected) → \(a.found)").font(.tako(.subheadline, weight: .bold)).lineLimit(2).multilineTextAlignment(.leading)
                                Text(a.summary).font(.tako(.caption)).foregroundStyle(p.secondary).lineLimit(3).multilineTextAlignment(.leading)
                            }
                            .frame(width: 220, height: 120, alignment: .topLeading)
                            .padding(14).glassCard(radius: 22, tint: c.opacity(0.14), interactive: true)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .scrollClipDisabled()
        }
    }

    private var blogBlock: some View {
        let posts = blogFeed.posts.prefix(6)
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                blockTitle(T("home.blogHome"))
                Spacer()
                NavigationLink(value: AppPage.blog) { Text(T("home.blogAll")).font(.tako(.caption, weight: .bold)) }
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(Array(posts)) { post in
                        NavigationLink(value: AppPage.blogPost(post.slug)) {
                            VStack(alignment: .leading, spacing: 0) {
                                BlogCover(post: post, height: 130)
                                VStack(alignment: .leading, spacing: 4) {
                                    if let tag = post.tag { Text(tag.uppercased()).font(.tako(.caption2, weight: .heavy)).foregroundStyle(p.accent) }
                                    Text(post.title).font(.tako(.headline)).lineLimit(2).multilineTextAlignment(.leading)
                                    if let m = post.minutes { Text("\(m) min").font(.tako(.caption)).foregroundStyle(p.secondary) }
                                }
                                .padding(12)
                            }
                            .frame(width: 250, alignment: .leading)
                            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                            .glassCard(radius: 24, interactive: true)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .scrollClipDisabled()
        }
    }

    private var toolsBlock: some View {
        let items: [(AppPage, String, String)] = [
            (.reduction, "nav.reduction", "cross.case.fill"), (.alcool, "nav.alcool", "wineglass.fill"),
            (.purete, "nav.purete", "scalemass.fill"), (.dudit, "dudit.kicker", "checklist"),
            (.effects, "nav.effects", "wand.and.stars"), (.harmScale, "nav.harm", "chart.bar.xaxis"),
        ]
        return VStack(alignment: .leading, spacing: 10) {
            blockTitle(TL("Outils", "Tools"))
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                ForEach(items, id: \.1) { it in
                    NavigationLink(value: it.0) {
                        HStack(spacing: 10) {
                            Image(systemName: it.2).foregroundStyle(p.accent).frame(width: 22)
                            Text(T(it.1)).font(.tako(.footnote, weight: .bold)).multilineTextAlignment(.leading).lineLimit(2)
                            Spacer(minLength: 0)
                        }
                        .padding(14).frame(minHeight: 58).glassCard(radius: 20, interactive: true)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var newsBlock: some View {
        VStack(alignment: .leading, spacing: 10) {
            blockTitle(TL("Actus", "News"))
            if let c = ContentStore.shared.changelog.first {
                NavigationLink(value: AppPage.changelog) {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("v\(c.v)").font(.tako(.caption, weight: .heavy)).foregroundStyle(p.accent)
                            Spacer()
                            Text(c.date).font(.tako(.caption2)).foregroundStyle(p.secondary)
                        }
                        Text(c.title).font(.tako(.headline)).multilineTextAlignment(.leading)
                        ForEach((c.news ?? c.items).prefix(4), id: \.self) { i in
                            Text("• " + i).font(.tako(.caption)).foregroundStyle(p.secondary).lineLimit(2).multilineTextAlignment(.leading)
                        }
                    }
                    .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(interactive: true)
                }
                .buttonStyle(.plain)
            }
            let hist = ContentStore.shared.histoire
            if !hist.isEmpty {
                let h = hist[Calendar.current.ordinality(of: .day, in: .year, for: Date()).map { $0 % hist.count } ?? 0]
                NavigationLink(value: AppPage.histoireEntry(h.slug)) {
                    HStack(alignment: .top, spacing: 12) {
                        Text(h.emoji ?? "📜").font(.largeTitle)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(TL("Histoire du jour", "Today in history")).font(.tako(.caption2, weight: .heavy)).foregroundStyle(p.accent)
                            Text(h.name).font(.tako(.headline))
                            Text(h.lead).font(.tako(.caption)).foregroundStyle(p.secondary).lineLimit(3).multilineTextAlignment(.leading)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(14).glassCard(interactive: true)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func blockTitle(_ t: String) -> some View {
        Text(t).font(.tako(.title3)).padding(.leading, 4)
    }
}
