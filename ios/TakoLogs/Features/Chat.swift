import SwiftUI
import PhotosUI

/// Assistant « Tako » : commandes locales (ajout, stats, thème, interactions, fiches), puis TakoAI (ai-send.php)
/// avec un contexte riche : profil, session en cours, fiches des substances citées, interactions calculées.
struct ChatView: View {
    @EnvironmentObject private var journal: JournalStore
    @EnvironmentObject private var catalog: Catalog
    @EnvironmentObject private var prefs: UserPrefs
    @EnvironmentObject private var router: Router
    @EnvironmentObject private var theme: ThemeStore
    @EnvironmentObject private var profile: ProfileStore
    @Environment(\.palette) private var p

    @State private var turns: [ChatTurn] = ChatView.loadHistory()
    @State private var input = ""
    @State private var busy = false
    @State private var photo: PhotosPickerItem?
    @FocusState private var focused: Bool
    @State private var showingLog = false

    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        if turns.isEmpty { intro }
                        ForEach(turns) { t in bubble(t).id(t.id) }
                        if busy {
                            HStack(spacing: 8) { ProgressView(); Text(TL("Tako réfléchit…", "Tako is thinking…")).font(.tako(.caption)).foregroundStyle(p.secondary) }
                                .padding(8).id("busy")
                        }
                    }
                    .padding(16)
                }
                .scrollDismissesKeyboard(.interactively)
                .onChange(of: turns.count) { _, _ in
                    withAnimation { proxy.scrollTo(turns.last?.id ?? "busy", anchor: .bottom) }
                    saveHistory()
                }
            }
            composer
        }
        .takoScreen()
        .navigationTitle(T("chat.title"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            // 51.9.2 : Tako AI est une discussion de TakoApp (retour à la messagerie par la flèche).
            ToolbarItem(placement: .principal) {
                HStack(spacing: 8) {
                    TakoAIAvatar(size: 32)
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Tako AI").font(.tako(.subheadline, weight: .bold)).foregroundStyle(p.foreground)
                        Text(busy ? TL("écrit…", "typing…") : TL("assistant réduction des risques", "harm reduction assistant"))
                            .font(.tako(.caption2)).foregroundStyle(busy ? p.accent : p.secondary)
                    }
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button { showingLog = true } label: { Label(TL("Actions de TakoAI", "TakoAI actions"), systemImage: "list.bullet.clipboard") }
                    if !turns.isEmpty {
                        Button(role: .destructive) { turns = [] } label: { Label(T("chat.clear"), systemImage: "trash") }
                    }
                } label: { Image(systemName: "ellipsis.circle") }
            }
        }
        .toolbar(.hidden, for: .tabBar)
        .onAppear { router.inConversation = true }
        .onDisappear { router.inConversation = false }
        .sheet(isPresented: $showingLog) { TakoAILogSheet() }
        .onChange(of: photo) { _, item in Task { await handlePhoto(item) } }
        .onAppear { consumeDraft() }
        .onChange(of: router.chatDraft) { _, _ in consumeDraft() }
    }

    private func consumeDraft() {
        guard let d = router.chatDraft else { return }
        router.chatDraft = nil
        send(d)
    }

    // MARK: Interface

    private var intro: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(kicker: T("chat.kicker"),
                          title: profile.name.isEmpty ? T("chat.hello") : TL("Salut \(profile.name), je suis Tako.", "Hi \(profile.name), I’m Tako."),
                          subtitle: T("chat.helloBody"), icon: "sparkles")
            ForEach(suggestions, id: \.self) { s in
                Button { send(s) } label: { Text(s).font(.tako(.footnote, weight: .semibold)).frame(maxWidth: .infinity, alignment: .leading) }
                    .buttonStyle(.glass)
            }
            Text(T("chat.disclaimer")).font(.tako(.caption)).foregroundStyle(p.secondary)
        }
    }

    private var suggestions: [String] {
        var out = [T("chat.s1"), T("chat.s3")]
        if catalog.isLoaded, let live = journal.liveSession(catalog: catalog) {
            let n = live.items.last?.ingestion.substanceName ?? ""
            out.insert(TL("Où j’en suis avec \(n) ?", "Where am I with \(n)?"), at: 0)
            out.append(TL("Je peux ajouter quoi sans risque à ma session ?", "What can I safely add to my session?"))
        } else {
            out.append(TL("MDMA et alcool, c’est risqué ?", "Is MDMA with alcohol risky?"))
        }
        out.append(TL("Mets l’app en violet", "Make the app purple"))
        return out
    }

    private func bubble(_ t: ChatTurn) -> some View {
        let mine = t.role == "user"
        return HStack {
            if mine { Spacer(minLength: 40) }
            VStack(alignment: .leading, spacing: 6) {
                if let d = t.imageData, let img = UIImage(data: d) {
                    Image(uiImage: img).resizable().scaledToFill().frame(width: 180, height: 120).clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                Text(Self.markdown(t.content)).font(.tako(.callout)).textSelection(.enabled)
            }
            .padding(12)
            .glassEffect(.regular.tint(mine ? p.accent.opacity(0.35) : nil), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            if !mine { Spacer(minLength: 40) }
        }
    }

    static func markdown(_ s: String) -> AttributedString {
        (try? AttributedString(markdown: s, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(s)
    }

    private var composer: some View {
        GlassEffectContainer(spacing: 8) {
            HStack(spacing: 8) {
                PhotosPicker(selection: $photo, matching: .images) {
                    Image(systemName: "camera.fill").frame(width: 40, height: 40)
                }
                .buttonStyle(.glass)
                TextField(T("chat.placeholder"), text: $input, axis: .vertical)
                    .lineLimit(1...4).focused($focused)
                    .padding(.horizontal, 14).padding(.vertical, 10)
                    .glassEffect(.regular, in: Capsule())
                    .onSubmit { send(input) }
                Button { send(input) } label: { Image(systemName: "arrow.up").font(.headline).frame(width: 40, height: 40) }
                    .buttonStyle(.glassProminent).disabled(input.trimmingCharacters(in: .whitespaces).isEmpty || busy)
            }
            .padding(.horizontal, 12).padding(.vertical, 8)
        }
    }

    // MARK: Envoi

    private func send(_ raw: String) {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !busy else { return }
        input = ""
        Trophies.shared.event(.askAI)
        // 51.2.1 : code développeur. Comparé par empreinte, jamais affiché, jamais envoyé au serveur.
        if DevMode.matches(text) {
            UserDefaults.standard.set(true, forKey: DevMode.key)
            turns.append(ChatTurn(role: "assistant", content: TL("🛠️ Espace développeur débloqué. Tu le trouves en bas de l'onglet Plus.", "🛠️ Developer space unlocked. It's at the bottom of the More tab.")))
            return
        }
        turns.append(ChatTurn(role: "user", content: text))
        if let local = localIntent(text) { turns.append(ChatTurn(role: "assistant", content: local)); return }
        busy = true
        let history = turns
        let context = buildContext(for: text)
        let localMix = interactionNote(for: text)
        Task {
            do {
                let r = try await AIService.reply(history: history, digest: context)
                turns.append(ChatTurn(role: "assistant", content: (localMix.map { $0 + "\n\n" } ?? "") + r))
            } catch {
                turns.append(ChatTurn(role: "assistant", content: (localMix.map { $0 + "\n\n" } ?? "") + T("chat.error")))
            }
            busy = false
        }
    }

    // MARK: Contexte envoyé à l'IA

    /// Substances citées dans le message (noms, alias).
    private func mentioned(in text: String) -> [Substance] {
        let words = text.components(separatedBy: CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-")).inverted).filter { $0.count >= 2 }
        var out: [Substance] = []
        var seen = Set<String>()
        // essaie aussi les paires de mots (ex. « 2C B », « nitrous oxide »)
        let candidates = words + zip(words, words.dropFirst()).map { "\($0) \($1)" } + zip(words, words.dropFirst()).map { "\($0)-\($1)" }
        for w in candidates {
            if let s = catalog.find(name: w), seen.insert(s.slug).inserted { out.append(s) }
        }
        return Array(out.prefix(5))
    }

    private func buildContext(for text: String) -> String {
        var parts: [String] = []
        let fr = L10n.shared.lang == .fr
        parts.append(fr ? "Contexte de l’app TakoLogs (privé, ne pas réciter tel quel) :" : "TakoLogs app context (private, do not recite verbatim):")
        let lock = AppLock.shared.prefs
        let prof = lock.aiSharesProfile ? profile.profile.aiSummary : ""
        if !prof.isEmpty { parts.append((fr ? "Profil de l’utilisateur — " : "User profile — ") + prof + (fr ? ". Appelle-le par son prénom." : ". Call them by their first name.")) }
        parts.append((fr ? "Date et heure : " : "Date and time: ") + Date().formatted(.dateTime.weekday().day().month().hour().minute()))

        if lock.aiSharesJournal, catalog.isLoaded, let live = journal.liveSession(catalog: catalog) {
            let lines = live.items.map { i -> String in
                let mins = Int(Date().timeIntervalSince(i.start) / 60)
                return "\(i.ingestion.substanceName) \(i.ingestion.dose.map { fmtNumber($0) } ?? "?")\(i.ingestion.doseUnit) \(i.ingestion.route), il y a \(mins) min, phase \(CurveMath.phase(i.params, minutesSince: Double(mins)))"
            }
            parts.append((fr ? "Session en cours : " : "Current session: ") + lines.joined(separator: " ; "))
        }
        let recent = lock.aiSharesJournal ? Array(journal.allIngestions.suffix(12).reversed()) : []
        if !recent.isEmpty {
            parts.append((fr ? "Dernières prises : " : "Recent doses: ") + recent.map { "\(ISO.day($0.ingestionTime)) \($0.substanceName) \($0.dose.map { fmtNumber($0) } ?? "?")\($0.doseUnit)" }.joined(separator: ", "))
        }
        let tol = (lock.aiSharesJournal ? Array(journal.db.tolerance.prefix(8)) : []).map { "\($0.substanceName) (dernière prise \($0.lastTakenDate))" }
        if !tol.isEmpty { parts.append((fr ? "Tolérance : " : "Tolerance: ") + tol.joined(separator: ", ")) }

        let lang = L10n.shared.lang
        for s in mentioned(in: text) {
            var line = "Fiche \(s.displayName(lang)) [\(s.displayClass(lang))]"
            if let d = s.doses.first {
                line += " — doses \(Route.normalize(d.route)) (\(d.unit)) : seuil \(fmtNumber(d.threshold)), légère \(fmtNumber(d.light)), commune \(fmtNumber(d.common)), forte \(fmtNumber(d.strong)), lourde \(fmtNumber(d.heavy))"
            }
            line += " — durée : montée \(fmtRange(s.duration.onsetMin)), total \(fmtRange(s.duration.totalMin))"
            if !s.interactions.dangerous.isEmpty { line += " — mélanges dangereux : " + s.interactions.dangerous.prefix(8).joined(separator: ", ") }
            if !s.interactions.caution.isEmpty { line += " — prudence : " + s.interactions.caution.prefix(6).joined(separator: ", ") }
            let risks = s.displayRisks(lang).prefix(3)
            if !risks.isEmpty { line += " — risques : " + risks.joined(separator: " / ") }
            let warn = profile.medicationWarnings(for: s)
            if !warn.isEmpty { line += " — ALERTE PROFIL : " + warn.joined(separator: " ") }
            parts.append(line)
        }
        if let mix = interactionNote(for: text) { parts.append("Interactions calculées par l’app : " + mix) }
        parts.append(fr
            ? "Règles : réponses courtes (5–8 phrases max), concrètes, en **gras** pour l’essentiel. Utilise les fiches ci-dessus plutôt que ta mémoire pour les doses. Rappelle les signaux d’urgence (15 / 112) si la situation l’exige. Jamais d’incitation, jamais de jugement."
            : "Rules: short answers (5–8 sentences max), concrete, **bold** for key points. Prefer the entries above over memory for doses. Mention emergency signs (112) when needed. Never encourage, never judge.")
        return parts.joined(separator: "\n")
    }

    /// Interactions entre les substances citées et celles de la session en cours.
    private func interactionNote(for text: String) -> String? {
        var names = mentioned(in: text).map(\.name)
        if catalog.isLoaded, let live = journal.liveSession(catalog: catalog) { names += live.items.map(\.ingestion.substanceName) }
        let pairs = catalog.interactions(among: names)
        guard !pairs.isEmpty else { return nil }
        return pairs.prefix(4).map { pr in
            (pr.i.level == .dangerous ? "⚠️ **\(pr.a) + \(pr.b)** : " + TL("combinaison dangereuse", "dangerous combination")
                                      : "🟠 **\(pr.a) + \(pr.b)** : " + TL("prudence", "caution"))
        }.joined(separator: "\n")
    }

    // MARK: Commandes locales

    private static let colorWords: [(String, Double)] = [
        ("violet", 275), ("mauve", 285), ("purple", 275), ("rose", 330), ("pink", 330), ("rouge", 4), ("red", 4),
        ("orange", 24), ("terracotta", 16), ("jaune", 48), ("or", 46), ("gold", 46), ("yellow", 48), ("vert", 140), ("green", 140),
        ("bleu", 210), ("blue", 210), ("ocean", 205), ("turquoise", 178), ("cyan", 186), ("sable", 36), ("sand", 36),
        ("noir", -1), ("black", -1), ("mono", -1), ("blanc", -1), ("white", -1),
    ]

    private func localIntent(_ text: String) -> String? {
        let n = norm(text)

        // Thème fantaisie : « mets le thème Noël »
        if n.contains("theme") || n.contains("mets") || n.contains("passe") {
            let keys: [(String, String)] = [("noel", "noel"), ("christmas", "noel"), ("amour", "amour"), ("love", "amour"), ("labo", "labo"),
                                            ("oled", "oled"), ("halloween", "halloween"), ("neon", "neon"), ("galax", "galaxie"), ("eden", "eden"), ("camel", "camel"),
                                            ("gta", "gta6"), ("vice city", "gta6"), ("theme gold", "gold"), ("breaking", "breakingbad"), ("heisenberg", "breakingbad"), ("matrix", "matrix")]
            // 51.2.1 : ces noms sont aussi des substances (LSD, weed…) : il faut le mot « thème » pour éviter « mets 100 µg de LSD ».
            let themeOnly: [(String, String)] = n.contains("theme") ? [("lgbt", "pride"), ("fierte", "pride"), ("pride", "pride"), ("minimal", "minimal"),
                ("astronaute", "astronaute"), ("lsd", "lsd"), ("psyche", "lsd"), ("neige", "neige"), ("snow", "neige"), ("weed", "weed"),
                ("cyberpunk", "cyberpunk"), ("developpeur", "developpeur"), ("developer", "developpeur"), ("cuir noir", "cuirnoir"), ("hermes", "hermes"), ("cuir", "hermes"), ("bolide", "bolide"), ("course", "bolide"),
                ("coucher", "coucher"), ("sunset", "coucher"), ("bliss", "bliss"), ("purple", "purpledrank"), ("aero", "aero"), ("sable", "sable"), ("feu", "feu"), ("skeuo", "skeuo"), ("ios 6", "skeuo")] : []
            if let k = (themeOnly + keys).first(where: { n.contains($0.0) }), let f = FantasyTheme.find(k.1) {
                // 51.9 : thème verrouillé → on indique comment l'obtenir.
                if !ThemeShop.shared.isUnlocked(f.id) {
                    let t = ThemeShop.shared.trophy(for: f.id)
                    let how = t.map { TL("le trophée « \($0.title) » (\($0.detail.lowercased()))", "the “\($0.title)” trophy (\($0.detail.lowercased()))") } ?? ""
                    let buy = ThemeShop.shared.price(for: f.id).map { TL(" ou l'acheter (\($0))", " or buy it (\($0))") } ?? ""
                    return TL("🔒 Le thème **\(f.name)** est verrouillé. Débloque-le avec \(how)\(buy) depuis Personnaliser.",
                              "🔒 The **\(f.name)** theme is locked. Unlock it with \(how)\(buy) from Customize.")
                }
                withAnimation { theme.settings.fantasy = f.id }
                IconStore.shared.apply(f.icon)
                TakoAILog.add(TL("Thème \(f.name) activé", "\(f.name) theme on"))
                return TL("\(f.emoji) Thème **\(f.name)** activé (icône comprise).", "\(f.emoji) **\(f.name)** theme on (icon included).")
            }
        }

        // Thème : « mets l’app en violet »
        if (n.contains("mets") || n.contains("passe") || n.contains("make") || n.contains("theme") || n.contains("couleur") || n.contains("color")),
           let c = Self.colorWords.first(where: { n.contains($0.0) }) {
            withAnimation { theme.settings.fantasy = nil; theme.settings.hue = c.1; theme.settings.accentHex = nil }
            return TL("🎨 C’est fait, l’app est passée en **\(c.0)**.", "🎨 Done, the app is now **\(c.0)**.")
        }

        // Ouvrir une fiche : « ouvre la fiche LSD »
        if n.hasPrefix("ouvre") || n.hasPrefix("open") || n.hasPrefix("fiche") {
            if let s = mentioned(in: text).first {
                router.open(.substance(s.slug))
                return TL("📖 J’ouvre la fiche **\(s.name)**.", "📖 Opening **\(s.name)**.")
            }
        }

        // Session en cours
        if n.contains("ou j'en suis") || n.contains("ou j’en suis") || n.contains("ma session") || n.contains("where am i") {
            guard catalog.isLoaded, let live = journal.liveSession(catalog: catalog) else {
                return TL("Aucune session en cours, \(profile.name).", "No session running, \(profile.name).")
            }
            let rows = live.items.map { i -> String in
                let m = Date().timeIntervalSince(i.start) / 60
                return "• **\(i.ingestion.substanceName)** — \(WidgetSync.phaseLabel(CurveMath.phase(i.params, minutesSince: m))), \(TL("fin vers", "ends around")) \(L10n.shared.timeString(i.end))"
            }
            return rows.joined(separator: "\n")
        }

        if n.contains("stat") {
            let all = journal.allIngestions
            let days = Set(all.map { ISO.day($0.ingestionTime) }).count
            let top = Dictionary(grouping: all, by: \.substanceName).map { ($0.key, $0.value.count) }.sorted { $0.1 > $1.1 }.prefix(3)
            if all.isEmpty { return T("home.cardsStatsEmpty") }
            return TL("📊 **\(journal.experiences.count) sessions**, \(all.count) prises sur \(days) jours actifs.\nTop : ",
                      "📊 **\(journal.experiences.count) sessions**, \(all.count) doses over \(days) active days.\nTop: ")
                + top.map { "\($0.0) (\($0.1))" }.joined(separator: ", ")
        }

        // Lot 07 : commandes d'action (session, note, rappel, recherche, navigation) — consignées dans le journal des actions.
        if let r = TakoAICommands.handle(text, journal: journal, catalog: catalog, prefs: prefs, router: router) { return r }

        guard n.hasPrefix("ajoute") || n.hasPrefix("add ") || n.hasPrefix("log ") || n.hasPrefix("note ") else { return nil }
        let regex = try? NSRegularExpression(pattern: #"(\d+(?:[.,]\d+)?)\s*(mg|µg|ug|mcg|g|ml|cl)\s*(?:de |d'|d’|of )?\s*([\p{L}0-9\-\+ ]+?)(?=\s+et\s+|\s*,|\s+and\s+|$)"#, options: [.caseInsensitive])
        let ns = text as NSString
        let matches = regex?.matches(in: text, range: NSRange(location: 0, length: ns.length)) ?? []
        guard !matches.isEmpty else { return nil }
        var added: [String] = []
        var warnings: [String] = []
        var target: String? = journal.recentExperience()?.id
        for m in matches {
            let dose = Double(ns.substring(with: m.range(at: 1)).replacingOccurrences(of: ",", with: ".")) ?? 0
            var unit = ns.substring(with: m.range(at: 2)).lowercased()
            if unit == "ug" || unit == "mcg" { unit = "µg" }
            let name = ns.substring(with: m.range(at: 3)).trimmingCharacters(in: .whitespaces)
            let s = catalog.find(name: name)
            let route = Route.normalize(s?.doses.first?.route ?? "Orale")
            let ing = Ingestion(substanceName: s?.name ?? name, slug: s?.slug, route: route, dose: dose, doseUnit: unit, ingestionTime: Date())
            target = journal.add(ing, to: target)
            prefs.recordUse(ing)
            added.append("\(fmtNumber(dose)) \(unit) \(ing.substanceName)")
            if catalog.isHeavy(s, dose: dose, unit: unit, route: route) { warnings.append(T("risk.heavyBody", ["name": ing.substanceName])) }
            warnings += profile.medicationWarnings(for: s)
        }
        TakoAILog.add(TL("Prise(s) ajoutée(s) : ", "Dose(s) added: ") + added.joined(separator: ", "))
        var out = "✅ \(T("ai.done")) : " + added.joined(separator: ", ")
        if let mix = interactionNote(for: added.joined(separator: " ")) { out += "\n\n" + mix }
        if !warnings.isEmpty { out += "\n\n⚠️ " + warnings.joined(separator: "\n⚠️ ") }
        return out
    }

    // MARK: Photo

    private func handlePhoto(_ item: PhotosPickerItem?) async {
        guard let item, let data = try? await item.loadTransferable(type: Data.self), let img = UIImage(data: data), let jpg = downscaledJPEG(img) else {
            if item != nil { turns.append(ChatTurn(role: "assistant", content: T("chat.photoFail"))) }
            photo = nil
            return
        }
        photo = nil
        let prompt = TL("Estime visuellement la quantité de poudre / cristaux sur cette photo en mg. Rappelle que c’est approximatif.",
                        "Visually estimate the amount of powder / crystals in this photo in mg. Remind that it is approximate.")
        turns.append(ChatTurn(role: "user", content: prompt, imageData: jpg))
        busy = true
        do {
            let r = try await AIService.reply(history: turns, digest: buildContext(for: ""))
            turns.append(ChatTurn(role: "assistant", content: r + "\n\n" + T("chat.photoHint")))
        } catch {
            turns.append(ChatTurn(role: "assistant", content: T("chat.photoFail")))
        }
        busy = false
    }

    // MARK: Historique (sans les images)

    nonisolated private static var historyKey: String {
        UserDefaults.standard.bool(forKey: "takologs-decoy-active") ? "takologs-chat-history-alt" : "takologs-chat-history-v1"
    }

    nonisolated static func loadHistory() -> [ChatTurn] {
        guard let d = UserDefaults.standard.data(forKey: historyKey), let t = try? JSONDecoder().decode([ChatTurn].self, from: d) else { return [] }
        return t
    }

    private func saveHistory() {
        let light = turns.suffix(40).map { t -> ChatTurn in var c = t; c.imageData = nil; return c }
        if let d = try? JSONEncoder().encode(Array(light)) { UserDefaults.standard.set(d, forKey: Self.historyKey) }
        // 51.9.2 : heure du dernier échange, affichée dans la liste TakoApp.
        UserDefaults.standard.set(turns.isEmpty ? nil : Date(), forKey: Self.lastActivityKey)
    }

    static let lastActivityKey = "takologs-takoai-last"
}
