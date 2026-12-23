import SwiftUI
import UIKit

// MARK: - 51.5 : notes enrichies (titre, gras, souligné, taille du texte, couleur du texte, couleur de fond)
//
// Le texte mis en forme est gardé en RTF dans `TimedNote.rich` ; `text` garde la version brute
// (recherche, export, partage, anciennes versions de l'app).

enum NotePalette {
    /// Fonds de note (nil = carte de verre par défaut).
    static let backgrounds: [String?] = [nil, "#F6E7B0", "#F9D2C4", "#F4C6D9", "#D9CCF2", "#C9DDF7", "#C8EBD9", "#E3D5C3", "#3A2C22", "#1E2633"]
    /// Couleurs du texte (nil = couleur du thème).
    static let inks: [String?] = [nil, "#C0392B", "#D35400", "#B7950B", "#1E8449", "#1F618D", "#7D3C98", "#8E5A2B", "#FFFFFF", "#000000"]

    static func isDark(_ hex: String?) -> Bool {
        guard let hex else { return false }
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(Color(hex: hex)).getRed(&r, green: &g, blue: &b, alpha: &a)
        return 0.299 * r + 0.587 * g + 0.114 * b < 0.5
    }
}

/// 51.9.1 : thème de note repris des thèmes de l'app (dégradé de fond + encre claire ou sombre).
enum NoteTheme {
    /// Thèmes proposés aux notes : tous ceux de l'app que l'utilisateur a débloqués.
    @MainActor static var available: [FantasyTheme] { FantasyTheme.all.filter { ThemeShop.shared.isUnlocked($0.id) } }
    static func find(_ id: String?) -> FantasyTheme? { id.flatMap { i in FantasyTheme.all.first { $0.id == i } } }
    static func colors(_ id: String?) -> [Color]? {
        guard let f = find(id) else { return nil }
        let hexes = f.blobs.isEmpty ? [f.bgDark, f.accent] : f.blobs
        return hexes.map { Color(hex: $0) }
    }
    static func isDark(_ id: String?) -> Bool { find(id).map { !$0.forceLight } ?? false }
}

extension TimedNote {
    /// Texte enrichi décodé (ou texte brut si la note n'a pas de mise en forme).
    func attributed(base: UIFont, color: UIColor) -> NSAttributedString {
        if let rich, let a = try? NSAttributedString(data: rich, options: [.documentType: NSAttributedString.DocumentType.rtf], documentAttributes: nil) {
            return a
        }
        return NSAttributedString(string: text, attributes: [.font: base, .foregroundColor: color])
    }
}

// MARK: Contrôleur de l'éditeur

@MainActor
final class RichNoteController: ObservableObject {
    weak var textView: UITextView?
    @Published var bold = false
    @Published var underline = false

    static let baseSize: CGFloat = 17

    func toggleBold() {
        apply { font, _ in
            let traits = font.fontDescriptor.symbolicTraits
            let new = traits.contains(.traitBold) ? traits.subtracting(.traitBold) : traits.union(.traitBold)
            return [.font: UIFont(descriptor: font.fontDescriptor.withSymbolicTraits(new) ?? font.fontDescriptor, size: font.pointSize)]
        }
    }

    func toggleItalic() {
        apply { font, _ in
            let traits = font.fontDescriptor.symbolicTraits
            let new = traits.contains(.traitItalic) ? traits.subtracting(.traitItalic) : traits.union(.traitItalic)
            return [.font: UIFont(descriptor: font.fontDescriptor.withSymbolicTraits(new) ?? font.fontDescriptor, size: font.pointSize)]
        }
    }

    func toggleUnderline() {
        apply { _, attrs in
            let on = (attrs[.underlineStyle] as? Int ?? 0) != 0
            return [.underlineStyle: on ? 0 : NSUnderlineStyle.single.rawValue]
        }
    }

    func resize(by delta: CGFloat) {
        apply { font, _ in
            [.font: font.withSize(min(40, max(11, font.pointSize + delta)))]
        }
    }

    func color(_ hex: String?, fallback: UIColor) {
        apply { _, _ in [.foregroundColor: hex.map { UIColor(Color(hex: $0)) } ?? fallback] }
    }

    /// Applique une mise en forme à la sélection, ou au texte qui va être tapé s'il n'y a pas de sélection.
    private func apply(_ change: (UIFont, [NSAttributedString.Key: Any]) -> [NSAttributedString.Key: Any]) {
        guard let tv = textView else { return }
        let range = tv.selectedRange
        if range.length == 0 {
            var attrs = tv.typingAttributes
            let font = attrs[.font] as? UIFont ?? .systemFont(ofSize: Self.baseSize)
            for (k, v) in change(font, attrs) { attrs[k] = v }
            tv.typingAttributes = attrs
        } else {
            let m = NSMutableAttributedString(attributedString: tv.attributedText)
            m.enumerateAttributes(in: range) { attrs, r, _ in
                let font = attrs[.font] as? UIFont ?? .systemFont(ofSize: Self.baseSize)
                m.addAttributes(change(font, attrs), range: r)
            }
            tv.attributedText = m
            tv.selectedRange = range
            tv.delegate?.textViewDidChange?(tv)
        }
        refreshState()
        Haptics.tap()
    }

    /// 51.9.1 : insère un texte (mention @pseudo) à l'endroit du curseur, à la couleur d'accent.
    func insert(_ text: String, ink: UIColor, accent: UIColor) {
        guard let tv = textView else { return }
        let m = NSMutableAttributedString(attributedString: tv.attributedText ?? NSAttributedString())
        let font = UIFont.systemFont(ofSize: Self.baseSize, weight: .semibold)
        let piece = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: accent])
        let loc = min(max(0, tv.selectedRange.location), m.length)
        m.replaceCharacters(in: NSRange(location: loc, length: tv.selectedRange.length), with: piece)
        tv.attributedText = m
        tv.selectedRange = NSRange(location: loc + piece.length, length: 0)
        tv.typingAttributes = [.font: UIFont.systemFont(ofSize: Self.baseSize), .foregroundColor: ink]
        tv.delegate?.textViewDidChange?(tv)
        Haptics.tap()
    }

    func refreshState() {
        guard let tv = textView else { return }
        let attrs: [NSAttributedString.Key: Any]
        if tv.selectedRange.length > 0, tv.selectedRange.location < tv.attributedText.length {
            attrs = tv.attributedText.attributes(at: tv.selectedRange.location, effectiveRange: nil)
        } else {
            attrs = tv.typingAttributes
        }
        bold = (attrs[.font] as? UIFont)?.fontDescriptor.symbolicTraits.contains(.traitBold) ?? false
        underline = (attrs[.underlineStyle] as? Int ?? 0) != 0
    }
}

// MARK: Éditeur

struct RichNoteEditor: UIViewRepresentable {
    @Binding var note: TimedNote
    let controller: RichNoteController
    let ink: UIColor

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UITextView {
        let tv = UITextView()
        tv.backgroundColor = .clear
        tv.font = .systemFont(ofSize: RichNoteController.baseSize)
        tv.textColor = ink
        tv.isScrollEnabled = true
        tv.alwaysBounceVertical = true
        tv.textContainerInset = UIEdgeInsets(top: 12, left: 8, bottom: 12, right: 8)
        tv.attributedText = note.attributed(base: .systemFont(ofSize: RichNoteController.baseSize), color: ink)
        tv.typingAttributes = [.font: UIFont.systemFont(ofSize: RichNoteController.baseSize), .foregroundColor: ink]
        tv.delegate = context.coordinator
        controller.textView = tv
        return tv
    }

    func updateUIView(_ tv: UITextView, context: Context) {
        context.coordinator.parent = self
        controller.textView = tv
    }

    final class Coordinator: NSObject, UITextViewDelegate {
        var parent: RichNoteEditor
        init(_ p: RichNoteEditor) { parent = p }

        func textViewDidChange(_ tv: UITextView) {
            let a = tv.attributedText ?? NSAttributedString()
            parent.note.text = a.string
            parent.note.rich = try? a.data(from: NSRange(location: 0, length: a.length),
                                           documentAttributes: [.documentType: NSAttributedString.DocumentType.rtf])
        }
        func textViewDidChangeSelection(_ tv: UITextView) {
            Task { @MainActor in self.parent.controller.refreshState() }
        }
    }
}

// MARK: Affichage (lecture seule, hauteur ajustée)

struct RichNoteText: UIViewRepresentable {
    let note: TimedNote
    let ink: UIColor
    var baseSize: CGFloat = 16

    func makeUIView(context: Context) -> UITextView {
        let tv = UITextView()
        tv.isEditable = false
        tv.isSelectable = true
        tv.isScrollEnabled = false
        tv.backgroundColor = .clear
        tv.textContainerInset = .zero
        tv.textContainer.lineFragmentPadding = 0
        tv.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return tv
    }

    func updateUIView(_ tv: UITextView, context: Context) {
        tv.attributedText = note.attributed(base: .systemFont(ofSize: baseSize), color: ink)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UITextView, context: Context) -> CGSize? {
        let w = proposal.width ?? 300
        let s = uiView.sizeThatFits(CGSize(width: w, height: .greatestFiniteMagnitude))
        return CGSize(width: w, height: ceil(s.height))
    }
}

/// Contenu d'une note (titre + texte enrichi + pièces jointes) sur son fond.
struct RichNoteCard: View {
    let note: TimedNote
    @Environment(\.palette) private var p

    var body: some View {
        let themed = NoteTheme.colors(note.theme)
        let dark = themed != nil ? NoteTheme.isDark(note.theme) : NotePalette.isDark(note.background)
        let ink: UIColor = (note.background == nil && themed == nil) ? UIColor(p.foreground) : (dark ? .white : UIColor(red: 0.16, green: 0.12, blue: 0.08, alpha: 1))
        VStack(alignment: .leading, spacing: 6) {
            if !note.title.isEmpty {
                Text(note.title).font(.tako(.headline, weight: .bold)).foregroundStyle(Color(ink))
            }
            if note.rich != nil {
                RichNoteText(note: note, ink: ink)
            } else if !note.text.isEmpty {
                Text(note.text).font(.tako(.callout)).foregroundStyle(Color(ink))
            }
            if !note.attachments.isEmpty { AttachmentStrip(attachments: note.attachments) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(note.background == nil && themed == nil ? 0 : 12)
        .background {
            if let themed {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(LinearGradient(colors: themed, startPoint: .topLeading, endPoint: .bottomTrailing))
            } else if let bg = note.background {
                RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color(hex: bg))
            }
        }
    }
}

// MARK: Feuille d'édition

/// Nouvelle note ou modification d'une note de session.
struct RichNoteSheet: View {
    @State var note: TimedNote
    var isNew = false
    var onSave: (TimedNote) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.palette) private var p
    @StateObject private var editor = RichNoteController()

    @State private var dropping = false
    @State private var mentioning = false

    private var themed: [Color]? { NoteTheme.colors(note.theme) }

    private var ink: UIColor {
        if themed != nil { return NoteTheme.isDark(note.theme) ? .white : UIColor(red: 0.16, green: 0.12, blue: 0.08, alpha: 1) }
        return note.background == nil ? UIColor(p.foreground) : (NotePalette.isDark(note.background) ? .white : UIColor(red: 0.16, green: 0.12, blue: 0.08, alpha: 1))
    }

    /// Photo déposée dans la note (glisser depuis Photos, Fichiers, Safari…).
    private func drop(_ items: [Data]) -> Bool {
        var added = false
        for data in items where UIImage(data: data) != nil {
            if let a = NoteMedia.save(data, ext: "jpg", kind: .photo) { note.attachments.append(a); added = true }
        }
        if added { Trophies.shared.event(.notePhoto); Haptics.success() }
        return added
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 0) {
                        TextField(TL("Titre", "Title"), text: $note.title)
                            .font(.tako(.title3, weight: .bold))
                            .foregroundStyle(Color(ink))
                            .padding(.horizontal, 14).padding(.top, 14)
                        RichNoteEditor(note: $note, controller: editor, ink: ink)
                            .frame(minHeight: 260)
                    }
                    .background {
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .fill(themed.map { AnyShapeStyle(LinearGradient(colors: $0, startPoint: .topLeading, endPoint: .bottomTrailing)) }
                                  ?? AnyShapeStyle(note.background.map { Color(hex: $0) } ?? Color.clear))
                    }
                    .glassCard(radius: 20)
                    .overlay {
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .strokeBorder(p.accent, style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
                            .opacity(dropping ? 1 : 0)
                    }
                    .dropDestination(for: Data.self) { items, _ in drop(items) } isTargeted: { dropping = $0 }

                    formatBar

                    VStack(alignment: .leading, spacing: 8) {
                        Text(TL("Couleur du texte", "Text colour")).font(.tako(.footnote, weight: .bold)).foregroundStyle(p.secondary)
                        swatches(NotePalette.inks, selected: "-") { hex in editor.color(hex, fallback: ink) }
                        Text(TL("Sélectionne du texte pour le colorer, ou choisis une couleur avant d’écrire.", "Select text to colour it, or pick a colour before typing."))
                            .font(.tako(.caption2)).foregroundStyle(p.secondary)
                    }
                    .padding(14).glassCard(radius: 20)

                    VStack(alignment: .leading, spacing: 8) {
                        Text(TL("Couleur de la note", "Note colour")).font(.tako(.footnote, weight: .bold)).foregroundStyle(p.secondary)
                        swatches(NotePalette.backgrounds, selected: note.background) { hex in
                            note.background = hex; note.theme = nil
                            if hex != nil { Trophies.shared.event(.noteTheme) }
                        }
                    }
                    .padding(14).glassCard(radius: 20)

                    VStack(alignment: .leading, spacing: 8) {
                        Text(TL("Thème de la note", "Note theme")).font(.tako(.footnote, weight: .bold)).foregroundStyle(p.secondary)
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 10) {
                                Button {
                                    note.theme = nil
                                } label: {
                                    VStack(spacing: 4) {
                                        RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.ultraThinMaterial).frame(width: 52, height: 52)
                                            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(p.accent, lineWidth: note.theme == nil ? 2 : 0))
                                        Text(TL("Aucun", "None")).font(.tako(.caption2))
                                    }
                                }
                                .buttonStyle(.plain)
                                ForEach(NoteTheme.available) { f in
                                    Button {
                                        note.theme = f.id; note.background = nil
                                        Trophies.shared.event(.noteTheme)
                                    } label: {
                                        VStack(spacing: 4) {
                                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                                .fill(LinearGradient(colors: f.blobs.map { Color(hex: $0) }, startPoint: .topLeading, endPoint: .bottomTrailing))
                                                .frame(width: 52, height: 52)
                                                .overlay(Text(f.emoji).font(.title3))
                                                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(p.accent, lineWidth: note.theme == f.id ? 2 : 0))
                                            Text(f.name).font(.tako(.caption2)).lineLimit(1).frame(width: 58)
                                        }
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        .scrollClipDisabled()
                        Text(TL("Les thèmes verrouillés apparaissent une fois débloqués.", "Locked themes show up once unlocked."))
                            .font(.tako(.caption2)).foregroundStyle(p.secondary)
                    }
                    .padding(14).glassCard(radius: 20)

                    VStack(alignment: .leading, spacing: 10) {
                        Text(TL("Pièces jointes", "Attachments")).font(.tako(.footnote, weight: .bold)).foregroundStyle(p.secondary)
                        Text(TL("Tu peux aussi glisser une photo directement dans la note.", "You can also drag a photo straight into the note."))
                            .font(.tako(.caption2)).foregroundStyle(p.secondary)
                        AttachmentPicker(attachments: $note.attachments)
                        if !note.attachments.isEmpty { AttachmentStrip(attachments: note.attachments) }
                    }
                    .padding(14).glassCard(radius: 20)

                    DatePicker(TL("Heure", "Time"), selection: $note.time, displayedComponents: [.date, .hourAndMinute])
                        .padding(14).glassCard(radius: 20)
                }
                .padding(16)
            }
            .scrollDismissesKeyboard(.interactively)
            .takoScreen()
            .navigationTitle(isNew ? TL("Nouvelle note", "New note") : TL("Modifier la note", "Edit note"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(T("common.cancel")) { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { mentioning = true } label: { Image(systemName: "at") }
                        .accessibilityLabel(TL("Identifier un contact", "Tag a contact"))
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(T("common.save")) {
                        var n = note
                        n.title = n.title.trimmingCharacters(in: .whitespacesAndNewlines)
                        onSave(n); Trophies.shared.event(n.rich != nil || !n.title.isEmpty ? .richNote : .note); dismiss()
                    }
                    .disabled(note.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && note.attachments.isEmpty && note.title.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .sheet(isPresented: $mentioning) {
                MentionPicker { person in
                    editor.insert("@" + person.username + " ", ink: ink, accent: UIColor(p.accent))
                    Trophies.shared.event(.mention)
                }
            }
        }
    }

    private var formatBar: some View {
        HStack(spacing: 8) {
            tool("bold", on: editor.bold) { editor.toggleBold() }
            tool("italic") { editor.toggleItalic() }
            tool("underline", on: editor.underline) { editor.toggleUnderline() }
            Divider().frame(height: 28)
            tool("textformat.size.smaller") { editor.resize(by: -2) }
            tool("textformat.size.larger") { editor.resize(by: 2) }
            Spacer()
        }
        .padding(10).glassCard(radius: 18)
    }

    private func tool(_ icon: String, on: Bool = false, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 16, weight: .semibold)).frame(width: 40, height: 36)
                .background(on ? p.accent.opacity(0.25) : Color.clear, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func swatches(_ list: [String?], selected: String?, pick: @escaping (String?) -> Void) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(Array(list.enumerated()), id: \.offset) { _, hex in
                    Button { Haptics.tap(); pick(hex) } label: {
                        ZStack {
                            Circle().fill(hex.map { Color(hex: $0) } ?? p.foreground.opacity(0.08))
                            if hex == nil { Image(systemName: "circle.slash").font(.system(size: 14)).foregroundStyle(p.secondary) }
                        }
                        .frame(width: 32, height: 32)
                        .overlay(Circle().stroke(hex == selected ? p.accent : Color.primary.opacity(0.15), lineWidth: hex == selected ? 3 : 1))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 2)
        }
    }
}


// MARK: - 51.9.1 : identifier un contact avec son arobase

/// Choisit un contact (ou un pseudo tapé à la main) pour l'insérer dans une note.
struct MentionPicker: View {
    var onPick: (SocialPerson) -> Void
    @ObservedObject private var social = SocialStore.shared
    @Environment(\.dismiss) private var dismiss
    @Environment(\.palette) private var p
    @State private var query = ""
    @State private var found: [SocialPerson] = []

    private var contacts: [SocialPerson] {
        let q = query.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "@ "))
        let all = social.contacts.friends
        return q.isEmpty ? all : all.filter { $0.username.lowercased().contains(q) || $0.name.lowercased().contains(q) }
    }

    var body: some View {
        NavigationStack {
            PageScroll {
                SectionHeader(kicker: TL("Mention", "Mention"), title: TL("Identifier quelqu'un", "Tag someone"),
                              subtitle: TL("Son pseudo s'insère dans la note. Rien n'est envoyé : la note reste privée.",
                                           "Their username goes into the note. Nothing is sent: the note stays private."),
                              icon: "at")
                HStack {
                    Text("@").foregroundStyle(p.secondary)
                    TextField(TL("Pseudo", "Username"), text: $query)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                        .onSubmit { Task { found = await social.search(query) } }
                }
                .padding(10).glassRow(radius: 14)

                ForEach(contacts) { row($0) }
                if !found.isEmpty {
                    Text(TL("Autres membres", "Other members")).font(.tako(.footnote, weight: .bold)).foregroundStyle(p.secondary)
                    ForEach(found.filter { f in !contacts.contains(where: { $0.id == f.id }) }) { row($0) }
                }
                if contacts.isEmpty, found.isEmpty {
                    Button { Task { found = await social.search(query) } } label: {
                        Label(TL("Chercher @\(query.lowercased())", "Search @\(query.lowercased())"), systemImage: "magnifyingglass")
                    }
                    .buttonStyle(.bordered).tint(p.accent)
                    .disabled(query.trimmingCharacters(in: .whitespaces).count < 2)
                }
            }
            .navigationTitle(TL("Identifier", "Tag"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(T("common.cancel")) { dismiss() } } }
            .task { await social.refresh() }
        }
        .presentationDetents([.medium, .large])
    }

    private func row(_ person: SocialPerson) -> some View {
        Button {
            onPick(person); dismiss()
        } label: {
            HStack(spacing: 12) {
                ContactAvatar(person: person, size: 34)
                Text(person.display).font(.tako(.subheadline, weight: .bold))
                Spacer()
                Image(systemName: "plus.circle.fill").foregroundStyle(p.accent)
            }
            .padding(.horizontal, 12).padding(.vertical, 10).glassRow(radius: 16)
        }
        .buttonStyle(.plain)
    }
}
