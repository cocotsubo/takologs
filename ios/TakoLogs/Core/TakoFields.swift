import SwiftUI

/// Lot 02 : champs de saisie du design system TakoLogs (remplacent les champs noirs `.roundedBorder`).
struct TakoFieldStyle: ViewModifier {
    @Environment(\.palette) private var p
    @FocusState private var focused: Bool

    func body(content: Content) -> some View {
        content
            .focused($focused)
            .font(.tako(.body, weight: .semibold))
            .padding(.horizontal, 14).padding(.vertical, 10)
            .background(p.isDark ? Color.white.opacity(0.06) : Color.white.opacity(0.55), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(focused ? p.accent : p.foreground.opacity(0.12), lineWidth: focused ? 1.6 : 0.8)
            )
            .animation(.easeOut(duration: 0.18), value: focused)
    }
}

extension View {
    /// Champ de saisie au style TakoLogs.
    func takoField() -> some View { modifier(TakoFieldStyle()) }
}

/// Règle du serveur (signup et reset-password) : 8 à 128 caractères.
/// Comptés comme le serveur le plus strict, pour ne jamais annoncer « bon » un mot de passe qu'il refuserait.
enum PasswordRule {
    static let minimum = 8
    static func count(_ s: String) -> Int { s.unicodeScalars.count }
    static func isValid(_ s: String) -> Bool { count(s) >= minimum && s.utf16.count <= 128 }
}

/// Mot de passe avec bouton « afficher » et, pour un nouveau mot de passe, le nombre de caractères restants.
struct TakoPasswordField: View {
    @Binding var text: String
    /// Inscription ou réinitialisation (la longueur minimale est alors affichée).
    var isNew = false
    @Environment(\.palette) private var p
    @State private var visible = false
    @FocusState private var focus: Bool

    private var placeholder: String { isNew ? T("login.passwordPh") : T("login.password") }
    private var hint: String {
        let n = PasswordRule.count(text), missing = PasswordRule.minimum - n
        if n == 0 { return TL("8 caractères minimum", "At least 8 characters") }
        if missing > 0 { return missing == 1 ? TL("Encore 1 caractère", "1 more character") : TL("Encore \(missing) caractères", "\(missing) more characters") }
        return PasswordRule.isValid(text) ? TL("Longueur suffisante", "Long enough") : TL("128 caractères maximum", "128 characters maximum")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Group {
                    if visible { TextField(placeholder, text: $text) } else { SecureField(placeholder, text: $text) }
                }
                .textContentType(isNew ? .newPassword : .password)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
                .focused($focus)
                Button {
                    let wasFocused = focus
                    visible.toggle()
                    if wasFocused { Task { @MainActor in focus = true } }
                } label: {
                    Image(systemName: visible ? "eye.slash" : "eye").foregroundStyle(p.secondary).frame(width: 32, height: 24).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(visible ? TL("Masquer le mot de passe", "Hide password") : TL("Afficher le mot de passe", "Show password"))
            }
            .takoField()
            if isNew {
                Label(hint, systemImage: PasswordRule.isValid(text) ? "checkmark.circle.fill" : "circle")
                    .font(.tako(.caption, weight: .semibold))
                    .foregroundStyle(PasswordRule.isValid(text) ? p.good : p.secondary)
            }
        }
    }
}

/// Lot 02 : valeur numérique avec boutons − / + animés et unité (quantités, durées, heures…).
struct TakoValueField: View {
    let label: String
    @Binding var text: String
    var unit: String = ""
    var step: Double = 1
    var range: ClosedRange<Double> = 0...10_000
    @Environment(\.palette) private var p
    @State private var bump = false

    private var value: Double { Double(text.replacingOccurrences(of: ",", with: ".")) ?? 0 }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(.tako(.caption)).foregroundStyle(p.secondary)
            HStack(spacing: 8) {
                stepButton("minus") { set(value - step) }
                HStack(spacing: 4) {
                    TextField("0", text: $text).keyboardType(.decimalPad).multilineTextAlignment(.center).monospacedDigit()
                    if !unit.isEmpty { Text(unit).font(.tako(.footnote, weight: .semibold)).foregroundStyle(p.secondary) }
                }
                .takoField()
                .scaleEffect(bump ? 1.04 : 1)
                stepButton("plus") { set(value + step) }
            }
        }
    }

    private func stepButton(_ icon: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.tako(.headline, weight: .bold)).frame(width: 40, height: 40)
        }
        .buttonStyle(.glass)
        .accessibilityLabel(icon == "plus" ? TL("Augmenter \(label)", "Increase \(label)") : TL("Diminuer \(label)", "Decrease \(label)"))
    }

    private func set(_ v: Double) {
        let c = min(max(v, range.lowerBound), range.upperBound)
        text = c == c.rounded() ? String(Int(c)) : String(format: "%.1f", c)
        Haptics.tap()
        withAnimation(.spring(response: 0.2, dampingFraction: 0.5)) { bump = true }
        withAnimation(.spring(response: 0.3, dampingFraction: 0.7).delay(0.12)) { bump = false }
    }
}

/// Lot 02 : fondu progressif des éléments qui entrent ou sortent de l'écran pendant le défilement.
/// Coupé si « Réduire les animations » ou si les animations de l'interface sont désactivées.
private struct ScrollFade: ViewModifier {
    @ObservedObject private var settings = AppSettings.shared

    func body(content: Content) -> some View {
        if settings.v.uiAnimations && !UIAccessibility.isReduceMotionEnabled && !settings.lite {
            content.scrollTransition(.animated(.easeOut(duration: 0.25))) { c, phase in
                c.opacity(phase.isIdentity ? 1 : 0.35)
                 .scaleEffect(phase.isIdentity ? 1 : 0.97)
            }
        } else {
            content
        }
    }
}

extension View {
    func takoScrollFade() -> some View { modifier(ScrollFade()) }
}

/// Passe 7 : diagnostic de la police (Réglages › Liquid Glass). Envoie une capture de ce bloc si le texte n'est pas en Josefin.
struct FontDiagnosticView: View {
    @Environment(\.palette) private var p
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(TL("Police : Josefin Sans", "Font: Josefin Sans")).font(.tako(.subheadline, weight: .bold))
            Text("Aa Bb Cc 0123 — TakoLogs").font(TakoFonts.body(17))
            Text("Aa Bb Cc 0123 — " + TL("police système", "system font")).font(.system(size: 17))
            ForEach(TakoFonts.report, id: \.0) { r in
                Label(r.0, systemImage: r.1 ? "checkmark.circle.fill" : "xmark.octagon.fill")
                    .font(.system(size: 12, weight: .medium)).foregroundStyle(r.1 ? p.good : p.danger)
            }
            Text(TL("Fichiers .ttf dans l’app : \(TakoFonts.bundledCount)", ".ttf files in the app: \(TakoFonts.bundledCount)"))
                .font(.system(size: 12)).foregroundStyle(p.secondary)
        }
    }
}
