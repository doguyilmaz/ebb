import SwiftUI

struct EbbButtonStyle: PrimitiveButtonStyle {
    enum Tone { case primary, secondary, accent, quiet }
    var tone: Tone = .secondary

    @ViewBuilder func makeBody(configuration: Configuration) -> some View {
        switch tone {
        case .primary, .accent:
            Button(configuration).buttonStyle(.borderedProminent).controlSize(.regular)
        case .secondary:
            Button(configuration).buttonStyle(.bordered).controlSize(.regular)
        case .quiet:
            Button(configuration).buttonStyle(.borderless).controlSize(.regular)
        }
    }
}
