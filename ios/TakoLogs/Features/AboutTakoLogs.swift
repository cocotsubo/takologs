import SwiftUI

/// 51.7 : « À propos de TakoLogs » — toutes les fonctions de l'app, en un coup d'œil.
struct AboutTakoLogsView: View {
    @Environment(\.palette) private var p

    private struct Group: Identifiable {
        var id: String { title }
        var icon: String
        var title: String
        var items: [String]
    }

    private var version: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        let b = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?"
        return "\(v) (\(b))"
    }

    private var groups: [Group] { [
        Group(icon: "book.closed.fill", title: TL("Journal et sessions", "Journal & sessions"), items: [
            TL("Ajout d'une prise en quelques gestes : substance, dose, voie, heure, lieu, estomac, notes.", "Log a dose in a few taps: substance, dose, route, time, place, stomach, notes."),
            TL("Courbes d'effets calées sur les fiches (délai, montée, pic, descente), prises additionnées, appui long pour l'heure, l'intensité et le BPM.", "Effect curves from the substance cards (onset, come-up, peak, offset), stacked doses, long press for time, intensity and BPM."),
            TL("Alcool (verres standard et grammes), vape (nicotine estimée), boissons énergisantes (caféine et taurine) et associations comme les joints.", "Alcohol (standard drinks and grams), vape (estimated nicotine), energy drinks (caffeine and taurine) and combos such as joints."),
            TL("Notes enrichies : titre, gras, souligné, tailles, couleurs, pièces jointes.", "Rich notes: title, bold, underline, sizes, colours, attachments."),
            TL("Interactions dangereuses signalées pendant la session, appui long sur une prise pour redoser ou dupliquer.", "Dangerous interactions flagged during the session, long press a dose to redose or duplicate."),
            TL("Sessions partagées avec tes proches, retrouvées directement dans le journal.", "Sessions shared with friends, right in the journal."),
        ]),
        Group(icon: "chart.xyaxis.line", title: TL("Statistiques", "Statistics"), items: [
            TL("Stats, tendances, jours sans et plus longue pause.", "Stats, trends, days off and longest break."),
            TL("TakoDay : ton résumé en stories animées (hier, semaine, mois, année…).", "TakoDay: your summary as animated stories (yesterday, week, month, year…)."),
            TL("Tolérance estimée et suivi du rythme cardiaque avec l'Apple Watch.", "Estimated tolerance and heart-rate tracking with Apple Watch."),
        ]),
        Group(icon: "atom", title: TL("Savoir et réduction des risques", "Knowledge & harm reduction"), items: [
            TL("Encyclopédie des substances : dosages, durées, effets, mécanismes, histoire.", "Substance encyclopedia: dosages, durations, effects, mechanisms, history."),
            TL("Comparateur, index des effets, neurotransmetteurs, échelle des dommages.", "Comparison, effects index, neurotransmitters, harm scale."),
            TL("Alertes produits, conseils RdR, kit, tests de pureté, questionnaire DUDIT, aide au sevrage.", "Product alerts, harm reduction tips, kit, purity tests, DUDIT questionnaire, withdrawal help."),
            TL("Blog d'actualité RDR et addictologie, récits d'expériences.", "Harm reduction and addiction news blog, trip reports."),
            TL("TakoAI pour poser tes questions.", "TakoAI to ask your questions."),
        ]),
        Group(icon: "pills.fill", title: TL("Pharmacie", "Pharmacy"), items: [
            TL("Scan des boîtes de médicaments (base publique ANSM), stocks et rappels de rupture.", "Scan medicine boxes (French public database), stock and running-out reminders."),
            TL("Rappels de prise et notifications de montée, pic, descente et redose.", "Dose reminders and come-up, peak, offset and redose notifications."),
        ]),
        Group(icon: "apps.iphone", title: TL("Partout sur tes appareils", "On all your devices"), items: [
            TL("Widgets d'accueil et d'écran verrouillé, bouton du Centre de contrôle.", "Home and Lock Screen widgets, Control Center button."),
            TL("Live Activity et Dynamic Island pendant une session.", "Live Activity and Dynamic Island during a session."),
            TL("App Apple Watch, Siri et Raccourcis, actions rapides de l'icône.", "Apple Watch app, Siri and Shortcuts, icon quick actions."),
            TL("TakoLogs sur Mac.", "TakoLogs on Mac."),
        ]),
        Group(icon: "paintpalette.fill", title: TL("Personnalisation", "Personalisation"), items: [
            TL("\(FantasyTheme.all.count) thèmes avec leur icône d'app (Cuir, Cuir noir, Bolide, Coucher de soleil, Bliss, Skéomorphisme, Aero Glass…).", "\(FantasyTheme.all.count) themes with their app icon (Leather, Black leather, Racer, Sunset, Bliss, Skeuomorphic, Aero Glass…)."),
            TL("Accueil réorganisable, polices, avatars, mode allégé.", "Reorderable home, fonts, avatars, lite mode."),
        ]),
        Group(icon: "lock.shield.fill", title: TL("Confidentialité", "Privacy"), items: [
            TL("Mode Local : tout reste sur l'iPhone. Ou TakoCloud pour synchroniser et ranger tes fichiers.", "Local mode: everything stays on the iPhone. Or TakoCloud to sync and store your files."),
            TL("Verrouillage par Face ID, sauvegardes et export de tes données.", "Face ID lock, backups and data export."),
        ]),
    ] }

    var body: some View {
        PageScroll {
            VStack(spacing: 10) {
                Image("TabLogo").resizable().scaledToFit().frame(width: 64, height: 64)
                    .foregroundStyle(p.accent)
                Text("TakoLogs").font(.tako(size: 30, weight: .bold, heading: true))
                Text(TL("Le journal de réduction des risques qui t'accompagne, sans jugement.", "The harm reduction journal that has your back, no judgement."))
                    .font(.tako(.subheadline)).foregroundStyle(p.secondary).multilineTextAlignment(.center)
                Text(TL("Version \(version)", "Version \(version)")).font(.tako(.caption, weight: .semibold)).foregroundStyle(p.secondary)
            }
            .frame(maxWidth: .infinity).padding(.vertical, 8)

            ForEach(groups) { g in
                VStack(alignment: .leading, spacing: 8) {
                    Label(g.title, systemImage: g.icon).font(.tako(.headline)).foregroundStyle(p.accent)
                    ForEach(g.items, id: \.self) { i in
                        HStack(alignment: .top, spacing: 8) { Text("•").foregroundStyle(p.accent); Text(i).font(.tako(.footnote)) }
                    }
                }
                .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 22)
            }

            NavigationLink(value: AppPage.changelog) {
                Label(TL("Voir toutes les nouveautés", "See what's new"), systemImage: "sparkles.rectangle.stack.fill")
                    .font(.tako(.subheadline, weight: .bold)).frame(maxWidth: .infinity)
            }
            .buttonStyle(.glass)
            Link(destination: URL(string: "https://www.takologs.com")!) {
                Label("takologs.com", systemImage: "globe").font(.tako(.subheadline, weight: .bold)).frame(maxWidth: .infinity)
            }
            .buttonStyle(.glass)
        }
    }
}
