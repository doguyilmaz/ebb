import SwiftUI

struct EbbSurfaceButtonStyle: ButtonStyle {
    var cornerRadius: CGFloat = 10
    var selected = false
    var tint: Color = EbbTheme.tide
    var selectedFillOpacity = 0.1
    var hoverFill: Color = EbbTheme.muted.opacity(0.07)
    var pressedFill: Color = EbbTheme.muted.opacity(0.14)
    var showsBorder = false
    var focused = false

    func makeBody(configuration: Configuration) -> some View {
        SurfaceBody(configuration: configuration, style: self)
    }

    private struct SurfaceBody: View {
        let configuration: Configuration
        let style: EbbSurfaceButtonStyle
        @State private var hovered = false
        @Environment(\.accessibilityReduceMotion) private var reduceMotion

        private var fill: Color {
            if configuration.isPressed {
                return style.selected ? style.tint.opacity(style.selectedFillOpacity + 0.06) : style.pressedFill
            }
            if style.selected { return style.tint.opacity(style.selectedFillOpacity) }
            if style.focused { return EbbTheme.selected }
            if hovered { return style.hoverFill }
            return .clear
        }

        private var border: Color {
            if style.focused { return style.tint }
            if style.showsBorder && style.selected { return style.tint.opacity(0.4) }
            return .clear
        }

        var body: some View {
            configuration.label
                .background(fill, in: RoundedRectangle(cornerRadius: style.cornerRadius))
                .overlay {
                    RoundedRectangle(cornerRadius: style.cornerRadius)
                        .strokeBorder(border, lineWidth: 1)
                }
                .contentShape(RoundedRectangle(cornerRadius: style.cornerRadius))
                .scaleEffect(configuration.isPressed && !reduceMotion ? 0.98 : 1)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.1), value: configuration.isPressed)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.1), value: hovered)
                .onHover { hovered = $0 }
                .modifier(QuietFocusStyle())
        }
    }
}
