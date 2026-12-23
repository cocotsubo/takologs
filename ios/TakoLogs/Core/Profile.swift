import Foundation
import SwiftUI
import UIKit

/// Niveau de tolérance déclaré par l'utilisateur pour une famille de substances.
enum ToleranceLevel: Int, Codable, CaseIterable, Identifiable {
    case none = 0, low, medium, high
    var id: Int { rawValue }
    var label: String {
        switch self {
        case .none: return TL("Aucune", "None")
        case .low: return TL("Faible", "Low")
        case .medium: return TL("Moyenne", "Medium")
        case .high: return TL("Élevée", "High")
        }
    }
}

/// Familles demandées à l'onboarding (clés = catégories du catalogue).
struct ToleranceFamily: Identifiable {
    var id: String
    var emoji: String
    var fr: String
    var en: String
    var label: String { TL(fr, en) }

    static let all: [ToleranceFamily] = [
        .init(id: "stimulant", emoji: "⚡️", fr: "Stimulants", en: "Stimulants"),
        .init(id: "depressant", emoji: "🌙", fr: "Sédatifs / dépresseurs", en: "Sedatives / depressants"),
        .init(id: "dissociative", emoji: "🌀", fr: "Dissociatifs", en: "Dissociatives"),
        .init(id: "psychedelic", emoji: "🍄", fr: "Psychédéliques", en: "Psychedelics"),
        .init(id: "empathogen", emoji: "💗", fr: "Empathogènes", en: "Empathogens"),
        .init(id: "opioid", emoji: "💤", fr: "Opioïdes", en: "Opioids"),
        .init(id: "cannabinoid", emoji: "🌿", fr: "Cannabinoïdes", en: "Cannabinoids"),
        .init(id: "alcohol", emoji: "🍷", fr: "Alcool", en: "Alcohol"),
    ]
}

/// Traitements qui changent vraiment les interactions (IMAO, ISRS, lithium…).
struct MedicationFlag: Identifiable {
    var id: String
    var fr: String
    var en: String
    var label: String { TL(fr, en) }
    static let all: [MedicationFlag] = [
        .init(id: "ssri", fr: "Antidépresseur ISRS / IRSN", en: "SSRI / SNRI antidepressant"),
        .init(id: "maoi", fr: "IMAO (ou harmala)", en: "MAOI (or harmala)"),
        .init(id: "lithium", fr: "Lithium", en: "Lithium"),
        .init(id: "tramadol", fr: "Tramadol", en: "Tramadol"),
        .init(id: "benzo", fr: "Benzodiazépines", en: "Benzodiazepines"),
        .init(id: "stimrx", fr: "Stimulant prescrit (TDAH)", en: "Prescribed stimulant (ADHD)"),
    ]
}

struct UserProfile: Codable, Equatable {
    var firstName: String = ""
    var weightKg: Double = 0
    var heightCm: Double = 0
    /// "m", "f", "x" (pour l'alcoolémie Widmark).
    var sex: String = ""
    var ageRange: String = ""
    var tolerance: [String: Int] = [:]
    var medications: [String] = []
    var notes: String = ""

    func level(_ family: String) -> ToleranceLevel { ToleranceLevel(rawValue: tolerance[family] ?? 0) ?? .none }

    var bmi: Double? {
        guard weightKg > 0, heightCm > 0 else { return nil }
        let m = heightCm / 100
        return weightKg / (m * m)
    }

    /// Résumé envoyé à l'IA (jamais au serveur autrement).
    var aiSummary: String {
        var parts: [String] = []
        if !firstName.isEmpty { parts.append("Prénom : \(firstName)") }
        if weightKg > 0 { parts.append("Poids : \(Int(weightKg)) kg") }
        if heightCm > 0 { parts.append("Taille : \(Int(heightCm)) cm") }
        if !sex.isEmpty { parts.append("Sexe : \(sex)") }
        if !ageRange.isEmpty { parts.append("Âge : \(ageRange)") }
        let tol = ToleranceFamily.all.compactMap { f -> String? in
            let l = level(f.id); return l == .none ? nil : "\(f.fr) \(l.label.lowercased())"
        }
        if !tol.isEmpty { parts.append("Tolérance : " + tol.joined(separator: ", ")) }
        let meds = MedicationFlag.all.filter { medications.contains($0.id) }.map(\.fr)
        if !meds.isEmpty { parts.append("Traitements : " + meds.joined(separator: ", ")) }
        return parts.joined(separator: " · ")
    }
}

/// Profil + état du premier démarrage + options (Santé, sauvegarde iCloud).
@MainActor
final class ProfileStore: ObservableObject {
    static let shared = ProfileStore()
    private static let key = "takologs-profile-v1"

    @Published var profile: UserProfile { didSet { save() } }
    @Published var onboardingDone: Bool { didSet { UserDefaults.standard.set(onboardingDone, forKey: "takologs-onboarding-done") } }
    @Published var healthEnabled: Bool { didSet { UserDefaults.standard.set(healthEnabled, forKey: "takologs-health-enabled") } }
    @Published private(set) var avatar: UIImage?

    private static var avatarURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("avatar.jpg")
    }

    /// Photo de profil : recadrée en carré 512 px et stockée sur l'appareil.
    func setAvatar(_ image: UIImage?) {
        // 51.9.4 : la photo suit côté contacts TakoApp (si « Montrer ma photo à mes contacts » est activé).
        defer { Task { @MainActor in await SocialStore.shared.syncPhoto() } }
        guard let image else {
            try? FileManager.default.removeItem(at: Self.avatarURL)
            avatar = nil
            return
        }
        let side = min(image.size.width, image.size.height)
        let crop = CGRect(x: (image.size.width - side) / 2, y: (image.size.height - side) / 2, width: side, height: side)
        let r = UIGraphicsImageRenderer(size: CGSize(width: 512, height: 512))
        let out = r.image { _ in
            image.draw(in: CGRect(x: -crop.minX * 512 / side, y: -crop.minY * 512 / side,
                                  width: image.size.width * 512 / side, height: image.size.height * 512 / side))
        }
        if let d = out.jpegData(compressionQuality: 0.85) { try? d.write(to: Self.avatarURL, options: .atomic) }
        avatar = out
    }

    init() {
        if let d = UserDefaults.standard.data(forKey: Self.key), let p = try? JSONDecoder().decode(UserProfile.self, from: d) {
            profile = p
        } else {
            var p = UserProfile()
            p.firstName = UserDefaults.standard.string(forKey: "takologs-display-name") ?? ""
            profile = p
        }
        onboardingDone = UserDefaults.standard.bool(forKey: "takologs-onboarding-done")
        healthEnabled = UserDefaults.standard.bool(forKey: "takologs-health-enabled")
        if let d = try? Data(contentsOf: Self.avatarURL) { avatar = UIImage(data: d) }
    }

    private func save() {
        if let d = try? JSONEncoder().encode(profile) { UserDefaults.standard.set(d, forKey: Self.key) }
        UserDefaults.standard.set(profile.firstName, forKey: "takologs-display-name")
    }

    var name: String { profile.firstName.trimmingCharacters(in: .whitespaces) }

    /// « Salut Laurent » / « Hello Laurent » selon l'heure.
    var greeting: String {
        let h = Calendar.current.component(.hour, from: Date())
        let base: String
        switch h {
        case 5..<12: base = TL("Bonjour", "Good morning")
        case 12..<18: base = TL("Salut", "Hello")
        case 18..<23: base = TL("Bonsoir", "Good evening")
        default: base = TL("Bonne nuit", "Hey")
        }
        return name.isEmpty ? base : "\(base) \(name)"
    }

    /// Note adaptée à la tolérance déclarée pour une catégorie.
    func toleranceHint(for category: String) -> String? {
        let fam = category == "medication" ? "" : category
        guard !fam.isEmpty else { return nil }
        switch profile.level(fam) {
        case .none:
            return TL("Tu as indiqué ne pas avoir de tolérance à cette famille : commence par la dose légère.",
                      "You said you have no tolerance to this family: start with the light dose.")
        case .high:
            return TL("Tolérance élevée déclarée : les effets peuvent être plus faibles, mais les risques (cœur, mélanges) ne baissent pas.",
                      "High tolerance declared: effects may be weaker, but risks (heart, mixing) do not go down.")
        default: return nil
        }
    }

    /// Avertissements liés aux traitements déclarés pour une substance.
    func medicationWarnings(for s: Substance?) -> [String] {
        guard let s else { return [] }
        var out: [String] = []
        let meds = Set(profile.medications)
        let sero = s.neurotransmitters.contains("serotonin") || ["empathogen", "psychedelic"].contains(s.category)
        if meds.contains("maoi") && (sero || s.category == "stimulant") {
            out.append(TL("Tu as déclaré un IMAO : combinaison potentiellement mortelle (syndrome sérotoninergique, crise hypertensive).",
                          "You declared an MAOI: potentially lethal combination (serotonin syndrome, hypertensive crisis)."))
        }
        if meds.contains("ssri") && s.category == "empathogen" {
            out.append(TL("ISRS déclaré : l'effet est souvent fortement atténué — ne pas compenser en augmentant la dose.",
                          "SSRI declared: the effect is often strongly blunted — do not compensate by raising the dose."))
        }
        if meds.contains("lithium") && s.category == "psychedelic" {
            out.append(TL("Lithium + psychédélique : risque de convulsions rapporté. À éviter.",
                          "Lithium + psychedelic: seizure risk reported. Avoid."))
        }
        if meds.contains("tramadol") && (sero || s.category == "stimulant") {
            out.append(TL("Tramadol déclaré : baisse du seuil de convulsion et risque sérotoninergique.",
                          "Tramadol declared: lowers seizure threshold and adds serotonin risk."))
        }
        if meds.contains("benzo") && (s.category == "depressant" || s.category == "opioid") {
            out.append(TL("Benzodiazépines déclarées : dépression respiratoire cumulée avec cette substance.",
                          "Benzodiazepines declared: combined respiratory depression with this substance."))
        }
        return out
    }
}


/// Avatar rond : photo de profil, sinon initiale sur la couleur du thème.
struct AvatarView: View {
    var size: CGFloat = 44
    @EnvironmentObject private var store: ProfileStore
    @Environment(\.palette) private var p

    var body: some View {
        Group {
            if let img = store.avatar {
                Image(uiImage: img).resizable().scaledToFill()
            } else {
                Text(String(store.name.prefix(1)).uppercased().isEmpty ? "🐙" : String(store.name.prefix(1)).uppercased())
                    .font(TakoFonts.heading(size * 0.45))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(LinearGradient(colors: [p.accent, p.accent.opacity(0.6)], startPoint: .topLeading, endPoint: .bottomTrailing))
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay(Circle().stroke(Color.white.opacity(0.6), lineWidth: 1.5))
    }
}
