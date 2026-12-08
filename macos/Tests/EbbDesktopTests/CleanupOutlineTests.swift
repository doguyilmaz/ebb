import AppKit
import EbbCore
import SwiftUI
import Testing
@testable import EbbDesktop

@MainActor
struct CleanupOutlineTests {
    @Test func protectedRowsStayInspectableAndSelectedModeShowsOnlyReviewBytes() throws {
        var selection: Set<String> = []
        let (mixed, kept) = CleanupWorkspaceFixture.protectedFindings()
        let owner = CleanupOutlineCoordinator(selection: Binding(get: { selection }, set: { selection = $0 }), expanded: .constant(["app-cache"]))
        let scroll = CleanupOutline.makeScrollView(coordinator: owner)
        defer { CleanupOutline.dismantleNSView(scroll, coordinator: owner) }
        let table = try #require(owner.table)
        owner.update(CleanupGroup.grouped([mixed, kept]), highlightedKey: "finding:kept")
        let node = try #require(table.item(atRow: table.selectedRow) as? CleanupOutlineNode)
        #expect(node.title == kept.title && node.eligibleIDs.isEmpty)
        let nameColumn = try #require(table.tableColumns.first)
        let cell = try #require(owner.outlineView(table, viewFor: nameColumn, item: node) as? CleanupNameCell)
        #expect(cell.check.isHidden && !cell.symbol.isHidden)
        #expect(cell.detail.stringValue == "Kept in place")
        owner.toggle(node.key)
        #expect(selection.isEmpty)
        owner.toggle("category:app-cache")
        #expect(selection == [mixed.id])
        owner.update(CleanupGroup.grouped([mixed]), highlightedKey: "finding:mixed", scope: .init(selectedIDs: selection))
        let selected = try #require(table.item(atRow: 0) as? CleanupOutlineNode)
        let sizeColumn = try #require(table.tableColumns.last)
        let size = try #require(owner.outlineView(table, viewFor: sizeColumn, item: selected) as? NativeFileValueCell)
        #expect(size.value.stringValue == DiskFormat.bytes(mixed.targets[1].bytes))
        #expect(selected.subtitle(checked: true).text == "Trash · 1 kept")
    }

    @Test func categorySummaryStaysConciseWhileTheItemRetainsItsFullTitle() throws {
        let finding = try #require(CleanupWorkspaceFixture.findings(long: true).first)
        let category = CleanupOutlineNode(group: CleanupGroup(category: finding.category, findings: [finding]))
        #expect(category.subtitle().text == "Trash · 1 suggestion")
        #expect(category.loadChildren().first?.title == finding.title)
        #expect(category.loadChildren().first?.subtitle().text == "Trash · App-generated")
        let ignored = try #require(CleanupWorkspaceFixture.findings().first { $0.ignored })
        #expect(CleanupOutlineNode(group: CleanupGroup(category: ignored.category, findings: [ignored])).subtitle().text == "Ignored · 1 suggestion")
        let manual = try #require(CleanupWorkspaceFixture.findings().first { $0.id == "system" })
        #expect(CleanupOutlineNode(group: CleanupGroup(category: manual.category, findings: [manual])).subtitle().text == "Guidance only · 1 suggestion")
        let system = FindingView(id: "system-delete", ruleId: "system", title: "System cache", category: manual.category,
            safety: "system", bytes: 4096, alloc: 4096, why: "Managed by macOS", impact: "Use system controls", actions: [.init(kind: "delete")])
        let managed = CleanupOutlineNode(group: CleanupGroup(category: manual.category, findings: [manual, system]))
        #expect(managed.eligibleIDs.isEmpty)
        #expect(managed.subtitle().text == "2 suggestions · 0 removable")
        #expect(managed.loadChildren().allSatisfy { $0.subtitle().text == "Guidance only" && !$0.subtitle().warns })
    }

    @Test func permanentCaptionKeepsItsFullWidthAndBaselineAsSafetyContextMoves() {
        let cell = CleanupNameCell(frame: CGRect(x: 0, y: 0, width: 208, height: 60))
        cell.symbol.isHidden = true
        cell.name.stringValue = "Archive Studio — Müşteri arşivi 東京 — Staging outputs"
        cell.updateSubtitle(.init(action: "Delete permanently", context: "App-generated", warns: true))
        cell.layoutSubtreeIfNeeded()
        let narrow = cell.detail.frame
        #expect(cell.detail.textColor == EbbTheme.nativeWarning)
        #expect(narrow.width >= cell.detail.singleLineWidth())
        #expect(cell.context.frame.width >= cell.context.singleLineWidth())
        #expect(cell.context.frame.maxY <= narrow.minY)
        #expect(cell.bounds.contains(cell.context.frame))

        cell.setFrameSize(CGSize(width: 338, height: 60))
        cell.layoutSubtreeIfNeeded()
        #expect(cell.detail.frame == narrow)
        #expect(cell.context.frame.minX > narrow.maxX)
        #expect(cell.context.frame.intersects(CGRect(x: cell.context.frame.minX, y: narrow.minY,
                                                   width: cell.context.frame.width, height: narrow.height)))
        cell.updateSubtitle(.init(action: "Kept in place"))
        cell.layoutSubtreeIfNeeded()
        #expect(cell.context.isHidden && cell.context.stringValue.isEmpty)
        #expect(cell.detail.textColor == .secondaryLabelColor)
    }

    @Test func movingBetweenFlatActionAndCheckedRowsRefreshesTheReviewableSize() throws {
        let (finding, _) = CleanupWorkspaceFixture.protectedFindings()
        let owner = CleanupOutlineCoordinator(selection: .constant([finding.id]), expanded: .constant([]))
        let scroll = CleanupOutline.makeScrollView(coordinator: owner)
        defer { CleanupOutline.dismantleNSView(scroll, coordinator: owner) }
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 420, height: 240),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = scroll
        defer { window.contentView = nil }
        let table = try #require(owner.table)
        let groups = CleanupGroup.grouped([finding])
        owner.update(groups, highlightedKey: "finding:" + finding.id, scope: .init(outcome: .trash))
        window.layoutIfNeeded()
        scroll.layoutSubtreeIfNeeded()
        let before = try #require(table.view(atColumn: 1, row: 0, makeIfNecessary: true) as? NativeFileValueCell)
        #expect(before.value.stringValue == DiskFormat.bytes(finding.bytes))

        owner.update(groups, highlightedKey: "finding:" + finding.id, scope: .init(selectedIDs: [finding.id]))
        scroll.layoutSubtreeIfNeeded()
        let after = try #require(table.view(atColumn: 1, row: 0, makeIfNecessary: true) as? NativeFileValueCell)
        #expect(after.value.stringValue == DiskFormat.bytes(finding.reviewBytes))
        #expect(table.numberOfRows == 1 && table.selectedRow == 0)

        owner.update(groups, highlightedKey: "finding:" + finding.id, scope: .init(outcome: .trash))
        scroll.layoutSubtreeIfNeeded()
        let restored = try #require(table.view(atColumn: 1, row: 0, makeIfNecessary: true) as? NativeFileValueCell)
        #expect(restored.value.stringValue == DiskFormat.bytes(finding.bytes))
        #expect(table.numberOfRows == 1 && table.selectedRow == 0)
    }

    @Test func inspectionAndCheckboxSelectionAreIndependentAndCategoryChecksSkipKeptItems() throws {
        var selection: Set<String> = ["unrelated"]
        var expanded: Set<String> = ["app-cache"]
        let state = FindingsState()
        state.inspect("finding:cache-previews")
        state.inspectorPage = .details
        var inspectionCallbacks = 0
        let owner = CleanupOutlineCoordinator(selection: Binding(get: { selection }, set: { selection = $0 }), expanded: Binding(get: { expanded }, set: { expanded = $0 }))
        let scroll = CleanupOutline.makeScrollView(coordinator: owner)
        defer { CleanupOutline.dismantleNSView(scroll, coordinator: owner) }
        let table = try #require(owner.table)
        let groups = CleanupGroup.grouped(CleanupWorkspaceFixture.findings())
        owner.inspect = { key in
            inspectionCallbacks += 1
            state.inspect(key)
        }
        owner.update(groups, highlightedKey: "finding:cache-previews")
        #expect(selection == ["unrelated"])
        #expect(inspectionCallbacks == 0, "Updating the native highlight must not write it back to the workspace")
        #expect(state.inspectedKey == "finding:cache-previews")
        #expect(state.inspectorPage == .details)
        let category = try #require((0..<table.numberOfRows).compactMap { table.item(atRow: $0) as? CleanupOutlineNode }.first { $0.key == "category:app-cache" })
        owner.toggle(category.key)
        #expect(selection == ["unrelated", "cache-previews", "cache-downloads"])
        owner.toggle("finding:cache-previews")
        #expect(selection == ["unrelated", "cache-downloads"])
        #expect(category.eligibleIDs.isDisjoint(with: ["cache-ignored", "personal", "legacy-personal", "system"]))
        table.selectRowIndexes(IndexSet(integer: table.row(forItem: category)), byExtendingSelection: false)
        #expect(state.inspectedKey == category.key)
        #expect(state.inspectorPage == .overview)
        #expect(selection == ["unrelated", "cache-downloads"])
    }

    @Test func collapsingTheInspectedChildMovesInspectionToItsCategory() throws {
        var expanded: Set<String> = ["app-cache"]
        var inspected = "finding:cache-previews"
        let owner = CleanupOutlineCoordinator(selection: .constant([]), expanded: Binding(get: { expanded }, set: { expanded = $0 }))
        let scroll = CleanupOutline.makeScrollView(coordinator: owner)
        defer { CleanupOutline.dismantleNSView(scroll, coordinator: owner) }
        let table = try #require(owner.table)
        owner.inspect = { inspected = $0 }
        owner.update(CleanupGroup.grouped(CleanupWorkspaceFixture.findings()), highlightedKey: inspected)
        let root = try #require((0..<table.numberOfRows).compactMap { table.item(atRow: $0) as? CleanupOutlineNode }.first { $0.key == "category:app-cache" })
        table.collapseItem(root)
        #expect(!expanded.contains("app-cache"))
        #expect(inspected == "category:app-cache")
        #expect((table.item(atRow: table.selectedRow) as? CleanupOutlineNode)?.key == inspected)
    }

    @Test func nativeMenuKeepsTheActionNamedWhenItOpened() throws {
        var selection: Set<String> = ["unrelated"]
        let owner = CleanupOutlineCoordinator(selection: Binding(get: { selection }, set: { selection = $0 }), expanded: .constant([]))
        let scroll = CleanupOutline.makeScrollView(coordinator: owner)
        defer { CleanupOutline.dismantleNSView(scroll, coordinator: owner) }
        let finding = try #require(CleanupWorkspaceFixture.findings().first)
        owner.update(CleanupGroup.grouped([finding]), highlightedKey: nil)
        let include = try #require(owner.menu(row: 0))
        #expect(include.items.first?.title == "Add to selection")
        selection.insert(finding.id)
        include.performActionForItem(at: 0)
        #expect(selection == ["unrelated", finding.id])
        selection.insert(finding.id)
        let keep = try #require(owner.menu(row: 0))
        #expect(keep.items.first?.title == "Keep these items")
        selection.remove(finding.id)
        keep.performActionForItem(at: 0)
        #expect(selection == ["unrelated"])
    }

    @Test func nativeMenuRetiresWhenTheCategoryContainsDifferentFindings() throws {
        var selection: Set<String> = ["unrelated"]
        let owner = CleanupOutlineCoordinator(selection: Binding(get: { selection }, set: { selection = $0 }), expanded: .constant([]))
        let scroll = CleanupOutline.makeScrollView(coordinator: owner)
        defer { CleanupOutline.dismantleNSView(scroll, coordinator: owner) }
        let findings = CleanupWorkspaceFixture.findings()
        let previews = try #require(findings.first { $0.id == "cache-previews" })
        let downloads = try #require(findings.first { $0.id == "cache-downloads" })
        owner.update(CleanupGroup.grouped([previews]), highlightedKey: nil)
        let stale = try #require(owner.menu(row: 0))
        owner.update(CleanupGroup.grouped([downloads]), highlightedKey: nil)
        stale.performActionForItem(at: 0)
        #expect(selection == ["unrelated"])
        selection = ["unrelated"]
        let current = try #require(owner.menu(row: 0))
        current.performActionForItem(at: 0)
        #expect(selection == ["unrelated", downloads.id])
    }

    @Test func nativeMenuRetiresForAnotherScanOrFilterEvenWithTheSameRows() throws {
        var selection: Set<String> = []
        var interactive = true
        let owner = CleanupOutlineCoordinator(selection: Binding(get: { selection }, set: { selection = $0 }), expanded: .constant([]))
        let scroll = CleanupOutline.makeScrollView(coordinator: owner)
        defer { CleanupOutline.dismantleNSView(scroll, coordinator: owner) }
        let finding = try #require(CleanupWorkspaceFixture.findings().first)
        let groups = CleanupGroup.grouped([finding])
        owner.canChangeSelection = { interactive }
        owner.update(groups, highlightedKey: nil, scope: .init(revision: 4))
        let first = try #require(owner.menu(row: 0))
        owner.update(groups, highlightedKey: nil, scope: .init(revision: 5))
        first.performActionForItem(at: 0)
        let second = try #require(owner.menu(row: 0))
        owner.update(groups, highlightedKey: nil, scope: .init(revision: 5, filter: "Studio"))
        second.performActionForItem(at: 0)
        let third = try #require(owner.menu(row: 0))
        interactive = false
        owner.update(groups, highlightedKey: nil, scope: .init(revision: 5, filter: "Studio"))
        #expect(owner.menu(row: 0) == nil)
        third.performActionForItem(at: 0)
        interactive = true
        owner.update(groups, highlightedKey: nil, scope: .init(revision: 5, filter: "Studio"))
        third.performActionForItem(at: 0)
        #expect(selection.isEmpty)
        let current = try #require(owner.menu(row: 0))
        current.performActionForItem(at: 0)
        #expect(selection == [finding.id])
    }

    @Test func collapsedCategoryCanReviewItsEligibleItemsBeforeExpanding() throws {
        let findings = (0..<10000).map { index in
            FindingView(id: String(index), ruleId: "cache", title: "Preview \(index)", category: "app-cache",
                safety: "regenerable", bytes: UInt64(index), alloc: UInt64(index), why: "", impact: "",
                actions: [.init(kind: "trash")], ignored: index.isMultiple(of: 10))
        }
        let groups = CleanupGroup.grouped(findings)
        var selection: Set<String> = ["outside"]
        let owner = CleanupOutlineCoordinator(selection: .init(get: { selection }, set: { selection = $0 }), expanded: .constant([]))
        let scroll = CleanupOutline.makeScrollView(coordinator: owner)
        defer { CleanupOutline.dismantleNSView(scroll, coordinator: owner) }
        let table = try #require(owner.table)
        let start = ProcessInfo.processInfo.systemUptime
        owner.update(groups, highlightedKey: nil)
        let elapsed = (ProcessInfo.processInfo.systemUptime - start) * 1000
        let root = try #require(table.item(atRow: 0) as? CleanupOutlineNode)
        #expect(table.numberOfRows == 1)
        #expect(root.children == nil)
        owner.toggle(root.key)
        #expect(root.children == nil)
        #expect(selection.count == 9001 && selection.contains("outside") && !selection.contains("0"))
        table.expandItem(root)
        #expect(table.numberOfRows == 10001)
        let last = try #require(table.item(atRow: 10000) as? CleanupOutlineNode)
        #expect(last.key == "finding:9999")
        owner.toggle(last.key)
        #expect(selection.count == 9000 && !selection.contains("9999"))
        print("CLEANUP_COLLAPSED_ENTRY findings=10000 ms=\(elapsed)")
    }

    @Test func tenThousandItemsStayVirtualAndMetadataRefreshKeepsScrollAndHighlight() throws {
        let findings = (0..<10000).map { FindingView(id: "cache-\($0)", ruleId: "cache", title: "Preview \($0)", category: "app-cache", safety: "regenerable", bytes: UInt64($0), alloc: UInt64($0), why: "Generated preview", impact: "Rebuilt by its app", actions: [.init(kind: "trash")]) }
        let owner = CleanupOutlineCoordinator(selection: .constant([]), expanded: .constant(["app-cache"]))
        let scroll = CleanupOutline.makeScrollView(coordinator: owner)
        defer { CleanupOutline.dismantleNSView(scroll, coordinator: owner) }
        scroll.frame = NSRect(x: 0, y: 0, width: 420, height: 440)
        let window = NSWindow(contentRect: scroll.bounds, styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = scroll
        defer { window.contentView = nil }
        let table = try #require(owner.table)
        let start = ProcessInfo.processInfo.systemUptime
        owner.update(CleanupGroup.grouped(findings), highlightedKey: "finding:cache-9999")
        window.layoutIfNeeded(); scroll.layoutSubtreeIfNeeded(); table.layoutSubtreeIfNeeded()
        #expect(table.numberOfRows == 10001)
        #expect(cells(in: table).count < 100, "AppKit must not mount one view per cleanup item")
        scroll.contentView.scroll(to: NSPoint(x: 0, y: 1200)); scroll.reflectScrolledClipView(scroll.contentView)
        let origin = scroll.contentView.bounds.minY
        #expect(origin > 500)
        let changed = findings + [FindingView(id: "extra", ruleId: "cache", title: "Extra", category: "app-cache", safety: "regenerable", bytes: 1, alloc: 1, why: "Preview", impact: "Rebuilt", actions: [.init(kind: "trash")])]
        owner.update(CleanupGroup.grouped(changed), highlightedKey: "finding:cache-9999")
        scroll.layoutSubtreeIfNeeded(); table.layoutSubtreeIfNeeded()
        #expect(abs(scroll.contentView.bounds.minY - origin) < 0.5)
        #expect((table.item(atRow: table.selectedRow) as? CleanupOutlineNode)?.key == "finding:cache-9999")
        print("CLEANUP_OUTLINE_SCALE items=10000 rows=\(table.numberOfRows) mountedNameCells=\(cells(in: table).count) loadAndRefreshMs=\((ProcessInfo.processInfo.systemUptime-start)*1000)")
        let selected = [findings[2], findings[9999]]
        owner.update(CleanupGroup.grouped(selected), highlightedKey: "finding:cache-9999",
            scope: .init(selectedIDs: Set(selected.map(\.id))))
        scroll.layoutSubtreeIfNeeded(); table.layoutSubtreeIfNeeded()
        #expect(table.numberOfRows == 2)
        #expect((0..<table.numberOfRows).compactMap { (table.item(atRow: $0) as? CleanupOutlineNode)?.key } == ["finding:cache-2", "finding:cache-9999"])
        #expect(scroll.contentView.bounds.minY < 20)
        owner.update(CleanupGroup.grouped(changed), highlightedKey: "finding:cache-9999")
        scroll.layoutSubtreeIfNeeded(); table.layoutSubtreeIfNeeded()
        #expect(abs(scroll.contentView.bounds.minY - origin) < 0.5)
        #expect(table.numberOfRows == 10002)

        owner.update(CleanupGroup.grouped(selected), highlightedKey: nil, scope: .init(outcome: .trash))
        scroll.layoutSubtreeIfNeeded(); table.layoutSubtreeIfNeeded()
        #expect(table.numberOfRows == selected.count)
        #expect((table.item(atRow: 0) as? CleanupOutlineNode)?.key == "finding:cache-2")
        #expect(scroll.contentView.bounds.minY < 20)
        owner.update(CleanupGroup.grouped(selected), highlightedKey: nil, scope: .init(selectedIDs: Set(selected.map(\.id))))
        owner.update(CleanupGroup.grouped(selected), highlightedKey: nil, scope: .init(outcome: .trash))
        owner.update(CleanupGroup.grouped(changed), highlightedKey: nil)
        scroll.layoutSubtreeIfNeeded(); table.layoutSubtreeIfNeeded()
        #expect(abs(scroll.contentView.bounds.minY - origin) < 0.5)
        #expect(table.numberOfRows == 10002)
    }

    @Test func teardownDisconnectsRetainedControlsAndReleasesBindingOwners() {
        weak var releasedStore: EbbStore?
        weak var releasedState: FindingsState?
        var retainedOwner: CleanupOutlineCoordinator?
        var retainedScroll: NSScrollView?
        autoreleasepool {
            let store = CleanupWorkspaceFixture.store()
            let state = store.findingsState
            releasedStore = store; releasedState = state
            let owner = CleanupOutlineCoordinator(selection: Binding(get: { store.selectedFindings }, set: { store.selectedFindings = $0 }), expanded: Binding(get: { state.expandedGroups }, set: { state.expandedGroups = $0 }))
            owner.inspect = state.inspect; owner.showLocations = { state.inspectorPage = .locations }
            let scroll = CleanupOutline.makeScrollView(coordinator: owner)
            owner.update(CleanupGroup.grouped(store.findings), highlightedKey: "category:app-cache")
            let table = owner.table
            retainedOwner = owner; retainedScroll = scroll
            CleanupOutline.dismantleNSView(scroll, coordinator: owner)
            owner.update(CleanupGroup.grouped(store.findings), highlightedKey: "category:app-cache")
            owner.toggle("category:app-cache")
            #expect(table?.dataSource == nil && table?.delegate == nil)
            #expect(table?.toggleCurrent == nil && table?.contextMenuProvider == nil)
            #expect(table?.target == nil && table?.doubleAction == nil)
        }
        #expect(retainedOwner != nil && retainedScroll != nil)
        #expect(releasedStore == nil && releasedState == nil)
    }

    private func cells(in view: NSView) -> [CleanupNameCell] { (view as? CleanupNameCell).map { [$0] } ?? view.subviews.flatMap { cells(in: $0) } }
}
