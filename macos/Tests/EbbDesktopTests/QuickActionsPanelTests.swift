import AppKit
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class QuickActionsPanelTests: XCTestCase {
    func testAllExistingTasksRemainReachableExactlyOnce() {
        let tasks = QuickActionGroup.allCases.flatMap(\.actions)
        XCTAssertEqual(Set(tasks), Set(WorkspaceQuickAction.allCases))
        XCTAssertEqual(tasks.count, Set(tasks).count)
    }
    func testTaskPanelFitsWithoutScrollingInBothAppearances() throws {
        for (name, scheme) in [("light", ColorScheme.light), ("dark", .dark)] {
            let store = EbbStore()
            let host = NSHostingView(rootView: QuickActionsPanel(store: store, choose: { _ in XCTFail("Rendering must not perform an action") }).environment(\.colorScheme, scheme))
            host.frame.size = host.fittingSize
            let window = NSWindow(contentRect: host.bounds, styleMask: [.borderless], backing: .buffered, defer: false)
            window.appearance = NSAppearance(named: name == "dark" ? .darkAqua : .aqua); window.contentView = host
            defer { window.contentView = nil }
            host.layoutSubtreeIfNeeded()
            XCTAssertEqual(host.bounds.width, 660)
            XCTAssertLessThanOrEqual(host.bounds.height, 560)
            XCTAssertFalse(SourcesFixture.views(host).contains { $0 is NSScrollView })
            guard let directory = ProcessInfo.processInfo.environment["EBB_QUICK_ACTION_RENDER_DIR"] else { continue }
            let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: bitmap)
            try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: directory).appendingPathComponent("quick-actions-" + name + ".png"))
        }
    }
    func testDismantledPopoverReleasesItsHostedStore() {
        weak var released: EbbStore?
        let popover = NSPopover()
        autoreleasepool {
            let store = EbbStore(); released = store
            let coordinator = QuickActionsCoordinator(store: store, popover: popover)
            coordinator.detach()
            coordinator.popoverDidClose(Notification(name: NSPopover.didCloseNotification, object: popover))
            XCTAssertNil(popover.contentViewController)
            XCTAssertFalse(store.showHelp)
        }
        XCTAssertNil(released)
    }
}
