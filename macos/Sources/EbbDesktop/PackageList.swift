import AppKit
import SwiftUI

struct PackageList: NSViewRepresentable {
    @ObservedObject var state: PackageBrowserState
    func makeCoordinator() -> PackageListCoordinator { PackageListCoordinator(state: state) }
    func makeNSView(context: Context) -> NativeFileScrollView {
        Self.makeScroll(coordinator: context.coordinator)
    }
    func updateNSView(_ view: NativeFileScrollView, context: Context) { context.coordinator.setInteractive(context.environment.isEnabled); context.coordinator.update() }
    static func dismantleNSView(_ view: NativeFileScrollView, coordinator: PackageListCoordinator) { coordinator.detach() }
}
