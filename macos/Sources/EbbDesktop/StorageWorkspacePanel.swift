import SwiftUI

struct StorageWorkspacePanel: ViewModifier {
    @Environment(\.displayScale) private var scale

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 18)
        content.background(EbbTheme.panel, in: shape)
            .clipShape(shape)
            .overlay { shape.strokeBorder(EbbTheme.line, lineWidth: 1 / max(scale, 1)).allowsHitTesting(false) }
    }
}
