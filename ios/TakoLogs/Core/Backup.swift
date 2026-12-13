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

    /// Écrit `TakoLogs-sauvegarde.json` (et une copie datée par jour, 14 gardées).
    func backup(_ data: Data) {
        guard let folder = resolveFolder() else { return }
        let ok = folder.startAccessingSecurityScopedResource()
        defer { if ok { folder.stopAccessingSecurityScopedResource() } }
        let coord = NSFileCoordinator()
        var err: NSError?
        coord.coordinate(writingItemAt: folder, options: [], error: &err) { dir in
            do {
                try data.write(to: dir.appendingPathComponent("TakoLogs-sauvegarde.json"), options: .atomic)
                let daily = dir.appendingPathComponent("Historique", isDirectory: true)
                try? FileManager.default.createDirectory(at: daily, withIntermediateDirectories: true)
                try data.write(to: daily.appendingPathComponent("TakoLogs-\(ISO.day(Date())).json"), options: .atomic)
                let old = ((try? FileManager.default.contentsOfDirectory(at: daily, includingPropertiesForKeys: nil)) ?? [])
                    .filter { $0.pathExtension == "json" }.sorted { $0.lastPathComponent > $1.lastPathComponent }
                for f in old.dropFirst(14) { try? FileManager.default.removeItem(at: f) }
                lastBackup = Date()
                UserDefaults.standard.set(lastBackup!.timeIntervalSince1970, forKey: "takologs-last-backup")
                lastError = nil
            } catch {
                lastError = error.localizedDescription
            }
        }
        if let err { lastError = err.localizedDescription }
    }

    /// Lit la dernière sauvegarde du dossier (pour restaurer).
    func latestBackupData() -> Data? {
        guard let folder = resolveFolder() else { return nil }
        let ok = folder.startAccessingSecurityScopedResource()
        defer { if ok { folder.stopAccessingSecurityScopedResource() } }
        return try? Data(contentsOf: folder.appendingPathComponent("TakoLogs-sauvegarde.json"))
    }
}
