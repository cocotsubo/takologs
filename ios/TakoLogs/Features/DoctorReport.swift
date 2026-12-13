import SwiftUI

/// Exports (P2) : rapport lisible par un médecin, en PDF A4, généré seulement à la demande et prévisualisé avant partage.
/// Sépare clairement les données saisies (prises notées) des calculs (totaux, jours) ; ne contient aucune estimation de courbe.
struct DoctorReportSheet: View {
    @EnvironmentObject private var journal: JournalStore
    @EnvironmentObject private var catalog: Catalog
    @EnvironmentObject private var prefs: UserPrefs
    @ObservedObject private var pharmacy = PharmacyStore.shared
    @EnvironmentObject private var profile: ProfileStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.palette) private var p
    @State private var days = 90
    @State private var includeMeds = true
    @State private var includeName = false
    @State private var pdfURL: URL?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Picker(TL("Période", "Period"), selection: $days) {
                        Text(TL("30 j", "30 d")).tag(30); Text(TL("90 j", "90 d")).tag(90)
                        Text(TL("6 mois", "6 mo")).tag(180); Text(TL("1 an", "1 yr")).tag(365)
                    }.pickerStyle(.segmented)
                    Toggle(TL("Inclure Ma pharmacie (traitements)", "Include My pharmacy (medication)"), isOn: $includeMeds)
                    Toggle(TL("Afficher mon prénom", "Show my first name"), isOn: $includeName)
                    Text(TL("Aperçu", "Preview")).font(.tako(.headline))
                    report.frame(width: 595, height: 842).scaleEffect(0.58).frame(width: 345, height: 488)
                        .clipShape(RoundedRectangle(cornerRadius: 12)).shadow(radius: 8, y: 4)
                        .frame(maxWidth: .infinity)
                    if let pdfURL {
                        ShareLink(item: pdfURL) { Label(TL("Partager le PDF", "Share the PDF"), systemImage: "doc.richtext").frame(maxWidth: .infinity) }
                            .buttonStyle(.glassProminent)
                    } else {
                        Button { pdfURL = ShareRenderer.pdf(report, name: ShareRenderer.fileName(TL("Rapport médecin", "Doctor report"))) } label: {
                            Label(TL("Créer le PDF", "Create the PDF"), systemImage: "doc.badge.plus").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.glassProminent)
                    }
                    Text(TL("Rien n’est envoyé automatiquement : tu choisis à qui tu partages le fichier.", "Nothing is sent automatically: you choose who gets the file."))
                        .font(.tako(.caption)).foregroundStyle(p.secondary)
                }
                .padding(16)
            }
            .takoScreen()
            .navigationTitle(TL("Rapport pour un médecin", "Report for a doctor"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(T("common.close")) { dismiss() } } }
            .onChange(of: days) { _, _ in pdfURL = nil }
            .onChange(of: includeMeds) { _, _ in pdfURL = nil }
            .onChange(of: includeName) { _, _ in pdfURL = nil }
        }
    }

    private struct Row: Identifiable { var id: String; var name: String; var count: Int; var days: Int; var total: String; var last: Date }

    private var rows: [Row] {
        let from = Date().addingTimeInterval(-Double(days) * 86400)
        let ings = journal.allIngestions.filter { $0.ingestionTime >= from }
        let groups = Dictionary(grouping: ings) { (catalog.find(name: $0.substanceName)?.slug ?? $0.substanceName).lowercased() }
        return groups.map { key, list in
            let s = catalog.find(name: list[0].substanceName)
            let units = Set(list.map { $0.doseUnit.lowercased() })
            let doses = list.compactMap(\.dose)
            let total = (units.count == 1 && doses.count == list.count) ? "\(fmtNumber(doses.reduce(0, +))) \(list[0].doseUnit)" : "—"
            let d = Set(list.map { Calendar.current.startOfDay(for: $0.ingestionTime) }).count
            return Row(id: key, name: s?.name ?? list[0].substanceName, count: list.count, days: d, total: total,
                       last: list.map(\.ingestionTime).max() ?? Date())
        }.sorted { $0.count > $1.count }
    }

    private var report: some View {
        let r = rows
        let fr = L10n.shared
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("TakoLogs").font(.system(size: 20, weight: .bold))
                Spacer()
                Text(fr.longDate(Date())).font(.system(size: 11))
            }
            Text(TL("Relevé de consommation — \(days) derniers jours", "Use summary — last \(days) days")).font(.system(size: 16, weight: .semibold))
            if includeName && !profile.name.isEmpty { Text(TL("Patient·e : \(profile.name)", "Patient: \(profile.name)")).font(.system(size: 11)) }
            Text(TL("Données saisies par la personne dans l’application. « Total » et « jours » sont des calculs à partir de ces saisies. Aucune valeur n’est mesurée.",
                    "Data entered by the person in the app. “Total” and “days” are computed from these entries. No value is measured."))
                .font(.system(size: 9)).foregroundStyle(.secondary)
            Divider()
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 5) {
                GridRow {
                    Text(TL("Substance", "Substance")).bold(); Text(TL("Prises", "Doses")).bold(); Text(TL("Jours", "Days")).bold()
                    Text(TL("Total noté", "Logged total")).bold(); Text(TL("Dernière", "Last")).bold()
                }
                ForEach(r.prefix(22)) { row in
                    GridRow {
                        Text(row.name); Text("\(row.count)"); Text("\(row.days)"); Text(row.total); Text(fr.longDate(row.last))
                    }
                }
            }
            .font(.system(size: 10))
            if r.isEmpty { Text(TL("Aucune prise notée sur la période.", "No dose logged in this period.")).font(.system(size: 11)) }
            if r.count > 22 { Text(TL("+ \(r.count - 22) autres substances", "+ \(r.count - 22) more substances")).font(.system(size: 9)) }
            if includeMeds && !pharmacy.visibleItems.isEmpty {
                Divider()
                Text(TL("Traitements déclarés (Ma pharmacie)", "Declared medication (My pharmacy)")).font(.system(size: 13, weight: .semibold))
                ForEach(pharmacy.visibleItems.filter(\.active)) { m in
                    Text("• \(m.name) — \(m.doseText)" + (m.times.isEmpty ? "" : " — " + m.times.joined(separator: ", ")))
                        .font(.system(size: 10))
                }
            }
            Spacer()
            Text(TL("Document généré à la demande de la personne. Ne remplace pas un avis médical.", "Generated at the person’s request. Does not replace medical advice."))
                .font(.system(size: 8)).foregroundStyle(.secondary)
        }
        .padding(36)
        .frame(width: 595, height: 842, alignment: .topLeading)
        .background(Color.white)
        .foregroundStyle(Color.black)
        .environment(\.colorScheme, .light)
    }
}
