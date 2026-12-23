import SwiftUI

// MARK: - 51.4 : associations de substances (joint THC + nicotine…) et vape

/// Une substance d'une association, avec sa dose par défaut.
struct ComboPart: Codable, Hashable, Identifiable {
    var id: String = UUID().uuidString
    var substance: String
    var dose: Double?
    var unit: String
    var route: String
}

/// Une association enregistrée : un appui ajoute toutes ses substances d'un coup.
struct SubstanceCombo: Codable, Hashable, Identifiable {
    var id: String = UUID().uuidString
    var name: String
    var emoji: String
    var parts: [ComboPart]
    var builtIn = false

    var summary: String { parts.map(\.substance).joined(separator: " + ") }
}

@MainActor
final class ComboStore: ObservableObject {
    static let shared = ComboStore()
    private let key = "takologs-combos-v1"

    @Published var custom: [SubstanceCombo] = [] { didSet { save() } }

    /// Associations prêtes à l'emploi. Les doses sont des ordres de grandeur, toujours modifiables avant l'ajout.
    static let presets: [SubstanceCombo] = [
        SubstanceCombo(id: "preset-joint-thc", name: TL("Joint THC + tabac", "THC + tobacco joint"), emoji: "🌿",
                       parts: [ComboPart(substance: "Cannabis", dose: 0.25, unit: "g", route: "Fumée"),
                               ComboPart(substance: "Nicotine", dose: 1, unit: "mg", route: "Fumée")], builtIn: true),
        SubstanceCombo(id: "preset-joint-cbd", name: TL("Joint CBD + tabac", "CBD + tobacco joint"), emoji: "🍃",
                       parts: [ComboPart(substance: "CBD", dose: 25, unit: "mg", route: "Fumée"),
                               ComboPart(substance: "Nicotine", dose: 1, unit: "mg", route: "Fumée")], builtIn: true),
        SubstanceCombo(id: "preset-joint-mix", name: TL("Joint THC + CBD + tabac", "THC + CBD + tobacco joint"), emoji: "🌱",
                       parts: [ComboPart(substance: "Cannabis", dose: 0.15, unit: "g", route: "Fumée"),
                               ComboPart(substance: "CBD", dose: 15, unit: "mg", route: "Fumée"),
                               ComboPart(substance: "Nicotine", dose: 1, unit: "mg", route: "Fumée")], builtIn: true),
        SubstanceCombo(id: "preset-joint-pure", name: TL("Joint sans tabac", "Tobacco-free joint"), emoji: "🌾",
                       parts: [ComboPart(substance: "Cannabis", dose: 0.3, unit: "g", route: "Fumée")], builtIn: true),
    ]

    var all: [SubstanceCombo] { custom + Self.presets }

    init() {
        if let d = UserDefaults.standard.data(forKey: key), let v = try? JSONDecoder().decode([SubstanceCombo].self, from: d) { custom = v }
    }
    private func save() {
        if let d = try? JSONEncoder().encode(custom) { UserDefaults.standard.set(d, forKey: key) }
    }
    func upsert(_ c: SubstanceCombo) {
        if let i = custom.firstIndex(where: { $0.id == c.id }) { custom[i] = c } else { custom.insert(c, at: 0) }
    }
    func delete(_ id: String) { custom.removeAll { $0.id == id } }
}

// MARK: - Bandeau dans « Ajouter une substance »

struct ComboStrip: View {
    var onCombo: (SubstanceCombo) -> Void
    var onVape: () -> Void
    var onCreate: () -> Void
    @ObservedObject private var store = ComboStore.shared
    @Environment(\.palette) private var p

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(TL("Associations & vape", "Combos & vape")).font(.tako(.footnote, weight: .bold)).foregroundStyle(p.secondary)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    tile(emoji: "💨", title: "Vape", subtitle: TL("Nicotine", "Nicotine"), action: onVape)
                    ForEach(store.all) { c in
                        tile(emoji: c.emoji, title: c.name, subtitle: c.summary) { onCombo(c) }
                            .contextMenu {
                                if !c.builtIn {
                                    Button(role: .destructive) { store.delete(c.id) } label: { Label(TL("Supprimer", "Delete"), systemImage: "trash") }
                                }
                            }
                    }
                    tile(emoji: "➕", title: TL("Créer", "Create"), subtitle: TL("Ton association", "Your combo"), action: onCreate)
                }
                .padding(.vertical, 2)
            }
        }
    }

    private func tile(emoji: String, title: String, subtitle: String, action: @escaping () -> Void) -> some View {
        Button(action: { Haptics.tap(); action() }) {
            VStack(alignment: .leading, spacing: 4) {
                Text(emoji).font(.system(size: 26))
                Text(title).font(.tako(.footnote, weight: .bold)).lineLimit(2).multilineTextAlignment(.leading)
                Text(subtitle).font(.tako(.caption2)).foregroundStyle(p.secondary).lineLimit(2).multilineTextAlignment(.leading)
            }
            .frame(width: 128, height: 104, alignment: .topLeading)
            .padding(12)
            .glassCard(radius: 20)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Ajout d'une association

struct ComboAddSheet: View {
    let combo: SubstanceCombo
    let experienceId: String?
    var onDone: (String) -> Void

    @EnvironmentObject private var catalog: Catalog
    @EnvironmentObject private var journal: JournalStore
    @EnvironmentObject private var prefs: UserPrefs
    @Environment(\.dismiss) private var dismiss
    @Environment(\.palette) private var p
    @State private var parts: [ComboPart] = []
    @State private var time = Date()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 12) {
                        Text(combo.emoji).font(.system(size: 42))
                        VStack(alignment: .leading) {
                            Text(combo.name).font(.tako(.title3, weight: .bold))
                            Text(combo.summary).font(.tako(.caption)).foregroundStyle(p.secondary)
                        }
                    }
                    let inter = catalog.interactions(among: parts.map(\.substance))
                    ForEach(Array(inter.enumerated()), id: \.offset) { _, x in
                        RiskBanner(kind: x.i.level == .dangerous ? .danger : .caution, title: "\(x.a) + \(x.b)", message: x.i.note)
                    }
                    ForEach($parts) { $part in
                        GlassCard {
                            VStack(alignment: .leading, spacing: 8) {
                                Text(part.substance).font(.tako(.headline))
                                HStack {
                                    TextField("0", value: $part.dose, format: .number).keyboardType(.decimalPad)
                                        .font(.tako(size: 26, weight: .bold, heading: true)).monospacedDigit()
                                    Text(part.unit).font(.tako(.headline)).foregroundStyle(p.secondary)
                                    Spacer()
                                    Text(Route.label(part.route)).font(.tako(.caption, weight: .semibold)).foregroundStyle(p.secondary)
                                }
                                if let lvl = catalog.doseLevel(catalog.find(name: part.substance), dose: part.dose, unit: part.unit, route: part.route) {
                                    Text(T(lvl.key)).font(.tako(.caption, weight: .bold)).foregroundStyle(lvl.color)
                                }
                            }
                        }
                    }
                    GlassCard {
                        DatePicker(T("add.time"), selection: $time, in: ...Date().addingTimeInterval(3600), displayedComponents: [.date, .hourAndMinute])
                    }
                    Text(TL("Les doses proposées sont des estimations (un joint ≈ 0,25 g, la nicotine absorbée d’un demi-tabac ≈ 1 mg). Ajuste-les à ta réalité.",
                            "Suggested doses are estimates (a joint ≈ 0.25 g, nicotine absorbed from half a cigarette ≈ 1 mg). Adjust them."))
                        .font(.tako(.caption)).foregroundStyle(p.secondary)
                    Button { commit() } label: {
                        Text(TL("Ajouter l’association", "Add combo")).font(.tako(.headline)).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glassProminent).controlSize(.large)
                }
                .padding(16)
            }
            .takoScreen()
            .navigationTitle(TL("Association", "Combo"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(T("common.cancel")) { dismiss() } } }
            .onAppear { if parts.isEmpty { parts = combo.parts } }
        }
    }

    private func commit() {
        var target = experienceId ?? journal.recentExperience(now: time)?.id
        for part in parts {
            let s = catalog.find(name: part.substance)
            let ing = Ingestion(substanceName: s?.name ?? part.substance, slug: s?.slug, route: part.route, dose: part.dose,
                                doseUnit: part.unit, color: prefs.colors[s?.slug ?? part.substance], ingestionTime: time,
                                notes: "\(combo.emoji) " + TL("Association : ", "Combo: ") + combo.name)
            target = journal.add(ing, to: target)
            prefs.recordUse(ing)
        }
        Trophies.shared.event(.combo)
        Haptics.success()
        dismiss()
        if let target { onDone(target) }
    }
}

// MARK: - Création d'une association

struct ComboEditorSheet: View {
    @EnvironmentObject private var catalog: Catalog
    @Environment(\.dismiss) private var dismiss
    @Environment(\.palette) private var p
    @State private var combo = SubstanceCombo(name: "", emoji: "🧪", parts: [])
    @State private var query = ""

    var body: some View {
        NavigationStack {
            Form {
                Section(TL("Nom", "Name")) {
                    HStack {
                        TextField("🧪", text: $combo.emoji).frame(width: 44)
                        TextField(TL("ex. Joint du soir", "e.g. Evening joint"), text: $combo.name)
                    }
                }
                Section(TL("Substances", "Substances")) {
                    ForEach($combo.parts) { $part in
                        HStack {
                            Text(part.substance).font(.tako(.body, weight: .semibold))
                            Spacer()
                            TextField("0", value: $part.dose, format: .number).keyboardType(.decimalPad)
                                .multilineTextAlignment(.trailing).frame(width: 70)
                            Text(part.unit).foregroundStyle(p.secondary)
                        }
                    }
                    .onDelete { combo.parts.remove(atOffsets: $0) }
                    TextField(TL("Ajouter une substance…", "Add a substance…"), text: $query)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                    if !query.isEmpty {
                        ForEach(catalog.search(query, limit: 6)) { s in
                            Button {
                                let d = catalog.doseRange(for: s, route: s.doses.first?.route ?? "Orale", unit: nil)
                                combo.parts.append(ComboPart(substance: s.name, dose: d?.common, unit: d?.unit ?? "mg",
                                                             route: Route.normalize(s.doses.first?.route ?? "Orale")))
                                query = ""
                            } label: { Text(s.name) }
                        }
                    }
                }
            }
            .navigationTitle(TL("Nouvelle association", "New combo"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(T("common.cancel")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(TL("Enregistrer", "Save")) { ComboStore.shared.upsert(combo); dismiss() }
                        .disabled(combo.name.trimmingCharacters(in: .whitespaces).isEmpty || combo.parts.count < 1)
                }
            }
        }
    }
}

// MARK: - Vape

/// Estimation de la nicotine inhalée en vapotant.
/// e-liquide vaporisé (ml) = bouffées × volume par bouffée ; nicotine = ml × concentration × rétention.
enum VapeModel {
    enum Device: String, CaseIterable, Identifiable {
        case pod, mtl, dtl, puff
        var id: String { rawValue }
        var label: String {
            switch self {
            case .pod: return TL("Pod / sels de nicotine", "Pod / nic salts")
            case .mtl: return TL("Inhalation indirecte (MTL)", "Mouth-to-lung (MTL)")
            case .dtl: return TL("Inhalation directe (DTL)", "Direct-to-lung (DTL)")
            case .puff: return TL("Puff jetable", "Disposable puff")
            }
        }
        /// ml d'e-liquide vaporisé par bouffée (ordres de grandeur des études de topographie de bouffée).
        var mlPerPuff: Double {
            switch self { case .pod: return 0.006; case .mtl: return 0.008; case .dtl: return 0.025; case .puff: return 0.006 }
        }
        var defaultMgPerMl: Double {
            switch self { case .pod: return 20; case .mtl: return 6; case .dtl: return 3; case .puff: return 20 }
        }
    }
    /// Part de la nicotine vaporisée réellement absorbée (bouche + poumons), hypothèse prudente.
    static let retention = 0.6
    /// Rythme moyen quand on vapote « en continu ».
    static let puffsPerMinute = 2.0

    static func nicotineMg(puffs: Double, device: Device, mgPerMl: Double) -> Double {
        puffs * device.mlPerPuff * mgPerMl * retention
    }
    /// Une cigarette apporte environ 1 à 1,5 mg de nicotine absorbée.
    static func cigarettes(_ mg: Double) -> Double { mg / 1.2 }
}

struct VapeSheet: View {
    let experienceId: String?
    var onDone: (String) -> Void

    @EnvironmentObject private var catalog: Catalog
    @EnvironmentObject private var journal: JournalStore
    @EnvironmentObject private var prefs: UserPrefs
    @Environment(\.dismiss) private var dismiss
    @Environment(\.palette) private var p

    @AppStorage("takologs-vape-device") private var deviceRaw = VapeModel.Device.pod.rawValue
    @AppStorage("takologs-vape-mgml") private var mgPerMl = 20.0
    @State private var minutes = 10.0
    @State private var puffs = 20.0
    @State private var puffsEdited = false
    @State private var end = Date()

    private var device: VapeModel.Device { VapeModel.Device(rawValue: deviceRaw) ?? .pod }
    private var mg: Double { VapeModel.nicotineMg(puffs: puffs, device: device, mgPerMl: mgPerMl) }
    /// La session de vape est répartie en prises de 5 min pour que la courbe suive la durée réelle.
    private var chunks: Int { max(1, min(12, Int((minutes / 5).rounded(.up)))) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 12) {
                        Text("💨").font(.system(size: 42))
                        VStack(alignment: .leading) {
                            Text("Vape").font(.tako(.title3, weight: .bold))
                            Text(TL("Nicotine inhalée, estimée", "Inhaled nicotine, estimated")).font(.tako(.caption)).foregroundStyle(p.secondary)
                        }
                    }
                    GlassCard {
                        VStack(alignment: .leading, spacing: 12) {
                            Text(TL("Appareil", "Device")).font(.tako(.footnote, weight: .bold)).foregroundStyle(p.secondary)
                            Picker("", selection: $deviceRaw) {
                                ForEach(VapeModel.Device.allCases) { Text($0.label).tag($0.rawValue) }
                            }
                            .pickerStyle(.menu)
                            .onChange(of: deviceRaw) { _, _ in mgPerMl = device.defaultMgPerMl }

                            Text(TL("Concentration du e-liquide", "E-liquid strength")).font(.tako(.footnote, weight: .bold)).foregroundStyle(p.secondary)
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 6) {
                                    ForEach([0.0, 3, 6, 10, 12, 16, 20], id: \.self) { v in
                                        TakoChip(text: "\(fmtNumber(v)) mg/ml", selected: mgPerMl == v) { mgPerMl = v }
                                    }
                                }
                            }
                            Stepper(value: $mgPerMl, in: 0...50, step: 1) {
                                Text("\(fmtNumber(mgPerMl)) mg/ml").font(.tako(.headline)).monospacedDigit()
                            }
                        }
                    }
                    GlassCard {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Text(TL("Durée", "Duration")).font(.tako(.footnote, weight: .bold)).foregroundStyle(p.secondary)
                                Spacer()
                                Text("\(Int(minutes)) min").font(.tako(.headline)).monospacedDigit()
                            }
                            Slider(value: $minutes, in: 1...120, step: 1)
                                .onChange(of: minutes) { _, m in if !puffsEdited { puffs = (m * VapeModel.puffsPerMinute).rounded() } }
                            Stepper(value: Binding(get: { puffs }, set: { puffs = $0; puffsEdited = true }), in: 1...600, step: 1) {
                                VStack(alignment: .leading) {
                                    Text(TL("≈ \(Int(puffs)) bouffées", "≈ \(Int(puffs)) puffs")).font(.tako(.headline)).monospacedDigit()
                                    Text(TL("Estimé à 2 bouffées / min, modifiable", "Estimated at 2 puffs/min, editable"))
                                        .font(.tako(.caption2)).foregroundStyle(p.secondary)
                                }
                            }
                            DatePicker(TL("Fin de la vape", "Vaping ended"), selection: $end, in: ...Date().addingTimeInterval(600),
                                       displayedComponents: [.date, .hourAndMinute])
                        }
                    }
                    GlassCard {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(TL("Estimation", "Estimate")).font(.tako(.footnote, weight: .bold)).foregroundStyle(p.secondary)
                            Text("≈ \(fmtNumber((mg * 10).rounded() / 10)) mg " + TL("de nicotine", "nicotine"))
                                .font(.tako(size: 30, weight: .bold, heading: true)).monospacedDigit()
                            Text(TL("Environ \(fmtNumber((VapeModel.cigarettes(mg) * 10).rounded() / 10)) cigarette(s) · \(fmtNumber((puffs * device.mlPerPuff * 100).rounded() / 100)) ml vaporisés",
                                    "About \(fmtNumber((VapeModel.cigarettes(mg) * 10).rounded() / 10)) cigarette(s) · \(fmtNumber((puffs * device.mlPerPuff * 100).rounded() / 100)) ml vaporised"))
                                .font(.tako(.footnote)).foregroundStyle(p.secondary)
                            Text(TL("Ajouté sur la courbe en \(chunks) prise(s) réparties sur \(Int(minutes)) min.",
                                    "Added to the curve as \(chunks) dose(s) spread over \(Int(minutes)) min."))
                                .font(.tako(.caption)).foregroundStyle(p.secondary)
                        }
                    }
                    Button { commit() } label: {
                        Text(TL("Ajouter la vape", "Add vape")).font(.tako(.headline)).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glassProminent).controlSize(.large)
                    .disabled(mgPerMl <= 0 && puffs <= 0)
                }
                .padding(16)
            }
            .takoScreen()
            .navigationTitle("Vape")
            .navigationBarTitleDisplayMode(.inline)
            #if DEBUG
            .task {
                if ProcessInfo.processInfo.arguments.contains("-tlVapeAuto") { try? await Task.sleep(for: .seconds(2)); commit() }
            }
            #endif
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(T("common.cancel")) { dismiss() } } }
        }
    }

    private func commit() {
        let s = catalog.find(name: "Nicotine")
        let tag = String(UUID().uuidString.prefix(6))
        let start = end.addingTimeInterval(-minutes * 60)
        let step = minutes * 60 / Double(chunks)
        let per = mg / Double(chunks)
        var target = experienceId ?? journal.recentExperience(now: start)?.id
        for k in 0..<chunks {
            let note = "💨 Vape #\(tag) · \(Int(puffs)) " + TL("bouffées", "puffs") + " · \(fmtNumber(mgPerMl)) mg/ml · \(Int(minutes)) min"
            let ing = Ingestion(substanceName: s?.name ?? "Nicotine", slug: s?.slug, route: "Inhalée",
                                dose: (per * 100).rounded() / 100, doseUnit: "mg", color: prefs.colors[s?.slug ?? "Nicotine"],
                                ingestionTime: start.addingTimeInterval(step * (Double(k) + 0.5)), notes: note)
            target = journal.add(ing, to: target)
            if k == 0 { prefs.recordUse(ing) }
        }
        Trophies.shared.event(.vape)
        Haptics.success()
        dismiss()
        if let target { onDone(target) }
    }
}

extension Ingestion {
    /// Identifiant de la session de vape (les prises réparties d'une même vape partagent ce marqueur).
    var vapeTag: String? {
        guard let r = notes.range(of: "💨 Vape #") else { return nil }
        return String(notes[r.upperBound...].prefix(6))
    }
}
