import SwiftUI

private struct ToolScroll<C: View>: View {
    @ViewBuilder var content: () -> C
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) { content() }.padding(16).padding(.bottom, 90)
        }
        .scrollDismissesKeyboard(.interactively)
        .takoScreen()
        .navigationBarTitleDisplayMode(.inline)
    }
}

private func dec(_ s: String) -> Double { Double(s.replacingOccurrences(of: ",", with: ".")) ?? 0 }

// MARK: - Réduction des risques

struct ReductionView: View {
    @Environment(\.palette) private var p
    @Environment(\.openURL) private var openURL

    var body: some View {
        let store = ContentStore.shared
        ToolScroll {
            SectionHeader(kicker: T("reduction.kicker"), title: T("reduction.title"), subtitle: T("reduction.subtitle"), icon: "cross.case.fill")
            RiskBanner(kind: .danger, title: T("reduction.emergency"), message: TL(T("reduction.emergencyFr"), T("reduction.emergencyEn")))
            HStack(spacing: 10) {
                emergencyButton("15 · SAMU", "tel:15")
                emergencyButton("112", "tel:112")
                emergencyButton("DIS", "tel:0800231313")
            }

            ForEach(store.rdrKit) { sec in
                VStack(alignment: .leading, spacing: 8) {
                    Text(sec.title).font(.tako(.headline)).foregroundStyle(p.accent)
                    ForEach(sec.items, id: \.self) { i in HStack(alignment: .top, spacing: 8) { Text("•"); Text(i).font(.tako(.callout)) } }
                }
                .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard()
            }
            ForEach(store.rdrTips.tips, id: \.title) { t in
                VStack(alignment: .leading, spacing: 4) {
                    Text(t.title).font(.tako(.subheadline, weight: .bold))
                    Text(t.text).font(.tako(.footnote)).foregroundStyle(p.secondary)
                }
                .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 20)
            }
            ForEach(store.rdrTips.groups) { g in
                Text(g.title).font(.tako(.headline)).padding(.top, 6)
                ForEach(g.items) { c in contact(name: c.name, desc: c.desc, phone: c.phone, url: c.url, hours: c.hours) }
            }
            Text(T("nav.alerts")).font(.tako(.headline)).padding(.top, 6)
            ForEach(store.resources) { r in contact(name: r.name, desc: r.blurb, phone: r.phone, url: r.url, hours: r.hours) }
            Text(T("reduction.disclaimer")).font(.tako(.caption)).foregroundStyle(p.secondary)
        }
    }

    private func emergencyButton(_ title: String, _ url: String) -> some View {
        Button { if let u = URL(string: url) { openURL(u) } } label: {
            Label(title, systemImage: "phone.fill").font(.tako(.footnote, weight: .bold)).frame(maxWidth: .infinity)
        }
        .buttonStyle(.glassProminent).tint(p.danger)
    }

    private func contact(name: String, desc: String?, phone: String?, url: String?, hours: String?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(name).font(.tako(.subheadline, weight: .bold))
            if let d = desc { Text(d).font(.tako(.footnote)).foregroundStyle(p.secondary) }
            if let h = hours { Text(h).font(.tako(.caption)).foregroundStyle(p.secondary) }
            HStack(spacing: 12) {
                if let ph = phone, let u = URL(string: "tel:" + ph.filter { $0.isNumber || $0 == "+" }) {
                    Link(destination: u) { Label(ph, systemImage: "phone.fill").font(.tako(.caption, weight: .bold)) }
                }
                if let w = url, let u = URL(string: w) { Link(destination: u) { Label(T("reduction.site"), systemImage: "safari").font(.tako(.caption, weight: .bold)) } }
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 20)
    }
}

// MARK: - Alcoolémie (Widmark)

struct AlcoolView: View {
    @Environment(\.palette) private var p
    @State private var volume = "25"
    @State private var degree = "5"
    @State private var weight = "70"
    @State private var hours = "0"
    @State private var male = true
    @EnvironmentObject private var profile: ProfileStore

    var body: some View {
        let g = ((dec(degree) / 100) * dec(volume) * 10 * 0.789) / (max(dec(weight), 1) * (male ? 0.68 : 0.55)) - 0.15 * dec(hours)
        let bac = max(0, g)
        ToolScroll {
            SectionHeader(kicker: TL("Calculateur", "Calculator"), title: TL("Alcoolémie", "Blood alcohol"),
                          subtitle: TL("Estimation Widmark, indicative — pas un éthylotest. France : 0,5 g/L.", "Widmark estimate, indicative — not a breathalyser. France limit: 0.5 g/L."), icon: "wineglass.fill")
            GlassCard {
                VStack(alignment: .leading, spacing: 12) {
                    // Lot 02 : sélecteurs − / + au lieu des champs noirs.
                    TakoValueField(label: TL("Volume", "Volume"), text: $volume, unit: "cl", step: 5, range: 0...500)
                    TakoValueField(label: TL("Degré", "ABV"), text: $degree, unit: "%", step: 0.5, range: 0...96)
                    TakoValueField(label: TL("Poids", "Weight"), text: $weight, unit: "kg", step: 1, range: 20...300)
                    TakoValueField(label: TL("Depuis le premier verre", "Since the first drink"), text: $hours, unit: "h", step: 0.5, range: 0...48)
                    Picker("", selection: $male) { Text(TL("Homme", "Male")).tag(true); Text(TL("Femme", "Female")).tag(false) }.pickerStyle(.segmented)
                }
            }
            GlassCard {
                VStack(alignment: .leading, spacing: 8) {
                    Text(String(format: "%.2f g/L", bac)).font(.tako(size: 40, weight: .bold, heading: true)).monospacedDigit().trophy(.alcoholCalc)
                    Text(bac < 0.5 ? TL("Sous le seuil légal 0,5 g/L — ça n’autorise pas de conduire.", "Under the 0.5 g/L legal limit — that does not mean it is safe to drive.")
                                    : TL("Au-dessus de 0,5 g/L. Ne conduis pas.", "Above 0.5 g/L. Do not drive."))
                        .font(.tako(.subheadline)).foregroundStyle(bac < 0.5 ? p.good : p.danger)
                    Text(TL("Décroissance ≈ 0,15 g/L/h. Absorption, nourriture et métabolisme changent tout. Ce n’est pas un outil médico-légal.",
                            "Decay ≈ 0.15 g/L/h. Absorption, food and metabolism change everything. Not a forensic tool.")).font(.tako(.caption)).foregroundStyle(p.secondary)
                }
            }
        }
            .onAppear {
            if profile.profile.weightKg > 0 { weight = String(Int(profile.profile.weightKg)) }
            if profile.profile.sex == "f" { male = false }
        }
    }

    private func field(_ label: String, _ b: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.tako(.caption)).foregroundStyle(p.secondary)
            TextField("0", text: b).keyboardType(.decimalPad).takoField()
        }
    }
}

// MARK: - Pureté

struct PureteView: View {
    @Environment(\.palette) private var p
    @State private var mass = "250"
    @State private var pct = "65"

    var body: some View {
        let pc = min(100, max(0, dec(pct)))
        let active = dec(mass) * pc / 100
        ToolScroll {
            SectionHeader(kicker: "Labo", title: TL("Pureté", "Purity"),
                          subtitle: TL("Masse × pourcentage. Indicatif — un réactif n’est pas une chromatographie.", "Mass × percentage. Indicative — a reagent test is not chromatography."), icon: "scalemass.fill")
            GlassCard {
                VStack(alignment: .leading, spacing: 12) {
                    Text(TL("Masse (mg)", "Mass (mg)")).font(.tako(.caption)).foregroundStyle(p.secondary)
                    TextField("250", text: $mass).keyboardType(.decimalPad).takoField()
                    Text(TL("Pureté \(Int(pc)) %", "Purity \(Int(pc)) %")).font(.tako(.caption)).foregroundStyle(p.secondary)
                    Slider(value: Binding(get: { pc }, set: { pct = String(Int($0)) }), in: 1...100, step: 1)
                    TextField("65", text: $pct).keyboardType(.decimalPad).takoField()
                }
            }
            GlassCard {
                VStack(alignment: .leading, spacing: 8) {
                    Text(String(format: TL("%.1f mg actifs", "%.1f mg active"), active)).font(.tako(size: 34, weight: .bold, heading: true)).monospacedDigit()
                    ProgressBar(value: pc, color: p.accent).trophy(.purityCalc)
                    Text(TL("Si le labo dit 64 % et le cachet pèse 250 mg, tu n’as pas 250 mg de molécule.", "If the lab says 64% and the pill weighs 250 mg, you do not have 250 mg of the molecule."))
                        .font(.tako(.caption)).foregroundStyle(p.secondary)
                }
            }
        }
    }
}

// MARK: - DUDIT

struct DuditView: View {
    @Environment(\.palette) private var p
    @State private var started = false
    @State private var answers: [Int] = []

    private var questions: [String] {
        TL("""
        À quelle fréquence consommez-vous des substances psychoactives (hors alcool, hors tabac prescrit) ?|Consommez-vous plus d’un type de substance lors d’une même occasion ?|Combien de fois prenez-vous des substances un jour typique de consommation ?|À quelle fréquence êtes-vous fortement influencé·e par une substance ?|Au cours de l’année, avez-vous ressenti un craving si fort que vous ne pouviez pas y résister ?|Vous est-il arrivé de ne plus pouvoir arrêter une fois commencé ?|À quelle fréquence une prise vous a-t-elle fait négliger quelque chose que vous deviez faire ?|À quelle fréquence avez-vous eu besoin d’une prise le lendemain pour « remettre à niveau » ?|À quelle fréquence avez-vous eu de la culpabilité ou mauvaise conscience à cause de votre conso ?|Vous ou quelqu’un d’autre a-t-il été blessé (mentalement ou physiquement) à cause de votre conso ?|Un proche, un·e ami·e ou un soignant s’est-il inquiété de votre conso, ou vous a-t-il dit d’arrêter ?
        """, """
        How often do you use psychoactive substances (other than alcohol, other than prescribed nicotine)?|Do you use more than one type of substance on the same occasion?|How many times do you take substances on a typical day when you use?|How often are you heavily influenced by a substance?|Over the past year, have you felt a craving so strong you could not resist it?|Have you been unable to stop once you started?|How often has a session made you neglect something you needed to do?|How often have you needed a dose the next day to ‘level out’?|How often have you felt guilt or a bad conscience because of your use?|Have you or anyone else been hurt (mentally or physically) because of your use?|Has a relative, friend or health worker been worried about your use, or told you to stop?
        """).components(separatedBy: "|").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
    }
    private var freq: [String] {
        TL("Jamais|Moins d’une fois / mois|Chaque mois|Chaque semaine|Quotidien ou presque", "Never|Less than monthly|Monthly|Weekly|Daily or almost").components(separatedBy: "|")
    }
    private var yesNo: [String] {
        TL("Non|Oui, mais pas l’année passée|Oui, l’année passée", "No|Yes, but not in the past year|Yes, in the past year").components(separatedBy: "|")
    }

    var body: some View {
        let qs = questions
        let idx = answers.count
        ToolScroll {
            SectionHeader(kicker: T("dudit.kicker"), title: T("dudit.title"), subtitle: T("dudit.privacy"), icon: "checklist")
            if !started {
                GlassCard {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(T("dudit.lead")).font(.tako(.callout))
                        Button { answers = []; started = true } label: { Text(T("dudit.start")).frame(maxWidth: .infinity) }.buttonStyle(.glassProminent)
                    }
                }
            } else if idx < qs.count {
                ProgressView(value: Double(idx), total: Double(qs.count)).tint(p.accent)
                GlassCard {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("\(idx + 1)/\(qs.count)").font(.tako(.caption, weight: .bold)).foregroundStyle(p.accent)
                        Text(qs[idx]).font(.tako(.headline))
                        let opts = idx >= 9 ? yesNo : freq
                        ForEach(Array(opts.enumerated()), id: \.offset) { i, label in
                            Button { answers.append(idx >= 9 ? i * 2 : i) } label: { Text(label).frame(maxWidth: .infinity) }.buttonStyle(.glass)
                        }
                    }
                }
            } else {
                let score = answers.reduce(0, +)
                let (title, desc, color): (String, String, Color) = score <= 5
                    ? (TL("Faible", "Low"), TL("Tes réponses ne suggèrent pas de trouble de l’usage. Reste honnête avec toi-même si ça change.", "Your answers do not suggest a use disorder. Stay honest with yourself if things change."), p.good)
                    : (score <= 24
                       ? (TL("Usage nocif / à risque", "Harmful / risky"), TL("Usage potentiellement nocif. En parler à un professionnel ou un CAARUD / CSAPA peut aider — sans jugement.", "Possible harmful use. Talking with a professional or a harm-reduction service can help — no judgement."), p.warn)
                       : (TL("Dépendance probable", "Probable dependence"), TL("Le score est dans la zone souvent associée à une dépendance. Tu n’es pas seul·e : Drogues Info Service 0 800 23 13 13, ou un CSAPA.", "The score is in the range often associated with dependence. You are not alone: Drogues Info Service 0 800 23 13 13, or a local CSAPA."), p.danger))
                GlassCard(tint: color.opacity(0.2)) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("\(score) / 44").trophy(.duditDone).font(.tako(size: 36, weight: .bold, heading: true))
                        Text(title).font(.tako(.title3, weight: .bold)).foregroundStyle(color)
                        Text(desc).font(.tako(.callout))
                        Button { answers = []; started = false } label: { Text(T("dudit.again")).frame(maxWidth: .infinity) }.buttonStyle(.glass)
                    }
                }
            }
        }
    }
}

// MARK: - Récits (Erowid, Psychoactif…)

struct ExperiencesView: View {
    @Environment(\.palette) private var p
    @Environment(\.openURL) private var openURL
    @State private var q = ""

    var body: some View {
        let needle = norm(q)
        let list = ContentStore.shared.reports.filter { needle.isEmpty || norm($0.substance).contains(needle) || norm($0.title).contains(needle) }
        ToolScroll {
            SectionHeader(kicker: T("nav.experiences"), title: T("reports.title"), subtitle: T("reports.subtitle"), icon: "text.book.closed.fill")
            HStack { Image(systemName: "magnifyingglass").foregroundStyle(p.secondary); TextField(T("common.search"), text: $q).textInputAutocapitalization(.never) }
                .padding(12).glassCard(radius: 20)
            ForEach(list) { r in
                VStack(alignment: .leading, spacing: 6) {
                    HStack { TakoChip(text: r.substance); TakoChip(text: r.source); Spacer(); if let y = r.year { Text(String(y)).font(.tako(.caption)).foregroundStyle(p.secondary) } }
                    Text(r.title).font(.tako(.headline))
                    if let e = r.excerpt ?? r.effects { Text(e).font(.tako(.footnote)).foregroundStyle(p.secondary).lineLimit(4) }
                    if let a = r.author { Text("\(T("reports.author")) : \(a)").font(.tako(.caption)).foregroundStyle(p.secondary) }
                    if let u = r.url, let url = URL(string: u) { Button { openURL(url) } label: { Label(T("reports.source"), systemImage: "arrow.up.right.square").font(.tako(.caption, weight: .bold)) } }
                }
                .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 22)
            }
        }
    }
}

// MARK: - Notes (toutes les notes du journal)

struct NotesView: View {
    @EnvironmentObject private var journal: JournalStore
    @Environment(\.palette) private var p

    private struct NoteItem: Identifiable { var id: String; var expId: String; var title: String; var text: String; var date: Date? }

    var body: some View {
        var items: [NoteItem] = []
        for e in journal.experiences {
            if !e.notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                items.append(NoteItem(id: e.id, expId: e.id, title: e.title, text: e.notes, date: nil))
            }
            for n in e.timedNotes { items.append(NoteItem(id: n.id, expId: e.id, title: n.title.isEmpty ? e.title : "\(e.title) · \(n.title)", text: n.text, date: n.time)) }
            for i in e.ingestions where !i.notes.isEmpty { items.append(NoteItem(id: i.id, expId: e.id, title: "\(e.title) · \(i.substanceName)", text: i.notes, date: i.ingestionTime)) }
        }
        return ToolScroll {
            SectionHeader(kicker: T("nav.notes"), title: T("nav.notes"), subtitle: nil, icon: "note.text")
            if items.isEmpty { EmptyStateView(icon: "note.text", title: T("logs.empty")) }
            ForEach(items) { n in
                NavigationLink(value: n.expId) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(n.title).font(.tako(.caption, weight: .bold)).foregroundStyle(p.accent)
                        Text(n.text).font(.tako(.callout)).multilineTextAlignment(.leading)
                        if let d = n.date { Text(L10n.shared.dateTimeString(d)).font(.tako(.caption2)).foregroundStyle(p.secondary) }
                    }
                    .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 20, interactive: true)
                }.buttonStyle(.plain)
            }
        }
    }
}
