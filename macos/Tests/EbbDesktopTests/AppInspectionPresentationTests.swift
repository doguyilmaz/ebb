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
        XCTAssertEqual(ready.checkTime, received)
        XCTAssertTrue(ready.timeLabel(current: false).hasPrefix("Earlier result received"))
        XCTAssertEqual(ready.reviewableBytes, 0)
        XCTAssertEqual(AppInspectionPhase.expired(ready).displayed?.checkTime, received)
        XCTAssertNil(AppInspectionPhase.expired(ready).ready)
    }

    func testCompletionTimeSurvivesDelayedDeliveryAndExpiry() throws {
        let completed = Date(timeIntervalSince1970: 1_800_000_000)
        let received = completed.addingTimeInterval(120)
        for value in [completed.ISO8601Format(), "2027-01-15T11:00:00.000000000+03:00", "invalid"] {
            let report = ApplicationInspection(id: "timed", path: app.path, state: "ready", created: "",
                expires: "2099-01-01T00:00:00Z", checkedAt: value, report: .init(application: app, locations: [], complete: true))
            let ready = try XCTUnwrap(AppInspectionReady(report, receivedAt: received))
            XCTAssertEqual(ready.checkTime, value == "invalid" ? received : completed)
            XCTAssertTrue(ready.timeLabel(current: true).hasPrefix(value == "invalid" ? "Result received" : "Last check"))
            let phase = AppInspectionPhase.ready(ready)
            XCTAssertEqual(phase.asOf(ready.expires.addingTimeInterval(-1)).ready?.id, ready.id)
            XCTAssertNil(phase.asOf(ready.expires).ready)
            XCTAssertEqual(phase.asOf(ready.expires).displayed?.checkTime, ready.checkTime)
        }
    }

    func testLiveProtectionKeepsTheBundleOutOfPresetsWhileItsCacheCanBeReviewed() async throws {
        let reason = "Contains a location on your protect list (~/Applications/Studio.app/Contents/Info.plist)."
        let bundle = ApplicationInspectionLocation(path: app.path, role: "application", state: "kept", reason: reason)
        let cache = ApplicationInspectionLocation(path: "/Users/sample/Library/Caches/com.example.Studio",
            relation: "identifier", role: "data", state: "measured", bytes: 2048, alloc: 4096)
        let report = ApplicationInspectionReport(application: app, locations: [bundle, cache], complete: true)
        let observation = ApplicationInspection(id: "protected", path: app.path, state: "ready", created: "2026-01-01T00:00:00Z", expires: "2030-01-01T00:00:00Z", report: report)
        let prepared = await AppInspectionReady.prepare(observation)
        let ready = try XCTUnwrap(prepared)
        XCTAssertEqual(ready.reviewableBytes, 2048)
        XCTAssertEqual(ready.keptCount, 1)
        XCTAssertEqual(ready.inventory.file(at: app.path)?.keptReason, reason)
        XCTAssertTrue(ready.inventory.initialSelection.isEmpty)
        XCTAssertTrue(ready.inventory.applicationPaths.isEmpty)
        XCTAssertEqual(ready.inventory.resetPaths, [cache.path])
        XCTAssertEqual(ready.inventory.cachePaths, [cache.path])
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

    func testLongKeptEvidenceKeepsTheRecordedLocationVisibleWhileReading() throws {
        let reason = String(repeating: "Another installed app may use the same preference file. ", count: 28) + "Check both configurations before proceeding."
        let configuration = ApplicationLaunchAgentReference(label: "org.example.customer.workspace.protected-launch-agent",
            target: "/Applications/" + String(repeating: "LongArchiveStudioName", count: 8) + ".app/Contents/MacOS/Worker",
            targetKind: "program", match: "recorded",
            conflictPath: "/Users/sample/Library/LaunchAgents/org.example.customer.workspace.other-configuration.plist")
        let location = ApplicationInspectionLocation(path: "/Applications/ProtectedUtilities/Staging/owned-settings.plist",
            relation: "identifier", shared: true, keptBecause: reason, role: "data", state: "kept", launchAgent: configuration)
        let inventory = AppFileInventory(report: .init(application: app, locations: [location], complete: true))
        let node = try XCTUnwrap(inventory.roots.first?.children.first)
        XCTAssertTrue(inventory.removablePaths.isEmpty)
        let details = AppFileEvidenceView(node: node)
        let pasteboard = NSPasteboard.withUniqueName()
        defer { pasteboard.releaseGlobally() }
        details.copyLocation(to: pasteboard)
        XCTAssertEqual(pasteboard.string(forType: .string), location.path, "Copy must use the recorded path")
        let (host, window) = AppLibraryFixture.mount(details, size: CGSize(width: 400, height: 425),
            appearance: NSAppearance(named: .aqua))
        defer { window.contentView = nil }
        let scroll = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? NSScrollView }.first)
        let document = try XCTUnwrap(scroll.documentView)
        XCTAssertGreaterThan(document.bounds.height - scroll.contentSize.height, 60, "The fixture must require scrolling")
        let labels = ["Kept on your Mac", "Why it stays", "ProtectedUtilities", "Copy location", "Read full reason"]
        let before = try RenderedViewText.frames(in: host, labels: labels + ["LaunchAgent configuration", "Check both configurations"])
        for label in labels { XCTAssertNotNil(before[label], label) }
        XCTAssertNotNil(before["LaunchAgent configuration"], "The preview must leave space for the evidence")
        XCTAssertNil(before["Check both configurations"], "Long reasons should stay bounded until expanded")
        if let directory = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] {
            let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: bitmap)
            try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: directory).appendingPathComponent("app-evidence-long-kept.png"))
        }
        scroll.contentView.scroll(to: CGPoint(x: 0, y: document.bounds.height - scroll.contentSize.height))
        scroll.reflectScrolledClipView(scroll.contentView)
        XCTAssertGreaterThan(scroll.contentView.bounds.minY, 60)
        let after = try RenderedViewText.frames(in: host, labels: ["ProtectedUtilities", "Other plist with this label"])
        if let original = before["ProtectedUtilities"], let retained = after["ProtectedUtilities"] {
            XCTAssertEqual(retained.midY, original.midY, accuracy: 1)
        } else {
            XCTFail("The recorded path must stay visible while reading evidence")
        }
        XCTAssertNotNil(after["Other plist with this label"], "The complete association evidence remains reachable")
    }
}
