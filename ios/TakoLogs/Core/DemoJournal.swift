import Foundation

// MARK: - 51.4 : mode démonstration
//
// Journal factice pour présenter l'app (salon, capture d'écran, démonstration à un proche ou à une structure de RdR).
// Usages sobres et socialement acceptés : café, thé, un verre au dîner, CBD, sommeil, antidouleurs, sevrage tabagique.
// Le vrai journal n'est ni lu ni modifié : la démo vit dans « journal-demo.json » et repart de zéro à chaque activation.

enum DemoJournal {
    private struct Item { let name: String; let dose: Double; let unit: String; let route: String; let hour: Int; let note: String }

    private static let morning: [Item] = [
        Item(name: "Caféine", dose: 80, unit: "mg", route: "Orale", hour: 8, note: "Expresso du matin"),
        Item(name: "Caféine", dose: 120, unit: "mg", route: "Orale", hour: 9, note: "Grand café filtre"),
        Item(name: "L-Theanine", dose: 200, unit: "mg", route: "Orale", hour: 9, note: "Avec le café, pour éviter la nervosité"),
    ]
    private static let afternoon: [Item] = [
        Item(name: "Caféine", dose: 45, unit: "mg", route: "Orale", hour: 15, note: "Thé vert"),
        Item(name: "Paracétamol", dose: 1000, unit: "mg", route: "Orale", hour: 14, note: "Mal de tête, beaucoup d’écran"),
        Item(name: "Ibuprofen", dose: 400, unit: "mg", route: "Orale", hour: 13, note: "Courbatures après le sport, en mangeant"),
        Item(name: "Nicotine polacrilex", dose: 2, unit: "mg", route: "Orale", hour: 16, note: "Gomme de sevrage tabagique"),
    ]
    private static let evening: [Item] = [
        Item(name: "Alcool", dose: 1, unit: "verre", route: "Orale", hour: 20, note: "Un verre de vin au dîner"),
        Item(name: "CBD", dose: 10, unit: "mg", route: "Sublinguale", hour: 21, note: "Huile CBD, pour décompresser"),
        Item(name: "Melatonin", dose: 1, unit: "mg", route: "Orale", hour: 23, note: "Décalage horaire"),
    ]
    private static let notes = [
        "Bonne nuit, réveil en forme.", "Journée chargée, j’ai limité le café après 16 h.", "Pause écran, balade de 30 min.",
        "Hydratation : 2 L d’eau aujourd’hui.", "Dîner entre amis, un seul verre et de l’eau à côté.", "Séance de sport, étirements.",
        "Objectif : pas de café après 15 h cette semaine.", "Plus de cigarette depuis 12 jours 💪",
    ]

    static func generate(days: Int = 45) -> JournalDB {
        var db = JournalDB()
        let cal = Calendar.current
        var rng = SystemRandomNumberGenerator()
        for d in stride(from: days, through: 0, by: -1) {
            guard let day = cal.date(byAdding: .day, value: -d, to: cal.startOfDay(for: Date())) else { continue }
            var picks: [Item] = [morning.randomElement(using: &rng)!]
            if Int.random(in: 0..<3, using: &rng) == 0 { picks.append(afternoon.randomElement(using: &rng)!) }
            let weekday = cal.component(.weekday, from: day)
            if weekday == 6 || weekday == 7 || Int.random(in: 0..<5, using: &rng) == 0 { picks.append(evening.randomElement(using: &rng)!) }
            var exp = Experience(title: L10n.shared.longDate(day), experienceDate: day)
            for it in picks {
                let t = cal.date(bySettingHour: it.hour, minute: Int.random(in: 0...45, using: &rng), second: 0, of: day) ?? day
                if t > Date() { continue }
                exp.ingestions.append(Ingestion(experienceId: exp.id, substanceName: it.name, route: it.route, dose: it.dose, doseUnit: it.unit, ingestionTime: t, notes: it.note))
            }
            if exp.ingestions.isEmpty { continue }
            exp.ingestions.sort { $0.ingestionTime < $1.ingestionTime }
            exp.experienceDate = exp.ingestions[0].ingestionTime
            exp.feeling = Int.random(in: 3...5, using: &rng)
            if Int.random(in: 0..<3, using: &rng) == 0 {
                exp.timedNotes.append(TimedNote(time: exp.ingestions.last!.ingestionTime.addingTimeInterval(3600), text: notes.randomElement(using: &rng)!))
            }
            if Int.random(in: 0..<8, using: &rng) == 0 { exp.favorite = true }
            exp.location = ["Maison", "Bureau", "Chez des amis", "Café du coin", ""].randomElement(using: &rng)!
            exp.modifiedAt = exp.experienceDate
            db.experiences.append(exp)
        }
        return db
    }
}
