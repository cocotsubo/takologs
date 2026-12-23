import Foundation

/// Groupe d'apps partagé entre TakoLogs et ses widgets (même identifiant dans les deux fichiers .entitlements).
public enum AppGroup {
    public static let id = "group.com.takohelp.takologs"
    public static var defaults: UserDefaults { UserDefaults(suiteName: id) ?? .standard }
    static let snapshotKey = "takologs-widget-snapshot-v1"
}

/// Instantané écrit par l'app et lu par les widgets (écran d'accueil, écran verrouillé).
public struct WidgetSnapshot: Codable, Hashable {
    public struct Live: Codable, Hashable {
        public var experienceId: String
        public var title: String
        public var emojis: String
        public var substances: String
        public var phase: String
        public var phaseLabel: String
        public var points: [Double]
        public var start: Date
        public var end: Date
        public var count: Int
        public init(experienceId: String, title: String, emojis: String, substances: String, phase: String, phaseLabel: String,
                    points: [Double], start: Date, end: Date, count: Int) {
            self.experienceId = experienceId; self.title = title; self.emojis = emojis; self.substances = substances
            self.phase = phase; self.phaseLabel = phaseLabel; self.points = points; self.start = start; self.end = end; self.count = count
        }
        /// Fraction écoulée à une date donnée (les widgets recalculent sans l'app).
        public func fraction(at d: Date) -> Double {
            let span = end.timeIntervalSince(start)
            guard span > 0 else { return 1 }
            return min(max(d.timeIntervalSince(start) / span, 0), 1)
        }
    }

    public struct Tolerance: Codable, Hashable, Identifiable {
        public var name: String
        public var daysLeft: Int
        public var resetDays: Int
        public var id: String { name }
        public init(name: String, daysLeft: Int, resetDays: Int) { self.name = name; self.daysLeft = daysLeft; self.resetDays = resetDays }
    }

    public struct Quick: Codable, Hashable, Identifiable {
        public var name: String
        public var emoji: String
        public var slug: String?
        public var id: String { name }
        public init(name: String, emoji: String, slug: String?) { self.name = name; self.emoji = emoji; self.slug = slug }
    }

    public var updatedAt: Date = Date()
    public var userName: String = ""
    public var hue: Double = 36
    public var live: Live?
    public var sessions: Int = 0
    public var ingestions7d: Int = 0
    public var activeDays30: Int = 0
    public var lastSessionDate: Date?
    public var lastSessionTitle: String?
    public var lastSessionEmojis: String?
    public var tolerance: [Tolerance] = []
    public var quick: [Quick] = []
    /// 51.6 — catalogue compact pour l'app Apple Watch (substance, voies, doses repères, dernière prise).
    public var picks: [Pick]?

    public struct PickRoute: Codable, Hashable {
        public var route: String
        public var unit: String
        public var light: Double
        public var common: Double
        public var strong: Double
        public init(route: String, unit: String, light: Double, common: Double, strong: Double) {
            self.route = route; self.unit = unit; self.light = light; self.common = common; self.strong = strong
        }
    }

    public struct Pick: Codable, Hashable, Identifiable {
        public var name: String
        public var emoji: String
        public var category: String
        public var routes: [PickRoute]
        public var lastRoute: String?
        public var lastDose: Double?
        public var lastUnit: String?
        public var frequent: Bool
        public var id: String { name }
        public init(name: String, emoji: String, category: String, routes: [PickRoute], lastRoute: String?, lastDose: Double?, lastUnit: String?, frequent: Bool) {
            self.name = name; self.emoji = emoji; self.category = category; self.routes = routes
            self.lastRoute = lastRoute; self.lastDose = lastDose; self.lastUnit = lastUnit; self.frequent = frequent
        }
    }
    public var french: Bool = true
    /// 51.6 : thème de l'app (identifiant) et sa couleur d'accent, pour habiller les widgets.
    public var skin: String?
    public var accentHex: String?
    /// 51.9 : couleurs de fond du thème (dégradé des widgets) et mode sombre imposé par le thème.
    public var skinColors: [String]?
    public var skinDark: Bool?

    public init() {}

    public static func load() -> WidgetSnapshot {
        guard let d = AppGroup.defaults.data(forKey: AppGroup.snapshotKey),
              let s = try? JSONDecoder().decode(WidgetSnapshot.self, from: d) else { return WidgetSnapshot() }
        return s
    }

    public func save() {
        if let d = try? JSONEncoder().encode(self) { AppGroup.defaults.set(d, forKey: AppGroup.snapshotKey) }
    }

    /// Petit texte dans la langue de l'utilisateur.
    public func tr(_ fr: String, _ en: String) -> String { french ? fr : en }
}
