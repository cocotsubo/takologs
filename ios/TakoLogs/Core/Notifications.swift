import Foundation
import UserNotifications
import SwiftUI

// MARK: - Boîte de réception interne (équivalent de `takologs-inbox`)

struct InboxItem: Codable, Identifiable, Hashable {
    var id: String
    var title: String
    var body: String
    var date: Date
    var kind: String
    var read: Bool
}

@MainActor
final class InboxStore: ObservableObject {
    @Published private(set) var items: [InboxItem] = []
    private let key = "takologs-inbox-v1"

    init() {
        if let d = UserDefaults.standard.data(forKey: key),
           let arr = try? JSONDecoder().decode([InboxItem].self, from: d) { items = arr }
    }

    var unread: Int { items.filter { !$0.read }.count }

    func add(_ item: InboxItem) {
        guard !items.contains(where: { $0.id == item.id }) else { return }
        items.insert(item, at: 0)
        if items.count > 200 { items = Array(items.prefix(200)) }
        save()
    }
    func markAllRead() { for i in items.indices { items[i].read = true }; save() }
    func remove(_ id: String) { items.removeAll { $0.id == id }; save() }
    func clear() { items = []; save() }
    private func save() {
        if let d = try? JSONEncoder().encode(items) { UserDefaults.standard.set(d, forKey: key) }
    }
}

// MARK: - Planificateur de notifications locales

enum NotifyKind: String, CaseIterable {
    case onset, peak, offset, care, hydrate, idle, mix, lab, drive, rest, sitter, redose
    /// Lot 06 : rappel régulier d'écrire une note, et rappel de « faire un point » au pic.
    case notes, checkin

    var prefKey: String {
        switch self {
        case .onset: return "notify.prefOnset"
        case .peak: return "notify.prefPeak"
        case .offset: return "notify.prefOffset"
        case .care: return "notify.prefCare"
        case .hydrate: return "notify.prefHydrate"
        case .idle: return "notify.prefIdle"
        case .mix: return "notify.prefMix"
        case .lab: return "notify.prefLab"
        case .drive: return "notify.prefDrive"
        case .rest: return "notify.prefRest"
        case .sitter: return "notify.prefSitter"
        case .redose: return "notify.prefRedose"
        case .notes: return "notify.prefNotes"
        case .checkin: return "notify.prefCheckin"
        }
    }
}

@MainActor
final class NotificationPlanner: NSObject, ObservableObject {
    @Published var enabled: Bool {
        didSet { UserDefaults.standard.set(enabled, forKey: "takologs-notify") }
    }
    @Published var prefs: [String: Bool] {
        didSet {
            if let d = try? JSONEncoder().encode(prefs) { UserDefaults.standard.set(d, forKey: "takologs-notify-prefs") }
        }
    }
    @Published var authorized = false

    private let center = UNUserNotificationCenter.current()
    private let firedKey = "takologs-notify-fired-v1"
    weak var inbox: InboxStore?

    override init() {
        enabled = UserDefaults.standard.bool(forKey: "takologs-notify")
        if let d = UserDefaults.standard.data(forKey: "takologs-notify-prefs"),
           let p = try? JSONDecoder().decode([String: Bool].self, from: d) { prefs = p } else { prefs = [:] }
        super.init()
        // Le délégué est TakoNotificationDelegate (installé au lancement), voir NotificationRouter.swift.
        center.setNotificationCategories([CareScheduler.pharmacyCategory, CareScheduler.checkinCategory])
        Task { await refreshAuthorization() }
    }

    func isOn(_ k: NotifyKind) -> Bool { prefs[k.rawValue] ?? (k != .notes) }
    func set(_ k: NotifyKind, _ on: Bool) { prefs[k.rawValue] = on }

    func refreshAuthorization() async {
        let s = await center.notificationSettings()
        authorized = s.authorizationStatus == .authorized || s.authorizationStatus == .provisional
    }

    /// Demande l'autorisation et active les notifications de phase.
    func enable() async {
        let ok = (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        authorized = ok
        enabled = ok
        // Une seule confirmation, la toute première fois.
        if ok && !UserDefaults.standard.bool(forKey: "takologs-notify-test-sent") {
            UserDefaults.standard.set(true, forKey: "takologs-notify-test-sent")
            await sendTest()
        }
    }

    func disable() {
        enabled = false
        Task {
            let ids = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix("tako-plan-") }
            center.removePendingNotificationRequests(withIdentifiers: ids)
        }
    }

    func sendTest() async {
        let content = UNMutableNotificationContent()
        content.title = "TakoLogs"
        content.body = TL("Les notifications de phase sont actives.", "Phase notifications are on.")
        content.sound = .default
        let req = UNNotificationRequest(identifier: "tako-test-\(UUID().uuidString)", content: content,
                                        trigger: UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false))
        try? await center.add(req)
    }

    // MARK: Planification

    private var fired: Set<String> {
        get { Set(UserDefaults.standard.stringArray(forKey: firedKey) ?? []) }
        set { UserDefaults.standard.set(Array(newValue.suffix(500)), forKey: firedKey) }
    }

    private func schedule(id: String, at date: Date, title: String, body: String, level: UNNotificationInterruptionLevel = .active) {
        let content = UNMutableNotificationContent()
        let hide = AppLock.shared.prefs.hideNotificationContent
        content.title = hide ? "TakoLogs" : title
        content.body = hide ? TL("Nouveau rappel.", "New reminder.") : body
        content.sound = .default
        content.interruptionLevel = level
        let interval = max(1, date.timeIntervalSinceNow)
        let req = UNNotificationRequest(identifier: id, content: content,
                                        trigger: UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false))
        center.add(req)
    }

    /// Recalcule toutes les notifications à partir du journal (idempotent : remplace les "tako-plan-*").
    func reschedule(journal: JournalStore, catalog: Catalog) async {
        guard enabled, authorized else { return }
        let pending = await center.pendingNotificationRequests()
        let old = pending.map(\.identifier).filter { $0.hasPrefix("tako-plan-") }
        center.removePendingNotificationRequests(withIdentifiers: old)

        let now = Date()
        let timeFmt: (Date) -> String = { L10n.shared.timeString($0) }

        // Phase par prise (montée / pic / descente), pour les prises des 24 dernières heures.
        let recent = Array(journal.recentIngestions(since: now.addingTimeInterval(-24 * 3600)))
        for ing in recent {
            let p = catalog.find(name: ing.substanceName)?.curve ?? .fallback
            let t0 = ing.ingestionTime
            let phases: [(NotifyKind, Double, String, String)] = [
                (.onset, p.onset, "notify.onset", "notify.onsetBody"),
                (.peak, p.peakStart, "notify.peak", "notify.peakBody"),
                (.offset, p.peakEnd, "notify.offset", "notify.offsetBody"),
            ]
            for (kind, minutes, titleKey, bodyKey) in phases where isOn(kind) {
                let at = t0.addingTimeInterval(minutes * 60)
                if at > now.addingTimeInterval(2) {
                    schedule(id: "tako-plan-\(kind.rawValue)-\(ing.id)", at: at,
                             title: T(titleKey, ["name": ing.substanceName]),
                             body: T(bodyKey, ["time": timeFmt(at)]))
                }
            }
        }

        guard let live = journal.liveSession(now: now, catalog: catalog) else { return }
        let ings = live.experience.sortedIngestions
        let eid = live.experience.id
        let lastIngestion = ings.map(\.ingestionTime).max() ?? now
        let sessionEnd = live.end

        // Seuils de prises 3 / 6 / 9 / 12 (immédiat, une seule fois).
        if isOn(.care) {
            for n in [3, 6, 9, 12] where ings.count >= n {
                let id = "care-\(eid)-\(n)"
                if !fired.contains(id) {
                    fired.insert(id)
                    inform(id: id, title: T("notify.care\(n)"), body: T("notify.care\(n)Body"), kind: n == 12 ? "sos" : "care")
                }
            }
        }
        // Hydratation toutes les heures après la dernière prise.
        if isOn(.hydrate), sessionEnd > now {
            var t = lastIngestion.addingTimeInterval(3600)
            var k = 1
            while t <= sessionEnd && t < now.addingTimeInterval(12 * 3600) {
                if t > now.addingTimeInterval(2) {
                    schedule(id: "tako-plan-hydrate-\(eid)-\(k)", at: t, title: T("notify.hydrate"), body: T("notify.hydrateBody"), level: .active)
                }
                t = t.addingTimeInterval(3600); k += 1
            }
        }
        // Inactivité : 3 h après la dernière prise.
        if isOn(.idle) {
            let at = lastIngestion.addingTimeInterval(3 * 3600)
            if at > now.addingTimeInterval(2), at < sessionEnd.addingTimeInterval(60) {
                schedule(id: "tako-plan-idle-\(eid)", at: at, title: T("notify.idle"), body: T("notify.idleBody"), level: .active)
            }
        }
        // Lot 06 : rappel de note toutes les N minutes pendant la session (réglable, désactivé par défaut).
        if isOn(.notes), sessionEnd > now {
            let every = max(15, UserDefaults.standard.integer(forKey: "takologs-notes-every").nonZero ?? 60)
            var t = (ings.map(\.ingestionTime).min() ?? now).addingTimeInterval(Double(every) * 60)
            var k = 1
            while t <= sessionEnd && k <= 24 {
                if t > now.addingTimeInterval(2) {
                    schedule(id: "tako-plan-notes-\(eid)-\(k)", at: t, title: TL("📝 Une note sur ta session ?", "📝 A note on your session?"),
                             body: TL("Ressenti, effets, environnement : quelques mots suffisent.", "Feelings, effects, setting: a few words are enough."), level: .passive)
                }
                t = t.addingTimeInterval(Double(every) * 60); k += 1
            }
        }
        // Lot 06 : « Faire un point » au début du pic estimé de la dernière prise.
        if isOn(.checkin), let last = ings.max(by: { $0.ingestionTime < $1.ingestionTime }) {
            let peak = (catalog.find(name: last.substanceName)?.curve.peakStart ?? 60) * 60
            let at = last.ingestionTime.addingTimeInterval(peak)
            if at > now.addingTimeInterval(2) {
                schedule(id: "tako-plan-checkin-\(eid)-\(last.id)", at: at, title: TL("🫶 Faire un point ?", "🫶 Check in?"),
                         body: TL("Comment tu te sens ? Ouvre la session et touche « Faire un point ».", "How do you feel? Open the session and tap “Check in”."))
            }
        }
        // Ne pas conduire à la fin, repos 1 h plus tard.
        if isOn(.drive), sessionEnd > now.addingTimeInterval(2) {
            schedule(id: "tako-plan-drive-\(eid)", at: sessionEnd, title: T("notify.drive"), body: T("notify.driveBody"))
        }
        if isOn(.rest), sessionEnd.addingTimeInterval(3600) > now.addingTimeInterval(2) {
            schedule(id: "tako-plan-rest-\(eid)", at: sessionEnd.addingTimeInterval(3600), title: T("notify.rest"), body: T("notify.restBody"), level: .active)
        }
        // Trip-sitter : psychédélique / dissociatif au moment de la montée.
        if isOn(.sitter), let first = ings.first(where: { ["psychedelic", "dissociative"].contains(catalog.find(name: $0.substanceName)?.category ?? "") }) {
            let onset = (catalog.find(name: first.substanceName)?.curve.onset ?? 30) * 60
            let at = max(first.ingestionTime.addingTimeInterval(onset), now.addingTimeInterval(2))
            if first.ingestionTime.addingTimeInterval(onset) > now.addingTimeInterval(-600) {
                schedule(id: "tako-plan-sitter-\(eid)", at: at, title: T("notify.sitter"), body: T("notify.sitterBody"))
            }
        }
        // Redose trop tôt : deux prises de la même substance avant le début du pic.
        if isOn(.redose) {
            let groups = Dictionary(grouping: ings, by: { $0.substanceName.lowercased() })
            for (key, list) in groups where list.count >= 2 {
                let s = list.sorted { $0.ingestionTime < $1.ingestionTime }
                let last = s[s.count - 1], prev = s[s.count - 2]
                let peak = (catalog.find(name: last.substanceName)?.curve.peakStart ?? 60) * 60
                if last.ingestionTime.timeIntervalSince(prev.ingestionTime) <= peak {
                    let id = "redose-\(eid)-\(key)-\(s.count)"
                    if !fired.contains(id) {
                        fired.insert(id)
                        inform(id: id, title: T("notify.redose", ["name": last.substanceName]), body: T("notify.redoseBody", ["name": last.substanceName]), kind: "care")
                    }
                }
            }
        }
        // Mélange dangereux.
        if isOn(.mix) {
            let danger = catalog.interactions(among: ings.map(\.substanceName)).filter { $0.i.level == .dangerous }
            if !danger.isEmpty {
                let id = "mix-\(eid)-" + danger.map { $0.a + $0.b }.joined()
                if !fired.contains(id) {
                    fired.insert(id)
                    let pair = danger.map { "\($0.a) + \($0.b)" }.joined(separator: ", ")
                    inform(id: id, title: T("notify.mix"), body: T("notify.mixBody", ["pair": pair]), kind: "mix")
                }
            }
        }
        // Alertes labo récentes sur une substance prise.
        if isOn(.lab) {
            for ing in ings {
                if let alert = ContentStore.shared.recentAlert(for: ing.substanceName) {
                    let id = "lab-\(eid)-\(ing.substanceName)"
                    if !fired.contains(id) {
                        fired.insert(id)
                        inform(id: id, title: T("notify.lab", ["name": ing.substanceName]),
                               body: T("notify.labBody", ["detail": alert.summary]), kind: "lab")
                    }
                }
            }
        }
    }

    /// Notification immédiate + entrée dans la boîte de réception.
    private func inform(id: String, title: String, body: String, kind: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        content.interruptionLevel = .active
        center.add(UNNotificationRequest(identifier: "tako-now-\(id)", content: content,
                                         trigger: UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)))
        inbox?.add(InboxItem(id: id, title: title, body: body, date: Date(), kind: kind, read: false))
    }

    /// Copie les notifications déjà délivrées dans la boîte de réception (à appeler au retour au premier plan).
    func syncDelivered() async {
        let delivered = await center.deliveredNotifications()
        for n in delivered {
            inbox?.add(InboxItem(id: n.request.identifier, title: n.request.content.title, body: n.request.content.body,
                                 date: n.date, kind: "phase", read: false))
        }
    }

    // Les réponses aux notifications sont traitées par TakoNotificationDelegate (NotificationRouter.swift).
}


private extension Int {
    /// nil si 0 (valeur absente des préférences).
    var nonZero: Int? { self == 0 ? nil : self }
}
