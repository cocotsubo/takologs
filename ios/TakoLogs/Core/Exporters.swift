import Foundation

/// Formats d'export proposés à l'utilisateur.
enum ExportFormat: String, CaseIterable, Identifiable {
    case takologs, psychonautwiki, piru, csv
    var id: String { rawValue }
    var label: String {
        switch self {
        case .takologs: return "TakoLogs (.json)"
        case .psychonautwiki: return "PsychonautWiki Journal (.json)"
        case .piru: return "Piru (.json)"
        case .csv: return TL("Tableur (.csv)", "Spreadsheet (.csv)")
        }
    }
    var fileName: String {
        let day = ISO.day(Date())
        switch self {
        case .takologs: return "TakoLogs-\(day).json"
        case .psychonautwiki: return "TakoLogs-PsychonautWiki-\(day).json"
        case .piru: return "TakoLogs-Piru-\(day).json"
        case .csv: return "TakoLogs-\(day).csv"
        }
    }
}

@MainActor
enum JournalExporter {
    private static func ms(_ d: Date) -> Int64 { Int64((d.timeIntervalSince1970 * 1000).rounded()) }

    static func data(_ format: ExportFormat, journal: JournalStore) -> Data {
        switch format {
        case .takologs: return journal.exportJSON() ?? Data()
        case .csv: return journal.exportCSV()
        case .psychonautwiki: return json(psychonautWiki(journal.experiences))
        case .piru: return json(piru(journal.experiences))
        }
    }

    private static func json(_ obj: Any) -> Data {
        (try? JSONSerialization.data(withJSONObject: obj, options: [.prettyPrinted, .sortedKeys])) ?? Data()
    }

    // MARK: PsychonautWiki Journal (Android / iOS)

    private static let pwRoutes: [String: String] = [
        "Orale": "ORAL", "Sublinguale": "SUBLINGUAL", "Buccale": "BUCCAL", "Insufflée": "INSUFFLATED", "Rectale": "RECTAL",
        "Transdermique": "TRANSDERMAL", "Sous-cutanée": "SUBCUTANEOUS", "Intramusculaire": "INTRAMUSCULAR",
        "Intraveineuse": "INTRAVENOUS", "Fumée": "SMOKED", "Vaporisée": "SMOKED", "Inhalée": "INHALED",
    ]
    private static let pwRatings: [String: String] = [
        "minus": "MINUS", "plusminus": "PLUS_MINUS", "plus": "PLUS", "twoplus": "TWO_PLUS", "threeplus": "THREE_PLUS", "fourplus": "FOUR_PLUS",
    ]

    static func psychonautWiki(_ exps: [Experience]) -> [String: Any] {
        var companions: [String: String] = [:]
        let experiences: [[String: Any]] = exps.map { e in
            let ings: [[String: Any]] = e.sortedIngestions.map { i in
                companions[i.substanceName] = companions[i.substanceName] ?? "BLUE"
                var d: [String: Any] = [
                    "substanceName": i.substanceName, "time": ms(i.ingestionTime), "creationDate": ms(i.ingestionTime),
                    "administrationRoute": pwRoutes[Route.normalize(i.route)] ?? "ORAL", "units": i.doseUnit,
                    "isDoseAnEstimate": false, "notes": i.notes,
                ]
                if let dose = i.dose { d["dose"] = dose }
                return d
            }
            return [
                "title": e.title, "text": e.notes, "creationDate": ms(e.experienceDate), "sortDate": ms(e.sortedIngestions.first?.ingestionTime ?? e.experienceDate),
                "isFavorite": false, "ingestions": ings,
                "ratings": e.shulginLog.compactMap { r -> [String: Any]? in
                    guard let o = pwRatings[r.level] else { return nil }
                    return ["option": o, "time": ms(r.time), "creationDate": ms(r.time)]
                },
                "timedNotes": e.timedNotes.map { ["note": $0.text, "time": ms($0.time), "creationDate": ms($0.time), "color": "BLUE", "isPartOfTimeline": true] },
            ]
        }
        return [
            "experiences": experiences,
            "substanceCompanions": companions.map { ["substanceName": $0.key, "color": $0.value] },
            // Substances personnalisées au format PsychonautWiki Journal (nom, unité, description).
            "customSubstances": CustomSubstanceStore.loadItems().map { ["name": $0.name, "units": $0.unit, "description": $0.description] },
            "customUnits": [],
        ]
    }

    // MARK: Piru (format natif v2)

    private static let piruRoutes: [String: String] = [
        "Orale": "oral", "Sublinguale": "sublingual", "Buccale": "buccal", "Insufflée": "insufflation", "Inhalée": "inhalation",
        "Fumée": "inhalation", "Vaporisée": "inhalation", "Intraveineuse": "intravenous", "Intramusculaire": "intramuscular",
        "Sous-cutanée": "subcutaneous", "Transdermique": "transdermal", "Rectale": "rectal",
    ]

    static func piru(_ exps: [Experience]) -> [String: Any] {
        var colors: [String: String] = [:]
        let sessions: [[String: Any]] = exps.map { e in
            [
                "id": UUID(uuidString: e.id)?.uuidString ?? UUID().uuidString,
                "startDate": ms(e.sortedIngestions.first?.ingestionTime ?? e.experienceDate),
                "title": e.title, "note": e.notes,
                "doses": e.sortedIngestions.map { i -> [String: Any] in
                    if let c = i.color { colors[i.substanceName] = c }
                    return ["id": UUID(uuidString: i.id)?.uuidString ?? UUID().uuidString, "substance": i.substanceName,
                            "amount": i.dose ?? 0, "unit": i.doseUnit, "route": piruRoutes[Route.normalize(i.route)] ?? "oral",
                            "timestamp": ms(i.ingestionTime)]
                },
                "notes": e.timedNotes.map { n -> [String: Any] in
                    ["id": UUID().uuidString, "timestamp": ms(n.time), "text": n.text, "descriptors": [String](), "kind": "note"]
                },
            ]
        }
        return [
            "piruExportVersion": 2, "appVersion": "TakoLogs iOS", "exportedAt": ms(Date()),
            "sessions": sessions, "orphanDoses": [], "dailyDoseItems": [],
            "substanceColors": colors.map { ["substance": $0.key, "hexColor": $0.value] },
            "favorites": [], "customSubstances": [],
        ]
    }
}
