import SwiftUI

struct WorkspaceNavigationItemStyle: ButtonStyle {
    var cornerRadius: CGFloat = 10
    var selected = false
    var focused = false
    var edgeHeight: CGFloat = 20

    static func edgeHeight(for itemHeight: CGFloat) -> CGFloat {
        max(16, min(24, itemHeight - 32))
    }

    func makeBody(configuration: Configuration) -> some View {
        BodyView(configuration: configuration, style: self)
    }

    private struct BodyView: View {
        let configuration: Configuration
        let style: WorkspaceNavigationItemStyle
        @State private var hovered = false
        @Environment(\.colorScheme) private var scheme
        @Environment(\.colorSchemeContrast) private var contrast
        @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        @Environment(\.displayScale) private var displayScale

        private var shape: RoundedRectangle {
            RoundedRectangle(cornerRadius: style.cornerRadius, style: .continuous)
        }
        private var solid: Bool { reduceTransparency || contrast == .increased }
        private var tint: Color { EbbTheme.tide }
        private var fill: Color {
            if style.selected {
                let base = scheme == .dark ? 0.17 : 0.10
                return tint.opacity(base + (configuration.isPressed ? 0.09 : hovered ? 0.04 : 0))
            }
            if configuration.isPressed { return EbbTheme.pressed }
            if style.focused { return EbbTheme.selected }
            return hovered ? EbbTheme.hover : .clear
        }

        var body: some View {
            configuration.label
                .background {
                    ZStack(alignment: .leading) {
                        if style.selected && solid { shape.fill(EbbTheme.panel) }
                        shape.fill(fill)
                        if style.selected {
                            if !solid {
                                RadialGradient(colors: [tint.opacity(0.16), .clear, tint.opacity(0.09), .clear],
                                               center: .topLeading, startRadius: 0, endRadius: 68)
                                shape.strokeBorder(LinearGradient(colors: [.white.opacity(scheme == .dark ? 0.18 : 0.8), .clear],
                                                                  startPoint: .top, endPoint: .bottom),
                                                   lineWidth: 1 / max(displayScale, 1))
                            }
                            shape.strokeBorder(tint.opacity(solid ? 0.78 : 0.26), lineWidth: 1)
                            Capsule().fill(tint).frame(width: contrast == .increased ? 3 : 2, height: style.edgeHeight)
                        }
                        if style.focused {
                            shape.strokeBorder(tint, lineWidth: contrast == .increased ? 2 : 1.5)
                        }
                    }
                    .clipShape(shape)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.13), value: style.selected)
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.1), value: hovered)
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.1), value: configuration.isPressed)
                }
                .contentShape(shape)
                .onHover { hovered = $0 }
        }
    }
}
