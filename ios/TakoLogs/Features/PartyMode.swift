import AVFoundation
import SwiftUI

// MARK: - 51.9.1 : mode fête caché (rose et noir)
//
// Appui long de 3 secondes sur le logo de l'accueil : toute l'interface passe en rose et noir,
// les blocs rebondissent sur le tempo et un extrait de musique est joué.
// La musique n'est pas embarquée dans l'app : on demande à iTunes Search l'extrait public
// du morceau (30 s), comme pour la musique des sessions. Sans réseau, le rebond continue sans son.

@MainActor
final class PartyMode: ObservableObject {
    static let shared = PartyMode()

    @Published private(set) var active = false
    /// Oscille entre 0 et 1 sur le tempo : pilote le rebond des blocs.
    @Published private(set) var pulse: Double = 0
    @Published private(set) var trackLabel: String?
    @Published private(set) var soundFailed = false

    /// Morceau cherché pour la bande-son (extrait public iTunes).
    static let query = "BOOMBAYAH"
    /// Tempo du rebond, en battements par minute.
    private let bpm: Double = 125

    private var player: AVPlayer?
    private var timer: Timer?
    private var started = Date()

    private init() {}

    func toggle() { active ? stop() : start() }

    func start() {
        guard !active else { return }
        active = true
        started = Date()
        soundFailed = false
        Trophies.shared.event(.partyMode)
        Haptics.success()
        let t = Timer.scheduledTimer(withTimeInterval: 1.0 / 30, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        timer = t
        RunLoop.main.add(t, forMode: .common)
        Task { await loadSound() }
    }

    func stop() {
        active = false
        timer?.invalidate(); timer = nil
        player?.pause(); player = nil
        trackLabel = nil
        pulse = 0
    }

    private func tick() {
        let beats = Date().timeIntervalSince(started) * bpm / 60
        // Rebond net : attaque sèche puis retombée douce.
        let f = beats - beats.rounded(.down)
        pulse = pow(1 - f, 2.2)
    }

    private func loadSound() async {
        let tracks = await MusicEngine.search(Self.query)
        guard let track = tracks.first(where: { $0.previewUrl != nil }), let s = track.previewUrl, let u = URL(string: s) else {
            soundFailed = true
            return
        }
        guard active else { return }
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
        try? AVAudioSession.sharedInstance().setActive(true)
        let p = AVPlayer(url: u)
        p.play()
        player = p
        started = Date()
        trackLabel = track.artist.isEmpty ? track.title : "\(track.title) · \(track.artist)"
        NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: p.currentItem, queue: .main) { _ in
            Task { @MainActor in
                guard PartyMode.shared.active else { return }
                p.seek(to: .zero); p.play()
            }
        }
    }
}

// MARK: Habillage

/// Couleurs du mode fête.
enum PartyPalette {
    static let pink = Color(hex: "#FF2D8E")
    static let softPink = Color(hex: "#FF8FC8")
    static let black = Color(hex: "#0A0A0C")
}

/// Pose le mode fête au-dessus de l'app : teinte rose et noir, rebond sur le tempo, bandeau de sortie.
struct PartyModeOverlay: ViewModifier {
    @ObservedObject private var party = PartyMode.shared

    func body(content: Content) -> some View {
        content
            .scaleEffect(party.active ? 1 - party.pulse * 0.018 : 1, anchor: .center)
            .rotationEffect(.degrees(party.active ? (party.pulse - 0.5) * 0.8 : 0))
            .animation(.interpolatingSpring(stiffness: 260, damping: 14), value: party.pulse)
            .overlay {
                if party.active {
                    LinearGradient(colors: [PartyPalette.pink.opacity(0.28), PartyPalette.black.opacity(0.42)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing)
                        .blendMode(.hardLight)
                        .ignoresSafeArea()
                        .allowsHitTesting(false)
                }
            }
            .overlay {
                if party.active {
                    PartyGlowRing(pulse: party.pulse).ignoresSafeArea().allowsHitTesting(false)
                }
            }
            .overlay(alignment: .bottom) { if party.active { banner } }
    }

    private var banner: some View {
        VStack(spacing: 6) {
            Text(TL("Mode fête", "Party mode"))
                .font(.tako(.headline, weight: .bold)).foregroundStyle(.white)
            if let t = party.trackLabel {
                Text(t).font(.tako(.caption)).foregroundStyle(.white.opacity(0.85)).lineLimit(1)
            } else if party.soundFailed {
                Text(TL("Extrait introuvable — ça rebondit quand même.", "Preview not found — it still bounces."))
                    .font(.tako(.caption)).foregroundStyle(.white.opacity(0.8))
            } else {
                Text(TL("Chargement de l'extrait…", "Loading the preview…"))
                    .font(.tako(.caption)).foregroundStyle(.white.opacity(0.8))
            }
            Button { PartyMode.shared.stop() } label: {
                Text(TL("Arrêter", "Stop")).font(.tako(.footnote, weight: .bold)).padding(.horizontal, 18).padding(.vertical, 7)
            }
            .buttonStyle(.borderedProminent).tint(PartyPalette.pink)
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(PartyPalette.black.opacity(0.85)))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(PartyPalette.pink, lineWidth: 2))
        .scaleEffect(1 + party.pulse * 0.05)
        .padding(.horizontal, 24).padding(.bottom, 110)
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }
}

/// Anneaux roses qui pulsent depuis les bords sur chaque temps.
struct PartyGlowRing: View {
    var pulse: Double
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 46, style: .continuous)
                .stroke(PartyPalette.pink, lineWidth: 5 + pulse * 10)
                .blur(radius: 6)
                .opacity(0.35 + pulse * 0.5)
                .padding(2)
            ForEach(0..<8, id: \.self) { i in
                Circle()
                    .fill(i.isMultiple(of: 2) ? PartyPalette.pink : PartyPalette.softPink)
                    .frame(width: 10 + pulse * 16, height: 10 + pulse * 16)
                    .opacity(0.5)
                    .offset(x: cos(Double(i) / 8 * .pi * 2) * 150, y: sin(Double(i) / 8 * .pi * 2) * 300)
                    .blur(radius: 3)
            }
        }
    }
}

extension View {
    func partyMode() -> some View { modifier(PartyModeOverlay()) }
    /// Fait rebondir un bloc sur le tempo quand le mode fête est actif.
    func partyBounce(_ index: Int = 0) -> some View { modifier(PartyBounce(index: index)) }
}

struct PartyBounce: ViewModifier {
    var index: Int
    @ObservedObject private var party = PartyMode.shared
    func body(content: Content) -> some View {
        let phase = party.active ? party.pulse : 0
        let dir: Double = index.isMultiple(of: 2) ? 1 : -1
        return content
            .scaleEffect(1 + phase * 0.035)
            .offset(y: -phase * 8 * dir)
            .rotationEffect(.degrees(phase * 1.2 * dir))
            .animation(.interpolatingSpring(stiffness: 300, damping: 12), value: phase)
    }
}
