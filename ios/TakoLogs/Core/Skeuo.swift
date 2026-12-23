import SwiftUI
import UIKit

// MARK: - Thème Skéomorphisme : interface façon iOS 6 (51.2.1)
//
// Quand le thème « skeuo » est actif :
// - la barre d'onglets Liquid Glass est masquée et remplacée par une barre noire brillante façon iOS 6 ;
// - la barre de navigation prend le dégradé bleu-gris d'iOS 6 ;
// - les interrupteurs deviennent des pilules « OUI / NON » avec un bouton bombé ;
// - les contrôles segmentés sont en relief (UIAppearance) ;
// - la police passe en Helvetica Neue.

enum Skeuo {
    static var isActive: Bool { ThemeStore.shared.fantasy?.surface == .skeuo }

    static let navTop = Color(hex: "#b5c0ce")
    static let navBottom = Color(hex: "#6d84a2")
    static let blueTop = Color(hex: "#5ea2f5")
    static let blueBottom = Color(hex: "#1a62d6")

    /// Contrôles UIKit utilisés par SwiftUI (segments). Ne touche que les contrôles créés ensuite.
    static func applyAppearance(_ on: Bool) {
        let seg = UISegmentedControl.appearance()
        guard on else {
            seg.backgroundColor = nil
            seg.setBackgroundImage(nil, for: .normal, barMetrics: .default)
            seg.setBackgroundImage(nil, for: .selected, barMetrics: .default)
            seg.setBackgroundImage(nil, for: .highlighted, barMetrics: .default)
            for l in [UIControl.State.normal, .selected, .highlighted] {
                for r in [UIControl.State.normal, .selected, .highlighted] {
                    seg.setDividerImage(nil, forLeftSegmentState: l, rightSegmentState: r, barMetrics: .default)
                }
            }
            seg.setTitleTextAttributes(nil, for: .normal)
            seg.setTitleTextAttributes(nil, for: .selected)
            return
        }
        // Fond du contrôle entier : iOS 26 ne dessine l'image « normal » que sur les segments des bords.
        seg.backgroundColor = UIColor(white: 0.93, alpha: 1)
        seg.setBackgroundImage(gradientImage([UIColor(white: 1, alpha: 1), UIColor(white: 0.86, alpha: 1)], border: UIColor(white: 0.62, alpha: 1)), for: .normal, barMetrics: .default)
        seg.setBackgroundImage(gradientImage([UIColor(red: 0.37, green: 0.64, blue: 0.96, alpha: 1), UIColor(red: 0.10, green: 0.38, blue: 0.84, alpha: 1)], border: UIColor(red: 0.08, green: 0.27, blue: 0.62, alpha: 1)), for: .selected, barMetrics: .default)
        let divider = UIGraphicsImageRenderer(size: CGSize(width: 1, height: 30)).image { c in
            UIColor(white: 0.62, alpha: 1).setFill(); c.fill(CGRect(x: 0, y: 0, width: 1, height: 30))
        }
        for l in [UIControl.State.normal, .selected, .highlighted] {
            for r in [UIControl.State.normal, .selected, .highlighted] {
                seg.setDividerImage(divider, forLeftSegmentState: l, rightSegmentState: r, barMetrics: .default)
            }
        }
        seg.setBackgroundImage(gradientImage([UIColor(white: 0.86, alpha: 1), UIColor(white: 0.76, alpha: 1)], border: UIColor(white: 0.55, alpha: 1)), for: .highlighted, barMetrics: .default)
        let font = UIFont(name: "HelveticaNeue-Bold", size: 13) ?? .boldSystemFont(ofSize: 13)
        let shadow = NSShadow(); shadow.shadowColor = UIColor.white; shadow.shadowOffset = CGSize(width: 0, height: 1)
        seg.setTitleTextAttributes([.font: font, .foregroundColor: UIColor(white: 0.32, alpha: 1), .shadow: shadow], for: .normal)
        let dark = NSShadow(); dark.shadowColor = UIColor(white: 0, alpha: 0.4); dark.shadowOffset = CGSize(width: 0, height: -1)
        seg.setTitleTextAttributes([.font: font, .foregroundColor: UIColor.white, .shadow: dark], for: .selected)
    }

    private static func gradientImage(_ colors: [UIColor], border: UIColor) -> UIImage {
        let size = CGSize(width: 12, height: 30)
        let img = UIGraphicsImageRenderer(size: size).image { ctx in
            let rect = CGRect(origin: .zero, size: size).insetBy(dx: 0.5, dy: 0.5)
            let path = UIBezierPath(roundedRect: rect, cornerRadius: 5)
            path.addClip()
            let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors.map(\.cgColor) as CFArray, locations: nil)!
            ctx.cgContext.drawLinearGradient(g, start: .zero, end: CGPoint(x: 0, y: size.height), options: [])
            border.setStroke(); path.lineWidth = 1; path.stroke()
        }
        return img.resizableImage(withCapInsets: UIEdgeInsets(top: 6, left: 6, bottom: 6, right: 6))
    }
}

// MARK: Barre d'onglets iOS 6

struct SkeuoTabBar: View {
    @Binding var selection: AppTab
    let items: [(tab: AppTab, title: String, icon: String, asset: Bool)]

    var body: some View {
        HStack(spacing: 4) {
            ForEach(items, id: \.tab) { item in
                let on = selection == item.tab
                Button { selection = item.tab; Haptics.tap() } label: {
                    VStack(spacing: 2) {
                        Group {
                            if item.asset { Image(item.icon).renderingMode(.template).resizable().scaledToFit() }
                            else { Image(systemName: item.icon).resizable().scaledToFit() }
                        }
                        .frame(width: 26, height: 24)
                        .foregroundStyle(on
                            ? AnyShapeStyle(LinearGradient(colors: [Color(hex: "#d7ecff"), Color(hex: "#3a9cf2")], startPoint: .top, endPoint: .bottom))
                            : AnyShapeStyle(LinearGradient(colors: [Color(white: 0.62), Color(white: 0.36)], startPoint: .top, endPoint: .bottom)))
                        .shadow(color: on ? Color(hex: "#5ab4ff").opacity(0.9) : .clear, radius: 5)
                        .shadow(color: .black.opacity(0.8), radius: 0, x: 0, y: -1)
                        Text(item.title)
                            .font(.custom("HelveticaNeue-Bold", size: 10))
                            .foregroundStyle(on ? .white : Color(white: 0.6))
                            .lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4)
                    .background {
                        if on {
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .fill(LinearGradient(colors: [Color.white.opacity(0.2), Color.white.opacity(0.07)], startPoint: .top, endPoint: .bottom))
                                .shadow(color: .black.opacity(0.6), radius: 1, y: 1)
                        }
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(item.title)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(.horizontal, 4)
        .padding(.top, 3)
        .frame(height: 52, alignment: .top)
        .frame(maxWidth: .infinity)
        .background {
            ZStack(alignment: .top) {
                // 51.3 : plus de rupture franche au milieu (elle se voyait comme une coupure noire). Reflet progressif.
                LinearGradient(stops: [.init(color: Color(white: 0.30), location: 0), .init(color: Color(white: 0.17), location: 0.46),
                                       .init(color: Color(white: 0.11), location: 0.56), .init(color: Color(white: 0.05), location: 1)],
                               startPoint: .top, endPoint: .bottom)
                Rectangle().fill(Color.white.opacity(0.22)).frame(height: 1)
            }
            .ignoresSafeArea(edges: .bottom)
        }
    }
}

// MARK: Chrome iOS 6 sur chaque écran

private struct SkeuoChrome: ViewModifier {
    let on: Bool
    func body(content: Content) -> some View {
        if on {
            content
                .toolbar(.hidden, for: .tabBar)
                .toolbarBackground(LinearGradient(colors: [Skeuo.navTop, Skeuo.navBottom], startPoint: .top, endPoint: .bottom), for: .navigationBar)
                .toolbarBackground(.visible, for: .navigationBar)
                .toolbarColorScheme(.dark, for: .navigationBar)
                // 51.3 : iOS 26 assombrit le contenu qui passe sous les barres (« scroll edge effect »).
                // Avec la barre bleu-gris opaque, cela dessinait une bande noire sous la barre de navigation
                // et au-dessus de la barre d'onglets iOS 6. Le thème a ses propres barres pleines : on le coupe.
                .scrollEdgeEffectHidden(true, for: [.top, .bottom])
                .toggleStyle(SkeuoToggleStyle())
        } else {
            content
        }
    }
}

extension View {
    /// À poser sur la racine de chaque onglet et sur chaque page poussée.
    func skeuoChrome() -> some View { modifier(SkeuoChromeReader()) }
}

private struct SkeuoChromeReader: ViewModifier {
    @EnvironmentObject private var theme: ThemeStore
    func body(content: Content) -> some View {
        content.modifier(SkeuoChrome(on: theme.fantasy?.surface == .skeuo))
    }
}

// MARK: Interrupteur iOS 6

struct SkeuoToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack {
            configuration.label
            Spacer(minLength: 8)
            SkeuoSwitch(isOn: configuration.$isOn)
        }
    }
}

private struct SkeuoSwitch: View {
    @Binding var isOn: Bool
    private let w: CGFloat = 79, h: CGFloat = 27

    var body: some View {
        ZStack(alignment: isOn ? .trailing : .leading) {
            // Rail : bleu « OUI » à gauche, gris « NON » à droite, qui glisse sous le bouton.
            HStack(spacing: 0) {
                Text(TL("OUI", "ON"))
                    .font(.custom("HelveticaNeue-Bold", size: 15)).foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.35), radius: 0, y: -1)
                    .frame(width: w - h / 2, height: h)
                    .background(LinearGradient(colors: [Color(hex: "#0a5bd0"), Color(hex: "#3d8ff2"), Color(hex: "#68aef8")], startPoint: .top, endPoint: .bottom))
                Text(TL("NON", "OFF"))
                    .font(.custom("HelveticaNeue-Bold", size: 15)).foregroundStyle(Color(white: 0.5))
                    .frame(width: w - h / 2, height: h)
                    .background(LinearGradient(colors: [Color(white: 0.84), Color(white: 0.98)], startPoint: .top, endPoint: .bottom))
            }
            .offset(x: isOn ? 0 : -(w - h))
            .frame(width: w, height: h, alignment: .leading)
            .clipShape(Capsule())
            .overlay(Capsule().stroke(Color(white: 0.45), lineWidth: 1))
            .overlay(Capsule().stroke(Color.black.opacity(0.25), lineWidth: 2).blur(radius: 1.5).clipShape(Capsule()))

            Circle()
                .fill(LinearGradient(colors: [Color(white: 0.84), .white], startPoint: .top, endPoint: .bottom))
                .overlay(Circle().stroke(Color(white: 0.55), lineWidth: 1))
                .shadow(color: .black.opacity(0.35), radius: 1.5, y: 1)
                .frame(width: h + 1, height: h + 1)
        }
        .frame(width: w, height: h)
        .contentShape(Capsule())
        .onTapGesture { withAnimation(.easeOut(duration: 0.18)) { isOn.toggle() }; Haptics.tap() }
        .accessibilityElement()
        .accessibilityAddTraits(.isButton)
        .accessibilityValue(isOn ? TL("activé", "on") : TL("désactivé", "off"))
        .accessibilityAction { isOn.toggle() }
    }
}
