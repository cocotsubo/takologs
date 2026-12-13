import SwiftUI
import UserNotifications

/// Lot 07 : journal des actions faites par TakoAI dans l'app (transparence : tout ce que l'assistant modifie est consigné).
enum TakoAILog {
    struct Entry: Codable, Identifiable { var id = UUID().uuidString; var date = Date(); var text: String }
    private static let key = "takologs-ai-actions-v1"

    static var entries: [Entry] {
        guard let d = UserDefaults.standard.data(forKey: key), let e = try? JSONDecoder().decode([Entry].self, from: d) else { return [] }
        return e
    }

    static func add(_ text: String) {
        var e = entries
        e.insert(Entry(text: text), at: 0)
        if let d = try? JSONEncoder().encode(Array(e.prefix(300))) { UserDefaults.standard.set(d, forKey: key) }
    }

    static func clear() { UserDefaults.standard.removeObject(forKey: key) }
}

struct TakoAILogSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.palette) private var p
    @State private var entries = TakoAILog.entries

    var body: some View {
        NavigationStack {
            List {
                if entries.isEmpty { Text(TL("TakoAI n’a encore rien modifié.", "TakoAI hasn’t changed anything yet.")).foregroundStyle(p.secondary) }
                ForEach(entries) { e in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(e.text).font(.tako(.subheadline))
                        Text(L10n.shared.dateTimeString(e.date)).font(.tako(.caption2)).foregroundStyle(p.secondary)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .takoScreen()
            .navigationTitle(TL("Actions de TakoAI", "TakoAI actions"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(T("common.close")) { dismiss() } }
                ToolbarItem(placement: .destructiveAction) {
                    Button(TL("Effacer", "Clear"), role: .destructive) { TakoAILog.clear(); entries = [] }.disabled(entries.isEmpty)
                }
            }
        }
    }
}

/// Lot 07 : nouvelles commandes en langage naturel (traitées sur l'iPhone, sans envoyer de données).
@MainActor
enum TakoAICommands {
    /// Renvoie une réponse si la phrase est une commande connue, sinon nil (la question part alors à TakoAI).
    static func handle(_ text: String, journal: JournalStore, catalog: Catalog, prefs: UserPrefs, router: Router) -> String? {
        let n = norm(text)

        // Suppression : jamais faite par l'assistant (confirmation manuelle obligatoire).
        if n.hasPrefix("supprime") || n.hasPrefix("efface") || n.hasPrefix("delete") || n.hasPrefix("remove") {
            return TL("🛡️ Je ne supprime rien moi-même. Pour supprimer une session ou une prise, fais un appui long dessus dans **Logs** puis confirme.",
                      "🛡️ I never delete anything myself. To delete a session or a dose, long-press it in **Logs** and confirm.")
        }

        // Nouvelle session
        if n.contains("nouvelle session") || n.contains("cree une session") || n.contains("creer une session") || n.contains("new session") || n.contains("start a session") {
            let e = journal.upsert(Experience(title: TL("Session du ", "Session of ") + L10n.shared.longDate(Date())))
            router.tab = .logs; router.logsPath = NavigationPath(); router.logsPath.append(e.id)
            TakoAILog.add(TL("Session créée : \(e.title)", "Session created: \(e.title)"))
            return TL("🆕 Session **\(e.title)** créée, je l’ouvre.", "🆕 Session **\(e.title)** created, opening it.")
        }

        // Note : « note : j’ai chaud » / « ajoute une note … »
        if let note = noteText(text, n) {
            guard let id = journal.liveSession(catalog: catalog)?.experience.id ?? journal.recentExperience()?.id,
                  var e = journal.experience(id: id) else {
                return TL("Aucune session récente pour y mettre cette note. Dis « nouvelle session » d’abord.", "No recent session to put this note in. Say “new session” first.")
            }
            e.timedNotes.append(TimedNote(time: Date(), text: note))
            journal.upsert(e)
            TakoAILog.add(TL("Note ajoutée à « \(e.title) » : \(note)", "Note added to “\(e.title)”: \(note)"))
            return TL("📝 Note ajoutée à **\(e.title)** (\(L10n.shared.timeString(Date()))).", "📝 Note added to **\(e.title)** (\(L10n.shared.timeString(Date()))).")
        }

        // Rappel : « rappelle-moi dans 30 min de boire de l’eau »
        if n.hasPrefix("rappelle") || n.hasPrefix("remind") {
            let ns = text as NSString
            let re = try? NSRegularExpression(pattern: #"(\d+)\s*(min|minutes?|h|heures?|hours?)"#, options: [.caseInsensitive])
            guard let m = re?.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)) else {
                return TL("Dis-moi quand : par exemple « rappelle-moi dans 30 min de boire de l’eau ».", "Tell me when: e.g. “remind me in 30 min to drink water”.")
            }
            let v = Double(ns.substring(with: m.range(at: 1))) ?? 0
            let unit = ns.substring(with: m.range(at: 2)).lowercased()
            let seconds = unit.hasPrefix("h") ? v * 3600 : v * 60
            guard seconds >= 60, seconds <= 48 * 3600 else { return TL("Choisis entre 1 minute et 48 heures.", "Pick between 1 minute and 48 hours.") }
            var what = ns.substring(from: m.range.location + m.range.length)
                .trimmingCharacters(in: CharacterSet.whitespaces.union(CharacterSet(charactersIn: ",.")))
            for pre in ["de ", "d'", "d’", "pour ", "to "] where what.lowercased().hasPrefix(pre) { what = String(what.dropFirst(pre.count)) }
            if what.isEmpty { what = TL("Point sur ta session", "Check in on your session") }
            let c = UNMutableNotificationContent()
            c.title = AppLock.shared.prefs.hideNotificationContent ? "TakoLogs" : "⏰ " + what.prefix(1).uppercased() + String(what.dropFirst())
            c.body = AppLock.shared.prefs.hideNotificationContent ? TL("Nouveau rappel.", "New reminder.") : TL("Rappel demandé à TakoAI.", "Reminder set with TakoAI.")
            c.sound = .default
            c.userInfo = ["kind": "checkin"]
            UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "tako-ai-\(UUID().uuidString)", content: c,
                                                                        trigger: UNTimeIntervalNotificationTrigger(timeInterval: seconds, repeats: false)))
            let at = L10n.shared.timeString(Date().addingTimeInterval(seconds))
            TakoAILog.add(TL("Rappel à \(at) : \(what)", "Reminder at \(at): \(what)"))
            return TL("⏰ C’est noté : rappel à **\(at)** — \(what).", "⏰ Done: reminder at **\(at)** — \(what).")
        }

        // Recherche dans le journal : « cherche MDMA », « retrouve la session à Berlin »
        if n.hasPrefix("cherche") || n.hasPrefix("recherche") || n.hasPrefix("retrouve") || n.hasPrefix("search") || n.hasPrefix("find") {
            let q = n.components(separatedBy: " ").dropFirst().filter { !["la", "le", "les", "une", "un", "session", "sessions", "experience", "the", "my", "mes", "ma"].contains($0) }.joined(separator: " ")
            guard !q.isEmpty else { return TL("Que veux-tu chercher ?", "What should I look for?") }
            let hits = journal.experiences.filter { e in
                norm(e.title).contains(q) || norm(e.notes).contains(q) || norm(e.location).contains(q)
                    || e.timedNotes.contains { norm($0.text).contains(q) }
                    || e.ingestions.contains { norm($0.substanceName).contains(q) }
            }
            guard !hits.isEmpty else { return TL("🔎 Rien trouvé pour « \(q) ».", "🔎 Nothing found for “\(q)”.") }
            if let first = hits.first { router.tab = .logs; router.logsPath = NavigationPath(); router.logsPath.append(first.id) }
            return TL("🔎 \(hits.count) session(s) trouvée(s), j’ouvre la plus récente :\n", "🔎 \(hits.count) session(s) found, opening the latest:\n")
                + hits.prefix(5).map { "• **\($0.title)** — \(L10n.shared.longDate($0.experienceDate))" }.joined(separator: "\n")
        }

        // Navigation
        if n.contains("ouvre les stat") || n.contains("open stats") || n.contains("montre les stat") || n.contains("show stats") {
            router.tab = .logs; router.logsPath = NavigationPath(); router.logsSegment = 1
            return TL("📊 J’ouvre tes statistiques.", "📊 Opening your stats.")
        }
        if n.contains("rapport") || n.contains("report") {
            router.tab = .logs; router.logsPath = NavigationPath(); router.logsSegment = 1
            return TL("📄 J’ouvre les statistiques : touche **Rapport pour un médecin (PDF)** pour choisir la période et prévisualiser avant de partager.",
                      "📄 Opening stats: tap **Report for a doctor (PDF)** to pick the period and preview before sharing.")
        }
        let pages: [(String, AppPage, String)] = [
            ("pharmacie", .pharmacy, TL("Ma pharmacie", "My pharmacy")), ("pharmacy", .pharmacy, "My pharmacy"),
            ("sevrage", .sevrage, TL("Sevrage", "Quitting")), ("quitting", .sevrage, "Quitting"),
            ("reglage", .settings, TL("Réglages", "Settings")), ("settings", .settings, "Settings"),
            ("astuce", .tips, TL("Astuces", "Tips")), ("tolerance", .logs, TL("Tolérance", "Tolerance")),
        ]
        if n.hasPrefix("ouvre") || n.hasPrefix("va ") || n.hasPrefix("open") || n.hasPrefix("go to"),
           let pg = pages.first(where: { n.contains($0.0) }) {
            if pg.0 == "tolerance" { router.tab = .logs; router.logsSegment = 2 } else { router.open(pg.1) }
            return TL("➡️ J’ouvre **\(pg.2)**.", "➡️ Opening **\(pg.2)**.")
        }
        return nil
    }

    private static func noteText(_ raw: String, _ n: String) -> String? {
        let lower = raw.lowercased()
        for pre in ["note :", "note:", "ajoute une note :", "ajoute une note:", "ajoute une note", "add a note:", "add a note"] where lower.hasPrefix(pre) {
            let t = String(raw.dropFirst(pre.count)).trimmingCharacters(in: CharacterSet.whitespaces.union(CharacterSet(charactersIn: ":")))
            return t.isEmpty ? nil : t
        }
        return nil
    }
}
