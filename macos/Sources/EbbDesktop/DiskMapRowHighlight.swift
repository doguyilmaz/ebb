import SwiftUI

struct DiskMapRowHighlight: NSViewRepresentable {
    let item: DiskMapHoverItem
    let state: DiskMapHoverState
    let context: UUID?
    let selected: Bool
    let color: Color
    var keyboardFocused = false

    func makeNSView(context: Context) -> DiskMapRowHighlightView { DiskMapRowHighlightView() }
    func updateNSView(_ view: DiskMapRowHighlightView, context: Context) {
        view.configure(item: item, state: state, context: self.context, selected: selected, color: NSColor(color),
                       enabled: context.environment.isEnabled, keyboardFocused: keyboardFocused)
    }
    static func dismantleNSView(_ view: DiskMapRowHighlightView, coordinator: ()) { view.detach() }
}
