import Foundation
import SwiftUI
import UserNotifications

/// Un médicament de « Ma pharmacie » (pilulier + stock).
struct PharmacyItem: Codable, Identifiable, Hashable {
    var id: String = UUID().uuidString
    var name: String
    var emoji: String = "💊"
    var slug: String?
    var form: String = "comprimé"
    var strength: Double?          // mg par unité
    var strengthUnit: String = "mg"
    var stock: Double = 0          // unités restantes
    var perTake: Double = 1        // unités par prise
    var boxSize: Double = 30       // unités ajoutées par boîte scannée
    var lowThreshold: Double = 7
    var times: [String] = []       // "08:00"
    var weekdays: [Int] = []       // 1 = dimanche … 7 = samedi ; vide = tous les jours
    var barcodes: [String] = []
    var logToJournal = false
    var active = true
    var expiry: Date?
    var notes: String = ""
    var color: String?

    static let forms = ["comprimé", "gélule", "goutte", "ml", "sachet", "patch", "bouffée", "injection"]

    var isLow: Bool { stock <= lowThreshold }
    /// Jours restants au rythme actuel.
    var daysLeft: Int? {
        let perDay = perTake * Double(max(times.count, 0)) * (weekdays.isEmpty ? 1 : Double(weekdays.count) / 7)
        guard perDay > 0 else { return nil }
        return Int((stock / perDay).rounded(.down))
    }
    var doseText: String {
        let s = strength.map { " · \(fmtNumber($0 * perTake)) \(strengthUnit)" } ?? ""
        return "\(fmtNumber(perTake)) \(form)\(perTake > 1 ? "s" : "")\(s)"
    }
}

struct PharmacyTake: Codable, Identifiable, Hashable {
    var id: String = UUID().uuidString
    var itemId: String
    var date: Date
    var quantity: Double
}

@MainActor
final class PharmacyStore: ObservableObject {
    static let shared = PharmacyStore()

    @Published var items: [PharmacyItem] = [] { didSet { save() } }
    @Published private(set) var history: [PharmacyTake] = []
    /// Quand le journal est branché (au lancement), on y ajoute les prises faites entre-temps
    /// depuis l'écran verrouillé alors que l'app était fermée (lot 01).
    weak var journal: JournalStore? { didSet { flushPendingJournal() } }
    private let pendingKey = "takologs-pharmacy-pending-journal"

    private var url: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("pharmacy.json")
    }

    private struct File: Codable { var items: [PharmacyItem]; var history: [PharmacyTake] }

    init() {
        if let d = try? Data(contentsOf: url), let f = try? JSONDecoder().decode(File.self, from: d) {
            items = f.items
            history = f.history
        }
    }

    private func save() {
        let f = File(items: items, history: Array(history.suffix(2000)))
        if let d = try? JSONEncoder().encode(f) { try? d.write(to: url, options: .atomic) }
    }

    func upsert(_ item: PharmacyItem) {
        if let i = items.firstIndex(where: { $0.id == item.id }) { items[i] = item } else { items.insert(item, at: 0) }
        CareScheduler.reschedulePharmacy()
    }

    func delete(_ id: String) {
        items.removeAll { $0.id == id }
        CareScheduler.reschedulePharmacy()
    }

    func item(barcode: String) -> PharmacyItem? { items.first { $0.barcodes.contains(barcode) } }

    func addBox(_ id: String, count: Double = 1) {
        guard let i = items.firstIndex(where: { $0.id == id }) else { return }
        items[i].stock += items[i].boxSize * count
        Haptics.success()
    }

    /// Note une prise : décrémente le stock, l'ajoute éventuellement au journal, alerte si stock bas.
    func take(_ id: String, at date: Date = Date()) {
        guard let i = items.firstIndex(where: { $0.id == id }) else { return }
        var it = items[i]
        it.stock = max(0, it.stock - it.perTake)
        items[i] = it
        history.append(PharmacyTake(itemId: id, date: date, quantity: it.perTake))
        save()
        if it.logToJournal {
            let ing = Ingestion(substanceName: it.name, slug: it.slug, route: "Orale", dose: it.strength.map { $0 * it.perTake },
                                doseUnit: it.strengthUnit, color: it.color, ingestionTime: date, notes: TL("Depuis Ma pharmacie", "From My pharmacy"))
            if let journal { journal.add(ing, to: journal.recentExperience(now: date)?.id) }
            else { queueForJournal(ing) }   // app lancée en arrière-plan : le journal n'est pas encore chargé
        }
        if it.isLow { CareScheduler.notifyLowStock(it) }
        Haptics.success()
    }

    private func queueForJournal(_ ing: Ingestion) {
        var list = (UserDefaults.standard.data(forKey: pendingKey)).flatMap { try? JSONDecoder().decode([Ingestion].self, from: $0) } ?? []
        list.append(ing)
        if let d = try? JSONEncoder().encode(list) { UserDefaults.standard.set(d, forKey: pendingKey) }
    }

    private func flushPendingJournal() {
        guard let journal, let d = UserDefaults.standard.data(forKey: pendingKey),
              let list = try? JSONDecoder().decode([Ingestion].self, from: d), !list.isEmpty else { return }
        UserDefaults.standard.removeObject(forKey: pendingKey)
        for ing in list { journal.add(ing, to: journal.recentExperience(now: ing.ingestionTime)?.id) }
    }

    /// En mode leurre, la pharmacie réelle n'est pas affichée.
    var visibleItems: [PharmacyItem] { (journal?.isDecoy ?? false) ? [] : items }

    func takenToday(_ id: String) -> Int {
        let cal = Calendar.current
        return history.filter { $0.itemId == id && cal.isDateInToday($0.date) }.count
    }

    func lastTake(_ id: String) -> Date? { history.last { $0.itemId == id }?.date }

    /// Lot 06 : historique des prises d'un médicament (plus récentes d'abord).
    func takes(_ id: String) -> [PharmacyTake] { history.filter { $0.itemId == id }.sorted { $0.date > $1.date } }

    /// Annule une prise notée par erreur (le stock est rendu).
    func undoTake(_ take: PharmacyTake) {
        guard let h = history.firstIndex(where: { $0.id == take.id }) else { return }
        history.remove(at: h)
        if let i = items.firstIndex(where: { $0.id == take.itemId }) { items[i].stock += take.quantity } else { save() }
    }

    /// Prochaine prise prévue (aujourd'hui ou demain).
    func nextDose(_ item: PharmacyItem, now: Date = Date()) -> Date? {
        let cal = Calendar.current
        var best: Date?
        for dayOffset in 0..<8 {
            guard let day = cal.date(byAdding: .day, value: dayOffset, to: cal.startOfDay(for: now)) else { continue }
            if !item.weekdays.isEmpty && !item.weekdays.contains(cal.component(.weekday, from: day)) { continue }
            for t in item.times {
                let parts = t.split(separator: ":").compactMap { Int($0) }
                guard parts.count == 2, let d = cal.date(bySettingHour: parts[0], minute: parts[1], second: 0, of: day), d > now else { continue }
                if best == nil || d < best! { best = d }
            }
            if best != nil { return best }
        }
        return best
    }
}
