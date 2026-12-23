import SwiftUI

// MARK: - 51.9 : trophées
//
// Des trophées se débloquent en découvrant les fonctions de l'app (une fonction peut en débloquer plusieurs),
// en tenant des pauses (sobriété), en enregistrant de la musique, en tenant son journal et en échangeant avec ses contacts.
// Tout reste sur l'appareil.

enum TrophyEvent: String, CaseIterable {
    case addIngestion, quickButton, quickButtonCreated, note, richNote, attachment, combo, vape, energyDrink, alcohol
    case shareSession, joinSession, usernameSet, contactRequest, contactAdded
    case music, theme, appIcon, font, avatar, customizeHome, widgetSkin
    case blogRead, aboutRead, changelogRead, takoDay, stats, trends, export, report
    case askAI, pharmacyScan, pharmacyAdd, reminder
    case studyRead, inBody, receptorLoad, usage
    // 51.9.1
    case compare, harmRead, histoireRead, neuroRead, effectsRead, duditDone, sevrageGoal, purityCalc, alcoholCalc
    case reductionRead, alertsRead, tipsRead, communityRead, cloudRead, inboxRead, labsRead, trophiesRead
    case partyMode, noteTheme, notePhoto, mention, onboardingReplay
}

struct Trophy: Identifiable {
    enum Family: String, CaseIterable { case discovery, journal, sobriety, music, social }
    var id: String
    var emoji: String
    var fr: String
    var en: String
    var frDetail: String
    var enDetail: String
    var family: Family
    /// Condition : nombre d'occurrences d'un ou plusieurs événements…
    var events: [TrophyEvent] = []
    var count: Int = 1
    /// … ou une mesure calculée depuis le journal.
    var metric: Metric? = nil

    enum Metric { case sessions(Int), daysOff(Int), tracks(Int), distinctSubstances(Int), notes(Int), distinctTools(Int), eventsDistinct(Int) }

    var title: String { TL(fr, en) }
    var detail: String { TL(frDetail, enDetail) }
}

extension Trophy.Family {
    var label: String {
        switch self {
        case .discovery: return TL("Découverte", "Discovery")
        case .journal: return TL("Journal", "Journal")
        case .sobriety: return TL("Pauses", "Breaks")
        case .music: return TL("Musique", "Music")
        case .social: return TL("Contacts", "Contacts")
        }
    }
    var icon: String {
        switch self {
        case .discovery: return "sparkles"
        case .journal: return "book.closed.fill"
        case .sobriety: return "leaf.fill"
        case .music: return "music.note"
        case .social: return "person.2.fill"
        }
    }
}

@MainActor
final class Trophies: ObservableObject {
    static let shared = Trophies()

    @Published private(set) var unlocked: [String: Date]
    @Published private(set) var counts: [String: Int]
    /// Dernier trophée débloqué (affiché en bandeau).
    @Published var toast: Trophy?
    /// 51.9.1 : trophées à fêter en plein écran, dans l'ordre.
    @Published var celebrating: [Trophy] = []

    private let d = UserDefaults.standard
    private let unlockedKey = "takologs-trophies-unlocked", countsKey = "takologs-trophies-counts"
    private var metrics: (sessions: Int, daysOff: Int, tracks: Int, substances: Int, notes: Int) = (0, 0, 0, 0, 0)

    private init() {
        let raw = d.dictionary(forKey: unlockedKey) as? [String: Double] ?? [:]
        unlocked = raw.mapValues { Date(timeIntervalSince1970: $0) }
        counts = d.dictionary(forKey: countsKey) as? [String: Int] ?? [:]
    }

    static let all: [Trophy] = [
        // Découverte
        .init(id: "first-step", emoji: "👣", fr: "Premier pas", en: "First step", frDetail: "Ajouter une première prise.", enDetail: "Log a first dose.", family: .discovery, events: [.addIngestion, .quickButton]),
        .init(id: "quick-maker", emoji: "⚡", fr: "Raccourci maison", en: "Home-made shortcut", frDetail: "Créer une action rapide sur l'accueil.", enDetail: "Create a quick action on the home page.", family: .discovery, events: [.quickButtonCreated]),
        .init(id: "quick-user", emoji: "🎯", fr: "Un geste suffit", en: "One tap", frDetail: "Utiliser 10 fois une action rapide.", enDetail: "Use a quick action 10 times.", family: .discovery, events: [.quickButton], count: 10),
        .init(id: "stylist", emoji: "🎨", fr: "Styliste", en: "Stylist", frDetail: "Changer de thème.", enDetail: "Change theme.", family: .discovery, events: [.theme]),
        .init(id: "collector", emoji: "🖼️", fr: "Collectionneur d'icônes", en: "Icon collector", frDetail: "Changer 5 fois d'icône d'app.", enDetail: "Change the app icon 5 times.", family: .discovery, events: [.appIcon], count: 5),
        .init(id: "typographer", emoji: "🔤", fr: "Typographe", en: "Typographer", frDetail: "Choisir une autre police.", enDetail: "Pick another font.", family: .discovery, events: [.font]),
        .init(id: "portrait", emoji: "🪞", fr: "Portrait", en: "Portrait", frDetail: "Choisir une photo de profil.", enDetail: "Pick a profile picture.", family: .discovery, events: [.avatar]),
        .init(id: "architect", emoji: "🧱", fr: "Architecte", en: "Architect", frDetail: "Personnaliser l'accueil.", enDetail: "Customize the home page.", family: .discovery, events: [.customizeHome]),
        .init(id: "reader", emoji: "📰", fr: "Lecteur", en: "Reader", frDetail: "Lire 5 articles du blog.", enDetail: "Read 5 blog posts.", family: .discovery, events: [.blogRead], count: 5),
        .init(id: "curious", emoji: "ℹ️", fr: "Curieux", en: "Curious", frDetail: "Ouvrir « À propos de TakoLogs » et les nouveautés.", enDetail: "Open “About TakoLogs” and what's new.", family: .discovery, events: [.aboutRead, .changelogRead], count: 2),
        .init(id: "ai-friend", emoji: "🤖", fr: "Bavard", en: "Chatty", frDetail: "Poser une question à TakoAI.", enDetail: "Ask TakoAI a question.", family: .discovery, events: [.askAI]),
        .init(id: "pharmacist", emoji: "💊", fr: "Pharmacien", en: "Pharmacist", frDetail: "Scanner ou ajouter un médicament.", enDetail: "Scan or add a medicine.", family: .discovery, events: [.pharmacyScan, .pharmacyAdd]),
        .init(id: "storyteller", emoji: "🎬", fr: "Conteur", en: "Storyteller", frDetail: "Regarder ton TakoDay.", enDetail: "Watch your TakoDay.", family: .discovery, events: [.takoDay]),
        .init(id: "explorer", emoji: "🧭", fr: "Explorateur", en: "Explorer", frDetail: "Découvrir 12 fonctions différentes.", enDetail: "Discover 12 different features.", family: .discovery, metric: .eventsDistinct(12)),
        .init(id: "completionist", emoji: "🏆", fr: "Tout vu", en: "Seen it all", frDetail: "Découvrir 25 fonctions différentes.", enDetail: "Discover 25 different features.", family: .discovery, metric: .eventsDistinct(25)),
        // Journal
        .init(id: "notes", emoji: "📝", fr: "Carnet", en: "Notebook", frDetail: "Écrire une note pendant une session.", enDetail: "Write a note during a session.", family: .journal, events: [.note, .richNote]),
        .init(id: "rich", emoji: "✒️", fr: "Plume", en: "Quill", frDetail: "Mettre en forme une note (titre, couleurs, pièce jointe).", enDetail: "Format a note (title, colours, attachment).", family: .journal, events: [.richNote, .attachment]),
        .init(id: "combo", emoji: "🧩", fr: "Associations", en: "Combos", frDetail: "Ajouter une association, une vape ou une boisson.", enDetail: "Log a combo, a vape or a drink.", family: .journal, events: [.combo, .vape, .energyDrink, .alcohol]),
        .init(id: "sessions-10", emoji: "📔", fr: "Régulier", en: "Regular", frDetail: "10 sessions dans le journal.", enDetail: "10 sessions in the journal.", family: .journal, metric: .sessions(10)),
        .init(id: "sessions-100", emoji: "📚", fr: "Archiviste", en: "Archivist", frDetail: "100 sessions dans le journal.", enDetail: "100 sessions in the journal.", family: .journal, metric: .sessions(100)),
        .init(id: "notes-20", emoji: "🗒️", fr: "Mémorialiste", en: "Memoirist", frDetail: "20 notes écrites.", enDetail: "20 notes written.", family: .journal, metric: .notes(20)),
        .init(id: "stats", emoji: "📈", fr: "Analyste", en: "Analyst", frDetail: "Consulter tes statistiques et tendances.", enDetail: "Check your stats and trends.", family: .journal, events: [.stats, .trends, .usage, .inBody, .receptorLoad]),
        .init(id: "export", emoji: "📦", fr: "Sauvegardé", en: "Backed up", frDetail: "Exporter le journal ou un rapport.", enDetail: "Export the journal or a report.", family: .journal, events: [.export, .report]),
        // Pauses (sobriété)
        .init(id: "off-1", emoji: "🌱", fr: "Une journée", en: "One day", frDetail: "24 h sans prise enregistrée.", enDetail: "24 h with no logged dose.", family: .sobriety, metric: .daysOff(1)),
        .init(id: "off-3", emoji: "🌿", fr: "Trois jours", en: "Three days", frDetail: "3 jours de pause.", enDetail: "A 3-day break.", family: .sobriety, metric: .daysOff(3)),
        .init(id: "off-7", emoji: "🍀", fr: "Une semaine", en: "One week", frDetail: "7 jours de pause.", enDetail: "A 7-day break.", family: .sobriety, metric: .daysOff(7)),
        .init(id: "off-14", emoji: "🌳", fr: "Deux semaines", en: "Two weeks", frDetail: "14 jours de pause.", enDetail: "A 14-day break.", family: .sobriety, metric: .daysOff(14)),
        .init(id: "off-30", emoji: "🏔️", fr: "Un mois", en: "One month", frDetail: "30 jours de pause.", enDetail: "A 30-day break.", family: .sobriety, metric: .daysOff(30)),
        .init(id: "off-90", emoji: "🌄", fr: "Une saison", en: "A season", frDetail: "90 jours de pause.", enDetail: "A 90-day break.", family: .sobriety, metric: .daysOff(90)),
        // Musique
        .init(id: "music-1", emoji: "🎵", fr: "Bande-son", en: "Soundtrack", frDetail: "Enregistrer une musique dans une session.", enDetail: "Save a song in a session.", family: .music, metric: .tracks(1)),
        .init(id: "music-10", emoji: "🎧", fr: "Playlist", en: "Playlist", frDetail: "10 musiques enregistrées.", enDetail: "10 songs saved.", family: .music, metric: .tracks(10)),
        .init(id: "music-50", emoji: "💿", fr: "Discothèque", en: "Record collection", frDetail: "50 musiques enregistrées.", enDetail: "50 songs saved.", family: .music, metric: .tracks(50)),
        // Contacts
        .init(id: "username", emoji: "🪪", fr: "Pseudo", en: "Username", frDetail: "Créer ton pseudo TakoLogs.", enDetail: "Create your TakoLogs username.", family: .social, events: [.usernameSet]),
        .init(id: "share", emoji: "🤝", fr: "En équipe", en: "Team play", frDetail: "Partager ou rejoindre une session.", enDetail: "Share or join a session.", family: .social, events: [.shareSession, .joinSession]),
        .init(id: "friend", emoji: "💌", fr: "Premier contact", en: "First contact", frDetail: "Ajouter un contact.", enDetail: "Add a contact.", family: .social, events: [.contactAdded, .contactRequest]),
        .init(id: "friends-5", emoji: "👥", fr: "Bien entouré", en: "Well surrounded", frDetail: "5 contacts acceptés.", enDetail: "5 accepted contacts.", family: .social, events: [.contactAdded], count: 5),
        // 51.9.1 : 20 trophées de plus
        .init(id: "comparator", emoji: "⚖️", fr: "Comparateur", en: "Comparator", frDetail: "Comparer deux substances.", enDetail: "Compare two substances.", family: .discovery, events: [.compare]),
        .init(id: "harm-aware", emoji: "📊", fr: "Lucide", en: "Clear-eyed", frDetail: "Consulter l'échelle de dommages.", enDetail: "Open the harm scale.", family: .discovery, events: [.harmRead]),
        .init(id: "historian", emoji: "🏛️", fr: "Historien", en: "Historian", frDetail: "Lire une page d'histoire des substances.", enDetail: "Read a substance history page.", family: .discovery, events: [.histoireRead]),
        .init(id: "neuro", emoji: "🧠", fr: "Neuro-curieux", en: "Neuro-curious", frDetail: "Ouvrir les neurotransmetteurs et l'index des effets.", enDetail: "Open neurotransmitters and the effects index.", family: .discovery, events: [.neuroRead, .effectsRead], count: 2),
        .init(id: "labs", emoji: "🔬", fr: "Cobaye", en: "Test pilot", frDetail: "Visiter TakoLabs.", enDetail: "Visit TakoLabs.", family: .discovery, events: [.labsRead]),
        .init(id: "trophy-hunter", emoji: "🥇", fr: "Chasseur de trophées", en: "Trophy hunter", frDetail: "Ouvrir la page des trophées.", enDetail: "Open the trophies page.", family: .discovery, events: [.trophiesRead]),
        .init(id: "partygoer", emoji: "🪩", fr: "Mode fête", en: "Party mode", frDetail: "Trouver le mode caché de l'accueil.", enDetail: "Find the hidden mode on the home page.", family: .discovery, events: [.partyMode]),
        .init(id: "welcome-back", emoji: "🎞️", fr: "Rembobinage", en: "Rewind", frDetail: "Revoir l'animation de présentation.", enDetail: "Replay the intro animation.", family: .discovery, events: [.onboardingReplay]),
        // Prendre soin de soi
        .init(id: "harm-reduction", emoji: "🧯", fr: "Réflexes RdR", en: "HR reflexes", frDetail: "Lire la réduction des risques et les alertes.", enDetail: "Read harm reduction and alerts.", family: .discovery, events: [.reductionRead, .alertsRead], count: 2),
        .init(id: "craving", emoji: "💡", fr: "Parade", en: "Counter-move", frDetail: "Ouvrir les astuces craving.", enDetail: "Open the craving tips.", family: .discovery, events: [.tipsRead]),
        .init(id: "self-check", emoji: "✅", fr: "Point honnête", en: "Honest check-in", frDetail: "Remplir le questionnaire DUDIT.", enDetail: "Complete the DUDIT questionnaire.", family: .sobriety, events: [.duditDone]),
        .init(id: "goal", emoji: "🎯", fr: "Cap fixé", en: "Course set", frDetail: "Fixer un objectif de sevrage.", enDetail: "Set a quitting goal.", family: .sobriety, events: [.sevrageGoal]),
        .init(id: "measured", emoji: "🧮", fr: "Au gramme près", en: "To the milligram", frDetail: "Utiliser le calcul de pureté ou d'alcoolémie.", enDetail: "Use the purity or blood-alcohol calculator.", family: .sobriety, events: [.purityCalc, .alcoholCalc]),
        .init(id: "off-180", emoji: "⛰️", fr: "Six mois", en: "Six months", frDetail: "180 jours de pause.", enDetail: "A 180-day break.", family: .sobriety, metric: .daysOff(180)),
        .init(id: "off-365", emoji: "🎆", fr: "Une année", en: "A year", frDetail: "365 jours de pause.", enDetail: "A 365-day break.", family: .sobriety, metric: .daysOff(365)),
        // Journal
        .init(id: "note-stylist", emoji: "🎨", fr: "Décorateur", en: "Decorator", frDetail: "Donner un thème ou une couleur à une note.", enDetail: "Give a note a theme or a colour.", family: .journal, events: [.noteTheme]),
        .init(id: "note-photo", emoji: "📷", fr: "Album", en: "Album", frDetail: "Glisser une photo dans une note.", enDetail: "Drop a photo into a note.", family: .journal, events: [.notePhoto]),
        .init(id: "sessions-500", emoji: "🗄️", fr: "Bibliothécaire", en: "Librarian", frDetail: "500 sessions dans le journal.", enDetail: "500 sessions in the journal.", family: .journal, metric: .sessions(500)),
        .init(id: "cloud", emoji: "☁️", fr: "Au chaud", en: "Safe and sound", frDetail: "Ouvrir TakoCloud et la boîte de réception.", enDetail: "Open TakoCloud and the inbox.", family: .journal, events: [.cloudRead, .inboxRead], count: 2),
        // Contacts
        .init(id: "mention", emoji: "📣", fr: "Mention", en: "Mention", frDetail: "Identifier quelqu'un avec son arobase.", enDetail: "Tag someone with their @username.", family: .social, events: [.mention]),
    ]

    var unlockedCount: Int { unlocked.count }

    func isUnlocked(_ t: Trophy) -> Bool { unlocked[t.id] != nil }

    /// Progression (0…1) d'un trophée.
    func progress(_ t: Trophy) -> Double {
        if isUnlocked(t) { return 1 }
        if let m = t.metric {
            switch m {
            case .sessions(let n): return min(1, Double(metrics.sessions) / Double(n))
            case .daysOff(let n): return min(1, Double(metrics.daysOff) / Double(n))
            case .tracks(let n): return min(1, Double(metrics.tracks) / Double(n))
            case .distinctSubstances(let n): return min(1, Double(metrics.substances) / Double(n))
            case .notes(let n): return min(1, Double(metrics.notes) / Double(n))
            case .distinctTools(let n): return min(1, Double(toolsUsed) / Double(n))
            case .eventsDistinct(let n): return min(1, Double(distinctEvents) / Double(n))
            }
        }
        let c = t.events.reduce(0) { $0 + (counts[$1.rawValue] ?? 0) }
        return min(1, Double(c) / Double(max(1, t.count)))
    }

    private var distinctEvents: Int { counts.filter { $0.value > 0 }.count }
    private var toolsUsed: Int { counts.filter { $0.key.hasPrefix("tool") && $0.value > 0 }.count }

    /// Une fonction a été utilisée : met à jour les compteurs et débloque ce qui doit l'être.
    func event(_ e: TrophyEvent) {
        counts[e.rawValue, default: 0] += 1
        d.set(counts, forKey: countsKey)
        check()
    }

    /// Mesures calculées depuis le journal (sessions, pauses, musiques, notes).
    func evaluate(_ journal: JournalStore) {
        let exps = journal.experiences
        let last = exps.flatMap(\.ingestions).map(\.ingestionTime).max()
        let off = last.map { max(0, Int(Date().timeIntervalSince($0) / 86400)) } ?? 0
        let tracks = exps.reduce(0) { $0 + $1.tracks.count }
        let subs = Set(exps.flatMap(\.ingestions).map { $0.substanceName.lowercased() }).count
        let notes = exps.reduce(0) { $0 + $1.timedNotes.count + ($1.notes.isEmpty ? 0 : 1) }
        metrics = (exps.count, off, tracks, subs, notes)
        check()
    }

    private func check() {
        var fresh: [Trophy] = []
        for t in Self.all where unlocked[t.id] == nil && progress(t) >= 1 {
            unlocked[t.id] = Date()
            fresh.append(t)
        }
        guard !fresh.isEmpty else { return }
        d.set(unlocked.mapValues { $0.timeIntervalSince1970 }, forKey: unlockedKey)
        Task { await SocialStore.shared.syncTrophies() }   // 51.9 : visibles sur la fiche contact
        celebrating.append(contentsOf: fresh)              // 51.9.1 : félicitations plein écran
        Haptics.success()
    }
}

/// 51.9.1 : écran entier de félicitations à chaque trophée débloqué.
struct TrophyCelebrationView: View {
    let trophy: Trophy
    var remaining: Int = 0
    var onClose: () -> Void
    @ObservedObject private var trophies = Trophies.shared
    @Environment(\.palette) private var p
    @State private var pop = false
    @State private var shine = false

    var body: some View {
        ZStack {
            LinearGradient(colors: [p.accent.opacity(0.45), Color.black.opacity(0.92)], startPoint: .top, endPoint: .bottom).ignoresSafeArea()
            ConfettiRain(color: p.accent).ignoresSafeArea()
            VStack(spacing: 18) {
                Spacer()
                Text(TL("Trophée débloqué", "Trophy unlocked"))
                    .font(.tako(.subheadline, weight: .bold)).tracking(2).foregroundStyle(p.accent)
                ZStack {
                    Circle().fill(p.accent.opacity(0.18)).frame(width: 190, height: 190)
                        .scaleEffect(shine ? 1.12 : 0.92)
                    Circle().stroke(p.accent.opacity(0.5), lineWidth: 2).frame(width: 190, height: 190)
                        .scaleEffect(shine ? 1.25 : 1).opacity(shine ? 0 : 1)
                    Text(trophy.emoji).font(.system(size: 92)).scaleEffect(pop ? 1 : 0.2).rotationEffect(.degrees(pop ? 0 : -25))
                }
                Text(trophy.title).font(.tako(.largeTitle, weight: .bold)).multilineTextAlignment(.center)
                Text(trophy.detail).font(.tako(.subheadline)).foregroundStyle(.white.opacity(0.75))
                    .multilineTextAlignment(.center).padding(.horizontal, 32)
                Text(TL("\(trophies.unlockedCount) trophées sur \(Trophies.all.count)", "\(trophies.unlockedCount) of \(Trophies.all.count) trophies"))
                    .font(.tako(.footnote, weight: .bold)).foregroundStyle(p.accent)
                    .padding(.horizontal, 14).padding(.vertical, 7)
                    .background(Capsule().fill(.white.opacity(0.1)))
                Spacer()
                Button(action: onClose) {
                    Text(remaining > 0 ? TL("Suivant (\(remaining))", "Next (\(remaining))") : TL("Continuer", "Continue"))
                        .font(.tako(.headline)).frame(maxWidth: .infinity).padding(.vertical, 4)
                }
                .buttonStyle(.borderedProminent).tint(p.accent).padding(.horizontal, 36).padding(.bottom, 28)
            }
            .foregroundStyle(.white)
        }
        .onAppear {
            withAnimation(.spring(response: 0.6, dampingFraction: 0.5).delay(0.05)) { pop = true }
            withAnimation(.easeOut(duration: 1.4).repeatForever(autoreverses: false)) { shine = true }
        }
    }
}

/// Pluie de confettis simple (formes colorées qui tombent en boucle).
struct ConfettiRain: View {
    var color: Color
    private let bits: [(x: Double, delay: Double, size: Double, hue: Double, spin: Double)] = (0..<60).map { _ in
        (.random(in: 0...1), .random(in: 0...2.2), .random(in: 6...13), .random(in: 0...1), .random(in: -360...360))
    }
    @State private var go = false

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .top) {
                ForEach(Array(bits.enumerated()), id: \.offset) { i, b in
                    RoundedRectangle(cornerRadius: 2)
                        .fill(i % 3 == 0 ? color : Color(hue: b.hue, saturation: 0.7, brightness: 0.95))
                        .frame(width: b.size, height: b.size * 0.5)
                        .rotationEffect(.degrees(go ? b.spin : 0))
                        .position(x: b.x * geo.size.width, y: go ? geo.size.height + 40 : -40)
                        .animation(.linear(duration: 3.2).repeatForever(autoreverses: false).delay(b.delay), value: go)
                }
            }
        }
        .allowsHitTesting(false)
        .onAppear { go = true }
    }
}

/// Présente les félicitations plein écran, une par une.
struct TrophyCelebrationOverlay: ViewModifier {
    @ObservedObject private var trophies = Trophies.shared
    func body(content: Content) -> some View {
        content.fullScreenCover(item: Binding(get: { trophies.celebrating.first }, set: { _ in })) { t in
            TrophyCelebrationView(trophy: t, remaining: max(0, trophies.celebrating.count - 1)) {
                withAnimation { if !trophies.celebrating.isEmpty { trophies.celebrating.removeFirst() } }
            }
        }
    }
}

extension View {
    func trophyToasts() -> some View { modifier(TrophyCelebrationOverlay()) }
    /// Compte la visite d'une page pour les trophées.
    func trophy(_ e: TrophyEvent) -> some View { onAppear { Trophies.shared.event(e) } }
}

/// Page des trophées (Plus › Trophées).
struct TrophiesView: View {
    @ObservedObject private var trophies = Trophies.shared
    @EnvironmentObject private var journal: JournalStore
    @Environment(\.palette) private var p

    var body: some View {
        PageScroll {
            SectionHeader(kicker: TL("\(trophies.unlockedCount) sur \(Trophies.all.count)", "\(trophies.unlockedCount) of \(Trophies.all.count)"),
                          title: TL("Trophées", "Trophies"),
                          subtitle: TL("Découvre l'app, tiens ton journal, fais des pauses : chaque étape compte.", "Explore the app, keep your journal, take breaks: every step counts."),
                          icon: "trophy.fill")
            ProgressView(value: Double(trophies.unlockedCount), total: Double(Trophies.all.count)).tint(p.accent)
            ForEach(Trophy.Family.allCases, id: \.self) { fam in
                VStack(alignment: .leading, spacing: 10) {
                    Label(fam.label, systemImage: fam.icon).font(.tako(.headline)).foregroundStyle(p.accent)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 10)], spacing: 10) {
                        ForEach(Trophies.all.filter { $0.family == fam }) { t in tile(t) }
                    }
                }
            }
        }
        .onAppear { trophies.evaluate(journal) }
    }

    private func tile(_ t: Trophy) -> some View {
        let done = trophies.isUnlocked(t)
        return VStack(alignment: .leading, spacing: 6) {
            Text(t.emoji).font(.system(size: 34)).grayscale(done ? 0 : 1).opacity(done ? 1 : 0.45)
            Text(t.title).font(.tako(.subheadline, weight: .bold)).lineLimit(1)
            Text(t.detail).font(.tako(.caption)).foregroundStyle(p.secondary).lineLimit(3, reservesSpace: true)
            if done, let date = trophies.unlocked[t.id] {
                Text(L10n.shared.dateTimeString(date)).font(.tako(.caption2)).foregroundStyle(p.accent)
            } else {
                ProgressView(value: trophies.progress(t)).tint(p.accent)
            }
        }
        .padding(12).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 18)
    }
}
