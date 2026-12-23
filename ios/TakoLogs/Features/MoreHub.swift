import SwiftUI
import PhotosUI

// MARK: - Onglet « Plus » (51.2.1)
//
// Quatre blocs, du plus personnel au plus général :
// 1. Compte (photo, prénom, stockage Local / TakoCloud, connexion) ;
// 2. Mon TakoLogs (tout ce qui personnalise l'app) ;
// 3. Réglages (tout ce qui règle le fonctionnement) ;
// 4. Fonctions : un raccourci par outil, avec une phrase qui explique à quoi il sert.

/// Clé du mode développeur (débloqué depuis TakoAI).
enum DevMode {
    static let key = "takologs-dev-unlocked"
    static var unlocked: Bool { UserDefaults.standard.bool(forKey: key) }
}

struct MoreView: View {
    @EnvironmentObject private var inbox: InboxStore
    @EnvironmentObject private var account: AccountStore
    @EnvironmentObject private var journal: JournalStore
    @EnvironmentObject private var profile: ProfileStore
    @EnvironmentObject private var theme: ThemeStore
    @ObservedObject private var s = AppSettings.shared
    @AppStorage(DevMode.key) private var devUnlocked = false
    @State private var lockedTheme: FantasyTheme?
    @Environment(\.palette) private var p

    struct Feature: Identifiable {
        var id: String { title }
        var page: AppPage
        var icon: String
        var title: String
        var info: String
    }

    private var features: [(String, [Feature])] {
        [
            (TL("Comprendre", "Understand"), [
                Feature(page: .compare, icon: "square.split.2x1.fill", title: T("nav.compare"),
                        info: TL("Mets deux substances côte à côte : durée, dosage, risques et interactions.", "Put two substances side by side: duration, dosage, risks and interactions.")),
                Feature(page: .effects, icon: "wand.and.stars", title: T("nav.effects"),
                        info: TL("Retrouve un effet ressenti et les substances qui le provoquent.", "Look up an effect and the substances that cause it.")),
                Feature(page: .neuro, icon: "brain.head.profile", title: T("nav.neuro"),
                        info: TL("Ce que chaque molécule fait aux neurotransmetteurs, expliqué simplement.", "What each molecule does to neurotransmitters, in plain words.")),
                Feature(page: .harmScale, icon: "chart.bar.xaxis", title: T("nav.harm"),
                        info: TL("Les dommages pour soi et pour les autres, critère par critère.", "Harm to self and others, criterion by criterion.")),
                Feature(page: .histoire, icon: "clock.arrow.circlepath", title: T("nav.histoire"),
                        info: TL("L'histoire des substances et de leurs usages.", "The history of substances and their uses.")),
                Feature(page: .blog, icon: "newspaper.fill", title: T("nav.blog"),
                        info: TL("Articles et actus de la réduction des risques.", "Harm-reduction articles and news.")),
            ]),
            (TL("Prendre soin de soi", "Look after yourself"), [
                Feature(page: .sevrage, icon: "leaf.arrow.triangle.circlepath", title: TL("Sevrage et objectifs", "Quitting & goals"),
                        info: TL("Fixe un objectif (pause, baisse, arrêt) et suis tes jours gagnés.", "Set a goal (break, cut down, quit) and track the days you win.")),
                Feature(page: .pharmacy, icon: "pills.fill", title: TL("Ma pharmacie", "My pharmacy"),
                        info: TL("Tes traitements, rappels de prise et interactions à surveiller.", "Your medication, reminders and interactions to watch.")),
                Feature(page: .tips, icon: "lightbulb.fill", title: TL("Astuces craving & RdR", "Craving & HR tips"),
                        info: TL("Des gestes concrets quand l'envie monte ou avant une prise.", "Practical steps when cravings hit or before a dose.")),
                Feature(page: .reduction, icon: "cross.case.fill", title: T("nav.reduction"),
                        info: TL("Les bons réflexes de réduction des risques, substance par substance.", "Harm-reduction basics, substance by substance.")),
                Feature(page: .alerts, icon: "exclamationmark.triangle.fill", title: T("nav.alerts"),
                        info: TL("Produits dangereux et alertes labo signalés récemment.", "Recently reported dangerous products and lab alerts.")),
                Feature(page: .alcool, icon: "wineglass.fill", title: T("nav.alcool"),
                        info: TL("Calcule ton alcoolémie estimée et le temps avant d'être à zéro.", "Estimate your blood alcohol and the time until you're back to zero.")),
                Feature(page: .purete, icon: "scalemass.fill", title: T("nav.purete"),
                        info: TL("Ajuste une dose selon la pureté réelle de ton produit.", "Adjust a dose to the real purity of your product.")),
                Feature(page: .dudit, icon: "checklist", title: T("dudit.kicker"),
                        info: TL("Un questionnaire validé pour faire le point sur ta consommation.", "A validated questionnaire to check in on your use.")),
            ]),
            (TL("Ton journal", "Your journal"), (journal.isDecoy ? [] : [
                Feature(page: .community, icon: "person.2.fill", title: TL("Communauté et partage", "Community & sharing"),
                        info: TL("Partage une session anonymisée ou suis un·e ami·e en direct.", "Share an anonymised session or follow a friend live.")),
                Feature(page: .contacts, icon: "person.crop.circle.badge.plus", title: TL("Contacts", "Contacts"),
                        info: TL("Crée ton pseudo et ajoute les personnes avec qui tu partages tes sessions.", "Create your username and add the people you share sessions with.")),
            ]) + [
                Feature(page: .trophies, icon: "trophy.fill", title: TL("Trophées", "Trophies"),
                        info: TL("Débloque des trophées en découvrant l'app, en tenant ton journal et en faisant des pauses.", "Unlock trophies by exploring the app, keeping your journal and taking breaks.")),
                Feature(page: .takoDay, icon: "play.rectangle.on.rectangle.fill", title: "TakoDay",
                        info: TL("Ton résumé en stories : hier, 7 jours, mois, année…", "Your recap as stories: yesterday, 7 days, month, year…")),
                Feature(page: .experiences, icon: "text.book.closed.fill", title: T("nav.experiences"),
                        info: TL("Raconte une expérience et relis celles des autres.", "Write up an experience and read others'.")),
                Feature(page: .notes, icon: "note.text", title: T("nav.notes"),
                        info: TL("Des notes libres, privées, rangées dans ton journal.", "Free, private notes kept in your journal.")),
                Feature(page: .takoCloud, icon: "folder.fill", title: "TakoCloud",
                        info: TL("Tes fichiers, exports et photos, sur l'iPhone ou dans le cloud.", "Your files, exports and photos, on device or in the cloud.")),
                Feature(page: .inbox, icon: "tray.fill", title: T("inbox.title"),
                        info: TL("Messages de TakoLogs et réponses de la communauté.", "Messages from TakoLogs and community replies.")),
            ]),
        ]
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                accountBlock
                myTakoBlock
                settingsBlock
                // 51.4 : le site, le contact et la newsletter.
                VStack(alignment: .leading, spacing: 10) {
                    groupTitle("TakoLogs")
                    SiteLinkCard()
                    GlassEffectContainer(spacing: 8) {
                        VStack(spacing: 8) {
                            row(.contact, icon: "envelope.open.fill", title: TL("Contact : idée, bug, question", "Contact: idea, bug, question"))
                            row(.newsletter, icon: "envelope.badge.fill", title: TL("Newsletter", "Newsletter"))
                        }
                    }
                }
                ForEach(features, id: \.0) { group in
                    VStack(alignment: .leading, spacing: 10) {
                        groupTitle(group.0)
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 158), spacing: 10)], spacing: 10) {
                            ForEach(group.1) { f in featureTile(f) }
                        }
                    }
                }
                VStack(alignment: .leading, spacing: 10) {
                    groupTitle(T("nav.pages"))
                    GlassEffectContainer(spacing: 8) {
                        VStack(spacing: 8) {
                            row(.about, icon: "info.circle.fill", title: TL("À propos de TakoLogs", "About TakoLogs"))
                            row(.changelog, icon: "sparkles.rectangle.stack.fill", title: T("nav.changelog"))
                            row(.labs, icon: "testtube.2", title: T("nav.labs"))
                            row(.legal, icon: "doc.text.fill", title: T("legal.title"))
                            if devUnlocked {
                                row(.developer, icon: "hammer.fill", title: TL("Espace développeur", "Developer space"))
                                row(.admin, icon: "server.rack", title: TL("Console admin", "Admin console"))
                            }
                        }
                    }
                }
                CreditsCard()
            }
            .padding(16)
            .padding(.bottom, 90)
        }
        .takoScreen()
        .sheet(item: $lockedTheme) { f in ThemeUnlockSheet(theme: f) { withAnimation(.smooth) { theme.settings.fantasy = f.id } } }
        .navigationBarTitleDisplayMode(.inline)
    }

    // MARK: Compte

    private var accountBlock: some View {
        NavigationLink(value: AppPage.accountHub) {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 16) {
                    AvatarView(size: 84)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(TL("Compte", "Account")).font(.tako(.caption, weight: .bold)).foregroundStyle(p.accent).textCase(.uppercase)
                        Text(profile.name.isEmpty ? TL("Bienvenue", "Welcome") : profile.name)
                            .font(TakoFonts.heading(26)).lineLimit(1).minimumScaleFactor(0.7)
                        Text(account.isSignedIn ? (account.user?.email ?? "") : TL("Pas de compte : tout reste sur l'iPhone", "No account: everything stays on this iPhone"))
                            .font(.tako(.footnote)).foregroundStyle(p.secondary).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.tako(.headline)).foregroundStyle(p.secondary)
                }
                HStack(spacing: 8) {
                    pill(s.isCloud ? "icloud.fill" : "iphone", s.isCloud ? "TakoCloud" : TL("Local", "Local"))
                    pill("lock.fill", TL("Chiffré", "Encrypted"))
                    if inbox.unread > 0 { pill("tray.fill", "\(inbox.unread)") }
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassCard(radius: 28, interactive: true)
        }
        .buttonStyle(.plain)
    }

    // MARK: Mon TakoLogs

    private var myTakoBlock: some View {
        VStack(alignment: .leading, spacing: 12) {
            NavigationLink(value: AppPage.customize) {
                HStack(spacing: 12) {
                    Image("TabLogo").renderingMode(.template).foregroundStyle(p.accent).font(.title2)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(TL("Mon TakoLogs", "My TakoLogs")).font(.tako(.headline))
                        Text(TL("Thème, icône, couleurs, fond, fiches animées", "Theme, icon, colours, wallpaper, animated cards"))
                            .font(.tako(.caption)).foregroundStyle(p.secondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.right").foregroundStyle(p.secondary)
                }
            }
            .buttonStyle(.plain)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(FantasyTheme.all) { f in
                        let on = theme.settings.fantasy == f.id
                        Button {
                            if !ThemeShop.shared.isUnlocked(f.id) { lockedTheme = f; return }
                            withAnimation(.smooth) { theme.settings.fantasy = f.id }
                        } label: {
                            HStack(spacing: 6) {
                                Text(f.emoji)
                                if !ThemeShop.shared.isUnlocked(f.id) { Image(systemName: "lock.fill").font(.caption2) }
                                Text(f.name).font(.tako(.caption, weight: .semibold)).lineLimit(1)
                            }
                            .padding(.horizontal, 12).padding(.vertical, 8)
                            .background(Capsule().fill(Color(hex: f.accent).opacity(on ? 0.35 : 0.12)))
                            .overlay(Capsule().stroke(Color(hex: f.accent), lineWidth: on ? 2 : 0))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(16)
        .glassCard(radius: 24)
    }

    // MARK: Réglages

    private var settingsBlock: some View {
        NavigationLink(value: AppPage.appSettings) {
            HStack(spacing: 12) {
                Image(systemName: "gearshape.fill").font(.title2).foregroundStyle(p.accent)
                VStack(alignment: .leading, spacing: 2) {
                    Text(TL("Réglages", "Settings")).font(.tako(.headline))
                    Text(TL("Confidentialité, notifications, langue, données, sauvegardes", "Privacy, notifications, language, data, backups"))
                        .font(.tako(.caption)).foregroundStyle(p.secondary)
                }
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(p.secondary)
            }
            .padding(16)
            .glassCard(radius: 24, interactive: true)
        }
        .buttonStyle(.plain)
    }

    // MARK: Briques

    private func groupTitle(_ t: String) -> some View {
        Text(t).font(.tako(.footnote, weight: .bold)).foregroundStyle(p.secondary).padding(.leading, 6)
    }

    private func pill(_ icon: String, _ text: String) -> some View {
        Label(text, systemImage: icon)
            .font(.tako(.caption, weight: .semibold))
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(Capsule().fill(p.accent.opacity(0.15)))
            .foregroundStyle(p.accent)
    }

    private func featureTile(_ f: Feature) -> some View {
        NavigationLink(value: f.page) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Image(systemName: f.icon).font(.title3).foregroundStyle(p.accent)
                        .frame(width: 38, height: 38)
                        .background(Circle().fill(p.accent.opacity(0.14)))
                    Spacer()
                    if f.page == .inbox, inbox.unread > 0 {
                        Text("\(inbox.unread)").font(.tako(.caption, weight: .bold)).padding(.horizontal, 8).padding(.vertical, 3)
                            .background(p.accent, in: Capsule()).foregroundStyle(.white)
                    }
                    Image(systemName: "arrow.up.right").font(.tako(.caption, weight: .bold)).foregroundStyle(p.secondary)
                }
                Text(f.title).font(.tako(.subheadline, weight: .bold)).lineLimit(1).minimumScaleFactor(0.8)
                Text(f.info).font(.tako(.caption)).foregroundStyle(p.secondary)
                    .lineLimit(3, reservesSpace: true)
                    .multilineTextAlignment(.leading)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassCard(radius: 20, interactive: true)
        }
        .buttonStyle(.plain)
    }

    private func row(_ page: AppPage, icon: String, title: String) -> some View {
        NavigationLink(value: page) {
            HStack(spacing: 12) {
                Image(systemName: icon).frame(width: 28).foregroundStyle(p.accent)
                Text(title).font(.tako(.body, weight: .semibold))
                Spacer()
                Image(systemName: "chevron.right").font(.tako(.caption, weight: .bold)).foregroundStyle(p.secondary)
            }
            .padding(.horizontal, 16).padding(.vertical, 14)
            .frame(maxWidth: .infinity)
            .glassCard(radius: 20, interactive: true)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Logo (cloche) réutilisable

// TakoBellShape vit désormais dans Shared/SharedUI.swift (partagé avec les widgets et la montre).

// MARK: - Avatars au logo

struct LogoAvatarStyle: Identifiable {
    var id: String
    var fr: String
    var en: String
    var colors: [Color]
    var stroke: Color
    var deco: String? = nil
    var name: String { TL(fr, en) }

    static let all: [LogoAvatarStyle] = [
        .init(id: "camel", fr: "Camel", en: "Camel", colors: [Color(hex: "#d9a066"), Color(hex: "#a8693a")], stroke: Color(hex: "#fff6ea")),
        .init(id: "night", fr: "Nuit", en: "Night", colors: [Color(hex: "#1b2140"), Color(hex: "#3a2a6b")], stroke: Color(hex: "#9fd3ff"), deco: "✦"),
        .init(id: "ocean", fr: "Océan", en: "Ocean", colors: [Color(hex: "#00b4d8"), Color(hex: "#0353a4")], stroke: .white),
        .init(id: "mint", fr: "Menthe", en: "Mint", colors: [Color(hex: "#7ee8b5"), Color(hex: "#21a179")], stroke: Color(hex: "#063b2a")),
        .init(id: "rose", fr: "Rose", en: "Pink", colors: [Color(hex: "#ff9ec7"), Color(hex: "#e0457b")], stroke: .white, deco: "♥"),
        .init(id: "pride", fr: "Fiertés", en: "Pride", colors: [Color(hex: "#e40303"), Color(hex: "#ff8c00"), Color(hex: "#ffed00"), Color(hex: "#008026"), Color(hex: "#24408e"), Color(hex: "#732982")], stroke: .white),
        .init(id: "mono", fr: "Minimal", en: "Minimal", colors: [.white, .white], stroke: .black),
        .init(id: "space", fr: "Astronaute", en: "Astronaut", colors: [Color(hex: "#05060f"), Color(hex: "#1d2b64")], stroke: Color(hex: "#ffd166"), deco: "🪐"),
        .init(id: "lsd", fr: "LSD", en: "LSD", colors: [Color(hex: "#ff00c8"), Color(hex: "#7b2ff7"), Color(hex: "#00e5ff")], stroke: Color(hex: "#fff200")),
        .init(id: "snow", fr: "Neige", en: "Snow", colors: [Color(hex: "#e8f4ff"), Color(hex: "#a9cdf0")], stroke: Color(hex: "#2b5d8c"), deco: "❄︎"),
        .init(id: "weed", fr: "Weed", en: "Weed", colors: [Color(hex: "#3f8f3a"), Color(hex: "#1f4d1c")], stroke: Color(hex: "#d8f5a2"), deco: "🌿"),
        .init(id: "cyber", fr: "Cyberpunk", en: "Cyberpunk", colors: [Color(hex: "#0d0221"), Color(hex: "#2a0a4a")], stroke: Color(hex: "#00fff0"), deco: "⚡︎"),
        .init(id: "leather", fr: "Cuir", en: "Leather", colors: [Color(hex: "#8a4b22"), Color(hex: "#4a240e")], stroke: Color(hex: "#f3d9a8")),
        .init(id: "gold", fr: "Or", en: "Gold", colors: [Color(hex: "#ffe29a"), Color(hex: "#c8902a")], stroke: Color(hex: "#5a3b00"), deco: "★"),
    ]
}

struct LogoAvatar: View {
    let style: LogoAvatarStyle
    var size: CGFloat = 64

    var body: some View {
        ZStack {
            LinearGradient(colors: style.colors, startPoint: .topLeading, endPoint: .bottomTrailing)
            if let d = style.deco {
                Text(d).font(.system(size: size * 0.2)).foregroundStyle(style.stroke.opacity(0.8))
                    .offset(x: size * 0.26, y: -size * 0.27)
            }
            TakoBellShape()
                .stroke(style.stroke, style: StrokeStyle(lineWidth: size * 0.075, lineCap: .round, lineJoin: .round))
                .padding(size * 0.06)
                .offset(y: size * 0.05)
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
    }

    @MainActor static func image(_ style: LogoAvatarStyle) -> UIImage? {
        let r = ImageRenderer(content: LogoAvatar(style: style, size: 512).clipShape(Rectangle()))
        r.scale = 1
        return r.uiImage
    }
}

// MARK: - Page Compte

struct AccountHubView: View {
    @EnvironmentObject private var profile: ProfileStore
    @EnvironmentObject private var account: AccountStore
    @EnvironmentObject private var journal: JournalStore
    @ObservedObject private var s = AppSettings.shared
    @Environment(\.palette) private var p
    @State private var photo: PhotosPickerItem?
    @State private var resetSent = false
    @State private var confirmLocal = false

    var body: some View {
        SettingsPage(kicker: TL("Compte", "Account"), title: TL("Mon compte", "My account"), icon: "person.crop.circle.fill") {
            SCard(title: TL("Photo de profil", "Profile picture")) {
                HStack(spacing: 16) {
                    AvatarView(size: 92)
                    VStack(alignment: .leading, spacing: 8) {
                        PhotosPicker(selection: $photo, matching: .images) {
                            Label(TL("Choisir une photo", "Choose a photo"), systemImage: "photo")
                        }
                        .buttonStyle(.glass)
                        if profile.avatar != nil {
                            Button(role: .destructive) { profile.setAvatar(nil) } label: { Text(TL("Retirer", "Remove")) }.font(.tako(.footnote))
                        }
                    }
                }
                Text(TL("Ou choisis un avatar TakoLogs :", "Or pick a TakoLogs avatar:")).font(.tako(.subheadline, weight: .semibold))
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 64), spacing: 12)], spacing: 12) {
                    ForEach(LogoAvatarStyle.all) { st in
                        Button {
                            if let img = LogoAvatar.image(st) { withAnimation { profile.setAvatar(img) } }
                        } label: {
                            VStack(spacing: 4) {
                                LogoAvatar(style: st, size: 58)
                                    .overlay(Circle().stroke(p.secondary.opacity(0.3), lineWidth: 1))
                                Text(st.name).font(.tako(.caption2)).lineLimit(1)
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(TL("Avatar ", "Avatar ") + st.name)
                    }
                }
            }

            SCard(title: TL("Identité", "Identity")) {
                TextField(TL("Ton prénom ou pseudo", "Your first name or nickname"), text: $profile.profile.firstName).takoField()
                NavigationLink { ProfileEditView() } label: {
                    Label(TL("Corps, tolérances et traitements", "Body, tolerance and medication"), systemImage: "slider.horizontal.3")
                }
                Text(TL("Ces infos restent sur ton \(TakoPlatform.device). Elles servent seulement à ajuster les dosages et les conseils.",
                        "This stays on your \(TakoPlatform.device). It's only used to tune dosages and advice."))
                    .font(.tako(.caption)).foregroundStyle(p.secondary)
            }

            SCard(title: TL("Où vivent tes données", "Where your data lives")) {
                storageOption(local: true)
                storageOption(local: false)
                Text(TL("Tu peux changer quand tu veux. Repasser en Local arrête la synchro mais ne supprime rien du cloud : tu peux supprimer ton compte et ses données depuis Confidentialité.",
                        "You can switch any time. Going back to Local stops syncing but deletes nothing from the cloud: you can delete your account and its data from Privacy."))
                    .font(.tako(.caption)).foregroundStyle(p.secondary)
            }

            SCard(title: TL("Compte TakoLogs", "TakoLogs account")) {
                if account.isSignedIn, let u = account.user {
                    Text(u.email).font(.tako(.subheadline, weight: .semibold))
                    if s.isCloud {
                        Toggle(TL("Synchronisation automatique", "Automatic sync"), isOn: $s.v.autoSync)
                        if let d = account.lastSync { Text(TL("Dernière synchro : ", "Last sync: ") + L10n.shared.dateTimeString(d)).font(.tako(.caption)).foregroundStyle(p.secondary) }
                        Button { Task { await account.sync(journal: journal) } } label: { Label(TL("Synchroniser", "Sync now"), systemImage: "arrow.triangle.2.circlepath") }
                            .buttonStyle(.glass)
                    }
                    Button {
                        Task { try? await account.forgot(email: u.email); resetSent = true }
                    } label: { Label(TL("Changer mon mot de passe (lien par e-mail)", "Change password (email link)"), systemImage: "key.fill") }
                    if resetSent { Text(T("login.resetSent")).font(.tako(.caption)).foregroundStyle(p.good) }
                    Button(role: .destructive) { Task { await account.logout() } } label: { Label(T("common.signOut"), systemImage: "rectangle.portrait.and.arrow.right") }
                } else {
                    Text(TL("Un compte n'est utile que pour TakoCloud (synchro entre appareils, fichiers). Sans compte, l'app marche entièrement.",
                            "An account is only needed for TakoCloud (sync between devices, files). Without one, the app works fully."))
                        .font(.tako(.caption)).foregroundStyle(p.secondary)
                    NavigationLink { AccountView() } label: { Label(TL("Se connecter ou créer un compte", "Sign in or create an account"), systemImage: "person.badge.plus") }
                        .buttonStyle(.glassProminent)
                }
            }

            NavigationLink(value: AppPage.takoCloud) {
                HStack(spacing: 12) {
                    Image(systemName: "folder.fill").font(.title2).foregroundStyle(p.accent)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(TL("Mes fichiers TakoCloud", "My TakoCloud files")).font(.tako(.headline))
                        Text(TL("Exports, photos, rapports : ajoute, renomme, supprime", "Exports, photos, reports: add, rename, delete"))
                            .font(.tako(.caption)).foregroundStyle(p.secondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.right").foregroundStyle(p.secondary)
                }
                .padding(16).glassCard(interactive: true)
            }
            .buttonStyle(.plain)
        }
        .onChange(of: photo) { _, item in
            Task {
                if let d = try? await item?.loadTransferable(type: Data.self), let img = UIImage(data: d) { profile.setAvatar(img) }
            }
        }
    }

    private func storageOption(local: Bool) -> some View {
        let selected = local ? !s.isCloud : s.isCloud
        return Button {
            withAnimation(.smooth) { s.v.storageMode = local ? "local" : "cloud" }
        } label: {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: local ? "iphone" : "icloud.fill").font(.title2).foregroundStyle(p.accent).frame(width: 32)
                VStack(alignment: .leading, spacing: 4) {
                    Text(local ? TL("Local uniquement", "Local only") : "TakoCloud").font(.tako(.headline))
                    Text(local
                         ? TL("Tout reste sur cet iPhone, rien ne part sur internet. Le plus confidentiel. Pense aux sauvegardes chiffrées.",
                              "Everything stays on this iPhone, nothing goes online. Most private. Remember encrypted backups.")
                         : TL("Journal synchronisé et fichiers en ligne, sur nos serveurs en Europe. Il faut un compte.",
                              "Journal synced and files online, on our servers in Europe. Requires an account."))
                        .font(.tako(.caption)).foregroundStyle(p.secondary).multilineTextAlignment(.leading)
                    if !local, selected, !account.isSignedIn {
                        Text(TL("Connecte-toi ci-dessous pour activer la synchro.", "Sign in below to turn on sync."))
                            .font(.tako(.caption, weight: .semibold)).foregroundStyle(p.accent)
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: selected ? "checkmark.circle.fill" : "circle").font(.title3).foregroundStyle(selected ? p.accent : p.secondary)
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(p.accent.opacity(selected ? 0.12 : 0.04)))
        }
        .buttonStyle(.plain)
    }
}
