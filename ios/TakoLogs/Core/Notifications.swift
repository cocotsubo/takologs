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
    /// 51.4 : BPM élevés, mise à jour, stories récap, analyse de produits, musique.
    case heart, update, story, testing, music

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
        case .heart: return "notify.prefHeart"
        case .update: return "notify.prefUpdate"
        case .story: return "notify.prefStory"
        case .testing: return "notify.prefTesting"
        case .music: return "notify.prefMusic"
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

    // MARK: Notifications urgentes (51.2.1)

    /// Alertes de sécurité qui doivent passer les modes Concentration quand l'option est activée.
    static let urgentKinds = ["mix", "lab", "redose", "sitter", "drive", "heart"]

    static func upgraded(_ level: UNNotificationInterruptionLevel, id: String) -> UNNotificationInterruptionLevel {
        guard AppSettings.shared.v.urgentNotifications, level != .passive else { return level }
        let parts = id.split(separator: "-").map(String.init)
        return urgentKinds.contains(where: { parts.contains($0) || id == $0 }) ? .timeSensitive : level
    }

    /// Active les notifications urgentes (demande l'autorisation si besoin).
    func enableUrgent() async {
        if !authorized { await enable() }
        AppSettings.shared.v.urgentNotifications = authorized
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
        content.interruptionLevel = Self.upgraded(level, id: id)
        let parts = id.split(separator: "-")
        if parts.count > 2 { content.userInfo = ["kind": String(parts[2])] }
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
            let p = ing.curveParams(catalog.find(name: ing.substanceName))
            let t0 = ing.ingestionTime
            let phases: [(NotifyKind, Double, String, String)] = [
                (.onset, p.onset, "notify.onset", "notify.onsetBody"),
                (.peak, p.peakStart, "notify.peak", "notify.peakBody"),
                (.offset, p.peakEnd, "notify.offset", "notify.offsetBody"),
            ]
            let args = ["name": ing.substanceName, "dename": Self.deDu(ing.substanceName)]
            for (kind, minutes, titleKey, bodyKey) in phases where isOn(kind) {
                // La montée est annoncée comme « imminente » : quelques minutes avant.
                let lead: Double = kind == .onset ? min(5, minutes / 3) : 0
                let at = t0.addingTimeInterval((minutes - lead) * 60)
                if at > now.addingTimeInterval(2) {
                    schedule(id: "tako-plan-\(kind.rawValue)-\(ing.id)", at: at,
                             title: T(titleKey, args),
                             body: T(bodyKey, args.merging(["time": timeFmt(at)]) { a, _ in a }))
                }
            }
        }

        checkUpdate()
        scheduleWeeklyStory()
        guard let live = journal.liveSession(now: now, catalog: catalog) else { stopHeartWatch(); return }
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
            let peak = last.curveParams(catalog.find(name: last.substanceName)).peakStart * 60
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
            let onset = first.curveParams(catalog.find(name: first.substanceName)).onset * 60
            let at = max(first.ingestionTime.addingTimeInterval(onset), now.addingTimeInterval(2))
            if first.ingestionTime.addingTimeInterval(onset) > now.addingTimeInterval(-600) {
                schedule(id: "tako-plan-sitter-\(eid)", at: at, title: T("notify.sitter"), body: T("notify.sitterBody"))
            }
        }
        // Redose avant la fin des effets de la prise précédente (même substance).
        if isOn(.redose) {
            let groups = Dictionary(grouping: ings, by: { $0.substanceName.lowercased() })
            for (key, list) in groups where list.count >= 2 {
                let s = list.sorted { $0.ingestionTime < $1.ingestionTime }
                let last = s[s.count - 1], prev = s[s.count - 2]
                let total = prev.curveParams(catalog.find(name: prev.substanceName)).total * 60
                let sameVape = last.vapeTag != nil && last.vapeTag == prev.vapeTag
                if !sameVape, last.ingestionTime.timeIntervalSince(prev.ingestionTime) < total {
                    let id = "redose-\(eid)-\(key)-\(s.count)"
                    if !fired.contains(id) {
                        fired.insert(id)
                        inform(id: id, title: T("notify.redose", ["name": last.substanceName]), body: T("notify.redoseBody", ["name": last.substanceName]), kind: "redose")
                    }
                }
            }
        }
        // 51.4 : story récap le lendemain matin de la session.
        if isOn(.story) {
            let at = Self.nextMorning(after: sessionEnd.addingTimeInterval(3600))
            schedule(id: "tako-plan-story-\(eid)", at: at, title: T("notify.story"), body: T("notify.storyBody"), level: .passive)
        }
        // 51.4 : proposer d'enregistrer une musique 20 min après le début, si aucune n'est enregistrée.
        if isOn(.music), live.experience.tracks.isEmpty, let first = ings.first?.ingestionTime {
            let at = first.addingTimeInterval(20 * 60)
            if at > now.addingTimeInterval(2), at < sessionEnd {
                schedule(id: "tako-plan-music-\(eid)", at: at, title: T("notify.music"), body: T("notify.musicBody"), level: .passive)
            }
        }
        // 51.4 : proposer une analyse du produit (une fois par substance et par semaine).
        if isOn(.testing) {
            let week = Calendar.current.component(.weekOfYear, from: now)
            let testable: Set<String> = ["stimulant", "empathogen", "psychedelic", "opioid", "dissociative"]
            for ing in ings where testable.contains(catalog.find(name: ing.substanceName)?.category ?? "")
                && now.timeIntervalSince(ing.ingestionTime) < 6 * 3600 {
                let id = "testing-\(ing.substanceName.lowercased())-\(week)"
                if !fired.contains(id) {
                    fired.insert(id)
                    inform(id: id, title: T("notify.testing"), body: T("notify.testingBody", ["name": ing.substanceName, "dename": Self.deDu(ing.substanceName)]), kind: "testing")
                }
            }
        }
        // 51.4 : surveillance de la fréquence cardiaque pendant la session.
        if isOn(.heart) { startHeartWatch(until: sessionEnd.addingTimeInterval(2 * 3600), eid: eid) } else { stopHeartWatch() }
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

    // MARK: 51.4 — BPM, mise à jour, stories

    /// Seuil d'alerte de fréquence cardiaque (BPM au repos sous produit).
    static var heartThreshold: Int {
        let v = UserDefaults.standard.integer(forKey: "takologs-heart-threshold")
        return v == 0 ? 120 : v
    }
    private var heartTask: Task<Void, Never>?

    /// Toutes les 2 min tant que la session est en cours : lit la dernière FC de l'Apple Watch (via Santé).
    private func startHeartWatch(until end: Date, eid: String) {
        guard heartTask == nil else { return }
        heartTask = Task { [weak self] in
            while !Task.isCancelled, Date() < end {
                await self?.checkHeart(eid: eid)
                try? await Task.sleep(nanoseconds: 120 * 1_000_000_000)
            }
            await MainActor.run { self?.heartTask = nil }
        }
    }
    private func stopHeartWatch() { heartTask?.cancel(); heartTask = nil }

    func checkHeart(eid: String) async {
        guard enabled, authorized, isOn(.heart) else { return }
        let pts = await HealthService.shared.heartRate(from: Date().addingTimeInterval(-600), to: Date())
        // Deux tranches de 5 min au-dessus du seuil, ou une seule nettement au-dessus.
        let last = pts.suffix(2).map(\.bpm)
        guard let bpm = last.last else { return }
        let high = (last.count == 2 && last.allSatisfy { $0 >= Self.heartThreshold }) || bpm >= Self.heartThreshold + 20
        guard high else { return }
        let id = "heart-\(eid)-\(Int(Date().timeIntervalSince1970 / 1800))"   // au plus une alerte par demi-heure
        guard !fired.contains(id) else { return }
        fired.insert(id)
        inform(id: id, title: T("notify.heart", ["bpm": "\(bpm)"]), body: T("notify.heartBody", ["bpm": "\(bpm)"]), kind: "heart")
    }

    /// Notification « mise à jour arrivée » au premier lancement d'une nouvelle version.
    private func checkUpdate() {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
        let key = "takologs-notified-version"
        let old = UserDefaults.standard.string(forKey: key)
        UserDefaults.standard.set(v, forKey: key)
        // Utilisateur existant qui passe pour la première fois par ce code : c'est aussi une mise à jour.
        let previous = old ?? (UserDefaults.standard.bool(forKey: "takologs-notify-test-sent") ? "" : nil)
        guard let previous, previous != v, isOn(.update) else { return }
        inform(id: "update-\(v)", title: T("notify.update"), body: T("notify.updateBody", ["version": v]), kind: "update")
    }

    /// Récap hebdomadaire des stories : chaque dimanche à 18 h 40.
    private func scheduleWeeklyStory() {
        guard isOn(.story) else {
            center.removePendingNotificationRequests(withIdentifiers: ["tako-story-weekly"]); return
        }
        let content = UNMutableNotificationContent()
        let hide = AppLock.shared.prefs.hideNotificationContent
        content.title = hide ? "TakoLogs" : T("notify.storyWeekly")
        content.body = hide ? TL("Nouveau rappel.", "New reminder.") : T("notify.storyWeeklyBody")
        content.sound = .default
        content.interruptionLevel = .passive
        content.userInfo = ["kind": "story"]
        var dc = DateComponents(); dc.weekday = 1; dc.hour = 18; dc.minute = 40
        center.add(UNNotificationRequest(identifier: "tako-story-weekly", content: content,
                                         trigger: UNCalendarNotificationTrigger(dateMatching: dc, repeats: true)))
    }

    static func nextMorning(after d: Date) -> Date {
        let cal = Calendar.current
        var c = cal.dateComponents([.year, .month, .day], from: d); c.hour = 11; c.minute = 0
        let t = cal.date(from: c) ?? d
        return t > d ? t : cal.date(byAdding: .day, value: 1, to: t) ?? d
    }

    /// Article contracté français : « du THC », « de la MDMA », « de l’alcool ». En anglais : le nom seul.
    static func deDu(_ name: String) -> String {
        guard L10n.shared.lang == .fr else { return name }
        let n = name.trimmingCharacters(in: .whitespaces)
        let low = n.lowercased().folding(options: .diacriticInsensitive, locale: nil)
        let word = low.split(whereSeparator: { $0 == " " || $0 == "(" }).first.map(String.init) ?? low
        if let c = word.first, "aeiouyh".contains(c) { return "de l’" + n }
        let feminine = ["mdma", "mda", "mmc", "mdpv", "dmt", "weed", "beuh", "methadone", "mephedrone", "ayahuasca",
                        "salvia", "psilo", "kratom-", "pregabaline", "vape", "chicha", "cigarette", "biere", "vodka", "tequila"]
        let masculine = ["seresta", "xanax", "valium", "lexomil", "tramadol", "lsd", "ghb", "gbl", "thc", "cbd", "cannabis",
                         "tabac", "kratom", "2c-b", "poppers", "protoxyde", "joint", "vin", "rhum", "whisky", "gin", "champagne"]
        if masculine.contains(where: { word.hasPrefix($0) }) { return "du " + n }
        if feminine.contains(where: { word.contains($0) }) || word.hasSuffix("ine") || word.hasSuffix("one") { return "de la " + n }
        return "du " + n
    }

    /// Notification immédiate + entrée dans la boîte de réception.
    private func inform(id: String, title: String, body: String, kind: String) {
        let content = UNMutableNotificationContent()
        let hide = AppLock.shared.prefs.hideNotificationContent
        content.title = hide ? "TakoLogs" : title
        content.body = hide ? TL("Nouveau rappel.", "New reminder.") : body
        content.sound = .default
        content.interruptionLevel = Self.upgraded(.active, id: kind)
        content.userInfo = ["kind": kind]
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
