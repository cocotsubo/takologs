import SwiftUI

// MARK: - Substances personnalisées (comme dans PsychonautWiki Journal)

/// Une substance créée par l'utilisateur. Les valeurs sont celles qu'il a saisies : rien n'est vérifié par TakoLogs.
struct CustomSubstance: Codable, Identifiable, Hashable {
    var id: String = UUID().uuidString
    var name: String = ""
    var aliases: String = ""            // séparés par des virgules
    var emoji: String = "🧪"
    var color: String = "#9a7a4a"
    var category: String = "misc"
    var description: String = ""
    var route: String = "Orale"
    var unit: String = "mg"
    var threshold: Double = 0
    var light: Double = 0
    var common: Double = 0
    var strong: Double = 0
    var heavy: Double = 0
    var onsetMin: Double = 30
    /// Durée du pic (sens PsychonautWiki). Avant la version 51.2, c'était l'heure de début du pic.
    var peakMin: Double = 90
    var totalMin: Double = 240
    var notes: String = ""
    /// nil = fiche enregistrée avant 51.2 (peakMin = début du pic), convertie au chargement.
    var peakIsDuration: Bool? = true

    /// Ancien format : convertit « début du pic » en « durée du pic » (même plateau que l'ancien modèle).
    mutating func migratePeak() {
        guard peakIsDuration != true else { return }
        let peakStart = max(onsetMin + 1, peakMin)
        let total = max(peakStart + 1, totalMin)
        peakMin = max(5, ((total - peakStart) / 2 / 5).rounded() * 5)
        peakIsDuration = true
    }

    var slug: String { "custom-" + id.lowercased() }

    /// Fiche équivalente pour le catalogue (recherche, courbes, doses, journal).
    var substance: Substance {
        let doses = (threshold + light + common + strong + heavy) > 0
            ? [DoseRange(route: route, threshold: threshold, light: light, common: common, strong: strong, heavy: heavy, unit: unit)] : []
        var c = self
        c.migratePeak()
        let peak = max(1, c.peakMin)
        let total = max(onsetMin + peak + 2, totalMin)
        return Substance(
            slug: slug, name: name.trimmingCharacters(in: .whitespaces),
            aliases: aliases.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty },
            category: category, chemicalClass: "", psychoactiveClass: TL("Substance personnalisée", "Custom substance"),
            summary: description.isEmpty ? TL("Substance créée par toi. Les doses et durées sont celles que tu as saisies.", "Substance you created. Doses and durations are the ones you entered.") : description,
            doses: doses,
            duration: DurationRanges(onsetMin: [onsetMin, onsetMin], peakMin: [peak, peak], totalMin: [total, total], afterMin: nil),
            effects: EffectLists(), neurotransmitters: [],
            interactions: InteractionLists(dangerous: [], caution: []),
            harm: HarmScores(physical: 0, dependence: 0, social: 0),
            riskNotes: notes.isEmpty ? [] : [notes],
            color: color, emoji: emoji, en: nil)
    }
}

@MainActor
final class CustomSubstanceStore: ObservableObject {
    static let shared = CustomSubstanceStore()
    @Published private(set) var items: [CustomSubstance] = []

    nonisolated static var url: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("custom-substances.json")
    }

    nonisolated static func loadItems() -> [CustomSubstance] {
        guard let d = try? Data(contentsOf: url), var list = try? JSONDecoder().decode([CustomSubstance].self, from: d) else { return [] }
        for i in list.indices { list[i].migratePeak() }   // fiches d'avant 51.2 : « début du pic » → « durée du pic »
        return list
    }
    /// Lu par le catalogue au chargement.
    nonisolated static func loadSubstances() -> [Substance] { loadItems().map(\.substance) }

    init() { items = Self.loadItems() }

    func upsert(_ c: CustomSubstance) {
        if let i = items.firstIndex(where: { $0.id == c.id }) { items[i] = c } else { items.insert(c, at: 0) }
        persist()
    }

    func delete(_ id: String) {
        items.removeAll { $0.id == id }
        persist()
    }

    func item(slug: String) -> CustomSubstance? { items.first { $0.slug == slug } }

    private func persist() {
        if let d = try? JSONEncoder().encode(items) { try? d.write(to: Self.url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]) }
        Catalog.shared.setCustom(items.map(\.substance))
    }
}

/// Création / modification d'une substance personnalisée.
struct CustomSubstanceSheet: View {
    @State var item: CustomSubstance
    @ObservedObject private var store = CustomSubstanceStore.shared
    @EnvironmentObject private var catalog: Catalog
    @Environment(\.dismiss) private var dismiss
    @Environment(\.palette) private var p
    @State private var color: Color = .gray
    @State private var confirmDelete = false
    var onDeleted: (() -> Void)? = nil

    private var exists: Bool { store.items.contains { $0.id == item.id } }
    private var clash: Substance? {
        let s = catalog.find(name: item.name)
        return (s.map { !catalog.isCustom($0) } ?? false) ? s : nil
    }

    var body: some View {
        NavigationStack {
            Form {
                Section(TL("Identité", "Identity")) {
                    HStack {
                        TextField("🧪", text: $item.emoji).frame(width: 44)
                        TextField(TL("Nom", "Name"), text: $item.name)
                    }
                    TextField(TL("Autres noms (séparés par des virgules)", "Other names (comma-separated)"), text: $item.aliases)
                    ColorPicker(TL("Couleur", "Colour"), selection: $color, supportsOpacity: false)
                    Picker(TL("Famille", "Family"), selection: $item.category) {
                        ForEach(Catalog.categoryOrder, id: \.self) { c in Text("\(catalog.categoryEmoji(c)) \(catalog.categoryLabel(c))").tag(c) }
                    }
                    TextField(TL("Description (facultatif)", "Description (optional)"), text: $item.description, axis: .vertical).lineLimit(2...6)
                    if let clash {
                        Text(TL("Une fiche « \(clash.name) » existe déjà : ta substance personnalisée sera utilisée à sa place pour ce nom.",
                                "A “\(clash.name)” card already exists: your custom substance will be used instead for this name."))
                            .font(.tako(.caption)).foregroundStyle(p.warn)
                    }
                }
                Section(TL("Dosage (facultatif)", "Dosage (optional)")) {
                    Picker(TL("Voie", "Route"), selection: $item.route) { ForEach(Route.all, id: \.self) { Text(Route.label($0)).tag($0) } }
                    Picker(TL("Unité", "Unit"), selection: $item.unit) { ForEach(["mg", "µg", "g", "ml", "gouttes", "UI"], id: \.self) { Text($0).tag($0) } }
                    doseRow(TL("Seuil", "Threshold"), $item.threshold)
                    doseRow(TL("Léger", "Light"), $item.light)
                    doseRow(TL("Commun", "Common"), $item.common)
                    doseRow(TL("Fort", "Strong"), $item.strong)
                    doseRow(TL("Lourd", "Heavy"), $item.heavy)
                }
                Section(TL("Durée (minutes)", "Duration (minutes)")) {
                    Stepper(TL("Montée : \(Int(item.onsetMin)) min", "Onset: \(Int(item.onsetMin)) min"), value: $item.onsetMin, in: 1...600, step: 5)
                    Stepper(TL("Durée du pic : \(SessionSummary.durationText(item.peakMin * 60))", "Peak lasts: \(SessionSummary.durationText(item.peakMin * 60))"), value: $item.peakMin, in: 5...2880, step: 5)
                    Stepper(TL("Durée totale : \(SessionSummary.durationText(item.totalMin * 60))", "Total: \(SessionSummary.durationText(item.totalMin * 60))"), value: $item.totalMin, in: 10...4320, step: 15)
                    DurationCurveView(params: item.substance.curve, accent: color, height: 70)
                }
                Section(TL("Précautions (facultatif)", "Precautions (optional)")) {
                    TextField(TL("Interactions, risques, notes…", "Interactions, risks, notes…"), text: $item.notes, axis: .vertical).lineLimit(2...8)
                }
                Section {
                    Text(TL("Ces informations sont les tiennes : TakoLogs ne les vérifie pas. En cas de doute sur un produit, fais-le analyser et commence par une petite dose.",
                            "This information is yours: TakoLogs doesn’t verify it. If unsure about a product, get it tested and start low."))
                        .font(.tako(.caption)).foregroundStyle(p.secondary)
                    if exists { Button(T("common.delete"), role: .destructive) { confirmDelete = true } }
                }
            }
            .scrollContentBackground(.hidden)
            .takoScreen()
            .navigationTitle(exists ? item.name : TL("Nouvelle substance", "New substance"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(T("common.cancel")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(T("common.save")) {
                        item.color = color.toHex()
                        store.upsert(item)
                        Haptics.success()
                        dismiss()
                    }
                    .disabled(item.name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .confirmationDialog(TL("Supprimer cette substance ? Les prises déjà notées restent dans ton journal.", "Delete this substance? Doses already logged stay in your journal."),
                                isPresented: $confirmDelete, titleVisibility: .visible) {
                Button(T("common.delete"), role: .destructive) { store.delete(item.id); dismiss(); onDeleted?() }
            }
            .onAppear { color = Color(hex: item.color) }
        }
    }

    private func doseRow(_ label: String, _ v: Binding<Double>) -> some View {
        HStack {
            Text(label)
            Spacer()
            TextField("0", value: v, format: .number).keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(width: 90)
            Text(item.unit).foregroundStyle(.secondary)
        }
    }
}
