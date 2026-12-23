import Foundation
import UIKit

/// Sauvegarde automatique du journal dans un dossier choisi par l'utilisateur (iCloud Drive conseillé).
/// Fonctionne sans abonnement développeur payant : on garde un « signet » sécurisé vers le dossier.
@MainActor
final class BackupService: ObservableObject {
    static let shared = BackupService()
    private let bookmarkKey = "takologs-backup-bookmark"

    @Published private(set) var folderName: String?
    @Published private(set) var lastBackup: Date?
    @Published var lastError: String?

    init() {
        let t = UserDefaults.standard.double(forKey: "takologs-last-backup")
        if t > 0 { lastBackup = Date(timeIntervalSince1970: t) }
        folderName = resolveFolder()?.lastPathComponent
    }

    var isConfigured: Bool { folderName != nil }

    /// À appeler avec le dossier renvoyé par `fileImporter(allowedContentTypes: [.folder])`.
    func setFolder(_ url: URL) {
        let ok = url.startAccessingSecurityScopedResource()
        defer { if ok { url.stopAccessingSecurityScopedResource() } }
        do {
            let data = try url.bookmarkData(options: .minimalBookmark, includingResourceValuesForKeys: nil, relativeTo: nil)
            UserDefaults.standard.set(data, forKey: bookmarkKey)
            folderName = url.lastPathComponent
            lastError = nil
        } catch {
            lastError = error.localizedDescription
        }
    }

    func clear() {
        UserDefaults.standard.removeObject(forKey: bookmarkKey)
        folderName = nil
    }

    private func resolveFolder() -> URL? {
        guard let data = UserDefaults.standard.data(forKey: bookmarkKey) else { return nil }
        var stale = false
        guard let url = try? URL(resolvingBookmarkData: data, options: [], relativeTo: nil, bookmarkDataIsStale: &stale) else { return nil }
        if stale, let fresh = try? url.bookmarkData(options: .minimalBookmark, includingResourceValuesForKeys: nil, relativeTo: nil) {
            UserDefaults.standard.set(fresh, forKey: bookmarkKey)
        }
        return url
    }

    private var pending: Task<Void, Never>?
    private var pendingDB: JournalDB?

    /// Passe 12 : regroupe les modifications rapprochées, puis encode et écrit en arrière-plan.
    /// (Avant : tout le journal était encodé et copié dans iCloud Drive sur le fil d'affichage, à chaque modification.)
    func schedule(_ db: JournalDB) {
        guard isConfigured else { return }
        pendingDB = db
        pending?.cancel()
        pending = Task { [weak self] in
            try? await Task.sleep(for: .seconds(3))
            if Task.isCancelled { return }
            await self?.runPending()
        }
    }

    /// Bouton « Sauvegarder » : sans attendre.
    func backupNow(_ db: JournalDB) {
        pending?.cancel()
        pendingDB = db
        Task { await runPending() }
    }

    /// App mise en arrière-plan : écrit tout de suite ce qui attendait.
    func finishPending() {
        guard pendingDB != nil else { return }
        pending?.cancel()
        var bg = UIBackgroundTaskIdentifier.invalid
        bg = UIApplication.shared.beginBackgroundTask {
            MainActor.assumeIsolated { UIApplication.shared.endBackgroundTask(bg); bg = .invalid }
        }
        Task {
            await runPending()
            if bg != .invalid { UIApplication.shared.endBackgroundTask(bg) }
        }
    }

    private func runPending() async {
        guard let db = pendingDB, let folder = resolveFolder() else { return }
        pendingDB = nil
        let error = await Self.writer.write(db, to: folder)
        lastError = error
        if error == nil {
            let now = Date()
            lastBackup = now
            UserDefaults.standard.set(now.timeIntervalSince1970, forKey: "takologs-last-backup")
        }
    }

    private static let writer = Writer()

    /// Une écriture à la fois : `TakoLogs-sauvegarde.json` + une copie datée par jour (14 gardées).
    private actor Writer {
        func write(_ db: JournalDB, to folder: URL) -> String? {
            let enc = JSONEncoder()
            enc.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data: Data
            do { data = try enc.encode(db) } catch { return error.localizedDescription }
            let ok = folder.startAccessingSecurityScopedResource()
            defer { if ok { folder.stopAccessingSecurityScopedResource() } }
            var message: String?
            var err: NSError?
            NSFileCoordinator().coordinate(writingItemAt: folder, options: [], error: &err) { dir in
                do {
                    try data.write(to: dir.appendingPathComponent("TakoLogs-sauvegarde.json"), options: .atomic)
                    let daily = dir.appendingPathComponent("Historique", isDirectory: true)
                    try? FileManager.default.createDirectory(at: daily, withIntermediateDirectories: true)
                    try data.write(to: daily.appendingPathComponent("TakoLogs-\(ISO.day(Date())).json"), options: .atomic)
                    let old = ((try? FileManager.default.contentsOfDirectory(at: daily, includingPropertiesForKeys: nil)) ?? [])
                        .filter { $0.pathExtension == "json" }.sorted { $0.lastPathComponent > $1.lastPathComponent }
                    for f in old.dropFirst(14) { try? FileManager.default.removeItem(at: f) }
                } catch { message = error.localizedDescription }
            }
            return message ?? err?.localizedDescription
        }
    }

    /// Lit la dernière sauvegarde du dossier (pour restaurer).
    func latestBackupData() -> Data? {
        guard let folder = resolveFolder() else { return nil }
        let ok = folder.startAccessingSecurityScopedResource()
        defer { if ok { folder.stopAccessingSecurityScopedResource() } }
        return try? Data(contentsOf: folder.appendingPathComponent("TakoLogs-sauvegarde.json"))
    }
}
