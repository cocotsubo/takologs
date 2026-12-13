import SwiftUI
import UniformTypeIdentifiers

/// Courbe de session qui « danse » sur la musique en cours (si elle appartient à cette session).
struct DancingCurveView: View {
    let points: [Double]
    let nowFraction: Double
    let accent: Color
    var showNow: Bool = true
    var experienceId: String?
    @ObservedObject private var music = MusicEngine.shared

    var body: some View {
        let active = music.isPlaying && (experienceId == nil || music.experienceId == experienceId)
        if active {
            TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { ctx in
                let t = ctx.date.timeIntervalSinceReferenceDate
                ZStack(alignment: .bottom) {
                    HStack(alignment: .bottom, spacing: 3) {
                        ForEach(Array(music.levels.enumerated()), id: \.offset) { _, l in
                            Capsule().fill(accent.opacity(0.16)).frame(height: max(2, 60 * l))
                        }
                    }
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    SessionCurveView(points: CurveDance.apply(points, levels: music.levels, phase: t * 5, strength: 0.42),
                                     nowFraction: nowFraction, accent: accent, showNow: showNow)
                }
            }
        } else {
            SessionCurveView(points: points, nowFraction: nowFraction, accent: accent, showNow: showNow)
        }
    }
}

/// Section « Musique » d'une session.
struct SessionMusicSection: View {
    let experience: Experience
    var onChange: ([SessionTrack]) -> Void
    @ObservedObject private var music = MusicEngine.shared
    @Environment(\.palette) private var p
    @Environment(\.openURL) private var openURL
    @State private var adding = false

    var body: some View {
        let tracks = experience.sessionTracks
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label(T("music.label"), systemImage: "music.note").font(.tako(.headline))
                Spacer()
                Button { adding = true } label: { Label(T("music.add"), systemImage: "plus") }.buttonStyle(.glass)
            }
            if tracks.isEmpty {
                Text(TL("Ajoute un morceau : la courbe dansera dessus pendant la lecture, ici et dans la Dynamic Island.",
                        "Add a track: the curve will dance to it while playing, here and in the Dynamic Island."))
                    .font(.tako(.footnote)).foregroundStyle(p.secondary)
            }
            ForEach(tracks) { t in
                let playing = music.current?.id == t.id
                HStack(spacing: 12) {
                    AsyncImage(url: t.artwork.flatMap(URL.init(string:))) { ph in
                        if let i = ph.image { i.resizable().scaledToFill() } else {
                            Image(systemName: t.provider == "file" ? "waveform" : "music.note").foregroundStyle(p.accent)
                                .frame(maxWidth: .infinity, maxHeight: .infinity).background(p.accent.opacity(0.15))
                        }
                    }
                    .frame(width: 46, height: 46)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(t.title).font(.tako(.subheadline, weight: .bold)).lineLimit(1)
                        Text(t.subtitle).font(.tako(.caption)).foregroundStyle(p.secondary).lineLimit(1)
                    }
                    Spacer()
                    Button {
                        Task {
                            if playing { await music.toggle() } else { await music.play(t, queue: tracks, experienceId: experience.id) }
                        }
                    } label: {
                        Image(systemName: playing && music.isPlaying ? "pause.fill" : "play.fill")
                            .frame(width: 36, height: 36)
                    }
                    .buttonStyle(.glassProminent)
                }
                .contextMenu {
                    if let u = URL(string: t.url), !t.url.isEmpty {
                        Button { openURL(u) } label: { Label(T("music.openApple"), systemImage: "arrow.up.right.square") }
                    }
                    Button(role: .destructive) {
                        if playing { music.stop() }
                        onChange(tracks.filter { $0.id != t.id })
                    } label: { Label(T("common.delete"), systemImage: "trash") }
                }
            }
            if music.experienceId == experience.id, music.current != nil {
                HStack {
                    Button { music.stop() } label: { Label(TL("Arrêter", "Stop"), systemImage: "stop.fill") }.buttonStyle(.glass)
                    Spacer()
                    if music.current?.canMeter == false {
                        Text(TL("Rythme simulé (flux protégé)", "Simulated beat (protected stream)")).font(.tako(.caption2)).foregroundStyle(p.secondary)
                    }
                }
            }
            if let e = music.lastError { Text(e).font(.tako(.caption)).foregroundStyle(p.danger) }
        }
        .padding(14).glassCard()
        .sheet(isPresented: $adding) {
            MusicSearchSheet { t in onChange(tracks + [t]) }
                .presentationDetents([.large])
        }
    }
}

/// Recherche Apple Music (extraits 30 s), lien YouTube/Spotify/Apple Music, ou fichier audio.
struct MusicSearchSheet: View {
    var onPick: (SessionTrack) -> Void
    @ObservedObject private var music = MusicEngine.shared
    @Environment(\.dismiss) private var dismiss
    @Environment(\.palette) private var p
    @State private var q = ""
    @State private var results: [SessionTrack] = []
    @State private var loading = false
    @State private var importing = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Image(systemName: "magnifyingglass").foregroundStyle(p.secondary)
                        TextField(T("music.ph"), text: $q).textInputAutocapitalization(.never).autocorrectionDisabled()
                            .onSubmit { Task { await run() } }
                    }
                    .padding(12).glassCard(radius: 20)
                    Text(T("music.hint")).font(.tako(.caption)).foregroundStyle(p.secondary)

                    if let link = MusicEngine.track(fromLink: q) {
                        Button { onPick(link); dismiss() } label: {
                            Label(TL("Ajouter ce lien \(link.title)", "Add this \(link.title) link"), systemImage: "link").frame(maxWidth: .infinity)
                        }.buttonStyle(.glassProminent)
                    }
                    Button { importing = true } label: {
                        Label(TL("Importer un fichier audio (la courbe suit le vrai son)", "Import an audio file (the curve follows the real sound)"),
                              systemImage: "folder").frame(maxWidth: .infinity)
                    }.buttonStyle(.glass)
                    Toggle(TL("Lire les titres en entier avec Apple Music (abonnement requis)", "Play full songs with Apple Music (subscription required)"),
                           isOn: $music.fullSongs).font(.tako(.footnote))

                    if loading { ProgressView().frame(maxWidth: .infinity) }
                    ForEach(results) { t in
                        Button { onPick(t); dismiss() } label: {
                            HStack(spacing: 12) {
                                AsyncImage(url: t.artwork.flatMap(URL.init(string:))) { ph in
                                    if let i = ph.image { i.resizable().scaledToFill() } else { Image(systemName: "music.note").resizable().scaledToFit().padding(12) }
                                }
                                .frame(width: 48, height: 48).clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(t.title).font(.tako(.subheadline, weight: .bold)).lineLimit(1)
                                    Text(t.artist).font(.tako(.caption)).foregroundStyle(p.secondary).lineLimit(1)
                                }
                                Spacer()
                                Image(systemName: "plus.circle.fill").foregroundStyle(p.accent)
                            }
                            .padding(10).glassCard(radius: 18, interactive: true)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(16)
            }
            .takoScreen()
            .navigationTitle(T("music.label"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(T("common.close")) { dismiss() } } }
            .task(id: q) {
                try? await Task.sleep(for: .milliseconds(350))
                await run()
            }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.audio]) { r in
                if case .success(let url) = r, let t = MusicEngine.importFile(url) { onPick(t); dismiss() }
            }
        }
    }

    private func run() async {
        guard MusicEngine.track(fromLink: q) == nil, q.trimmingCharacters(in: .whitespaces).count >= 2 else { results = []; return }
        loading = true
        results = await MusicEngine.search(q)
        loading = false
    }
}
