import SwiftUI
import CoreText
import UIKit

/// Polices du site : Josefin Sans (titres) et Nunito Sans (texte).
/// Les fichiers .ttf sont embarqués dans l'app et l'extension ; on les enregistre au lancement.
public enum TakoFonts {
    private static var registered = false

    public static func register() {
        guard !registered else { return }
        registered = true
        var urls = Bundle.main.urls(forResourcesWithExtension: "ttf", subdirectory: nil) ?? []
        urls += Bundle.main.urls(forResourcesWithExtension: "ttf", subdirectory: "Fonts") ?? []
        for url in urls {
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
    }

    /// Diagnostic : chaque fichier de police et s'il est chargé.
    public static var report: [(String, Bool)] {
        ["JosefinSans-Regular", "JosefinSans-SemiBold", "JosefinSans-Bold"].map { ($0, UIFont(name: $0, size: 12) != nil) }
    }
    /// Polices .ttf trouvées dans l'app (0 = les fichiers ne sont pas copiés dans l'app).
    public static var bundledCount: Int {
        (Bundle.main.urls(forResourcesWithExtension: "ttf", subdirectory: nil) ?? []).count
            + (Bundle.main.urls(forResourcesWithExtension: "ttf", subdirectory: "Fonts") ?? []).count
    }

    public static var isAvailable: Bool { UIFont(name: "JosefinSans-Bold", size: 12) != nil || UIFont(name: "JosefinSans-Regular", size: 12) != nil }

    /// Lot 01 : si une graisse précise manque, on prend une autre graisse de la même famille
    /// au lieu de retomber sur la police système (titres et logo qui ne s'affichaient pas en Josefin).
    static func resolved(_ name: String, family: String) -> String? {
        if UIFont(name: name, size: 12) != nil { return name }
        let faces = ["Bold", "SemiBold", "Regular", "ExtraBold"].map { "\(family)-\($0)" }
        return faces.first { UIFont(name: $0, size: 12) != nil }
    }

    static func headingName(_ w: Font.Weight) -> String {
        switch w {
        case .ultraLight, .thin, .light, .regular: return "JosefinSans-Regular"
        case .medium, .semibold: return "JosefinSans-SemiBold"
        default: return "JosefinSans-Bold"
        }
    }

    /// Lot 02 : Josefin Sans partout (demande : « appliquer Josefin dans toute l'application »).
    /// Passe à false pour revenir à Nunito Sans pour le texte courant (comme le site).
    public static var josefinEverywhere = true

    /// 51.2.1 : thème Skéomorphisme → Helvetica Neue, comme iOS 6.
    public static var helvetica = false
    /// 51.6 : thème iOS classique → police système (SF Pro).
    public static var systemUI = false
    /// 60.0 : dessin système imposé par un thème (chasse fixe, empattements).
    public static var designUI: Font.Design? = nil
    static func helveticaFont(_ size: CGFloat, _ w: Font.Weight, _ style: Font.TextStyle) -> Font {
        let name: String
        switch w {
        case .ultraLight, .thin, .light: name = "HelveticaNeue-Light"
        case .regular: name = "HelveticaNeue"
        case .medium: name = "HelveticaNeue-Medium"
        default: name = "HelveticaNeue-Bold"
        }
        return .custom(name, size: size, relativeTo: style)
    }

    static func bodyName(_ w: Font.Weight) -> String {
        if josefinEverywhere { return headingName(w == .regular || w == .light ? .regular : w) }
        switch w {
        case .ultraLight, .thin, .light, .regular: return "NunitoSans-Regular"
        case .medium, .semibold: return "NunitoSans-SemiBold"
        case .bold: return "NunitoSans-Bold"
        default: return "NunitoSans-ExtraBold"
        }
    }

    /// Titre (Josefin Sans). Josefin a un petit œil : on grossit légèrement.
    public static func heading(_ size: CGFloat, weight: Font.Weight = .bold, relativeTo style: Font.TextStyle = .title) -> Font {
        register()
        if helvetica { return helveticaFont(size, weight, style) }
        if let d = designUI { return .system(size: size, weight: weight, design: d) }
        if systemUI { return .system(size: size, weight: weight) }
        guard let name = resolved(headingName(weight), family: "JosefinSans") else { return .system(size: size, weight: weight, design: .rounded) }
        return .custom(name, size: size * 1.08, relativeTo: style)
    }

    /// Texte courant (Nunito Sans).
    public static func body(_ size: CGFloat, weight: Font.Weight = .regular, relativeTo style: Font.TextStyle = .body) -> Font {
        register()
        if helvetica { return helveticaFont(size, weight, style) }
        if let d = designUI { return .system(size: d == .monospaced ? size * 0.92 : size, weight: weight, design: d) }
        if systemUI { return .system(size: size, weight: weight) }
        guard let name = resolved(bodyName(weight), family: "NunitoSans") else { return .system(size: size, weight: weight, design: .rounded) }
        return .custom(name, size: josefinEverywhere ? size * 1.06 : size, relativeTo: style)
    }

    public static func size(of style: Font.TextStyle) -> CGFloat {
        switch style {
        case .largeTitle: return 34
        case .title: return 28
        case .title2: return 22
        case .title3: return 20
        case .headline: return 17
        case .body: return 17
        case .callout: return 16
        case .subheadline: return 15
        case .footnote: return 13
        case .caption: return 12
        case .caption2: return 11
        default: return 17
        }
    }

    public static func isHeading(_ style: Font.TextStyle) -> Bool {
        switch style {
        case .largeTitle, .title, .title2, .title3, .headline: return true
        default: return false
        }
    }

    /// Police du site pour un style iOS standard.
    public static func site(_ style: Font.TextStyle, weight: Font.Weight? = nil) -> Font {
        let heading = isHeading(style)
        let w = weight ?? (heading ? .bold : (style == .headline ? .semibold : .regular))
        return heading ? self.heading(size(of: style), weight: w, relativeTo: style)
                       : body(size(of: style), weight: w, relativeTo: style)
    }
}
