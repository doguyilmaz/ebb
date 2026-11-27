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
        var referenceSize: NSSize?
        for (name, scheme) in [("light", ColorScheme.light), ("dark", .dark)] {
            for group in QuickActionGroup.allCases {
                let store = EbbStore()
                let host = NSHostingView(rootView: QuickActionsPanel(store: store, choose: { _ in XCTFail("Rendering must not perform an action") }, selectedGroup: group).environment(\.colorScheme, scheme))
                host.frame.size = host.fittingSize
                let window = NSWindow(contentRect: host.bounds, styleMask: [.borderless], backing: .buffered, defer: false)
                window.appearance = NSAppearance(named: name == "dark" ? .darkAqua : .aqua); window.contentView = host
                defer { window.contentView = nil }
                host.layoutSubtreeIfNeeded()
                if let directory = ProcessInfo.processInfo.environment["EBB_QUICK_ACTION_RENDER_DIR"] {
                let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                host.cacheDisplay(in: host.bounds, to: bitmap)
                try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: directory).appendingPathComponent("quick-actions-" + String(describing: group) + "-" + name + ".png"))
                }
                XCTAssertEqual(host.bounds.width, 440)
                if let referenceSize { XCTAssertEqual(host.fittingSize, referenceSize) }
                else { referenceSize = host.fittingSize }
                let labels = group.actions.map(\.title) + QuickActionGroup.allCases.map(\.rawValue) + ["Find a task", "Choose a scan location", "Refresh results", "Help"]
                // Vision can normalize a typographic apostrophe to ASCII.
                let frames = try RenderedViewText.frames(in: host, labels: labels + labels.map { $0.replacingOccurrences(of: "’", with: "'") })
                for label in labels {
                    XCTAssertTrue(host.bounds.insetBy(dx: -1, dy: -1).contains(try XCTUnwrap(frames[label] ?? frames[label.replacingOccurrences(of: "’", with: "'")], group.rawValue + " " + label)))
                }
                for action in group.actions {
                    let title = try XCTUnwrap(frames[action.title] ?? frames[action.title.replacingOccurrences(of: "’", with: "'")])
                    XCTAssertLessThan(title.height, 25, "Task titles remain on one readable line")
                }
                XCTAssertLessThanOrEqual(host.bounds.height, 560)
                XCTAssertFalse(SourcesFixture.views(host).contains { $0 is NSScrollView })

            }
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
