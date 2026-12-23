import Foundation
import ActivityKit

/// Attributs de la Live Activity "session en cours" (écran verrouillé + Dynamic Island).
/// Ce fichier est compilé dans l'app ET dans l'extension de widgets.
#if targetEnvironment(macCatalyst)
/// Mac : pas de Live Activity, on garde la même structure de données.
public protocol TakoActivityAttributesBase: Codable {}
#else
public typealias TakoActivityAttributesBase = ActivityAttributes
#endif

public struct TakoSessionAttributes: TakoActivityAttributesBase {
    public struct ContentState: Codable, Hashable {
        public var title: String
        public var emojis: String
        public var substances: String
        public var phaseLabel: String
        /// Code de phase : wait, onset, peak, offset, done.
        public var phase: String
        /// Courbe cumulée normalisée 0…1 échantillonnée entre `start` et `end`.
        public var points: [Double]
        public var start: Date
        public var end: Date
        public var nowFraction: Double
        /// Teinte d'accent (0…360) ; -1 = monochrome.
        public var hue: Double
        public var count: Int
        public var bpm: Int
        /// Musique : 0 = aucune, 1 = en pause, 2 = en lecture.
        public var music: Int
        public var trackTitle: String
        /// Niveaux audio récents (0…1) pour faire « danser » la courbe.
        public var levels: [Double]
        /// Libellé « Fin dans » traduit.
        public var endsLabel: String
        /// Passe 9 : une courbe par substance (≤ 3) et sa couleur (#rrggbb). Vide = courbe unique couleur du thème.
        public var seriesPoints: [[Double]] = []
        public var seriesColors: [String] = []
        /// 51.6 : thème de l'app (habillage cuir…) et accent du thème (#rrggbb, vide = teinte `hue`).
        public var skin: String = ""
        public var accentHex: String = ""
        /// 51.9 : dégradé du thème pour la Live Activity.
        public var skinColors: [String] = []

        public init(title: String, emojis: String, substances: String, phaseLabel: String, phase: String,
                    points: [Double], start: Date, end: Date, nowFraction: Double, hue: Double, count: Int, bpm: Int = 0,
                    music: Int = 0, trackTitle: String = "", levels: [Double] = [], endsLabel: String = "Fin dans") {
            self.title = title
            self.emojis = emojis
            self.substances = substances
            self.phaseLabel = phaseLabel
            self.phase = phase
            self.points = points
            self.start = start
            self.end = end
            self.nowFraction = nowFraction
            self.hue = hue
            self.count = count
            self.bpm = bpm
            self.music = music
            self.trackTitle = trackTitle
            self.levels = levels
            self.endsLabel = endsLabel
        }

        enum CodingKeys: String, CodingKey {
            case title, emojis, substances, phaseLabel, phase, points, start, end, nowFraction, hue, count, bpm, music, trackTitle, levels, endsLabel
            case seriesPoints, seriesColors, skin, accentHex, skinColors
        }

        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            title = try c.decode(String.self, forKey: .title)
            emojis = (try? c.decode(String.self, forKey: .emojis)) ?? ""
            substances = (try? c.decode(String.self, forKey: .substances)) ?? ""
            phaseLabel = (try? c.decode(String.self, forKey: .phaseLabel)) ?? ""
            phase = (try? c.decode(String.self, forKey: .phase)) ?? "wait"
            points = (try? c.decode([Double].self, forKey: .points)) ?? []
            start = try c.decode(Date.self, forKey: .start)
            end = try c.decode(Date.self, forKey: .end)
            nowFraction = (try? c.decode(Double.self, forKey: .nowFraction)) ?? 0
            hue = (try? c.decode(Double.self, forKey: .hue)) ?? 36
            count = (try? c.decode(Int.self, forKey: .count)) ?? 0
            bpm = (try? c.decode(Int.self, forKey: .bpm)) ?? 0
            music = (try? c.decode(Int.self, forKey: .music)) ?? 0
            trackTitle = (try? c.decode(String.self, forKey: .trackTitle)) ?? ""
            levels = (try? c.decode([Double].self, forKey: .levels)) ?? []
            endsLabel = (try? c.decode(String.self, forKey: .endsLabel)) ?? "Fin dans"
            seriesPoints = (try? c.decode([[Double]].self, forKey: .seriesPoints)) ?? []
            seriesColors = (try? c.decode([String].self, forKey: .seriesColors)) ?? []
            skin = (try? c.decode(String.self, forKey: .skin)) ?? ""
            accentHex = (try? c.decode(String.self, forKey: .accentHex)) ?? ""
            skinColors = (try? c.decode([String].self, forKey: .skinColors)) ?? []
        }
    }

    public var experienceId: String
    public init(experienceId: String) { self.experienceId = experienceId }
}

/// Fait « danser » une courbe à partir de niveaux audio (0…1) : utilisé dans l'app et la Live Activity.
public enum CurveDance {
    /// Déforme la courbe selon le niveau audio : gonfle les zones hautes ET fait onduler la ligne de base,
    /// pour que la danse se voie même quand la courbe est basse.
    public static func apply(_ points: [Double], levels: [Double], phase: Double = 0, strength: Double = 0.35) -> [Double] {
        guard !levels.isEmpty, !points.isEmpty else { return points }
        let n = points.count
        let peak = points.max() ?? 1
        let norm = peak > 0.05 ? 1 / peak : 1
        return points.enumerated().map { i, v in
            let pos = Double(i) / Double(max(n - 1, 1))
            let l = levels[min(levels.count - 1, Int(pos * Double(levels.count - 1)))]
            let wave = sin(Double(i) * 0.7 + phase) * 0.5 + 0.5
            let boost = v * (1 + strength * l * (0.5 + wave))
            let ripple = 0.10 * l * wave * (0.4 + 0.6 * (1 - v * norm))
            return min(1, max(0, boost + ripple))
        }
    }
}
