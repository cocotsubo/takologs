import SwiftUI
import CryptoKit
import UserNotifications

// MARK: - Espace développeur (51.2.1)
//
// Débloqué en écrivant le code à TakoAI. Le code n'est pas stocké en clair : on compare son empreinte SHA-256.
// Ce n'est pas une barrière de sécurité (tout tourne sur l'appareil) : l'espace ne contient que des outils
// de diagnostic et rien qui donne accès à des données d'autres personnes.

extension DevMode {
    private static let digest = "1cabe64fc1c4fafcb477f3cbf1b47e54237498ceead3ef8429fff858e5dcebb1"

    static func matches(_ text: String) -> Bool {
        let h = SHA256.hash(data: Data(text.trimmingCharacters(in: .whitespacesAndNewlines).utf8))
        return h.map { String(format: "%02x", $0) }.joined() == digest
    }
}

struct DeveloperView: View {
    @EnvironmentObject private var journal: JournalStore
    @EnvironmentObject private var catalog: Catalog
    @EnvironmentObject private var profile: ProfileStore
    @EnvironmentObject private var theme: ThemeStore
    @ObservedObject private var s = AppSettings.shared
    @AppStorage(DevMode.key) private var devUnlocked = false
    @ObservedObject private var live = LiveConfig.shared
    @Environment(\.palette) private var p
    @Environment(\.dismiss) private var dismiss

    @State private var pending = 0
    @State private var ping: String = "–"
    @State private var defaultsDump = ""
    @State private var copied = false

    private var version: String {
        let i = Bundle.main.infoDictionary
        return "\(i?["CFBundleShortVersionString"] as? String ?? "?") (\(i?["CFBundleVersion"] as? String ?? "?"))"
    }

    var body: some View {
        SettingsPage(kicker: TL("Développeur", "Developer"), title: TL("Espace développeur", "Developer space"), icon: "hammer.fill") {
            SCard(title: TL("Diagnostic", "Diagnostics")) {
                info("Version", version)
                info("iOS", UIDevice.current.systemVersion)
                info(TL("Appareil", "Device"), UIDevice.current.model)
                info(TL("Thème", "Theme"), theme.settings.fantasy ?? "classic")
                info(TL("Stockage", "Storage"), s.v.storageMode)
                info(TL("Sessions", "Sessions"), "\(journal.db.experiences.count)")
                info(TL("Prises", "Doses"), "\(journal.db.experiences.reduce(0) { $0 + $1.ingestions.count })")
                info(TL("Substances au catalogue", "Catalog substances"), "\(catalog.substances.count)")
                info(TL("Notifications en attente", "Pending notifications"), "\(pending)")
                info(TL("Serveur", "Server"), ServerConfig.baseURL.absoluteString)
                info(TL("Latence serveur", "Server latency"), ping)
                Button { Task { await measurePing() } } label: { Label(TL("Tester le serveur", "Test server"), systemImage: "antenna.radiowaves.left.and.right") }
                    .buttonStyle(.glass)
            }

            // 51.4 : réservé au propriétaire (vérifié par le serveur) + réglages de l'app et du site.
            SCard(title: TL("Propriétaire de TakoLogs", "TakoLogs owner")) {
                NavigationLink { AdminConsoleView() } label: {
                    Label(TL("Console admin : SEO, annonces, newsletter, injection de code, app en direct", "Admin console: SEO, announcements, newsletter, code injection, live app"), systemImage: "server.rack")
                }
                Text(TL("Chaque action est vérifiée par le serveur : seuls tes comptes propriétaires peuvent modifier le site et l’app en direct.",
                        "Every action is checked by the server: only your owner accounts can change the site and the live app."))
                    .font(.tako(.caption)).foregroundStyle(p.secondary)
            }

            SCard(title: TL("App en direct (reçu)", "Live app (received)")) {
                info(TL("Dernière lecture", "Last fetch"), live.loadedAt.map { L10n.shared.timeString($0) } ?? "–")
                Text(live.prettyJSON).font(.system(.caption2, design: .monospaced)).textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button { Task { await live.refresh() } } label: { Label(TL("Relire la configuration", "Reload configuration"), systemImage: "arrow.clockwise") }
            }

            SCard(title: TL("Réglages de test", "Test settings")) {
                Toggle(TL("Mode démonstration", "Demo mode"), isOn: Binding(get: { s.v.demoMode }, set: { on in s.v.demoMode = on; journal.setDemo(on) }))
                Toggle(TL("Rejouer l’animation de lancement", "Replay launch animation"), isOn: $s.v.launchIntro)
                Button { UserDefaults.standard.removeObject(forKey: "takologs-live-banner-dismissed") } label: {
                    Label(TL("Réafficher le bandeau d’annonce", "Show the announcement banner again"), systemImage: "megaphone")
                }
                Button { UserDefaults.standard.removeObject(forKey: "takologs-newsletter-email") } label: {
                    Label(TL("Oublier l’abonnement newsletter (test)", "Forget newsletter subscription (test)"), systemImage: "envelope.badge")
                }
            }

            SCard(title: TL("Outils", "Tools")) {
                Button { profile.onboardingDone = false } label: { Label(TL("Revoir l'accueil (onboarding)", "Replay onboarding"), systemImage: "arrow.uturn.backward") }
                Button { DangerFlash.trigger(force: true) } label: { Label(TL("Tester le clignotement danger", "Test danger flash"), systemImage: "bolt.trianglebadge.exclamationmark") }
                Button {
                    URLCache.shared.removeAllCachedResponses()
                    try? FileManager.default.contentsOfDirectory(at: FileManager.default.temporaryDirectory, includingPropertiesForKeys: nil)
                        .forEach { try? FileManager.default.removeItem(at: $0) }
                } label: { Label(TL("Vider les caches", "Clear caches"), systemImage: "trash") }
                Button {
                    Task {
                        let c = UNUserNotificationCenter.current()
                        let content = UNMutableNotificationContent()
                        content.title = "TakoLogs"
                        content.body = TL("Notification de test (urgente si activée).", "Test notification (urgent if enabled).")
                        content.interruptionLevel = NotificationPlanner.upgraded(.active, id: "mix")
                        try? await c.add(UNNotificationRequest(identifier: "dev-test", content: content, trigger: UNTimeIntervalNotificationTrigger(timeInterval: 5, repeats: false)))
                    }
                } label: { Label(TL("Notification de test dans 5 s", "Test notification in 5 s"), systemImage: "bell.badge") }
            }

            SCard(title: TL("Réglages internes", "Internal settings")) {
                Button { defaultsDump = dumpDefaults() } label: { Label(TL("Afficher les préférences", "Show preferences"), systemImage: "list.bullet.rectangle") }
                if !defaultsDump.isEmpty {
                    ScrollView(.horizontal) {
                        Text(defaultsDump).font(.system(.caption2, design: .monospaced)).textSelection(.enabled)
                    }
                    .frame(maxHeight: 260)
                    Button {
                        UIPasteboard.general.string = defaultsDump
                        copied = true
                    } label: { Label(copied ? TL("Copié", "Copied") : TL("Copier", "Copy"), systemImage: "doc.on.doc") }
                }
            }

            Button(role: .destructive) {
                devUnlocked = false
                dismiss()
            } label: { Label(TL("Verrouiller l'espace développeur", "Lock developer space"), systemImage: "lock.fill").frame(maxWidth: .infinity) }
                .buttonStyle(.glass)
        }
        .task {
            pending = await UNUserNotificationCenter.current().pendingNotificationRequests().count
        }
    }

    private func info(_ k: String, _ v: String) -> some View {
        HStack {
            Text(k).font(.tako(.subheadline))
            Spacer()
            Text(v).font(.system(.footnote, design: .monospaced)).foregroundStyle(p.secondary).lineLimit(1).truncationMode(.middle)
        }
    }

    private func measurePing() async {
        ping = "…"
        let start = Date()
        var req = URLRequest(url: ServerConfig.baseURL)
        req.httpMethod = "HEAD"
        req.timeoutInterval = 8
        do {
            let (_, resp) = try await URLSession.shared.data(for: req)
            let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
            ping = "\(Int(Date().timeIntervalSince(start) * 1000)) ms · HTTP \(code)"
        } catch {
            ping = TL("injoignable", "unreachable")
        }
    }

    /// Préférences de l'app, sans les valeurs sensibles (jetons, codes, clés).
    private func dumpDefaults() -> String {
        let all = UserDefaults.standard.dictionaryRepresentation()
        let hidden = ["token", "pass", "code", "secret", "key", "pin"]
        return all.keys.filter { $0.hasPrefix("takologs") }.sorted().map { k in
            let v = hidden.contains(where: { k.lowercased().contains($0) }) ? "••••" : String(describing: all[k] ?? "").prefix(80)
            return "\(k) = \(v)"
        }.joined(separator: "\n")
    }
}
