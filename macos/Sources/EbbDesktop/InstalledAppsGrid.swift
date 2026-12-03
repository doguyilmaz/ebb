import AppKit
import SwiftUI

struct InstalledAppsGrid: NSViewRepresentable {
    let listing: InstalledAppsListing
    let running: Set<String>
    @Binding var selection: String?
    let context: UUID?
    let captions: [FilePathKey: String]
    var position: AppLibraryReadingPosition? = nil

    func makeCoordinator() -> InstalledAppsGridCoordinator { .init(selection: $selection, position: position) }
    func makeNSView(context: Context) -> NSScrollView { Self.makeScroll(coordinator: context.coordinator) }

    static func makeScroll(coordinator: InstalledAppsGridCoordinator) -> NativeFileScrollView {
        let grid = InstalledAppsGridView()
        let layout = NSCollectionViewFlowLayout()
        layout.minimumInteritemSpacing = 8; layout.minimumLineSpacing = 8
        layout.sectionInset = NSEdgeInsets(top: 4, left: 10, bottom: 12, right: 10)
        grid.collectionViewLayout = layout
        grid.backgroundColors = [.clear]; grid.isSelectable = true
        grid.allowsMultipleSelection = false; grid.allowsEmptySelection = false
        grid.focusRingType = .none; grid.autoresizingMask = [.width]
        grid.register(AppGridItem.self, forItemWithIdentifier: NSUserInterfaceItemIdentifier("app"))
        grid.dataSource = coordinator; grid.delegate = coordinator
        grid.setAccessibilityLabel("Installed applications · Icons")
        let scroll = NativeFileScrollView()
        scroll.borderType = .noBorder; scroll.drawsBackground = false
        scroll.automaticallyAdjustsContentInsets = false
        scroll.contentInsets = NSEdgeInsets(top: 0, left: 0, bottom: 0, right: 10)
        scroll.hasVerticalScroller = true; scroll.autohidesScrollers = true
        scroll.scrollerStyle = .overlay; scroll.verticalScroller?.controlSize = .small
        scroll.documentView = grid; coordinator.grid = grid
        return scroll
    }
    func updateNSView(_ scroll: NSScrollView, context: Context) {
        let coordinator = context.coordinator
        guard !coordinator.isDetached else { return }
        coordinator.selection = $selection
        coordinator.setInteractive(context.environment.isEnabled)
        coordinator.update(listing: listing, running: running, context: self.context, captions: captions)
    }
    static func dismantleNSView(_ scroll: NSScrollView, coordinator: InstalledAppsGridCoordinator) {
        coordinator.detach(); (scroll as? NativeFileScrollView)?.cancelRestoration(); scroll.documentView = nil
    }
}
