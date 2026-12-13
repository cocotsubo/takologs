import SwiftUI
import UIKit

/// Astuces craving + réduction des risques, avec un exercice « surfer sur l'envie ».
struct TipsView: View {
    @Environment(\.palette) private var p
    @Environment(\.openURL) private var openURL
    @State private var tab = 0
    @State private var surfing = false

    var body: some View {
        let today = Tips.ofTheDay()
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                SectionHeader(kicker: TL("Prendre soin de soi", "Self-care"), title: TL("Astuces", "Tips"),
                              subtitle: TL("Pour traverser une envie, et pour consommer avec moins de risques.", "To ride out a craving, and to use with fewer risks."),
                              icon: "lightbulb.fill")
                VStack(alignment: .leading, spacing: 6) {
                    Text(TL("ASTUCE DU JOUR", "TIP OF THE DAY")).font(.tako(.caption2, weight: .heavy)).foregroundStyle(p.accent)
                    Text("\(today.emoji) \(today.title)").font(.tako(.title3))
                    Text(today.body).font(.tako(.callout))
                }
                .padding(16).frame(maxWidth: .infinity, alignment: .leading).glassCard(tint: p.accent.opacity(0.18))
                .takoAppear(0)

                Button { surfing = true } label: {
                    Label(TL("J’ai une envie, là, maintenant", "I have a craving right now"), systemImage: "water.waves").font(.tako(.headline)).frame(maxWidth: .infinity)
                }
                .buttonStyle(.glassProminent).controlSize(.large)
                .takoAppear(1)

                Picker("", selection: $tab) {
                    Text("Craving").tag(0)
                    Text(TL("Réduction des risques", "Harm reduction")).tag(1)
                }
                .pickerStyle(.segmented)

                ForEach(Array((tab == 0 ? Tips.craving : Tips.rdr).enumerated()), id: \.element.id) { i, tip in
                    HStack(alignment: .top, spacing: 12) {
                        Text(tip.emoji).font(.title2).frame(width: 40)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(tip.title).font(.tako(.headline))
                            Text(tip.body).font(.tako(.footnote)).foregroundStyle(p.secondary)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(14).glassCard(radius: 22)
                    .takoAppear(i + 2)
                }
                .id(tab)

                HStack(spacing: 10) {
                    Button { if let u = URL(string: "tel:0800231313") { openURL(u) } } label: {
                        Label("Drogues Info Service", systemImage: "phone.fill").font(.tako(.footnote, weight: .bold)).frame(maxWidth: .infinity)
                    }.buttonStyle(.glass)
                    Button { if let u = URL(string: "tel:15") { openURL(u) } } label: {
                        Label(TL("Urgence 15", "Emergency"), systemImage: "cross.case.fill").font(.tako(.footnote, weight: .bold)).frame(maxWidth: .infinity)
                    }.buttonStyle(.glass)
                }
            }
            .padding(16).padding(.bottom, 90)
        }
        .takoScreen()
        .navigationBarTitleDisplayMode(.inline)
        .fullScreenCover(isPresented: $surfing) { UrgeSurfView() }
    }
}

/// Exercice guidé : respiration 4-4-6 pendant 10 minutes, avec relevé d'intensité.
struct UrgeSurfView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.palette) private var p
    @State private var start = Date()
    @State private var intensity: Double = 7
    @State private var readings: [Double] = []

    private let total: Double = 600

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { ctx in
            let t = ctx.date.timeIntervalSince(start)
            let cycle = t.truncatingRemainder(dividingBy: 14)
            let label: String = cycle < 4 ? TL("Inspire…", "Breathe in…") : (cycle < 8 ? TL("Bloque", "Hold") : TL("Expire lentement…", "Breathe out slowly…"))
            let scale: Double = cycle < 4 ? 0.6 + 0.4 * cycle / 4 : (cycle < 8 ? 1.0 : 1.0 - 0.4 * (cycle - 8) / 6)
            VStack(spacing: 26) {
                HStack {
                    Spacer()
                    Button { dismiss() } label: { Image(systemName: "xmark").font(.headline).frame(width: 40, height: 40) }.buttonStyle(.glass)
                }
                Text(TL("Surfe sur la vague", "Ride the wave")).font(.tako(.title))
                Text(TL("L’envie va monter puis redescendre. Tu n’as rien à faire d’autre que respirer.", "The urge will rise then fall. All you need to do is breathe."))
                    .font(.tako(.callout)).multilineTextAlignment(.center).foregroundStyle(p.secondary).padding(.horizontal, 24)
                ZStack {
                    Circle().fill(p.accent.opacity(0.12)).frame(width: 260, height: 260)
                    Circle().fill(RadialGradient(colors: [p.accent.opacity(0.85), p.accent.opacity(0.25)], center: .center, startRadius: 4, endRadius: 130))
                        .frame(width: 240 * scale, height: 240 * scale)
                    Text(label).font(.tako(.title3)).foregroundStyle(.white)
                }
                let left = max(0, total - t)
                Text(String(format: "%d:%02d", Int(left) / 60, Int(left) % 60)).font(.tako(size: 34, weight: .bold, heading: true)).monospacedDigit()
                VStack(spacing: 6) {
                    Text(TL("Intensité de l’envie : \(Int(intensity))/10", "Urge intensity: \(Int(intensity))/10")).font(.tako(.headline))
                    Slider(value: $intensity, in: 0...10, step: 1).tint(p.accent).padding(.horizontal, 30)
                    Button(TL("Noter", "Log")) { readings.append(intensity); Haptics.tap() }.buttonStyle(.glass)
                    if readings.count >= 2, let first = readings.first, let last = readings.last {
                        Text(last < first ? TL("Elle baisse : \(Int(first)) → \(Int(last)). Bien joué.", "It’s dropping: \(Int(first)) → \(Int(last)). Well done.")
                                          : TL("Continue, elle va redescendre.", "Keep going, it will come down."))
                            .font(.tako(.footnote, weight: .semibold)).foregroundStyle(p.accent)
                    }
                }
                Spacer()
            }
            .padding(20)
        }
        .takoScreen()
        .onAppear { start = Date() }
    }
}
