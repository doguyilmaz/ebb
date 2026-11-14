import AppKit
import EbbCore
import SwiftUI

struct NativeFileTable: NSViewRepresentable {
    let items: [FileItem]
    let state: ExploreState
    let contextKey: String
    let basePath: String
    let showsFileCount: Bool
    @Binding var selection: Set<String>
    let open: (String) -> Void
    let inspect: (String) -> Void
    let reveal: (String) -> Void

    func makeCoordinator() -> NativeFileTableCoordinator { NativeFileTableCoordinator(state: state, selection: $selection) }

    func makeNSView(context: Context) -> NativeFileTableContainer { Self.makeContainer(coordinator: context.coordinator) }

    func updateNSView(_ container: NativeFileTableContainer, context: Context) {
        context.coordinator.basePath = basePath
        context.coordinator.table?.tableColumn(withIdentifier: NSUserInterfaceItemIdentifier("files"))?.isHidden = !showsFileCount
        context.coordinator.selection = $selection
        context.coordinator.open = open
        context.coordinator.inspect = inspect
        context.coordinator.reveal = reveal
        context.coordinator.update(items: items, key: contextKey)
    }
}
