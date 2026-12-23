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
        var animationFPS: Double = 60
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
        // 51.2.1
        /// Où vivent les données : "local" (rien ne quitte l'iPhone) ou "cloud" (TakoCloud : synchro du journal et fichiers).
        var storageMode = "local"
        /// Alertes de sécurité en « sensible au facteur temps » (passent les modes Concentration).
        var urgentNotifications = false
        /// Écran qui clignote légèrement sur une fiche dangereuse.
        var dangerFlash = true
        /// Fiche substance : l'interface prend la couleur de la classe de molécule.
        var substanceTint = true
        // 51.3 : affichage personnalisé
        /// Taille du texte : -2 (très petit) … +3 (très grand), 0 = celle d'iOS.
        var textSize = 0
        var boldText = false
        var highContrast = false
        var haptics = true
        var launchIntro = true
        /// Hauteur de la courbe dans une session (points).
        var curveHeight: Double = 130
        /// Décimales affichées pour les doses (0 à 3).
        var maxDecimals = 2
        /// Masque les doses dans les listes (mode discret, l'appareil peut être vu par d'autres).
        var discreetDoses = false
        /// Accueil : message de bienvenue avec le prénom.
        var homeGreeting = true
        /// Mode démonstration : journal factice, le vrai journal n'est pas touché.
        var demoMode = false
    }

    /// Taille du texte imposée à l'app (nil = celle d'iOS).
    var dynamicType: DynamicTypeSize? {
        switch v.textSize {
        case -2: return .xSmall
        case -1: return .small
        case 1: return .xLarge
        case 2: return .xxLarge
        case 3: return .xxxLarge
        default: return nil
        }
    }

    var isCloud: Bool { v.storageMode == "cloud" }

    @Published var v: Values { didSet { save() } }
    private static let key = "takologs-app-settings-v1"

    init() {
        var start = Self.decodeMerged(UserDefaults.standard.data(forKey: Self.key)) ?? Values()
        // Passe 12 : 60 images/s par défaut. L'ancien défaut (30) est remonté une seule fois ; un autre choix est respecté.
        if !UserDefaults.standard.bool(forKey: "takologs-fps60-v1") {
            UserDefaults.standard.set(true, forKey: "takologs-fps60-v1")
            if start.animationFPS == 30 { start.animationFPS = 60 }
        }
        // 51.2.1 : un compte déjà connecté garde sa synchronisation (mode TakoCloud). Sinon, tout reste en local.
        if !UserDefaults.standard.bool(forKey: "takologs-storage-mode-v1") {
            UserDefaults.standard.set(true, forKey: "takologs-storage-mode-v1")
            if UserDefaults.standard.data(forKey: "takologs-session-user") != nil { start.storageMode = "cloud" }
        }
        v = start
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
        // 51.5 : sur Mac (Catalyst), le flou en direct des grandes fenêtres coûte cher : mode allégé par défaut.
        case .auto: return Self.isModestDevice || ProcessInfo.processInfo.isLowPowerModeEnabled || TakoPlatform.isMac
        }
    }

    /// Lot 01 : le Liquid Glass n'est remplacé par un matériau simple que si l'utilisateur force le mode compatibilité.
    /// Auparavant, le mode « Auto » le retirait sur les iPhone 4 Go ou en Économie d'énergie : le verre « disparaissait » après la mise à jour.
    /// En mode Auto, seules les animations coûteuses (fond animé, particules, flottement) sont allégées.
    var matteGlass: Bool { v.compat == .on }

    var sessionGapHours: Double { v.sessionGapHours }
    var medsInCurve: Bool { v.medsInCurve }
    var fps: Double { ProcessInfo.processInfo.isLowPowerModeEnabled ? min(v.animationFPS, 30) : v.animationFPS }
    /// Passe 12 : lignes répétées des longues listes. Sur un iPhone modeste, un verre « peint » remplace le flou en direct,
    /// qui devait être recalculé pour chaque ligne à chaque image du défilement. Le reste de l'app garde le Liquid Glass.
    var lightRows: Bool { lite }
    /// Les particules sont animées par le système : elles restent possibles sur un iPhone modeste,
    /// mais pas en économie d'énergie ni quand le mode compatibilité est forcé.
    var particlesAllowedInLite: Bool { v.compat == .auto && !ProcessInfo.processInfo.isLowPowerModeEnabled }
}

// MARK: - Animations d'apparition

private struct AppearModifier: ViewModifier {
    let index: Int
    @ObservedObject private var settings = AppSettings.shared
    @State private var shown = false

    func body(content: Content) -> some View {
        if !settings.v.uiAnimations || settings.lite || UIAccessibility.isReduceMotionEnabled {
            content
        } else {
            content
                .opacity(shown ? 1 : 0)
                .offset(y: shown ? 0 : 14)
                .scaleEffect(shown ? 1 : 0.985, anchor: .top)
                .onAppear {
                    withAnimation(.spring(response: 0.45, dampingFraction: 0.86).delay(min(Double(index), 3) * 0.045)) { shown = true }
                }
        }
    }
}

extension View {
    /// Apparition douce (fondu + glissement), décalée selon l'index. Désactivable dans Réglages › Animations.
    func takoAppear(_ index: Int = 0) -> some View { modifier(AppearModifier(index: index)) }
}
