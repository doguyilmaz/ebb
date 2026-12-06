import EbbRuntime
import SwiftUI

struct SystemActivityProcessTable: NSViewRepresentable {
    let rows: [SystemActivityProcess]
    @ObservedObject var state: SystemActivityProcessState
    func makeCoordinator() -> SystemActivityProcessCoordinator { SystemActivityProcessCoordinator(state: state) }
    func makeNSView(context: Context) -> SystemActivityProcessContainer { SystemActivityProcessContainer(coordinator: context.coordinator) }
    func updateNSView(_ view: SystemActivityProcessContainer, context: Context) {
        context.coordinator.setInteractive(context.environment.isEnabled)
        context.coordinator.update(rows: rows, rank: state.rank)
    }
    static func dismantleNSView(_ view: SystemActivityProcessContainer, coordinator: SystemActivityProcessCoordinator) { coordinator.detach() }
}
