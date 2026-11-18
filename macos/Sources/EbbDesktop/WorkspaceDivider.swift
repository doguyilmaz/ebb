import SwiftUI

struct WorkspaceDivider: View {
    var axis: Axis = .horizontal
    @Environment(\.displayScale) private var scale

    var body: some View {
        let pixel = 1 / max(scale, 1)
        Rectangle().fill(EbbTheme.line)
            .frame(width: axis == .vertical ? pixel : nil, height: axis == .horizontal ? pixel : nil)
            .allowsHitTesting(false).accessibilityHidden(true)
    }
}
