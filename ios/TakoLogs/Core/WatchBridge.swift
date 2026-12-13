import Foundation
import WatchConnectivity

/// Liaison avec l'app Apple Watch : envoie l'instantané, reçoit les ajouts rapides.
@MainActor
final class WatchBridge: NSObject, WCSessionDelegate {
    static let shared = WatchBridge()
    /// Appelé quand la montre demande d'ajouter une prise (nom de substance).
    var onQuickAdd: ((String) -> Void)?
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
        let name = message["add"] as? String
        Task { @MainActor in
            if let name { self.onQuickAdd?(name) }
        }
        replyHandler(["ok": true])
    }
}
