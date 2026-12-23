import Foundation
import WatchConnectivity

/// Liaison avec l'app Apple Watch : envoie l'instantané, reçoit les ajouts rapides.
@MainActor
final class WatchBridge: NSObject, WCSessionDelegate {
    static let shared = WatchBridge()
    /// Appelé quand la montre demande d'ajouter une prise (nom de substance).
    var onQuickAdd: ((String) -> Void)?
    /// 51.6 — ajout détaillé depuis la montre (dose, unité, voie, heure).
    var onAdd: ((_ name: String, _ dose: Double?, _ unit: String?, _ route: String?, _ time: Date) -> Void)?
    private var handled = Set<String>()

    /// Traite un ajout venu de la montre (message direct ou file d'attente userInfo), sans doublon.
    private func handle(_ m: [String: Any]) {
        guard let name = m["add"] as? String else { return }
        if let id = m["id"] as? String { guard handled.insert(id).inserted else { return } }
        if m["detailed"] as? Bool == true, let onAdd {
            let time = (m["time"] as? Double).map { Date(timeIntervalSince1970: $0) } ?? Date()
            onAdd(name, m["dose"] as? Double, m["unit"] as? String, m["route"] as? String, min(time, Date()))
        } else {
            onQuickAdd?(name)
        }
    }

    nonisolated func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) {
        let m = userInfo
        Task { @MainActor in self.handle(m) }
    }
    private var pending: WidgetSnapshot?

    func activate() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    func send(_ s: WidgetSnapshot) {
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        guard session.activationState == .activated else { pending = s; return }
        guard session.isPaired, session.isWatchAppInstalled, let d = try? JSONEncoder().encode(s) else { return }
        try? session.updateApplicationContext(["snapshot": d])
    }

    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        Task { @MainActor in if let p = self.pending { self.pending = nil; self.send(p) } }
    }
    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}
    nonisolated func sessionDidDeactivate(_ session: WCSession) { WCSession.default.activate() }

    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any], replyHandler: @escaping ([String: Any]) -> Void) {
        let m = message
        Task { @MainActor in self.handle(m) }
        replyHandler(["ok": true])
    }
}
