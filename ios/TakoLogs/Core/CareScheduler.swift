import Foundation
import UserNotifications

/// Préférences des notifications de suivi.
struct CarePrefs: Codable, Equatable {
    var followUp = true          // « Comment ça va ? » le lendemain d'une session
    var dailyTip = false         // astuce du jour
    var tipHour = 11
    var weeklyRecap = true       // bilan du dimanche
    var cravingSupport = false   // accompagnement craving en soirée
    var cravingHour = 20
    var toleranceBack = true     // « ta tolérance est revenue »
    var pharmacyReminders = true // rappels du pilulier
}

/// Notifications de suivi, d'astuces et du pilulier (préfixe « care- », indépendantes des notifications de phase).
@MainActor
enum CareScheduler {
    static let pharmacyCategory: UNNotificationCategory = UNNotificationCategory(
        identifier: "TAKO_PHARMA",
        actions: [UNNotificationAction(identifier: "take", title: "✓ Pris", options: []),
                  UNNotificationAction(identifier: "snooze", title: "Dans 15 min", options: [])],
        intentIdentifiers: [])
    static let checkinCategory: UNNotificationCategory = UNNotificationCategory(
        identifier: "TAKO_CHECKIN",
        actions: [UNNotificationAction(identifier: "good", title: "😊 Ça va", options: []),
                  UNNotificationAction(identifier: "bad", title: "😕 Pas top", options: [.foreground])],
        intentIdentifiers: [])

    private static let center = UNUserNotificationCenter.current()
    private static let prefsKey = "takologs-care-prefs-v1"

    static var prefs: CarePrefs {
        get {
            guard let d = UserDefaults.standard.data(forKey: prefsKey), let p = try? JSONDecoder().decode(CarePrefs.self, from: d) else { return CarePrefs() }
            return p
        }
        set { if let d = try? JSONEncoder().encode(newValue) { UserDefaults.standard.set(d, forKey: prefsKey) } }
    }

    /// Demande à ouvrir la page Astuces (après « Pas top »).
    static var openTipsRequested = false

    private static func add(_ id: String, title: String, body: String, trigger: UNNotificationTrigger, category: String? = nil, info: [String: String] = [:]) {
        let c = UNMutableNotificationContent()
        let hide = AppLock.shared.prefs.hideNotificationContent
        c.title = hide ? "TakoLogs" : title
        c.body = hide ? TL("Nouveau rappel.", "New reminder.") : body
        c.sound = .default
        if let category { c.categoryIdentifier = category }
        c.userInfo = info
        center.add(UNNotificationRequest(identifier: id, content: c, trigger: trigger))
    }

    private static func at(_ date: Date) -> UNNotificationTrigger {
        UNTimeIntervalNotificationTrigger(timeInterval: max(2, date.timeIntervalSinceNow), repeats: false)
    }

    private static func clamp(_ d: Date) -> Date {
        let cal = Calendar.current
        let h = cal.component(.hour, from: d)
        if h < 10 { return cal.date(bySettingHour: 10, minute: 0, second: 0, of: d) ?? d }
        if h >= 22 { return cal.date(bySettingHour: 10, minute: 0, second: 0, of: cal.date(byAdding: .day, value: 1, to: d) ?? d) ?? d }
        return d
    }

    // MARK: Suivi, astuces, bilan, tolérance

    static func reschedule(journal: JournalStore, catalog: Catalog) async {
        let pending = await center.pendingNotificationRequests()
        center.removePendingNotificationRequests(withIdentifiers: pending.map(\.identifier).filter { $0.hasPrefix("care-") && !$0.hasPrefix("care-pharma-") })
        let p = prefs
        let now = Date()
        let name = ProfileStore.shared.name
        let cal = Calendar.current

        if p.followUp, let last = journal.experiences.first, let lastIng = last.sortedIngestions.last {
            let total = lastIng.curveParams(catalog.find(name: lastIng.substanceName)).total
            let end = lastIng.ingestionTime.addingTimeInterval(total * 60)
            let when = clamp(end.addingTimeInterval(12 * 3600))
            if when > now && now.timeIntervalSince(lastIng.ingestionTime) < 48 * 3600 {
                add("care-followup-\(last.id)",
                    title: name.isEmpty ? TL("Comment ça va ?", "How are you?") : TL("Comment ça va, \(name) ?", "How are you, \(name)?"),
                    body: TL("Ta session « \(last.title) » est terminée. Mange, bois, repose-toi. Tu veux noter comment tu te sens ?",
                             "Your session “\(last.title)” is over. Eat, drink, rest. Want to note how you feel?"),
                    trigger: at(when), category: "TAKO_CHECKIN", info: ["kind": "checkin", "exp": last.id])
            }
        }

        if p.dailyTip {
            for i in 0..<5 {
                guard let day = cal.date(byAdding: .day, value: i, to: now),
                      let d = cal.date(bySettingHour: p.tipHour, minute: 0, second: 0, of: day), d > now else { continue }
                let tip = Tips.ofTheDay(d)
                add("care-tip-\(i)", title: "\(tip.emoji) \(tip.title)", body: tip.body, trigger: at(d), info: ["kind": "tip"])
            }
        }

        if p.cravingSupport {
            for i in 0..<5 {
                guard let day = cal.date(byAdding: .day, value: i, to: now),
                      let d = cal.date(bySettingHour: p.cravingHour, minute: 30, second: 0, of: day), d > now else { continue }
                let tip = Tips.ofTheDay(d, kind: .craving)
                add("care-craving-\(i)", title: TL("Une envie ce soir ?", "A craving tonight?"),
                    body: "\(tip.emoji) \(tip.title) — \(tip.body)", trigger: at(d), category: "TAKO_CHECKIN", info: ["kind": "craving"])
            }
        }

        if p.weeklyRecap {
            var comps = DateComponents()
            comps.weekday = 1; comps.hour = 19; comps.minute = 0
            if let next = cal.nextDate(after: now, matching: comps, matchingPolicy: .nextTime) {
                let week = journal.recentIngestions(since: next.addingTimeInterval(-7 * 86400))
                let days = Set(week.map { ISO.day($0.ingestionTime) }).count
                add("care-weekly", title: TL("Ton bilan de la semaine", "Your weekly recap"),
                    body: week.isEmpty ? TL("Aucune prise notée cette semaine.", "No doses logged this week.")
                                       : TL("\(week.count) prises sur \(days) jours. Ouvre TakoLogs pour le détail.", "\(week.count) doses over \(days) days. Open TakoLogs for details."),
                    trigger: at(next), info: ["kind": "weekly"])
            }
        }

        if p.toleranceBack {
            for t in journal.db.tolerance.prefix(20) {
                guard let last = ISO.dayDate(t.lastTakenDate),
                      let back = cal.date(byAdding: .day, value: t.resetDays, to: last),
                      let d = cal.date(bySettingHour: 11, minute: 0, second: 0, of: back), d > now else { continue }
                add("care-tol-\(t.id)", title: TL("Tolérance revenue : \(t.substanceName)", "Tolerance back: \(t.substanceName)"),
                    body: TL("Si tu en reprends, repars sur une dose légère : ton corps n’y est plus habitué.", "If you use again, start with a light dose: your body is no longer used to it."),
                    trigger: at(d), info: ["kind": "tolerance"])
            }
        }
    }

    // MARK: Pilulier

    static func reschedulePharmacy() {
        Task {
            let pending = await center.pendingNotificationRequests()
            center.removePendingNotificationRequests(withIdentifiers: pending.map(\.identifier).filter { $0.hasPrefix("care-pharma-") })
            guard prefs.pharmacyReminders else { return }
            scheduleStockReminders(items: PharmacyStore.shared.items)
            var count = 0
            for item in PharmacyStore.shared.items where item.active {
                for t in item.times {
                    let parts = t.split(separator: ":").compactMap { Int($0) }
                    guard parts.count == 2 else { continue }
                    let days = item.weekdays.isEmpty ? [0] : item.weekdays
                    for wd in days where count < 40 {
                        var comps = DateComponents()
                        comps.hour = parts[0]; comps.minute = parts[1]
                        if wd > 0 { comps.weekday = wd }
                        add("care-pharma-\(item.id)-\(t)-\(wd)",
                            title: "\(item.emoji) \(item.name)",
                            body: TL("C’est l’heure : \(item.doseText). Stock : \(fmtNumber(item.stock)).", "Time for \(item.doseText). Stock: \(fmtNumber(item.stock))."),
                            trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: true),
                            category: "TAKO_PHARMA", info: ["kind": "pharma", "item": item.id])
                        count += 1
                    }
                }
            }
        }
    }

    /// 51.4 : rappels de rupture de stock. Projette la date où le stock passera sous le seuil puis à zéro
    /// (au rythme du pilulier), et relance chaque matin tant que le stock est bas ou vide.
    static func scheduleStockReminders(items: [PharmacyItem], now: Date = Date()) {
        let cal = Calendar.current
        func morning(_ d: Date) -> Date {
            let t = cal.date(bySettingHour: 10, minute: 0, second: 0, of: d) ?? d
            return t > now.addingTimeInterval(60) ? t : (cal.date(byAdding: .day, value: 1, to: t) ?? t)
        }
        for item in items where item.active {
            let left = fmtNumber(item.stock)
            if item.stock <= 0 {
                for k in 0..<3 {
                    let d = morning(cal.date(byAdding: .day, value: k, to: now) ?? now)
                    add("care-pharma-out-\(item.id)-\(k)", title: TL("🚨 Rupture de stock : \(item.name)", "🚨 Out of stock: \(item.name)"),
                        body: TL("Tu n’as plus de \(item.name). Passe à la pharmacie ou demande une ordonnance à ton médecin, n’arrête pas un traitement brutalement sans avis médical.",
                                 "You’re out of \(item.name). Visit a pharmacy or ask your doctor for a prescription; don’t stop a treatment abruptly without medical advice."),
                        trigger: at(d), info: ["kind": "low", "item": item.id])
                }
                continue
            }
            if item.isLow {
                for k in 0..<3 {
                    let d = morning(cal.date(byAdding: .day, value: k, to: now) ?? now)
                    let days = item.daysLeft.map { TL(" (environ \($0) j)", " (about \($0) d)") } ?? ""
                    add("care-pharma-low-\(item.id)-\(k)", title: TL("💊 Stock bas : \(item.name)", "💊 Low stock: \(item.name)"),
                        body: TL("Il te reste \(left) \(item.form)(s)\(days). Pense à renouveler avant la rupture.",
                                 "\(left) \(item.form)(s) left\(days). Refill before you run out."),
                        trigger: at(d), info: ["kind": "low", "item": item.id])
                }
                if let n = item.daysLeft, n >= 1 {
                    let out = morning(cal.date(byAdding: .day, value: n, to: now) ?? now)
                    add("care-pharma-out-\(item.id)-0", title: TL("🚨 Rupture de stock : \(item.name)", "🚨 Out of stock: \(item.name)"),
                        body: TL("D’après ton pilulier, ton stock de \(item.name) est épuisé aujourd’hui.", "Based on your schedule, your \(item.name) runs out today."),
                        trigger: at(out), info: ["kind": "low", "item": item.id])
                }
                continue
            }
            // Stock encore suffisant : on prévient le jour où il passera sous le seuil.
            let perDay = item.perTake * Double(item.times.count) * (item.weekdays.isEmpty ? 1 : Double(item.weekdays.count) / 7)
            guard perDay > 0 else { continue }
            let daysToLow = Int(((item.stock - item.lowThreshold) / perDay).rounded(.down))
            guard daysToLow >= 0, daysToLow < 60, let day = cal.date(byAdding: .day, value: daysToLow, to: now) else { continue }
            let remaining = max(0, Int((item.lowThreshold / perDay).rounded(.down)))
            add("care-pharma-low-\(item.id)-0", title: TL("💊 Bientôt en rupture : \(item.name)", "💊 Running low soon: \(item.name)"),
                body: TL("Il ne te restera qu’environ \(remaining) jour(s) de traitement. Pense à renouveler ton stock.",
                         "Only about \(remaining) day(s) of treatment left. Remember to refill."),
                trigger: at(morning(day)), info: ["kind": "low", "item": item.id])
        }
    }

    static func notifyLowStock(_ item: PharmacyItem) {
        add("care-low-\(item.id)-\(Int(Date().timeIntervalSince1970))",
            title: TL("Stock bas : \(item.name)", "Low stock: \(item.name)"),
            body: TL("Il reste \(fmtNumber(item.stock)) \(item.form)(s). Pense à renouveler.", "\(fmtNumber(item.stock)) \(item.form)(s) left. Time to refill."),
            trigger: at(Date().addingTimeInterval(2)), info: ["kind": "low"])
    }

    // MARK: Actions

    static func handle(action: String, info: [AnyHashable: Any]) {
        let kind = info["kind"] as? String
        switch (kind, action) {
        case ("pharma", "take"):
            if let id = info["item"] as? String { PharmacyStore.shared.take(id) }
        case ("pharma", "snooze"):
            if let id = info["item"] as? String, let item = PharmacyStore.shared.items.first(where: { $0.id == id }) {
                add("care-snooze-\(id)-\(Int(Date().timeIntervalSince1970))", title: "\(item.emoji) \(item.name)",
                    body: TL("Rappel : \(item.doseText).", "Reminder: \(item.doseText)."),
                    trigger: at(Date().addingTimeInterval(15 * 60)), category: "TAKO_PHARMA", info: ["kind": "pharma", "item": id])
            }
        case (_, "bad"):
            // Passe par le lien en attente : fonctionne aussi quand l'app est lancée à froid.
            if let url = URL(string: "takologs://tips") { TakoIntentBridge.open(url) }
        default:
            break
        }
    }
}

extension Notification.Name {
    static let takoOpenTips = Notification.Name("takologs-open-tips")
}
