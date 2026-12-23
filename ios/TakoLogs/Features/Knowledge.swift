import SwiftUI

struct PageScroll<C: View>: View {
    @ViewBuilder var content: () -> C
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) { content() }
                .padding(16).padding(.bottom, 90)
        }
        .takoScreen()
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Comparateur

struct CompareView: View {
    @EnvironmentObject private var catalog: Catalog
    @EnvironmentObject private var prefs: UserPrefs
    @Environment(\.palette) private var p
    @State private var slugs: [String] = []
    @State private var picking = false

    private var chosen: [Substance] { slugs.compactMap { catalog.substance(slug: $0) } }

    var body: some View {
        PageScroll {
            SectionHeader(kicker: T("compare.kicker"), title: T("compare.title"), subtitle: T("compare.subtitle"), icon: "square.split.2x1.fill")
            if slugs.count < 4 {
                Button { picking = true } label: { Label(T("compare.add"), systemImage: "plus").frame(maxWidth: .infinity) }.buttonStyle(.glassProminent)
            } else {
                Text(T("compare.max")).font(.tako(.footnote)).foregroundStyle(p.secondary)
            }
            if chosen.isEmpty {
                EmptyStateView(icon: "square.split.2x1", title: T("compare.need"))
            } else {
                ForEach(chosen) { s in
                    let color = catalog.categoryColor(s.category)
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            SubstanceBadge(emoji: prefs.emoji(for: s), color: color, size: 40)
                            VStack(alignment: .leading) {
                                Text(prefs.name(for: s)).font(.tako(.headline))
                                Text(s.displayClass(L10n.shared.lang)).font(.tako(.caption)).foregroundStyle(p.secondary)
                            }
                            Spacer()
                            Button { slugs.removeAll { $0 == s.slug } } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(p.secondary) }.buttonStyle(.plain)
                        }
                        if let d = s.doses.first {
                            Text("\(Route.label(Route.normalize(d.route))) · \(T("dose.light")) \(fmtNumber(d.light)) · \(T("dose.common")) \(fmtNumber(d.common)) · \(T("dose.strong")) \(fmtNumber(d.strong)) \(d.unit)")
                                .font(.tako(.caption))
                        }
                        Text("\(T("substance.onset")) \(fmtRange(s.duration.onsetMin)) · \(T("substance.total")) \(fmtRange(s.duration.totalMin))").font(.tako(.caption))
                        ProgressBar(value: s.harm.average, color: s.harm.average < 25 ? p.good : (s.harm.average < 50 ? p.warn : p.danger))
                        Text("\(T("harm.total")) \(Int(s.harm.average))").font(.tako(.caption2)).foregroundStyle(p.secondary)
                        NavigationLink(value: AppPage.substance(s.slug)) { Text(T("compare.fiche")).font(.tako(.caption, weight: .bold)) }
                    }
                    .padding(14).glassCard()
                }
                VStack(alignment: .leading, spacing: 8) {
                    Text(T("compare.curves")).font(.tako(.headline))
                    ForEach(chosen) { s in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(s.name).font(.tako(.caption, weight: .bold))
                            DurationCurveView(params: s.curve, accent: SessionSummary.unified ? catalog.categoryColor(s.category) : prefs.color(for: s, name: s.name, fallback: catalog.categoryColor(s.category)), height: 60)
                        }
                    }
                }
                .padding(14).glassCard()
            }
        }
        .sheet(isPresented: $picking) {
            SubstancePicker { s in if !slugs.contains(s.slug) { slugs.append(s.slug) }; picking = false }
        }
    }
}

/// Sélecteur simple de substance (utilisé par le comparateur).
struct SubstancePicker: View {
    var onPick: (Substance) -> Void
    @EnvironmentObject private var catalog: Catalog
    @Environment(\.dismiss) private var dismiss
    @State private var q = ""

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 8) {
                    ForEach(catalog.search(q, limit: 40)) { s in
                        Button { onPick(s) } label: { SubstanceRow(s: s) }.buttonStyle(.plain)
                    }
                }.padding(16)
            }
            .searchable(text: $q)
            .takoScreen()
            .navigationTitle(T("compare.add"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(T("common.close")) { dismiss() } } }
        }
    }
}

// MARK: - Index des effets

struct EffectsView: View {
    @EnvironmentObject private var catalog: Catalog
    @Environment(\.palette) private var p
    @State private var q = ""
    @State private var open: String?

    private struct Entry: Identifiable { var id: String; var kind: Int; var names: [String] }

    private var entries: [Entry] {
        let lang = L10n.shared.lang
        var map: [String: (Int, [String])] = [:]
        for s in catalog.substances {
            let e = s.displayEffects(lang)
            for (k, list) in [(0, e.positive), (1, e.neutral), (2, e.negative)] {
                for eff in list {
                    var cur = map[eff] ?? (k, [])
                    cur.1.append(s.name)
                    map[eff] = cur
                }
            }
        }
        let needle = norm(q)
        return map.filter { needle.isEmpty || norm($0.key).contains(needle) }
            .map { Entry(id: $0.key, kind: $0.value.0, names: $0.value.1) }
            .sorted { $0.names.count > $1.names.count }
    }

    var body: some View {
        let list = entries
        PageScroll {
            SectionHeader(kicker: T("effects.kicker"), title: T("effects.title"), subtitle: T("effects.subtitle"), icon: "wand.and.stars")
            HStack { Image(systemName: "magnifyingglass").foregroundStyle(p.secondary); TextField(T("common.search"), text: $q) }
                .padding(12).glassCard(radius: 20)
            ForEach(list.prefix(80)) { e in
                let color = e.kind == 0 ? p.good : (e.kind == 1 ? p.warn : p.danger)
                VStack(alignment: .leading, spacing: 8) {
                    Button { open = open == e.id ? nil : e.id } label: {
                        HStack {
                            Circle().fill(color).frame(width: 8, height: 8)
                            Text(e.id).font(.tako(.subheadline, weight: .bold))
                            Spacer()
                            Text("\(e.names.count)").font(.tako(.caption, weight: .bold)).foregroundStyle(p.secondary)
                        }
                    }.buttonStyle(.plain)
                    if open == e.id {
                        FlowLayout(spacing: 6) {
                            ForEach(e.names.sorted(), id: \.self) { n in
                                if let s = catalog.find(name: n) {
                                    NavigationLink(value: AppPage.substance(s.slug)) { TakoChip(text: n, color: color) }.buttonStyle(.plain)
                                }
                            }
                        }
                    }
                }
                .padding(14).glassCard(radius: 20)
            }
        }
    }
}

// MARK: - Neurotransmetteurs

struct NeuroView: View {
    @EnvironmentObject private var catalog: Catalog
    @Environment(\.palette) private var p
    @State private var selected: String?

    var body: some View {
        PageScroll {
            SectionHeader(kicker: T("neuro.kicker"), title: T("neuro.title"), subtitle: T("neuro.subtitle"), icon: "brain.head.profile")
            ForEach(catalog.neuro.keys.sorted(), id: \.self) { key in
                if let n = catalog.neuro[key] {
                    let color = Color(hex: n.color)
                    let related = catalog.substances.filter { $0.neurotransmitters.contains(key) }
                    VStack(alignment: .leading, spacing: 8) {
                        Button { selected = selected == key ? nil : key } label: {
                            HStack {
                                Circle().fill(color).frame(width: 12, height: 12)
                                Text(n.label).font(.tako(.headline))
                                Spacer()
                                Text("\(related.count)").font(.tako(.caption, weight: .bold)).foregroundStyle(p.secondary)
                                Image(systemName: selected == key ? "chevron.up" : "chevron.down").font(.tako(.caption))
                            }
                        }.buttonStyle(.plain)
                        Text(n.role).font(.tako(.footnote)).foregroundStyle(p.secondary)
                        if selected == key {
                            ReceptorAnimationView(color: color, action: .agonist, height: 120)
                                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                                .transition(.opacity.combined(with: .scale(scale: 0.96)))
                            Text(T("neuro.related")).font(.tako(.caption, weight: .bold)).foregroundStyle(color)
                            if related.isEmpty { Text(T("neuro.empty")).font(.tako(.caption)) }
                            FlowLayout(spacing: 6) {
                                ForEach(related.prefix(60)) { s in
                                    NavigationLink(value: AppPage.substance(s.slug)) { TakoChip(text: s.name, color: color) }.buttonStyle(.plain)
                                }
                            }
                        }
                    }
                    .padding(14).glassCard(radius: 22, tint: color.opacity(0.12))
                }
            }
        }
    }
}

// MARK: - Échelle des dommages

// HarmScaleView : voir Features/HarmCharts.swift (51.2.1)

// MARK: - Histoire

struct HistoireView: View {
    @Environment(\.palette) private var p
    var body: some View {
        PageScroll {
            SectionHeader(kicker: T("nav.more"), title: T("nav.histoire"), subtitle: nil, icon: "clock.arrow.circlepath")
            ForEach(ContentStore.shared.histoire) { h in
                NavigationLink(value: AppPage.histoireEntry(h.slug)) {
                    HStack(alignment: .top, spacing: 12) {
                        Text(h.emoji ?? "📜").font(.tako(.title))
                        VStack(alignment: .leading, spacing: 4) {
                            Text(h.name).font(.tako(.headline))
                            Text(h.years.joined(separator: " · ")).font(.tako(.caption)).foregroundStyle(p.accent)
                            Text(h.lead).font(.tako(.footnote)).foregroundStyle(p.secondary).lineLimit(3).multilineTextAlignment(.leading)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(interactive: true)
                }.buttonStyle(.plain)
            }
        }
    }
}

struct HistoireDetailView: View {
    let slug: String
    @Environment(\.palette) private var p
    var body: some View {
        PageScroll {
            if let h = ContentStore.shared.histoire.first(where: { $0.slug == slug }) {
                Text("\(h.emoji ?? "") \(h.name)").font(.tako(.largeTitle, weight: .bold))
                Text(h.years.joined(separator: " · ")).font(.tako(.subheadline)).foregroundStyle(p.accent)
                if let ph = h.photo, let u = URL(string: ph.hasPrefix("http") ? ph : ServerConfig.baseURL.absoluteString + ph.trimmingCharacters(in: CharacterSet(charactersIn: "/"))) {
                    AsyncImage(url: u) { phase in
                        if let img = phase.image { img.resizable().scaledToFit() } else { Color.clear.frame(height: 1) }
                    }
                        .frame(maxWidth: .infinity).clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                }
                HistoireBlocks(lead: h.lead, text: h.body)
                if let facts = h.facts, !facts.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(facts, id: \.self) { f in HStack(alignment: .top) { Text("•"); Text(f).font(.tako(.callout)) } }
                    }.padding(14).glassCard()
                }
                if let a = h.anecdote { RiskBanner(kind: .info, title: TL("Anecdote", "Anecdote"), message: a) }
                HStack {
                    if let w = h.wiki, let u = URL(string: w) { Link(destination: u) { Label("Wikipedia", systemImage: "safari") }.buttonStyle(.glass) }
                    if let w = h.pw, let u = URL(string: w) { Link(destination: u) { Label("PsychonautWiki", systemImage: "safari") }.buttonStyle(.glass) }
                }
            }
        }
    }
}

// MARK: - Blog

struct BlogView: View {
    @Environment(\.palette) private var p
    @ObservedObject private var feed = BlogFeed.shared
    var body: some View {
        PageScroll {
            SectionHeader(kicker: T("home.blogHome"), title: T("nav.blog"), subtitle: nil, icon: "newspaper.fill")
            ForEach(feed.posts) { post in
                NavigationLink(value: AppPage.blogPost(post.slug)) {
                    VStack(alignment: .leading, spacing: 0) {
                        BlogCover(post: post, height: 160)
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                if let tag = post.tag { TakoChip(text: tag) }
                                Spacer()
                                if let m = post.minutes { Text("\(m) min").font(.tako(.caption)).foregroundStyle(p.secondary) }
                            }
                            Text(post.title).font(.tako(.headline)).multilineTextAlignment(.leading)
                            if let lead = post.lead { Text(lead).font(.tako(.footnote)).foregroundStyle(p.secondary).lineLimit(3).multilineTextAlignment(.leading) }
                        }
                        .padding(14)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
                    .glassCard(interactive: true)
                }.buttonStyle(.plain)
            }
        }
        .refreshable { await feed.refresh(force: true) }
        .task { await feed.refresh() }
    }
}

struct BlogPostView: View {
    let slug: String
    @Environment(\.palette) private var p
    @ObservedObject private var feed = BlogFeed.shared
    var body: some View {
        PageScroll {
            if let post = feed.post(slug: slug) {
                BlogCover(post: post, height: 220)
                    .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
                if let k = post.kicker { Text(k.uppercased()).font(.tako(.caption, weight: .heavy)).foregroundStyle(p.accent) }
                Text(post.title).font(.tako(.largeTitle, weight: .bold))
                // 60.0 : introduction mise en avant, parties en blocs numérotés, citation en encadré
                if let html = post.html, !html.isEmpty {
                    if let m = post.minutes {
                        Label(TL("\(m) min de lecture", "\(m) min read"), systemImage: "clock").font(.tako(.caption, weight: .semibold)).foregroundStyle(p.secondary)
                    }
                    BlogHTMLView(html: html)
                } else {
                    ArticleBlocks(post: post)
                }
                BlogShareRow(post: post)
            }
        }
    }
}

// MARK: - Alertes labo

struct AlertsView: View {
    @Environment(\.palette) private var p
    var body: some View {
        PageScroll {
            SectionHeader(kicker: T("nav.alerts"), title: T("alerts.title"), subtitle: T("alerts.subtitle"), icon: "exclamationmark.triangle.fill")
            ForEach(ContentStore.shared.alerts.sorted { $0.parsedDate > $1.parsedDate }) { a in
                let c: Color = (a.level == "critical" || a.level == "high") ? p.danger : (a.level == "warn" ? p.warn : p.accent)
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(a.level.uppercased()).font(.tako(.caption2, weight: .heavy)).foregroundStyle(c)
                        Spacer()
                        Text(L10n.shared.dateString(a.parsedDate)).font(.tako(.caption)).foregroundStyle(p.secondary)
                    }
                    Text("\(a.expected) → \(a.found)").font(.tako(.headline))
                    Text(a.summary).font(.tako(.footnote))
                    Text([a.lab, a.city].compactMap { $0 }.joined(separator: " · ")).font(.tako(.caption)).foregroundStyle(p.secondary)
                    if let u = a.url, let url = URL(string: u) { Link(destination: url) { Label(TL("Source", "Source"), systemImage: "link").font(.tako(.caption, weight: .bold)) } }
                }
                .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 22, tint: c.opacity(0.12))
            }
        }
    }
}

// MARK: - Changelog

struct ChangelogView: View {
    @Environment(\.palette) private var p
    var body: some View {
        PageScroll {
            SectionHeader(kicker: T("changelog.now"), title: T("changelog.title"), subtitle: nil, icon: "sparkles.rectangle.stack.fill")
            ForEach(ContentStore.shared.changelog) { c in
                VStack(alignment: .leading, spacing: 6) {
                    HStack { Text("v\(c.v)").font(.tako(.headline)).foregroundStyle(p.accent); Spacer(); Text(c.date).font(.tako(.caption)).foregroundStyle(p.secondary) }
                    Text(c.title).font(.tako(.subheadline, weight: .bold))
                    ForEach(c.items, id: \.self) { i in HStack(alignment: .top) { Text("•"); Text(i).font(.tako(.footnote)) } }
                    if let news = c.news, !news.isEmpty {
                        Text(TL("Nouveautés", "What’s new")).font(.tako(.caption, weight: .bold)).foregroundStyle(p.accent).padding(.top, 4)
                        ForEach(news, id: \.self) { i in HStack(alignment: .top) { Text("✦"); Text(i).font(.tako(.footnote)) } }
                    }
                    if let fixes = c.fixes, !fixes.isEmpty {
                        Text(TL("Correctifs", "Fixes")).font(.tako(.caption, weight: .bold)).foregroundStyle(p.accent).padding(.top, 4)
                        ForEach(fixes, id: \.self) { i in HStack(alignment: .top) { Text("✓"); Text(i).font(.tako(.footnote)) } }
                    }
                }
                .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 22)
            }
        }
    }
}

// MARK: - Mentions légales

struct LegalView: View {
    @Environment(\.palette) private var p
    var body: some View {
        PageScroll {
            SectionHeader(kicker: T("nav.more"), title: T("legal.title"), subtitle: T("legal.subtitle"), icon: "doc.text.fill")
            Text(T("legal.mentionsTitle")).font(.tako(.title3, weight: .bold))
            ForEach(1...5, id: \.self) { i in Text(T("legal.mentions\(i)")).font(.tako(.callout)) }
            Text(T("legal.privacyTitle")).font(.tako(.title3, weight: .bold)).padding(.top, 8)
            ForEach(1...6, id: \.self) { i in Text(T("legal.privacy\(i)")).font(.tako(.callout)) }
            Text(TL("Dans l’app iOS, le journal est stocké localement sur l’appareil ; il n’est envoyé au serveur que si vous vous connectez à un compte.",
                    "In the iOS app the journal is stored locally on your device; it is only sent to the server if you sign in to an account.")).font(.tako(.callout)).foregroundStyle(p.accent)
        }
    }
}

// MARK: - Labs : carte des récepteurs

struct LabsView: View {
    @Environment(\.palette) private var p
    @State private var selected: Receptor?
    var body: some View {
        PageScroll {
            SectionHeader(kicker: "Labs", title: TL("Carte des récepteurs", "Receptor map"), subtitle: TL("Touchez un point pour voir son rôle.", "Tap a point to see its role."), icon: "testtube.2")
            GeometryReader { geo in
                ZStack {
                    RoundedRectangle(cornerRadius: 24, style: .continuous).fill(p.accent.opacity(0.06))
                    ForEach(ContentStore.shared.receptors) { r in
                        Button { selected = r } label: {
                            Text(r.label).font(.tako(size: 10, weight: .bold)).padding(6)
                                .glassEffect(.regular.tint(p.accent.opacity(selected?.id == r.id ? 0.6 : 0.2)), in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .position(x: geo.size.width * min(max(r.x / 100, 0.08), 0.92), y: geo.size.height * min(max(r.y / 100, 0.08), 0.92))
                    }
                }
            }
            .frame(height: 360)
            if let s = selected {
                VStack(alignment: .leading, spacing: 4) {
                    Text(s.label).font(.tako(.headline))
                    Text(s.note).font(.tako(.callout))
                }.padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard()
            }
        }
    }
}


// MARK: - 51.4 : partage d'un article

struct BlogShareRow: View {
    let post: BlogPost
    @Environment(\.palette) private var p
    @Environment(\.openURL) private var openURL

    private var links: [(String, String, Color)] {
        let u = post.webURL.absoluteString.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
        let t = post.title.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
        return [("WhatsApp", "https://wa.me/?text=\(t)%20\(u)", Color(red: 0.15, green: 0.83, blue: 0.4)),
                ("Snapchat", "https://www.snapchat.com/share?link=\(u)", Color(red: 1, green: 0.95, blue: 0)),
                ("X", "https://twitter.com/intent/tweet?text=\(t)&url=\(u)", .black),
                ("Telegram", "https://t.me/share/url?url=\(u)&text=\(t)", Color(red: 0.16, green: 0.67, blue: 0.93)),
                ("Bluesky", "https://bsky.app/intent/compose?text=\(t)%20\(u)", Color(red: 0.07, green: 0.52, blue: 1)),
                ("Facebook", "https://www.facebook.com/sharer/sharer.php?u=\(u)", Color(red: 0.09, green: 0.47, blue: 0.95))]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(TL("📤 Partage cet article : ça peut aider un·e pote.", "📤 Share this article: it might help a friend."))
                .font(.tako(.subheadline, weight: .bold))
            ShareLink(item: post.webURL, subject: Text(post.title), message: Text(post.lead ?? post.title)) {
                Label(TL("Partager…", "Share…"), systemImage: "square.and.arrow.up").frame(maxWidth: .infinity)
            }
            .buttonStyle(.glassProminent)
            FlowLayout(spacing: 8) {
                ForEach(links, id: \.0) { l in
                    Button { if let u = URL(string: l.1) { openURL(u) } } label: {
                        Text(l.0).font(.tako(.caption, weight: .bold))
                            .foregroundStyle(l.0 == "Snapchat" ? Color.black : Color.white)
                            .padding(.horizontal, 12).padding(.vertical, 7)
                            .background(l.2, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(14).glassCard()
        .padding(.top, 8)
    }
}
