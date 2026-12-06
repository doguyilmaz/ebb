import AppKit
import EbbCore
import SwiftUI

struct NativeFileTable: NSViewRepresentable {
    let items: [FileItem]
    let state: ExploreState
    let contextKey: String
    let basePath: String
    let filter: String
    let showsFileCount: Bool
    @Binding var selection: FilePathSet
    let open: (String) -> Void
    let inspect: (FileItem) -> Void
    let reveal: (String) -> Void
    var isUpdating = false
    var showsRows = true
    var allowsLiveFileActions: () -> Bool = { true }
    var directoryQuery: DirectoryQuery?

    func makeCoordinator() -> NativeFileTableCoordinator { NativeFileTableCoordinator(state: state, selection: $selection) }

    func makeNSView(context: Context) -> NativeFileTableContainer { Self.makeContainer(coordinator: context.coordinator) }

    static func dismantleNSView(_ container: NativeFileTableContainer, coordinator: NativeFileTableCoordinator) {
        coordinator.close()
    }

    func updateNSView(_ container: NativeFileTableContainer, context: Context) {
        context.coordinator.allowsLiveFileActions = allowsLiveFileActions
        context.coordinator.setInteractive(context.environment.isEnabled && !isUpdating)
        let hideRows = !showsRows || (isUpdating && !FilePathKey.matches(context.coordinator.displayedContext, contextKey))
        if container.scroll.isHidden != hideRows { container.scroll.isHidden = hideRows }
        let hideCounts = !showsFileCount
        if let counts = context.coordinator.table?.tableColumn(withIdentifier: NSUserInterfaceItemIdentifier("files")),
           counts.isHidden != hideCounts {
            counts.isHidden = hideCounts
            container.header.invalidateColumns()
        }
        // Keep the previous document and its saved offset until new data is
        // ready. A transient empty reload would clamp that folder's offset.
        guard !isUpdating else { return }
        context.coordinator.basePath = basePath
        context.coordinator.selection = $selection
        context.coordinator.open = open
        context.coordinator.inspect = inspect
        context.coordinator.reveal = reveal
        context.coordinator.update(items: items, key: contextKey, directory: directoryQuery, filter: filter)
    }
}
