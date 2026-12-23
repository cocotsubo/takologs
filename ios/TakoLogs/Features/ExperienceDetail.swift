import SwiftUI
import Charts

struct ExperienceDetailView: View {
    let experienceId: String
    @EnvironmentObject private var journal: JournalStore
    @EnvironmentObject private var catalog: Catalog
    @EnvironmentObject private var prefs: UserPrefs
    @EnvironmentObject private var add: AddCoordinator
    @Environment(\.palette) private var p
    @Environment(\.dismiss) private var dismiss

    @State private var draft: Experience?
    @State private var newNote = ""
    // Lot 04 / 06 : heure choisie pour la note, édition d'une note, « Faire un point ».
    @State private var newNoteTime = Date()
    @State private var editingNote: TimedNote?
    @State private var newRichNote: TimedNote?
    @State private var checkingIn = false
    @State private var newAttachments: [NoteAttachment] = []
    @State private var writingReport = false
    @State private var bpmText = ""
    @State private var confirmDelete = false
    @State private var sharing = false
    @State private var sharingLive = false
    @State private var sendingTakoApp = false   // 60.0
    @State private var pendingDelete: Ingestion?
    @EnvironmentObject private var profile: ProfileStore
    @EnvironmentObject private var router: Router

    private static let shulgin: [(String, String)] = [
        ("minus", "–"), ("plusminus", "±"), ("plus", "+"), ("twoplus", "++"), ("threeplus", "+++"), ("fourplus", "++++"),
    ]

    var body: some View {
        Group {
            if let exp = journal.experience(id: experienceId) {
                content(exp)
            } else {
                EmptyStateView(icon: "questionmark.circle", title: T("logs.empty")).padding(16)
            }
        }
        .takoScreen()
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog(TL("Supprimer cette prise ?", "Delete this dose?"),
                            isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }), titleVisibility: .visible) {
            Button(T("common.delete"), role: .destructive) {
                if let ing = pendingDelete { withAnimation { journal.deleteIngestion(id: ing.id) }; Haptics.warning() }
                pendingDelete = nil
            }
        } message: {
            if let ing = pendingDelete { Text("\(ing.substanceName) · \(L10n.shared.dateTimeString(ing.ingestionTime))") }
        }
        .confirmationDialog(T("logs.deleteConfirm"), isPresented: $confirmDelete, titleVisibility: .visible) {
            Button(T("common.delete"), role: .destructive) { journal.deleteExperience(id: experienceId); dismiss() }
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                let fav = journal.experience(id: experienceId)?.favorite ?? false
                Button { save { $0.favorite.toggle() }; Haptics.success() } label: { Image(systemName: fav ? "star.fill" : "star") }
                    .accessibilityLabel(fav ? TL("Retirer des favoris", "Remove from favorites") : TL("Ajouter aux favoris", "Add to favorites"))
            }
            if !journal.isDecoy {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { sharingLive = true } label: { Image(systemName: "person.2.fill") }
                        .accessibilityLabel(TL("Partager à plusieurs", "Share together"))
                }
                // 60.0 : envoyer la session à des contacts TakoApp (avec suggestions)
                ToolbarItem(placement: .topBarTrailing) {
                    Button { sendingTakoApp = true } label: { Image(systemName: "paperplane") }
                        .accessibilityLabel(TL("Envoyer sur TakoApp", "Send on TakoApp"))
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button { sharing = true } label: { Image(systemName: "square.and.arrow.up") }
            }
        }
        .sheet(isPresented: $sharingLive) { ShareWithOthersSheet(experienceId: experienceId) }
        .sheet(isPresented: $sendingTakoApp) { TakoAppSendSessionSheet(experienceId: experienceId) }
        .sheet(isPresented: $writingReport) { ExperienceReportSheet(experienceId: experienceId) }
        .sheet(isPresented: $checkingIn) {
            CheckInSheet { text in save { $0.timedNotes.append(TimedNote(time: Date(), text: text)) } }
        }
        .sheet(item: $editingNote) { n in
            RichNoteSheet(note: n) { updated in
                save { e in if let i = e.timedNotes.firstIndex(where: { $0.id == updated.id }) { e.timedNotes[i] = updated } }
            }
        }
        #if DEBUG
        .task {
            if ProcessInfo.processInfo.arguments.contains("-tlNewNote") {
                try? await Task.sleep(for: .seconds(1))
                var n = TimedNote(time: Date(), text: "")
                n.title = "Test"; n.background = "#C9DDF7"
                newRichNote = n
            }
        }
        #endif
        .sheet(item: $newRichNote) { n in
            RichNoteSheet(note: n, isNew: true) { created in save { $0.timedNotes.append(created) } }
        }
        .sheet(isPresented: $sharing) {
            if let exp = journal.experience(id: experienceId) {
                let data = shareData(exp)
                let pal = AppSettings.shared.v.shareDarkStory ? ThemeStore.shared.palette(dark: true) : p
                ShareExportSheet(title: exp.title, baseName: exp.title) {
                    SessionShareView(data: data, p: pal)
                } document: {
                    SessionPDFDocument(data: data, p: pal)
                }
            }
        }
    }

    private func shareData(_ exp: Experience) -> SessionShareData {
        let lines = exp.sortedIngestions.map { i -> ShareIngestionLine in
            let s = catalog.find(name: i.substanceName)
            return ShareIngestionLine(emoji: prefs.emoji(for: s, name: i.substanceName), name: prefs.displayName(i.substanceName, substance: s),
                                      dose: AppSettings.shared.v.shareIncludeDoses ? "\(i.dose.map { fmtNumber($0) + " " + i.doseUnit } ?? "–") · \(Route.label(Route.normalize(i.route)))" : "",
                                      time: L10n.shared.timeString(i.ingestionTime),
                                      color: prefs.color(for: i, substance: s, fallback: p.accent))
        }
        let st = AppSettings.shared.v
        return SessionShareData(title: exp.title, date: L10n.shared.longDate(exp.experienceDate),
                                points: st.shareIncludeCurve ? (curve(exp)?.points ?? []) : [],
                                lines: lines, notes: st.shareIncludeNotes ? exp.notes : "", feeling: exp.feeling,
                                author: st.shareIncludeName ? profile.name : "",
                                avatar: st.shareIncludeAvatar ? profile.avatar : nil)
    }

    // MARK: Courbe de la session

    private func curve(_ exp: Experience) -> (points: [Double], start: Date, end: Date)? {
        let items: [(Ingestion, Substance?, CurveParams)] = exp.sortedIngestions.map { i in
            let s = catalog.find(name: i.substanceName)
            return (i, s, i.curveParams(s))
        }
        guard let start = items.map({ $0.0.ingestionTime }).min(),
              let end = items.map({ $0.0.ingestionTime.addingTimeInterval($0.2.total * 60) }).max(), end > start else { return nil }
        let amps = CurveMath.normalize(items.map { catalog.amplitude($0.1, dose: $0.0.dose, unit: $0.0.doseUnit, route: $0.0.route) })
        let ci = zip(items, amps).map { CurveMath.Item(start: $0.0.ingestionTime, params: $0.2, amplitude: $1) }
        return (CurveMath.samples(ci, from: start, to: end, count: 96), start, end)
    }

    /// Prises tracées, avec nom et couleur, pour la lecture au doigt de la courbe (v51.3).
    private func insightEntries(_ exp: Experience) -> [CurveInsightEntry] {
        let ings = exp.sortedIngestions
        let subs = ings.map { catalog.find(name: $0.substanceName) }
        let amps = CurveMath.normalize(zip(ings, subs).map { catalog.amplitude($1, dose: $0.dose, unit: $0.doseUnit, route: $0.route) })
        return ings.indices.map { i in
            CurveInsightEntry(name: prefs.displayName(ings[i].substanceName, substance: subs[i]),
                              color: prefs.color(for: ings[i], substance: subs[i], fallback: p.accent),
                              item: CurveMath.Item(start: ings[i].ingestionTime, params: ings[i].curveParams(subs[i]), amplitude: amps[i]))
        }
    }

    /// Supprime une note et ses pièces jointes.
    private func deleteNote(_ n: TimedNote) {
        n.attachments.forEach(NoteMedia.delete)
        save { $0.timedNotes.removeAll { $0.id == n.id } }
    }

    private func save(_ mutate: (inout Experience) -> Void) {
        guard var e = journal.experience(id: experienceId) else { return }
        mutate(&e)
        _ = journal.upsert(e)
    }

    @ViewBuilder
    private func content(_ exp: Experience) -> some View {
        let c = curve(exp)
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                TextField(T("logs.title"), text: Binding(get: { exp.title }, set: { v in save { $0.title = v } }))
                    .font(.tako(.title, weight: .bold))

                if let c {
                    VStack(alignment: .leading, spacing: 8) {
                        let frac = min(max(Date().timeIntervalSince(c.start) / c.end.timeIntervalSince(c.start), 0), 1)
                        let series = SessionSummary.series(exp.sortedIngestions.map { ($0, catalog.find(name: $0.substanceName)) },
                                                           from: c.start, to: c.end, catalog: catalog, prefs: prefs, fallback: p.accent, count: c.points.count)
                        Group {
                            if MusicEngine.shared.isPlaying && MusicEngine.shared.experienceId == exp.id || SessionSummary.unified || series.count < 2 {
                                DancingCurveView(points: c.points, nowFraction: frac, accent: SessionSummary.curveColor(exp, catalog: catalog, prefs: prefs, fallback: p.accent), showNow: Date() < c.end && Date() > c.start, experienceId: exp.id)
                            } else {
                                TakoSessionCurve(combined: c.points, series: series, nowFraction: frac, showNow: Date() < c.end && Date() > c.start, accent: p.accent)
                            }
                        }
                            .frame(height: CGFloat(AppSettings.shared.v.curveHeight))
                            .overlay {
                                CurveInsightOverlay(points: c.points, start: c.start, end: c.end,
                                                    entries: insightEntries(exp), heart: exp.heartRate)
                            }
                        Text(TL("Reste appuyé sur la courbe pour lire l’heure, l’intensité, le stade de chaque substance et tes BPM.",
                                "Press and hold the curve to read the time, intensity, each substance’s stage and your BPM."))
                            .font(.tako(.caption2)).foregroundStyle(p.secondary)
                        HStack {
                            Text(L10n.shared.dateTimeString(c.start)).font(.tako(.caption2)).foregroundStyle(p.secondary)
                            Spacer()
                            Text(L10n.shared.dateTimeString(c.end)).font(.tako(.caption2)).foregroundStyle(p.secondary)
                        }
                        // Lot 05 : légende des couleurs et limites du modèle.
                        if !SessionSummary.unified && series.count > 1 {
                            FlowLayout(spacing: 6) {
                                ForEach(series) { s in
                                    HStack(spacing: 4) {
                                        Circle().fill(s.color).frame(width: 8, height: 8)
                                        Text(prefs.displayName(s.id, substance: catalog.substance(slug: s.id) ?? catalog.find(name: s.id)))
                                            .font(.tako(.caption2, weight: .semibold))
                                    }
                                }
                            }
                        }
                        Text(TL("Estimation théorique à partir des durées moyennes des fiches et des doses notées. Ce n’est pas une mesure de ce qui se passe dans ton corps : poids, tolérance, estomac, interactions et produit réel changent tout.",
                                "Theoretical estimate from the cards’ average durations and the doses you logged. It is not a measure of what happens in your body: weight, tolerance, stomach, interactions and the actual product change everything."))
                            .font(.tako(.caption2)).foregroundStyle(p.secondary)
                    }
                    .padding(14).glassCard()
                }

                // 51.4 : interactions dangereuses en cours dans la session.
                SessionInteractionsCard(experience: exp)

                // Prises
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text(T("logs.entries")).font(.tako(.headline))
                        Spacer()
                        Button { add.requestAdd(experienceId: exp.id) } label: { Label(T("common.add"), systemImage: "plus") }
                            .buttonStyle(.glass)
                    }
                    let sortedIngs = exp.sortedIngestions
                    ForEach(Array(sortedIngs.enumerated()), id: \.element.id) { idx, ing in
                        let s = catalog.find(name: ing.substanceName)
                        // Lot 03 : intervalle depuis la prise précédente.
                        if idx > 0 {
                            let gap = ing.ingestionTime.timeIntervalSince(sortedIngs[idx - 1].ingestionTime)
                            if gap >= 60 {
                                Label(TL("\(SessionSummary.durationText(gap)) plus tard", "\(SessionSummary.durationText(gap)) later"), systemImage: "arrow.down")
                                    .font(.tako(.caption2, weight: .semibold)).foregroundStyle(p.secondary)
                                    .padding(.leading, 12)
                            }
                        }
                        HStack(spacing: 12) {
                            SubstanceBadge(emoji: prefs.emoji(for: s, name: ing.substanceName), color: prefs.color(for: ing, substance: s, fallback: p.accent), size: 38)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(ing.vapeTag != nil ? "💨 Vape · " + prefs.displayName(ing.substanceName, substance: s) : prefs.displayName(ing.substanceName, substance: s))
                                    .font(.tako(.subheadline, weight: .bold))
                                Text("\(AppSettings.shared.v.discreetDoses ? "•••" : (ing.dose.map { fmtNumber($0) + " " + ing.doseUnit } ?? "–")) · \(Route.label(Route.normalize(ing.route))) · \(L10n.shared.timeString(ing.ingestionTime))\(ing.endTime.map { " → " + L10n.shared.timeString($0) } ?? "")")
                                    .font(.tako(.caption)).foregroundStyle(p.secondary)
                                if !ing.notes.isEmpty { Text(ing.notes).font(.tako(.caption)).foregroundStyle(p.secondary) }
                                // Lot 03 : estimation documentée (fiche) de la montée, du pic et de la fin.
                                if let s, !s.duration.onsetMin.isEmpty, !s.duration.totalMin.isEmpty {
                                    let cp = ing.curveParams(s)
                                    let t0 = ing.ingestionTime
                                    Text(TL("Estimation (fiche) : montée vers \(L10n.shared.timeString(t0.addingTimeInterval(cp.onset * 60))), pic \(L10n.shared.timeString(t0.addingTimeInterval(cp.peakStart * 60)))–\(L10n.shared.timeString(t0.addingTimeInterval(cp.peakEnd * 60))), fin vers \(L10n.shared.timeString(t0.addingTimeInterval(cp.total * 60)))",
                                            "Estimate (card): onset around \(L10n.shared.timeString(t0.addingTimeInterval(cp.onset * 60))), peak \(L10n.shared.timeString(t0.addingTimeInterval(cp.peakStart * 60)))–\(L10n.shared.timeString(t0.addingTimeInterval(cp.peakEnd * 60))), ends around \(L10n.shared.timeString(t0.addingTimeInterval(cp.total * 60)))"))
                                        .font(.tako(.caption2)).foregroundStyle(p.secondary.opacity(0.85))
                                }
                            }
                            Spacer()
                            if let lvl = catalog.doseLevel(s, dose: ing.dose, unit: ing.doseUnit, route: ing.route) {
                                Text(T(lvl.key)).font(.tako(.caption2, weight: .bold)).foregroundStyle(lvl.color)
                            }
                            Menu {
                                Button { add.edit(ing) } label: { Label(T("common.edit"), systemImage: "pencil") }
                                Button(role: .destructive) { pendingDelete = ing } label: { Label(T("common.delete"), systemImage: "trash") }
                            } label: {
                                Image(systemName: "ellipsis.circle.fill").font(.title3).foregroundStyle(p.secondary)
                                    .frame(width: 36, height: 36).contentShape(Rectangle())
                            }
                        }
                        .contentShape(Rectangle())
                        .onTapGesture { add.edit(ing) }
                        .contextMenu {
                            // 51.4 : appui prolongé (3D Touch) : aperçu de la courbe + actions.
                            if let s {
                                Button { router.open(.substance(s.slug)) } label: { Label(TL("Voir la fiche", "View card"), systemImage: "doc.text.magnifyingglass") }
                            }
                            Button {
                                var copy = ing; copy.id = UUID().uuidString; copy.ingestionTime = Date()
                                _ = journal.add(copy, to: exp.id); Haptics.success()
                            } label: { Label(TL("Dupliquer maintenant", "Duplicate now"), systemImage: "plus.square.on.square") }
                            Button {
                                add.requestAdd(substance: s, name: ing.substanceName, dose: ing.dose, unit: ing.doseUnit, route: ing.route, experienceId: exp.id)
                            } label: { Label(TL("Redoser…", "Redose…"), systemImage: "arrow.clockwise") }
                            Button { add.edit(ing) } label: { Label(T("common.edit"), systemImage: "pencil") }
                            Button {
                                UIPasteboard.general.string = "\(ing.substanceName) · \(ing.dose.map { fmtNumber($0) + " " + ing.doseUnit } ?? "–") · \(Route.label(Route.normalize(ing.route))) · \(L10n.shared.dateTimeString(ing.ingestionTime))"
                            } label: { Label(TL("Copier", "Copy"), systemImage: "doc.on.doc") }
                            Divider()
                            Button(role: .destructive) { pendingDelete = ing } label: { Label(T("common.delete"), systemImage: "trash") }
                        } preview: {
                            IngestionPreview(ingestion: ing, substance: s, color: prefs.color(for: ing, substance: s, fallback: p.accent),
                                             emoji: prefs.emoji(for: s, name: ing.substanceName))
                                .environment(\.palette, p)
                        }
                    }
                    // Lot 03 : cumul par substance.
                    let totals = SessionSummary.totals(exp, catalog: catalog)
                    if sortedIngs.count > 1 {
                        Divider().opacity(0.4)
                        Text(TL("Cumul enregistré", "Recorded total")).font(.tako(.footnote, weight: .bold)).foregroundStyle(p.secondary)
                        ForEach(totals) { t in
                            HStack {
                                Text("\(prefs.emoji(for: t.substance, name: t.name)) \(prefs.displayName(t.name, substance: t.substance))")
                                    .font(.tako(.footnote, weight: .semibold))
                                Spacer()
                                Text(SessionSummary.totalText(t)).font(.tako(.footnote)).monospacedDigit()
                            }
                        }
                        Text(TL("Somme des doses saisies, pas une quantité présente dans le corps.", "Sum of the doses you entered, not an amount present in your body."))
                            .font(.tako(.caption2)).foregroundStyle(p.secondary)
                    }
                }
                .padding(14).glassCard()

                // Lot 03 : contexte de la session (date, lieu, estomac). 51.3 : sous l’historique des prises.
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 8) {
                        Image(systemName: "calendar").foregroundStyle(p.accent)
                        DatePicker(TL("Date", "Date"), selection: Binding(get: { exp.experienceDate }, set: { v in save { $0.experienceDate = v } }))
                    }
                    HStack(spacing: 8) {
                        Image(systemName: "mappin.and.ellipse").foregroundStyle(p.accent)
                        TextField(TL("Lieu (facultatif)", "Place (optional)"), text: Binding(get: { exp.location }, set: { v in save { $0.location = v } }))
                    }
                    HStack(spacing: 8) {
                        Image(systemName: "fork.knife").foregroundStyle(p.accent)
                        Picker(TL("Estomac", "Stomach"), selection: Binding(get: { exp.stomach ?? "" }, set: { v in save { $0.stomach = v.isEmpty ? nil : v } })) {
                            Text(TL("Non précisé", "Not set")).tag("")
                            Text(TL("Ventre vide", "Empty stomach")).tag("empty")
                            Text(TL("Ventre plein", "Full stomach")).tag("full")
                        }
                        .pickerStyle(.segmented)
                    }
                    Text(TL("Le ventre plein peut retarder et étaler la montée des prises orales. Les courbes de TakoLogs n’en tiennent pas compte : ce sont des estimations générales, pas une mesure de ce qui se passe dans ton corps.",
                            "A full stomach can delay and spread out the onset of oral doses. TakoLogs curves don’t account for it: they are general estimates, not a measure of what happens in your body."))
                        .font(.tako(.caption2)).foregroundStyle(p.secondary)
                }
                .padding(14).glassCard()

                // Ressenti + Shulgin
                VStack(alignment: .leading, spacing: 10) {
                    Text(T("logs.feeling")).font(.tako(.headline))
                    HStack {
                        ForEach(1...5, id: \.self) { i in
                            Button { save { $0.feeling = ($0.feeling == i ? nil : i) } } label: {
                                Image(systemName: (exp.feeling ?? 0) >= i ? "star.fill" : "star").font(.tako(.title2)).foregroundStyle(p.warn)
                            }.buttonStyle(.plain)
                        }
                    }
                    Divider()
                    Text(T("shulgin.label")).font(.tako(.headline))
                    Text(T("shulgin.hint")).font(.tako(.caption)).foregroundStyle(p.secondary)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(Self.shulgin, id: \.0) { s in
                                TakoChip(text: s.1, selected: exp.shulgin == s.0) {
                                    save { e in
                                        e.shulgin = s.0
                                        e.shulginLog.append(ShulginPoint(time: Date(), level: s.0))
                                    }
                                }
                            }
                        }
                    }
                    if exp.shulginLog.count > 1 {
                        let order = Self.shulgin.map(\.0)
                        Chart(exp.shulginLog) { pt in
                            LineMark(x: .value("t", pt.time), y: .value("l", order.firstIndex(of: pt.level) ?? 0))
                                .interpolationMethod(.stepEnd).foregroundStyle(p.accent)
                            PointMark(x: .value("t", pt.time), y: .value("l", order.firstIndex(of: pt.level) ?? 0)).foregroundStyle(p.accent)
                        }
                        .chartYScale(domain: 0...5).chartYAxis(.hidden).frame(height: 90)
                    }
                }
                .padding(14).glassCard()

                SessionMusicSection(experience: exp) { tracks in
                    save { $0.tracks = tracks.map(\.json) }
                }

                // Fréquence cardiaque
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("♥ BPM").font(.tako(.headline))
                        Spacer()
                        if HealthService.shared.isAvailable {
                            Button {
                                Task {
                                    if !profile.healthEnabled { profile.healthEnabled = await HealthService.shared.requestAccess() }
                                    let start = exp.sortedIngestions.first?.ingestionTime ?? exp.experienceDate
                                    let end = curve(exp)?.end ?? start.addingTimeInterval(8 * 3600)
                                    let pts = await HealthService.shared.heartRate(from: start.addingTimeInterval(-1800), to: min(end, Date()))
                                    if !pts.isEmpty { save { $0.heartRate = pts } }
                                }
                            } label: { Label(TL("Importer de Santé", "Import from Health"), systemImage: "heart.text.square") }
                            .buttonStyle(.glass)
                        }
                    }
                    if exp.heartRate.isEmpty { Text(T("home.liveBpmNone")).font(.tako(.caption)).foregroundStyle(p.secondary) }
                    else {
                        Chart(exp.heartRate) { h in
                            LineMark(x: .value("t", h.time), y: .value("bpm", h.bpm)).foregroundStyle(p.danger)
                        }
                        .chartYScale(domain: .automatic(includesZero: false)).frame(height: 100)
                    }
                    HStack {
                        TextField("BPM", text: $bpmText).keyboardType(.numberPad).takoField()
                        Button(T("common.add")) {
                            if let n = Int(bpmText), n > 20, n < 250 {
                                save { $0.heartRate.append(HeartPoint(time: Date(), bpm: n)) }
                                if profile.healthEnabled { HealthService.shared.save(bpm: n) }
                                bpmText = ""
                            }
                        }.buttonStyle(.glass)
                    }
                }
                .padding(14).glassCard()

                // Notes horodatées
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text(T("nav.notes")).font(.tako(.headline))
                        Spacer()
                        Button { newRichNote = TimedNote(time: Date(), text: "") } label: { Label(TL("Note", "Note"), systemImage: "square.and.pencil") }
                            .buttonStyle(.glass)
                        Button { checkingIn = true } label: { Label(TL("Faire un point", "Check in"), systemImage: "heart.text.square") }
                            .buttonStyle(.glass)
                    }
                    ForEach(exp.timedNotes.sorted { $0.time < $1.time }) { n in
                        HStack(alignment: .top) {
                            Text(L10n.shared.timeString(n.time)).font(.tako(.caption, weight: .bold)).foregroundStyle(p.accent).frame(width: 46, alignment: .leading)
                            RichNoteCard(note: n)
                            Spacer()
                            Button { deleteNote(n) } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(p.secondary) }
                                .buttonStyle(.plain)
                        }
                        .contentShape(Rectangle())
                        .onTapGesture { editingNote = n }
                        .contextMenu {
                            Button { editingNote = n } label: { Label(T("common.edit"), systemImage: "pencil") }
                            Button(role: .destructive) { deleteNote(n) } label: { Label(T("common.delete"), systemImage: "trash") }
                        }
                    }
                    HStack {
                        TextField(T("add.notesPh"), text: $newNote, axis: .vertical).takoField()
                        Button(T("common.add")) {
                            let t = newNote.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !t.isEmpty || !newAttachments.isEmpty else { return }
                            var note = TimedNote(id: UUID().uuidString, time: newNoteTime, text: t)
                            note.attachments = newAttachments
                            save { $0.timedNotes.append(note) }
                            newNote = ""
                            newNoteTime = Date()
                            newAttachments = []
                        }.buttonStyle(.glass)
                    }
                    // Lot 04 : photo, note vocale, fichier.
                    AttachmentPicker(attachments: $newAttachments)
                    // Lot 04 : heure exacte de la note.
                    DatePicker(TL("Heure de la note", "Note time"), selection: $newNoteTime, displayedComponents: [.date, .hourAndMinute])
                        .font(.tako(.footnote))
                    Divider()
                    TextField(T("add.notes"), text: Binding(get: { exp.notes }, set: { v in save { $0.notes = v } }), axis: .vertical)
                        .lineLimit(3...12)
                        .padding(10).background(.thinMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .padding(14).glassCard()

                // Lot 09 : compte rendu structuré.
                Button { writingReport = true } label: {
                    Label(exp.report.isEmpty ? TL("Écrire un compte rendu", "Write a report") : TL("Compte rendu (\(exp.report.count) sections)", "Report (\(exp.report.count) sections)"),
                          systemImage: "doc.text").frame(maxWidth: .infinity)
                }
                .buttonStyle(.glass)

                Button(role: .destructive) { confirmDelete = true } label: {
                    Label(T("common.delete"), systemImage: "trash").frame(maxWidth: .infinity)
                }
                .buttonStyle(.glass)
            }
            .padding(16)
            .padding(.bottom, 90)
        }
    }
}


/// Lot 04 : modifier le texte et l'heure d'une note de session.
struct NoteEditSheet: View {
    @State var note: TimedNote
    var onSave: (TimedNote) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                TextField(T("add.notesPh"), text: $note.text, axis: .vertical).lineLimit(3...12)
                DatePicker(TL("Heure", "Time"), selection: $note.time, displayedComponents: [.date, .hourAndMinute])
                AttachmentPicker(attachments: $note.attachments)
            }
            .scrollContentBackground(.hidden)
            .takoScreen()
            .navigationTitle(TL("Modifier la note", "Edit note"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(T("common.cancel")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(T("common.save")) { onSave(note); dismiss() }
                        .disabled(note.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && note.attachments.isEmpty)
                }
            }
        }
    }
}
