import SwiftUI

// MARK: - 60.0 : articles en blocs lisibles
//
// Un article n'est plus un long mur de texte : l'introduction est mise en avant, chaque partie
// (titre + paragraphes) devient un bloc numéroté avec des interlignes confortables, et la citation
// ou le point clé ressort dans un encadré.

struct ArticleBlocks: View {
    let post: BlogPost
    @Environment(\.palette) private var p

    private struct Part: Identifiable {
        let id: Int
        var title: String?
        var paragraphs: [String]
    }

    private var parts: [Part] {
        var out: [Part] = []
        var cur = Part(id: 0, title: nil, paragraphs: [])
        for b in post.body {
            if let h = b.h, !h.isEmpty {
                if cur.title != nil || !cur.paragraphs.isEmpty { out.append(cur) }
                cur = Part(id: out.count + 1, title: h, paragraphs: [])
            }
            if let t = b.p, !t.isEmpty {
                for para in t.components(separatedBy: "\n\n") where !para.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    cur.paragraphs.append(para.trimmingCharacters(in: .whitespacesAndNewlines))
                }
            }
        }
        if cur.title != nil || !cur.paragraphs.isEmpty { out.append(cur) }
        return out
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            meta
            if post.html == nil, let lead = post.lead, !lead.isEmpty {
                HStack(alignment: .top, spacing: 12) {
                    Capsule().fill(p.accent).frame(width: 4)
                    Text(lead).font(.tako(.title3, weight: .semibold)).lineSpacing(5)
                        .frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true)
                }
                .padding(16)
                .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(p.accent.opacity(0.10)))
            }
            ForEach(Array(parts.enumerated()), id: \.element.id) { i, part in
                block(part, number: part.title == nil ? nil : numbered(i, part))
            }
            if let q = post.quote, !q.isEmpty {
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: "quote.opening").font(.system(size: 22, weight: .bold)).foregroundStyle(p.accent)
                    Text(q).font(.tako(.title3).italic()).lineSpacing(5)
                        .frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true)
                }
                .padding(18)
                .glassCard(radius: 22, tint: p.accent.opacity(0.12))
            }
        }
    }

    private func numbered(_ index: Int, _ part: Part) -> Int {
        parts.prefix(index + 1).filter { $0.title != nil }.count
    }

    private var meta: some View {
        HStack(spacing: 8) {
            if let t = post.tag, !t.isEmpty { TakoChip(text: t) }
            if let m = post.minutes {
                Label(TL("\(m) min de lecture", "\(m) min read"), systemImage: "clock").font(.tako(.caption, weight: .semibold)).foregroundStyle(p.secondary)
            }
            Spacer()
        }
    }

    private func block(_ part: Part, number: Int?) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if let t = part.title {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    if let number {
                        Text("\(number)").font(.system(size: 13, weight: .heavy, design: .rounded)).foregroundStyle(ChatInk.on(p.accent, dark: p.isDark))
                            .frame(width: 26, height: 26).background(Circle().fill(p.accent))
                            .accessibilityHidden(true)
                    }
                    Text(t).font(.tako(.title3, weight: .bold)).fixedSize(horizontal: false, vertical: true)
                }
            }
            ForEach(Array(part.paragraphs.enumerated()), id: \.offset) { _, para in paragraph(para) }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 22)
    }

    @ViewBuilder private func paragraph(_ t: String) -> some View {
        let lines = t.components(separatedBy: "\n")
        if lines.count > 1 && lines.allSatisfy({ $0.hasPrefix("• ") || $0.hasPrefix("- ") || $0.hasPrefix("– ") }) {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(Array(lines.enumerated()), id: \.offset) { _, l in
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Circle().fill(p.accent).frame(width: 6, height: 6).offset(y: -2)
                        Text(String(l.dropFirst(2))).font(.tako(.body)).lineSpacing(4)
                            .frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        } else {
            Text(t).font(.tako(.body)).lineSpacing(6)
                .frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// Corps d'une fiche Histoire en blocs (même rendu que les articles).
struct HistoireBlocks: View {
    let lead: String
    let text: String
    @Environment(\.palette) private var p

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if !lead.isEmpty {
                HStack(alignment: .top, spacing: 12) {
                    Capsule().fill(p.accent).frame(width: 4)
                    Text(lead).font(.tako(.title3, weight: .semibold)).lineSpacing(5)
                        .frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true)
                }
                .padding(16)
                .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(p.accent.opacity(0.10)))
            }
            let paras = text.components(separatedBy: "\n\n").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
            VStack(alignment: .leading, spacing: 12) {
                ForEach(Array(paras.enumerated()), id: \.offset) { _, para in
                    Text(para).font(.tako(.body)).lineSpacing(6)
                        .frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(18).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 22)
        }
    }
}
