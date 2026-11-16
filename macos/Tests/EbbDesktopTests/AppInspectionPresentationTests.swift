import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class AppInspectionPresentationTests: XCTestCase {
    private let app = ApplicationMetadata(name: "Studio", bundleId: "com.example.Studio", path: "/Applications/Studio.app")
    private let dataPath = "/Users/sample/Library/Application Support/Studio"

    func testStorageSummarySeparatesKnownZeroUnknownAndPartialData() {
        func summary(_ locations: [ApplicationInspectionLocation], complete: Bool = true) -> AppInspectionStorageSummary {
            AppInspectionStorageSummary(report: ApplicationInspectionReport(application: app, locations: locations, complete: complete))
        }
        let bundle = ApplicationInspectionLocation(path: app.path, role: "application", state: "measured", bytes: 100, alloc: 100)
        let zero = ApplicationInspectionLocation(path: dataPath, role: "data", state: "measured", bytes: 0, alloc: 0)
        let unknown = ApplicationInspectionLocation(path: dataPath + "/shared", shared: true, role: "data", state: "kept")
        XCTAssertEqual(summary([bundle, zero]).data, DiskFormat.bytes(0))
        XCTAssertEqual(summary([bundle, unknown]).data, "—")
        XCTAssertEqual(summary([bundle, zero, unknown]).data, "—", "A zero lower bound conveys no useful measurement")
        let measured = ApplicationInspectionLocation(path: dataPath, role: "data", state: "measured", bytes: 20, alloc: 20)
        XCTAssertEqual(summary([bundle, measured, unknown]).data, "≥ " + DiskFormat.bytes(20))
        XCTAssertEqual(summary([], complete: false).data, "—")
        XCTAssertEqual(summary([bundle]).app, DiskFormat.bytes(100))
        let huge = ApplicationInspectionLocation(path: dataPath, role: "data", state: "measured", bytes: .max, alloc: .max)
        let one = ApplicationInspectionLocation(path: dataPath + "/second", role: "data", state: "measured", bytes: 1, alloc: 1)
        XCTAssertEqual(summary([huge, one]).data, "—", "Unrepresentable totals must not overflow or become a plausible size")
    }

    func testResultReceiptTimeDoesNotPretendToBeTheJobCreationTime() throws {
        let received = Date(timeIntervalSince1970: 1_800_000_000)
        let observation = ApplicationInspection(id: "receipt", path: app.path, state: "ready", created: "2026-01-01T00:00:00Z", expires: "2030-01-01T00:00:00Z", report: .init(application: app, locations: [], complete: true))
        let ready = try XCTUnwrap(AppInspectionReady(observation, receivedAt: received))
        XCTAssertEqual(ready.receivedAt, received)
        XCTAssertEqual(AppInspectionPhase.expired(ready).displayed?.receivedAt, received)
        XCTAssertNil(AppInspectionPhase.expired(ready).ready)
    }

    func testAssociationExplanationCannotMakeAProtectedLocationSelectable() throws {
        for relation in ["identifier", "name", "documented", "entitlement", "future-rule"] {
            let location = ApplicationInspectionLocation(path: dataPath, relation: relation, shared: true, uncertain: true, keptBecause: "Another app may use these files.", role: "data", state: "kept")
            let inventory = AppFileInventory(report: .init(application: app, locations: [location], complete: false))
            let node = try XCTUnwrap(inventory.roots.first?.children.first)
            XCTAssertEqual(node.evidence.source, "Selected-app check")
            XCTAssertFalse(node.evidence.explanation.isEmpty)
            XCTAssertEqual(node.keptReason, location.keptBecause)
            XCTAssertTrue(inventory.removablePaths.isEmpty)
        }
    }

    func testHostPreferenceExplanationPreservesKeptAndExactFileBoundaries() throws {
        let path = "/Users/sample/Library/Preferences/ByHost/com.example.Studio.01234567-89ab-cdef-0123-456789abcdef.plist"
        for kept in [false, true] {
            let location = ApplicationInspectionLocation(path: path, relation: "identifier", uncertain: kept, keptBecause: kept ? "Host suffix needs review." : nil,
                role: "data", state: kept ? "kept" : "measured", bytes: kept ? nil : 512, alloc: kept ? nil : 4096)
            let inventory = AppFileInventory(report: .init(application: app, locations: [location], complete: true))
            let category = try XCTUnwrap(inventory.roots.first)
            let node = try XCTUnwrap(category.children.first)
            XCTAssertEqual(category.title, "Preferences")
            XCTAssertEqual(node.evidence.title, "Host-specific preferences")
            XCTAssertTrue(node.evidence.explanation.contains("another Mac"))
            XCTAssertEqual(inventory.removablePaths, kept ? [] : [path])
            XCTAssertFalse(inventory.removablePaths.contains(URL(fileURLWithPath: path).deletingLastPathComponent().path))
            XCTAssertEqual(node.keptReason, location.keptBecause)
        }
    }

    func testCapturedRowAndMenuCannotActOnReplacedOwnershipEvidence() throws {
        func inventory(shared: Bool) -> AppFileInventory {
            .init(report: .init(application: app, locations: [.init(path: dataPath, relation: "name", shared: shared, keptBecause: shared ? "Shared data" : nil, role: "data", state: shared ? "kept" : "measured", bytes: 100, alloc: 100)], complete: true))
        }
        var selected = Set<String>(), revealed = [String]()
        let coordinator = AppFilesOutlineCoordinator(selection: Binding(get: { selected }, set: { selected = $0 }))
        coordinator.reveal = { revealed.append($0) }
        let scroll = AppFilesOutline.makeScrollView(coordinator: coordinator)
        defer { AppFilesOutline.dismantleNSView(scroll, coordinator: coordinator) }
        let before = inventory(shared: false)
        coordinator.update(before)
        let old = try XCTUnwrap(before.roots.first?.children.first)
        let table = try XCTUnwrap(coordinator.table)
        let menu = try XCTUnwrap(coordinator.menu(row: table.row(forItem: old)))
        let finder = try XCTUnwrap(menu.items.first { $0.title == "Show in Finder" })
        coordinator.update(inventory(shared: true))
        coordinator.toggle(old)
        if let action = finder.action { NSApplication.shared.sendAction(action, to: finder.target, from: finder) }
        XCTAssertTrue(selected.isEmpty, "A previously selectable node cannot bypass the new kept state")
        XCTAssertTrue(revealed.isEmpty, "A menu from the retired result cannot act on its old path")
    }

    func testFileEvidenceFitsReadableNativePopoverForEachDiscoveryRule() throws {
        for (appearance, scheme) in [("light", ColorScheme.light), ("dark", .dark)] {
            for rule in ["identifier", "name", "entitlement", "documented", "byhost"] {
                let relation = rule == "byhost" ? "identifier" : rule
                let path = rule == "byhost" ? "/Users/sample/Library/Preferences/ByHost/com.example.customer-workspace.01234567-89ab-cdef-0123-456789abcdef.plist" : "/Users/sample/Library/Group Containers/group.com.example.customer-workspace.long-location-for-shared-data"
                let location = ApplicationInspectionLocation(path: path, relation: relation, shared: true, keptBecause: "Another installed app also matches this location or an overlapping folder.", role: "data", state: "kept")
                let inventory = AppFileInventory(report: .init(application: app, locations: [location], complete: true))
                let node = try XCTUnwrap(inventory.roots.first?.children.first)
                let host = NSHostingView(rootView: AppFileEvidenceView(node: node).environment(\.colorScheme, scheme))
                host.frame.size = host.fittingSize
                XCTAssertEqual(host.bounds.width, 400, accuracy: 1)
                XCTAssertLessThanOrEqual(host.bounds.height, 450)
                let window = NSWindow(contentRect: host.bounds, styleMask: [.borderless], backing: .buffered, defer: false)
                window.appearance = NSAppearance(named: appearance == "dark" ? .darkAqua : .aqua); window.contentView = host
                defer { window.contentView = nil }
                host.layoutSubtreeIfNeeded()
                if let directory = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] {
                    let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                    host.cacheDisplay(in: host.bounds, to: bitmap)
                    try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: directory).appendingPathComponent("app-evidence-\(rule)-\(appearance).png"))
                }
            }
        }
    }
}
