import Foundation
import UserNotifications
#if canImport(BackgroundTasks)
import BackgroundTasks
#endif

/// 51.5 : notifications envoyées depuis la console admin (Espace développeur › Console admin › Annonce et notifications).
///
/// Sans compte Apple Developer payant, pas de push APNs. L'app relève donc `/app/api/notifications` à l'ouverture,
/// au retour au premier plan et en actualisation d'arrière-plan (iOS choisit le moment, souvent toutes les 15 min à
/// quelques heures), puis affiche chaque nouveauté en notification locale.
enum RemoteNotices {
    static let taskId = "com.takohelp.takologs.notices"
    private static let lastKey = "takologs-remote-notices-last"

    /// À appeler dans `application(_:didFinishLaunchingWithOptions:)`.
    static func register() {
        #if !targetEnvironment(macCatalyst)
        BGTaskScheduler.shared.register(forTaskWithIdentifier: taskId, using: nil) { task in
            guard let task = task as? BGAppRefreshTask else { task.setTaskCompleted(success: false); return }
            schedule()
            let work = Task { await check(); task.setTaskCompleted(success: true) }
            task.expirationHandler = { work.cancel() }
        }
        #endif
    }

    static func schedule() {
        #if !targetEnvironment(macCatalyst)
        let req = BGAppRefreshTaskRequest(identifier: taskId)
        req.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60)
        try? BGTaskScheduler.shared.submit(req)
        #endif
    }

    /// Relève les nouvelles notifications et les affiche (code partagé avec les widgets).
    static func check() async {
        await NoticePoller.check()
        await SocialStore.shared.refresh()   // 51.9 : nouvelles demandes de contact
        await ChatStore.shared.refresh()     // 51.9.1 : nouveaux messages
        await SessionWatch.shared.check()    // 60.0 : nouvelles prises des sessions suivies
    }
}
