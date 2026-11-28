import AppKit
import EbbCore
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

    func testArrowKeysReachAllVisibleTasksAndReturnToTheirGroup() {
        for group in QuickActionGroup.allCases {
            var focus = QuickActionFocus.group(group)
            let order = group.actions.map(QuickActionFocus.task) + group.relatedCommands.map { .related($0.id) }
            XCTAssertEqual(focus.moving(.right, in: group), order.first)
            for (index, row) in order.enumerated() {
                focus = row
                XCTAssertEqual(focus.moving(.left, in: group), .group(group))
                XCTAssertEqual(focus.moving(.down, in: group), order.indices.contains(index + 1) ? order[index + 1] : nil)
                XCTAssertEqual(focus.moving(.up, in: group), index > 0 ? order[index - 1] : nil)
            }
        }
        XCTAssertEqual(QuickActionFocus.group(.space).moving(.down, in: .space), .group(.apps))
        XCTAssertEqual(QuickActionFocus.group(.care).moving(.up, in: .care), .group(.apps))
        XCTAssertNil(QuickActionFocus.group(.space).moving(.up, in: .space))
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
                XCTAssertEqual(host.bounds.width, QuickActionsPanel.width)
                if let referenceSize { XCTAssertEqual(host.fittingSize, referenceSize) }
                else { referenceSize = host.fittingSize }
                let labels = group.actions.map(\.title) + group.actions.map(\.searchHint)
                    + group.relatedCommands.map(\.title) + group.relatedCommands.map(\.hint) + QuickActionGroup.allCases.map(\.rawValue)
                    + ["Find a task", "Choose a scan location", "Refresh results", "Help"]
                // Vision can normalize a typographic apostrophe to ASCII.
                let frames = try RenderedViewText.frames(in: host, labels: labels + labels.map { $0.replacingOccurrences(of: "’", with: "'") })
                for label in labels {
                    XCTAssertTrue(host.bounds.insetBy(dx: -1, dy: -1).contains(try XCTUnwrap(frames[label] ?? frames[label.replacingOccurrences(of: "’", with: "'")], group.rawValue + " " + label)))
                }
                for action in group.actions {
                    let title = try XCTUnwrap(frames[action.title] ?? frames[action.title.replacingOccurrences(of: "’", with: "'")])
                    XCTAssertLessThan(title.height, 25, "Task titles remain on one readable line")
                }
                let location = try XCTUnwrap(frames["Choose a scan location"])
                let firstTask = try XCTUnwrap(frames[group.actions[0].title] ??
                    frames[group.actions[0].title.replacingOccurrences(of: "’", with: "'")])
                XCTAssertTrue(host.isFlipped ? location.maxY < firstTask.minY : location.minY > firstTask.maxY)
                XCTAssertLessThanOrEqual(host.bounds.height, 560)
                XCTAssertFalse(SourcesFixture.views(host).contains { $0 is NSScrollView })

            }
        }
    }
    func testLongUnavailableLocationKeepsTheOtherUtilitiesInPlace() throws {
        let root = "/Volumes/Łódź 写真 アーカイブ/Deliveries/International Editorial Collections/2026/Client proofs"
        let store = EbbStore()
        let panel = QuickActionsPanel(store: store, choose: { _ in XCTFail("Rendering must not run a task") })
        let (host, window) = AppLibraryFixture.mount(panel, size: NSHostingView(rootView: panel).fittingSize)
        defer { window.contentView = nil }
        let labels = ["Refresh results", "Service", "Help"]
        let initial = try RenderedViewText.frames(in: host, labels: labels)
        store.status = Status(version: "0.8.514", scan: .init(running: false), last: Meta(id: "catalogue", time: "", root: root),
            defaultRoot: root, fullDiskAccess: false, access: Access(kind: "app"), askAvailable: false, sandboxed: true)
        host.layoutSubtreeIfNeeded()
        let available = try RenderedViewText.frames(in: host, labels: labels + ["Check for changes", "Last scanned location"])
        store.liveScan.checkingSavedLocation = true
        host.layoutSubtreeIfNeeded()
        let verifying = try RenderedViewText.frames(in: host, labels: labels + ["Checking scan location"])
        store.liveScan.checkingSavedLocation = false
        store.liveScan.savedLocationIssue = .changed(root)
        host.layoutSubtreeIfNeeded()
        let unavailable = try RenderedViewText.frames(in: host, labels: labels + ["Scan location changed", "Choose a scan location"])
        XCTAssertNotNil(available["Check for changes"])
        XCTAssertNotNil(available["Last scanned location"])
        XCTAssertNotNil(verifying["Checking scan location"])
        XCTAssertNotNil(unavailable["Scan location changed"])
        XCTAssertNotNil(unavailable["Choose a scan location"])
        for label in labels {
            let before = try XCTUnwrap(initial[label])
            for state in [available, verifying, unavailable] {
                let after = try XCTUnwrap(state[label])
                XCTAssertEqual(after.midX, before.midX, accuracy: 2)
                XCTAssertEqual(after.midY, before.midY, accuracy: 2)
            }
        }
    }

    func testRunningScanNamesTheActiveLocationInsteadOfTheLastScan() throws {
        let store = EbbStore()
        let archived = "/Volumes/Studio Archive"
        let newRoot = "/Volumes/Working Files"
        store.status = Status(version: "0.8.598", scan: .init(running: true, root: newRoot),
            last: Meta(id: "catalogue", time: "", root: archived), defaultRoot: archived,
            fullDiskAccess: false, access: Access(kind: "app"), askAvailable: false, sandboxed: true)
        store.liveScan.progress = .init(files: 14, path: newRoot + "/renders")
        let panel = QuickActionsPanel(store: store, choose: { _ in XCTFail("Rendering must not run a task") })
        let (host, window) = AppLibraryFixture.mount(panel, size: NSHostingView(rootView: panel).fittingSize)
        defer { window.contentView = nil }
        let labels = ["Scanning", "14 files", "Working Files", "Studio Archive", "Last scanned location"]
        let frames = try RenderedViewText.frames(in: host, labels: labels)
        for label in labels.prefix(3) { XCTAssertNotNil(frames[label], label) }
        XCTAssertNil(frames["Studio Archive"])
        XCTAssertNil(frames["Last scanned location"])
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
