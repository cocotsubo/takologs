import SwiftUI

// MARK: - Boissons énergisantes (51.7)
//
// Valeurs d'étiquette (caféine pour 100 ml) : Monster Energy et Red Bull 32 mg/100 ml (UE),
// Ciao Energy 80 mg par canette de 25 cl, sans taurine. Le curseur permet d'ajuster pour une autre marque.

struct EnergyDrink: Identifiable, Hashable {
    var id: String
    var emoji: String
    var name: String
    /// Caféine en mg pour 100 ml.
    var caffeinePer100: Double
    /// Taurine en mg pour 100 ml (0 = sans).
    var taurinePer100: Double
    var formats: [DrinkFormat]

    static let all: [EnergyDrink] = [
        .init(id: "monster", emoji: "🟢", name: "Monster Energy", caffeinePer100: 32, taurinePer100: 400,
              formats: [.init(name: TL("Canette (50 cl)", "Can (50 cl)"), ml: 500), .init(name: TL("Petite canette (35,5 cl)", "Small can (35.5 cl)"), ml: 355)]),
        .init(id: "redbull", emoji: "🐂", name: "Red Bull", caffeinePer100: 32, taurinePer100: 400,
              formats: [.init(name: TL("Canette (25 cl)", "Can (25 cl)"), ml: 250), .init(name: TL("Canette (35,5 cl)", "Can (35.5 cl)"), ml: 355),
                        .init(name: TL("Grande canette (47,3 cl)", "Large can (47.3 cl)"), ml: 473)]),
        .init(id: "ciao", emoji: "🍑", name: "Ciao Energy", caffeinePer100: 32, taurinePer100: 0,
              formats: [.init(name: TL("Canette (25 cl)", "Can (25 cl)"), ml: 250)]),
        .init(id: "other", emoji: "⚡", name: TL("Autre boisson énergisante", "Other energy drink"), caffeinePer100: 32, taurinePer100: 0,
              formats: [.init(name: TL("Canette (25 cl)", "Can (25 cl)"), ml: 250), .init(name: TL("Canette (50 cl)", "Can (50 cl)"), ml: 500)]),
    ]

    static let searchWords = "energy energie énergie énergisante energisante monster redbull red bull ciao canette boisson"
}

/// Raccourcis « Boissons énergisantes » dans la recherche d'ajout de prise.
struct EnergyDrinkStrip: View {
    var onPick: (EnergyDrink) -> Void
    @Environment(\.palette) private var p
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(TL("Boissons énergisantes", "Energy drinks")).font(.tako(.footnote, weight: .bold)).foregroundStyle(p.secondary)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(EnergyDrink.all) { d in
                        TakoChip(text: "\(d.emoji) \(d.name)", selected: false) { onPick(d) }
                    }
                }
            }
        }
    }
}

/// Carte « Boisson énergisante » de l'ajout de prise (substance Caféine) : calcule les mg de caféine.
struct EnergyDrinkCard: View {
    @Binding var doseText: String
    @Binding var unit: String
    @Binding var notes: String
    var preset: EnergyDrink?
    @Environment(\.palette) private var p

    @State private var drink: EnergyDrink?
    @State private var format: DrinkFormat?
    @State private var count = 1
    @State private var per100: Double = 32

    private var ml: Double { (format?.ml ?? 0) * Double(count) }
    private var caffeine: Double { ml * per100 / 100 }
    private var taurine: Double { ml * (drink?.taurinePer100 ?? 0) / 100 }

    var body: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                Label(TL("Boisson énergisante", "Energy drink"), systemImage: "bolt.fill").font(.tako(.headline))
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(EnergyDrink.all) { d in
                            TakoChip(text: "\(d.emoji) \(d.name)", selected: drink?.id == d.id) { select(d) }
                        }
                    }
                }
                if let d = drink {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(d.formats) { f in TakoChip(text: f.name, selected: format == f) { format = f; apply() } }
                        }
                    }
                    Stepper(value: $count, in: 1...10) {
                        Text(TL("Canettes : \(count)", "Cans: \(count)")).font(.tako(.subheadline, weight: .semibold))
                    }
                    .onChange(of: count) { _, _ in apply() }
                    HStack {
                        Text(TL("Caféine", "Caffeine")).font(.tako(.subheadline))
                        Slider(value: $per100, in: 10...60, step: 1).onChange(of: per100) { _, _ in apply() }
                        Text("\(Int(per100)) mg/100 ml").font(.tako(.caption, weight: .bold)).monospacedDigit().frame(width: 96, alignment: .trailing)
                    }
                    HStack(spacing: 14) {
                        stat("\(Int(caffeine.rounded())) mg", TL("de caféine", "caffeine"))
                        stat(taurine > 0 ? "\(Int(taurine.rounded())) mg" : "–", TL("de taurine", "taurine"))
                    }
                    if caffeine >= 200 {
                        RiskBanner(kind: .caution, title: TL("Beaucoup de caféine", "A lot of caffeine"),
                                   message: TL("Au-delà de 200 mg d'un coup (400 mg par jour pour un adulte), palpitations, anxiété et insomnie deviennent fréquentes. Avec de l'alcool, la caféine masque l'ivresse sans baisser l'alcoolémie.",
                                               "Above 200 mg at once (400 mg a day for an adult), palpitations, anxiety and insomnia become common. With alcohol, caffeine hides drunkenness without lowering blood alcohol."))
                    }
                    Text(TL("Valeurs d'étiquette indicatives : vérifie la canette, les recettes changent selon les pays et les parfums.",
                            "Indicative label values: check the can, recipes vary by country and flavour."))
                        .font(.tako(.caption)).foregroundStyle(p.secondary)
                }
            }
        }
        .onAppear { if drink == nil, let pr = preset { select(pr) } }
    }

    private func stat(_ v: String, _ l: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(v).font(.tako(size: 26, weight: .bold, heading: true)).foregroundStyle(p.accent)
            Text(l).font(.tako(.caption)).foregroundStyle(p.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func select(_ d: EnergyDrink) {
        drink = d; format = d.formats.first; count = 1; per100 = d.caffeinePer100
        apply()
    }

    private func apply() {
        guard let d = drink, let f = format else { return }
        unit = "mg"
        doseText = "\(Int(caffeine.rounded()))"
        let line = "\(d.emoji) \(count) × \(d.name) – \(f.name) · \(Int(caffeine.rounded())) mg caféine" + (taurine > 0 ? " · \(Int(taurine.rounded())) mg taurine" : "")
        var lines = notes.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        lines.removeAll { l in EnergyDrink.all.contains { l.hasPrefix($0.emoji + " ") && l.contains(" × ") } }
        notes = ([line] + lines.filter { !$0.isEmpty }).joined(separator: "\n")
    }
}
