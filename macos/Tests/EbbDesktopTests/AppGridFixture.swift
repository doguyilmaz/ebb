import AppKit
import SwiftUI
@testable import EbbDesktop

@MainActor
final class AppGridFixture {
    let coordinator: InstalledAppsGridCoordinator
    let scroll: NativeFileScrollView
    let window: NSWindow
    var grid: InstalledAppsGridView { scroll.documentView as! InstalledAppsGridView }

    init(selection: Binding<String?>) {
        coordinator = InstalledAppsGridCoordinator(selection: selection)
        scroll = InstalledAppsGrid.makeScroll(coordinator: coordinator)
        scroll.frame = CGRect(x: 0, y: 0, width: 330, height: 400)
        scroll.documentView?.frame = scroll.bounds
        window = NSWindow(contentRect: scroll.bounds, styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = scroll
    }
    func layout() { window.layoutIfNeeded(); scroll.layoutSubtreeIfNeeded() }
    func close() { coordinator.detach(); window.contentView = nil }
}
