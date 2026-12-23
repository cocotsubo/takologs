import StoreKit
import SwiftUI

// MARK: - 51.9 : thèmes à débloquer (achat intégré ou trophée)
//
// Chaque thème non gratuit se débloque de deux façons : en gagnant un trophée précis,
// ou par un achat unique. Le prix suit le travail demandé par le thème :
//   0,99 € palette + particules · 1,99 € décor dessiné · 2,99 € matière sur mesure (cuir, Aero, skéo).
// Les thèmes qui portent le nom d'une marque ou d'une œuvre ne sont jamais vendus : trophée seulement.
// Les trophées choisis ne récompensent jamais une prise (découverte, pauses, musique, contacts).

struct ThemeUnlock {
    enum Tier: Int { case t099 = 1, t199, t299
        var fallbackPrice: String { switch self { case .t099: return "0,99 €"; case .t199: return "1,99 €"; case .t299: return "2,99 €" } }
    }
    var trophy: String
    var tier: Tier?          // nil = pas en vente

    static let free: Set<String> = ["camel", "oled", "minimal", "ios"]

    static let rules: [String: ThemeUnlock] = [
        "noel": .init(trophy: "architect", tier: .t099),
        "amour": .init(trophy: "friend", tier: .t099),
        "labo": .init(trophy: "pharmacist", tier: .t099),
        "halloween": .init(trophy: "curious", tier: .t099),
        "neon": .init(trophy: "music-10", tier: .t099),
        "eden": .init(trophy: "off-7", tier: .t099),
        "pride": .init(trophy: "share", tier: .t099),
        "neige": .init(trophy: "off-3", tier: .t099),
        "weed": .init(trophy: "quick-maker", tier: .t099),
        "gold": .init(trophy: "stylist", tier: .t099),
        "galaxie": .init(trophy: "off-30", tier: .t199),
        "astronaute": .init(trophy: "off-90", tier: .t199),
        "lsd": .init(trophy: "music-1", tier: .t199),
        "cyberpunk": .init(trophy: "music-50", tier: .t199),
        "sable": .init(trophy: "off-14", tier: .t199),
        "feu": .init(trophy: "reader", tier: .t199),
        "bolide": .init(trophy: "off-1", tier: .t199),
        "coucher": .init(trophy: "storyteller", tier: .t199),
        "bliss": .init(trophy: "export", tier: .t199),
        // 60.0
        "leopard": .init(trophy: "portrait", tier: .t199),
        "encyclo": .init(trophy: "neuro", tier: .t199),
        "archives": .init(trophy: "historian", tier: .t199),
        "retro": .init(trophy: "trophy-hunter", tier: .t299),
        "futur": .init(trophy: "cloud", tier: .t299),
        "aero": .init(trophy: "username", tier: .t299),
        "skeuo": .init(trophy: "notes-20", tier: .t299),
        "cuirnoir": .init(trophy: "completionist", tier: .t299),
        "developpeur": .init(trophy: "explorer", tier: .t299),
        // Noms de marques / d'œuvres : jamais vendus.
        "gta6": .init(trophy: "collector", tier: nil),
        "breakingbad": .init(trophy: "notes", tier: nil),
        "matrix": .init(trophy: "ai-friend", tier: nil),
        "hermes": .init(trophy: "friends-5", tier: nil),
        "purpledrank": .init(trophy: "off-7", tier: nil),
    ]
}

@MainActor
final class ThemeShop: ObservableObject {
    static let shared = ThemeShop()
    static let productPrefix = "com.takohelp.takologs.theme."

    @Published private(set) var owned: Set<String>
    @Published private(set) var products: [String: Product] = [:]
    @Published var purchasing: String?
    @Published var lastError: String?
    /// Propriétaire de l'app (compte propriétaire côté serveur, console admin ou espace développeur) : tout est ouvert.
    @Published private(set) var ownerAccount: Bool = UserDefaults.standard.bool(forKey: "takologs-owner-account")

    private let ownedKey = "takologs-themes-owned"
    private var updates: Task<Void, Never>?

    private init() {
        owned = Set(UserDefaults.standard.stringArray(forKey: ownedKey) ?? [])
        // Migration : le thème déjà utilisé avant la 51.9 reste ouvert.
        if !UserDefaults.standard.bool(forKey: "takologs-themes-migrated") {
            UserDefaults.standard.set(true, forKey: "takologs-themes-migrated")
            if let data = UserDefaults.standard.data(forKey: "takologs-theme-settings-v1"),
               let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let f = obj["fantasy"] as? String { owned.insert(f) }
            save()
        }
        updates = Task { [weak self] in
            for await r in StoreKit.Transaction.updates {
                if case .verified(let t) = r { await self?.grant(t); await t.finish() }
            }
        }
    }

    var isOwner: Bool {
        ownerAccount || DevMode.unlocked || Keychain.get("takologs-admin-token") != nil
    }

    func setOwner(_ v: Bool) {
        ownerAccount = v
        UserDefaults.standard.set(v, forKey: "takologs-owner-account")
    }

    func isUnlocked(_ id: String?) -> Bool {
        guard let id else { return true }
        if isOwner || ThemeUnlock.free.contains(id) || owned.contains(id) { return true }
        guard let rule = ThemeUnlock.rules[id] else { return true }
        return Trophies.shared.unlocked[rule.trophy] != nil
    }

    func trophy(for id: String) -> Trophy? {
        guard let r = ThemeUnlock.rules[id] else { return nil }
        return Trophies.all.first { $0.id == r.trophy }
    }

    func price(for id: String) -> String? {
        guard let tier = ThemeUnlock.rules[id]?.tier else { return nil }
        return products[id]?.displayPrice ?? tier.fallbackPrice
    }

    // MARK: StoreKit 2

    func loadProducts() async {
        let ids = ThemeUnlock.rules.filter { $0.value.tier != nil }.map { Self.productPrefix + $0.key }
        if let list = try? await Product.products(for: ids) {
            var m: [String: Product] = [:]
            for p in list { m[String(p.id.dropFirst(Self.productPrefix.count))] = p }
            products = m
        }
        await refreshEntitlements()
    }

    func refreshEntitlements() async {
        for await r in StoreKit.Transaction.currentEntitlements {
            if case .verified(let t) = r { grant(t) }
        }
    }

    private func grant(_ t: StoreKit.Transaction) {
        guard t.productID.hasPrefix(Self.productPrefix), t.revocationDate == nil else { return }
        owned.insert(String(t.productID.dropFirst(Self.productPrefix.count)))
        save()
    }

    func buy(_ id: String) async -> Bool {
        lastError = nil
        if products[id] == nil { await loadProducts() }
        guard let product = products[id] else {
            lastError = TL("Achat indisponible pour l'instant (boutique non joignable).", "Purchase unavailable right now (store unreachable).")
            return false
        }
        purchasing = id; defer { purchasing = nil }
        do {
            switch try await product.purchase() {
            case .success(let v):
                if case .verified(let t) = v { grant(t); await t.finish(); return true }
                lastError = TL("Achat non vérifié.", "Unverified purchase.")
            case .pending: lastError = TL("Achat en attente de validation.", "Purchase pending approval.")
            case .userCancelled: break
            @unknown default: break
            }
        } catch { lastError = error.localizedDescription }
        return false
    }

    func restore() async {
        try? await AppStore.sync()
        await refreshEntitlements()
    }

    private func save() { UserDefaults.standard.set(Array(owned), forKey: ownedKey) }
}

// MARK: - Fiche de déblocage

struct ThemeUnlockSheet: View {
    let theme: FantasyTheme
    var onUnlocked: () -> Void = {}
    @ObservedObject private var shop = ThemeShop.shared
    @ObservedObject private var trophies = Trophies.shared
    @EnvironmentObject private var router: Router
    @Environment(\.dismiss) private var dismiss
    @Environment(\.palette) private var p

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    Text(theme.emoji).font(.system(size: 56))
                        .frame(width: 110, height: 110)
                        .background(LinearGradient(colors: theme.blobs.map { Color(hex: $0) }, startPoint: .topLeading, endPoint: .bottomTrailing),
                                    in: RoundedRectangle(cornerRadius: 28, style: .continuous))
                        .overlay(alignment: .bottomTrailing) {
                            Image(systemName: "lock.fill").font(.title3).padding(8).background(.ultraThinMaterial, in: Circle()).offset(x: 8, y: 8)
                        }
                    Text(TL("Thème \(theme.name)", "\(theme.name) theme")).font(.tako(.title2, weight: .bold))
                    Text(TL("Débloque-le en gagnant un trophée ou en l'achetant une fois pour toutes.",
                            "Unlock it by earning a trophy or buying it once and for all."))
                        .font(.tako(.subheadline)).foregroundStyle(p.secondary).multilineTextAlignment(.center)

                    if let t = shop.trophy(for: theme.id) {
                        VStack(alignment: .leading, spacing: 8) {
                            Label(TL("Avec un trophée", "With a trophy"), systemImage: "trophy.fill").font(.tako(.headline)).foregroundStyle(p.accent)
                            HStack(spacing: 12) {
                                Text(t.emoji).font(.system(size: 34))
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(t.title).font(.tako(.subheadline, weight: .bold))
                                    Text(t.detail).font(.tako(.caption)).foregroundStyle(p.secondary)
                                    ProgressView(value: trophies.progress(t)).tint(p.accent)
                                }
                            }
                            Button { dismiss(); router.open(.trophies) } label: {
                                Text(TL("Voir les trophées", "See trophies")).font(.tako(.footnote, weight: .bold))
                            }
                            .buttonStyle(.bordered).tint(p.accent)
                        }
                        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 20)
                    }

                    if let price = shop.price(for: theme.id) {
                        VStack(alignment: .leading, spacing: 8) {
                            Label(TL("Ou l'acheter", "Or buy it"), systemImage: "bag.fill").font(.tako(.headline)).foregroundStyle(p.accent)
                            Text(TL("Achat unique, valable sur tous tes appareils avec le même identifiant Apple.",
                                    "One-time purchase, on all your devices with the same Apple Account."))
                                .font(.tako(.caption)).foregroundStyle(p.secondary)
                            Button {
                                Task { if await shop.buy(theme.id) { onUnlocked(); dismiss() } }
                            } label: {
                                HStack {
                                    if shop.purchasing == theme.id { ProgressView() }
                                    Text(TL("Débloquer pour \(price)", "Unlock for \(price)")).font(.tako(.subheadline, weight: .bold))
                                }
                                .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.borderedProminent).tint(p.accent).disabled(shop.purchasing != nil)
                            Button { Task { await shop.restore(); if shop.isUnlocked(theme.id) { onUnlocked(); dismiss() } } } label: {
                                Text(TL("Restaurer mes achats", "Restore purchases")).font(.tako(.caption))
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 20)
                    } else {
                        Text(TL("Ce thème ne s'achète pas : il se gagne uniquement avec son trophée.",
                                "This theme can't be bought: it's earned only with its trophy."))
                            .font(.tako(.caption)).foregroundStyle(p.secondary).multilineTextAlignment(.center)
                    }
                    if let e = shop.lastError { Text(e).font(.tako(.footnote)).foregroundStyle(p.danger) }
                }
                .padding(20)
            }
            .takoScreen()
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button(TL("Fermer", "Close")) { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
        .task { if shop.products.isEmpty { await shop.loadProducts() } }
    }
}

/// Petit cadenas posé sur une vignette de thème verrouillé.
struct ThemeLockBadge: View {
    let id: String
    @ObservedObject private var shop = ThemeShop.shared
    var body: some View {
        if !shop.isUnlocked(id) {
            Image(systemName: "lock.fill").font(.system(size: 10, weight: .bold)).foregroundStyle(.white)
                .padding(5).background(Circle().fill(.black.opacity(0.55)))
        }
    }
}
