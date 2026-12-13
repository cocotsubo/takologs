import SwiftUI

/// Lot 06 : « Faire un point » pendant une session.
/// Questionnaire court avec sélecteurs animés ; la réponse est enregistrée comme note horodatée de la session.
struct CheckInSheet: View {
    var onSave: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.palette) private var p

    @State private var body_ = 3
    @State private var mind = 3
    @State private var comfort = 3
    @State private var symptoms: Set<String> = []
    @State private var comment = ""

    /// Signes qui demandent d'appeler les secours sans attendre.
    private static let severe: Set<String> = ["chest", "breath", "conscious", "seizure", "heat"]

    private var symptomList: [(String, String)] {
        [("nausea", TL("Nausées", "Nausea")), ("anxiety", TL("Anxiété", "Anxiety")), ("heart", TL("Cœur rapide", "Racing heart")),
         ("headache", TL("Mal de tête", "Headache")), ("cold", TL("Frissons", "Chills")), ("confused", TL("Confusion", "Confusion")),
         ("chest", TL("Douleur à la poitrine", "Chest pain")), ("breath", TL("Difficulté à respirer", "Trouble breathing")),
         ("heat", TL("Très chaud, ne transpire plus", "Very hot, no sweating")), ("seizure", TL("Convulsions", "Seizure")),
         ("conscious", TL("Difficile à réveiller", "Hard to wake up"))]
    }

    private var hasSevere: Bool { !symptoms.isDisjoint(with: Self.severe) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    scale(TL("Corps", "Body"), icon: "figure.stand", value: $body_)
                    scale(TL("Moral", "Mind"), icon: "brain.head.profile", value: $mind)
                    scale(TL("Confort", "Comfort"), icon: "sofa.fill", value: $comfort)

                    VStack(alignment: .leading, spacing: 10) {
                        Text(TL("Effets indésirables", "Unwanted effects")).font(.tako(.headline))
                        FlowLayout(spacing: 6) {
                            ForEach(symptomList, id: \.0) { item in
                                let k = item.0, label = item.1
                                let on = symptoms.contains(k)
                                TakoChip(text: label, selected: on, color: Self.severe.contains(k) ? p.danger : nil) {
                                    withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                                        if on { symptoms.remove(k) } else { symptoms.insert(k) }
                                    }
                                }
                            }
                        }
                    }
                    .padding(14).glassCard()

                    if hasSevere {
                        VStack(alignment: .leading, spacing: 10) {
                            Label(TL("Appelle les secours maintenant", "Call emergency services now"), systemImage: "cross.case.fill")
                                .font(.tako(.headline)).foregroundStyle(p.danger)
                            Text(TL("Ces signes peuvent être graves. Ne reste pas seul·e, dis ce qui a été pris et quand.",
                                    "These signs can be serious. Don’t stay alone, say what was taken and when."))
                                .font(.tako(.footnote))
                            HStack(spacing: 10) {
                                Link(destination: URL(string: "tel:15")!) { Label("15 (SAMU)", systemImage: "phone.fill").frame(maxWidth: .infinity) }
                                    .buttonStyle(.glassProminent)
                                Link(destination: URL(string: "tel:112")!) { Label("112", systemImage: "phone.fill").frame(maxWidth: .infinity) }
                                    .buttonStyle(.glassProminent)
                            }
                        }
                        .padding(14).glassCard(tint: p.danger.opacity(0.25))
                        .transition(.scale.combined(with: .opacity))
                    }

                    TextField(TL("Un mot sur ton état (facultatif)", "A word on how you feel (optional)"), text: $comment, axis: .vertical)
                        .lineLimit(2...6)
                        .padding(12).glassCard(radius: 18)
                }
                .padding(16)
            }
            .takoScreen()
            .navigationTitle(TL("Faire un point", "Check in"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(T("common.cancel")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(T("common.save")) { onSave(summary()); Haptics.success(); dismiss() }
                }
            }
        }
    }

    private func scale(_ title: String, icon: String, value: Binding<Int>) -> some View {
        let faces = ["😣", "😕", "😐", "🙂", "😄"]
        return VStack(alignment: .leading, spacing: 10) {
            Label(title, systemImage: icon).font(.tako(.headline))
            HStack(spacing: 8) {
                ForEach(1...5, id: \.self) { i in
                    let on = value.wrappedValue == i
                    Button {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) { value.wrappedValue = i }
                        Haptics.tap()
                    } label: {
                        Text(faces[i - 1]).font(.system(size: on ? 34 : 24))
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .glassEffect(on ? .regular.tint(p.accent.opacity(0.55)).interactive() : .regular.interactive(), in: Capsule())
                            .scaleEffect(on ? 1.06 : 1)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(title) \(i)/5")
                }
            }
        }
        .padding(14).glassCard()
    }

    private func summary() -> String {
        var s = "📍 " + TL("Point", "Check-in") + " — " + TL("corps", "body") + " \(body_)/5 · " + TL("moral", "mind") + " \(mind)/5 · " + TL("confort", "comfort") + " \(comfort)/5"
        let labels = symptomList.filter { symptoms.contains($0.0) }.map(\.1)
        if !labels.isEmpty { s += "\n⚠️ " + labels.joined(separator: ", ") }
        let c = comment.trimmingCharacters(in: .whitespacesAndNewlines)
        if !c.isEmpty { s += "\n" + c }
        return s
    }
}
