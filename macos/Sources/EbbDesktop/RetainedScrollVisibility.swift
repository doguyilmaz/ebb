import SwiftUI

/// Hides a retained native scroll subtree without replacing its SwiftUI task owner.
struct RetainedScrollVisibility: NSViewRepresentable {
    let visible: Bool
    func makeNSView(context: Context) -> RetainedScrollVisibilityView { RetainedScrollVisibilityView() }
    func updateNSView(_ view: RetainedScrollVisibilityView, context: Context) {
        view.visible = visible
        view.applyVisibility()
    }
}
