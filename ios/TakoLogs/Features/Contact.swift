import SwiftUI

// MARK: - 51.4 : contact, newsletter et accès au site

/// Formulaire de contact : le message arrive dans la boîte de l'équipe, mis en page aux couleurs de TakoLogs.
struct ContactView: View {
    var initialKind: String = "suggestion"
    @EnvironmentObject private var account: AccountStore
    @EnvironmentObject private var profile: ProfileStore
    @Environment(\.palette) private var p

    @State private var kind = "suggestion"
    @State private var subject = ""
    @State private var message = ""
    @State private var name = ""
    @State private var email = ""
    @State private var diagnostics = true
    @State private var sending = false
    @State private var sent = false
    @State private var error: String?
    @State private var started = false

    private let kinds: [(String, String, String)] = [
        ("suggestion", TL("Suggestion", "Suggestion"), "lightbulb.fill"),
        ("bug", TL("Bug", "Bug"), "ladybug.fill"),
        ("question", TL("Question", "Question"), "questionmark.bubble.fill"),
        ("content", TL("Fiche / contenu", "Card / content"), "doc.text.fill"),
        ("other", TL("Autre", "Other"), "envelope.fill"),
    ]

    var body: some View {
        SettingsPage(kicker: "TakoLogs", title: TL("Contact", "Contact"), icon: "envelope.open.fill") {
            if sent {
                SCard {
                    VStack(spacing: 12) {
                        Image(systemName: "checkmark.seal.fill").font(.system(size: 46)).foregroundStyle(p.good)
                        Text(TL("Message envoyé, merci !", "Message sent, thank you!")).font(.tako(.title3, weight: .bold))
                        Text(email.isEmpty ? TL("Tu n’as pas laissé d’e-mail : on lira ton message sans pouvoir te répondre.", "You left no email: we’ll read your message but can’t reply.")
                                           : TL("On te répond à \(email) dès que possible.", "We’ll reply to \(email) as soon as we can."))
                            .font(.tako(.subheadline)).foregroundStyle(p.secondary).multilineTextAlignment(.center)
                        Button(TL("Écrire un autre message", "Write another message")) {
                            withAnimation { sent = false; message = ""; subject = "" }
                        }
                        .buttonStyle(.glass)
                    }
                    .frame(maxWidth: .infinity)
                }
            } else {
                SCard(title: TL("C’est à propos de…", "It’s about…")) {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 8)], spacing: 8) {
                        ForEach(kinds, id: \.0) { k in
                            let on = kind == k.0
                            Button { kind = k.0; Haptics.tap() } label: {
                                VStack(spacing: 6) {
                                    Image(systemName: k.2).font(.tako(.title3))
                                    Text(k.1).font(.tako(.caption, weight: .bold)).lineLimit(1).minimumScaleFactor(0.8)
                                }
                                .frame(maxWidth: .infinity).padding(.vertical, 12)
                                .foregroundStyle(on ? Color.white : p.foreground)
                                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(on ? p.accent : p.accent.opacity(0.12)))
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(on ? .isSelected : [])
                        }
                    }
                    Text(hint).font(.tako(.caption)).foregroundStyle(p.secondary)
                }

                SCard(title: TL("Ton message", "Your message")) {
                    TextField(TL("Sujet (facultatif)", "Subject (optional)"), text: $subject)
                        .textFieldStyle(.roundedBorder)
                    ZStack(alignment: .topLeading) {
                        TextEditor(text: $message)
                            .frame(minHeight: 160)
                            .scrollContentBackground(.hidden)
                            .padding(8)
                            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(p.accent.opacity(0.08)))
                        if message.isEmpty {
                            Text(placeholder).font(.tako(.body)).foregroundStyle(p.secondary.opacity(0.7))
                                .padding(.horizontal, 14).padding(.vertical, 16).allowsHitTesting(false)
                        }
                    }
                    Text("\(message.count) / 5000").font(.tako(.caption2)).foregroundStyle(p.secondary)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }

                SCard(title: TL("Pour te répondre", "So we can reply")) {
                    TextField(TL("Prénom ou pseudo (facultatif)", "Name (optional)"), text: $name)
                        .textFieldStyle(.roundedBorder)
                    TextField(TL("E-mail (facultatif)", "Email (optional)"), text: $email)
                        .textFieldStyle(.roundedBorder)
                        .keyboardType(.emailAddress).textInputAutocapitalization(.never).autocorrectionDisabled()
                    Toggle(TL("Joindre la version de l’app et le modèle d’iPhone", "Attach app version and iPhone model"), isOn: $diagnostics)
                    Text(TL("Rien de ton journal n’est envoyé : seulement ce que tu écris ici.", "Nothing from your journal is sent: only what you write here."))
                        .font(.tako(.caption)).foregroundStyle(p.secondary)
                }

                if let error {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .font(.tako(.footnote, weight: .semibold)).foregroundStyle(p.danger)
                }

                Button {
                    Task { await send() }
                } label: {
                    HStack {
                        if sending { ProgressView().tint(.white) }
                        Label(TL("Envoyer", "Send"), systemImage: "paperplane.fill")
                    }
                    .font(.tako(.headline)).frame(maxWidth: .infinity).padding(.vertical, 6)
                }
                .buttonStyle(.glassProminent)
                .disabled(sending || message.trimmingCharacters(in: .whitespacesAndNewlines).count < 5)
            }
        }
        .onAppear {
            guard !started else { return }
            started = true
            kind = initialKind
            if email.isEmpty { email = account.user?.email ?? "" }
            if name.isEmpty { name = profile.name }
        }
    }

    private var hint: String {
        switch kind {
        case "bug": return TL("Dis ce que tu faisais, ce qui s’est passé et ce que tu attendais. Une capture aide beaucoup : envoie-la ensuite par e-mail.", "Say what you were doing, what happened and what you expected.")
        case "content": return TL("Une dose, une durée ou une interaction à corriger ? Indique la fiche et ta source.", "A dose, duration or interaction to fix? Name the card and your source.")
        case "question": return TL("Pour une urgence, appelle le 15 ou le 112 : ce formulaire n’est pas lu en temps réel.", "For an emergency, call 112: this form isn’t read in real time.")
        default: return TL("Une idée, une envie, un manque ? Tout est lu.", "An idea, a wish, something missing? Everything is read.")
        }
    }
    private var placeholder: String {
        kind == "bug" ? TL("Ex. : en thème Skéomorphisme, la barre du bas…", "E.g. in the Skeuomorphism theme, the bottom bar…")
                      : TL("Écris ici…", "Write here…")
    }

    private func send() async {
        error = nil; sending = true
        defer { sending = false }
        var body: [String: Any] = ["kind": kind, "subject": subject, "message": message, "name": name, "email": email,
                                   "lang": L10n.shared.lang.rawValue]
        if diagnostics { body["app"] = TakoWeb.appVersion; body["device"] = TakoWeb.device }
        do {
            try await TakoWeb.call("contact", body: body)
            Haptics.success()
            withAnimation { sent = true }
        } catch {
            Haptics.warning()
            self.error = error.localizedDescription
        }
    }
}

/// Bloc d'abonnement à la newsletter.
struct NewsletterSubscribeCard: View {
    @EnvironmentObject private var account: AccountStore
    @Environment(\.palette) private var p
    @AppStorage("takologs-newsletter-email") private var subscribedEmail = ""
    @State private var email = ""
    @State private var busy = false
    @State private var message: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "envelope.badge.fill").foregroundStyle(p.accent)
                Text(TL("Newsletter TakoLogs", "TakoLogs newsletter")).font(.tako(.headline))
            }
            if !subscribedEmail.isEmpty {
                Label(TL("Abonné·e avec \(subscribedEmail)", "Subscribed as \(subscribedEmail)"), systemImage: "checkmark.circle.fill")
                    .font(.tako(.subheadline, weight: .semibold)).foregroundStyle(p.good)
                Text(TL("Pour te désabonner, utilise le lien en bas de chaque e-mail.", "To unsubscribe, use the link at the bottom of any email."))
                    .font(.tako(.caption)).foregroundStyle(p.secondary)
            } else {
                Text(TL("Un article choisi, les alertes labo, tes rendez-vous TakoDay et les nouveautés de l’app. De temps en temps, jamais de pub.",
                        "A hand-picked article, lab alerts, TakoDay reminders and app news. Now and then, never ads."))
                    .font(.tako(.caption)).foregroundStyle(p.secondary)
                HStack(spacing: 8) {
                    TextField(TL("ton@email.fr", "you@email.com"), text: $email)
                        .keyboardType(.emailAddress).textInputAutocapitalization(.never).autocorrectionDisabled()
                        .padding(.horizontal, 14).padding(.vertical, 11)
                        .background(Capsule().fill(p.accent.opacity(0.1)))
                    Button {
                        Task { await subscribe() }
                    } label: {
                        if busy { ProgressView() } else { Text(TL("S’abonner", "Subscribe")).font(.tako(.subheadline, weight: .bold)) }
                    }
                    .buttonStyle(.glassProminent)
                    .disabled(busy || !email.contains("@"))
                }
            }
            if let message { Text(message).font(.tako(.caption, weight: .semibold)).foregroundStyle(p.secondary) }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard()
        .onAppear { if email.isEmpty { email = account.user?.email ?? "" } }
    }

    private func subscribe() async {
        busy = true; defer { busy = false }
        let mail = email.trimmingCharacters(in: .whitespaces).lowercased()
        do {
            let r = try await TakoWeb.call("newsletter/subscribe", body: ["email": mail, "lang": L10n.shared.lang.rawValue, "source": "app"])
            subscribedEmail = mail
            message = (r["already"] as? Bool) == true ? TL("Tu étais déjà abonné·e.", "You were already subscribed.")
                                                        : TL("C’est noté ! Un e-mail de bienvenue arrive.", "Done! A welcome email is on its way.")
            Haptics.success()
        } catch {
            message = error.localizedDescription
            Haptics.warning()
        }
    }
}

struct NewsletterView: View {
    @Environment(\.palette) private var p
    @State private var open: URL?

    var body: some View {
        SettingsPage(kicker: "TakoLogs", title: TL("Newsletter", "Newsletter"), icon: "envelope.badge.fill") {
            NewsletterSubscribeCard()
            SCard(title: TL("Dans chaque édition", "In every issue")) {
                item("newspaper.fill", TL("Un article à lire, choisi dans le blog RdR", "One article to read, from the harm-reduction blog"))
                item("chart.bar.fill", TL("TakoLogs en chiffres et un rappel de ton TakoDay", "TakoLogs in numbers and a TakoDay reminder"))
                item("bell.badge.fill", TL("Les alertes et notifications importantes", "Important alerts and notifications"))
                item("person.2.fill", TL("Une story de la communauté", "A community story"))
                item("sparkles", TL("Les mises à jour de l’app, fonction par fonction", "App updates, feature by feature"))
                item("testtube.2", TL("Une invitation au programme bêta", "An invitation to the beta programme"))
            }
            Button { open = TakoWeb.newsletterPage } label: {
                Label(TL("Lire la dernière édition", "Read the latest issue"), systemImage: "safari.fill").frame(maxWidth: .infinity)
            }
            .buttonStyle(.glass)
        }
        .sheet(item: $open) { SafariView(url: $0).ignoresSafeArea() }
    }

    private func item(_ icon: String, _ text: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon).foregroundStyle(p.accent).frame(width: 24)
            Text(text).font(.tako(.subheadline))
        }
    }
}

/// Carte « Ouvrir takologs.com » (onglet Plus).
struct SiteLinkCard: View {
    @Environment(\.palette) private var p
    @State private var open: URL?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Image(systemName: "globe").font(.title2).foregroundStyle(p.accent)
                VStack(alignment: .leading, spacing: 2) {
                    Text("takologs.com").font(.tako(.headline))
                    Text(TL("Le site complet : blog, alertes, encyclopédie, communauté.", "The full site: blog, alerts, encyclopedia, community."))
                        .font(.tako(.caption)).foregroundStyle(p.secondary)
                }
                Spacer()
            }
            HStack(spacing: 8) {
                chip(TL("Ouvrir le site", "Open the site"), "safari.fill", TakoWeb.site)
                chip(TL("Blog", "Blog"), "newspaper.fill", URL(string: "https://www.takologs.com/#/blog")!)
                chip(TL("Alertes", "Alerts"), "exclamationmark.triangle.fill", URL(string: "https://www.takologs.com/#/alerts")!)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 24)
        .sheet(item: $open) { SafariView(url: $0).ignoresSafeArea() }
    }

    private func chip(_ title: String, _ icon: String, _ url: URL) -> some View {
        Button { open = url } label: {
            Label(title, systemImage: icon)
                .font(.tako(.caption, weight: .bold)).lineLimit(1).minimumScaleFactor(0.8)
                .padding(.horizontal, 10).padding(.vertical, 8)
                .frame(maxWidth: .infinity)
                .background(Capsule().fill(p.accent.opacity(0.14)))
                .foregroundStyle(p.accent)
        }
        .buttonStyle(.plain)
    }
}
