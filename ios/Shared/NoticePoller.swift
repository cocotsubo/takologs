#if os(iOS)
import Foundation
import UserNotifications

/// 51.7 : relève des notifications de la console admin, partagée entre l'app et ses widgets.
///
/// Sans compte Apple Developer payant, aucun push APNs n'est possible : on multiplie donc les occasions de relever
/// le serveur (ouverture, retour au premier plan, actualisation d'arrière-plan, et chaque fois qu'iOS rafraîchit un
/// widget). Le repère « dernière notification vue » est dans le groupe d'apps pour ne jamais afficher deux fois la même.
public enum NoticePoller {
    static let lastKey = "takologs-remote-notices-last"

    public static func check() async {
        let d = AppGroup.defaults
        // Migration : l'ancien repère était dans les réglages de l'app seule.
        if d.integer(forKey: lastKey) == 0, let old = UserDefaults.standard.object(forKey: lastKey) as? Int, old > 0 { d.set(old, forKey: lastKey) }
        let last = d.integer(forKey: lastKey)
        guard let url = URL(string: "https://www.takologs.com/app/api/notifications?since=\(last)") else { return }
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        req.setValue("TakoLogs-iOS", forHTTPHeaderField: "User-Agent")
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              (resp as? HTTPURLResponse)?.statusCode == 200,
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return }
        let items = (obj["items"] as? [[String: Any]]) ?? []
        let now = (obj["now"] as? Int) ?? Int(Date().timeIntervalSince1970)
        // Première relève : on ne ressort pas l'historique, on part de maintenant.
        guard last > 0 else { d.set(now, forKey: lastKey); return }
        // On avance le repère AVANT d'afficher : si l'app et un widget relèvent en même temps, un seul affiche.
        let fresh = items.filter { ($0["ts"] as? Int ?? 0) > last }.sorted { ($0["ts"] as? Int ?? 0) < ($1["ts"] as? Int ?? 0) }
        guard let newest = fresh.last?["ts"] as? Int else { return }
        if d.integer(forKey: lastKey) >= newest { return }
        d.set(newest, forKey: lastKey)
        for it in fresh {
            let ts = it["ts"] as? Int ?? 0
            let c = UNMutableNotificationContent()
            c.title = (it["title"] as? String) ?? "TakoLogs"
            c.body = (it["text"] as? String) ?? ""
            c.sound = .default
            if let link = it["link"] as? String, !link.isEmpty { c.userInfo["link"] = link }
            c.threadIdentifier = "takologs-annonces"
            try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "remote-\(ts)", content: c, trigger: nil))
        }
    }
}
#endif
