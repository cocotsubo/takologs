import Foundation

// MARK: - Modèles des contenus éditoriaux du site (blog, alertes, ressources…)

struct BlogBlock: Codable, Hashable, Identifiable {
    var h: String?
    var p: String?
    var id: String { (h ?? "") + (p ?? "") }
}

struct BlogPost: Codable, Hashable, Identifiable {
    var slug: String
    var title: String
    var date: String
    var tag: String?
    var kicker: String?
    var featured: Bool?
    var minutes: Int?
    var lead: String?
    var quote: String?
    var body: [BlogBlock]
    /// 51.4 : image de couverture (URL du site) et lien de partage.
    var cover: String?
    /// 51.5 : contenu HTML des articles relevés en ligne (le corps `body` reste vide pour eux).
    var html: String?
    var id: String { slug }
    var webURL: URL { URL(string: "https://www.takologs.com/#/blog/" + slug)! }
}

struct LabAlert: Codable, Hashable, Identifiable {
    var id: String
    var date: String
    var lab: String
    var city: String?
    var expected: String
    var found: String
    var level: String            // info | warn | high | critical
    var summary: String
    var url: String?
    var parsedDate: Date { ISO.parse(date) ?? .distantPast }
}

struct HelpResource: Codable, Hashable, Identifiable {
    var id: String
    var kind: String             // urgence | csapa | caarud | cegidd | asso | analyse
    var name: String
    var tag: String?
    var blurb: String?
    var phone: String?
    var url: String?
    var hours: String?
    var logo: String?
}

struct UserReport: Codable, Hashable, Identifiable {
    var id: String
    var slug: String?
    var substance: String
    var source: String
    var year: Int?
    var title: String
    var author: String?
    var excerpt: String?
    var effects: String?
    var url: String?
    var body: String?
}

struct HistoireEntry: Codable, Hashable, Identifiable {
    var slug: String
    var name: String
    var emoji: String?
    var years: [String]
    var lead: String
    var body: String
    var facts: [String]?
    var anecdote: String?
    var photo: String?
    var photoAlt: String?
    var wiki: String?
    var pw: String?
    var id: String { slug }
}

struct ChangelogEntry: Codable, Hashable, Identifiable {
    var v: String
    var date: String
    var title: String
    var items: [String]
    var news: [String]?
    var fixes: [String]?
    var id: String { v }

    /// « 28.2.1 » → [28, 2, 1] ; « 28.0-beta » → [28, 0].
    static func versionKey(_ v: String) -> [Int] {
        v.split(separator: "-").first.map { $0.split(separator: ".").compactMap { Int($0) } } ?? []
    }
}

struct RdrSection: Codable, Hashable, Identifiable {
    var id: String
    var title: String
    var items: [String]
}

struct RdrTip: Codable, Hashable {
    var title: String
    var text: String
}

struct RdrContact: Codable, Hashable, Identifiable {
    var name: String
    var desc: String?
    var phone: String?
    var url: String?
    var hours: String?
    var id: String { name }
}

struct RdrGroup: Codable, Hashable, Identifiable {
    var title: String
    var items: [RdrContact]
    var id: String { title }
}

struct RdrTips: Codable, Hashable {
    var tips: [RdrTip]
    var groups: [RdrGroup]
}

struct Receptor: Codable, Hashable, Identifiable {
    var id: String
    var label: String
    var x: Double
    var y: Double
    var note: String
}

/// Charge tous les JSON éditoriaux embarqués (lecture synchrone au premier accès, ils sont petits).
final class ContentStore {
    static let shared = ContentStore()

    let blog: [BlogPost]
    let alerts: [LabAlert]
    let resources: [HelpResource]
    let reports: [UserReport]
    let histoire: [HistoireEntry]
    let changelog: [ChangelogEntry]
    let rdrKit: [RdrSection]
    let rdrTips: RdrTips
    let receptors: [Receptor]
    let marquee: [String]

    private init() {
        func read<T: Decodable>(_ name: String, _ type: T.Type) -> T? {
            guard let url = Bundle.main.url(forResource: name, withExtension: "json"),
                  let data = try? Data(contentsOf: url) else { return nil }
            return try? JSONDecoder().decode(T.self, from: data)
        }
        blog = (read("blog", [BlogPost].self) ?? []).sorted { $0.date > $1.date }
        alerts = (read("alerts", [LabAlert].self) ?? []).sorted { $0.date > $1.date }
        resources = read("resources", [HelpResource].self) ?? []
        reports = read("reports", [UserReport].self) ?? []
        histoire = read("histoire", [HistoireEntry].self) ?? []
        // Passe 9 : la version la plus récente d'abord (avant, l'accueil affichait la 1.0 « Naissance »).
        changelog = (read("changelog", [ChangelogEntry].self) ?? []).sorted { a, b in
            if a.date != b.date { return a.date > b.date }
            return ChangelogEntry.versionKey(a.v).lexicographicallyPrecedes(ChangelogEntry.versionKey(b.v)) == false
                && ChangelogEntry.versionKey(a.v) != ChangelogEntry.versionKey(b.v)
        }
        rdrKit = read("rdrKit", [RdrSection].self) ?? []
        rdrTips = read("rdrTips", RdrTips.self) ?? RdrTips(tips: [], groups: [])
        receptors = read("receptors", [Receptor].self) ?? []
        marquee = read("marquee", [String].self) ?? []
    }

    /// Tris de l'accueil, faits une seule fois (avant : à chaque rendu, avec relecture des dates).
    private(set) lazy var latestAlerts: [LabAlert] = {
        alerts.map { ($0, $0.parsedDate) }.sorted { $0.1 > $1.1 }.prefix(5).map(\.0)
    }()
    private(set) lazy var latestReports: [UserReport] = Array(reports.sorted { ($0.year ?? 0) > ($1.year ?? 0) }.prefix(3))

    /// Alerte labo récente (≤ 180 jours) dont la substance attendue correspond.
    func recentAlert(for substance: String) -> LabAlert? {
        let n = norm(substance)
        return alerts.first { a in
            norm(a.expected) == n && a.level != "info" && Date().timeIntervalSince(a.parsedDate) < 180 * 86400
        }
    }
}
