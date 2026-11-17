import SwiftUI

struct EbbOpeningMark: NSViewRepresentable {
    var animating: Bool
    func makeNSView(context: Context) -> EbbOpeningMarkView { EbbOpeningMarkView() }
    func updateNSView(_ view: EbbOpeningMarkView, context: Context) { view.animating = animating }
    static func dismantleNSView(_ view: EbbOpeningMarkView, coordinator: ()) { view.stop() }
}
