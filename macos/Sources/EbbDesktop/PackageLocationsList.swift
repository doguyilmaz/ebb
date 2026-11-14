import AppKit
import SwiftUI

struct PackageLocationsList: NSViewRepresentable {
    @ObservedObject var state: PackageBrowserState
    let open: (String) -> Void
    let reveal: (String) -> Void
    func makeCoordinator() -> PackageLocationsCoordinator { PackageLocationsCoordinator(state: state) }
    func makeNSView(context: Context) -> NativeFileScrollView {
        Self.makeScroll(coordinator: context.coordinator)
    }
    func updateNSView(_ view: NativeFileScrollView, context: Context) {
        context.coordinator.open = open; context.coordinator.reveal = reveal
        context.coordinator.setInteractive(context.environment.isEnabled); context.coordinator.update()
    }
    static func dismantleNSView(_ view: NativeFileScrollView, coordinator: PackageLocationsCoordinator) { coordinator.detach() }
}
