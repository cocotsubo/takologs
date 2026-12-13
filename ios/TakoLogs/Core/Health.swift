import Foundation
import HealthKit

/// Lecture de la fréquence cardiaque dans Santé pour l'afficher sur les sessions.
@MainActor
final class HealthService: ObservableObject {
    static let shared = HealthService()
    private let store = HKHealthStore()
    private let hr = HKQuantityType(.heartRate)
    @Published var lastBPM: Int = 0

    var isAvailable: Bool { HKHealthStore.isHealthDataAvailable() }

    /// Demande l'accès (lecture FC, écriture FC saisie à la main). Retourne true si la feuille a pu s'afficher.
    func requestAccess() async -> Bool {
        guard isAvailable else { return false }
        do {
            try await store.requestAuthorization(toShare: [hr], read: [hr])
            return true
        } catch {
            return false
        }
    }

    /// Fréquences cardiaques entre deux dates (moyenne par tranche de 5 min).
    func heartRate(from start: Date, to end: Date) async -> [HeartPoint] {
        guard isAvailable else { return [] }
        let pred = HKQuery.predicateForSamples(withStart: start, end: end)
        let unit = HKUnit.count().unitDivided(by: .minute())
        let samples: [HKQuantitySample] = await withCheckedContinuation { cont in
            let q = HKSampleQuery(sampleType: hr, predicate: pred, limit: 2000,
                                  sortDescriptors: [NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: true)]) { _, res, _ in
                cont.resume(returning: (res as? [HKQuantitySample]) ?? [])
            }
            store.execute(q)
        }
        var buckets: [Int: [Double]] = [:]
        for s in samples {
            let k = Int(s.startDate.timeIntervalSince1970 / 300)
            buckets[k, default: []].append(s.quantity.doubleValue(for: unit))
        }
        let pts = buckets.keys.sorted().map { k -> HeartPoint in
            let v = buckets[k]!
            return HeartPoint(time: Date(timeIntervalSince1970: Double(k) * 300 + 150), bpm: Int((v.reduce(0, +) / Double(v.count)).rounded()))
        }
        if let last = samples.last { lastBPM = Int(last.quantity.doubleValue(for: unit).rounded()) }
        return pts
    }

    /// Dernière FC des 20 dernières minutes (pour la Live Activity).
    func latestBPM() async -> Int {
        let pts = await heartRate(from: Date().addingTimeInterval(-1200), to: Date())
        return pts.last?.bpm ?? 0
    }

    /// Enregistre dans Santé une FC saisie à la main.
    func save(bpm: Int, at date: Date = Date()) {
        guard isAvailable else { return }
        let q = HKQuantity(unit: HKUnit.count().unitDivided(by: .minute()), doubleValue: Double(bpm))
        store.save(HKQuantitySample(type: hr, quantity: q, start: date, end: date)) { _, _ in }
    }
}
