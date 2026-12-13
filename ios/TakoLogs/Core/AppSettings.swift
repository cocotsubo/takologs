import Foundation
import SwiftUI
import UIKit

/// Réglages avancés : performances, animations, produits, partage, compte.
final class AppSettings: ObservableObject {
    static let shared = AppSettings()

    enum Compat: String, CaseIterable, Codable { case auto, on, off }

    struct Values: Codable, Equatable {
        // Performances
        var compat: Compat = .auto
        var animationFPS: Double = 30
        // Animations
        var uiAnimations = true
        var receptorAnimations = true
        var substanceAnimations = true
        var curveDrawAnimation = true
        var particles = true
        /// Passe 9 : molécules qui tournent en fond (comme sur le site).
        var moleculeBackground = true
        // Produits
        var preferredUnit = ""              // "" = celle de la fiche
        var defaultRoute = ""               // "" = celle de la fiche
        var heavyDoseConfirm = true
        var dangerousMixConfirm = true
        var hiddenCategories: [String] = []
        var sessionGapHours: Double = 12
        var medsInCurve = false
        /// Lot 05 : la courbe prend la couleur de la substance (si une seule substance), sinon la couleur du thème.
        var curveSubstanceColor = true
        var showUltraPotentWarning = true
        // Partage
        var shareIncludeNotes = true
        var shareIncludeDoses = true
        var shareIncludeName = true
        var shareIncludeAvatar = true
        var shareIncludeCurve = true
        var shareDarkStory = false
        // Compte
        var autoSync = true
        var syncOnWifiOnly = false
    }

    @Published var v: Values { didSet { save() } }
    private static let key = "takologs-app-settings-v1"

    init() {
        v = Self.decodeMerged(UserDefaults.standard.data(forKey: Self.key)) ?? Values()
    }

    /// Fusionne les réglages enregistrés avec les valeurs par défaut : un nouveau réglage ajouté plus tard ne casse rien.
    static func decodeMerged(_ data: Data?) -> Values? {
        guard let data,
              let saved = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let defData = try? JSONEncoder().encode(Values()),
              var merged = try? JSONSerialization.jsonObject(with: defData) as? [String: Any] else { return nil }
        for (k, val) in saved { merged[k] = val }
        guard let out = try? JSONSerialization.data(withJSONObject: merged) else { return nil }
        return try? JSONDecoder().decode(Values.self, from: out)
    }
    private func save() { if let d = try? JSONEncoder().encode(v) { UserDefaults.standard.set(d, forKey: Self.key) } }

    /// iPhone avec 4 Go de RAM ou moins (iPhone 12 / 12 mini / SE…) : mode allégé automatique.
    /// (Le mode Économie d'énergie est vérifié à chaque fois dans `lite`, il n'est plus figé au lancement.)
    static let isModestDevice: Bool = ProcessInfo.processInfo.physicalMemory <= 4_500_000_000

    /// Mode compatibilité effectif : pas de verre dynamique empilé, fond fixe, animations réduites.
    var lite: Bool {
        switch v.compat {
        case .on: return true
        case .off: return false
        case .auto: return Self.isModestDevice || ProcessInfo.processInfo.isLowPowerModeEnabled
        }
    }

    /// Lot 01 : le Liquid Glass n'est remplacé par un matériau simple que si l'utilisateur force le mode compatibilité.
    /// Auparavant, le mode « Auto » le retirait sur les iPhone 4 Go ou en Économie d'énergie : le verre « disparaissait » après la mise à jour.
    /// En mode Auto, seules les animations coûteuses (fond animé, particules, flottement) sont allégées.
    var matteGlass: Bool { v.compat == .on }

    var sessionGapHours: Double { v.sessionGapHours }
    var medsInCurve: Bool { v.medsInCurve }
    var fps: Double { lite ? min(v.animationFPS, 24) : v.animationFPS }
}

// MARK: - Animations d'apparition

private struct AppearModifier: ViewModifier {
    let index: Int
    @ObservedObject private var settings = AppSettings.shared
    @State private var shown = false

    func body(content: Content) -> some View {
        if !settings.v.uiAnimations || UIAccessibility.isReduceMotionEnabled {
            content
        } else {
            content
                .opacity(shown ? 1 : 0)
                .offset(y: shown ? 0 : 14)
                .scaleEffect(shown ? 1 : 0.985, anchor: .top)
                .onAppear {
                    withAnimation(.spring(response: 0.45, dampingFraction: 0.86).delay(min(Double(index), 8) * 0.045)) { shown = true }
                }
        }
    }
}

extension View {
    /// Apparition douce (fondu + glissement), décalée selon l'index. Désactivable dans Réglages › Animations.
    func takoAppear(_ index: Int = 0) -> some View { modifier(AppearModifier(index: index)) }
}
