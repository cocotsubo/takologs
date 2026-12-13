import Foundation

/// Astuces courtes (craving + réduction des risques), en français et en anglais.
struct Tip: Identifiable, Hashable {
    enum Kind { case craving, rdr }
    var id: String
    var kind: Kind
    var emoji: String
    var titleFR: String
    var bodyFR: String
    var titleEN: String
    var bodyEN: String
    var title: String { TL(titleFR, titleEN) }
    var body: String { TL(bodyFR, bodyEN) }
}

enum Tips {
    static let craving: [Tip] = [
        .init(id: "c-wave", kind: .craving, emoji: "🌊", titleFR: "Surfer sur la vague", bodyFR: "Une envie monte, culmine puis redescend, souvent en 15 à 30 minutes. Observe-la sans agir : note son intensité de 1 à 10 toutes les 5 minutes.",
              titleEN: "Urge surfing", bodyEN: "A craving rises, peaks and fades, often within 15–30 minutes. Watch it without acting: rate it 1–10 every 5 minutes."),
        .init(id: "c-delay", kind: .craving, emoji: "⏳", titleFR: "La règle des 15 minutes", bodyFR: "Décide de reporter de 15 minutes. Mets un minuteur, fais autre chose, puis réévalue. Souvent l’envie a baissé.",
              titleEN: "The 15-minute rule", bodyEN: "Decide to wait 15 minutes. Set a timer, do something else, then reassess. Often the urge has dropped."),
        .init(id: "c-halt", kind: .craving, emoji: "🛑", titleFR: "HALT : faim, colère, solitude, fatigue", bodyFR: "Beaucoup d’envies viennent d’un besoin de base. As-tu faim, es-tu en colère, seul·e ou fatigué·e ? Réponds d’abord à ce besoin.",
              titleEN: "HALT: hungry, angry, lonely, tired", bodyEN: "Many urges come from a basic need. Are you hungry, angry, lonely or tired? Meet that need first."),
        .init(id: "c-breath", kind: .craving, emoji: "🫁", titleFR: "Respiration 4-4-6", bodyFR: "Inspire 4 s, bloque 4 s, expire 6 s, pendant 3 minutes. L’expiration longue calme le système nerveux.",
              titleEN: "4-4-6 breathing", bodyEN: "Breathe in 4 s, hold 4 s, out 6 s, for 3 minutes. The long exhale calms your nervous system."),
        .init(id: "c-call", kind: .craving, emoji: "📞", titleFR: "Parler à quelqu’un", bodyFR: "Un message ou un appel à une personne de confiance suffit souvent à casser la boucle. Drogues Info Service : 0 800 23 13 13 (gratuit, anonyme).",
              titleEN: "Talk to someone", bodyEN: "A text or call to someone you trust often breaks the loop. Find a local helpline if you need one."),
        .init(id: "c-move", kind: .craving, emoji: "🚶", titleFR: "Bouger 10 minutes", bodyFR: "Marche, escaliers, douche froide : changer d’état physique fait baisser l’intensité de l’envie.",
              titleEN: "Move for 10 minutes", bodyEN: "Walk, stairs, a cold shower: changing your physical state lowers the urge."),
        .init(id: "c-trigger", kind: .craving, emoji: "🧭", titleFR: "Repérer le déclencheur", bodyFR: "Lieu, personne, heure, émotion ? Note-le dans TakoLogs : repérer tes déclencheurs aide à les éviter ou à s’y préparer.",
              titleEN: "Spot the trigger", bodyEN: "Place, person, time, emotion? Note it in TakoLogs: knowing your triggers helps you avoid or prepare for them."),
        .init(id: "c-why", kind: .craving, emoji: "💬", titleFR: "Relire tes raisons", bodyFR: "Écris (ou relis) pourquoi tu veux réduire ou faire une pause. Les avoir sous les yeux aide au moment critique.",
              titleEN: "Reread your reasons", bodyEN: "Write (or reread) why you want to cut down or take a break. Having them in front of you helps at the critical moment."),
        .init(id: "c-access", kind: .craving, emoji: "🔒", titleFR: "Mettre de la distance", bodyFR: "Rendre le produit moins accessible (le confier, ne pas en racheter) diminue fortement les prises impulsives.",
              titleEN: "Add distance", bodyEN: "Making the substance harder to reach (give it to someone, don’t restock) strongly reduces impulsive use."),
        .init(id: "c-kind", kind: .craving, emoji: "🤍", titleFR: "Pas de culpabilité", bodyFR: "Un écart n’efface pas tes progrès. Note ce qui s’est passé, sans te juger, et repars.",
              titleEN: "No guilt", bodyEN: "A slip doesn’t erase your progress. Note what happened, without judgement, and carry on."),
    ]

    static let rdr: [Tip] = [
        .init(id: "r-test", kind: .rdr, emoji: "🧪", titleFR: "Teste ton produit", bodyFR: "Les analyses trouvent régulièrement autre chose que prévu (cathinones, nitazènes…). Utilise un service d’analyse ou des réactifs.",
              titleEN: "Test your substance", bodyEN: "Lab tests regularly find something else (cathinones, nitazenes…). Use a drug-checking service or reagents."),
        .init(id: "r-low", kind: .rdr, emoji: "🪶", titleFR: "Commence bas, attends", bodyFR: "Nouvelle substance, nouveau lot ou pause longue : commence par une dose légère et attends le pic avant de redoser.",
              titleEN: "Start low, go slow", bodyEN: "New substance, new batch or long break: start light and wait for the peak before redosing."),
        .init(id: "r-scale", kind: .rdr, emoji: "⚖️", titleFR: "Utilise une balance", bodyFR: "Une balance au milligramme évite les erreurs de dosage à l’œil, surtout pour les substances puissantes.",
              titleEN: "Use a scale", bodyEN: "A milligram scale avoids eyeballing errors, especially with potent substances."),
        .init(id: "r-mix", kind: .rdr, emoji: "⚠️", titleFR: "Attention aux mélanges", bodyFR: "Dépresseurs ensemble (alcool, GHB, benzos, opioïdes) = risque d’arrêt respiratoire. Vérifie les interactions dans TakoLogs.",
              titleEN: "Mind the mixes", bodyEN: "Depressants together (alcohol, GHB, benzos, opioids) = risk of stopped breathing. Check interactions in TakoLogs."),
        .init(id: "r-water", kind: .rdr, emoji: "💧", titleFR: "Hydratation mesurée", bodyFR: "En soirée stimulante : environ 250 mL d’eau par heure en dansant, moins au repos. Plus n’est pas plus sûr.",
              titleEN: "Measured hydration", bodyEN: "On stimulants: about 250 mL of water per hour while dancing, less at rest. More is not safer."),
        .init(id: "r-heat", kind: .rdr, emoji: "🌡️", titleFR: "Fais des pauses au frais", bodyFR: "Chaleur + stimulants = surchauffe. Sors prendre l’air régulièrement.",
              titleEN: "Take cool breaks", bodyEN: "Heat + stimulants = overheating. Step out for fresh air regularly."),
        .init(id: "r-sitter", kind: .rdr, emoji: "🧑‍🤝‍🧑", titleFR: "Jamais seul·e", bodyFR: "Une personne sobre à proximité change tout en cas de problème, surtout avec les dépresseurs et les psychédéliques.",
              titleEN: "Never alone", bodyEN: "A sober person nearby changes everything if something goes wrong, especially with depressants and psychedelics."),
        .init(id: "r-naloxone", kind: .rdr, emoji: "💉", titleFR: "Naloxone à portée", bodyFR: "Avec des opioïdes (ou un risque de contamination), garde de la naloxone et apprends à l’utiliser.",
              titleEN: "Keep naloxone nearby", bodyEN: "With opioids (or contamination risk), keep naloxone and learn how to use it."),
        .init(id: "r-gear", kind: .rdr, emoji: "🧻", titleFR: "Matériel personnel", bodyFR: "Ne partage pas pailles, pipes ou seringues : hépatites et VIH se transmettent ainsi. Les CAARUD en donnent gratuitement.",
              titleEN: "Your own gear", bodyEN: "Don’t share straws, pipes or needles: hepatitis and HIV spread that way. Harm-reduction services give them for free."),
        .init(id: "r-space", kind: .rdr, emoji: "📅", titleFR: "Espace les prises", bodyFR: "La tolérance et la neurotoxicité augmentent avec la fréquence. TakoLogs suit ta tolérance dans l’onglet Journal.",
              titleEN: "Space it out", bodyEN: "Tolerance and neurotoxicity rise with frequency. TakoLogs tracks your tolerance in the Journal tab."),
        .init(id: "r-drive", kind: .rdr, emoji: "🚗", titleFR: "Pas de volant", bodyFR: "Attends d’être complètement redescendu·e, et le lendemain pour beaucoup de substances.",
              titleEN: "Don’t drive", bodyEN: "Wait until you’re fully sober, often the next day for many substances."),
        .init(id: "r-sleep", kind: .rdr, emoji: "😴", titleFR: "Récupérer", bodyFR: "Après une session : manger, boire, dormir. Évite de redoser pour « remonter ».",
              titleEN: "Recover", bodyEN: "After a session: eat, drink, sleep. Avoid redosing to “come back up”."),
        .init(id: "r-emergency", kind: .rdr, emoji: "🚑", titleFR: "Signes d’urgence", bodyFR: "Douleur thoracique, respiration lente, confusion, perte de conscience, température très élevée : appelle le 15 ou le 112.",
              titleEN: "Emergency signs", bodyEN: "Chest pain, slow breathing, confusion, unconsciousness, very high temperature: call emergency services."),
    ]

    static var all: [Tip] { craving + rdr }

    /// Astuce du jour (stable pour une date donnée).
    static func ofTheDay(_ date: Date = Date(), kind: Tip.Kind? = nil) -> Tip {
        let list = kind == .craving ? craving : (kind == .rdr ? rdr : all)
        let d = Calendar.current.ordinality(of: .day, in: .era, for: date) ?? 0
        return list[d % list.count]
    }
}
