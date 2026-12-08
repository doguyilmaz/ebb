import AppKit
import SwiftUI

struct DuplicateInteractionAnchor: NSViewRepresentable {
    let fixture: DuplicateInteractionFixture
    func makeNSView(context: Context) -> DuplicateInteractionAnchorView {
        let view = DuplicateInteractionAnchorView(); view.fixture = fixture; return view
    }
    func updateNSView(_ nsView: DuplicateInteractionAnchorView, context: Context) {}
}
