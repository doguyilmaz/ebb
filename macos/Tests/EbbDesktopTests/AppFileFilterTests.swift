import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class AppFileFilterTests: XCTestCase {
    private let app = ApplicationMetadata(name: "Studio", bundleId: "com.example.Studio", path: "/Applications/Studio.app")
    private let first = "/Users/sample/Library/Preferences/com.example.Studio.plist"
    private let second = "/Users/sample/Library/Preferences/ByHost/com.example.Studio.host.plist"
    private let shared = "/Users/sample/Library/Preferences/com.example.Studio.shared.plist"

    private func inventory() -> AppFileInventory {
        .init(report: .init(application: app, locations: [
            .init(path: app.path, role: "application", state: "measured", bytes: 100, alloc: 100),
            .init(path: first, relation: "identifier", role: "data", state: "measured", bytes: 10, alloc: 10),
            .init(path: second, relation: "identifier", role: "data", state: "measured", bytes: 20, alloc: 20),
            .init(path: shared, relation: "identifier", shared: true, keptBecause: "Another app uses these settings", role: "data", state: "kept")
        ], complete: true))
    }

    func testSearchMatchesCategoryAndFullPathWithoutChangingAuthority() {
        let inventory = inventory(), selected: Set<String> = [first, second]
        XCTAssertEqual(AppFileFilter(query: "  PREFERENCES \n").visiblePaths(in: inventory, selection: selected), [first, second, shared])
        XCTAssertEqual(AppFileFilter(query: "ByHost").visiblePaths(in: inventory, selection: selected), [second])
        XCTAssertEqual(AppFileFilter(scope: .kept).visiblePaths(in: inventory, selection: selected), [shared])
        XCTAssertEqual(AppFileFilter(scope: .selected).visiblePaths(in: inventory, selection: selected.union([shared, "/unverified"])), selected)
        XCTAssertEqual(AppFileFilter(query: "ByHost").hiddenSelectionCount(in: inventory, selection: selected), 1)
        XCTAssertEqual(inventory.removablePaths, [app.path, first, second])
        XCTAssertEqual(inventory.bytes(in: selected), 30)
    }

    func testCachedSearchTracksOnlyTheCurrentInventoryAndSelectionScope() throws {
        let original = inventory()
        let filter = AppFileFilter(query: "ByHost")
        let firstMatch = try XCTUnwrap(original.files(matching: filter, selection: [first]).roots.first)
        let sameMatch = try XCTUnwrap(original.files(matching: filter, selection: [second]).roots.first)
        XCTAssertTrue(firstMatch === sameMatch)
        XCTAssertEqual(filter.hiddenSelectionCount(in: original, selection: [first, shared, "/unverified"]), 1)
        XCTAssertEqual(filter.hiddenSelectionCount(in: original, selection: [second]), 0)

        let selectedOnly = AppFileFilter(query: "ByHost", scope: .selected)
        XCTAssertTrue(original.files(matching: selectedOnly, selection: [first]).roots.isEmpty)
        XCTAssertEqual(original.files(matching: selectedOnly, selection: [second]).removablePaths, [second])
        XCTAssertTrue(original.files(matching: selectedOnly, selection: []).roots.isEmpty)
        let refreshed = inventory()
        let newMatch = try XCTUnwrap(refreshed.files(matching: filter, selection: [second]).roots.first)
        XCTAssertFalse(newMatch === firstMatch)
        XCTAssertFalse(refreshed.contains(try XCTUnwrap(firstMatch.children.first)))
    }

    func testReplacingASearchReleasesItsFilteredGroup() {
        let inventory = inventory()
        weak var previousGroup: AppFileNode?
        autoreleasepool {
            previousGroup = inventory.files(matching: .init(query: "ByHost"), selection: []).roots.first
        }
        XCTAssertNotNil(previousGroup)
        _ = inventory.files(matching: .init(query: "absent"), selection: [])
        XCTAssertNil(previousGroup)
    }

    func testHiddenSelectionNavigationPreservesTheDraftAndRestoresTheOriginalFilter() throws {
        let inventory = inventory()
        let filter = AppFileFilter(query: "  ByHost  ", scope: .all)
        var navigation = AppFileFilterNavigation()
        navigation.filter = filter
        let selection: Set<String> = [first, second]
        let coordinator = AppFilesOutlineCoordinator(selection: .constant(selection))
        let scroll = AppFilesOutline.makeScrollView(coordinator: coordinator)
        defer { AppFilesOutline.dismantleNSView(scroll, coordinator: coordinator) }
        let table = try XCTUnwrap(coordinator.table)
        func visiblePaths() -> Set<String> {
            Set((0..<table.numberOfRows).compactMap { (table.item(atRow: $0) as? AppFileNode)?.path })
        }
        func link() -> String? {
            navigation.selectionLink(hiddenCount: navigation.filter.hiddenSelectionCount(in: inventory, selection: selection))
        }

        coordinator.update(inventory, filter: navigation.filter)
        XCTAssertEqual(visiblePaths(), [second])
        XCTAssertEqual(link(), "Show 1 hidden")
        navigation.toggleSelectionView()
        coordinator.update(inventory, filter: navigation.filter)
        XCTAssertEqual(visiblePaths(), selection)
        XCTAssertEqual(coordinator.selection.wrappedValue, selection)
        XCTAssertEqual(link(), "Back to filter")
        navigation.toggleSelectionView()
        coordinator.update(inventory, filter: navigation.filter)
        XCTAssertEqual(navigation.filter, filter)
        XCTAssertEqual(visiblePaths(), [second])
        XCTAssertEqual(coordinator.selection.wrappedValue, selection)

        navigation.toggleSelectionView()
        navigation.filter.query = "Other search"
        XCTAssertNil(navigation.selectionLink(hiddenCount: 0), "Manual edits replace the previous navigation state")
    }

    func testFilteredCategoryToggleTouchesOnlyItsVisibleEligibleFiles() throws {
        let inventory = inventory()
        var selection: Set<String> = [first]
        let coordinator = AppFilesOutlineCoordinator(selection: Binding(get: { selection }, set: { selection = $0 }))
        let scroll = AppFilesOutline.makeScrollView(coordinator: coordinator)
        defer { AppFilesOutline.dismantleNSView(scroll, coordinator: coordinator) }
        let table = try XCTUnwrap(coordinator.table)
        let filter = AppFileFilter(query: "ByHost")
        coordinator.update(inventory, filter: filter)
        let group = try XCTUnwrap(table.item(atRow: 0) as? AppFileNode)
        XCTAssertEqual(group.detail, "1 of 3 locations")
        XCTAssertEqual(group.removablePaths, [second])
        XCTAssertEqual(group.bytes, 20)
        XCTAssertTrue(table.isItemExpanded(group))
        coordinator.toggle(group)
        XCTAssertEqual(selection, [first, second], "A visible group cannot deselect the hidden first file")
        coordinator.update(inventory, filter: filter)
        XCTAssertTrue(table.item(atRow: 0) as? AppFileNode === group, "Plain checkbox updates must not recreate the filtered outline")
        coordinator.toggle(group)
        XCTAssertEqual(selection, [first])
        coordinator.update(inventory, filter: .init(scope: .kept))
        let kept = try XCTUnwrap(table.item(atRow: 0) as? AppFileNode)
        XCTAssertTrue(kept.removablePaths.isEmpty)
        coordinator.toggle(kept)
        XCTAssertEqual(selection, [first])
        coordinator.toggle(group)
        XCTAssertEqual(selection, [first], "A retired category from another filter cannot act")
    }

    func testGroupCheckboxAndMenuKeepDeliberateChoicesSeparateAcrossFilters() throws {
        let ordinary = "/Users/sample/Library/Containers/com.example.Studio"
        let deliberate = "/Users/sample/Library/Containers/12345678-ABCD-1234-ABCD-1234567890AB"
        let browser = "/Users/sample/Library/Application Support/Google/Chrome/NativeMessagingHosts/studio.json"
        let inventory = AppFileInventory(report: .init(application: app, locations: [
            .init(path: app.path, role: "application", state: "measured", bytes: 100, alloc: 100),
            .init(path: ordinary, relation: "identifier", role: "data", state: "measured", bytes: 10, alloc: 10),
            .init(path: deliberate, relation: "container-metadata", role: "data", state: "measured", bytes: 20, alloc: 20),
            .init(path: browser, relation: "native-host", role: "data", state: "measured", bytes: 30, alloc: 30)
        ], complete: true))
        var selection: Set<String> = [app.path]
        let coordinator = AppFilesOutlineCoordinator(selection: Binding(get: { selection }, set: { selection = $0 }))
        let scroll = AppFilesOutline.makeScrollView(coordinator: coordinator)
        defer { AppFilesOutline.dismantleNSView(scroll, coordinator: coordinator) }
        let table = try XCTUnwrap(coordinator.table)
        coordinator.update(inventory)
        let containers = try XCTUnwrap(inventory.roots.first { $0.title == "Containers" })
        coordinator.toggle(containers)
        XCTAssertEqual(selection, [app.path, ordinary], "Checking the group must leave the metadata-matched container for an individual choice")

        let metadataFile = try XCTUnwrap(containers.children.first { $0.path == deliberate })
        coordinator.toggle(metadataFile)
        XCTAssertEqual(selection, [app.path, ordinary, deliberate])
        let keep = try XCTUnwrap(coordinator.menu(row: table.row(forItem: containers)))
        keep.performActionForItem(at: keep.items.count - 1)
        XCTAssertEqual(selection, [app.path, deliberate], "Keeping the routine group must preserve the explicit metadata-file choice")

        coordinator.update(inventory, filter: .init(query: "12345678"))
        let filtered = try XCTUnwrap(table.item(atRow: 0) as? AppFileNode)
        coordinator.toggle(filtered)
        XCTAssertEqual(selection, [app.path, deliberate], "Filtering to one special filename cannot change its bulk scope")
        XCTAssertNil(coordinator.menu(row: 0))
        coordinator.update(inventory, filter: .init(query: "Browser connections"))
        let browserGroup = try XCTUnwrap(table.item(atRow: 0) as? AppFileNode)
        coordinator.toggle(browserGroup)
        XCTAssertEqual(selection, [app.path, deliberate])
        XCTAssertNil(coordinator.menu(row: 0))

        let browserFile = try XCTUnwrap(browserGroup.children.first)
        coordinator.toggle(browserFile)
        XCTAssertEqual(selection, [app.path, deliberate, browser])
        coordinator.update(inventory, filter: .init(scope: .selected))
        let checkedBrowser = try XCTUnwrap((0..<table.numberOfRows).compactMap { table.item(atRow: $0) as? AppFileNode }
            .first { $0.title == "Browser connections" })
        coordinator.toggle(checkedBrowser)
        XCTAssertEqual(selection, [app.path, deliberate], "The checked view can clear deliberate choices visible in a group")
        coordinator.toggle(checkedBrowser)
        XCTAssertEqual(selection, [app.path, deliberate], "A second action on the old checked view must not re-add a file")
    }

    func testSelectedViewRemovesDeselectedRowsWithoutSelectingTheirReplacement() throws {
        let inventory = inventory()
        var selection: Set<String> = [first, second]
        let coordinator = AppFilesOutlineCoordinator(selection: Binding(get: { selection }, set: { selection = $0 }))
        let scroll = AppFilesOutline.makeScrollView(coordinator: coordinator)
        defer { AppFilesOutline.dismantleNSView(scroll, coordinator: coordinator) }
        let table = try XCTUnwrap(coordinator.table)
        let filter = AppFileFilter(scope: .selected)
        coordinator.update(inventory, filter: filter)
        let file = try XCTUnwrap((0..<table.numberOfRows).compactMap { table.item(atRow: $0) as? AppFileNode }.first { $0.path == first })
        table.selectRowIndexes(IndexSet(integer: table.row(forItem: file)), byExtendingSelection: false)
        coordinator.toggleCurrent()
        coordinator.update(inventory, filter: filter)
        XCTAssertEqual(selection, [second])
        XCTAssertEqual(table.selectedRow, -1)
        coordinator.toggleCurrent(); coordinator.toggle(file)
        XCTAssertEqual(selection, [second])
        coordinator.update(inventory)
        XCTAssertEqual(AppFileFilter().visiblePaths(in: inventory, selection: selection).count, 4)
    }

    func testSearchExpandsItsMatchesAndRestoresUnfilteredDisclosureChoices() throws {
        let inventory = inventory()
        let coordinator = AppFilesOutlineCoordinator(selection: .constant([]))
        let scroll = AppFilesOutline.makeScrollView(coordinator: coordinator)
        defer { AppFilesOutline.dismantleNSView(scroll, coordinator: coordinator) }
        let table = try XCTUnwrap(coordinator.table)
        coordinator.update(inventory)
        let group = try XCTUnwrap(inventory.roots.first { !$0.children.isEmpty })
        table.collapseItem(group)
        coordinator.update(inventory, filter: .init(query: "Preferences"))
        XCTAssertTrue(table.isItemExpanded(group))
        coordinator.update(inventory)
        XCTAssertFalse(table.isItemExpanded(group))
    }

    func testFilteredOutlineRetainsReadOnlySelectionBoundaryAndReleasesAfterTeardown() throws {
        let inventory = inventory()
        var selection: Set<String> = []
        let coordinator = AppFilesOutlineCoordinator(selection: Binding(get: { selection }, set: { selection = $0 }))
        let scroll = AppFilesOutline.makeScrollView(coordinator: coordinator)
        coordinator.selectionEnabled = false
        coordinator.update(inventory, filter: .init(query: "ByHost"))
        let node = try XCTUnwrap(coordinator.table?.item(atRow: 1) as? AppFileNode)
        coordinator.toggle(node)
        XCTAssertTrue(selection.isEmpty)
        AppFilesOutline.dismantleNSView(scroll, coordinator: coordinator)
        coordinator.selectionEnabled = true
        coordinator.update(inventory, filter: .init(scope: .kept))
        coordinator.toggle(node)
        XCTAssertTrue(selection.isEmpty)
    }

    func testFileViewsKeepTheSameViewportAcrossSearchAndScopeAtBothWidths() throws {
        let inventory = inventory(), selection: Set<String> = [first, second]
        for width in [CGFloat(610), 781] {
            for (appearance, scheme) in [("light", ColorScheme.light), ("dark", .dark)] {
                var initialFrame: CGRect?
                for (name, filter) in [("all", AppFileFilter()), ("kept", .init(scope: .kept)), ("selected", .init(scope: .selected)), ("search", .init(query: "ByHost")), ("empty", .init(query: "no matching file"))] {
                    let view = VStack(spacing: 0) {
                        AppFileFilterBar(filter: .constant(filter), selection: selection, inventory: inventory, canSelect: true) { _ in }
                        AppFilesFilteredView(inventory: inventory, selection: .constant(selection), filter: filter, reveal: { _ in })
                    }.environment(\.colorScheme, scheme).background(EbbTheme.paper)
                    let (host, window) = AppLibraryFixture.mount(view, size: CGSize(width: width, height: 400))
                    window.appearance = NSAppearance(named: appearance == "dark" ? .darkAqua : .aqua)
                    defer { window.contentView = nil }
                    window.layoutIfNeeded(); host.layoutSubtreeIfNeeded()
                    let table = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? NSOutlineView }.first)
                    let scroll = try XCTUnwrap(table.enclosingScrollView)
                    let frame = scroll.convert(scroll.bounds, to: host)
                    if let initialFrame { XCTAssertEqual(frame, initialFrame) } else { initialFrame = frame }
                    XCTAssertEqual(scroll.bounds.width, width, accuracy: 1)
                    XCTAssertGreaterThanOrEqual(scroll.bounds.height, 348)
                    if name == "kept" && appearance == "light" && width == 610 {
                        let labels = ["All files", "Selected", "Protected", "Find files", "Choose files"]
                        let frames = try RenderedViewText.frames(in: host, labels: labels, retryMissing: true)
                        for label in labels { XCTAssertNotNil(frames[label], "Missing or clipped control: \(label)") }
                    }
                    if let directory = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] {
                        let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds)); host.cacheDisplay(in: host.bounds, to: bitmap)
                        try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: directory).appendingPathComponent("app-file-filter-\(name)-\(Int(width))-\(appearance).png"))
                    }
                }
            }
        }
    }
}

extension AppFileFilter {
    @MainActor
    func visiblePaths(in inventory: AppFileInventory, selection: Set<String>) -> Set<String> {
        let roots = inventory.files(matching: self, selection: selection).roots
        return Set(roots.flatMap { $0.children.isEmpty ? [$0] : $0.children }.compactMap(\.path))
    }
}
