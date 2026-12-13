import SwiftUI
import UIKit

// MARK: - Rendu image / PDF

@MainActor
enum ShareRenderer {
    /// Story 1080 × 1920 (rendue en 360 × 640 × 3).
    static func storyImage<V: View>(_ view: V, name: String) -> URL? {
        let r = ImageRenderer(content: view.frame(width: 360, height: 640))
        r.scale = 3
        guard let img = r.uiImage, let data = img.pngData() else { return nil }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name + ".png")
        try? data.write(to: url, options: .atomic)
        return url
    }

    /// PDF au format A4 (595 × 842 pt), une page.
    static func pdf<V: View>(_ view: V, name: String) -> URL? {
        let size = CGSize(width: 595, height: 842)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name + ".pdf")
        let r = ImageRenderer(content: view.frame(width: size.width, height: size.height))
        var ok = false
        r.render { s, draw in
            var box = CGRect(origin: .zero, size: s)
            guard let ctx = CGContext(url as CFURL, mediaBox: &box, nil) else { return }
            ctx.beginPDFPage(nil)
            draw(ctx)
            ctx.endPDFPage()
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

    var body: some View {
        ZStack {
            ShareBackground(p: p)
            VStack(alignment: .leading, spacing: pdf ? 16 : 14) {
                Text(data.date.uppercased()).font(TakoFonts.body(11, weight: .heavy)).foregroundStyle(p.accent).tracking(1.2)
                Text(data.title).font(TakoFonts.heading(pdf ? 30 : 26)).foregroundStyle(p.foreground).lineLimit(2)
                if let f = data.feeling { Text(String(repeating: "★", count: f) + String(repeating: "☆", count: 5 - f)).foregroundStyle(p.warn) }
                if !data.points.isEmpty {
                    ShareCard(p: p) {
                        SessionCurveView(points: data.points, nowFraction: 0, accent: p.accent, showNow: false)
                            .frame(height: pdf ? 180 : 150)
                    }
                }
                ShareCard(p: p) {
                    ForEach(data.lines, id: \.self) { l in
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
                }
                if !data.notes.isEmpty {
                    ShareCard(p: p) {
                        Text(data.notes).font(TakoFonts.body(13)).foregroundStyle(p.foreground).lineLimit(pdf ? 18 : 6)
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
        let lang = L10n.shared.lang
        ZStack {
            ShareBackground(p: p)
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 12) {
                    Text(emoji).font(.system(size: 34)).frame(width: 60, height: 60).background(color.opacity(0.25), in: Circle())
                    VStack(alignment: .leading, spacing: 2) {
                        Text(s.displayName(lang)).font(TakoFonts.heading(pdf ? 32 : 28)).foregroundStyle(p.foreground).lineLimit(1).minimumScaleFactor(0.6)
                        Text(s.displayClass(lang)).font(TakoFonts.body(13)).foregroundStyle(p.secondary)
                    }
                }
                Text(s.displaySummary(lang)).font(TakoFonts.body(13)).foregroundStyle(p.foreground).lineLimit(pdf ? 8 : 5)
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
                    DurationCurveView(params: s.curve, accent: color, height: pdf ? 110 : 80)
                    Text("\(TL("Montée", "Onset")) \(fmtRange(s.duration.onsetMin)) · \(TL("Total", "Total")) \(fmtRange(s.duration.totalMin))")
                        .font(TakoFonts.body(12)).foregroundStyle(p.foreground)
                }
                if !s.interactions.dangerous.isEmpty {
                    ShareCard(p: p) {
                        Text(TL("Mélanges dangereux", "Dangerous mixes")).font(TakoFonts.body(12, weight: .heavy)).foregroundStyle(p.danger)
                        Text(s.interactions.dangerous.prefix(8).joined(separator: " · ")).font(TakoFonts.body(12)).foregroundStyle(p.foreground)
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
        }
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
                        if let storyURL {
                            ShareLink(item: storyURL, preview: SharePreview(title, image: Image(systemName: "photo"))) {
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
                pdfURL = ShareRenderer.pdf(document(), name: ShareRenderer.fileName(baseName))
            }
        }
    }
}
