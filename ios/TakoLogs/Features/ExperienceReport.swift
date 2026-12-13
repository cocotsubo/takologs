import SwiftUI

/// Lot 09 : compte rendu structuré d'une session (privé ; partage uniquement si tu le décides).
struct ExperienceReportSheet: View {
    let experienceId: String
    @EnvironmentObject private var journal: JournalStore
    @EnvironmentObject private var catalog: Catalog
    @EnvironmentObject private var prefs: UserPrefs
    @Environment(\.dismiss) private var dismiss
    @Environment(\.palette) private var p
    @State private var report: [String: String] = [:]

    static let sections: [(String, String, String)] = [
        ("intent", "Intention et état d’esprit", "Intention and mindset"),
        ("setting", "Lieu et entourage", "Setting and company"),
        ("onset", "Montée", "Come-up"),
        ("peak", "Pic", "Peak"),
        ("comedown", "Descente", "Come-down"),
        ("after", "Lendemain", "The day after"),
        ("difficult", "Moments difficiles", "Difficult moments"),
        ("lessons", "Ce que je referais / ne referais pas", "What I’d do again / not again"),
    ]

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text(TL("Remplis seulement ce que tu veux. Ce compte rendu reste dans ta session.", "Fill in only what you want. This report stays in your session."))
                        .font(.tako(.footnote)).foregroundStyle(p.secondary)
                }
                ForEach(Self.sections, id: \.0) { s in
                    Section(TL(s.1, s.2)) {
                        TextField(TL("…", "…"), text: Binding(get: { report[s.0] ?? "" }, set: { report[s.0] = $0 }), axis: .vertical)
                            .lineLimit(2...10)
                    }
                }
                if let exp = journal.experience(id: experienceId), !report.values.allSatisfy({ $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) {
                    Section {
                        ShareLink(item: Self.text(exp, report: report, catalog: catalog, prefs: prefs)) {
                            Label(TL("Partager le compte rendu (texte)", "Share the report (text)"), systemImage: "square.and.arrow.up")
                        }
                        Text(TL("Pense à retirer les détails qui permettraient de t’identifier avant de publier.", "Remove details that could identify you before posting."))
                            .font(.tako(.caption)).foregroundStyle(p.secondary)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .takoScreen()
            .navigationTitle(TL("Compte rendu", "Report"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(T("common.cancel")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(T("common.save")) {
                        if var e = journal.experience(id: experienceId) {
                            e.report = report.filter { !$0.value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
                            journal.upsert(e)
                        }
                        dismiss()
                    }
                }
            }
            .onAppear { report = journal.experience(id: experienceId)?.report ?? [:] }
        }
    }

    /// Texte exporté : substances et doses notées, puis chaque section remplie.
    @MainActor
    static func text(_ e: Experience, report: [String: String], catalog: Catalog, prefs: UserPrefs) -> String {
        var out = "\(e.title) — \(L10n.shared.longDate(e.experienceDate))\n"
        for i in e.sortedIngestions {
            let s = catalog.find(name: i.substanceName)
            out += "• \(prefs.displayName(i.substanceName, substance: s)) \(i.dose.map { fmtNumber($0) + " " + i.doseUnit } ?? "") (\(Route.label(Route.normalize(i.route)))) \(L10n.shared.timeString(i.ingestionTime))\n"
        }
        for s in sections {
            let t = (report[s.0] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if !t.isEmpty { out += "\n\(TL(s.1, s.2))\n\(t)\n" }
        }
        out += "\n— " + TL("Compte rendu écrit avec TakoLogs", "Report written with TakoLogs")
        return out
    }
}
