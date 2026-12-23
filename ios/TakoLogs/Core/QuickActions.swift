import UIKit

/// Lot 11 : actions rapides de l'icône (appui long sur l'icône TakoLogs).
/// Les actions sont déclarées dans Info.plist (UIApplicationShortcutItems) ; chaque action ouvre un lien takologs://.
final class TakoAppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        RemoteNotices.register()   // 51.5 : notifications de la console admin
        return true
    }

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
        // 60.0 : raccourci vers un contact TakoApp (ajouté dynamiquement)
        if item.type == "com.takohelp.takologs.contact", let u = item.userInfo?["user"] as? String,
           let url = URL(string: "takologs://messages?user=\(u)") {
            TakoIntentBridge.open(url)
            return true
        }
        guard let s = links[item.type], let url = URL(string: s) else { return false }
        TakoIntentBridge.open(url)
        return true
    }
}

#if targetEnvironment(macCatalyst)
/// Version Mac : taille de fenêtre confortable et barre de titre discrète.
enum MacWindow {
    @MainActor static func configure() {
        for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
            scene.sizeRestrictions?.minimumSize = CGSize(width: 820, height: 640)
            if let tb = scene.titlebar { tb.titleVisibility = .hidden; tb.toolbar = nil }
            let key = "takologs-mac-window-sized"
            if !UserDefaults.standard.bool(forKey: key) {
                UserDefaults.standard.set(true, forKey: key)
                let screen = scene.screen.bounds
                let w = min(1280, screen.width * 0.85), h = min(900, screen.height * 0.85)
                let frame = CGRect(x: (screen.width - w) / 2, y: (screen.height - h) / 2, width: w, height: h)
                scene.requestGeometryUpdate(.Mac(systemFrame: frame))
            }
        }
    }
}
#endif
