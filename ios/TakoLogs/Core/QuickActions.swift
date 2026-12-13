import UIKit

/// Lot 11 : actions rapides de l'icône (appui long sur l'icône TakoLogs).
/// Les actions sont déclarées dans Info.plist (UIApplicationShortcutItems) ; chaque action ouvre un lien takologs://.
final class TakoAppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, configurationForConnecting connectingSceneSession: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        // App lancée à froid depuis une action rapide.
        if let item = options.shortcutItem { TakoQuickActions.handle(item) }
        let config = UISceneConfiguration(name: nil, sessionRole: connectingSceneSession.role)
        config.delegateClass = TakoSceneDelegate.self
        return config
    }
}

final class TakoSceneDelegate: NSObject, UIWindowSceneDelegate {
    /// App déjà ouverte en arrière-plan.
    func windowScene(_ windowScene: UIWindowScene, performActionFor shortcutItem: UIApplicationShortcutItem,
                     completionHandler: @escaping (Bool) -> Void) {
        completionHandler(TakoQuickActions.handle(shortcutItem))
    }
}

enum TakoQuickActions {
    /// Type déclaré dans Info.plist → lien interne.
    static let links: [String: String] = [
        "com.takohelp.takologs.add": "takologs://add",
        "com.takohelp.takologs.newsession": "takologs://newsession",
        "com.takohelp.takologs.session": "takologs://session",
        "com.takohelp.takologs.note": "takologs://note",
        "com.takohelp.takologs.stats": "takologs://stats",
    ]

    @discardableResult
    static func handle(_ item: UIApplicationShortcutItem) -> Bool {
        guard let s = links[item.type], let url = URL(string: s) else { return false }
        TakoIntentBridge.open(url)
        return true
    }
}
