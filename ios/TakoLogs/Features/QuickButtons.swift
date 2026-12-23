import SwiftUI

// MARK: - 51.9 : actions rapides personnalisées de l'accueil
//
// L'utilisateur crée ses propres boutons (« 27 mg de THC », « une cigarette », « une ligne de 3-MMC »…).
// Un appui ajoute la prise tout de suite à la session en cours (ou en crée une), avec possibilité d'annuler.

struct QuickButton: Codable, Identifiable, Hashable {
    var id = UUID().uuidString
    var emoji: String
    var label: String
    var substance: String
    var dose: Double?
    var unit: String
    var route: String

    var subtitle: String {
        let d = dose.map { "\(fmtNumber($0)) \(unit)" } ?? ""
        return [d, route].filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

@MainActor
final class QuickButtonStore: ObservableObject {
    static let shared = QuickButtonStore()
    private let key = "takologs-quick-buttons"
    @Published var buttons: [QuickButton] { didSet { save() } }

    init() {
        if let d = UserDefaults.standard.data(forKey: key), let b = try? JSONDecoder().decode([QuickButton].self, from: d) { buttons = b }
        else { buttons = [] }
    }
    private func save() { UserDefaults.standard.set(try? JSONEncoder().encode(buttons), forKey: key) }

    func upsert(_ b: QuickButton) {
        if let i = buttons.firstIndex(where: { $0.id == b.id }) { buttons[i] = b } else { buttons.append(b) }
    }
    func remove(_ b: QuickButton) { buttons.removeAll { $0.id == b.id } }

    /// Idées proposées dans l'éditeur.
    static let ideas: [QuickButton] = [
        QuickButton(emoji: "🌿", label: TL("Joint", "Joint"), substance: "Cannabis", dose: 27, unit: "mg", route: "Fumée"),
        QuickButton(emoji: "🚬", label: TL("Cigarette", "Cigarette"), substance: "Nicotine", dose: 1, unit: "mg", route: "Fumée"),
        QuickButton(emoji: "❄️", label: TL("Ligne", "Line"), substance: "3-MMC", dose: 50, unit: "mg", route: "Insufflée"),
        QuickButton(emoji: "☕", label: TL("Café", "Coffee"), substance: "Caféine", dose: 80, unit: "mg", route: "Orale"),
        QuickButton(emoji: "🍺", label: TL("Bière", "Beer"), substance: "Alcool", dose: 1.3, unit: "verre", route: "Orale"),
    ]
}

/// Rangée des boutons personnalisés (dans le bloc « Actions rapides »).
struct QuickButtonsRow: View {
    @ObservedObject private var store = QuickButtonStore.shared
    @EnvironmentObject private var journal: JournalStore
    @EnvironmentObject private var catalog: Catalog
    @EnvironmentObject private var prefs: UserPrefs
    @Environment(\.palette) private var p
    @State private var editing: QuickButton?
    @State private var lastAdded: (ingestionId: String, label: String)?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(store.buttons) { b in
                        Button { log(b) } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(b.emoji) \(b.label)").font(.tako(.subheadline, weight: .bold)).lineLimit(1)
                                Text(b.subtitle).font(.tako(.caption2)).foregroundStyle(p.secondary).lineLimit(1)
                            }
                            .padding(.horizontal, 14).padding(.vertical, 10)
                            .glassCard(radius: 18, interactive: true)
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button { editing = b } label: { Label(TL("Modifier", "Edit"), systemImage: "pencil") }
                            Button(role: .destructive) { store.remove(b) } label: { Label(TL("Supprimer", "Delete"), systemImage: "trash") }
                        }
                    }
                    Button {
                        editing = QuickButton(emoji: "⚡", label: "", substance: "", dose: nil, unit: "mg", route: "Orale")
                    } label: {
                        Label(store.buttons.isEmpty ? TL("Créer une action rapide", "Create a quick action") : TL("Créer", "New"), systemImage: "plus")
                            .font(.tako(.footnote, weight: .bold))
                            .padding(.horizontal, 14).padding(.vertical, 12)
                            .glassCard(radius: 18, interactive: true)
                    }
                    .buttonStyle(.plain)
                }
            }
            .scrollClipDisabled()
            if let last = lastAdded {
                HStack {
                    Label(TL("\(last.label) ajouté", "\(last.label) added"), systemImage: "checkmark.circle.fill").foregroundStyle(p.accent)
                    Spacer()
                    Button(TL("Annuler", "Undo")) { undo() }.font(.tako(.footnote, weight: .bold))
                }
                .font(.tako(.footnote, weight: .semibold))
                .transition(.opacity)
            }
        }
        .sheet(item: $editing) { b in QuickButtonEditor(button: b).presentationDetents([.large]) }
    }

    private func log(_ b: QuickButton) {
        let s = catalog.find(name: b.substance)
        let ing = Ingestion(substanceName: s?.name ?? b.substance, slug: s?.slug, route: b.route, dose: b.dose, doseUnit: b.unit,
                            color: prefs.colors[s?.slug ?? b.substance], ingestionTime: Date(),
                            notes: "\(b.emoji) " + TL("Action rapide : ", "Quick action: ") + b.label)
        journal.add(ing, to: journal.recentExperience(now: Date())?.id)
        prefs.recordUse(ing)
        Trophies.shared.event(.quickButton)
        Haptics.success()
        withAnimation { lastAdded = (ing.id, b.label) }
        let id = ing.id
        DispatchQueue.main.asyncAfter(deadline: .now() + 6) { if lastAdded?.ingestionId == id { withAnimation { lastAdded = nil } } }
    }

    private func undo() {
        guard let last = lastAdded else { return }
        journal.deleteIngestion(id: last.ingestionId)
        withAnimation { lastAdded = nil }
    }
}

/// Création / modification d'une action rapide.
struct QuickButtonEditor: View {
    @State var button: QuickButton
    @ObservedObject private var store = QuickButtonStore.shared
    @EnvironmentObject private var catalog: Catalog
    @Environment(\.palette) private var p
    @Environment(\.dismiss) private var dismiss
    @State private var doseText = ""

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if button.substance.isEmpty {
                        Text(TL("Idées", "Ideas")).font(.tako(.footnote, weight: .bold)).foregroundStyle(p.secondary)
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(QuickButtonStore.ideas) { i in
                                    TakoChip(text: "\(i.emoji) \(i.label)") { var c = i; c.id = button.id; button = c; doseText = i.dose.map { fmtNumber($0) } ?? "" }
                                }
                            }
                        }
                    }
                    GlassCard {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack(spacing: 10) {
                                TextField("⚡", text: $button.emoji).font(.title).frame(width: 52).multilineTextAlignment(.center).takoField()
                                TextField(TL("Nom du bouton (ex. Joint)", "Button name (e.g. Joint)"), text: $button.label).takoField()
                            }
                            TextField(TL("Substance (ex. Cannabis, Nicotine, 3-MMC)", "Substance (e.g. Cannabis, Nicotine)"), text: $button.substance)
                                .textInputAutocapitalization(.never).autocorrectionDisabled().takoField()
                            let hits = button.substance.count >= 2 && catalog.find(name: button.substance) == nil ? catalog.search(button.substance, limit: 5) : []
                            ForEach(hits) { s in
                                Button { button.substance = s.name; if button.label.isEmpty { button.label = s.name } } label: { SubstanceRow(s: s) }.buttonStyle(.plain)
                            }
                            HStack(spacing: 10) {
                                TextField(TL("Dose", "Dose"), text: $doseText).keyboardType(.decimalPad).takoField()
                                Picker("", selection: $button.unit) {
                                    ForEach(["mg", "µg", "g", "ml", "cl", "verre", "unité", "bouffée", "comprimé"], id: \.self) { Text($0).tag($0) }
                                }
                                .pickerStyle(.menu)
                            }
                            Picker(TL("Voie", "Route"), selection: $button.route) {
                                ForEach(Route.all, id: \.self) { Text(Route.label($0)).tag($0) }
                            }
                        }
                    }
                    Text(TL("Un appui sur le bouton ajoute la prise à la session en cours (ou en crée une). Appui long pour modifier ou supprimer.",
                            "Tapping the button adds the dose to the current session (or starts one). Long press to edit or delete."))
                        .font(.tako(.caption)).foregroundStyle(p.secondary)
                }
                .padding(16)
            }
            .takoScreen()
            .navigationTitle(TL("Action rapide", "Quick action"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(T("common.cancel")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(T("common.save")) {
                        var b = button
                        b.dose = Double(doseText.replacingOccurrences(of: ",", with: "."))
                        if b.label.isEmpty { b.label = b.substance }
                        if let s = catalog.find(name: b.substance) { b.substance = s.name }
                        store.upsert(b)
                        Trophies.shared.event(.quickButtonCreated)
                        dismiss()
                    }
                    .disabled(button.substance.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear { doseText = button.dose.map { fmtNumber($0) } ?? "" }
        }
    }
}
