import SwiftUI

struct WorkspaceWindowAnchor: NSViewRepresentable {
    var store: EbbStore

    func makeNSView(context: Context) -> WorkspaceWindowNSView {
        let view = WorkspaceWindowNSView()
        view.store = store
        return view
    }
    func updateNSView(_ view: WorkspaceWindowNSView, context: Context) {}
}
