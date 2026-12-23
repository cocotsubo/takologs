import AVFoundation
import PhotosUI
import SwiftUI
import UIKit

// MARK: - 60.0 : session partagée dans une discussion

/// Résumé d'une session envoyé dans TakoApp (chiffré de bout en bout comme un message).
struct SharedSessionCard: Codable, Hashable {
    struct Item: Codable, Hashable {
        var name: String
        var dose: Double?
        var unit: String
        var route: String
        var time: Date
        var end: Date?
    }
    var v = 1
    var title: String
    var start: Date
    var end: Date?
    var items: [Item]
    var location: String = ""
    var feeling: Int?
    /// Code de la session partagée en direct, quand la session l'est aussi.
    var code: String?

    static func decode(_ s: String) -> SharedSessionCard? {
        guard let d = s.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(SharedSessionCard.self, from: d)
    }

    @MainActor
    static func from(_ e: Experience, includeDoses: Bool) -> SharedSessionCard {
        let ings = e.sortedIngestions
        let items = ings.map { Item(name: $0.substanceName, dose: includeDoses ? $0.dose : nil, unit: $0.doseUnit,
                                    route: $0.route, time: $0.ingestionTime, end: $0.endTime) }
        return SharedSessionCard(title: e.title.isEmpty ? TL("Session", "Session") : e.title,
                                 start: ings.first?.ingestionTime ?? e.experienceDate,
                                 end: ings.last.map { $0.endTime ?? $0.ingestionTime },
                                 items: items, location: e.location, feeling: e.feeling,
                                 code: CommunityStore.shared.link(experience: e.id)?.code)
    }

    var substances: [String] {
        var seen = Set<String>(); var out: [String] = []
        for i in items where !seen.contains(i.name.lowercased()) { seen.insert(i.name.lowercased()); out.append(i.name) }
        return out
    }

    static func doseText(_ i: Item) -> String {
        guard let d = i.dose else { return "" }
        let n = d == d.rounded() ? String(Int(d)) : String(format: "%.1f", d)
        return "\(n) \(i.unit)"
    }
}

/// Carte de session dans une bulle (et dans l'aperçu avant envoi).
struct SessionCardView: View {
    var card: SharedSessionCard
    var ink: Color
    var compact = false
    @Environment(\.palette) private var p

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "waveform.path.ecg.rectangle.fill").font(.system(size: 22)).foregroundStyle(ink)
                VStack(alignment: .leading, spacing: 1) {
                    Text(card.title).font(.tako(.subheadline, weight: .bold)).foregroundStyle(ink).lineLimit(2)
                    Text(dateLine).font(.tako(.caption2)).foregroundStyle(ink.opacity(0.72))
                }
            }
            let shown = Array(card.items.prefix(compact ? 3 : 5))
            VStack(alignment: .leading, spacing: 4) {
                ForEach(Array(shown.enumerated()), id: \.offset) { _, i in
                    HStack(spacing: 6) {
                        Text(L10n.shared.timeString(i.time)).font(.system(size: 11, weight: .semibold).monospacedDigit()).foregroundStyle(ink.opacity(0.7))
                        Text(i.name).font(.tako(.caption, weight: .bold)).foregroundStyle(ink).lineLimit(1)
                        let d = SharedSessionCard.doseText(i)
                        if !d.isEmpty { Text(d).font(.tako(.caption2)).foregroundStyle(ink.opacity(0.75)) }
                        if let e = i.end { Text("→ " + L10n.shared.timeString(e)).font(.tako(.caption2)).foregroundStyle(ink.opacity(0.6)) }
                    }
                }
                if card.items.count > shown.count {
                    Text(TL("+ \(card.items.count - shown.count) autre(s) prise(s)", "+ \(card.items.count - shown.count) more"))
                        .font(.tako(.caption2, weight: .bold)).foregroundStyle(ink.opacity(0.7))
                }
                if card.items.isEmpty {
                    Text(TL("Aucune prise pour l'instant", "No doses yet")).font(.tako(.caption2)).foregroundStyle(ink.opacity(0.7))
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(ink.opacity(0.09)))
            if card.code != nil {
                Label(TL("Session partagée en direct", "Live shared session"), systemImage: "dot.radiowaves.left.and.right")
                    .font(.tako(.caption2, weight: .bold)).foregroundStyle(ink.opacity(0.85))
            }
        }
        .frame(width: compact ? nil : 236, alignment: .leading)
    }

    private var dateLine: String {
        var s = L10n.shared.longDate(card.start) + " · " + L10n.shared.timeString(card.start)
        if let e = card.end, e > card.start { s += " → " + L10n.shared.timeString(e) }
        if !card.location.isEmpty { s += " · " + card.location }
        return s
    }
}

/// Détail d'une session reçue.
struct SessionCardSheet: View {
    var card: SharedSessionCard
    var from: String
    @EnvironmentObject private var router: Router
    @Environment(\.dismiss) private var dismiss
    @Environment(\.palette) private var p

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(card.title).font(.tako(.title2, weight: .bold))
                        Text(TL("Partagée par ", "Shared by ") + from).font(.tako(.caption)).foregroundStyle(p.secondary)
                    }
                    if let code = card.code {
                        Button { dismiss(); router.open(.sharedSession(code)) } label: {
                            Label(TL("Suivre la session en direct", "Follow the live session"), systemImage: "dot.radiowaves.left.and.right").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.glassProminent).tint(p.accent)
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(Array(card.items.enumerated()), id: \.offset) { _, i in
                            HStack(alignment: .firstTextBaseline, spacing: 10) {
                                Text(L10n.shared.timeString(i.time)).font(.tako(.footnote, weight: .bold).monospacedDigit()).foregroundStyle(p.accent).frame(width: 52, alignment: .leading)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(i.name).font(.tako(.subheadline, weight: .bold))
                                    let d = SharedSessionCard.doseText(i)
                                    Text([d, Route.label(i.route), i.end.map { TL("jusqu'à ", "until ") + L10n.shared.timeString($0) } ?? ""].filter { !$0.isEmpty }.joined(separator: " · "))
                                        .font(.tako(.caption)).foregroundStyle(p.secondary)
                                }
                                Spacer()
                            }
                        }
                    }
                    .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 18)
                    Text(TL("Ce résumé a été envoyé chiffré de bout en bout. Il reste sur ton iPhone, dans la discussion.",
                            "This summary was sent end-to-end encrypted. It stays on your iPhone, in the chat."))
                        .font(.tako(.caption)).foregroundStyle(p.secondary)
                }
                .padding(20)
            }
            .takoScreen()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(TL("OK", "OK")) { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }
}

// MARK: - Suggestions de contacts

enum ContactSuggestions {
    /// Contacts classés : épinglés, puis discussions récentes et fréquentes, puis sessions déjà échangées.
    @MainActor
    static func ranked(_ friends: [SocialPerson]) -> [SocialPerson] {
        let now = Date()
        let pinned = Set(ContactShortcuts.pinned)
        func score(_ p: SocialPerson) -> Double {
            let msgs = ChatStore.shared.threads[p.id] ?? []
            let recent = msgs.filter { now.timeIntervalSince($0.date) < 30 * 86400 }.count
            let sessions = msgs.filter(\.isSession).count
            let days = msgs.last.map { now.timeIntervalSince($0.date) / 86400 } ?? 365
            return (pinned.contains(p.id) ? 100 : 0) + min(40, Double(recent)) + Double(sessions) * 6 + max(0, 30 - days * 2)
        }
        return friends.sorted { a, b in
            let sa = score(a), sb = score(b)
            return sa == sb ? a.display < b.display : sa > sb
        }
    }
}

/// Choix des destinataires d'une session (depuis la session elle-même).
struct TakoAppSendSessionSheet: View {
    let experienceId: String
    @EnvironmentObject private var journal: JournalStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.palette) private var p
    @ObservedObject private var social = SocialStore.shared
    @ObservedObject private var community = CommunityStore.shared
    @State private var selected: Set<String> = []
    @State private var query = ""
    @State private var includeDoses = !AppSettings.shared.v.discreetDoses
    @State private var sending = false
    @State private var done = false

    private var ranked: [SocialPerson] { ContactSuggestions.ranked(social.contacts.friends) }
    private var filtered: [SocialPerson] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        return q.isEmpty ? ranked : ranked.filter { $0.display.lowercased().contains(q) || $0.name.lowercased().contains(q) }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let e = journal.experience(id: experienceId) {
                        SessionCardView(card: SharedSessionCard.from(e, includeDoses: includeDoses), ink: p.foreground, compact: true)
                            .padding(14).glassCard(radius: 18)
                    }
                    Toggle(TL("Inclure les doses", "Include doses"), isOn: $includeDoses).tint(p.accent)
                        .font(.tako(.subheadline, weight: .semibold))
                    if !community.isSignedIn {
                        empty(TL("Connecte-toi à ton compte TakoLogs pour envoyer ta session dans TakoApp.", "Sign in to your TakoLogs account to send your session in TakoApp."))
                    } else if social.contacts.friends.isEmpty {
                        empty(TL("Ajoute des contacts dans TakoApp pour leur envoyer tes sessions.", "Add contacts in TakoApp to send them your sessions."))
                    } else {
                        Text(TL("Suggestions", "Suggestions")).font(.tako(.headline)).foregroundStyle(p.accent)
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 14) {
                                ForEach(ranked.prefix(6)) { person in
                                    Button { toggle(person.id) } label: {
                                        VStack(spacing: 6) {
                                            ZStack(alignment: .bottomTrailing) {
                                                ContactAvatar(person: person, size: 56)
                                                if selected.contains(person.id) {
                                                    Image(systemName: "checkmark.circle.fill").font(.system(size: 20)).foregroundStyle(.white, p.accent)
                                                        .background(Circle().fill(p.background).padding(2))
                                                }
                                            }
                                            Text(person.display).font(.tako(.caption2, weight: .semibold)).lineLimit(1).frame(width: 66)
                                        }
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.vertical, 2)
                        }
                        TextField(TL("Rechercher un contact", "Search contacts"), text: $query)
                            .padding(.horizontal, 14).padding(.vertical, 10).glassCard(radius: 14)
                        VStack(spacing: 0) {
                            ForEach(filtered) { person in
                                Button { toggle(person.id) } label: {
                                    HStack(spacing: 12) {
                                        ContactAvatar(person: person, size: 38)
                                        Text(person.display).font(.tako(.subheadline, weight: .semibold)).foregroundStyle(p.foreground)
                                        Spacer()
                                        Image(systemName: selected.contains(person.id) ? "checkmark.circle.fill" : "circle")
                                            .font(.system(size: 22)).foregroundStyle(selected.contains(person.id) ? p.accent : p.secondary)
                                    }
                                    .padding(.vertical, 8).contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 14).glassCard(radius: 18)
                    }
                    Text(TL("Le résumé part chiffré de bout en bout : seuls tes destinataires peuvent le lire.",
                            "The summary is end-to-end encrypted: only your recipients can read it."))
                        .font(.tako(.caption)).foregroundStyle(p.secondary)
                }
                .padding(20)
            }
            .takoScreen()
            .navigationTitle(TL("Envoyer sur TakoApp", "Send on TakoApp"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(T("common.cancel")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    if sending { ProgressView() } else {
                        Button(selected.isEmpty ? TL("Envoyer", "Send") : TL("Envoyer (\(selected.count))", "Send (\(selected.count))")) { send() }
                            .disabled(selected.isEmpty)
                    }
                }
            }
            .task { await social.refresh() }
            .overlay {
                if done {
                    Label(TL("Envoyée", "Sent"), systemImage: "checkmark.circle.fill")
                        .font(.tako(.headline)).padding(.horizontal, 20).padding(.vertical, 12).glassCard(radius: 22)
                        .transition(.scale.combined(with: .opacity))
                }
            }
        }
    }

    private func empty(_ text: String) -> some View {
        Text(text).font(.tako(.subheadline)).foregroundStyle(p.secondary).padding(16).frame(maxWidth: .infinity).glassCard(radius: 18)
    }

    private func toggle(_ id: String) {
        if selected.contains(id) { selected.remove(id) } else { selected.insert(id) }
        Haptics.tap()
    }

    private func send() {
        guard let e = journal.experience(id: experienceId) else { return }
        let card = SharedSessionCard.from(e, includeDoses: includeDoses)
        sending = true
        Task {
            for id in selected { await ChatStore.shared.send(session: card, to: id) }
            sending = false
            if ChatStore.shared.lastError == nil {
                Haptics.success()
                withAnimation { done = true }
                try? await Task.sleep(for: .seconds(0.9))
                dismiss()
            }
        }
    }
}

/// Choix d'une session du journal à envoyer (depuis la discussion).
struct SessionPickerSheet: View {
    let peer: String
    @EnvironmentObject private var journal: JournalStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.palette) private var p
    @State private var includeDoses = !AppSettings.shared.v.discreetDoses

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Toggle(TL("Inclure les doses", "Include doses"), isOn: $includeDoses).tint(p.accent)
                }
                Section(TL("Sessions récentes", "Recent sessions")) {
                    ForEach(journal.experiences.sorted { $0.experienceDate > $1.experienceDate }.prefix(40)) { e in
                        Button {
                            let card = SharedSessionCard.from(e, includeDoses: includeDoses)
                            dismiss()
                            Task { await ChatStore.shared.send(session: card, to: peer) }
                        } label: {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(e.title.isEmpty ? TL("Session", "Session") : e.title).font(.tako(.subheadline, weight: .bold)).foregroundStyle(p.foreground)
                                Text(L10n.shared.longDate(e.experienceDate) + " · " + SharedSessionCard.from(e, includeDoses: false).substances.prefix(4).joined(separator: ", "))
                                    .font(.tako(.caption)).foregroundStyle(p.secondary).lineLimit(1)
                            }
                        }
                        .listRowBackground(Color.clear)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .takoScreen()
            .navigationTitle(TL("Partager une session", "Share a session"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(T("common.cancel")) { dismiss() } } }
        }
    }
}

// MARK: - Messages vocaux

@MainActor
final class ChatVoiceRecorder: NSObject, ObservableObject, AVAudioRecorderDelegate {
    @Published private(set) var recording = false
    @Published private(set) var elapsed: TimeInterval = 0
    @Published private(set) var levels: [CGFloat] = []
    /// Fin automatique à la durée maximale : la vue envoie alors l'enregistrement.
    @Published var reachedLimit = false
    static let maxDuration: TimeInterval = 120
    private var recorder: AVAudioRecorder?
    private var timer: Timer?
    private var url: URL?

    func start() async -> Bool {
        guard await AVAudioApplication.requestRecordPermission() else { return false }
        VoicePlayer.shared.stop()
        let s = AVAudioSession.sharedInstance()
        do {
            try s.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetoothA2DP])
            try s.setActive(true)
        } catch { return false }
        let u = FileManager.default.temporaryDirectory.appendingPathComponent("vocal-\(UUID().uuidString).m4a")
        let settings: [String: Any] = [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 22050, AVNumberOfChannelsKey: 1,
                                       AVEncoderBitRateKey: 32000, AVEncoderAudioQualityKey: AVAudioQuality.medium.rawValue]
        guard let r = try? AVAudioRecorder(url: u, settings: settings) else { return false }
        r.isMeteringEnabled = true
        r.delegate = self
        guard r.record(forDuration: Self.maxDuration) else { return false }
        recorder = r; url = u; recording = true; elapsed = 0; levels = []; reachedLimit = false
        timer = Timer.scheduledTimer(withTimeInterval: 0.08, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        Haptics.tap()
        return true
    }

    private func tick() {
        guard let r = recorder, r.isRecording else { return }
        r.updateMeters()
        elapsed = r.currentTime
        let db = r.averagePower(forChannel: 0)
        levels.append(CGFloat(max(0.06, min(1, (db + 52) / 52))))
        if levels.count > 48 { levels.removeFirst(levels.count - 48) }
    }

    /// Arrête et rend le fichier et sa durée (nil si moins d'une seconde).
    func stop() -> (url: URL, seconds: Int)? {
        let d = recorder?.isRecording == true ? (recorder?.currentTime ?? elapsed) : elapsed
        recorder?.stop()
        cleanup()
        guard let url else { return nil }
        guard d >= 0.8 else { try? FileManager.default.removeItem(at: url); return nil }
        return (url, Int(d.rounded()))
    }

    func cancel() {
        recorder?.stop(); recorder?.deleteRecording()
        cleanup()
        Haptics.warning()
    }

    private func cleanup() {
        timer?.invalidate(); timer = nil; recorder = nil; recording = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    nonisolated func audioRecorderDidFinishRecording(_ recorder: AVAudioRecorder, successfully flag: Bool) {
        Task { @MainActor in if self.recording { self.reachedLimit = true } }
    }
}

@MainActor
final class VoicePlayer: NSObject, ObservableObject, AVAudioPlayerDelegate {
    static let shared = VoicePlayer()
    @Published private(set) var current: URL?
    @Published private(set) var progress: Double = 0
    @Published private(set) var playing = false
    @Published private(set) var rate: Float = 1
    private var player: AVAudioPlayer?
    private var timer: Timer?

    func toggle(_ url: URL) {
        if current == url, let p = player {
            if p.isPlaying { p.pause(); playing = false } else { p.play(); playing = true }
            return
        }
        stop()
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio)
        try? AVAudioSession.sharedInstance().setActive(true)
        guard let p = try? AVAudioPlayer(contentsOf: url) else { return }
        p.enableRate = true; p.rate = rate; p.delegate = self
        p.play()
        player = p; current = url; playing = true; progress = 0
        timer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
    }

    func seek(_ f: Double, in url: URL) {
        if current != url { toggle(url) }
        guard let p = player else { return }
        p.currentTime = p.duration * min(1, max(0, f)); progress = f
    }

    func cycleRate() {
        rate = rate == 1 ? 1.5 : (rate == 1.5 ? 2 : 1)
        player?.rate = rate
        Haptics.tap()
    }

    private func tick() {
        guard let p = player, p.duration > 0 else { return }
        progress = p.currentTime / p.duration
    }

    func stop() {
        player?.stop(); player = nil
        timer?.invalidate(); timer = nil
        playing = false; progress = 0; current = nil
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in
            self.stop()
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
    }
}

enum VoiceWaveform {
    /// Barres normalisées (0…1) d'un fichier audio, calculées hors du fil principal.
    static func bars(_ url: URL, count: Int = 30) -> [CGFloat] {
        let flat = Array(repeating: CGFloat(0.3), count: count)
        guard let f = try? AVAudioFile(forReading: url), f.length > 0,
              let buf = AVAudioPCMBuffer(pcmFormat: f.processingFormat, frameCapacity: AVAudioFrameCount(f.length)),
              (try? f.read(into: buf)) != nil, let ch = buf.floatChannelData?[0] else { return flat }
        let n = Int(buf.frameLength)
        guard n > count else { return flat }
        let step = n / count
        var out: [CGFloat] = []
        for b in 0..<count {
            var sum: Float = 0
            let s = b * step, e = min(n, s + step)
            var i = s
            while i < e { sum += ch[i] * ch[i]; i += 4 }
            out.append(CGFloat(sqrt(sum / Float(max(1, (e - s) / 4)))))
        }
        let mx = out.max() ?? 0
        return out.map { mx > 0 ? max(0.1, $0 / mx) : 0.2 }
    }
}

/// Contenu d'une bulle vocale : lecture, forme d'onde (touchable pour avancer), durée, vitesse.
struct VoiceBubbleContent: View {
    var url: URL
    var seconds: Int
    var ink: Color
    @ObservedObject private var player = VoicePlayer.shared
    @State private var bars: [CGFloat] = Array(repeating: 0.3, count: 30)

    var body: some View {
        let isCurrent = player.current == url
        let progress = isCurrent ? player.progress : 0
        HStack(spacing: 10) {
            Button { player.toggle(url) } label: {
                Image(systemName: isCurrent && player.playing ? "pause.fill" : "play.fill")
                    .font(.system(size: 17, weight: .bold)).foregroundStyle(ink)
                    .frame(width: 38, height: 38)
                    .background(Circle().fill(ink.opacity(0.14)))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isCurrent && player.playing ? TL("Pause", "Pause") : TL("Écouter", "Play"))
            VStack(alignment: .leading, spacing: 4) {
                GeometryReader { geo in
                    HStack(alignment: .center, spacing: 2) {
                        ForEach(Array(bars.enumerated()), id: \.offset) { i, h in
                            Capsule()
                                .fill(Double(i) / Double(bars.count) < progress ? ink : ink.opacity(0.35))
                                .frame(width: 3, height: max(3, h * 24))
                        }
                    }
                    .frame(maxHeight: .infinity)
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 0).onEnded { v in
                        player.seek(Double(v.location.x / max(1, geo.size.width)), in: url)
                    })
                }
                .frame(width: 150, height: 26)
                HStack {
                    Text(timeText(isCurrent ? Int(Double(seconds) * progress) : seconds))
                        .font(.system(size: 11, weight: .semibold).monospacedDigit()).foregroundStyle(ink.opacity(0.75))
                    Spacer()
                    if isCurrent {
                        Button { player.cycleRate() } label: {
                            Text(player.rate == 1 ? "1×" : player.rate == 1.5 ? "1,5×" : "2×")
                                .font(.system(size: 11, weight: .bold)).foregroundStyle(ink)
                                .padding(.horizontal, 6).padding(.vertical, 2)
                                .background(Capsule().fill(ink.opacity(0.15)))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .frame(width: 150)
            }
        }
        .task(id: url) {
            let u = url
            let b = await Task.detached(priority: .utility) { VoiceWaveform.bars(u) }.value
            withAnimation(.easeOut(duration: 0.2)) { bars = b }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(TL("Message vocal, ", "Voice message, ") + timeText(seconds))
    }

    private func timeText(_ s: Int) -> String { "\(s / 60):\(String(format: "%02d", s % 60))" }
}

/// Barre d'enregistrement qui remplace le champ de saisie pendant un vocal.
struct VoiceRecordingBar: View {
    @ObservedObject var recorder: ChatVoiceRecorder
    var onCancel: () -> Void
    var onSend: () -> Void
    @Environment(\.palette) private var p
    @State private var blink = false

    var body: some View {
        HStack(spacing: 10) {
            Button(action: onCancel) {
                Image(systemName: "trash").font(.system(size: 17, weight: .semibold)).foregroundStyle(.red)
                    .frame(width: 44, height: 44).contentShape(Circle())
            }
            .buttonStyle(.plain)
            .chatGlass(Circle(), interactive: true)
            .accessibilityLabel(TL("Annuler le vocal", "Cancel voice message"))
            HStack(spacing: 8) {
                Circle().fill(.red).frame(width: 9, height: 9).opacity(blink ? 0.25 : 1)
                    .animation(.easeInOut(duration: 0.6).repeatForever(), value: blink)
                Text("\(Int(recorder.elapsed) / 60):\(String(format: "%02d", Int(recorder.elapsed) % 60))")
                    .font(.system(size: 15, weight: .semibold).monospacedDigit()).foregroundStyle(p.foreground)
                HStack(alignment: .center, spacing: 2) {
                    ForEach(Array(recorder.levels.suffix(34).enumerated()), id: \.offset) { _, l in
                        Capsule().fill(p.accent).frame(width: 3, height: max(3, l * 26))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
                .clipped()
            }
            .padding(.horizontal, 14)
            .frame(height: 44)
            .chatGlass(RoundedRectangle(cornerRadius: 22, style: .continuous))
            Button(action: onSend) {
                Image(systemName: "paperplane.fill").font(.system(size: 16, weight: .semibold)).foregroundStyle(ChatInk.on(p.accent, dark: p.isDark))
                    .frame(width: 44, height: 44).contentShape(Circle())
            }
            .buttonStyle(.plain)
            .chatGlass(Circle(), tint: p.accent.opacity(0.9), interactive: true)
            .accessibilityLabel(TL("Envoyer le vocal", "Send voice message"))
        }
        .onAppear { blink = true }
    }
}

// MARK: - Fonds d'écran de discussion

@MainActor
final class ChatWallpapers: ObservableObject {
    static let shared = ChatWallpapers()
    struct Preset: Identifiable { let id: String; let fr: String; let en: String; let colors: [String] }

    /// Dégradés proposés (couleurs neutres, sans marque).
    static let gradients: [Preset] = [
        Preset(id: "aube", fr: "Aube", en: "Dawn", colors: ["#ff9a8b", "#ff6a88", "#ff99ac"]),
        Preset(id: "ocean", fr: "Océan", en: "Ocean", colors: ["#2E3192", "#1BFFFF"]),
        Preset(id: "nuit", fr: "Nuit", en: "Night", colors: ["#0f2027", "#203a43", "#2c5364"]),
        Preset(id: "menthe", fr: "Menthe", en: "Mint", colors: ["#d4fc79", "#96e6a1"]),
        Preset(id: "peche", fr: "Pêche", en: "Peach", colors: ["#ffecd2", "#fcb69f"]),
        Preset(id: "lavande", fr: "Lavande", en: "Lavender", colors: ["#e0c3fc", "#8ec5fc"]),
        Preset(id: "aurore", fr: "Aurore", en: "Aurora", colors: ["#43cea2", "#185a9d"]),
        Preset(id: "braise", fr: "Braise", en: "Ember", colors: ["#3a0f0f", "#f12711", "#f5af19"]),
        Preset(id: "encre", fr: "Encre", en: "Ink", colors: ["#141E30", "#243B55"]),
    ]
    static let solids = ["#F4EFE6", "#DCF8C6", "#CFE8FF", "#FFE3EC", "#1E1E1E", "#0B141A", "#2B2F77", "#3D2C1E"]
    static let patterns: [Preset] = [
        Preset(id: "motifs", fr: "Motifs du thème", en: "Theme doodles", colors: []),
        Preset(id: "tako", fr: "Pieuvres", en: "Octopuses", colors: []),
        Preset(id: "pois", fr: "Pois", en: "Dots", colors: []),
        Preset(id: "grille", fr: "Grille", en: "Grid", colors: []),
        Preset(id: "aucun", fr: "Fond du thème", en: "Theme background", colors: []),
    ]

    @Published private(set) var global: String
    @Published private(set) var perPeer: [String: String]
    @Published var dim: Double { didSet { UserDefaults.standard.set(dim, forKey: "takoapp-wall-dim") } }
    private var photos: [String: UIImage] = [:]

    private init() {
        global = UserDefaults.standard.string(forKey: "takoapp-wall") ?? "motifs"
        perPeer = (UserDefaults.standard.dictionary(forKey: "takoapp-wall-peer") as? [String: String]) ?? [:]
        dim = UserDefaults.standard.object(forKey: "takoapp-wall-dim") as? Double ?? 0.25
    }

    func choice(for peer: String?) -> String { peer.flatMap { perPeer[$0] } ?? global }
    func hasOverride(_ peer: String) -> Bool { perPeer[peer] != nil }

    func set(_ id: String, peer: String?) {
        if let peer { perPeer[peer] = id; UserDefaults.standard.set(perPeer, forKey: "takoapp-wall-peer") }
        else { global = id; UserDefaults.standard.set(id, forKey: "takoapp-wall") }
        Haptics.tap()
    }

    func resetOverride(_ peer: String) {
        perPeer[peer] = nil
        UserDefaults.standard.set(perPeer, forKey: "takoapp-wall-peer")
        try? FileManager.default.removeItem(at: photoURL(peer))
        photos[photoKey(peer)] = nil
    }

    private static var folder: URL {
        let u = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("ChatWallpapers", isDirectory: true)
        if !FileManager.default.fileExists(atPath: u.path) { try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true) }
        return u
    }
    private func photoKey(_ peer: String?) -> String { peer.map { "p-" + $0.filter { $0.isLetter || $0.isNumber } } ?? "global" }
    private func photoURL(_ peer: String?) -> URL { Self.folder.appendingPathComponent(photoKey(peer) + ".jpg") }

    /// Photo personnelle : réduite et réencodée (sans métadonnées), gardée sur l'iPhone.
    func setPhoto(_ data: Data, peer: String?) {
        guard let img = UIImage(data: data) else { return }
        let maxSide: CGFloat = 1800
        let scale = min(1, maxSide / max(img.size.width, img.size.height))
        let size = CGSize(width: (img.size.width * scale).rounded(), height: (img.size.height * scale).rounded())
        let fmt = UIGraphicsImageRendererFormat(); fmt.scale = 1
        let out = UIGraphicsImageRenderer(size: size, format: fmt).image { _ in img.draw(in: CGRect(origin: .zero, size: size)) }
        guard let jpg = out.jpegData(compressionQuality: 0.82) else { return }
        try? jpg.write(to: photoURL(peer), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        photos[photoKey(peer)] = out
        set("photo", peer: peer)
        objectWillChange.send()
    }

    func photo(for peer: String?) -> UIImage? {
        // La photo d'une discussion, sinon la photo commune.
        let keys = peer.map { perPeer[$0] == "photo" ? [photoKey($0)] : [photoKey(nil)] } ?? [photoKey(nil)]
        for k in keys {
            if let i = photos[k] { return i }
            let u = Self.folder.appendingPathComponent(k + ".jpg")
            if let d = try? Data(contentsOf: u), let i = UIImage(data: d) { photos[k] = i; return i }
        }
        return nil
    }
}

/// Fond d'une discussion : motifs, dégradé, couleur unie ou photo perso.
struct ChatWallpaperView: View {
    var peer: String?
    @ObservedObject private var store = ChatWallpapers.shared
    @Environment(\.palette) private var p

    var body: some View {
        let id = store.choice(for: peer)
        ZStack {
            if let g = ChatWallpapers.gradients.first(where: { $0.id == id }) {
                LinearGradient(colors: g.colors.map { Color(hex: $0) }, startPoint: .topLeading, endPoint: .bottomTrailing)
                ChatWallpaper(accent: .white, dark: true).opacity(0.6)
            } else if id.hasPrefix("uni:") {
                Color(hex: String(id.dropFirst(4)))
            } else if id == "photo", let img = store.photo(for: peer) {
                GeometryReader { geo in
                    Image(uiImage: img).resizable().scaledToFill().frame(width: geo.size.width, height: geo.size.height).clipped()
                }
                Color.black.opacity(store.dim)
            } else if id == "tako" {
                DoodleWallpaper(symbol: "🐙", accent: p.accent, dark: p.isDark)
            } else if id == "pois" {
                DotsWallpaper(accent: p.accent, dark: p.isDark)
            } else if id == "grille" {
                GridWallpaper(accent: p.accent, dark: p.isDark)
            } else if id == "aucun" {
                Color.clear
            } else {
                ChatWallpaper(accent: p.accent, dark: p.isDark)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }

    /// Encre lisible sur le fond choisi (pour les dates et le bandeau de chiffrement).
    static func isDark(_ id: String, palette: Palette) -> Bool {
        if let g = ChatWallpapers.gradients.first(where: { $0.id == id }) { return g.id != "peche" && g.id != "menthe" && g.id != "lavande" }
        if id.hasPrefix("uni:") { return ChatInk.isDarkInk(on: Color(hex: String(id.dropFirst(4))), dark: false) == false }
        if id == "photo" { return true }
        return palette.isDark
    }
}

private struct DoodleWallpaper: View {
    var symbol: String
    var accent: Color
    var dark: Bool
    var body: some View {
        Canvas { ctx, size in
            let t = ctx.resolve(Text(symbol).font(.system(size: 20)))
            var y: CGFloat = 20; var row = 0
            while y < size.height + 30 {
                var x: CGFloat = row % 2 == 0 ? 18 : 52
                while x < size.width + 30 {
                    var c = ctx
                    c.opacity = dark ? 0.10 : 0.12
                    c.translateBy(x: x, y: y)
                    c.rotate(by: .degrees(Double((Int(x) + Int(y)) % 40) - 20))
                    c.draw(t, at: .zero)
                    x += 68
                }
                y += 62; row += 1
            }
        }
        .background(accent.opacity(dark ? 0.06 : 0.05))
    }
}

private struct DotsWallpaper: View {
    var accent: Color
    var dark: Bool
    var body: some View {
        Canvas { ctx, size in
            var y: CGFloat = 10; var row = 0
            while y < size.height + 20 {
                var x: CGFloat = row % 2 == 0 ? 10 : 24
                while x < size.width + 20 {
                    ctx.fill(Path(ellipseIn: CGRect(x: x - 3, y: y - 3, width: 6, height: 6)), with: .color(accent.opacity(dark ? 0.16 : 0.18)))
                    x += 28
                }
                y += 24; row += 1
            }
        }
    }
}

private struct GridWallpaper: View {
    var accent: Color
    var dark: Bool
    var body: some View {
        Canvas { ctx, size in
            var path = Path()
            var x: CGFloat = 0
            while x < size.width { path.move(to: CGPoint(x: x, y: 0)); path.addLine(to: CGPoint(x: x, y: size.height)); x += 26 }
            var y: CGFloat = 0
            while y < size.height { path.move(to: CGPoint(x: 0, y: y)); path.addLine(to: CGPoint(x: size.width, y: y)); y += 26 }
            ctx.stroke(path, with: .color(accent.opacity(dark ? 0.12 : 0.14)), lineWidth: 0.6)
        }
    }
}

/// Choix du fond : pour toutes les discussions ou seulement celle-ci.
struct ChatWallpaperPicker: View {
    var peer: String?
    var peerName: String?
    @ObservedObject private var store = ChatWallpapers.shared
    @Environment(\.dismiss) private var dismiss
    @Environment(\.palette) private var p
    @State private var onlyThis = false
    @State private var photoItem: PhotosPickerItem?

    private var target: String? { onlyThis ? peer : nil }
    private var current: String { store.choice(for: onlyThis ? peer : nil) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    preview
                    if peer != nil {
                        Toggle(TL("Seulement pour cette discussion", "Only for this chat") + (peerName.map { " (\($0))" } ?? ""), isOn: $onlyThis)
                            .tint(p.accent).font(.tako(.subheadline, weight: .semibold))
                    }
                    section(TL("Motifs", "Patterns")) {
                        ForEach(ChatWallpapers.patterns) { pr in tile(pr.id, label: TL(pr.fr, pr.en)) }
                    }
                    section(TL("Dégradés", "Gradients")) {
                        ForEach(ChatWallpapers.gradients) { g in tile(g.id, label: TL(g.fr, g.en)) }
                    }
                    section(TL("Couleurs unies", "Solid colors")) {
                        ForEach(ChatWallpapers.solids, id: \.self) { c in tile("uni:" + c, label: "") }
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        Text(TL("Ta photo", "Your photo")).font(.tako(.headline)).foregroundStyle(p.accent)
                        PhotosPicker(selection: $photoItem, matching: .images) {
                            Label(TL("Choisir une photo…", "Choose a photo…"), systemImage: "photo.on.rectangle.angled").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.glass)
                        if current == "photo" {
                            HStack {
                                Image(systemName: "sun.max").foregroundStyle(p.secondary)
                                Slider(value: $store.dim, in: 0...0.7).tint(p.accent)
                                Image(systemName: "moon.fill").foregroundStyle(p.secondary)
                            }
                            Text(TL("Assombris la photo pour que les messages restent lisibles. Elle reste sur ton iPhone.",
                                    "Darken the photo so messages stay readable. It stays on your iPhone."))
                                .font(.tako(.caption)).foregroundStyle(p.secondary)
                        }
                    }
                    if let peer, store.hasOverride(peer) {
                        Button(role: .destructive) { store.resetOverride(peer); onlyThis = false } label: {
                            Label(TL("Reprendre le fond commun", "Use the shared wallpaper"), systemImage: "arrow.uturn.backward")
                        }
                    }
                }
                .padding(20)
            }
            .takoScreen()
            .navigationTitle(TL("Fond d'écran", "Wallpaper"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(TL("OK", "OK")) { dismiss() } } }
            .onAppear { if let peer { onlyThis = store.hasOverride(peer) } }
            .onChange(of: photoItem) { _, item in
                guard let item else { return }
                Task {
                    if let d = try? await item.loadTransferable(type: Data.self) { store.setPhoto(d, peer: target) }
                    photoItem = nil
                }
            }
        }
    }

    private var preview: some View {
        let mine = p.accent.opacity(p.isDark ? 0.85 : 0.8)
        return ZStack {
            ChatWallpaperView(peer: onlyThis ? peer : nil).background(GlassBackground())
            VStack(spacing: 8) {
                HStack {
                    Text(TL("Coucou, ça va ce soir ?", "Hey, how's tonight going?")).font(.tako(.footnote)).foregroundStyle(p.foreground)
                        .padding(.horizontal, 12).padding(.vertical, 8).chatGlass(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    Spacer()
                }
                HStack {
                    Spacer()
                    Text(TL("Tranquille, j'ai bu de l'eau 💧", "Chill, I drank water 💧")).font(.tako(.footnote)).foregroundStyle(ChatInk.on(p.accent, dark: p.isDark))
                        .padding(.horizontal, 12).padding(.vertical, 8).chatGlass(RoundedRectangle(cornerRadius: 16, style: .continuous), tint: mine)
                }
            }
            .padding(16)
        }
        .frame(height: 170)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private func section<C: View>(_ title: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.tako(.headline)).foregroundStyle(p.accent)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 76), spacing: 10)], spacing: 10) { content() }
        }
    }

    private func tile(_ id: String, label: String) -> some View {
        let on = current == id
        return Button { store.set(id, peer: target) } label: {
            VStack(spacing: 4) {
                ZStack {
                    swatch(id)
                    if on { Image(systemName: "checkmark.circle.fill").font(.system(size: 22)).foregroundStyle(.white, p.accent) }
                }
                .frame(height: 96)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(on ? p.accent : p.foreground.opacity(0.12), lineWidth: on ? 2.5 : 1))
                if !label.isEmpty { Text(label).font(.tako(.caption2, weight: .semibold)).lineLimit(1).foregroundStyle(p.foreground) }
            }
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder private func swatch(_ id: String) -> some View {
        if let g = ChatWallpapers.gradients.first(where: { $0.id == id }) {
            LinearGradient(colors: g.colors.map { Color(hex: $0) }, startPoint: .topLeading, endPoint: .bottomTrailing)
        } else if id.hasPrefix("uni:") {
            Color(hex: String(id.dropFirst(4)))
        } else {
            ZStack {
                GlassBackground()
                switch id {
                case "tako": DoodleWallpaper(symbol: "🐙", accent: p.accent, dark: p.isDark)
                case "pois": DotsWallpaper(accent: p.accent, dark: p.isDark)
                case "grille": GridWallpaper(accent: p.accent, dark: p.isDark)
                case "aucun": Color.clear
                default: ChatWallpaper(accent: p.accent, dark: p.isDark)
                }
            }
        }
    }
}

extension SharedSessionCard: Identifiable {
    var id: String { title + "|" + String(start.timeIntervalSince1970) + "|" + String(items.count) }
}
