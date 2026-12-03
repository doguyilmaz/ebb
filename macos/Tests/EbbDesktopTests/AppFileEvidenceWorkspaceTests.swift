import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop
@testable import EbbRuntime

@MainActor
final class AppFileEvidenceWorkspaceTests: XCTestCase {
    func testRefreshRequiresMatchingApplicationExactPathAndFileObservation() throws {
        let app = ApplicationMetadata(name: "Harbor", bundleId: "org.fixture.Harbor", path: "/Owned/Harbor.app")
        let replacementApp = ApplicationMetadata(name: "Harbor", bundleId: "org.fixture.Other", path: app.path)
        let path = "/Owned/Library/Caches/Arşiv"
        func location(_ path: String, revision: String?) -> ApplicationInspectionLocation {
            .init(path: path, relation: "identifier", role: "data", state: "measured", bytes: 42, alloc: 42,
                  observationRevision: revision)
        }
        func check(_ app: ApplicationMetadata, _ locations: [ApplicationInspectionLocation]) throws -> AppFileEvidenceCheck {
            let result = try XCTUnwrap(AppInspectionReady(.init(id: UUID().uuidString, path: app.path, state: "ready",
                created: "", expires: "2100-01-01T00:00:00Z", report: .init(application: app, locations: locations, complete: true))))
            return .init(result: result, isCurrent: true, isChecking: false, refresh: nil, stop: nil)
        }
        let earlierLocation = location(path, revision: "1")
        let earlier = try check(app, [earlierLocation])
        let refreshed = try check(app, [earlierLocation])
        let newFile = try XCTUnwrap(refreshed.file(matching: earlierLocation, application: app))
        XCTAssertIdentical(newFile, refreshed.result.inventory.file(at: path))
        XCTAssertNotIdentical(newFile, earlier.result.inventory.file(at: path))
        XCTAssertNil(try check(app, [location(path, revision: "2")]).file(matching: earlierLocation, application: app))
        XCTAssertNil(try check(replacementApp, [earlierLocation]).file(matching: earlierLocation, application: app))
        XCTAssertNil(try check(app, []).file(matching: earlierLocation, application: app))
        let unknown = location(path, revision: nil)
        XCTAssertNil(try check(app, [unknown]).file(matching: unknown, application: app))
        let differentlyEncoded = location(path.decomposedStringWithCanonicalMapping, revision: "1")
        XCTAssertEqual(differentlyEncoded.path, path)
        XCTAssertNil(try check(app, [differentlyEncoded]).file(matching: earlierLocation, application: app))
    }

    func testDraftChangeRequiresAnExactRemovableLeafFromTheCurrentInventory() throws {
        let app = ApplicationMetadata(name: "Harbor", bundleId: "org.fixture.Harbor", path: "/Owned/Harbor.app")
        let path = "/Owned/Library/Preferences/org.fixture.Harbor.plist"
        let protectedPath = "/Owned/Library/Preferences/org.fixture.Harbor.shared.plist"
        let report = ApplicationInspectionReport(application: app, locations: [
            .init(path: path, relation: "identifier", role: "data", state: "measured", bytes: 42, alloc: 42),
            .init(path: protectedPath, relation: "identifier", role: "data", state: "kept", reason: "Shared with another app")
        ], complete: true)
        let inventory = AppFileInventory(report: report)
        let group = try XCTUnwrap(inventory.roots.first)
        let file = try XCTUnwrap(group.children.first { $0.path == path })
        let kept = try XCTUnwrap(group.children.first { $0.path == protectedPath })
        let other: Set<String> = [app.path]
        XCTAssertEqual(inventory.changingSelection(other, file: file, included: true), other.union([path]))
        XCTAssertEqual(inventory.changingSelection(other.union([path]), file: file, included: false), other)
        XCTAssertNil(inventory.changingSelection(other, file: file, included: false))
        XCTAssertNil(inventory.changingSelection(other, file: kept, included: true))
        XCTAssertNil(inventory.changingSelection(other, file: group, included: true))
        XCTAssertNil(AppFileInventory(report: report).changingSelection(other, file: file, included: true))
    }

    func testRetiringTheEvidenceRestoresTheSameOutlineAndDraft() throws {
        try verifyEvidence(in: .light, appearance: .aqua, name: "light")
        try verifyEvidence(in: .dark, appearance: .darkAqua, name: "dark")
    }

    private func verifyEvidence(in scheme: ColorScheme, appearance: NSAppearance.Name, name: String) throws {
        let app = ApplicationMetadata(name: "Harbor Studio", bundleId: "org.fixture.Harbor", path: "/Owned/Applications/Harbor Studio.app")
        let path = "/Owned/Library/Containers/12345678-ABCD-1234-ABCD-123456789ABC"
        let metadata = ApplicationContainerMetadata(identifier: "org.fixture." + String(repeating: "HarborArchive.", count: 12) + "Studio",
                                                    metadataPath: path + "/.com.apple.containermanagerd.metadata.plist")
        let rows = [ApplicationInspectionLocation(path: app.path, role: "application", state: "measured", bytes: 100, alloc: 100),
                    ApplicationInspectionLocation(path: path, relation: "container-metadata", role: "data", state: "measured",
                                                  bytes: 30, alloc: 30, containerMetadata: metadata)] +
            (0..<30).map { index in
                ApplicationInspectionLocation(path: "/Owned/Library/Application Support/Harbor/file-\(index)", relation: "identifier",
                                              role: "data", state: "measured", bytes: 8, alloc: 8)
            }
        let report = ApplicationInspectionReport(application: app, locations: rows, complete: true)
        let ready = try XCTUnwrap(AppInspectionReady(.init(id: "file-evidence", path: app.path, state: "ready",
            created: "", expires: "2100-01-01T00:00:00Z", report: report)))
        let initial = ready.inventory
        let checked: Set<String> = [app.path, path]
        var selection = checked
        let binding = Binding(get: { selection }, set: { selection = $0 })
        let size = CGSize(width: 610, height: 540)
        func workspace(_ inventory: AppFileInventory, isCurrent: Bool = true) -> AnyView {
            AnyView(AppFileEvidenceWorkspace(inventory: inventory, isCurrent: isCurrent,
                draft: .init(selected: selection, change: { node, included in
                    if let next = inventory.changingSelection(selection, file: node, included: included) { selection = next }
                }), check: .init(result: ready, isCurrent: isCurrent, isChecking: false,
                    refresh: { XCTFail("Rendering must not refresh a file"); return false }, stop: nil)) { covered, inspect, _ in
                AppFilesOutline(inventory: inventory, selection: binding, reveal: { _ in }, covered: covered, inspect: inspect)
            }.environment(\.colorScheme, scheme).frame(width: size.width, height: size.height))
        }
        let host = NSHostingView(rootView: workspace(initial))
        let window = NSWindow(contentRect: CGRect(origin: .zero, size: size), styleMask: [.borderless], backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: appearance)
        window.contentView = host
        defer { window.contentView = nil }
        host.layoutSubtreeIfNeeded()
        let outline = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? AppFilesOutlineView }.first)
        let coordinator = try XCTUnwrap(outline.dataSource as? AppFilesOutlineCoordinator)
        let scroll = try XCTUnwrap(outline.enclosingScrollView)
        let row = try XCTUnwrap((0..<outline.numberOfRows).first { (outline.item(atRow: $0) as? AppFileNode)?.path == path })
        outline.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
        outline.scrollRowToVisible(row)
        let position = scroll.contentView.bounds.minY
        let frame = scroll.convert(scroll.bounds, to: host)
        XCTAssertGreaterThan(position, 0)

        coordinator.inspectCurrent()
        host.layoutSubtreeIfNeeded()
        XCTAssertTrue(scroll.isHidden)
        XCTAssertFalse(coordinator.selectionEnabled)
        let labels = ["App files", "File details", "Copy location", "Result received", "Check again", "Container identity match", "Selected for review", "Remove from selection",
                      "If removed", "documents and settings", "Recorded identifier", "Identity metadata"]
        let painted = try RenderedViewText.frames(in: host, labels: labels)
        for label in labels { XCTAssertTrue(host.bounds.contains(try XCTUnwrap(painted[label], label))) }
        try capture(host, name: "selected-" + name)
        let effect = try XCTUnwrap(painted["documents and settings"])
        let relationship = try XCTUnwrap(painted["Container identity match"])
        if host.isFlipped { XCTAssertLessThan(effect.maxY, relationship.minY) }
        else { XCTAssertGreaterThan(effect.minY, relationship.maxY) }
        coordinator.toggleCurrent()
        XCTAssertEqual(selection, checked)

        let node = try XCTUnwrap(outline.item(atRow: row) as? AppFileNode)
        selection = try XCTUnwrap(initial.changingSelection(selection, file: node, included: false))
        XCTAssertEqual(selection, [app.path])
        host.rootView = workspace(initial)
        host.layoutSubtreeIfNeeded()
        let unchecked = try RenderedViewText.frames(in: host, labels: ["Not selected for review", "Include in review"])
        XCTAssertNotNil(unchecked["Not selected for review"])
        XCTAssertNotNil(unchecked["Include in review"])
        let viewport = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? NSScrollView }
            .first { !$0.isHiddenOrHasHiddenAncestor })
        let viewportFrame = viewport.convert(viewport.bounds, to: host)
        selection = try XCTUnwrap(initial.changingSelection(selection, file: node, included: true))

        host.rootView = workspace(initial, isCurrent: false)
        host.layoutSubtreeIfNeeded()
        XCTAssertTrue(scroll.isHidden, "The same earlier evidence can still be read while it is refreshed")
        let earlier = try RenderedViewText.frames(in: host, labels: ["Earlier result received", "Read-only results", "Remove from selection", "Include in review"])
        XCTAssertNotNil(earlier["Earlier result received"])
        XCTAssertNotNil(earlier["Read-only results"])
        XCTAssertNil(earlier["Remove from selection"])
        XCTAssertNil(earlier["Include in review"])
        XCTAssertEqual(viewport.convert(viewport.bounds, to: host), viewportFrame)
        try capture(host, name: "read-only-" + name)

        let replacement = AppFileInventory(report: report)
        XCTAssertNil(replacement.changingSelection(selection, file: node, included: false))
        host.rootView = workspace(replacement)
        host.layoutSubtreeIfNeeded()
        XCTAssertFalse(scroll.isHidden, "A replacement report must retire old evidence even at the same path")
        XCTAssertTrue(coordinator.selectionEnabled)
        XCTAssertTrue(AppLibraryFixture.views(host).contains { $0 === outline })
        XCTAssertEqual(scroll.convert(scroll.bounds, to: host), frame)
        XCTAssertEqual(scroll.contentView.bounds.minY, position, accuracy: 1)
        XCTAssertEqual((outline.item(atRow: outline.selectedRow) as? AppFileNode)?.path, path)
        XCTAssertEqual(selection, checked)
    }

    private func capture(_ host: NSView, name: String) throws {
        guard let directory = ProcessInfo.processInfo.environment["EBB_APP_EVIDENCE_RENDER_DIR"] else { return }
        let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: bitmap)
        let image = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
        try image.write(to: URL(fileURLWithPath: directory).appendingPathComponent(name + ".png"))
    }

    func testHelpersBlockTheOutlineAndRetireWhenTheAppChanges() async throws {
        let app = ApplicationMetadata(name: "Harbor Studio", bundleId: "org.fixture.Harbor", path: "/Owned/Harbor Studio.app")
        let configuration = BackgroundItem(path: "/Owned/Library/LaunchAgents/org.fixture.helper.plist", label: "org.fixture.helper",
                                           executable: app.path + "/Contents/MacOS/Helper", scope: .userAgents, status: .targetFound)
        let background = BackgroundWorkspaceFixture.state(BackgroundInventorySnapshot(items: [configuration], unreadableSources: [], limited: false, checkedAt: Date()))
        let store = EbbStore(backgroundItemsState: background)
        store.section = .apps
        await background.load()
        let inventory = AppFileInventory(report: ApplicationInspectionReport(application: app, locations: [
            .init(path: app.path, role: "application", state: "measured", bytes: 100, alloc: 100)
        ], complete: true))
        var draft: Set<String> = [app.path]
        var openHelpers: () -> Void = {}
        let size = CGSize(width: 555, height: 500)
        func workspace(path: String) -> AnyView {
            AnyView(AppFileEvidenceWorkspace(inventory: inventory, isCurrent: true,
                helpers: .init(store: store, appPath: path, appName: app.name)) { covered, inspect, showHelpers in
                    let _ = openHelpers = showHelpers
                    AppFilesOutline(inventory: inventory, selection: Binding(get: { draft }, set: { draft = $0 }),
                                    reveal: { _ in }, covered: covered, inspect: inspect)
                }.buttonStyle(EbbButtonStyle()).frame(width: size.width, height: size.height))
        }
        let (host, window) = AppLibraryFixture.mount(workspace(path: app.path), size: size)
        defer { openHelpers = {}; window.contentView = nil }
        let outline = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? AppFilesOutlineView }.first)
        let scroll = try XCTUnwrap(outline.enclosingScrollView)
        let coordinator = try XCTUnwrap(outline.dataSource as? AppFilesOutlineCoordinator)
        let frame = scroll.convert(scroll.bounds, to: host)
        openHelpers()
        host.layoutSubtreeIfNeeded()
        XCTAssertTrue(scroll.isHidden)
        XCTAssertFalse(coordinator.selectionEnabled)
        let labels = ["Background helpers", "App files", "1 configuration"]
        let rendered = try RenderedViewText.frames(in: host, labels: labels)
        for label in labels { XCTAssertTrue(host.bounds.contains(try XCTUnwrap(rendered[label], label))) }
        XCTAssertEqual(store.section, .apps)
        XCTAssertNil(store.reviewPlan)

        host.rootView = workspace(path: "/Owned/Other.app")
        host.layoutSubtreeIfNeeded()
        let currentOutline = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? AppFilesOutlineView }.first)
        let currentScroll = try XCTUnwrap(currentOutline.enclosingScrollView)
        let currentCoordinator = try XCTUnwrap(currentOutline.dataSource as? AppFilesOutlineCoordinator)
        XCTAssertFalse(currentScroll.isHidden)
        XCTAssertTrue(currentCoordinator.selectionEnabled)
        XCTAssertEqual(currentScroll.convert(currentScroll.bounds, to: host), frame)
        XCTAssertNil(try RenderedViewText.frames(in: host, labels: ["Background helpers"])["Background helpers"])
        XCTAssertEqual(draft, [app.path])
    }
}
