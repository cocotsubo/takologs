import SwiftUI

// MARK: - 60.0 : café par marque / format, et formes de cannabis

/// Un café (ou boisson caféinée) avec sa teneur publiée. `lo`…`hi` en mg par tasse/portion.
struct CoffeeChoice: Identifiable, Hashable {
    var id: String
    var group: String
    var name: String
    var lo: Double
    var hi: Double
    var emoji: String = "☕️"
    var mid: Double { (lo + hi) / 2 }
    var label: String { lo == hi ? "\(fmtNumber(lo)) mg" : "\(fmtNumber(lo))–\(fmtNumber(hi)) mg" }

    /// Valeurs publiées : EFSA (expresso 60 ml = 80 mg, filtre 200 ml = 90 mg, thé noir 220 ml = 50 mg, cola 355 ml = 40 mg),
    /// FAQ Nespresso (Original 50–100 mg, Kazaar 120 mg ; Vertuo Espresso 60–150, Gran Lungo 120–200, Mug 130–200,
    /// Carafe 230–250 mg la capsule), Starbucks (tailles américaines, 75 mg par shot d'expresso).
    static let all: [CoffeeChoice] = [
        .init(id: "espresso", group: TL("Classique", "Classic"), name: TL("Expresso (60 ml)", "Espresso (60 ml)"), lo: 80, hi: 80),
        .init(id: "double", group: TL("Classique", "Classic"), name: TL("Double expresso", "Double espresso"), lo: 160, hi: 160),
        .init(id: "filtre200", group: TL("Classique", "Classic"), name: TL("Filtre · tasse 200 ml", "Filter · 200 ml cup"), lo: 90, hi: 90),
        .init(id: "filtre300", group: TL("Classique", "Classic"), name: TL("Filtre · mug 300 ml", "Filter · 300 ml mug"), lo: 135, hi: 135),
        .init(id: "deca", group: TL("Classique", "Classic"), name: TL("Décaféiné", "Decaf"), lo: 2, hi: 7),
        .init(id: "the", group: TL("Classique", "Classic"), name: TL("Thé noir (220 ml)", "Black tea (220 ml)"), lo: 50, hi: 50, emoji: "🫖"),
        .init(id: "cola", group: TL("Classique", "Classic"), name: TL("Cola (canette 355 ml)", "Cola (355 ml can)"), lo: 40, hi: 40, emoji: "🥤"),
        .init(id: "nes-original", group: "Nespresso Original", name: TL("Capsule Original", "Original capsule"), lo: 50, hi: 100),
        .init(id: "nes-kazaar", group: "Nespresso Original", name: "Kazaar", lo: 120, hi: 120),
        .init(id: "vertuo-espresso", group: "Nespresso Vertuo", name: "Espresso", lo: 60, hi: 150),
        .init(id: "vertuo-granlungo", group: "Nespresso Vertuo", name: "Gran Lungo", lo: 120, hi: 200),
        .init(id: "vertuo-mug", group: "Nespresso Vertuo", name: "Mug", lo: 130, hi: 200),
        .init(id: "vertuo-carafe", group: "Nespresso Vertuo", name: TL("Carafe (capsule entière)", "Carafe (whole capsule)"), lo: 230, hi: 250),
        .init(id: "sb-shot", group: "Starbucks", name: TL("Shot d'expresso", "Espresso shot"), lo: 75, hi: 75),
        .init(id: "sb-amer-tall", group: "Starbucks", name: "Americano Tall", lo: 150, hi: 150),
        .init(id: "sb-amer-grande", group: "Starbucks", name: "Americano Grande", lo: 225, hi: 225),
        .init(id: "sb-amer-venti", group: "Starbucks", name: "Americano Venti", lo: 300, hi: 300),
        .init(id: "sb-pike-tall", group: "Starbucks", name: TL("Filtre Pike Place Tall", "Pike Place Tall"), lo: 235, hi: 235),
        .init(id: "sb-pike-grande", group: "Starbucks", name: TL("Filtre Pike Place Grande", "Pike Place Grande"), lo: 310, hi: 310),
        .init(id: "sb-pike-venti", group: "Starbucks", name: TL("Filtre Pike Place Venti", "Pike Place Venti"), lo: 410, hi: 410),
    ]
    static var groups: [String] { all.reduce(into: [String]()) { if !$0.contains($1.group) { $0.append($1.group) } } }
}

/// Carte « Café » dans l'ajout de caféine : marque, format, nombre de tasses → mg.
struct CoffeeCard: View {
    @Binding var doseText: String
    @Binding var unit: String
    @Binding var notes: String
    @Environment(\.palette) private var p
    @State private var group = CoffeeChoice.groups.first ?? ""
    @State private var choice: CoffeeChoice?
    @State private var cups = 1

    var body: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                Label(TL("Café et thé", "Coffee and tea"), systemImage: "cup.and.saucer.fill").font(.tako(.headline))
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(CoffeeChoice.groups, id: \.self) { g in
                            TakoChip(text: g, selected: group == g) { withAnimation(.snappy) { group = g } }
                        }
                    }
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(CoffeeChoice.all.filter { $0.group == group }) { c in
                            Button { choice = c; apply() } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("\(c.emoji) \(c.name)").font(.tako(.caption, weight: .bold))
                                    Text(c.label).font(.tako(.caption2)).foregroundStyle(p.secondary).monospacedDigit()
                                }
                                .padding(.horizontal, 12).padding(.vertical, 8)
                                .background(RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .fill(choice == c ? p.accent.opacity(0.28) : p.foreground.opacity(0.07)))
                                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .stroke(choice == c ? p.accent : .clear, lineWidth: 1.5))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                if let c = choice {
                    Stepper(value: $cups, in: 1...10) {
                        Text(TL("\(cups) × \(c.name)", "\(cups) × \(c.name)")).font(.tako(.subheadline, weight: .bold))
                    }
                    .onChange(of: cups) { _, _ in apply() }
                    Text(c.lo == c.hi
                         ? TL("≈ \(fmtNumber(c.mid * Double(cups))) mg de caféine", "≈ \(fmtNumber(c.mid * Double(cups))) mg of caffeine")
                         : TL("≈ \(fmtNumber(c.mid * Double(cups))) mg (entre \(fmtNumber(c.lo * Double(cups))) et \(fmtNumber(c.hi * Double(cups))) mg selon la variété)",
                              "≈ \(fmtNumber(c.mid * Double(cups))) mg (\(fmtNumber(c.lo * Double(cups)))–\(fmtNumber(c.hi * Double(cups))) mg depending on the blend)"))
                        .font(.tako(.footnote, weight: .bold)).foregroundStyle(p.accent)
                }
                Text(TL("Sources : EFSA, Nespresso, Starbucks (tailles US). La teneur varie selon le café et la préparation.",
                        "Sources: EFSA, Nespresso, Starbucks (US sizes). Content varies with the coffee and how it's made."))
                    .font(.tako(.caption2)).foregroundStyle(p.secondary)
            }
        }
    }

    private func apply() {
        guard let c = choice else { return }
        doseText = fmtNumber((c.mid * Double(cups)).rounded())
        unit = "mg"
        let tag = "\(c.emoji) \(cups) × \(c.group == CoffeeChoice.all.first?.group ? "" : c.group + " ")\(c.name)"
        // Remplace l'étiquette café précédente sans toucher au reste de la note.
        let kept = notes.split(separator: "\n").filter { !$0.hasPrefix("☕️") && !$0.hasPrefix("🫖") && !$0.hasPrefix("🥤") }
        notes = ([tag] + kept.map(String.init)).joined(separator: "\n")
        Haptics.tap()
    }
}

/// Formes de cannabis. Puissance qualitative seulement : la teneur en THC varie énormément d'un produit à l'autre.
struct CannabisForm: Identifiable, Hashable {
    var id: String
    var name: String
    var detail: String
    var potency: Int          // 1 faible … 4 extrême
    var route: String
    var tip: String

    var potencyLabel: String {
        switch potency {
        case 1: return TL("Puissance faible", "Low potency")
        case 2: return TL("Puissance variable", "Variable potency")
        case 3: return TL("Puissance élevée", "High potency")
        default: return TL("Puissance très élevée", "Very high potency")
        }
    }

    static let all: [CannabisForm] = [
        .init(id: "herbe", name: TL("Herbe", "Flower"), detail: TL("Fleurs séchées", "Dried flowers"), potency: 2, route: "Fumée",
              tip: TL("La teneur change beaucoup d'une variété à l'autre.", "Strength varies a lot between strains.")),
        .init(id: "resine", name: TL("Résine", "Hash"), detail: TL("Résine classique (shit)", "Regular hash"), potency: 3, route: "Fumée",
              tip: TL("Souvent coupée ou plus forte qu'annoncé.", "Often cut, or stronger than claimed.")),
        .init(id: "3x", name: TL("3x filtré", "3x filtered"), detail: TL("Tamisage à sec, filtré trois fois", "Dry sift, filtered three times"), potency: 4, route: "Fumée",
              tip: TL("Très concentré : une petite quantité suffit, attends avant de reprendre.", "Very concentrated: a little goes a long way, wait before more.")),
        .init(id: "mousse", name: TL("Mousse", "Mousse"), detail: TL("Résine très pure, texture mousseuse", "Very pure hash, foamy texture"), potency: 4, route: "Fumée",
              tip: TL("Très concentré : une petite quantité suffit, attends avant de reprendre.", "Very concentrated: a little goes a long way, wait before more.")),
        .init(id: "ice", name: TL("Ice / au micron", "Ice / micron"), detail: TL("Tamisage à l'eau glacée : 25u, 45u, 73u, 90u, 120u…", "Ice-water hash: 25u, 45u, 73u, 90u, 120u…"), potency: 4, route: "Fumée",
              tip: TL("Les tamis fins (45u–90u) donnent la résine la plus forte.", "Mid-size sieves (45u–90u) give the strongest hash.")),
        .init(id: "pollen", name: TL("Pollen / kif", "Kief"), detail: TL("Trichomes en poudre", "Powdered trichomes"), potency: 3, route: "Fumée",
              tip: TL("Plus fort que l'herbe dont il vient.", "Stronger than the flower it comes from.")),
        .init(id: "extrait", name: TL("Extraits", "Extracts"), detail: TL("Wax, shatter, rosin, BHO", "Wax, shatter, rosin, BHO"), potency: 4, route: "Vaporisée",
              tip: TL("Concentration extrême : risque d'angoisse et de malaise même pour les habitués.", "Extreme strength: anxiety and fainting risk even for regular users.")),
        .init(id: "vape", name: TL("Vape THC", "THC vape"), detail: TL("Cartouche ou huile", "Cartridge or oil"), potency: 4, route: "Vaporisée",
              tip: TL("Méfie-toi des cartouches d'origine inconnue (cannabinoïdes de synthèse).", "Beware of cartridges of unknown origin (synthetic cannabinoids).")),
        .init(id: "comestible", name: TL("Comestible", "Edible"), detail: TL("Space cake, bonbons, beurre", "Space cake, gummies, butter"), potency: 3, route: "Orale",
              tip: TL("Effets après 30 min à 2 h et bien plus longs : n'en reprends pas trop tôt.", "Kicks in after 30 min to 2 h and lasts much longer: don't take more too soon.")),
        .init(id: "cbd", name: TL("CBD / faible THC", "CBD / low THC"), detail: TL("Fleurs ou résine CBD", "CBD flower or hash"), potency: 1, route: "Fumée",
              tip: TL("Peut contenir un peu de THC (dépistage possible).", "May contain some THC (can show up on tests).")),
    ]
}

/// Carte « Forme » dans l'ajout de cannabis / THC.
struct CannabisFormCard: View {
    @Binding var route: String
    @Binding var notes: String
    @Environment(\.palette) private var p
    @State private var form: CannabisForm?

    var body: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                Label(TL("Forme", "Form"), systemImage: "leaf.fill").font(.tako(.headline))
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(CannabisForm.all) { f in
                            TakoChip(text: f.name, selected: form == f) { select(f) }
                        }
                    }
                }
                if let f = form {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(f.detail).font(.tako(.subheadline, weight: .bold))
                        HStack(spacing: 4) {
                            ForEach(1...4, id: \.self) { i in
                                Capsule().fill(i <= f.potency ? potencyColor(f.potency) : p.foreground.opacity(0.12)).frame(width: 22, height: 6)
                            }
                            Text(f.potencyLabel).font(.tako(.caption, weight: .bold)).foregroundStyle(potencyColor(f.potency)).padding(.leading, 4)
                        }
                        Text(f.tip).font(.tako(.caption)).foregroundStyle(p.secondary)
                    }
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
        }
    }

    private func potencyColor(_ n: Int) -> Color { n >= 4 ? p.danger : n == 3 ? p.warn : p.good }

    private func select(_ f: CannabisForm) {
        withAnimation(.snappy) { form = f }
        route = f.route
        let kept = notes.split(separator: "\n").filter { !$0.hasPrefix("🌿") }
        notes = (["🌿 " + f.name] + kept.map(String.init)).joined(separator: "\n")
        Haptics.tap()
    }
}

/// 60.0 : saisie rapide depuis l'historique — dernière prise, puis substances fréquentes avec leur dernière dose.
struct QuickHistoryStrip: View {
    var onPick: (Substance?, String, Double?, String, String) -> Void
    @EnvironmentObject private var journal: JournalStore
    @EnvironmentObject private var catalog: Catalog
    @EnvironmentObject private var prefs: UserPrefs
    @Environment(\.palette) private var p

    private struct Item: Identifiable {
        var id: String
        var name: String
        var substance: Substance?
        var dose: Double?
        var unit: String
        var route: String
        var subtitle: String
    }

    private var items: [Item] {
        var out: [Item] = []
        let hidden = AppSettings.shared.v.discreetDoses
        func doseText(_ d: Double?, _ u: String) -> String { hidden ? "•••" : (d.map { "\(fmtNumber($0)) \(u)" } ?? "–") }
        if let last = journal.recentIngestions(since: Date().addingTimeInterval(-90 * 86400)).last {
            let s = catalog.find(name: last.substanceName)
            out.append(Item(id: "last", name: last.substanceName, substance: s, dose: last.dose, unit: last.doseUnit, route: last.route,
                            subtitle: TL("Dernière · ", "Last · ") + doseText(last.dose, last.doseUnit) + " · " + Route.label(Route.normalize(last.route))))
        }
        let frequent = prefs.usage.sorted { $0.value > $1.value }.prefix(10)
        for (key, _) in frequent {
            guard let s = catalog.find(name: key), !out.contains(where: { $0.name.lowercased() == s.name.lowercased() || $0.substance?.slug == s.slug }) else { continue }
            let ld = prefs.lastDoses[s.name.lowercased()] ?? prefs.lastDoses[key.lowercased()]
            out.append(Item(id: s.slug, name: s.name, substance: s, dose: ld?.dose, unit: ld?.unit ?? (s.doses.first?.unit ?? "mg"),
                            route: ld?.route ?? (s.doses.first?.route ?? "Orale"),
                            subtitle: ld.map { doseText($0.dose, $0.unit) + " · " + Route.label(Route.normalize($0.route)) } ?? TL("Fréquent", "Frequent")))
            if out.count >= 8 { break }
        }
        return out
    }

    var body: some View {
        let list = items
        if !list.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text(TL("Reprendre une saisie", "Log again")).font(.tako(.footnote, weight: .bold)).foregroundStyle(p.secondary)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(list) { it in
                            Button { onPick(it.substance, it.name, it.dose, it.unit, it.route) } label: {
                                HStack(spacing: 10) {
                                    Text(prefs.emoji(for: it.substance, name: it.name)).font(.system(size: 26))
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(prefs.displayName(it.name, substance: it.substance)).font(.tako(.subheadline, weight: .bold)).lineLimit(1)
                                        Text(it.subtitle).font(.tako(.caption2)).foregroundStyle(p.secondary).lineLimit(1).monospacedDigit()
                                    }
                                }
                                .padding(.horizontal, 14).padding(.vertical, 10)
                                .glassCard(radius: 18, interactive: true)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 2)
                }
                .scrollClipDisabled()
                Text(TL("Préremplit le formulaire avec ta dernière saisie : tu vérifies l'heure et la dose avant d'ajouter.",
                        "Prefills the form with your last entry: check the time and dose before adding."))
                    .font(.tako(.caption2)).foregroundStyle(p.secondary)
            }
        }
    }
}
