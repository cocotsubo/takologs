import SwiftUI

// MARK: - Boissons alcoolisées (51.2.1)
//
// Calcul : grammes d'alcool pur = volume (ml) × degré (%) / 100 × 0,789 (densité de l'éthanol).
// Un « verre standard » (unité du catalogue pour l'Alcool) = 10 g d'alcool pur (référence France / Santé publique France).

struct DrinkFormat: Identifiable, Hashable {
    var id: String { name }
    var name: String
    var ml: Double
}

struct DrinkPart: Hashable {
    var ml: Double
    var abv: Double
}

struct AlcoholDrink: Identifiable, Hashable {
    enum Kind: String, CaseIterable { case beer, wine, spirit, cocktail }
    var id: String
    var emoji: String
    var name: String
    var kind: Kind
    /// Degré par défaut (%), modifiable.
    var abv: Double
    var formats: [DrinkFormat]
    /// Pour un cocktail : les alcools qu'il contient (par portion). Vide = boisson simple.
    var recipe: [DrinkPart] = []
    var note: String? = nil

    static let gramsPerStandard = 10.0

    /// Grammes d'alcool pur pour un format donné.
    func grams(format: DrinkFormat, abv customAbv: Double? = nil) -> Double {
        if !recipe.isEmpty {
            let base = recipe.reduce(0) { $0 + $1.ml * $1.abv / 100 * 0.789 }
            let ref = formats.first?.ml ?? format.ml
            return base * format.ml / ref
        }
        return format.ml * (customAbv ?? abv) / 100 * 0.789
    }

    static let shot = DrinkFormat(name: TL("Shot (4 cl)", "Shot (4 cl)"), ml: 40)
    static let tumbler = DrinkFormat(name: TL("Verre (2,5 cl, bar)", "Bar measure (2.5 cl)"), ml: 25)
    static let doubleShot = DrinkFormat(name: TL("Double (8 cl)", "Double (8 cl)"), ml: 80)

    static let all: [AlcoholDrink] = [
        // Bières
        .init(id: "beer", emoji: "🍺", name: TL("Bière blonde", "Lager"), kind: .beer, abv: 5,
              formats: [.init(name: TL("Demi (25 cl)", "Half (25 cl)"), ml: 250), .init(name: TL("Canette (33 cl)", "Can (33 cl)"), ml: 330),
                        .init(name: TL("Pinte (50 cl)", "Pint (50 cl)"), ml: 500), .init(name: TL("Grande canette (50 cl)", "Tall can (50 cl)"), ml: 500)]),
        .init(id: "strongbeer", emoji: "🍺", name: TL("Bière forte / IPA", "Strong beer / IPA"), kind: .beer, abv: 8,
              formats: [.init(name: TL("Bouteille (33 cl)", "Bottle (33 cl)"), ml: 330), .init(name: TL("Pinte (50 cl)", "Pint (50 cl)"), ml: 500)]),
        .init(id: "cider", emoji: "🍏", name: TL("Cidre", "Cider"), kind: .beer, abv: 4.5,
              formats: [.init(name: TL("Bolée (25 cl)", "Bowl (25 cl)"), ml: 250), .init(name: TL("Bouteille (33 cl)", "Bottle (33 cl)"), ml: 330)]),
        // Vins
        .init(id: "wine", emoji: "🍷", name: TL("Vin rouge / blanc / rosé", "Wine"), kind: .wine, abv: 12.5,
              formats: [.init(name: TL("Verre (12,5 cl)", "Glass (12.5 cl)"), ml: 125), .init(name: TL("Grand verre (17 cl)", "Large glass (17 cl)"), ml: 170),
                        .init(name: TL("Bouteille (75 cl)", "Bottle (75 cl)"), ml: 750)]),
        .init(id: "champagne", emoji: "🥂", name: TL("Champagne / Prosecco", "Champagne / Prosecco"), kind: .wine, abv: 12,
              formats: [.init(name: TL("Flûte (10 cl)", "Flute (10 cl)"), ml: 100), .init(name: TL("Bouteille (75 cl)", "Bottle (75 cl)"), ml: 750)]),
        .init(id: "porto", emoji: "🍷", name: TL("Porto / Martini / Apéritif", "Port / vermouth"), kind: .wine, abv: 18,
              formats: [.init(name: TL("Verre (7 cl)", "Glass (7 cl)"), ml: 70)]),
        // Spiritueux
        .init(id: "vodka", emoji: "🍸", name: "Vodka", kind: .spirit, abv: 40, formats: [shot, tumbler, doubleShot]),
        .init(id: "whisky", emoji: "🥃", name: "Whisky", kind: .spirit, abv: 40, formats: [.init(name: TL("Dose (4 cl)", "Measure (4 cl)"), ml: 40), tumbler, doubleShot]),
        .init(id: "tequila", emoji: "🌵", name: "Tequila", kind: .spirit, abv: 38, formats: [shot, tumbler, doubleShot]),
        .init(id: "rum", emoji: "🏴‍☠️", name: TL("Rhum", "Rum"), kind: .spirit, abv: 40, formats: [shot, tumbler, doubleShot]),
        .init(id: "rhumagricole", emoji: "🌴", name: TL("Rhum agricole", "Rhum agricole"), kind: .spirit, abv: 50, formats: [shot, tumbler]),
        .init(id: "gin", emoji: "🫒", name: "Gin", kind: .spirit, abv: 40, formats: [shot, tumbler, doubleShot]),
        .init(id: "pastis", emoji: "🌿", name: "Pastis", kind: .spirit, abv: 45, formats: [.init(name: TL("Dose (2 cl) + eau", "2 cl + water"), ml: 20), .init(name: TL("Mauresque / Perroquet (2 cl)", "With syrup (2 cl)"), ml: 20)]),
        .init(id: "liqueur", emoji: "🍯", name: TL("Liqueur (Jäger, Get 27…)", "Liqueur (Jäger…)"), kind: .spirit, abv: 30, formats: [shot, tumbler]),
        .init(id: "absinthe", emoji: "🧚", name: "Absinthe", kind: .spirit, abv: 68, formats: [.init(name: TL("Dose (3 cl)", "Measure (3 cl)"), ml: 30)]),
        // Cocktails et mélanges (portion standard de bar)
        .init(id: "mojito", emoji: "🍃", name: "Mojito", kind: .cocktail, abv: 0, formats: [.init(name: TL("Verre (30 cl)", "Glass (30 cl)"), ml: 300)],
              recipe: [.init(ml: 50, abv: 40)]),
        .init(id: "gintonic", emoji: "🫧", name: "Gin tonic", kind: .cocktail, abv: 0, formats: [.init(name: TL("Verre (25 cl)", "Glass (25 cl)"), ml: 250), .init(name: TL("Double", "Double"), ml: 500)],
              recipe: [.init(ml: 40, abv: 40)]),
        .init(id: "vodkaredbull", emoji: "⚡", name: "Vodka Red Bull", kind: .cocktail, abv: 0, formats: [.init(name: TL("Verre (25 cl)", "Glass (25 cl)"), ml: 250)],
              recipe: [.init(ml: 40, abv: 40)],
              note: TL("Alcool + caféine : on sent moins l'ivresse et on boit plus. Risque cardiaque accru.", "Alcohol + caffeine: you feel less drunk and drink more. Higher heart risk.")),
        .init(id: "cubalibre", emoji: "🥤", name: "Cuba libre / Rhum-coca", kind: .cocktail, abv: 0, formats: [.init(name: TL("Verre (25 cl)", "Glass (25 cl)"), ml: 250)],
              recipe: [.init(ml: 40, abv: 40)]),
        .init(id: "margarita", emoji: "🍹", name: "Margarita", kind: .cocktail, abv: 0, formats: [.init(name: TL("Verre (15 cl)", "Glass (15 cl)"), ml: 150)],
              recipe: [.init(ml: 50, abv: 38), .init(ml: 20, abv: 40)]),
        .init(id: "spritz", emoji: "🍊", name: "Spritz", kind: .cocktail, abv: 0, formats: [.init(name: TL("Verre (25 cl)", "Glass (25 cl)"), ml: 250)],
              recipe: [.init(ml: 90, abv: 11), .init(ml: 60, abv: 11)]),
        .init(id: "tipunch", emoji: "🍋", name: "Ti-punch", kind: .cocktail, abv: 0, formats: [.init(name: TL("Verre (5 cl)", "Glass (5 cl)"), ml: 50)],
              recipe: [.init(ml: 50, abv: 50)]),
        .init(id: "longisland", emoji: "🧊", name: "Long Island iced tea", kind: .cocktail, abv: 0, formats: [.init(name: TL("Verre (30 cl)", "Glass (30 cl)"), ml: 300)],
              recipe: [.init(ml: 15, abv: 40), .init(ml: 15, abv: 40), .init(ml: 15, abv: 40), .init(ml: 15, abv: 38), .init(ml: 15, abv: 30)],
              note: TL("5 alcools dans un verre : environ 2,5 verres standard.", "5 spirits in one glass: about 2.5 standard drinks.")),
        .init(id: "pinacolada", emoji: "🥥", name: TL("Piña colada", "Piña colada"), kind: .cocktail, abv: 0, formats: [.init(name: TL("Verre (25 cl)", "Glass (25 cl)"), ml: 250)],
              recipe: [.init(ml: 50, abv: 40)]),
        .init(id: "kir", emoji: "🍇", name: "Kir", kind: .cocktail, abv: 0, formats: [.init(name: TL("Verre (12 cl)", "Glass (12 cl)"), ml: 120)],
              recipe: [.init(ml: 100, abv: 12), .init(ml: 20, abv: 16)]),
        .init(id: "sangria", emoji: "🍓", name: "Sangria", kind: .cocktail, abv: 0, formats: [.init(name: TL("Verre (20 cl)", "Glass (20 cl)"), ml: 200)],
              recipe: [.init(ml: 120, abv: 12), .init(ml: 10, abv: 40)]),
        .init(id: "punch", emoji: "🍹", name: TL("Punch maison", "Homemade punch"), kind: .cocktail, abv: 0, formats: [.init(name: TL("Gobelet (20 cl)", "Cup (20 cl)"), ml: 200)],
              recipe: [.init(ml: 50, abv: 40)],
              note: TL("Dosage très variable : compte large.", "Strength varies a lot: count generously.")),
    ]
}

extension AlcoholDrink.Kind {
    var label: String {
        switch self {
        case .beer: return TL("Bières & cidres", "Beers & ciders")
        case .wine: return TL("Vins", "Wines")
        case .spirit: return TL("Spiritueux", "Spirits")
        case .cocktail: return TL("Cocktails & mélanges", "Cocktails & mixes")
        }
    }
}

/// Carte « Boisson » de l'ajout de prise : remplit la dose en verres standard.
struct AlcoholDrinkCard: View {
    @Binding var doseText: String
    @Binding var unit: String
    @Binding var notes: String
    @Environment(\.palette) private var p

    @State private var kind: AlcoholDrink.Kind = .beer
    @State private var drink: AlcoholDrink?
    @State private var format: DrinkFormat?
    @State private var count = 1
    @State private var abv: Double = 5

    private var grams: Double {
        guard let d = drink, let f = format else { return 0 }
        return d.grams(format: f, abv: d.recipe.isEmpty ? abv : nil) * Double(count)
    }
    private var standard: Double { grams / AlcoholDrink.gramsPerStandard }

    var body: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                Label(TL("Ta boisson", "Your drink"), systemImage: "wineglass.fill").font(.tako(.headline))
                Picker("", selection: $kind) {
                    ForEach(AlcoholDrink.Kind.allCases, id: \.self) { Text($0.label).tag($0) }
                }
                .pickerStyle(.segmented)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(AlcoholDrink.all.filter { $0.kind == kind }) { d in
                            TakoChip(text: "\(d.emoji) \(d.name)", selected: drink?.id == d.id) { select(d) }
                        }
                    }
                }

                if let d = drink {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(d.formats) { f in
                                TakoChip(text: f.name, selected: format == f) { format = f; apply() }
                            }
                        }
                    }
                    HStack {
                        Stepper(value: $count, in: 1...30) {
                            Text(TL("Quantité : \(count)", "Quantity: \(count)")).font(.tako(.subheadline, weight: .semibold))
                        }
                        .onChange(of: count) { _, _ in apply() }
                    }
                    if d.recipe.isEmpty {
                        HStack {
                            Text(TL("Degré", "ABV")).font(.tako(.subheadline))
                            Slider(value: $abv, in: d.kind == .spirit ? 15...75 : (d.kind == .wine ? 5...22 : 0.5...14), step: 0.5)
                                .onChange(of: abv) { _, _ in apply() }
                            Text("\(fmtNumber(abv)) %").font(.tako(.subheadline, weight: .bold)).monospacedDigit().frame(width: 58, alignment: .trailing)
                        }
                    }
                    HStack(spacing: 14) {
                        stat(fmtNumber((standard * 10).rounded() / 10), TL("verres standard", "standard drinks"))
                        stat("\(Int(grams.rounded())) g", TL("d'alcool pur", "pure alcohol"))
                    }
                    if let n = d.note {
                        RiskBanner(kind: .caution, title: d.name, message: n)
                    }
                    Text(TL("1 verre standard = 10 g d'alcool pur (25 cl de bière à 5 %, 10 cl de vin à 12 %, 3 cl d'alcool fort à 40 %). Au-delà de 2 par jour, les risques augmentent.",
                            "1 standard drink = 10 g pure alcohol (25 cl beer at 5%, 10 cl wine at 12%, 3 cl spirits at 40%). Above 2 a day, risks go up."))
                        .font(.tako(.caption)).foregroundStyle(p.secondary)
                }
            }
        }
    }

    private func stat(_ v: String, _ l: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(v).font(.tako(size: 26, weight: .bold, heading: true)).foregroundStyle(p.accent)
            Text(l).font(.tako(.caption)).foregroundStyle(p.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func select(_ d: AlcoholDrink) {
        drink = d
        format = d.formats.first
        abv = d.abv
        count = 1
        apply()
    }

    /// Écrit la dose (verres standard) et une note lisible pour le journal.
    private func apply() {
        guard let d = drink, let f = format else { return }
        unit = "verre"
        doseText = fmtNumber((standard * 10).rounded() / 10)
        let degree = d.recipe.isEmpty ? " à \(fmtNumber(abv)) %" : ""
        let line = "\(d.emoji) \(count) × \(d.name) – \(f.name)\(degree) · \(Int(grams.rounded())) g"
        // Remplace la ligne boisson précédente si elle existe.
        var lines = notes.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        lines.removeAll { l in AlcoholDrink.all.contains { l.hasPrefix($0.emoji + " ") && l.contains(" × ") } }
        notes = ([line] + lines.filter { !$0.isEmpty }).joined(separator: "\n")
    }
}
