import SwiftUI
import UIKit
import UserNotifications
import PhotosUI

// MARK: - 51.9.2 : présentation de Tako AI et de ses réglages
//
// Affichée au premier lancement (OnboardingView) et dans la présentation de la mise à jour (AppTourView).
// Les deux interrupteurs sont ceux de Réglages › Confidentialité (AppLock.prefs) : on les règle ici, sans détour.

struct TakoAISetupCard: View {
    /// Si présent, affiche « Essayer Tako AI » avec une question d'exemple.
    var onTry: ((String) -> Void)? = nil

    @ObservedObject private var lock = AppLock.shared
    @Environment(\.palette) private var p

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                TakoAIAvatar(size: 52)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Tako AI").font(.tako(.headline))
                    Text(TL("Épinglé en haut de TakoApp", "Pinned at the top of TakoApp"))
                        .font(.tako(.caption)).foregroundStyle(p.secondary)
                }
                Spacer()
            }

            VStack(alignment: .leading, spacing: 9) {
                feature("text.bubble.fill", TL("Pose tes questions : effets, durées, mélanges à risque, gestes qui protègent.",
                                               "Ask anything: effects, durations, risky mixes, safer-use tips."))
                feature("plus.circle.fill", TL("Ajoute une prise en l'écrivant, par exemple « 100 mg de MDMA ».",
                                               "Log a dose by typing it, for example “100 mg of MDMA”."))
                feature("camera.fill", TL("Envoie une photo : il donne une estimation grossière de la quantité. Seule une balance au milligramme est fiable.",
                                          "Send a photo: it gives a rough estimate of the amount. Only a milligram scale is reliable."))
                feature("paintbrush.fill", TL("Règle l'app en une phrase : « mets l'app en violet ».",
                                              "Set the app up in one sentence: “make the app purple”."))
            }

            Divider()

            Text(TL("Ce que Tako AI peut voir", "What Tako AI can see"))
                .font(.tako(.subheadline, weight: .bold))
            Toggle(isOn: $lock.prefs.aiSharesProfile) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(TL("Mon profil", "My profile")).font(.tako(.subheadline))
                    Text(TL("Prénom, poids, taille, âge, tolérances, traitements : des réponses adaptées à toi.",
                            "First name, weight, height, age, tolerances, medication: answers tailored to you."))
                        .font(.tako(.caption)).foregroundStyle(p.secondary)
                }
            }
            Toggle(isOn: $lock.prefs.aiSharesJournal) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(TL("Ma session et mon journal récent", "My session and recent journal")).font(.tako(.subheadline))
                    Text(TL("Pour répondre à « où j'en suis ? » et repérer un mélange risqué.",
                            "To answer “where am I at?” and spot a risky mix."))
                        .font(.tako(.caption)).foregroundStyle(p.secondary)
                }
            }
            .tint(p.accent)
            Text(TL("Tes questions partent au service Tako AI pour obtenir une réponse. Le profil et le journal ne sont joints que si tu l'autorises ici. Tu peux changer d'avis dans Réglages › Confidentialité.",
                    "Your questions go to the Tako AI service to get an answer. Your profile and journal are only attached if you allow it here. You can change your mind in Settings › Privacy."))
                .font(.tako(.caption)).foregroundStyle(p.secondary)

            if let onTry {
                Button { onTry(TL("MDMA et alcool, c’est risqué ?", "Is MDMA with alcohol risky?")) } label: {
                    Label(TL("Essayer Tako AI", "Try Tako AI"), systemImage: "sparkles").frame(maxWidth: .infinity)
                }
                .buttonStyle(.glassProminent).tint(p.accent)
            }
        }
        .tint(p.accent)
        .padding(16)
        .glassCard(radius: 22)
    }

    private func feature(_ icon: String, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: icon).foregroundStyle(p.accent).frame(width: 20)
            Text(text).font(.tako(.footnote)).fixedSize(horizontal: false, vertical: true)
        }
    }
}

// MARK: - 51.9.2 : vitrine de TakoApp (présentation de la mise à jour et premier lancement)

/// Aperçu d'une discussion TakoApp (bulles en Liquid Glass aux couleurs du thème) et ses fonctions.
struct TakoAppShowcase: View {
    @Environment(\.palette) private var p
    @State private var shown = 0

    private struct Line { var mine: Bool; var text: String; var time: String; var reaction: String? = nil }
    private var lines: [Line] {
        [
            Line(mine: false, text: TL("Tu rentres comment ce soir ?", "How are you getting home tonight?"), time: "23:41"),
            Line(mine: true, text: TL("Avec Léa, je t'écris en arrivant 🙏", "With Léa, I'll text you when I'm home 🙏"), time: "23:42", reaction: "❤️"),
            Line(mine: false, text: TL("Je vois ta session en direct. Pense à boire de l'eau 💧", "I can see your live session. Remember to drink water 💧"), time: "23:44"),
        ]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            chatPreview
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                tile("lock.fill", TL("Chiffré de bout en bout", "End-to-end encrypted"), TL("Clés de 256 bits, jamais sur le serveur", "256-bit keys, never on the server"))
                tile("photo.on.rectangle.angled", TL("Photos et fichiers", "Photos and files"), TL("Chiffrés eux aussi, 600 Ko max", "Encrypted too, 600 KB max"))
                tile("face.smiling", TL("Réactions", "Reactions"), TL("Appui long, ou double-toucher pour ❤️", "Long press, or double-tap for ❤️"))
                tile("checkmark.message.fill", TL("Accusés de lecture", "Read receipts"), TL("✓ envoyé, ✓✓ lu", "✓ sent, ✓✓ read"))
                tile("bell.badge.fill", TL("Notifications", "Notifications"), TL("Aperçu déchiffré sur ton iPhone", "Preview decrypted on your iPhone"))
                tile("dot.radiowaves.left.and.right", TL("Session en direct", "Live session"), TL("Suis la session partagée d'un proche", "Follow a friend's shared session"))
            }
        }
        .task {
            // Les bulles arrivent une à une, comme une vraie discussion.
            shown = 0
            for i in 1...lines.count {
                try? await Task.sleep(for: .milliseconds(i == 1 ? 350 : 750))
                withAnimation(.spring(duration: 0.45)) { shown = i }
            }
        }
    }

    private var chatPreview: some View {
        VStack(spacing: 8) {
            HStack(spacing: 10) {
                ZStack {
                    Circle().fill(LinearGradient(colors: [p.accent, p.accent.opacity(0.6)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    Image("TabTakoApp").renderingMode(.template).resizable().scaledToFit().frame(width: 20, height: 20)
                        .foregroundStyle(ChatInk.on(p.accent, dark: false))
                }
                .frame(width: 34, height: 34)
                VStack(alignment: .leading, spacing: 0) {
                    Text(ChatStore.appName).font(.tako(.subheadline, weight: .bold))
                    Label(TL("chiffré de bout en bout", "end-to-end encrypted"), systemImage: "lock.fill")
                        .font(.tako(.caption2)).foregroundStyle(p.secondary)
                }
                Spacer()
            }
            .padding(.bottom, 4)
            ForEach(Array(lines.prefix(shown).enumerated()), id: \.offset) { _, l in
                bubble(l).transition(.move(edge: .bottom).combined(with: .opacity))
            }
            if shown < lines.count {
                HStack { TypingDots(color: p.secondary).padding(.horizontal, 14).padding(.vertical, 10).chatGlass(Capsule()); Spacer() }
            }
        }
        .padding(12)
        .frame(minHeight: 250, alignment: .top)
        .background(ChatWallpaper(accent: p.accent, dark: p.isDark).clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous)))
        .glassCard(radius: 24)
    }

    private func bubble(_ l: Line) -> some View {
        let ink: Color = l.mine ? ChatInk.on(p.accent, dark: p.isDark) : p.foreground
        let w = BubbleShape.tailWidth
        return HStack(alignment: .bottom, spacing: 0) {
            if l.mine { Spacer(minLength: 40) }
            VStack(alignment: .trailing, spacing: 2) {
                Text(l.text).font(.tako(.footnote)).foregroundStyle(ink).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 3) {
                    Text(l.time).font(.system(size: 10)).foregroundStyle(ink.opacity(0.7))
                    if l.mine { ReadTicks(read: true, color: ink.opacity(0.7), readColor: ChatInk.isDarkInk(on: p.accent, dark: p.isDark) ? Color(hex: "#0A5E8C") : Color(hex: "#9BE1FF")) }
                }
            }
            .padding(.horizontal, 10).padding(.vertical, 7)
            .padding(.leading, l.mine ? 0 : w).padding(.trailing, l.mine ? w : 0)
            .chatGlass(BubbleShape(mine: l.mine, tail: true), tint: l.mine ? p.accent.opacity(p.isDark ? 0.85 : 0.8) : nil)
            .overlay(alignment: l.mine ? .bottomTrailing : .bottomLeading) {
                if let r = l.reaction {
                    Text(r).font(.system(size: 12)).padding(.horizontal, 6).padding(.vertical, 2)
                        .chatGlass(Capsule()).offset(x: l.mine ? -(w + 6) : (w + 6), y: 14)
                }
            }
            .padding(.bottom, l.reaction == nil ? 0 : 14)
            if !l.mine { Spacer(minLength: 40) }
        }
    }

    private func tile(_ icon: String, _ title: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Image(systemName: icon).font(.system(size: 18, weight: .semibold)).foregroundStyle(p.accent)
            Text(title).font(.tako(.footnote, weight: .bold)).fixedSize(horizontal: false, vertical: true)
            Text(detail).font(.tako(.caption2)).foregroundStyle(p.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, minHeight: 92, alignment: .topLeading)
        .padding(12)
        .glassCard(radius: 18)
    }
}

/// Les trois points « en train d'écrire ».
struct TypingDots: View {
    var color: Color
    var body: some View {
        TimelineView(.animation(minimumInterval: 0.15)) { ctx in
            let t = ctx.date.timeIntervalSinceReferenceDate
            HStack(spacing: 4) {
                ForEach(0..<3, id: \.self) { i in
                    Circle().fill(color).frame(width: 6, height: 6)
                        .opacity(0.35 + 0.65 * max(0, sin((t * 5) - Double(i) * 0.8)))
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// Comment TakoApp chiffre, en trois étapes (présentation de la mise à jour).
struct TakoAppEncryptionSteps: View {
    @Environment(\.palette) private var p
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            step(1, "key.fill", TL("Ta clé reste sur ton iPhone", "Your key stays on your iPhone"),
                 TL("Ton iPhone crée une clé privée, rangée dans son Trousseau. Elle n'en sort jamais.",
                    "Your iPhone creates a private key, kept in its Keychain. It never leaves."))
            step(2, "lock.rectangle.stack.fill", TL("Une clé de 256 bits par discussion", "A 256-bit key per chat"),
                 TL("Avec la clé publique de ton contact, vos deux iPhone calculent la même clé, que vous êtes seuls à connaître (X25519, HKDF-SHA256).",
                    "With your contact's public key, both iPhones compute the same key, known only to the two of you (X25519, HKDF-SHA256)."))
            step(3, "server.rack", TL("Le serveur ne lit rien", "The server reads nothing"),
                 TL("Messages, photos, fichiers et noms de fichiers partent chiffrés et authentifiés (ChaCha20-Poly1305). Le serveur ne voit que qui écrit à qui, et quand. Même TakoLogs ne peut pas lire.",
                    "Messages, photos, files and file names leave encrypted and authenticated (ChaCha20-Poly1305). The server only sees who writes to whom, and when. Not even TakoLogs can read them."))
            Text(TL("Ce sont des algorithmes modernes et éprouvés : ceux des messageries chiffrées et du protocole TLS 1.3 qui protège le web.",
                    "These are modern, proven algorithms: the ones used by encrypted messengers and by TLS 1.3, which protects the web."))
                .font(.tako(.caption)).foregroundStyle(p.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .glassCard(radius: 22)
    }

    private func step(_ n: Int, _ icon: String, _ title: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            ZStack {
                Circle().fill(p.accent.opacity(0.18))
                Image(systemName: icon).font(.system(size: 15, weight: .semibold)).foregroundStyle(p.accent)
            }
            .frame(width: 36, height: 36)
            VStack(alignment: .leading, spacing: 3) {
                Text("\(n). \(title)").font(.tako(.subheadline, weight: .bold))
                Text(text).font(.tako(.caption)).foregroundStyle(p.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

// MARK: - 51.9.2 : réglages de TakoApp dans l'intro et la présentation

/// Compte et pseudo, notifications de messages et leur aperçu, contacts : de quoi utiliser TakoApp tout de suite.
struct TakoAppSetupCard: View {
    /// Se connecter (la présentation se ferme et ouvre le compte ; l'intro renvoie à son étape Compte).
    var onSignIn: (() -> Void)? = nil
    /// Ouvrir les contacts (absent pendant l'intro, où l'app n'est pas encore ouverte).
    var onContacts: (() -> Void)? = nil

    @ObservedObject private var community = CommunityStore.shared
    @ObservedObject private var social = SocialStore.shared
    @ObservedObject private var lock = AppLock.shared
    @Environment(\.palette) private var p
    @Environment(\.openURL) private var openURL
    @State private var pseudo = ""
    @State private var busy = false
    @State private var message: String?
    @State private var notif: UNAuthorizationStatus = .notDetermined
    @State private var pushBusy = false
    @State private var pushMessage: String?
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label(TL("Régler TakoApp", "Set up TakoApp"), systemImage: "slider.horizontal.3")
                .font(.tako(.headline)).foregroundStyle(p.accent)

            if community.isSignedIn {
                VStack(alignment: .leading, spacing: 6) {
                    Text(TL("Ton pseudo", "Your username")).font(.tako(.subheadline, weight: .bold))
                    HStack(spacing: 6) {
                        Text("@").font(.tako(.body, weight: .bold)).foregroundStyle(p.secondary)
                        TextField(TL("pseudo", "username"), text: $pseudo)
                            .textInputAutocapitalization(.never).autocorrectionDisabled()
                            .onSubmit { Task { await save() } }
                        Button { Task { await save() } } label: {
                            if busy { ProgressView() } else { Text(TL("Enregistrer", "Save")).font(.tako(.footnote, weight: .bold)) }
                        }
                        .buttonStyle(.glassProminent).tint(p.accent)
                        .disabled(busy || pseudo.trimmingCharacters(in: .whitespaces).count < 3 || pseudo.lowercased() == social.username)
                    }
                    .padding(.leading, 12).padding(5)
                    .glassCard(radius: 18)
                    Text(message ?? TL("Tes contacts te trouvent avec. 3 à 20 caractères : minuscules, chiffres, point ou tiret bas.",
                                       "Your contacts find you with it. 3–20 characters: lowercase letters, digits, dot or underscore."))
                        .font(.tako(.caption)).foregroundStyle(message == nil ? p.secondary : p.accent)
                }
            } else {
                HStack(spacing: 12) {
                    Image(systemName: "person.crop.circle.badge.plus").font(.title2).foregroundStyle(p.accent)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(TL("Un compte pour écrire à tes contacts", "An account to message your contacts")).font(.tako(.subheadline, weight: .bold))
                        Text(TL("Tako AI marche sans compte. Pour TakoApp, connecte-toi puis choisis ton pseudo.",
                                "Tako AI works without an account. For TakoApp, sign in then pick your username."))
                            .font(.tako(.caption)).foregroundStyle(p.secondary)
                    }
                }
                if let onSignIn {
                    Button(action: onSignIn) { Label(TL("Se connecter", "Sign in"), systemImage: "person.crop.circle").frame(maxWidth: .infinity) }
                        .buttonStyle(.glass)
                }
            }

            Divider()

            HStack(spacing: 12) {
                Image(systemName: "bell.badge.fill").font(.title3).foregroundStyle(p.accent).frame(width: 28)
                VStack(alignment: .leading, spacing: 2) {
                    Text(TL("Notifications de messages", "Message notifications")).font(.tako(.subheadline, weight: .bold))
                    Text(notifText).font(.tako(.caption)).foregroundStyle(p.secondary)
                }
                Spacer()
                switch notif {
                case .authorized, .provisional, .ephemeral:
                    Image(systemName: "checkmark.circle.fill").font(.title2).foregroundStyle(p.good)
                case .denied:
                    Button(TL("Réglages", "Settings")) {
                        if let u = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(u) }
                    }
                    .buttonStyle(.glass)
                default:
                    Button(TL("Activer", "Enable")) {
                        Task {
                            _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])
                            notif = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
                        }
                    }
                    .buttonStyle(.glassProminent).tint(p.accent)
                }
            }
            Toggle(isOn: Binding(get: { !lock.prefs.hideNotificationContent }, set: { lock.prefs.hideNotificationContent = !$0 })) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(TL("Afficher le contenu des notifications", "Show notification content")).font(.tako(.subheadline))
                    Text(TL("Nom et texte des messages, détail des rappels. Désactivé : « Nouveau message », rien de plus sur l'écran verrouillé.",
                            "Message sender and text, reminder details. Off: “New message”, nothing more on the lock screen."))
                        .font(.tako(.caption)).foregroundStyle(p.secondary)
                }
            }

            if community.isSignedIn {
                Divider()
                HStack(spacing: 12) {
                    Image(systemName: "bell.and.waves.left.and.right.fill").font(.title3).foregroundStyle(p.accent).frame(width: 28)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(TL("Alertes quand l'app est fermée", "Alerts when the app is closed")).font(.tako(.subheadline, weight: .bold))
                        Text(pushText).font(.tako(.caption)).foregroundStyle(p.secondary)
                    }
                    Spacer()
                    if (social.pushDevices ?? 0) > 0 {
                        Image(systemName: "checkmark.circle.fill").font(.title2).foregroundStyle(p.good)
                    }
                }
                HStack(spacing: 10) {
                    Button { Task { await openPushSetup() } } label: {
                        Group {
                            if pushBusy { ProgressView() }
                            else { Label((social.pushDevices ?? 0) > 0 ? TL("Ajouter un appareil", "Add a device") : TL("Configurer dans Safari", "Set up in Safari"), systemImage: "safari") }
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glass)
                    .disabled(pushBusy)
                    if (social.pushDevices ?? 0) > 0 {
                        Button {
                            Task {
                                pushMessage = TL("Envoi…", "Sending…")
                                let n = await social.sendPushTest()
                                pushMessage = n.map { $0 > 0 ? TL("Alerte de test envoyée (\($0) appareil·s).", "Test alert sent (\($0) device·s).") : TL("Aucun appareil n'a répondu : refais la configuration.", "No device answered: set it up again.") }
                                    ?? TL("Serveur injoignable.", "Server unreachable.")
                                await social.refreshPushStatus()
                            }
                        } label: { Label(TL("Tester", "Test"), systemImage: "paperplane.fill") }
                        .buttonStyle(.glass)
                    }
                }
                if let pushMessage {
                    Text(pushMessage).font(.tako(.caption)).foregroundStyle(p.accent)
                }
            }

            if let onContacts {
                Button(action: onContacts) {
                    Label(TL("Trouver mes contacts", "Find my contacts"), systemImage: "person.2.fill").frame(maxWidth: .infinity)
                }
                .buttonStyle(.glass)
            }
        }
        .tint(p.accent)
        .padding(16)
        .glassCard(radius: 22)
        .task {
            if pseudo.isEmpty { pseudo = social.username }
            notif = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
            await social.refreshPushStatus()
        }
        .onChange(of: scenePhase) { _, ph in
            // Retour de Safari après l'installation : on rafraîchit l'état.
            if ph == .active { Task { await social.refreshPushStatus() } }
        }
    }

    private var pushText: String {
        if let n = social.pushDevices, n > 0 {
            return TL("Actives sur \(n) appareil·s. L'alerte dit « Nouveau message de @pseudo », jamais le contenu.",
                      "On for \(n) device·s. The alert says “New message from @username”, never the content.")
        }
        return TL("iOS ne réveille pas TakoLogs pour un message. Ajoute l'icône TakoApp depuis Safari (une minute) pour être prévenu(e) même app fermée.",
                  "iOS doesn't wake TakoLogs for a message. Add the TakoApp icon from Safari (one minute) to be alerted even when the app is closed.")
    }

    private func openPushSetup() async {
        pushBusy = true; defer { pushBusy = false }
        do { openURL(try await social.pushSetupURL()); pushMessage = nil }
        catch { pushMessage = TL("Impossible d'obtenir le lien : vérifie ta connexion.", "Couldn't get the link: check your connection.") }
    }

    private var notifText: String {
        switch notif {
        case .authorized, .provisional, .ephemeral:
            return TL("Activées. L'app relève tes messages quand elle est ouverte et en arrière-plan, quand iOS le permet.",
                      "On. The app checks for messages while open and in the background, when iOS allows.")
        case .denied: return TL("Refusées : à réactiver dans les réglages de l'iPhone.", "Denied: turn them back on in iPhone Settings.")
        default: return TL("Pour savoir quand un contact t'écrit.", "To know when a contact writes to you.")
        }
    }

    private func save() async {
        let u = pseudo.trimmingCharacters(in: .whitespaces)
        guard u.count >= 3 else { return }
        busy = true; defer { busy = false }
        do {
            try await social.setUsername(u)
            message = TL("Pseudo enregistré : @\(social.username)", "Username saved: @\(social.username)")
            pseudo = social.username
        } catch {
            message = (error as? TakoWeb.Failure).map { SocialStore.message($0.code) } ?? error.localizedDescription
        }
    }
}

// MARK: - 51.9.4 : « Mon profil » ouvert en touchant sa photo en haut de TakoApp

struct TakoAppProfileSheet: View {
    @EnvironmentObject private var profile: ProfileStore
    @EnvironmentObject private var router: Router
    @ObservedObject private var social = SocialStore.shared
    @ObservedObject private var community = CommunityStore.shared
    @Environment(\.palette) private var p
    @Environment(\.dismiss) private var dismiss
    @State private var photo: PhotosPickerItem?
    @State private var showAvatars = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    VStack(spacing: 12) {
                        PhotosPicker(selection: $photo, matching: .images) {
                            AvatarView(size: 116)
                                .overlay(alignment: .bottomTrailing) {
                                    Image(systemName: "camera.fill").font(.system(size: 15, weight: .bold)).foregroundStyle(.white)
                                        .frame(width: 36, height: 36)
                                        .background(Circle().fill(p.accent))
                                        .overlay(Circle().stroke(.white, lineWidth: 2))
                                }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(TL("Changer ma photo", "Change my photo"))
                        VStack(spacing: 2) {
                            Text(social.username.isEmpty ? (profile.name.isEmpty ? TL("Mon profil", "My profile") : profile.name) : "@" + social.username)
                                .font(.tako(.title3, weight: .bold))
                            if !social.username.isEmpty, !profile.name.isEmpty {
                                Text(profile.name).font(.tako(.subheadline)).foregroundStyle(p.secondary)
                            }
                        }
                        HStack(spacing: 10) {
                            Button { withAnimation(.smooth) { showAvatars.toggle() } } label: {
                                Label(TL("Avatars TakoLogs", "TakoLogs avatars"), systemImage: "face.smiling")
                            }
                            .buttonStyle(.glass)
                            if profile.avatar != nil {
                                Button(role: .destructive) { withAnimation { profile.setAvatar(nil) } } label: {
                                    Label(TL("Retirer", "Remove"), systemImage: "trash")
                                }
                                .buttonStyle(.glass)
                            }
                        }
                        if showAvatars {
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 60), spacing: 12)], spacing: 12) {
                                ForEach(LogoAvatarStyle.all) { st in
                                    Button {
                                        if let img = LogoAvatar.image(st) { withAnimation { profile.setAvatar(img) } }
                                    } label: {
                                        LogoAvatar(style: st, size: 54)
                                            .overlay(Circle().stroke(p.secondary.opacity(0.3), lineWidth: 1))
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel(TL("Avatar ", "Avatar ") + st.name)
                                }
                            }
                            .transition(.opacity.combined(with: .move(edge: .top)))
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(18)
                    .glassCard(radius: 22)

                    VStack(alignment: .leading, spacing: 10) {
                        Text(TL("Prénom", "First name")).font(.tako(.subheadline, weight: .bold))
                        TextField(TL("Ton prénom ou surnom", "Your first name or nickname"), text: $profile.profile.firstName).takoField()
                        if community.isSignedIn {
                            Toggle(isOn: Binding(get: { social.sharePhoto }, set: { v in Task { await social.setSharePhoto(v) } })) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(TL("Montrer ma photo à mes contacts", "Show my photo to my contacts")).font(.tako(.subheadline))
                                    Text(TL("Seuls tes contacts TakoApp la voient. Elle est gardée sur le serveur TakoLogs ; tes messages, eux, restent chiffrés de bout en bout.",
                                            "Only your TakoApp contacts see it. It's kept on the TakoLogs server; your messages stay end-to-end encrypted."))
                                        .font(.tako(.caption)).foregroundStyle(p.secondary)
                                }
                            }
                            .tint(p.accent)
                        }
                    }
                    .padding(16)
                    .glassCard(radius: 22)

                    TakoAppSetupCard(onSignIn: community.isSignedIn ? nil : {
                        dismiss()
                        router.open(.accountHub)
                    })
                }
                .padding(16)
            }
            .takoScreen()
            .navigationTitle(TL("Mon profil", "My profile"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button(TL("OK", "OK")) { dismiss() } }
            }
        }
        .onChange(of: photo) { _, item in
            Task {
                if let d = try? await item?.loadTransferable(type: Data.self), let img = UIImage(data: d) { profile.setAvatar(img) }
            }
        }
    }
}
