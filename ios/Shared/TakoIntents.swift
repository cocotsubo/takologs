import AppIntents
import Foundation

/// Pont entre les intents (exécutés dans le processus de l'app) et le moteur musical de l'app.
/// L'app renseigne ces closures au lancement ; dans l'extension elles restent nil.
public enum TakoIntentBridge {
    public static var toggleMusic: (() async -> Void)?

    /// Lien takologs:// en attente (ex. app lancée à froid par une notification ou un bouton de l'écran verrouillé).
    public static var pendingURL: URL?
    public static let openURLNotification = Notification.Name("takologs-open-url")

    /// Demande à l'app d'ouvrir un lien takologs://. Le lien reste en attente tant que l'interface ne l'a pas traité.
    public static func open(_ url: URL) {
        pendingURL = url
        NotificationCenter.default.post(name: openURLNotification, object: url)
    }

    /// Récupère (et efface) le lien en attente.
    public static func consumePending() -> URL? {
        defer { pendingURL = nil }
        return pendingURL
    }
}

/// Ouvre l'app sur la feuille « Ajouter une substance » (Centre de contrôle, bouton Action, Siri).
public struct AddSubstanceIntent: AppIntent {
    public static var title: LocalizedStringResource = "Ajouter une substance"
    public static var description = IntentDescription("Ouvre TakoLogs pour noter une prise.")
    public init() {}
    /// Ouvre l'app au premier plan : l'intent s'exécute dans le processus de l'app (et non dans l'extension).
    public static var openAppWhenRun: Bool = true
    @MainActor
    public func perform() async throws -> some IntentResult {
        TakoIntentBridge.open(URL(string: "takologs://add")!)
        return .result()
    }
}

/// Ouvre la session en cours.
public struct OpenSessionIntent: AppIntent {
    public static var title: LocalizedStringResource = "Ouvrir la session en cours"
    public init() {}
    /// Ouvre l'app au premier plan : l'intent s'exécute dans le processus de l'app (et non dans l'extension).
    public static var openAppWhenRun: Bool = true
    @MainActor
    public func perform() async throws -> some IntentResult {
        TakoIntentBridge.open(URL(string: "takologs://session")!)
        return .result()
    }
}

/// Ouvre l'assistant Tako.
public struct OpenTakoChatIntent: AppIntent {
    public static var title: LocalizedStringResource = "Demander à Tako"
    public init() {}
    /// Ouvre l'app au premier plan : l'intent s'exécute dans le processus de l'app (et non dans l'extension).
    public static var openAppWhenRun: Bool = true
    @MainActor
    public func perform() async throws -> some IntentResult {
        TakoIntentBridge.open(URL(string: "takologs://chat")!)
        return .result()
    }
}

/// Bouton lecture / pause de la musique de session (Live Activity). S'exécute dans le processus de l'app.
public struct ToggleSessionMusicIntent: LiveActivityIntent {
    public static var title: LocalizedStringResource = "Lecture / pause de la musique"
    public init() {}
    @MainActor
    public func perform() async throws -> some IntentResult {
        await TakoIntentBridge.toggleMusic?()
        return .result()
    }
}
