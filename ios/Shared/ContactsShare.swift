import Foundation

/// 60.0 : contacts TakoApp montrés par le widget « Contacts » (pseudo, couleur, photo réduite).
/// Écrit par l'app dans le groupe d'apps ; aucun message, seulement de quoi ouvrir la discussion.
public struct WidgetContact: Codable, Hashable, Identifiable {
    public var id: String
    public var display: String
    public var initial: String
    public var hue: Double
    public var hasPhoto: Bool
    public init(id: String, display: String, initial: String, hue: Double, hasPhoto: Bool) {
        self.id = id; self.display = display; self.initial = initial; self.hue = hue; self.hasPhoto = hasPhoto
    }
}

public enum ContactsShare {
    static let key = "takologs-widget-contacts-v1"

    public static func save(_ list: [WidgetContact]) {
        guard let d = try? JSONEncoder().encode(list) else { return }
        AppGroup.defaults.set(d, forKey: key)
    }

    public static func load() -> [WidgetContact] {
        guard let d = AppGroup.defaults.data(forKey: key) else { return [] }
        return (try? JSONDecoder().decode([WidgetContact].self, from: d)) ?? []
    }

    /// Dossier des photos réduites des contacts (groupe d'apps).
    public static var photoFolder: URL? {
        guard let base = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: AppGroup.id) else { return nil }
        let u = base.appendingPathComponent("ContactPhotos", isDirectory: true)
        if !FileManager.default.fileExists(atPath: u.path) { try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true) }
        return u
    }

    public static func photoURL(_ id: String) -> URL? {
        photoFolder?.appendingPathComponent(String(id.filter { $0.isLetter || $0.isNumber }) + ".jpg")
    }
}
