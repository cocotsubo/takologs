import SwiftUI
import UIKit
import WidgetKit

// MARK: - 60.0 : widget « Contacts » (raccourcis vers les discussions TakoApp)

struct ContactsEntry: TimelineEntry {
    let date: Date
    let snap: WidgetSnapshot
    let contacts: [WidgetContact]
}

struct ContactsProvider: TimelineProvider {
    private static let sample: [WidgetContact] = [
        WidgetContact(id: "a", display: "@luna", initial: "L", hue: 0.75, hasPhoto: false),
        WidgetContact(id: "b", display: "@max", initial: "M", hue: 0.1, hasPhoto: false),
        WidgetContact(id: "c", display: "@sam", initial: "S", hue: 0.45, hasPhoto: false),
        WidgetContact(id: "d", display: "@noa", initial: "N", hue: 0.6, hasPhoto: false),
    ]
    func placeholder(in context: Context) -> ContactsEntry { ContactsEntry(date: .now, snap: .preview, contacts: Self.sample) }
    func getSnapshot(in context: Context, completion: @escaping (ContactsEntry) -> Void) {
        let list = ContactsShare.load()
        completion(ContactsEntry(date: .now, snap: WidgetSnapshot.load(), contacts: context.isPreview && list.isEmpty ? Self.sample : list))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<ContactsEntry>) -> Void) {
        let e = ContactsEntry(date: .now, snap: WidgetSnapshot.load(), contacts: ContactsShare.load())
        completion(Timeline(entries: [e], policy: .after(.now.addingTimeInterval(6 * 3600))))
    }
}

struct ContactsWidgetView: View {
    let entry: ContactsEntry
    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let s = entry.snap
        let dark = scheme == .dark || WidgetSkin.leather(s.skin) != nil || s.skinDark == true
        let a = WidgetSkin.accent(hex: s.accentHex, hue: s.hue, dark: dark)
        let n = family == .systemSmall ? 4 : (family == .systemLarge ? 8 : 4)
        let list = Array(entry.contacts.prefix(n))
        VStack(alignment: .leading, spacing: 8) {
            if family != .systemSmall {
                Label(s.tr("Contacts", "Contacts"), systemImage: "bubble.left.and.text.bubble.right.fill")
                    .font(TakoFonts.heading(14)).foregroundStyle(a)
            }
            if list.isEmpty {
                Spacer(minLength: 0)
                Text(s.tr("Ouvre TakoApp pour ajouter tes contacts ici.", "Open TakoApp to add your contacts here."))
                    .font(TakoFonts.body(12)).foregroundStyle(.secondary)
                Spacer(minLength: 0)
            } else {
                let cols = family == .systemSmall ? 2 : 4
                let rows = stride(from: 0, to: list.count, by: cols).map { Array(list[$0..<min($0 + cols, list.count)]) }
                VStack(spacing: family == .systemSmall ? 6 : 10) {
                    ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                        HStack(spacing: 0) {
                            ForEach(row) { c in
                                Link(destination: URL(string: "takologs://messages?user=\(c.id)")!) { bubble(c, accent: a) }
                                    .frame(maxWidth: .infinity)
                            }
                            if row.count < cols { ForEach(0..<(cols - row.count), id: \.self) { _ in Color.clear.frame(maxWidth: .infinity) } }
                        }
                    }
                }
                .frame(maxHeight: .infinity)
            }
        }
        .containerBackground(for: .widget) {
            if let cols = WidgetSkin.gradient(s.skinColors) {
                LinearGradient(colors: cols, startPoint: .topLeading, endPoint: .bottomTrailing)
            } else {
                LinearGradient(colors: [a.opacity(0.16), a.opacity(0.04)], startPoint: .topLeading, endPoint: .bottomTrailing)
            }
        }
        .environment(\.colorScheme, WidgetSkin.leather(s.skin) != nil ? .dark : (s.skinDark.map { $0 ? .dark : .light } ?? scheme))
        .widgetURL(URL(string: "takologs://messages"))
    }

    private func bubble(_ c: WidgetContact, accent: Color) -> some View {
        let size: CGFloat = family == .systemSmall ? 46 : 50
        return VStack(spacing: 3) {
            ZStack {
                if c.hasPhoto, let u = ContactsShare.photoURL(c.id), let img = UIImage(contentsOfFile: u.path) {
                    Image(uiImage: img).resizable().scaledToFill()
                } else {
                    Circle().fill(LinearGradient(colors: [Color(hue: c.hue, saturation: 0.55, brightness: 0.85), Color(hue: c.hue, saturation: 0.7, brightness: 0.6)],
                                                 startPoint: .topLeading, endPoint: .bottomTrailing))
                    Text(c.initial).font(.system(size: size * 0.42, weight: .bold, design: .rounded)).foregroundStyle(.white)
                }
            }
            .frame(width: size, height: size)
            .clipShape(Circle())
            .overlay(Circle().stroke(accent.opacity(0.5), lineWidth: 1))
            if family != .systemSmall {
                Text(c.display).font(TakoFonts.body(10, weight: .semibold)).lineLimit(1)
            }
        }
    }
}

struct ContactsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "TakoContactsWidget", provider: ContactsProvider()) { ContactsWidgetView(entry: $0).font(TakoFonts.body(13)) }
            .configurationDisplayName("Contacts")
            .description("Tes contacts TakoApp en un geste.")
            .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}
