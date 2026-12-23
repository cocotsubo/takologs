import SwiftUI

// MARK: - 51.4 : interactions en cours dans la session (façon PsychonautWiki Journal)

struct SessionInteractionsCard: View {
    let experience: Experience
    @EnvironmentObject private var catalog: Catalog
    @Environment(\.palette) private var p

    /// Deux prises « se chevauchent » si l'une commence avant la fin des effets de l'autre.
    private func overlapping(_ a: String, _ b: String) -> Bool {
        let ia = experience.ingestions.filter { $0.substanceName == a }
        let ib = experience.ingestions.filter { $0.substanceName == b }
        func end(_ i: Ingestion) -> Date { i.ingestionTime.addingTimeInterval(i.curveParams(catalog.find(name: i.substanceName)).total * 60) }
        return ia.contains { x in ib.contains { y in x.ingestionTime < end(y) && y.ingestionTime < end(x) } }
    }
    private func activeNow(_ name: String) -> Bool {
        let now = Date()
        return experience.ingestions.contains { i in
            i.substanceName == name && i.ingestionTime <= now
                && now < i.ingestionTime.addingTimeInterval(i.curveParams(catalog.find(name: name)).total * 60)
        }
    }

    var body: some View {
        let list = catalog.interactions(among: experience.ingestions.map(\.substanceName))
            .sorted { ($0.i.level == .dangerous ? 0 : 1) < ($1.i.level == .dangerous ? 0 : 1) }
        if !list.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Label(TL("Interactions dans cette session", "Interactions in this session"), systemImage: "exclamationmark.triangle.fill")
                    .font(.tako(.headline)).foregroundStyle(list.contains { $0.i.level == .dangerous } ? p.danger : .orange)
                ForEach(Array(list.enumerated()), id: \.offset) { _, x in
                    let live = activeNow(x.a) && activeNow(x.b)
                    let overlap = overlapping(x.a, x.b)
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Text("\(x.a) + \(x.b)").font(.tako(.subheadline, weight: .bold))
                            Spacer()
                            Text(x.i.level == .dangerous ? TL("Dangereux", "Dangerous") : TL("Prudence", "Caution"))
                                .font(.tako(.caption2, weight: .heavy)).padding(.horizontal, 8).padding(.vertical, 3)
                                .background((x.i.level == .dangerous ? p.danger : Color.orange).opacity(0.22), in: Capsule())
                        }
                        if live {
                            Label(TL("En cours : les deux sont actifs maintenant", "Ongoing: both are active right now"), systemImage: "dot.radiowaves.left.and.right")
                                .font(.tako(.caption, weight: .bold)).foregroundStyle(p.danger)
                        } else if overlap {
                            Text(TL("Les effets se sont chevauchés pendant la session.", "Their effects overlapped during the session."))
                                .font(.tako(.caption, weight: .semibold)).foregroundStyle(p.secondary)
                        }
                        if !x.i.note.isEmpty { Text(x.i.note).font(.tako(.caption)).foregroundStyle(p.secondary) }
                    }
                    .padding(10)
                    .background((x.i.level == .dangerous ? p.danger : Color.orange).opacity(live ? 0.16 : 0.08),
                                in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
            }
            .padding(14).glassCard()
        }
    }
}

// MARK: - 51.4 : aperçu 3D Touch d'une prise (courbe + infos)

struct IngestionPreview: View {
    let ingestion: Ingestion
    let substance: Substance?
    let color: Color
    let emoji: String
    @Environment(\.palette) private var p

    var body: some View {
        let cp = ingestion.curveParams(substance)
        let elapsed = Date().timeIntervalSince(ingestion.ingestionTime) / 60
        let stage = elapsed < 0 ? TL("À venir", "Upcoming") : elapsed >= cp.total ? TL("Terminé", "Over") : CurveMath.phase(cp, minutesSince: elapsed)
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Text(emoji).font(.system(size: 30))
                VStack(alignment: .leading, spacing: 2) {
                    Text(ingestion.substanceName).font(.tako(.headline))
                    Text("\(ingestion.dose.map { fmtNumber($0) + " " + ingestion.doseUnit } ?? "–") · \(Route.label(Route.normalize(ingestion.route))) · \(L10n.shared.timeString(ingestion.ingestionTime))")
                        .font(.tako(.caption)).foregroundStyle(p.secondary)
                }
                Spacer()
                Text(stage).font(.tako(.caption, weight: .bold)).padding(.horizontal, 8).padding(.vertical, 4)
                    .background(color.opacity(0.2), in: Capsule())
            }
            GeometryReader { g in
                let w = g.size.width, h = g.size.height
                let n = 80
                let pts = (0...n).map { k -> CGPoint in
                    let t = cp.total * Double(k) / Double(n)
                    return CGPoint(x: w * CGFloat(k) / CGFloat(n), y: h - h * 0.9 * CGFloat(CurveMath.intensity(cp, at: t)))
                }
                ZStack(alignment: .topLeading) {
                    Path { path in path.move(to: CGPoint(x: 0, y: h)); pts.forEach { path.addLine(to: $0) }; path.addLine(to: CGPoint(x: w, y: h)) }
                        .fill(LinearGradient(colors: [color.opacity(0.45), color.opacity(0.03)], startPoint: .top, endPoint: .bottom))
                    Path { path in path.addLines(pts) }.stroke(color, style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                    if elapsed > 0 && elapsed < cp.total {
                        let x = w * CGFloat(elapsed / cp.total)
                        Rectangle().fill(p.foreground.opacity(0.7)).frame(width: 2, height: h).offset(x: x)
                        Circle().fill(color).frame(width: 10, height: 10)
                            .offset(x: x - 5, y: h - h * 0.9 * CGFloat(CurveMath.intensity(cp, at: elapsed)) - 5)
                    }
                }
            }
            .frame(height: 120)
            HStack {
                ForEach([(TL("Montée", "Onset"), cp.onset), (TL("Pic", "Peak"), cp.peakStart), (TL("Descente", "Come-down"), cp.peakEnd), (TL("Fin", "End"), cp.total)], id: \.0) { item in
                    VStack(spacing: 2) {
                        Text(item.0).font(.tako(.caption2)).foregroundStyle(p.secondary)
                        Text(L10n.shared.timeString(ingestion.ingestionTime.addingTimeInterval(item.1 * 60))).font(.tako(.caption, weight: .bold)).monospacedDigit()
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .padding(16)
        .frame(width: 340)
        .background(p.background)
    }
}
