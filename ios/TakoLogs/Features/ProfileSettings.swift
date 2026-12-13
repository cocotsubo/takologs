import SwiftUI

/// Réglages › Profil : corps, tolérances, traitements (mêmes formulaires que l'écran de bienvenue).
struct ProfileEditView: View {
    @Environment(\.palette) private var p
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                SectionHeader(kicker: TL("Profil", "Profile"), title: TL("Toi", "You"),
                              subtitle: TL("Sert aux conseils de dose, à l’alcoolémie et à Tako. Reste sur l’appareil.",
                                           "Used for dose advice, blood alcohol and Tako. Stays on device."), icon: "person.fill")
                ProfileBodyForm()
                Text(TL("Tolérance actuelle", "Current tolerance")).font(.tako(.title3))
                ToleranceForm()
                Text(TL("Traitements", "Medication")).font(.tako(.title3))
                MedicationForm()
            }
            .padding(16).padding(.bottom, 90)
        }
        .takoScreen()
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Couleur, emoji et surnom de chaque substance (celles du journal + favoris).
struct SubstanceColorsView: View {
    @EnvironmentObject private var journal: JournalStore
    @EnvironmentObject private var catalog: Catalog
    @EnvironmentObject private var prefs: UserPrefs
    @Environment(\.palette) private var p
    @State private var editing: Substance?
    @State private var q = ""

    private var list: [Substance] {
        if !q.isEmpty { return catalog.search(q, limit: 30) }
        var seen = Set<String>()
        let used = journal.allIngestions.map(\.substanceName).compactMap { catalog.find(name: $0) }
        let favs = prefs.favorites.compactMap { catalog.substance(slug: $0) }
        return (used + favs).filter { seen.insert($0.slug).inserted }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(kicker: TL("Personnalisation", "Customisation"), title: TL("Couleurs des substances", "Substance colours"),
                              subtitle: TL("La couleur sert sur les courbes, les puces et les partages.", "The colour is used on curves, chips and shares."),
                              icon: "paintpalette.fill")
                HStack { Image(systemName: "magnifyingglass").foregroundStyle(p.secondary); TextField(T("common.search"), text: $q) }
                    .padding(12).glassCard(radius: 20)
                if list.isEmpty { EmptyStateView(icon: "paintpalette", title: TL("Cherche une substance pour la personnaliser.", "Search a substance to customise it.")) }
                ForEach(list) { s in
                    let c = prefs.color(for: s, name: s.name, fallback: catalog.categoryColor(s.category))
                    HStack(spacing: 12) {
                        SubstanceBadge(emoji: prefs.emoji(for: s), color: c, size: 40)
                        Text(prefs.name(for: s)).font(.tako(.headline))
                        Spacer()
                        ColorPicker("", selection: Binding(get: { c }, set: { prefs.colors[s.slug] = $0.toHex() }), supportsOpacity: false)
                            .labelsHidden()
                        Button { editing = s } label: { Image(systemName: "face.smiling") }.buttonStyle(.glass)
                    }
                    .padding(12).glassCard(radius: 20)
                }
                if !prefs.colors.isEmpty {
                    Button(role: .destructive) { prefs.colors = [:] } label: { Text(TL("Réinitialiser toutes les couleurs", "Reset all colours")).frame(maxWidth: .infinity) }
                        .buttonStyle(.glass)
                }
            }
            .padding(16).padding(.bottom, 90)
        }
        .takoScreen()
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $editing) { s in CustomizeSubstanceSheet(substance: s).presentationDetents([.medium, .large]) }
    }
}
