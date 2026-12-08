import EbbCore
import SwiftUI

struct SourceFlowView: NSViewRepresentable {
    let graph: SourceGraph
    @ObservedObject var state: SourceFlowState
    let open: (String) -> Void
    func makeNSView(context: Context) -> SourceFlowContainer { SourceFlowContainer() }
    func updateNSView(_ view: SourceFlowContainer, context: Context) {
        view.canvas.select = { [weak state] in state?.select($0) }; view.canvas.open = open
        view.canvas.configure(graph:graph,selected:state.selectedID,interactive:context.environment.isEnabled)
        view.needsLayout = true
    }
    static func dismantleNSView(_ view: SourceFlowContainer, coordinator: ()) { view.canvas.detach() }
}
