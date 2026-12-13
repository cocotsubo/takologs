import Foundation
import AVFoundation
import MediaPlayer
import SwiftUI

/// Un morceau attaché à une session (même forme que `tracks` sur le site : id, provider, url, title, artwork).
struct SessionTrack: Codable, Hashable, Identifiable {
    var id: String = UUID().uuidString
    /// apple | file | youtube | spotify
    var provider: String
    var url: String = ""
    var title: String
    var artist: String = ""
    var artwork: String?
    var previewUrl: String?
    var appleId: String?
    /// Nom du fichier copié dans l'app (provider == "file").
    var file: String?

    var json: JSONValue {
        guard let d = try? JSONEncoder().encode(self), let v = try? JSONDecoder().decode(JSONValue.self, from: d) else { return .null }
        return v
    }
    static func from(_ v: JSONValue) -> SessionTrack? {
        guard let d = try? JSONEncoder().encode(v) else { return nil }
        if let t = try? JSONDecoder().decode(SessionTrack.self, from: d) { return t }
        // Pistes créées par le site (sans artist, etc.)
        guard let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else { return nil }
        return SessionTrack(id: (o["id"] as? String) ?? UUID().uuidString, provider: (o["provider"] as? String) ?? "apple",
                            url: (o["url"] as? String) ?? "", title: (o["title"] as? String) ?? "Musique",
                            artist: (o["artist"] as? String) ?? "", artwork: o["artwork"] as? String,
                            previewUrl: o["previewUrl"] as? String, appleId: (o["appleId"] as? String) ?? (o["trackId"] as? NSNumber)?.stringValue)
    }
    var subtitle: String {
        switch provider {
        case "file": return artist.isEmpty ? TL("Fichier", "File") : artist
        case "youtube": return "YouTube"
        case "spotify": return "Spotify"
        default: return artist.isEmpty ? "Apple Music" : artist
        }
    }
    /// La courbe peut-elle suivre le vrai signal audio ? (extrait 30 s ou fichier)
    var canMeter: Bool { provider == "file" || previewUrl != nil }
}

extension Experience {
    var sessionTracks: [SessionTrack] { tracks.compactMap(SessionTrack.from) }
}

/// Lecteur de la musique de session + niveaux audio qui font « danser » la courbe.
@MainActor
final class MusicEngine: NSObject, ObservableObject, AVAudioPlayerDelegate {
    static let shared = MusicEngine()

    enum Mode { case preview, file, appleFull }

    @Published private(set) var current: SessionTrack?
    @Published private(set) var isPlaying = false
    @Published private(set) var levels: [Double] = Array(repeating: 0, count: 16)
    @Published private(set) var experienceId: String?
    @Published var lastError: String?
    @Published var fullSongs: Bool { didSet { UserDefaults.standard.set(fullSongs, forKey: "takologs-music-full") } }

    private var player: AVAudioPlayer?
    private var mode: Mode = .preview
    private var queue: [SessionTrack] = []
    private var meterTimer: Timer?
    private var tick = 0.0
    private var lastPush = Date.distantPast
    /// Appelé ~2 fois par seconde pendant la lecture (mise à jour de la Live Activity).
    var onTick: (() -> Void)?

    override init() {
        fullSongs = UserDefaults.standard.bool(forKey: "takologs-music-full")
        super.init()
        TakoIntentBridge.toggleMusic = { await MusicEngine.shared.toggle() }
        setupRemote()
    }

    // MARK: Recherche (API iTunes, comme le site)

    static func search(_ term: String) async -> [SessionTrack] {
        let q = term.trimmingCharacters(in: .whitespaces)
        guard q.count >= 2, let enc = q.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let url = URL(string: "https://itunes.apple.com/search?term=\(enc)&entity=song&limit=15&country=\(L10n.shared.lang == .fr ? "fr" : "us")")
        else { return [] }
        guard let (data, _) = try? await URLSession.shared.data(from: url),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let results = obj["results"] as? [[String: Any]] else { return [] }
        return results.compactMap { r in
            guard let title = r["trackName"] as? String else { return nil }
            let art = (r["artworkUrl100"] as? String)?.replacingOccurrences(of: "100x100", with: "600x600")
            return SessionTrack(provider: "apple", url: (r["trackViewUrl"] as? String) ?? "", title: title,
                                artist: (r["artistName"] as? String) ?? "", artwork: art,
                                previewUrl: r["previewUrl"] as? String, appleId: (r["trackId"] as? NSNumber)?.stringValue)
        }
    }

    /// Reconnaît un lien YouTube / Spotify / Apple Music collé (comme le site).
    static func track(fromLink raw: String) -> SessionTrack? {
        let t = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: t), let host = url.host?.lowercased() else { return nil }
        if host.contains("youtube.com") || host.contains("youtu.be") { return SessionTrack(provider: "youtube", url: t, title: "YouTube") }
        if host.contains("spotify.com") { return SessionTrack(provider: "spotify", url: t, title: "Spotify") }
        if host.contains("music.apple.com") {
            let id = URLComponents(string: t)?.queryItems?.first(where: { $0.name == "i" })?.value
            return SessionTrack(provider: "apple", url: t, title: "Apple Music", appleId: id)
        }
        return nil
    }

    // MARK: Fichiers importés

    static var musicFolder: URL {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("Musique", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    /// Copie un fichier audio choisi dans Fichiers et renvoie la piste correspondante.
    static func importFile(_ url: URL) -> SessionTrack? {
        let ok = url.startAccessingSecurityScopedResource()
        defer { if ok { url.stopAccessingSecurityScopedResource() } }
        let name = UUID().uuidString.prefix(8) + "-" + url.lastPathComponent
        let dest = musicFolder.appendingPathComponent(String(name))
        do { try FileManager.default.copyItem(at: url, to: dest) } catch { return nil }
        let asset = AVURLAsset(url: dest)
        var title = url.deletingPathExtension().lastPathComponent
        var artist = ""
        for item in asset.commonMetadata {
            if item.commonKey == .commonKeyTitle, let v = item.stringValue { title = v }
            if item.commonKey == .commonKeyArtist, let v = item.stringValue { artist = v }
        }
        return SessionTrack(provider: "file", title: title, artist: artist, file: String(name))
    }

    // MARK: Lecture

    func play(_ track: SessionTrack, queue: [SessionTrack], experienceId: String) async {
        stopPlayer()
        self.queue = queue
        self.experienceId = experienceId
        current = track
        lastError = nil
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
            try AVAudioSession.sharedInstance().setActive(true)
        } catch {}

        if track.provider == "file", let f = track.file {
            mode = .file
            startPlayer(url: Self.musicFolder.appendingPathComponent(f))
        } else if fullSongs, let id = track.appleId, track.provider == "apple" {
            mode = .appleFull
            let status = await withCheckedContinuation { c in MPMediaLibrary.requestAuthorization { c.resume(returning: $0) } }
            guard status == .authorized else {
                lastError = TL("Autorise l'accès à Apple Music dans Réglages.", "Allow Apple Music access in Settings.")
                return
            }
            let p = MPMusicPlayerController.systemMusicPlayer
            p.setQueue(with: [id])
            p.play()
            isPlaying = true
            startMeterTimer()
        } else if let pv = track.previewUrl, let u = URL(string: pv) {
            mode = .preview
            guard let local = await cachedPreview(u, id: track.appleId ?? track.id) else {
                lastError = TL("Impossible de charger l'extrait.", "Could not load the preview.")
                return
            }
            startPlayer(url: local)
        } else if let u = URL(string: track.url) {
            // YouTube / Spotify : on ouvre l'app concernée, la courbe danse en rythme simulé.
            mode = .appleFull
            _ = await UIApplication.shared.open(u)
            isPlaying = true
            startMeterTimer()
        }
        updateNowPlaying()
        onTick?()
    }

    /// Fournit la musique de la session en cours quand on appuie sur ▶︎ sans lecture lancée (Live Activity).
    var sessionQueueProvider: (() -> (tracks: [SessionTrack], experienceId: String)?)?

    func toggle() async {
        if current == nil {
            guard let q = sessionQueueProvider?(), let first = q.tracks.first(where: { $0.canMeter || $0.appleId != nil }) ?? q.tracks.first else { return }
            await play(first, queue: q.tracks, experienceId: q.experienceId)
            return
        }
        switch mode {
        case .appleFull:
            let p = MPMusicPlayerController.systemMusicPlayer
            if isPlaying { p.pause() } else { p.play() }
            isPlaying.toggle()
        default:
            guard let player else { return }
            if player.isPlaying { player.pause(); isPlaying = false } else { player.play(); isPlaying = true }
        }
        if isPlaying { startMeterTimer() } else { meterTimer?.invalidate(); levels = levels.map { $0 * 0.3 } }
        updateNowPlaying()
        onTick?()
    }

    func stop() {
        stopPlayer()
        if mode == .appleFull { MPMusicPlayerController.systemMusicPlayer.pause() }
        current = nil
        experienceId = nil
        isPlaying = false
        levels = Array(repeating: 0, count: levels.count)
        onTick?()
    }

    private func stopPlayer() {
        meterTimer?.invalidate()
        player?.stop()
        player = nil
    }

    private func startPlayer(url: URL) {
        do {
            let p = try AVAudioPlayer(contentsOf: url)
            p.isMeteringEnabled = true
            p.delegate = self
            p.prepareToPlay()
            p.play()
            player = p
            isPlaying = true
            startMeterTimer()
        } catch {
            lastError = error.localizedDescription
        }
    }

    private func cachedPreview(_ url: URL, id: String) async -> URL? {
        let dir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("previews", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let dest = dir.appendingPathComponent("\(id).m4a")
        if FileManager.default.fileExists(atPath: dest.path) { return dest }
        guard let (tmp, _) = try? await URLSession.shared.download(from: url) else { return nil }
        try? FileManager.default.moveItem(at: tmp, to: dest)
        return FileManager.default.fileExists(atPath: dest.path) ? dest : nil
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in await self.next() }
    }

    func next() async {
        guard let cur = current, let id = experienceId, let i = queue.firstIndex(where: { $0.id == cur.id }) else { stop(); return }
        let rest = queue[(i + 1)...].filter { $0.provider == "file" || $0.previewUrl != nil || ($0.appleId != nil && fullSongs) }
        if let n = rest.first { await play(n, queue: queue, experienceId: id) } else { stop() }
    }

    // MARK: Niveaux

    private func startMeterTimer() {
        meterTimer?.invalidate()
        // Mode .common : le minuteur continue pendant le défilement (sinon la courbe se fige quand on fait défiler).
        let t = Timer(timeInterval: 1.0 / 20.0, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.sample() }
        }
        RunLoop.main.add(t, forMode: .common)
        meterTimer = t
    }

    private func sample() {
        tick += 0.05
        var level: Double
        if let player, player.isPlaying {
            player.updateMeters()
            let avg = Double(player.averagePower(forChannel: 0))
            let peak = Double(player.peakPower(forChannel: 0))
            let a = max(0, min(1, (avg + 42) / 42))
            let pk = max(0, min(1, (peak + 30) / 30))
            level = pow(a * 0.6 + pk * 0.4, 1.6)
        } else if isPlaying {
            // Apple Music complet / liens externes : le flux est protégé, on simule un rythme à ~118 BPM.
            let beat = pow(abs(sin(tick * .pi * 118 / 60)), 6)
            level = 0.35 + 0.55 * beat + Double.random(in: -0.08...0.08)
        } else {
            level = 0
        }
        var l = levels
        l.removeFirst()
        l.append(max(0, min(1, level)))
        levels = l
        if Date().timeIntervalSince(lastPush) > 0.6 {
            lastPush = Date()
            onTick?()
        }
    }

    /// Niveaux compressés pour la Live Activity (8 valeurs).
    var compactLevels: [Double] {
        stride(from: 0, to: levels.count, by: 2).map { (levels[$0] + levels[min($0 + 1, levels.count - 1)]) / 2 }
    }

    // MARK: Écran verrouillé / Centre de contrôle

    private func setupRemote() {
        let c = MPRemoteCommandCenter.shared()
        c.playCommand.addTarget { _ in Task { @MainActor in if !MusicEngine.shared.isPlaying { await MusicEngine.shared.toggle() } }; return .success }
        c.pauseCommand.addTarget { _ in Task { @MainActor in if MusicEngine.shared.isPlaying { await MusicEngine.shared.toggle() } }; return .success }
        c.togglePlayPauseCommand.addTarget { _ in Task { @MainActor in await MusicEngine.shared.toggle() }; return .success }
        c.nextTrackCommand.addTarget { _ in Task { @MainActor in await MusicEngine.shared.next() }; return .success }
    }

    private func updateNowPlaying() {
        guard let t = current, mode != .appleFull else { return }
        var info: [String: Any] = [MPMediaItemPropertyTitle: t.title, MPMediaItemPropertyArtist: t.artist.isEmpty ? "TakoLogs" : t.artist]
        if let p = player {
            info[MPMediaItemPropertyPlaybackDuration] = p.duration
            info[MPNowPlayingInfoPropertyElapsedPlaybackTime] = p.currentTime
            info[MPNowPlayingInfoPropertyPlaybackRate] = p.isPlaying ? 1.0 : 0.0
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }
}
