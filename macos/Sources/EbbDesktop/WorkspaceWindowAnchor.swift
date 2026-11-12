import SwiftUI

struct WorkspaceWindowAnchor: NSViewRepresentable {
    func makeNSView(context: Context) -> WorkspaceWindowNSView { WorkspaceWindowNSView() }
    func updateNSView(_ view: WorkspaceWindowNSView, context: Context) {}
}
