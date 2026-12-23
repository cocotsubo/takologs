import Foundation
import SwiftUI
import LocalAuthentication
import CryptoKit
import UIKit
import ActivityKit

// MARK: - Verrouillage (code + Face ID) et journal leurre

@MainActor
final class AppLock: ObservableObject {
    static let shared = AppLock()

    enum Delay: Int, CaseIterable, Codable { case immediate = 0, oneMinute = 60, fiveMinutes = 300, fifteen = 900 }

    struct Prefs: Codable, Equatable {
        var enabled = false
        var biometrics = true
        var delay: Delay = .immediate
        var decoyEnabled = false
        var shakeToDecoy = false
        var hideNotificationContent = false
        var blurInSwitcher = true
        var aiSharesJournal = true
        var aiSharesProfile = true
    }

    @Published var prefs: Prefs { didSet { save() } }
    @Published private(set) var isLocked = false
    /// Écran flouté dans le sélecteur d'apps.
    @Published var privacyCover = false

    private static let prefsKey = "takologs-lock-prefs-v1"
    private let pinKey = "takologs-pin-hash"
    private let decoyKey = "takologs-decoy-pin-hash"
    private var backgroundedAt: Date?
    weak var journal: JournalStore?

    init() {
        if let d = UserDefaults.standard.data(forKey: Self.prefsKey), let p = try? JSONDecoder().decode(Prefs.self, from: d) { prefs = p } else { prefs = Prefs() }
        isLocked = prefs.enabled && hasPIN
    }

    private func save() { if let d = try? JSONEncoder().encode(prefs) { UserDefaults.standard.set(d, forKey: Self.prefsKey) } }

    // MARK: Codes (hachés avec sel, dans le Trousseau)

    private func hash(_ pin: String) -> String {
        let salt = Keychain.get("takologs-pin-salt") ?? {
            let s = UUID().uuidString
            Keychain.set(s, for: "takologs-pin-salt")
            return s
        }()
        let digest = SHA256.hash(data: Data((salt + pin).utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    var hasPIN: Bool { Keychain.get(pinKey) != nil }
    var hasDecoyPIN: Bool { Keychain.get(decoyKey) != nil }

    func setPIN(_ pin: String) { Keychain.set(hash(pin), for: pinKey) }
    func setDecoyPIN(_ pin: String?) {
        if let pin { Keychain.set(hash(pin), for: decoyKey) } else { Keychain.remove(decoyKey) }
    }
    func disable() {
        prefs.enabled = false
        Keychain.remove(pinKey)
        isLocked = false
    }

    enum Result { case real, decoy, wrong }

    func check(_ pin: String) -> Result {
        let h = hash(pin)
        if h == Keychain.get(pinKey) { return .real }
        if prefs.decoyEnabled, h == Keychain.get(decoyKey) { return .decoy }
        return .wrong
    }

    /// Déverrouille : code réel → vrai journal ; code leurre → journal leurre.
    func unlock(_ r: Result) {
        switch r {
        case .real:
            journal?.setDecoy(false)
            isLocked = false
        case .decoy:
            journal?.setDecoy(true)
            Task { await LiveActivityStopper.stop() }
            isLocked = false
        case .wrong:
            Haptics.warning()
        }
    }

    var biometryName: String {
        let ctx = LAContext()
        _ = ctx.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
        switch ctx.biometryType {
        case .faceID: return "Face ID"
        case .touchID: return "Touch ID"
        case .opticID: return "Optic ID"
        default: return TL("Biométrie", "Biometrics")
        }
    }

    var canUseBiometrics: Bool { LAContext().canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil) }

    /// Face ID déverrouille toujours le VRAI journal (jamais le leurre).
    func unlockWithBiometrics() async {
        guard prefs.biometrics, canUseBiometrics else { return }
        let ctx = LAContext()
        ctx.localizedCancelTitle = TL("Utiliser le code", "Use passcode")
        let ok = (try? await ctx.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: TL("Déverrouiller TakoLogs", "Unlock TakoLogs"))) ?? false
        if ok { unlock(.real) }
    }

    // MARK: Cycle de vie

    func didEnterBackground() {
        backgroundedAt = Date()
        if prefs.blurInSwitcher { privacyCover = true }
        if prefs.enabled && hasPIN && prefs.delay == .immediate { isLocked = true }
    }

    func didBecomeInactive() {
        if prefs.blurInSwitcher { privacyCover = true }
    }

    func didBecomeActive() {
        privacyCover = false
        guard prefs.enabled, hasPIN else { return }
        if let t = backgroundedAt, Date().timeIntervalSince(t) >= Double(prefs.delay.rawValue) { isLocked = true }
        backgroundedAt = nil
    }

    func lockNow() { if prefs.enabled && hasPIN { isLocked = true } }

    /// Secousse : bascule instantanément sur le journal leurre.
    func shakeDetected() {
        guard prefs.shakeToDecoy, prefs.decoyEnabled, journal?.isDecoy == false else { return }
        journal?.setDecoy(true)
        Task { await LiveActivityStopper.stop() }
        Haptics.tap()
    }
}

/// Coupe la Live Activity (mode leurre).
enum LiveActivityStopper {
    @MainActor static func stop() async {
        #if !targetEnvironment(macCatalyst)
        for a in Activity<TakoSessionAttributes>.activities { await a.end(nil, dismissalPolicy: .immediate) }
        #endif
    }
}

// MARK: - Journal leurre (vitamines, café, compléments)

enum DecoyJournal {
    static func generate(days: Int = 75) -> JournalDB {
        let items: [(String, Double, String, String, Int)] = [
            ("Caféine", 95, "mg", "Orale", 8), ("Caféine", 150, "mg", "Orale", 14), ("Vitamine D", 1000, "UI", "Orale", 9),
            ("Magnésium", 300, "mg", "Orale", 21), ("Oméga 3", 1000, "mg", "Orale", 12), ("Vitamine C", 500, "mg", "Orale", 10),
            ("Mélatonine", 1, "mg", "Sublinguale", 23), ("L-Théanine", 200, "mg", "Orale", 15), ("Zinc", 15, "mg", "Orale", 9),
        ]
        var db = JournalDB()
        let cal = Calendar.current
        var rng = SystemRandomNumberGenerator()
        for d in stride(from: days, through: 0, by: -1) {
            guard let day = cal.date(byAdding: .day, value: -d, to: cal.startOfDay(for: Date())) else { continue }
            let n = Int.random(in: 1...3, using: &rng)
            var exp = Experience(title: L10n.shared.longDate(day), experienceDate: day)
            for _ in 0..<n {
                let it = items.randomElement(using: &rng)!
                let t = cal.date(bySettingHour: it.4, minute: Int.random(in: 0...50, using: &rng), second: 0, of: day) ?? day
                if t > Date() { continue }
                exp.ingestions.append(Ingestion(experienceId: exp.id, substanceName: it.0, route: it.3, dose: it.1, doseUnit: it.2, ingestionTime: t))
            }
            if exp.ingestions.isEmpty { continue }
            exp.ingestions.sort { $0.ingestionTime < $1.ingestionTime }
            exp.experienceDate = exp.ingestions[0].ingestionTime
            if Int.random(in: 0..<5, using: &rng) == 0 { exp.notes = ["Bien dormi.", "Journée chargée, café en plus.", "Routine du matin.", "Sport en fin de journée."].randomElement()! }
            db.experiences.append(exp)
        }
        return db
    }
}

// MARK: - Détection de la secousse

extension Notification.Name {
    static let takoDeviceShaken = Notification.Name("takologs-device-shaken")
}

extension UIWindow {
    open override func motionEnded(_ motion: UIEvent.EventSubtype, with event: UIEvent?) {
        super.motionEnded(motion, with: event)
        if motion == .motionShake { NotificationCenter.default.post(name: .takoDeviceShaken, object: nil) }
    }
}
