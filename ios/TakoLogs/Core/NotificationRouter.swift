import Foundation
import UIKit
import UserNotifications

/// Délégué des notifications de TakoLogs (lot 01 — correctif du crash au toucher d'une notification).
///
/// - Installé dès `TakoLogsApp.init()`, donc avant la fin du lancement : un toucher qui lance l'app à froid est bien reçu.
/// - Utilise les variantes à *completion handler* : les variantes `async` appelées hors du fil principal
///   faisaient planter l'app quand on touchait une notification.
/// - Chaque toucher devient un lien `takologs://…` traité par l'app (bonne page ouverte).
final class TakoNotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    static let shared = TakoNotificationDelegate()

    func install() {
        UNUserNotificationCenter.current().delegate = self
    }

    /// Affiche aussi les notifications quand l'app est ouverte.
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound, .list])
    }

    /// Toucher d'une notification ou d'un de ses boutons (« Pris ✓ », « Plus tard », « Ça va / Pas top »).
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        // On ne garde que des chaînes : rien de non transférable ne passe d'un fil à l'autre.
        var info: [String: String] = [:]
        for (k, v) in response.notification.request.content.userInfo {
            if let k = k as? String, let v = v as? String { info[k] = v }
        }
        let action = response.actionIdentifier
        let requestId = response.notification.request.identifier
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                CareScheduler.handle(action: action, info: info)
                if action == UNNotificationDefaultActionIdentifier,
                   let url = TakoNotificationDelegate.deepLink(requestId: requestId, info: info) {
                    TakoIntentBridge.open(url)
                }
            }
            completionHandler()
        }
    }

    /// Page à ouvrir selon le type de notification.
    static func deepLink(requestId: String, info: [String: String]) -> URL? {
        // 51.9.2 : lien explicite posé par la notification (messages TakoApp, demandes de contact, annonces).
        // Avant, il était ignoré : toucher un message ouvrait l'app sans ouvrir la discussion.
        if let link = info["link"], let u = URL(string: link), u.scheme == "takologs" { return u }
        if let link = info["link"], let u = URL(string: link), u.scheme == "https" {
            DispatchQueue.main.async { UIApplication.shared.open(u) }
            return nil
        }
        let s: String?
        switch info["kind"] {
        case "pharma", "low": s = "takologs://pharmacy"
        case "tolerance": s = "takologs://tolerance"
        case "tip", "craving": s = "takologs://tips"
        case "weekly": s = "takologs://logs"
        case "update": s = "takologs://changelog"
        case "story": s = "takologs://takoday"
        case "testing": s = "takologs://labs"
        case "heart", "music": s = "takologs://session"
        case "checkin":
            if let id = info["exp"], let enc = id.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) {
                s = "takologs://experience?id=\(enc)"
            } else { s = "takologs://session" }
        default:
            s = requestId.hasPrefix("tako-plan-") ? "takologs://session" : nil
        }
        return s.flatMap(URL.init(string:))
    }
}
