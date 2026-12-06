import SwiftUI

struct NativeOperationHistory: NSViewRepresentable {
    let rows: [OperationReceipt]
    let state: OperationHistoryState
    let contextKey: String
    let reveal: (String) -> Void
    func makeCoordinator() -> OperationHistoryCoordinator { OperationHistoryCoordinator(state: state) }
    func makeNSView(context: Context) -> OperationHistoryContainer { OperationHistoryContainer(coordinator: context.coordinator) }
    func updateNSView(_ view: OperationHistoryContainer, context: Context) {
        let coordinator = context.coordinator
        guard !coordinator.isDetached else { return }
        coordinator.reveal = reveal
        coordinator.setInteractive(context.environment.isEnabled)
        coordinator.update(rows: rows, context: contextKey)
    }
    static func dismantleNSView(_ view: OperationHistoryContainer, coordinator: OperationHistoryCoordinator) { coordinator.detach() }
}
