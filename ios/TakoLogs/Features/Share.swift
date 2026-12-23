import SwiftUI
import UIKit

// MARK: - Rendu image / PDF

@MainActor
enum ShareRenderer {
    /// Story 1080 × 1920 (rendue en 360 × 640 × 3), opaque, en JPEG.
    /// 60.0 : l'ancien PNG gardait une couche alpha et pesait plusieurs Mo, ce que certaines apps (Instagram) refusaient.
    static func storyJPEG<V: View>(_ view: V) -> Data? {
        let r = ImageRenderer(content: view.frame(width: 360, height: 640).clipped())
        r.scale = 3
        r.isOpaque = true
        guard let img = r.uiImage else { return nil }
        // Ré-encode dans un contexte sRGB opaque, exactement 1080 × 1920.
        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = 1
        fmt.opaque = true
        fmt.preferredRange = .standard
        let size = CGSize(width: 1080, height: 1920)
        let flat = UIGraphicsImageRenderer(size: size, format: fmt).image { ctx in
            UIColor.black.setFill(); ctx.fill(CGRect(origin: .zero, size: size))
            img.draw(in: CGRect(origin: .zero, size: size))
        }
        return flat.jpegData(compressionQuality: 0.9)
    }

    static func storyImage<V: View>(_ view: V, name: String) -> URL? {
        guard let data = storyJPEG(view) else { return nil }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name + ".jpg")
        try? FileManager.default.removeItem(at: url)
        try? data.write(to: url, options: .atomic)
        return url
    }

    /// PDF A4 (595 × 842 pt). 60.0 : plusieurs pages si le contenu dépasse, au lieu de le couper.
    /// Une vue faite de pages A4 empilées (SessionPDFDocument) tombe pile sur les sauts de page.
    static func pdf<V: View>(_ view: V, name: String) -> URL? {
        let page = CGSize(width: 595, height: 842)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name + ".pdf")
        // Mesure de la hauteur naturelle.
        let probe = ImageRenderer(content: view.frame(width: page.width))
        probe.proposedSize = ProposedViewSize(width: page.width, height: nil)
        var natural = page.height
        probe.render { sz, _ in natural = sz.height }
        let pages = max(1, Int((natural / page.height - 0.02).rounded(.up)))
        let total = CGFloat(pages) * page.height
        let r = ImageRenderer(content: view.frame(width: page.width, height: total, alignment: .top))
        var ok = false
        r.render { sz, draw in
            var box = CGRect(origin: .zero, size: page)
            guard let ctx = CGContext(url as CFURL, mediaBox: &box, nil) else { return }
            for i in 0..<pages {
                ctx.beginPDFPage(nil)
                ctx.saveGState()
                // Le rendu place le haut de la vue en y = sz.height : on décale pour montrer la tranche i.
                ctx.translateBy(x: 0, y: -(sz.height - page.height * CGFloat(i + 1)))
                draw(ctx)
                ctx.restoreGState()
                ctx.endPDFPage()
            }
            ctx.closePDF()
            ok = true
        }
        return ok ? url : nil
    }

    static func fileName(_ base: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: " -_"))
        let clean = String(base.unicodeScalars.filter { allowed.contains($0) }).trimmingCharacters(in: .whitespaces)
        return "TakoLogs - " + (clean.isEmpty ? "partage" : String(clean.prefix(40)))
    }
}

// MARK: - Données à partager

struct ShareIngestionLine: Hashable {
    var emoji: String
    var name: String
    var dose: String
    var time: String
    var color: Color
}

struct SessionShareData {
    var title: String
    var date: String
    var points: [Double]
    var lines: [ShareIngestionLine]
    var notes: String
    var feeling: Int?
    var author: String
    var avatar: UIImage? = nil
}

// MARK: - Visuels

private struct ShareBackground: View {
    let p: Palette
    var body: some View {
        ZStack {
            p.background
            Circle().fill(p.blob1.opacity(0.55)).frame(width: 420).blur(radius: 90).offset(x: -140, y: -240)
            Circle().fill(p.blob2.opacity(0.45)).frame(width: 380).blur(radius: 90).offset(x: 160, y: 120)
            Circle().fill(p.blob3.opacity(0.35)).frame(width: 300).blur(radius: 80).offset(x: -60, y: 320)
        }
    }
}

private struct ShareCard<C: View>: View {
    let p: Palette
    @ViewBuilder var content: () -> C
    var body: some View {
        VStack(alignment: .leading, spacing: 10) { content() }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(p.isDark ? Color.white.opacity(0.08) : Color.white.opacity(0.62), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Color.white.opacity(0.35), lineWidth: 0.8))
    }
}

private struct ShareFooter: View {
    let p: Palette
    var body: some View {
        HStack(spacing: 8) {
            TakoLogo(size: 18).environment(\.palette, p)
            Spacer()
            Text("takologs.com").font(TakoFonts.body(11, weight: .bold)).foregroundStyle(p.secondary)
        }
    }
}

struct SessionShareView: View {
    let data: SessionShareData
    let p: Palette
    var pdf = false
    /// 60.0 : pour le PDF multipage (page 2+ : pas de courbe, en-tête réduit).
    var continuation = false
    var pageLabel: String? = nil

    var body: some View {
        ZStack(alignment: .top) {
            ShareBackground(p: p)
            if pdf {
                content(maxLines: nil, noteLines: nil, curve: 180)
            } else {
                // La story ne doit jamais déborder du 9:16 : on prend la première variante qui tient.
                ViewThatFits(in: .vertical) {
                    content(maxLines: 9, noteLines: 6, curve: 150)
                    content(maxLines: 6, noteLines: 3, curve: 130)
                    content(maxLines: 5, noteLines: 0, curve: 110)
                    content(maxLines: 4, noteLines: 0, curve: 90, compact: true)
                    content(maxLines: 3, noteLines: 0, curve: 0, compact: true)
                }
            }
        }
        .clipped()
    }

    private func content(maxLines: Int?, noteLines: Int?, curve: CGFloat, compact: Bool = false) -> some View {
        let shown = maxLines.map { m in data.lines.count > m ? Array(data.lines.prefix(m - 1)) : data.lines } ?? data.lines
        let hidden = data.lines.count - shown.count
        return VStack(alignment: .leading, spacing: pdf ? 16 : (compact ? 10 : 14)) {
                Text(data.date.uppercased() + (pageLabel.map { "  ·  " + $0 } ?? "")).font(TakoFonts.body(11, weight: .heavy)).foregroundStyle(p.accent).tracking(1.2)
                Text(data.title).font(TakoFonts.heading(continuation ? 20 : (pdf ? 30 : (compact ? 22 : 26)))).foregroundStyle(p.foreground)
                    .lineLimit(2).minimumScaleFactor(0.7)
                if !continuation, let f = data.feeling { Text(String(repeating: "★", count: f) + String(repeating: "☆", count: 5 - f)).foregroundStyle(p.warn) }
                if !continuation, !data.points.isEmpty, curve > 0 {
                    ShareCard(p: p) {
                        SessionCurveView(points: data.points, nowFraction: 0, accent: p.accent, showNow: false)
                            .frame(height: curve)
                    }
                }
                if !shown.isEmpty {
                ShareCard(p: p) {
                    ForEach(shown, id: \.self) { l in
                        HStack(spacing: 10) {
                            Text(l.emoji).font(.system(size: 20))
                                .frame(width: 34, height: 34).background(l.color.opacity(0.22), in: Circle())
                            VStack(alignment: .leading, spacing: 1) {
                                Text(l.name).font(TakoFonts.body(14, weight: .bold)).foregroundStyle(p.foreground)
                                if !l.dose.isEmpty { Text(l.dose).font(TakoFonts.body(12)).foregroundStyle(p.secondary) }
                            }
                            Spacer()
                            Text(l.time).font(TakoFonts.body(12, weight: .semibold)).foregroundStyle(p.secondary)
                        }
                    }
                    if hidden > 0 {
                        Text(TL("+ \(hidden) autre\(hidden > 1 ? "s" : "") prise\(hidden > 1 ? "s" : "") dans TakoLogs", "+ \(hidden) more in TakoLogs"))
                            .font(TakoFonts.body(12, weight: .bold)).foregroundStyle(p.accent)
                    }
                }
                }
                if !data.notes.isEmpty, noteLines != 0 {
                    ShareCard(p: p) {
                        Text(data.notes).font(TakoFonts.body(13)).foregroundStyle(p.foreground).lineLimit(noteLines)
                    }
                }
                Spacer(minLength: 0)
                if !data.author.isEmpty || data.avatar != nil {
                    HStack(spacing: 8) {
                        if let a = data.avatar {
                            Image(uiImage: a).resizable().scaledToFill().frame(width: 26, height: 26).clipShape(Circle())
                        }
                        if !data.author.isEmpty {
                            Text(TL("Journal de \(data.author)", "\(data.author)’s journal")).font(TakoFonts.body(11)).foregroundStyle(p.secondary)
                        }
                    }
                }
                ShareFooter(p: p)
            }
            .padding(pdf ? 40 : 24)
            .frame(maxHeight: .infinity, alignment: .top)
    }
}

/// 60.0 : PDF de session sur plusieurs pages A4 empilées (aucune prise ni note coupée).
struct SessionPDFDocument: View {
    let data: SessionShareData
    let p: Palette

    private var pages: [SessionShareData] {
        var out: [SessionShareData] = []
        var rest = data.lines[...]
        var first = data
        first.lines = Array(rest.prefix(8)); rest = rest.dropFirst(8)
        first.notes = ""
        out.append(first)
        while !rest.isEmpty {
            var d = data
            d.lines = Array(rest.prefix(15)); rest = rest.dropFirst(15)
            d.notes = ""
            out.append(d)
        }
        // Notes : sur la dernière page s'il reste de la place, sinon en pages dédiées (~2 000 caractères chacune).
        let notes = data.notes.trimmingCharacters(in: .whitespacesAndNewlines)
        if !notes.isEmpty {
            let lastCap = out.count == 1 ? 8 : 15
            let room = lastCap - out[out.count - 1].lines.count
            if notes.count <= room * 110 {
                out[out.count - 1].notes = notes
            } else {
                for chunk in Self.chunks(notes, size: 2000) {
                    var d = data; d.lines = []; d.notes = chunk
                    out.append(d)
                }
            }
        }
        return out
    }

    static func chunks(_ text: String, size: Int) -> [String] {
        var out: [String] = []
        var current = ""
        for para in text.components(separatedBy: "\n") {
            if current.count + para.count + 1 > size, !current.isEmpty { out.append(current); current = "" }
            if para.count > size {
                var words = ""
                for w in para.split(separator: " ") {
                    if words.count + w.count + 1 > size { out.append(words); words = "" }
                    words += (words.isEmpty ? "" : " ") + w
                }
                current = words
            } else {
                current += (current.isEmpty ? "" : "\n") + para
            }
        }
        if !current.isEmpty { out.append(current) }
        return out
    }

    var body: some View {
        let list = pages
        VStack(spacing: 0) {
            ForEach(Array(list.enumerated()), id: \.offset) { i, d in
                SessionShareView(data: d, p: p, pdf: true, continuation: i > 0,
                                 pageLabel: list.count > 1 ? TL("Page \(i + 1)/\(list.count)", "Page \(i + 1)/\(list.count)") : nil)
                    .frame(width: 595, height: 842)
                    .clipped()
            }
        }
    }
}

struct SubstanceShareView: View {
    let s: Substance
    let emoji: String
    let color: Color
    let p: Palette
    var pdf = false

    var body: some View {
        ZStack(alignment: .top) {
            ShareBackground(p: p)
            if pdf { content(compact: false) } else {
                ViewThatFits(in: .vertical) { content(compact: false); content(compact: true) }
            }
        }
        .clipped()
    }

    private func content(compact: Bool) -> some View {
        let lang = L10n.shared.lang
        return VStack(alignment: .leading, spacing: compact ? 10 : 14) {
                HStack(spacing: 12) {
                    Text(emoji).font(.system(size: 34)).frame(width: 60, height: 60).background(color.opacity(0.25), in: Circle())
                    VStack(alignment: .leading, spacing: 2) {
                        Text(s.displayName(lang)).font(TakoFonts.heading(pdf ? 32 : 28)).foregroundStyle(p.foreground).lineLimit(1).minimumScaleFactor(0.6)
                        Text(s.displayClass(lang)).font(TakoFonts.body(13)).foregroundStyle(p.secondary)
                    }
                }
                Text(s.displaySummary(lang)).font(TakoFonts.body(13)).foregroundStyle(p.foreground).lineLimit(pdf ? 8 : (compact ? 3 : 5))
                if let d = s.doses.first {
                    ShareCard(p: p) {
                        Text(TL("Dosages", "Dosage") + " · " + Route.label(Route.normalize(d.route))).font(TakoFonts.body(12, weight: .heavy)).foregroundStyle(p.accent)
                        HStack {
                            ForEach([(DoseLevel.threshold, d.threshold), (.light, d.light), (.common, d.common), (.strong, d.strong), (.heavy, d.heavy)], id: \.0) { item in
                                VStack(spacing: 2) {
                                    Text(T(item.0.key)).font(TakoFonts.body(10, weight: .bold)).foregroundStyle(item.0.color)
                                    Text(fmtNumber(item.1)).font(TakoFonts.body(14, weight: .bold)).foregroundStyle(p.foreground)
                                }
                                .frame(maxWidth: .infinity)
                            }
                        }
                        Text(d.unit).font(TakoFonts.body(10)).foregroundStyle(p.secondary)
                    }
                }
                ShareCard(p: p) {
                    Text(TL("Durée", "Duration")).font(TakoFonts.body(12, weight: .heavy)).foregroundStyle(p.accent)
                    DurationCurveView(params: s.curve, accent: color, height: pdf ? 110 : (compact ? 56 : 80))
                    Text("\(TL("Montée", "Onset")) \(fmtRange(s.duration.onsetMin)) · \(TL("Total", "Total")) \(fmtRange(s.duration.totalMin))")
                        .font(TakoFonts.body(12)).foregroundStyle(p.foreground)
                }
                if !s.interactions.dangerous.isEmpty {
                    ShareCard(p: p) {
                        Text(TL("Mélanges dangereux", "Dangerous mixes")).font(TakoFonts.body(12, weight: .heavy)).foregroundStyle(p.danger)
                        Text(s.interactions.dangerous.prefix(compact ? 4 : 8).joined(separator: " · ")).font(TakoFonts.body(12)).foregroundStyle(p.foreground)
                    }
                }
                if pdf, !s.displayRisks(lang).isEmpty {
                    ShareCard(p: p) {
                        Text(TL("Risques", "Risks")).font(TakoFonts.body(12, weight: .heavy)).foregroundStyle(p.warn)
                        ForEach(s.displayRisks(lang).prefix(6), id: \.self) { Text("• " + $0).font(TakoFonts.body(12)).foregroundStyle(p.foreground) }
                    }
                }
                Spacer(minLength: 0)
                Text(TL("Information de réduction des risques, pas un avis médical.", "Harm-reduction information, not medical advice."))
                    .font(TakoFonts.body(10)).foregroundStyle(p.secondary)
                ShareFooter(p: p)
            }
            .padding(pdf ? 40 : 24)
            .frame(maxHeight: .infinity, alignment: .top)
    }
}

// MARK: - Feuille de partage

struct ShareExportSheet<Story: View, Doc: View>: View {
    let title: String
    let baseName: String
    @ViewBuilder var story: () -> Story
    @ViewBuilder var document: () -> Doc
    @Environment(\.dismiss) private var dismiss
    @Environment(\.palette) private var p
    @State private var storyURL: URL?
    @State private var storyImage: UIImage?
    @State private var pdfURL: URL?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    story()
                        .frame(width: 360, height: 640)
                        .scaleEffect(0.56)
                        .frame(width: 202, height: 358)
                        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                        .shadow(color: .black.opacity(0.25), radius: 14, y: 6)
                    HStack(spacing: 12) {
                        if let storyURL, let storyImage {
                            ShareLink(item: StoryJPEG(url: storyURL, name: baseName), preview: SharePreview(title, image: Image(uiImage: storyImage))) {
                                Label(TL("Story (image)", "Story (image)"), systemImage: "rectangle.portrait.on.rectangle.portrait.angled").frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.glassProminent)
                        }
                        if let pdfURL {
                            ShareLink(item: pdfURL) {
                                Label("PDF", systemImage: "doc.richtext").frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.glass)
                        }
                    }
                    if storyURL == nil && pdfURL == nil { ProgressView() }
                    Text(TL("La story est au format 1080 × 1920, prête pour Instagram ou Messages.", "The story is 1080 × 1920, ready for Instagram or Messages."))
                        .font(.tako(.caption)).foregroundStyle(p.secondary).multilineTextAlignment(.center)
                }
                .padding(20)
            }
            .takoScreen()
            .navigationTitle(TL("Partager", "Share"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(T("common.close")) { dismiss() } } }
            .task {
                storyURL = ShareRenderer.storyImage(story(), name: ShareRenderer.fileName(baseName))
                storyImage = storyURL.flatMap { UIImage(contentsOfFile: $0.path) }
                pdfURL = ShareRenderer.pdf(document(), name: ShareRenderer.fileName(baseName))
            }
        }
    }
}

/// 60.0 : la story part comme une vraie image JPEG (public.jpeg), acceptée par Instagram, Messages, Photos…
struct StoryJPEG: Transferable {
    let url: URL
    let name: String
    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .jpeg) { item in try Data(contentsOf: item.url) }
            .suggestedFileName { $0.url.lastPathComponent }
        FileRepresentation(exportedContentType: .jpeg) { SentTransferredFile($0.url) }
    }
}
