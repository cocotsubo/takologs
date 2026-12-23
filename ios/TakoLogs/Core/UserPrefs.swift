import Foundation
import SwiftUI

/// Préférences personnelles par substance : favoris, emojis, surnoms, couleurs, dernières doses.
/// (équivalents de `takologs-favorites`, `takologs-emojis`, `takologs-aliases`, `takologs-colors`, `takologs-last-doses`).
@MainActor
final class UserPrefs: ObservableObject {
    @Published var favorites: [String] { didSet { save(favorites, "takologs-favorites") } }
    @Published var emojis: [String: String] { didSet { version &+= 1; save(emojis, "takologs-emojis") } }
    @Published var nicknames: [String: String] { didSet { version &+= 1; save(nicknames, "takologs-aliases") } }
    @Published var colors: [String: String] { didSet { version &+= 1; save(colors, "takologs-colors") } }
    /// Passe 12 : change quand un nom, un emoji ou une couleur change (clé des lignes mises en cache).
    private(set) var version = 0
    @Published var lastDoses: [String: LastDose] { didSet { save(lastDoses, "takologs-last-doses") } }
    @Published var usage: [String: Int] { didSet { save(usage, "takologs-usage") } }
    @Published var displayName: String { didSet { UserDefaults.standard.set(displayName, forKey: "takologs-display-name") } }

    struct LastDose: Codable, Hashable {
        var dose: Double
        var unit: String
        var route: String
    }

    init() {
        func load<T: Decodable>(_ key: String, _ def: T) -> T {
            guard let d = UserDefaults.standard.data(forKey: key), let v = try? JSONDecoder().decode(T.self, from: d) else { return def }
            return v
        }
        favorites = load("takologs-favorites", [String]())
        emojis = load("takologs-emojis", [String: String]())
        nicknames = load("takologs-aliases", [String: String]())
        colors = load("takologs-colors", [String: String]())
        lastDoses = load("takologs-last-doses", [String: LastDose]())
        usage = load("takologs-usage", [String: Int]())
        displayName = UserDefaults.standard.string(forKey: "takologs-display-name") ?? ""
    }

    private func save<T: Encodable>(_ v: T, _ key: String) {
        if let d = try? JSONEncoder().encode(v) { UserDefaults.standard.set(d, forKey: key) }
    }

    func isFavorite(_ slug: String) -> Bool { favorites.contains(slug) }
    func toggleFavorite(_ slug: String) {
        if let i = favorites.firstIndex(of: slug) { favorites.remove(at: i) } else { favorites.append(slug) }
    }

    func emoji(for s: Substance?, fallback: String = "💊") -> String {
        if let s, let e = emojis[s.slug], !e.isEmpty { return e }
        if let s, let pill = PillEmoji.forMedication(s) { return pill }
        return s?.emoji ?? fallback
    }
    func name(for s: Substance) -> String {
        if let n = nicknames[s.name], !n.isEmpty { return n }
        return s.displayName(L10n.shared.lang)
    }
    func color(for s: Substance?, name: String, fallback: Color) -> Color {
        if let s, let hex = colors[s.slug] { return Color(hex: hex) }
        if let hex = colors[name] { return Color(hex: hex) }
        if let hex = s?.color { return Color(hex: hex) }
        return fallback
    }

    // MARK: Source de vérité unique (lot 01)
    // Toutes les pages (Logs, détail de session, accueil, Live Activity, widgets) passent par ces fonctions,
    // pour que le nom, l'emoji et la couleur personnalisés s'affichent partout de la même façon.

    /// Nom affiché d'une prise : surnom choisi, sinon nom de la fiche, sinon nom saisi.
    func displayName(_ rawName: String, substance s: Substance?) -> String {
        if let s { return name(for: s) }
        if let n = nicknames[rawName], !n.isEmpty { return n }
        return rawName
    }

    /// Emoji d'une substance, y compris pour une substance libre (sans fiche).
    func emoji(for s: Substance?, name: String, fallback: String = "💊") -> String {
        if let s { return emoji(for: s, fallback: fallback) }
        if let e = emojis[name] ?? emojis[name.lowercased()], !e.isEmpty { return e }
        return fallback
    }

    /// Couleur d'une prise : la couleur personnalisée actuelle passe avant celle mémorisée dans la prise au moment de l'ajout
    /// (sinon un changement de couleur ne se voyait pas dans les anciennes sessions).
    func color(for ing: Ingestion, substance s: Substance?, fallback: Color) -> Color {
        if let s, let hex = colors[s.slug] { return Color(hex: hex) }
        if let hex = colors[ing.substanceName] { return Color(hex: hex) }
        if let hex = ing.color { return Color(hex: hex) }
        if let hex = s?.color { return Color(hex: hex) }
        return fallback
    }

    func recordUse(_ ing: Ingestion) {
        let key = ing.substanceName.lowercased()
        usage[key, default: 0] += 1
        if let d = ing.dose { lastDoses[key] = LastDose(dose: d, unit: ing.doseUnit, route: ing.route) }
    }
}
