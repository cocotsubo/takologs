import SwiftUI
import UserNotifications

// MARK: - 51.9.1 : présentation animée de l'app
//
// 51.9.2 : la cloche du logo est au milieu de l'écran, comme sur takologs.com/app (voir CurveJourney.swift).
// Chaque étape est un arrêt sur la courbe : le point s'y pose, puis on découvre la fonction et on la règle.
// Rejouable depuis Réglages.

@MainActor
enum AppTour {
    private static let key = "takologs-tour-version"
    /// Version de la présentation : l'incrémenter rejoue la visite après une mise à jour.
    static let version = 4   // 60.0 : vocaux, sessions envoyées, appels, fonds, Salon, raccourcis, thèmes, encyclopédie

    static var shouldShow: Bool { UserDefaults.standard.integer(forKey: key) < version }
    static func markSeen() { UserDefaults.standard.set(version, forKey: key) }
    static func replay() { UserDefaults.standard.set(0, forKey: key) }
}

extension Notification.Name {
    static let takoReplayTour = Notification.Name("takologs-replay-tour")
    /// 51.9.2 : revoir l'introduction du premier lancement.
    static let takoReplayIntro = Notification.Name("takologs-replay-intro")
}

/// Courbe qui se déroule : délai, montée, pic, descente — la même forme que les courbes de session.
struct TourCurve: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        let w = r.width, h = r.height
        p.move(to: CGPoint(x: 0, y: h))
        p.addLine(to: CGPoint(x: w * 0.12, y: h))
        p.addCurve(to: CGPoint(x: w * 0.42, y: h * 0.16),
                   control1: CGPoint(x: w * 0.24, y: h * 0.95), control2: CGPoint(x: w * 0.3, y: h * 0.2))
        p.addCurve(to: CGPoint(x: w * 0.62, y: h * 0.3),
                   control1: CGPoint(x: w * 0.5, y: h * 0.12), control2: CGPoint(x: w * 0.55, y: h * 0.3))
        p.addCurve(to: CGPoint(x: w, y: h * 0.86),
                   control1: CGPoint(x: w * 0.78, y: h * 0.3), control2: CGPoint(x: w * 0.88, y: h * 0.84))
        return p
    }
}

struct AppTourView: View {
    var onFinish: () -> Void

    @EnvironmentObject private var theme: ThemeStore
    @EnvironmentObject private var planner: NotificationPlanner
    @EnvironmentObject private var router: Router
    @Environment(\.palette) private var p
    @ObservedObject private var shop = ThemeShop.shared
    @State private var step = 0
    @State private var notifOK = false
    @State private var showWallpapers = false

    private struct Stage {
        var icon: String
        var title: String
        var text: String
        /// Image du catalogue (modèle) à la place du symbole, pour l'icône TakoApp.
        var asset: String? = nil
        /// Nom court affiché sur l'arrêt de la courbe.
        var label: String? = nil
    }

    // 60.0 : les nouveautés de la version, dans l'ordre où on les utilise.
    private var stages: [Stage] {
        [
            .init(icon: "sparkles", title: TL("Bienvenue dans la 60.0", "Welcome to 60.0"),
                  text: TL("TakoApp devient un vrai espace : vocaux, sessions envoyées en un geste, appels chiffrés, fonds d'écran et un Salon public. Suis la courbe : chaque arrêt est une nouveauté.",
                           "TakoApp becomes a real space: voice messages, sessions sent in one tap, encrypted calls, wallpapers and a public Salon. Follow the curve: every stop is something new."),
                  label: "60.0"),
            .init(icon: "mic.fill", title: TL("Messages vocaux", "Voice messages"),
                  text: TL("Touche le micro dans une discussion : un vocal de deux minutes au plus, avec sa forme d'onde, la lecture en 1×, 1,5× ou 2×, et un geste pour avancer. Il est chiffré de bout en bout comme le reste.",
                           "Tap the mic in a chat: a voice message up to two minutes, with its waveform, 1×, 1.5× or 2× playback, and a tap to skip ahead. It's end-to-end encrypted like everything else."),
                  label: TL("Vocaux", "Voice")),
            .init(icon: "paperplane.fill", title: TL("Envoyer une session", "Send a session"),
                  text: TL("Depuis une discussion (« Partager une session ») ou depuis la session elle-même (le bouton avion). Des suggestions classent d'abord tes contacts habituels ; tu choisis d'inclure les doses ou non, et tu peux en envoyer à plusieurs.",
                           "From a chat (\"Share a session\") or from the session itself (the paper-plane button). Suggestions rank your usual contacts first; you choose whether to include doses, and you can send to several people."),
                  label: TL("Sessions", "Sessions")),
            .init(icon: "phone.fill", title: TL("Appels chiffrés", "Encrypted calls"),
                  text: TL("Appel vocal ou vidéo d'un iPhone à l'autre, chiffré de bout en bout, avec un code de 4 emojis à comparer. Il faut un pseudo et garder l'app ouverte ; sur certains réseaux, l'appel direct peut être bloqué.",
                           "Voice or video call from one iPhone to another, end-to-end encrypted, with a 4-emoji code to compare. You need a username and the app open; on some networks the direct call may be blocked."),
                  label: TL("Appels", "Calls")),
            .init(icon: "photo.artframe", title: TL("Fonds d'écran", "Wallpapers"),
                  text: TL("Un fond pour toutes tes discussions ou pour une seule : motifs, dégradés, couleurs unies, ou ta propre photo (qui reste sur ton iPhone). L'en-tête flotte maintenant dans des bulles Liquid Glass, sans bande en haut.",
                           "A wallpaper for all your chats or just one: patterns, gradients, solid colours, or your own photo (which stays on your iPhone). The header now floats in Liquid Glass bubbles, with no band on top."),
                  label: TL("Fonds", "Wallpapers")),
            .init(icon: "person.3.fill", title: TL("Le Salon", "The Salon"),
                  text: TL("Un fil public où chacun partage une photo, un texte, une session (sans doses par défaut), un temps fort ou un trophée. On aime, on signale, on masque un auteur ; trois signalements masquent une publication en attendant l'équipe.",
                           "A public feed where everyone shares a photo, a text, a session (no doses by default), a highlight or a trophy. Like, report, hide an author; three reports hide a post until the team reviews it."),
                  label: TL("Salon", "Salon")),
            .init(icon: "bubble.left.and.text.bubble.right.fill", title: TL("Raccourcis et alertes", "Shortcuts and alerts"),
                  text: TL("Tes contacts en un geste : un bloc sur l'accueil, l'appui long sur l'icône de l'app, et un widget. Et la cloche d'une session partagée te prévient à chaque prise ajoutée par un autre membre.",
                           "Your contacts in one tap: a home block, the long-press on the app icon, and a widget. And a shared session's bell alerts you each time another member adds a dose."),
                  label: TL("Raccourcis", "Shortcuts")),
            .init(icon: "paintpalette.fill", title: TL("Nouveaux thèmes", "New themes"),
                  text: TL("Léopard, Encyclopédie, Archives, Futuriste (l'app devient transparente et épurée) et Rétro 1 bit. Les thèmes fantaisie se débloquent avec un trophée ou un achat unique.",
                           "Leopard, Encyclopedia, Archives, Futuristic (the app turns transparent and minimal) and 1-bit Retro. Fantasy themes unlock with a trophy or a one-time purchase."),
                  label: TL("Thèmes", "Themes")),
            .init(icon: "clock.arrow.2.circlepath", title: TL("Logs plus rapides", "Faster logging"),
                  text: TL("Reloguer la dernière prise ou une habituelle en un appui, des prises sur un intervalle (21 h → 21 h 30), des cafés par marque et par mg, des options pour le cannabis, et des médicaments en plus.",
                           "Re-log the last dose or a usual one in a tap, doses over a time span (9 pm → 9:30 pm), coffees by brand and mg, cannabis options, and more medications."),
                  label: TL("Logs", "Logs")),
            .init(icon: "atom", title: TL("Une encyclopédie plus riche", "A richer encyclopedia"),
                  text: TL("Chaque substance a sa propre courbe, d'après les durées par voie de PsychonautWiki, et sa molécule animée en haut à droite de la fiche. Les articles se lisent en blocs numérotés.",
                           "Each substance has its own curve, from PsychonautWiki's per-route durations, and its animated molecule at the top right of the page. Articles read in numbered blocks."),
                  label: TL("Encyclopédie", "Encyclopedia")),
            .init(icon: "bell.badge.fill", title: TL("Les alertes", "Alerts"),
                  text: TL("Messages, vocaux, appels qui sonnent, prises d'une session suivie : autorise les notifications pour ne rien manquer. Le contenu n'apparaît jamais si tu l'as masqué.",
                           "Messages, voice notes, ringing calls, doses in a followed session: allow notifications to miss nothing. Content never shows if you've hidden it."),
                  label: TL("Alertes", "Alerts")),
            .init(icon: "heart.text.square.fill", title: TL("C'est à toi", "It's yours"),
                  text: TL("TakoLogs n'encourage rien : il note, il prévient, il aide à ralentir. En cas de malaise, appelle le 15 ou le 112.",
                           "TakoLogs encourages nothing: it logs, it warns, it helps you slow down. In an emergency call your local number."),
                  label: TL("C'est à toi", "It's yours")),
        ]
    }

    var body: some View {
        CurveJourneyScaffold(
            stops: stages.map { JourneyStop(icon: $0.icon, label: $0.label ?? $0.title, asset: $0.asset) },
            step: $step,
            header: { i in
                VStack(alignment: .leading, spacing: 10) {
                    Text(stages[i].title).font(.tako(.largeTitle, weight: .bold)).fixedSize(horizontal: false, vertical: true)
                    Text(stages[i].text).font(.tako(.body)).foregroundStyle(p.secondary).fixedSize(horizontal: false, vertical: true)
                }
            },
            controls: { i in control(i) },
            footer: { footer })
        .takoScreen()
        .sheet(isPresented: $showWallpapers) { ChatWallpaperPicker(peer: nil, peerName: nil) }
        .onAppear {
            #if DEBUG
            // Captures : `-tlTourStep 6` ouvre directement une étape.
            let a = ProcessInfo.processInfo.arguments
            if let i = a.firstIndex(of: "-tlTourStep"), i + 1 < a.count, let n = Int(a[i + 1]) { step = min(n, stages.count - 1) }
            // `-tlTourAuto` : avance seule toutes les 4 s, pour filmer le trajet sur la courbe.
            if a.contains("-tlTourAuto") {
                Timer.scheduledTimer(withTimeInterval: 4, repeats: true) { t in
                    Task { @MainActor in if step < stages.count - 1 { step += 1 } else { t.invalidate() } }
                }
            }
            #endif
        }
    }

    /// Ferme la présentation puis ouvre une page.
    private func leave(_ then: () -> Void) {
        AppTour.markSeen(); onFinish(); then()
    }

    @ViewBuilder private func control(_ i: Int) -> some View {
        switch i {
        case 1, 2:
            Button { leave { router.open(.messages) } } label: {
                Label(TL("Ouvrir TakoApp", "Open TakoApp"), systemImage: "arrow.right.circle.fill").frame(maxWidth: .infinity)
            }
            .buttonStyle(.glass)
        case 3:
            TakoAppSetupCard(onSignIn: { leave { router.open(.accountHub) } },
                             onContacts: { leave { router.open(.contacts) } })
        case 4:
            Button { showWallpapers = true } label: {
                Label(TL("Choisir un fond d'écran", "Choose a wallpaper"), systemImage: "photo.artframe").frame(maxWidth: .infinity)
            }
            .buttonStyle(.glass)
        case 5:
            Button { leave { router.open(.salon) } } label: {
                Label(TL("Découvrir le Salon", "Discover the Salon"), systemImage: "person.3.fill").frame(maxWidth: .infinity)
            }
            .buttonStyle(.glass)
        case 6:
            Button { leave { router.open(.contacts) } } label: {
                Label(TL("Mes contacts", "My contacts"), systemImage: "person.2.fill").frame(maxWidth: .infinity)
            }
            .buttonStyle(.glass)
        case 7:
            FantasyThemePicker()
            AccentPickerRow()
        case 8:
            Button { leave { router.tab = .home } } label: {
                Label(TL("Créer une action rapide", "Create a quick action"), systemImage: "plus.circle.fill").frame(maxWidth: .infinity)
            }
            .buttonStyle(.glass)
        case 9:
            Button { leave { router.tab = .substances } } label: {
                Label(TL("Ouvrir l'encyclopédie", "Open the encyclopedia"), systemImage: "books.vertical.fill").frame(maxWidth: .infinity)
            }
            .buttonStyle(.glass)
        case 10:
            Button {
                Task {
                    notifOK = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
                }
            } label: {
                Label(notifOK ? TL("Notifications activées", "Notifications on") : TL("Autoriser les notifications", "Allow notifications"),
                      systemImage: notifOK ? "checkmark.circle.fill" : "bell.fill").frame(maxWidth: .infinity)
            }
            .buttonStyle(.glass).disabled(notifOK)
        default:
            EmptyView()
        }
    }

    private var footer: some View {
        HStack(spacing: 12) {
            Button(TL("Passer", "Skip")) { AppTour.markSeen(); onFinish() }
                .font(.tako(.footnote)).foregroundStyle(p.secondary)
            Spacer()
            if step > 0 {
                Button { step -= 1 } label: { Image(systemName: "chevron.left").frame(width: 30, height: 30) }
                    .buttonStyle(.glass)
                    .accessibilityLabel(TL("Étape précédente", "Previous step"))
            }
            Button {
                if step < stages.count - 1 { step += 1 }
                else { AppTour.markSeen(); onFinish() }
            } label: {
                Text(step < stages.count - 1 ? TL("Suivant", "Next") : TL("C'est parti", "Let's go"))
                    .font(.tako(.headline)).padding(.horizontal, 20).padding(.vertical, 4)
            }
            .buttonStyle(.borderedProminent).tint(p.accent)
        }
        .padding(.horizontal, 24).padding(.bottom, 20).padding(.top, 6)
    }
}

/// Palette d'accent compacte, réutilisée par la présentation.
struct AccentPickerRow: View {
    @EnvironmentObject private var theme: ThemeStore
    @Environment(\.palette) private var p
    private let hues: [Double] = [30, 12, 45, 150, 195, 225, 265, 310, 345, 0]

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(hues, id: \.self) { h in
                    Button {
                        withAnimation { theme.settings.hue = h; theme.settings.accentHex = nil }
                        Haptics.tap()
                    } label: {
                        Circle().fill(Color(hue: h / 360, saturation: h == 0 ? 0 : 0.6, brightness: 0.85))
                            .frame(width: 40, height: 40)
                            .overlay(Circle().stroke(p.foreground.opacity(0.25), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 4)
        }
        .scrollClipDisabled()
    }
}
