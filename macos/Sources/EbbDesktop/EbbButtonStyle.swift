import SwiftUI

struct EbbButtonStyle: ButtonStyle {
    enum Tone { case primary, secondary, accent, quiet }
    var tone: Tone = .secondary
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var fill: Color {
        switch tone {
        case .primary: EbbTheme.ink
        case .accent: EbbTheme.ink
        case .secondary: EbbTheme.panel
        case .quiet: .clear
        }
    }

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(EbbTheme.medium(12))
            .padding(.horizontal, 12).padding(.vertical, 7).frame(minHeight: 32)
            .foregroundStyle(tone == .primary || tone == .accent ? EbbTheme.panel : EbbTheme.ink)
            .background(fill.opacity(configuration.isPressed ? 0.75 : 1))
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(tone == .secondary ? EbbTheme.strongLine : .clear, lineWidth: 1))
            .opacity(enabled ? 1 : 0.5)
            .contentShape(Rectangle())
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.985 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.1), value: configuration.isPressed)
    }
}
