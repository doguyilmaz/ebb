import EbbCore
import SwiftUI

struct NativeHistoryChanges: NSViewRepresentable {
    let rows: [Change]
    let state: HistoryState
    let contextKey: String
    let root: String
    let open: (String) -> Void
    @Environment(\.isEnabled) private var isEnabled

    func makeCoordinator() -> HistoryChangesCoordinator { HistoryChangesCoordinator(state: state) }
    func makeNSView(context: Context) -> HistoryChangesContainer { HistoryChangesContainer(coordinator: context.coordinator) }
    func updateNSView(_ view: HistoryChangesContainer, context: Context) {
        let coordinator = context.coordinator
        guard !coordinator.isDetached else { return }
        coordinator.open = open
        coordinator.setInteractive(isEnabled)
        coordinator.update(rows: rows, key: contextKey, root: root)
    }
    static func dismantleNSView(_ view: HistoryChangesContainer, coordinator: HistoryChangesCoordinator) { coordinator.detach() }
}
