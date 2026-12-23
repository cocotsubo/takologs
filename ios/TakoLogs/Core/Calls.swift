import AudioToolbox
import AVFoundation
import CryptoKit
import SwiftUI
import UIKit
import WebKit

// MARK: - 60.0 : appels vocaux et vidéo chiffrés
//
// L'appel passe directement d'un iPhone à l'autre en WebRTC (moteur de WebKit), chiffré par DTLS-SRTP.
// L'offre et la réponse WebRTC (qui portent l'empreinte des clés DTLS) voyagent dans la discussion,
// chiffrées de bout en bout (X25519 + ChaCha20-Poly1305) : le serveur ne peut ni lire ni détourner l'appel.
// Il voit seulement qu'un appel sonne (pour l'alerte « X t'appelle »).
// Limites dites dans l'écran d'appel : pas de relais (TURN), donc certains réseaux bloquent l'appel direct,
// et en appel direct chacun peut voir l'adresse IP de l'autre.

@MainActor
final class CallCenter: ObservableObject {
    static let shared = CallCenter()

    enum Phase: Equatable { case idle, outgoing, ringing, incoming, connecting, active, ended(String) }
    struct Call: Identifiable, Equatable {
        let id: String
        let peer: String
        let video: Bool
        let outgoing: Bool
        var offer: String?
    }

    @Published var call: Call?
    @Published private(set) var phase: Phase = .idle
    @Published private(set) var muted = false
    @Published private(set) var cameraOn = true
    @Published private(set) var speaker = false
    @Published private(set) var startedAt: Date?
    @Published private(set) var safetyCode: String?

    let engine = CallEngine()
    private var handled = Set<Int>()
    private var finishedIds = Set<String>()
    private var ringPoll: Task<Void, Never>?
    private var signalPoll: Task<Void, Never>?
    private var timeout: Task<Void, Never>?
    private var ringtone: Task<Void, Never>?

    private init() {
        engine.onEvent = { [weak self] e in self?.engineEvent(e) }
    }

    // MARK: Sonnerie (app ouverte)

    func startRingPolling() {
        ringPoll?.cancel()
        ringPoll = Task { @MainActor in
            while !Task.isCancelled {
                if call == nil {
                    for r in await ChatStore.shared.pendingRings() where !handled.contains(r.id) && Date().timeIntervalSince(r.at) < 45 {
                        // Relève la discussion : l'offre chiffrée y est déchiffrée puis transmise à `receive`.
                        await ChatStore.shared.refresh(with: r.user, force: true)
                        handled.insert(r.id)
                    }
                }
                try? await Task.sleep(for: .seconds(call == nil ? 4 : 8))
            }
        }
    }

    func stopRingPolling() {
        guard call == nil else { return }
        ringPoll?.cancel(); ringPoll = nil
    }

    // MARK: Appel sortant

    func start(peer: String, video: Bool) {
        guard call == nil, CommunityStore.shared.isSignedIn else { return }
        call = Call(id: UUID().uuidString, peer: peer, video: video, outgoing: true)
        phase = .outgoing; muted = false; cameraOn = video; speaker = video; safetyCode = nil; startedAt = nil
        UIApplication.shared.isIdleTimerDisabled = true
        engine.startCaller(video: video)
        armTimeout(55, reason: TL("Pas de réponse", "No answer"), notifyPeer: "missed")
        Haptics.tap()
    }

    // MARK: Appel entrant

    func accept() {
        guard let c = call, !c.outgoing, let offer = c.offer else { return }
        stopRingtone()
        phase = .connecting
        engine.startCallee(video: c.video, offer: offer)
        armTimeout(30, reason: TL("Connexion impossible", "Couldn't connect"), notifyPeer: "failed")
    }

    func decline() {
        guard let c = call else { return }
        Task { await ChatStore.shared.sendCall(["t": "end", "id": c.id, "reason": "declined"], to: c.peer) }
        finish(TL("Appel refusé", "Call declined"))
    }

    func hangUp() {
        guard let c = call else { return }
        Task { await ChatStore.shared.sendCall(["t": "end", "id": c.id, "reason": "hangup"], to: c.peer) }
        finish(phase == .active ? TL("Appel terminé", "Call ended") : TL("Appel annulé", "Call cancelled"))
    }

    // MARK: Commandes

    func toggleMute() { muted.toggle(); engine.setMuted(muted); Haptics.tap() }
    func toggleCamera() { cameraOn.toggle(); engine.setCamera(cameraOn); Haptics.tap() }
    func flipCamera() { engine.flip(); Haptics.tap() }
    func toggleSpeaker() {
        speaker.toggle()
        try? AVAudioSession.sharedInstance().overrideOutputAudioPort(speaker ? .speaker : .none)
        Haptics.tap()
    }

    // MARK: Signalisation reçue (déchiffrée par ChatStore)

    func receive(_ list: [(object: [String: Any], peer: String, id: Int)]) {
        // Un appel déjà raccroché par l'appelant ne doit pas sonner : on lit d'abord les fins.
        let ended = Set(list.compactMap { ($0.object["t"] as? String) == "end" ? $0.object["id"] as? String : nil })
        for s in list where !handled.contains(s.id) {
            handled.insert(s.id)
            let t = s.object["t"] as? String ?? ""
            let id = s.object["id"] as? String ?? ""
            switch t {
            case "offer":
                guard !ended.contains(id), !finishedIds.contains(id), let sdp = s.object["sdp"] as? String else { continue }
                if let c = call, c.id != id {
                    Task { await ChatStore.shared.sendCall(["t": "end", "id": id, "reason": "busy"], to: s.peer) }
                    continue
                }
                guard call == nil else { continue }
                let video = s.object["video"] as? Bool ?? false
                call = Call(id: id, peer: s.peer, video: video, outgoing: false, offer: sdp)
                phase = .incoming; muted = false; cameraOn = video; speaker = video; safetyCode = nil; startedAt = nil
                UIApplication.shared.isIdleTimerDisabled = true
                startRingtone()
                pollSignals(peer: s.peer, every: 2)
                armTimeout(48, reason: TL("Appel manqué", "Missed call"), notifyPeer: nil)
            case "answer":
                guard let c = call, c.outgoing, c.id == id, c.peer == s.peer, let sdp = s.object["sdp"] as? String else { continue }
                phase = .connecting
                engine.remoteAnswer(sdp)
                armTimeout(30, reason: TL("Connexion impossible", "Couldn't connect"), notifyPeer: "failed")
            case "end":
                guard let c = call, c.id == id else { finishedIds.insert(id); continue }
                let reason = s.object["reason"] as? String ?? ""
                finish(reason == "declined" ? TL("Appel refusé", "Call declined")
                       : reason == "busy" ? TL("Déjà en ligne", "Busy")
                       : reason == "missed" ? TL("Appel manqué", "Missed call")
                       : TL("Appel terminé", "Call ended"))
            default: break
            }
        }
    }

    // MARK: Moteur WebRTC

    private func engineEvent(_ e: CallEngine.Event) {
        guard let c = call else { return }
        switch e {
        case .offer(let sdp):
            Task {
                let ok = await ChatStore.shared.sendCall(["t": "offer", "id": c.id, "sdp": sdp, "video": c.video],
                                                         ring: c.video ? "ring:video" : "ring:audio", to: c.peer)
                guard call?.id == c.id else { return }
                if ok { phase = .ringing; pollSignals(peer: c.peer, every: 1.5) }
                else { finish(TL("Impossible de joindre ce contact", "Couldn't reach this contact")) }
            }
        case .answer(let sdp):
            Task {
                let ok = await ChatStore.shared.sendCall(["t": "answer", "id": c.id, "sdp": sdp], to: c.peer)
                if !ok { finish(TL("Connexion impossible", "Couldn't connect")) }
                else { pollSignals(peer: c.peer, every: 3) }
            }
        case .state(let s):
            switch s {
            case "connected":
                if phase != .active { phase = .active; startedAt = Date(); timeout?.cancel(); stopRingtone(); Haptics.success() }
                pollSignals(peer: c.peer, every: 5)
            case "failed":
                Task { await ChatStore.shared.sendCall(["t": "end", "id": c.id, "reason": "failed"], to: c.peer) }
                finish(TL("Connexion impossible : ce réseau bloque l'appel direct", "Couldn't connect: this network blocks direct calls"))
            case "closed":
                if phase == .active { finish(TL("Appel terminé", "Call ended")) }
            default: break
            }
        case .fingerprints(let a, let b):
            safetyCode = Self.code(a, b)
        case .error(let m):
            Task { await ChatStore.shared.sendCall(["t": "end", "id": c.id, "reason": "failed"], to: c.peer) }
            finish(m.lowercased().contains("notallowed") || m.lowercased().contains("permission")
                   ? TL("Autorise le micro (et la caméra) pour TakoLogs dans Réglages", "Allow the microphone (and camera) for TakoLogs in Settings")
                   : TL("L'appel n'a pas pu démarrer", "The call couldn't start"))
        }
    }

    // MARK: Outils

    private func pollSignals(peer: String, every: Double) {
        signalPoll?.cancel()
        signalPoll = Task { @MainActor in
            while !Task.isCancelled, call?.peer == peer {
                await ChatStore.shared.refresh(with: peer, force: true)
                try? await Task.sleep(for: .seconds(every))
            }
        }
    }

    private func armTimeout(_ s: Double, reason: String, notifyPeer: String?) {
        timeout?.cancel()
        let id = call?.id
        timeout = Task { @MainActor in
            try? await Task.sleep(for: .seconds(s))
            guard !Task.isCancelled, let c = call, c.id == id, phase != .active else { return }
            if let r = notifyPeer { Task { await ChatStore.shared.sendCall(["t": "end", "id": c.id, "reason": r], to: c.peer) } }
            finish(reason)
        }
    }

    private func finish(_ reason: String) {
        guard let c = call else { return }
        finishedIds.insert(c.id)
        engine.hangup()
        stopRingtone()
        timeout?.cancel(); signalPoll?.cancel()
        try? AVAudioSession.sharedInstance().overrideOutputAudioPort(.none)
        UIApplication.shared.isIdleTimerDisabled = false
        phase = .ended(reason)
        Haptics.warning()
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.6))
            if call?.id == c.id { call = nil; phase = .idle; safetyCode = nil; startedAt = nil }
        }
    }

    private func startRingtone() {
        ringtone?.cancel()
        ringtone = Task { @MainActor in
            while !Task.isCancelled {
                AudioServicesPlayAlertSound(SystemSoundID(1007))
                UINotificationFeedbackGenerator().notificationOccurred(.warning)
                try? await Task.sleep(for: .seconds(2.4))
            }
        }
    }

    private func stopRingtone() { ringtone?.cancel(); ringtone = nil }

    /// Code de sécurité identique des deux côtés : 4 emojis tirés des deux empreintes DTLS.
    static func code(_ a: String, _ b: String) -> String? {
        guard !a.isEmpty, !b.isEmpty else { return nil }
        let emojis = Array("🐙🦊🐼🐸🦉🐢🦋🐝🌵🍄🌈⭐️🌙☀️🔥💧🍉🍋🍒🥑🎧🎲🎈🎁🔑🔒⚓️🚀🛸⛵️🚲🏔️🌊🌻🌹🍀🍁❄️⚡️🎸🎺🥁🎨📚🧩🪁🧭⌛️💎🧲🔔🕯️🧸🪐🦄🐳🦀🐞🦒🦔🐿️🦜🐧".map(String.init).filter { !$0.isEmpty })
        let pair = [a, b].sorted().joined(separator: "|")
        let h = Array(SHA256.hash(data: Data(pair.utf8)))
        return (0..<4).map { emojis[Int(h[$0]) % emojis.count] }.joined(separator: " ")
    }
}

/// Moteur WebRTC : une page locale dans WKWebView (getUserMedia + RTCPeerConnection), pilotée par l'app.
@MainActor
final class CallEngine: NSObject, WKScriptMessageHandler, WKUIDelegate, WKNavigationDelegate {
    enum Event { case offer(String), answer(String), state(String), fingerprints(String, String), error(String) }
    var onEvent: ((Event) -> Void)?
    private(set) var webView: WKWebView?
    private var loaded = false
    private var queue: [String] = []

    @discardableResult
    func prepare() -> WKWebView {
        if let w = webView { return w }
        let cfg = WKWebViewConfiguration()
        cfg.allowsInlineMediaPlayback = true
        cfg.mediaTypesRequiringUserActionForPlayback = []
        cfg.websiteDataStore = .nonPersistent()
        let ucc = WKUserContentController()
        ucc.add(WeakScriptHandler(self), name: "tako")
        cfg.userContentController = ucc
        let w = WKWebView(frame: CGRect(x: 0, y: 0, width: 390, height: 844), configuration: cfg)
        w.isOpaque = false
        w.backgroundColor = .clear
        w.scrollView.backgroundColor = .clear
        w.scrollView.isScrollEnabled = false
        w.uiDelegate = self
        w.navigationDelegate = self
        loaded = false
        w.loadHTMLString(Self.html, baseURL: URL(string: "https://takologs.com/takoapp-call/"))
        webView = w
        return w
    }

    private func run(_ js: String) {
        if loaded, let w = webView { w.evaluateJavaScript(js, completionHandler: nil) } else { queue.append(js) }
    }

    private static func js(_ s: String) -> String {
        (try? JSONEncoder().encode(s)).flatMap { String(data: $0, encoding: .utf8) } ?? "\"\""
    }

    func startCaller(video: Bool) { prepare(); run("TL.caller(\(video))") }
    func startCallee(video: Bool, offer: String) { prepare(); run("TL.callee(\(video), \(Self.js(offer)))") }
    func remoteAnswer(_ sdp: String) { run("TL.answer(\(Self.js(sdp)))") }
    func setMuted(_ on: Bool) { run("TL.mute(\(on))") }
    func setCamera(_ on: Bool) { run("TL.camera(\(on))") }
    func flip() { run("TL.flip()") }

    func hangup() {
        guard let w = webView else { queue = []; return }
        w.evaluateJavaScript("TL.hangup()", completionHandler: nil)
        queue = []
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(0.5))
            if self.webView === w { w.stopLoading(); w.loadHTMLString("", baseURL: nil); self.webView = nil; self.loaded = false }
        }
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        guard webView === self.webView else { return }
        loaded = true
        let pending = queue; queue = []
        for js in pending { webView.evaluateJavaScript(js, completionHandler: nil) }
    }

    /// La page d'appel est la nôtre : micro et caméra accordés (iOS demande l'autorisation une fois).
    func webView(_ webView: WKWebView, requestMediaCapturePermissionFor origin: WKSecurityOrigin, initiatedByFrame frame: WKFrameInfo,
                 type: WKMediaCaptureType, decisionHandler: @escaping @MainActor (WKPermissionDecision) -> Void) {
        decisionHandler(.grant)
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let d = message.body as? [String: Any], let t = d["type"] as? String else { return }
        switch t {
        case "offer": onEvent?(.offer(d["sdp"] as? String ?? ""))
        case "answer": onEvent?(.answer(d["sdp"] as? String ?? ""))
        case "state": onEvent?(.state(d["state"] as? String ?? ""))
        case "fp": onEvent?(.fingerprints(d["local"] as? String ?? "", d["remote"] as? String ?? ""))
        case "error": onEvent?(.error(d["message"] as? String ?? ""))
        default: break
        }
    }

    static let html = """
    <!doctype html><html><head><meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1">
    <style>
    html,body{margin:0;height:100%;overflow:hidden;background:transparent}
    #remote{position:fixed;inset:0;width:100%;height:100%;object-fit:cover;background:transparent}
    #local{position:fixed;top:120px;right:16px;width:104px;height:150px;object-fit:cover;border-radius:18px;transform:scaleX(-1);display:none;box-shadow:0 6px 22px rgba(0,0,0,.35);transition:opacity .25s}
    </style></head><body>
    <video id="remote" autoplay playsinline></video>
    <video id="local" autoplay playsinline muted></video>
    <script>
    const TL = {};
    (function(){
      const ice = [{ urls: ["stun:stun.cloudflare.com:3478", "stun:stun.l.google.com:19302"] }];
      let pc = null, stream = null, video = false, facing = "user";
      const post = (m) => { try { window.webkit.messageHandlers.tako.postMessage(m); } catch (e) {} };
      const err = (e) => post({ type: "error", message: String((e && (e.name + " " + e.message)) || e) });
      function fp(sdp) { const m = /a=fingerprint:\\S+ ([0-9A-Fa-f:]+)/.exec(sdp || ""); return m ? m[1].toUpperCase() : ""; }
      async function media(v) {
        video = v;
        stream = await navigator.mediaDevices.getUserMedia({
          audio: { echoCancellation: true, noiseSuppression: true, autoGainControl: true },
          video: v ? { facingMode: facing, width: { ideal: 960 }, height: { ideal: 540 } } : false });
        const l = document.getElementById("local"); l.srcObject = stream; l.style.display = v ? "block" : "none";
        document.getElementById("remote").style.opacity = v ? 1 : 0;
      }
      function make() {
        pc = new RTCPeerConnection({ iceServers: ice, bundlePolicy: "max-bundle" });
        stream.getTracks().forEach((t) => pc.addTrack(t, stream));
        pc.ontrack = (e) => { const r = document.getElementById("remote"); if (e.streams[0] && r.srcObject !== e.streams[0]) r.srcObject = e.streams[0]; r.play().catch(() => {}); };
        pc.onconnectionstatechange = () => {
          post({ type: "state", state: pc.connectionState });
          if (pc.connectionState === "connected") post({ type: "fp", local: fp(pc.localDescription && pc.localDescription.sdp), remote: fp(pc.remoteDescription && pc.remoteDescription.sdp) });
        };
      }
      function gathered() {
        return new Promise((res) => {
          if (pc.iceGatheringState === "complete") return res();
          const t = setTimeout(res, 4000);
          pc.addEventListener("icegatheringstatechange", () => { if (pc.iceGatheringState === "complete") { clearTimeout(t); res(); } });
        });
      }
      TL.caller = async (v) => { try { await media(v); make(); await pc.setLocalDescription(await pc.createOffer()); await gathered(); post({ type: "offer", sdp: pc.localDescription.sdp }); } catch (e) { err(e); } };
      TL.callee = async (v, sdp) => { try { await media(v); make(); await pc.setRemoteDescription({ type: "offer", sdp: sdp }); await pc.setLocalDescription(await pc.createAnswer()); await gathered(); post({ type: "answer", sdp: pc.localDescription.sdp }); } catch (e) { err(e); } };
      TL.answer = async (sdp) => { try { await pc.setRemoteDescription({ type: "answer", sdp: sdp }); } catch (e) { err(e); } };
      TL.mute = (on) => { if (stream) stream.getAudioTracks().forEach((t) => t.enabled = !on); };
      TL.camera = (on) => { if (stream) stream.getVideoTracks().forEach((t) => t.enabled = on); document.getElementById("local").style.opacity = on ? 1 : 0; };
      TL.flip = async () => {
        if (!video || !pc || !stream) return;
        facing = facing === "user" ? "environment" : "user";
        try {
          const s = await navigator.mediaDevices.getUserMedia({ video: { facingMode: facing, width: { ideal: 960 }, height: { ideal: 540 } } });
          const nt = s.getVideoTracks()[0];
          const sender = pc.getSenders().find((x) => x.track && x.track.kind === "video");
          if (sender) await sender.replaceTrack(nt);
          stream.getVideoTracks().forEach((t) => { t.stop(); stream.removeTrack(t); });
          stream.addTrack(nt);
          const l = document.getElementById("local"); l.srcObject = stream; l.style.transform = facing === "user" ? "scaleX(-1)" : "none";
        } catch (e) {}
      };
      TL.hangup = () => { try { if (pc) pc.close(); } catch (e) {} if (stream) stream.getTracks().forEach((t) => t.stop()); pc = null; stream = null; };
    })();
    </script></body></html>
    """
}

/// Évite que WKUserContentController retienne le moteur.
private final class WeakScriptHandler: NSObject, WKScriptMessageHandler {
    weak var target: WKScriptMessageHandler?
    init(_ t: WKScriptMessageHandler) { target = t }
    func userContentController(_ c: WKUserContentController, didReceive m: WKScriptMessage) { target?.userContentController(c, didReceive: m) }
}

private struct CallWebView: UIViewRepresentable {
    let engine: CallEngine
    func makeUIView(context: Context) -> UIView {
        let host = UIView(); host.backgroundColor = .clear
        let w = engine.prepare()
        w.frame = host.bounds
        w.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        host.addSubview(w)
        return host
    }
    func updateUIView(_ host: UIView, context: Context) {
        let w = engine.prepare()
        if w.superview !== host {
            w.removeFromSuperview()
            w.frame = host.bounds
            w.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            host.addSubview(w)
        }
    }
}

// MARK: - Écran d'appel

struct CallScreen: View {
    @ObservedObject private var calls = CallCenter.shared
    @ObservedObject private var social = SocialStore.shared
    @Environment(\.palette) private var p
    @State private var showInfo = false

    var body: some View {
        let c = calls.call
        let person = social.contacts.friends.first { $0.id == c?.peer }
        let videoLive = (c?.video ?? false) && calls.cameraOn
        ZStack {
            LinearGradient(colors: [p.accent.opacity(0.55), Color(hex: "#0b0d14")], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
            if let c, calls.phase != .incoming || c.outgoing {
                CallWebView(engine: calls.engine).ignoresSafeArea()
                    .opacity(c.video ? 1 : 0.02)
            }
            VStack(spacing: 14) {
                Spacer().frame(height: 40)
                if !(c?.video ?? false) || calls.phase != .active {
                    Group {
                        if let person { ContactAvatar(person: person, size: 118) } else { TakoAIAvatar(size: 118) }
                    }
                    .shadow(color: .black.opacity(0.3), radius: 18, y: 8)
                }
                Text(person?.display ?? TL("Contact", "Contact"))
                    .font(.tako(.title, weight: .bold)).foregroundStyle(.white)
                    .shadow(color: .black.opacity(videoLive ? 0.6 : 0), radius: 6)
                status.font(.tako(.subheadline, weight: .semibold)).foregroundStyle(.white.opacity(0.85))
                    .shadow(color: .black.opacity(videoLive ? 0.6 : 0), radius: 6)
                Button { showInfo = true } label: {
                    Label(TL("Chiffré de bout en bout", "End-to-end encrypted"), systemImage: "lock.fill")
                        .font(.tako(.caption, weight: .bold)).foregroundStyle(.white.opacity(0.9))
                        .padding(.horizontal, 12).padding(.vertical, 6)
                }
                .buttonStyle(.plain)
                .glassEffect(.regular.interactive(), in: Capsule())
                Spacer()
                if let code = calls.safetyCode, calls.phase == .active {
                    VStack(spacing: 2) {
                        Text(code).font(.system(size: 22))
                        Text(TL("Code de sécurité : le même chez vous deux", "Security code: the same on both phones"))
                            .font(.tako(.caption2)).foregroundStyle(.white.opacity(0.8))
                    }
                    .padding(.horizontal, 14).padding(.vertical, 8)
                    .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                controls.padding(.bottom, 26)
            }
            .padding(.horizontal, 24)
        }
        .preferredColorScheme(.dark)
        .sheet(isPresented: $showInfo) { info }
        .statusBarHidden(videoLive && calls.phase == .active)
    }

    @ViewBuilder private var status: some View {
        switch calls.phase {
        case .outgoing: Text(TL("Préparation de l'appel…", "Setting up the call…"))
        case .ringing: Text(TL("Ça sonne…", "Ringing…"))
        case .incoming: Text((calls.call?.video ?? false) ? TL("Appel vidéo entrant", "Incoming video call") : TL("Appel vocal entrant", "Incoming voice call"))
        case .connecting: Text(TL("Connexion chiffrée…", "Encrypted connection…"))
        case .active:
            if let s = calls.startedAt {
                TimelineView(.periodic(from: s, by: 1)) { ctx in
                    let t = Int(ctx.date.timeIntervalSince(s))
                    Text(String(format: "%02d:%02d", t / 60, t % 60)).monospacedDigit()
                }
            }
        case .ended(let r): Text(r)
        case .idle: Text("")
        }
    }

    @ViewBuilder private var controls: some View {
        let video = calls.call?.video ?? false
        if calls.phase == .incoming {
            HStack(spacing: 70) {
                round("phone.down.fill", label: TL("Refuser", "Decline"), fill: .red) { calls.decline() }
                round(video ? "video.fill" : "phone.fill", label: TL("Accepter", "Accept"), fill: .green) { calls.accept() }
            }
        } else if case .ended = calls.phase {
            EmptyView()
        } else {
            GlassEffectContainer(spacing: 18) {
                HStack(spacing: 18) {
                    round(calls.muted ? "mic.slash.fill" : "mic.fill", label: calls.muted ? TL("Réactiver le micro", "Unmute") : TL("Couper le micro", "Mute"),
                          on: calls.muted) { calls.toggleMute() }
                    if video {
                        round(calls.cameraOn ? "video.fill" : "video.slash.fill", label: TL("Caméra", "Camera"), on: !calls.cameraOn) { calls.toggleCamera() }
                        round("arrow.triangle.2.circlepath.camera.fill", label: TL("Changer de caméra", "Switch camera")) { calls.flipCamera() }
                    } else {
                        round("speaker.wave.2.fill", label: TL("Haut-parleur", "Speaker"), on: calls.speaker) { calls.toggleSpeaker() }
                    }
                    round("phone.down.fill", label: TL("Raccrocher", "Hang up"), fill: .red) { calls.hangUp() }
                }
            }
        }
    }

    private func round(_ icon: String, label: String, fill: Color? = nil, on: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 24, weight: .semibold))
                .foregroundStyle(on ? Color.black : .white)
                .frame(width: 66, height: 66)
                .background(Circle().fill(fill ?? (on ? Color.white : Color.clear)))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .glassEffect(fill == nil && !on ? .regular.interactive() : .identity, in: Circle())
        .accessibilityLabel(label)
    }

    private var info: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text(TL("L'appel passe directement d'un iPhone à l'autre (WebRTC) et il est chiffré de bout en bout (DTLS-SRTP). Les clés de l'appel sont échangées dans votre discussion TakoApp, elle-même chiffrée : personne, pas même TakoLogs, ne peut écouter ni voir l'appel.",
                            "The call goes straight from one iPhone to the other (WebRTC) and is end-to-end encrypted (DTLS-SRTP). Call keys are exchanged in your TakoApp chat, which is itself encrypted: nobody, not even TakoLogs, can listen to or watch the call."))
                    Text(TL("Le code de sécurité (4 emojis) est calculé à partir des clés de l'appel. S'il est identique sur vos deux écrans, personne ne s'est glissé entre vous.",
                            "The security code (4 emojis) is computed from the call keys. If it matches on both screens, nobody is in between."))
                    Text(TL("Bon à savoir : en appel direct, ton correspondant peut voir l'adresse IP de ta connexion. Sur certains réseaux (4G, Wi-Fi d'entreprise ou d'hôtel), l'appel direct peut être bloqué ; il n'y a pas encore de serveur relais. Garde l'app ouverte pendant l'appel.",
                            "Good to know: in a direct call, the other person can see your connection's IP address. Some networks (mobile data, corporate or hotel Wi-Fi) can block direct calls; there's no relay server yet. Keep the app open during the call."))
                        .foregroundStyle(p.secondary)
                }
                .font(.tako(.callout))
                .padding(20)
            }
            .navigationTitle(TL("Appels chiffrés", "Encrypted calls"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(TL("OK", "OK")) { showInfo = false } } }
        }
        .presentationDetents([.medium, .large])
    }
}

private struct TakoCallsModifier: ViewModifier {
    @ObservedObject private var calls = CallCenter.shared
    func body(content: Content) -> some View {
        content.fullScreenCover(isPresented: Binding(get: { calls.call != nil }, set: { if !$0 && calls.call != nil { calls.hangUp() } })) {
            CallScreen()
        }
    }
}

extension View {
    /// 60.0 : écran d'appel TakoApp (entrant ou sortant), par-dessus toute l'app.
    func takoCalls() -> some View { modifier(TakoCallsModifier()) }
}
