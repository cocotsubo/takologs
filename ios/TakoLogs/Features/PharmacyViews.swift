import SwiftUI
import VisionKit
import AVFoundation

// MARK: - Scanner (code-barres / DataMatrix + texte de la boîte)

#if !targetEnvironment(macCatalyst)
struct BoxScanner: UIViewControllerRepresentable {
    var onBarcode: (String) -> Void
    var onText: (String) -> Void

    static var isAvailable: Bool { DataScannerViewController.isSupported && DataScannerViewController.isAvailable }

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let vc = DataScannerViewController(recognizedDataTypes: [.barcode(), .text()],
                                           qualityLevel: .balanced, recognizesMultipleItems: true,
                                           isHighFrameRateTrackingEnabled: false, isPinchToZoomEnabled: true,
                                           isGuidanceEnabled: true, isHighlightingEnabled: true)
        vc.delegate = context.coordinator
        // Le scanner ne démarre qu'une fois sa vue à l'écran : avant, startScanning() échoue sans bruit
        // (écran noir, rien n'est reconnu). On le relance donc après l'affichage.
        Self.start(vc, attempts: 8)
        return vc
    }

    private static func start(_ vc: DataScannerViewController, attempts: Int) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            guard !vc.isScanning, attempts > 0 else { return }
            if vc.view.window == nil { start(vc, attempts: attempts - 1); return }
            do { try vc.startScanning() } catch { start(vc, attempts: attempts - 1) }
        }
    }

    func updateUIViewController(_ vc: DataScannerViewController, context: Context) {
        if !vc.isScanning, vc.view.window != nil { try? vc.startScanning() }
    }

    static func dismantleUIViewController(_ vc: DataScannerViewController, coordinator: Coordinator) { vc.stopScanning() }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        let parent: BoxScanner
        private var done = false
        init(_ p: BoxScanner) { parent = p }

        func dataScanner(_ s: DataScannerViewController, didAdd items: [RecognizedItem], allItems: [RecognizedItem]) {
            guard !done else { return }
            for it in items {
                if case .barcode(let b) = it, let v = b.payloadStringValue, !v.isEmpty {
                    done = true
                    DispatchQueue.main.async { self.parent.onBarcode(Self.cleanCode(v)) }
                    return
                }
            }
        }

        func dataScanner(_ s: DataScannerViewController, didTapOn item: RecognizedItem) {
            switch item {
            case .barcode(let b): if let v = b.payloadStringValue { parent.onBarcode(Self.cleanCode(v)) }
            case .text(let t): parent.onText(t.transcript.trimmingCharacters(in: .whitespacesAndNewlines))
            @unknown default: break
            }
        }

        /// DataMatrix des boîtes françaises : on garde le CIP13 (après « 01 0 » / « 010 »).
        static func cleanCode(_ raw: String) -> String {
            let digits = raw.filter(\.isNumber)
            if raw.hasPrefix("01"), digits.count >= 16 {
                let gtin = String(digits.dropFirst(2).prefix(14))
                return gtin.hasPrefix("0") ? String(gtin.dropFirst()) : gtin
            }
            return digits.isEmpty ? raw : digits
        }
    }
}
#else
/// Mac : pas de scanner caméra (VisionKit DataScanner indisponible), saisie manuelle.
struct BoxScanner: View {
    var onBarcode: (String) -> Void
    var onText: (String) -> Void
    static var isAvailable: Bool { false }
    var body: some View { EmptyView() }
}
#endif

struct ScanSheet: View {
    var onBarcode: (String) -> Void
    var onText: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    /// nil = autorisation de l'appareil photo pas encore connue.
    @State private var cameraAllowed: Bool?

    var body: some View {
        NavigationStack {
            Group {
                if cameraAllowed == nil {
                    ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if cameraAllowed == false {
                    VStack(spacing: 12) {
                    EmptyStateView(icon: "camera.fill", title: TL("Appareil photo refusé", "Camera access denied"),
                                   message: TL("Autorise l’appareil photo pour TakoLogs dans Réglages iOS pour scanner tes boîtes.",
                                               "Allow camera access for TakoLogs in iOS Settings to scan your boxes."))
                        .padding(20)
                    Button(TL("Ouvrir les Réglages", "Open Settings")) {
                        if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) }
                    }
                    .buttonStyle(.glassProminent)
                    }
                } else if BoxScanner.isAvailable {
                    BoxScanner(onBarcode: { onBarcode($0); dismiss() }, onText: { onText($0); dismiss() })
                        .ignoresSafeArea()
                        .overlay(alignment: .bottom) {
                            Text(TL("Vise le code-barres ou le DataMatrix. Touche le nom du médicament pour le reprendre.",
                                    "Aim at the barcode or DataMatrix. Tap the drug name to use it."))
                                .font(.tako(.footnote, weight: .semibold)).multilineTextAlignment(.center)
                                .padding(12).background(.ultraThinMaterial, in: Capsule()).padding(20)
                        }
                } else {
                    EmptyStateView(icon: "camera.fill", title: TL("Scanner indisponible", "Scanner unavailable"),
                                   message: TL("L’appareil photo n’est pas accessible ici (simulateur ou autorisation refusée).", "The camera isn’t available here (simulator or permission denied)."))
                        .padding(20)
                }
            }
            .navigationTitle(TL("Scanner une boîte", "Scan a box"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(T("common.close")) { dismiss() } } }
        }
        .task { cameraAllowed = await Self.requestCamera() }
    }

    /// Demande l'accès à l'appareil photo la première fois (sans lui, le scanner reste « indisponible »).
    static func requestCamera() async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: return true
        case .notDetermined: return await AVCaptureDevice.requestAccess(for: .video)
        default: return false
        }
    }
}

// MARK: - Ma pharmacie

struct PharmacyView: View {
    @ObservedObject private var store = PharmacyStore.shared
    @Environment(\.palette) private var p
    @State private var editing: PharmacyItem?
    @State private var scanning = false
    @State private var boxFor: PharmacyItem?
    @State private var scannedName: String?
    /// Résultat du scan, appliqué une fois la feuille du scanner fermée.
    @State private var pendingScan: PendingScan?
    private enum PendingScan { case barcode(String), text(String) }

    private func applyPendingScan() {
        guard let scan = pendingScan else { return }
        pendingScan = nil
        switch scan {
        case .barcode(let code):
            if let known = store.item(barcode: code) { boxFor = known }
            else if let e = DrugDatabase.lookup(code) {
                // Boîte reconnue dans la base publique des médicaments : fiche pré-remplie.
                editing = DrugDatabase.item(from: e)
            } else { var n = PharmacyItem(name: scannedName ?? ""); n.barcodes = [code]; editing = n }
        case .text(let text):
            editing = PharmacyItem(name: String(text.prefix(60)).capitalized)
        }
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                SectionHeader(kicker: TL("Pilulier", "Pill box"), title: TL("Ma pharmacie", "My pharmacy"),
                              subtitle: TL("Stock, rappels de prise et scan des boîtes.", "Stock, dose reminders and box scanning."), icon: "pills.fill")
                HStack(spacing: 10) {
                    Button { scanning = true } label: { Label(TL("Scanner", "Scan"), systemImage: "barcode.viewfinder").frame(maxWidth: .infinity) }
                        .buttonStyle(.glassProminent)
                    Button { editing = PharmacyItem(name: "") } label: { Label(TL("Ajouter", "Add"), systemImage: "plus").frame(maxWidth: .infinity) }
                        .buttonStyle(.glass)
                }
                if store.visibleItems.isEmpty {
                    EmptyStateView(icon: "cross.vial", title: TL("Ta pharmacie est vide", "Your pharmacy is empty"),
                                   message: TL("Scanne une boîte ou ajoute un traitement à la main.", "Scan a box or add a medication manually."))
                }
                let low = store.visibleItems.filter { $0.active && $0.isLow }
                if !low.isEmpty {
                    RiskBanner(kind: .caution, title: TL("Stock bas", "Low stock"), message: low.map(\.name).joined(separator: ", "))
                }
                ForEach(Array(store.visibleItems.enumerated()), id: \.element.id) { idx, item in
                    PharmacyRow(item: item, onEdit: { editing = item })
                        .takoAppear(idx)
                }
                Text(TL("Ces informations restent sur ton \(TakoPlatform.device). Les rappels ne remplacent pas l’avis de ton médecin ou pharmacien.",
                        "This stays on your \(TakoPlatform.device). Reminders don’t replace advice from your doctor or pharmacist."))
                    .font(.tako(.caption)).foregroundStyle(p.secondary)
            }
            .padding(16).padding(.bottom, 90)
        }
        .takoScreen()
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $editing) { PharmacyEditSheet(item: $0) }
        .sheet(isPresented: $scanning, onDismiss: applyPendingScan) {
            ScanSheet(onBarcode: { pendingScan = .barcode($0) }, onText: { pendingScan = .text($0) })
        }
        .alert(TL("Ajouter une boîte ?", "Add a box?"), isPresented: Binding(get: { boxFor != nil }, set: { if !$0 { boxFor = nil } })) {
            Button(TL("+1 boîte", "+1 box")) { if let b = boxFor { store.addBox(b.id) } }
            Button(TL("+2 boîtes", "+2 boxes")) { if let b = boxFor { store.addBox(b.id, count: 2) } }
            Button(T("common.cancel"), role: .cancel) {}
        } message: {
            if let b = boxFor { Text("\(b.name) · \(fmtNumber(b.boxSize)) \(b.form)s / \(TL("boîte", "box"))") }
        }
    }
}

struct PharmacyRow: View {
    let item: PharmacyItem
    var onEdit: () -> Void
    @ObservedObject private var store = PharmacyStore.shared
    @Environment(\.palette) private var p

    var body: some View {
        let color = item.color.map { Color(hex: $0) } ?? p.accent
        let ratio = min(1, item.stock / max(item.boxSize, 1))
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Text(item.emoji).font(.title2).frame(width: 46, height: 46).background(color.opacity(0.18), in: Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.name).font(.tako(.headline))
                    Text(item.doseText).font(.tako(.caption)).foregroundStyle(p.secondary)
                }
                Spacer()
                Button(action: onEdit) { Image(systemName: "slider.horizontal.3") }.buttonStyle(.glass)
            }
            HStack {
                Text(TL("Stock", "Stock") + " : \(fmtNumber(item.stock))").font(.tako(.footnote, weight: .bold)).foregroundStyle(item.isLow ? p.danger : p.foreground)
                if let d = item.daysLeft { Text("· ≈ \(d) " + TL("j", "d")).font(.tako(.footnote)).foregroundStyle(p.secondary) }
                Spacer()
                if let n = store.nextDose(item) {
                    Label(L10n.shared.timeString(n), systemImage: "bell.fill").font(.tako(.caption, weight: .semibold)).foregroundStyle(p.accent)
                }
            }
            ProgressBar(value: ratio * 100, color: item.isLow ? p.danger : color)
            HStack {
                let today = store.takenToday(item.id)
                Text(today == 0 ? TL("Pas encore pris aujourd’hui", "Not taken today") : TL("Pris \(today)× aujourd’hui", "Taken \(today)× today"))
                    .font(.tako(.caption)).foregroundStyle(p.secondary)
                Spacer()
                Button { store.take(item.id) } label: { Label(TL("Prendre", "Take"), systemImage: "checkmark") }
                    .buttonStyle(.glassProminent)
                    .disabled(item.stock < item.perTake)
            }
        }
        .padding(14).glassCard()
    }
}

// MARK: - Édition

struct PharmacyEditSheet: View {
    @State var item: PharmacyItem
    @ObservedObject private var store = PharmacyStore.shared
    @EnvironmentObject private var catalog: Catalog
    @Environment(\.dismiss) private var dismiss
    @State private var newTime = Calendar.current.date(bySettingHour: 8, minute: 0, second: 0, of: Date()) ?? Date()
    @State private var scanning = false
    @State private var confirmDelete = false

    private var exists: Bool { store.items.contains { $0.id == item.id } }

    var body: some View {
        NavigationStack {
            Form {
                Section(TL("Médicament", "Medication")) {
                    HStack {
                        TextField("💊", text: $item.emoji).frame(width: 44)
                        TextField(TL("Nom (ex. Venlafaxine)", "Name (e.g. Sertraline)"), text: $item.name)
                    }
                    if !item.name.isEmpty, item.slug == nil, let s = catalog.find(name: item.name) {
                        Button(TL("Lier à la fiche « \(s.name) »", "Link to “\(s.name)”")) { item.slug = s.slug; item.emoji = s.emoji ?? item.emoji }
                    }
                    Picker(TL("Forme", "Form"), selection: $item.form) { ForEach(PharmacyItem.forms, id: \.self) { Text($0).tag($0) } }
                    HStack {
                        Text(TL("Dosage par unité", "Strength per unit"))
                        Spacer()
                        TextField("mg", value: $item.strength, format: .number).keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(width: 80)
                        Picker("", selection: $item.strengthUnit) { ForEach(["mg", "µg", "g", "ml", "UI"], id: \.self) { Text($0).tag($0) } }.labelsHidden().frame(width: 70)
                    }
                    Stepper(TL("Par prise : \(fmtNumber(item.perTake))", "Per dose: \(fmtNumber(item.perTake))"), value: $item.perTake, in: 0.25...20, step: 0.25)
                }
                Section(TL("Stock", "Stock")) {
                    Stepper(TL("En stock : \(fmtNumber(item.stock))", "In stock: \(fmtNumber(item.stock))"), value: $item.stock, in: 0...2000, step: 1)
                    Stepper(TL("Unités par boîte : \(fmtNumber(item.boxSize))", "Units per box: \(fmtNumber(item.boxSize))"), value: $item.boxSize, in: 1...500, step: 1)
                    Stepper(TL("Alerte si ≤ \(fmtNumber(item.lowThreshold))", "Alert at ≤ \(fmtNumber(item.lowThreshold))"), value: $item.lowThreshold, in: 0...200, step: 1)
                    DatePicker(TL("Péremption", "Expiry"), selection: Binding(get: { item.expiry ?? Date().addingTimeInterval(365 * 86400) }, set: { item.expiry = $0 }), displayedComponents: .date)
                    Button { scanning = true } label: { Label(TL("Associer un code-barres", "Link a barcode"), systemImage: "barcode.viewfinder") }
                    ForEach(item.barcodes, id: \.self) { Text($0).font(.tako(.caption)).monospaced() }
                        .onDelete { item.barcodes.remove(atOffsets: $0) }
                }
                // Lot 06 : historique des prises (confirmées depuis la notification ou l'app).
                if exists {
                    let takes = store.takes(item.id)
                    Section(TL("Historique des prises", "Dose history")) {
                        if takes.isEmpty { Text(TL("Aucune prise notée.", "No dose logged.")).foregroundStyle(.secondary) }
                        ForEach(takes.prefix(30)) { t in
                            HStack {
                                Text(L10n.shared.dateTimeString(t.date))
                                Spacer()
                                Text("\(fmtNumber(t.quantity)) \(item.form)").foregroundStyle(.secondary)
                            }
                            .swipeActions {
                                Button(TL("Annuler", "Undo"), role: .destructive) { store.undoTake(t); item.stock += t.quantity }
                            }
                        }
                    }
                }
                Section(TL("Rappels", "Reminders")) {
                    ForEach(item.times, id: \.self) { Text($0) }.onDelete { item.times.remove(atOffsets: $0) }
                    HStack {
                        DatePicker("", selection: $newTime, displayedComponents: .hourAndMinute).labelsHidden()
                        Spacer()
                        Button(TL("Ajouter l’heure", "Add time")) {
                            let t = newTime.formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits).locale(Locale(identifier: "fr_FR")))
                            if !item.times.contains(t) { item.times.append(t); item.times.sort() }
                        }
                    }
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(1...7, id: \.self) { wd in
                                let on = item.weekdays.contains(wd)
                                TakoChip(text: String(Calendar.current.veryShortWeekdaySymbols[wd - 1]), selected: on) {
                                    if on { item.weekdays.removeAll { $0 == wd } } else { item.weekdays.append(wd) }
                                }
                            }
                        }
                    }
                    Text(item.weekdays.isEmpty ? TL("Tous les jours", "Every day") : TL("Jours choisis seulement", "Selected days only")).font(.tako(.caption))
                }
                Section {
                    Toggle(TL("Noter aussi dans le journal", "Also log in the journal"), isOn: $item.logToJournal)
                    Toggle(TL("Traitement actif", "Active"), isOn: $item.active)
                    TextField(T("add.notes"), text: $item.notes, axis: .vertical)
                }
                if exists {
                    Section { Button(T("common.delete"), role: .destructive) { confirmDelete = true } }
                }
            }
            .scrollContentBackground(.hidden)
            .takoScreen()
            .navigationTitle(exists ? item.name : TL("Nouveau médicament", "New medication"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(T("common.cancel")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(T("common.save")) { store.upsert(item); dismiss() }.disabled(item.name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .sheet(isPresented: $scanning) {
                ScanSheet(onBarcode: { if !item.barcodes.contains($0) { item.barcodes.append($0) } },
                          onText: { if item.name.isEmpty { item.name = String($0.prefix(60)).capitalized } })
            }
            .confirmationDialog(T("common.delete"), isPresented: $confirmDelete) {
                Button(T("common.delete"), role: .destructive) { store.delete(item.id); dismiss() }
            }
        }
    }
}
