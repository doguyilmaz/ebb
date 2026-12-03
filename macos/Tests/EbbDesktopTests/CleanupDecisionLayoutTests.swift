import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class CleanupDecisionLayoutTests: XCTestCase {
    func testInspectorSelectionAndSingleItemReviewFitTogetherAtMinimumWidth() throws {
        let (mixed, kept) = CleanupWorkspaceFixture.protectedFindings()
        let store = EbbStore()
        store.connection = .ready(try EbbClient(baseURL: URL(string: "http://127.0.0.1:47439/api/v1")!, token: "owned-cleanup-inspector"))
        store.section = .findings
        store.acceptCleanupFindings(.init(findings: [mixed, kept]), includesIgnored: false)
        for appearance in [NSAppearance.Name.aqua, .darkAqua] {
            for finding in [mixed, kept] {
                let key = "finding:" + finding.id
                store.findingsState.inspect(key)
                let (host, window) = AppLibraryFixture.mount(
                    FindingInspectorView(store: store, finding: finding, page: .constant(.overview), locationsState: .init(),
                                         inspectionKey: key, showSummary: {})
                        .buttonStyle(EbbButtonStyle()).foregroundStyle(EbbTheme.ink).background(EbbTheme.paper),
                    size: CGSize(width: 524, height: 490), appearance: NSAppearance(named: appearance))
                defer { window.contentView = nil }
                try render(host, name: "decision-selection-\(finding.id)-\(appearance.rawValue)")
                let labels = ["Select for review", "Ignore this item", "Note", "Review this item", "Kept in place"]
                let y = host.isFlipped ? host.bounds.height - 80 : 0
                let footer = CGRect(x: 0, y: y, width: host.bounds.width, height: 80)
                let frames = try RenderedViewText.frames(in: host, labels: labels, region: footer)
                XCTAssertNotNil(frames["Ignore this item"])
                XCTAssertNotNil(frames["Note"])
                if finding.canReview {
                    let check = try XCTUnwrap(frames["Select for review"])
                    let review = try XCTUnwrap(frames["Review this item"])
                    XCTAssertTrue(footer.contains(check))
                    XCTAssertTrue(footer.contains(review))
                    XCTAssertLessThan(check.maxX, review.minX)
                } else {
                    XCTAssertNil(frames["Select for review"])
                    XCTAssertNil(frames["Review this item"])
                    XCTAssertNotNil(frames["Kept in place"])
                }
            }
        }
    }

    func testLocationFiltersKeepTheWholeItemReviewScopeVisible() async throws {
        let (finding, _) = CleanupWorkspaceFixture.protectedFindings()
        for (width, appearance) in [(524.0, NSAppearance.Name.aqua), (690.0, .darkAqua)] {
            let store = EbbStore()
            store.connection = .ready(try EbbClient(baseURL: URL(string: "http://127.0.0.1:47439/api/v1")!,
                                                    token: "owned-location-scope"))
            store.section = .findings
            store.acceptCleanupFindings(.init(findings: [finding]), includesIgnored: false)
            let key = "finding:" + finding.id
            store.findingsState.inspect(key)
            let locations = store.findingsState.locations
            locations.presentation.options = .init(scope: .protected, query: "Arşiv")
            let (host, window) = AppLibraryFixture.mount(
                FindingInspectorView(store: store, finding: finding, page: .constant(.locations),
                    locationsState: locations, inspectionKey: key, showSummary: {})
                    .buttonStyle(EbbButtonStyle()).foregroundStyle(EbbTheme.ink).background(EbbTheme.paper),
                size: CGSize(width: width, height: 520), appearance: NSAppearance(named: appearance))
            defer { window.contentView = nil }
            func table() -> NativeFileTableView? {
                AppLibraryFixture.views(host).compactMap { $0 as? NativeFileTableView }.first
            }
            func waitForRows(_ count: Int, query: String) async throws {
                let deadline = ContinuousClock.now + .seconds(2)
                repeat {
                    host.layoutSubtreeIfNeeded()
                    if table()?.numberOfRows == count && locations.phase.isReady && locations.currentRequest?.query == query { return }
                    try await Task.sleep(for: .milliseconds(10))
                } while ContinuousClock.now < deadline
                XCTFail("Locations did not present the requested filter")
            }
            try await waitForRows(1, query: "Arşiv")
            let viewport = try XCTUnwrap(table()?.enclosingScrollView)
            let bounds = viewport.convert(viewport.bounds, to: host)
            try render(host, name: "whole-item-locations-\(Int(width))")
            let footer = CGRect(x: 0, y: host.isFlipped ? host.bounds.height - 80 : 0, width: width, height: 80)
            let labels = ["Select whole item", "Review whole item", "1 for review", "1 protected", "Note", "Ignore this item"]
            let initial = try RenderedViewText.frames(in: host, labels: labels, region: footer)
            for label in labels { XCTAssertNotNil(initial[label], label) }

            locations.presentation.options.query = "does not match"
            try await waitForRows(0, query: "does not match")
            XCTAssertTrue(table()?.enclosingScrollView === viewport)
            XCTAssertEqual(viewport.convert(viewport.bounds, to: host), bounds)
            let empty = try RenderedViewText.frames(in: host, labels: labels, region: footer)
            for label in labels {
                XCTAssertNotNil(empty[label], label)
                XCTAssertEqual(empty[label], initial[label], label)
            }
        }
    }

    func testProtectedDecisionFitsAndKeepsTheAvailableActionDistinct() throws {
        let (mixed, kept) = CleanupWorkspaceFixture.protectedFindings()
        for appearance in [NSAppearance.Name.aqua, .darkAqua] {
            for finding in [mixed, kept] {
                let (host, window) = AppLibraryFixture.mount(
                    FindingInspectorView(store: EbbStore(), finding: finding, page: .constant(.overview), locationsState: .init())
                        .foregroundStyle(EbbTheme.ink).background(EbbTheme.paper),
                    size: .init(width: 524, height: 490), appearance: NSAppearance(named: appearance))
                defer { window.contentView = nil }
                let labels = ["protected location stays in place", "Move to Trash", "Delete permanently", "Review this item", "Kept in place"]
                let frames = try RenderedViewText.frames(in: host, labels: labels)
                let explanation = try XCTUnwrap(frames[labels[0]])
                XCTAssertTrue(host.bounds.contains(explanation))
                XCTAssertNil(frames[labels[2]])
                if finding.isKept {
                    XCTAssertNotNil(frames[labels[4]])
                    XCTAssertNil(frames[labels[3]])
                } else {
                    XCTAssertNotNil(frames[labels[1]])
                    XCTAssertNotNil(frames[labels[3]])
                    let candidates = try RenderedViewText.frames(in: host, labels: ["1 location for review"])
                    let count = try XCTUnwrap(candidates["1 location for review"])
                    XCTAssertTrue(host.bounds.contains(count))
                    XCTAssertEqual(count.midY, explanation.midY, accuracy: 3)
                }
            }
        }
    }

    func testIgnoredPermanentFindingShowsCurrentEffectAndKeepsTheSuggestedActionInDetails() throws {
        let finding = FindingView(id: "ignored-permanent", ruleId: "cache", title: "Studio render cache", category: "app-cache",
            safety: "regenerable", bytes: 5120, alloc: 5120,
            targets: [.init(path: "/scan/Studio/Render cache", bytes: 5120, alloc: 5120)],
            why: "Studio created these renders.", impact: "Open projects to rebuild renders.",
            actions: [.init(kind: "delete")], ignored: true)
        for page in [FindingInspectorPage.overview, .details] {
            let (host, window) = AppLibraryFixture.mount(
                FindingInspectorView(store: EbbStore(), finding: finding, page: .constant(page), locationsState: .init())
                    .foregroundStyle(EbbTheme.ink).background(EbbTheme.paper),
                size: .init(width: 524, height: 490), appearance: NSAppearance(named: .aqua))
            defer { window.contentView = nil }
            let labels = ["include this suggestion", "Recorded size", "Delete permanently", "Suggested when included", "Stop ignoring", "Review this item"]
            let frames = try RenderedViewText.frames(in: host, labels: labels)
            for label in [labels[0], labels[1], labels[4]] { XCTAssertNotNil(frames[label], label) }
            XCTAssertNil(frames[labels[5]])
            if page == .overview {
                XCTAssertNil(frames[labels[2]])
            } else {
                let context = try XCTUnwrap(frames[labels[3]])
                let removal = try XCTUnwrap(frames[labels[2]])
                XCTAssertLessThan(context.maxY, removal.minY)
            }
        }
    }

    func testLongExplanationLeavesTheActionAndRecordedLocationVisible() throws {
        let explanation = String(repeating: "Generated previews help Archive Studio open projects faster. ", count: 25)
        let impact = String(repeating: "The application will regenerate these previews when you open an existing project. ", count: 25)
        let finding = FindingView(id: "long-preview", ruleId: "preview", title: "Archive Studio previews", category: "app-cache",
            safety: "regenerable", bytes: 4096, alloc: 4096,
            targets: [.init(path: "/Users/sample/Library/Caches/Archive Studio/thumbnail.data", bytes: 4096, alloc: 4096)],
            why: explanation, impact: impact, actions: [.init(kind: "trash")])
        let (host, window) = AppLibraryFixture.mount(
            FindingInspectorView(store: EbbStore(), finding: finding, page: .constant(.overview), locationsState: .init())
                .buttonStyle(EbbButtonStyle()).foregroundStyle(EbbTheme.ink).background(EbbTheme.paper),
            size: .init(width: 690, height: 547), appearance: NSAppearance(named: .aqua))
        defer { window.contentView = nil }
        try render(host, name: "decision-long-default")
        let frames = try RenderedViewText.frames(in: host, labels: ["Move to Trash", "Recorded location", "thumbnail.data", "Review this item"])
        for label in ["Move to Trash", "Recorded location", "thumbnail.data", "Review this item"] {
            XCTAssertNotNil(frames[label], "\(label) must fit in the first screen of the inspector.")
        }
    }

    func testScrollingLargeLocationListsKeepsOnlyNearbyRowsAndUpdatesTheirIdentity() throws {
        let targets = (0..<24_000).map { index in
            Target(path: "/Studio/Project-\(index)/frames.bin", bytes: 1024, alloc: 1024,
                   protection: index.isMultiple(of: 2) ? "rule" : nil)
        }
        let coordinator = FindingTargetsCoordinator()
        let scroll = FindingTargetsTable.makeScrollView(coordinator: coordinator)
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 524, height: 320),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = scroll
        defer {
            coordinator.detach()
            window.contentView = nil
        }
        coordinator.update(targets, key: "large-fixture")
        window.layoutIfNeeded()
        let table = try XCTUnwrap(coordinator.table)
        XCTAssertEqual(table.numberOfRows, targets.count)
        var peakRows = 0
        for row in [0, 8_001, 16_000, 23_999, 1] {
            table.scrollRowToVisible(row)
            scroll.layoutSubtreeIfNeeded()
            table.layoutSubtreeIfNeeded()
            let visible = table.rows(in: table.visibleRect)
            XCTAssertTrue(NSLocationInRange(row, visible))
            let cell = try XCTUnwrap(table.view(atColumn: 0, row: row, makeIfNecessary: true) as? FindingLocationCell)
            XCTAssertEqual(cell.name.stringValue, "frames.bin")
            XCTAssertEqual(cell.location.stringValue, targets[row].path)
            XCTAssertEqual(cell.protection.isHidden, targets[row].protection == nil)
            var mounted = 0
            table.enumerateAvailableRowViews { _, _ in mounted += 1 }
            XCTAssertGreaterThan(mounted, 0)
            XCTAssertLessThanOrEqual(mounted, visible.length + 8, "Only a small buffer may surround the visible rows")
            peakRows = max(peakRows, mounted)
        }
        print("CLEANUP_NATIVE_TABLE targets=\(targets.count) peakAvailableRows=\(peakRows)")
    }

    func testProtectedLocationsKeepSearchAndSortInOneRowAtMinimumWidth() throws {
        let target = Target(path: "/Volumes/Studio Archive/Client Archive/Approved Masters/Harbor Preview.cache",
                            bytes: 4096, alloc: 4096, protection: "rule")
        for scheme in [ColorScheme.light, .dark] {
            let panel = FindingLocationsPanel(phase: .ready([target]), total: 1, contextKey: "protected-fixture",
                scopes: [.all, .forReview, .protected], scope: .constant(.protected), query: .constant("Harbor"), byName: .constant(false),
                reveal: { _ in XCTFail("Rendering must not open a file") }, retry: {})
            let (host, window) = AppLibraryFixture.mount(panel.environment(\.colorScheme, scheme).background(EbbTheme.paper),
                size: CGSize(width: 524, height: 320), appearance: NSAppearance(named: scheme == .dark ? .darkAqua : .aqua))
            defer { window.contentView = nil }
            let toolbar = CGRect(x: 0, y: host.isFlipped ? 0 : host.bounds.height - 44, width: host.bounds.width, height: 44)
            let labels = ["Harbor", "All", "For review", "Protected", "Size"]
            let frames = try RenderedViewText.frames(in: host, labels: labels, region: toolbar)
            for label in labels { XCTAssertTrue(host.bounds.contains(try XCTUnwrap(frames[label], label)), label) }
            let all = try XCTUnwrap(frames["All"])
            let protected = try XCTUnwrap(frames["Protected"])
            let sort = try XCTUnwrap(frames["Size"])
            let review = try XCTUnwrap(frames["For review"])
            XCTAssertLessThan(all.maxX, review.minX)
            XCTAssertLessThan(review.maxX, protected.minX)
            XCTAssertLessThan(protected.maxX, sort.minX)
            XCTAssertEqual(protected.midY, sort.midY, accuracy: 4)
            let summary = try RenderedViewText.frames(in: host, labels: ["1 of 1 protected location", "Estimated size", "Folder rule"])
            XCTAssertNotNil(summary["1 of 1 protected location"])
            XCTAssertNotNil(summary["Estimated size"])
            XCTAssertNotNil(summary["Folder rule"])
            let table = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? NativeFileTableView }.first)
            let cell = try XCTUnwrap(table.view(atColumn: 0, row: 0, makeIfNecessary: true) as? FindingLocationCell)
            cell.layoutSubtreeIfNeeded()
            XCTAssertEqual(cell.name.stringValue, "Harbor Preview.cache")
            XCTAssertEqual(cell.location.stringValue, target.path)
            let reveal = try XCTUnwrap(table.view(atColumn: 2, row: 0, makeIfNecessary: true) as? FindingRevealCell)
            XCTAssertEqual(reveal.button.accessibilityLabel(), "Show \(target.path) in Finder")
            XCTAssertEqual(cell.protection.stringValue, "Folder rule")
            XCTAssertFalse(cell.protection.isHidden)
            XCTAssertLessThan(cell.name.frame.maxX, cell.protection.frame.minX)
            XCTAssertTrue(cell.bounds.contains(cell.protection.frame))
            XCTAssertGreaterThanOrEqual(cell.protection.frame.width, try XCTUnwrap(cell.protection.cell).cellSize.width)
        }
    }

    func testSingleLocationAndRemovalImpactAreVisibleWithoutSwitchingTabs() throws {
        for width: CGFloat in [690, 902] {
            for dark in [false, true] {
                let store = EbbStore()
                let finding = CleanupWorkspaceFixture.findings()[3]
                let (host, window) = AppLibraryFixture.mount(
                    FindingInspectorView(store: store, finding: finding, page: .constant(.overview), locationsState: .init())
                        .buttonStyle(EbbButtonStyle()).foregroundStyle(EbbTheme.ink)
                        .environment(\.colorScheme, dark ? .dark : .light).background(EbbTheme.paper),
                    size: .init(width: width, height: 547))
                defer { window.contentView = nil }
                window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
                host.layoutSubtreeIfNeeded()
                try render(host, name: "decision-\(Int(width))-\(dark ? "dark" : "light")")
                let required = ["Why it’s here", "Move to Trash", "Recorded location", "Archive Studio.dmg", "/Users/sample/Downloads", "Open list", "Review this item"]
                var frames = try RenderedViewText.frames(in: host, labels: required + ["Why it's here"])
                // OCR may transcribe the same painted apostrophe as ASCII.
                frames["Why it’s here"] = frames["Why it’s here"] ?? frames["Why it's here"]
                for label in required {
                    let rect = try XCTUnwrap(frames[label], "\(label): \(width) dark=\(dark)")
                    XCTAssertGreaterThan(rect.width, 10)
                    XCTAssertLessThanOrEqual(rect.maxX, width + 1)
                }
                let location = try XCTUnwrap(frames["/Users/sample/Downloads"])
                let footer = try XCTUnwrap(frames["Review this item"])
                XCTAssertLessThan(location.maxY, footer.minY, "The recorded file must appear above the fixed review footer")
            }
        }
    }

    func testDetailsRetainTheFullExplanationAndEvidence() throws {
        let finding = CleanupWorkspaceFixture.findings()[0]
        let (host, window) = AppLibraryFixture.mount(
            FindingInspectorView(store: EbbStore(), finding: finding, page: .constant(.details), locationsState: .init())
                .buttonStyle(EbbButtonStyle()).foregroundStyle(EbbTheme.ink).background(EbbTheme.paper),
            size: .init(width: 690, height: 780), appearance: NSAppearance(named: .aqua))
        defer { window.contentView = nil }
        let labels = ["before removing its previews", "slower first open", "Generated preview evidence 9", "Review this item"]
        let frames = try RenderedViewText.frames(in: host, labels: labels)
        for label in labels { XCTAssertNotNil(frames[label], label) }
        try render(host, name: "decision-full-details")
    }

    func testMissingExplanationLeavesActionAndRecordedEvidenceWithoutAnEmptyHeading() throws {
        let finding = FindingView(id: "owned", ruleId: "custom", title: "Studio previews", category: "app-cache",
            safety: "caution", bytes: 4096, alloc: 4096,
            targets: [.init(path: "/Scan/Studio/Render preview.bin", bytes: 4096, alloc: 4096)],
            why: " \n", impact: "Previews will be rebuilt.", evidence: ["Matched the local preview rule."],
            actions: [.init(kind: "trash")])
        for (page, label) in [(FindingInspectorPage.overview, "Recorded location"), (.details, "Matched the local preview rule")] {
            for appearance in [NSAppearance.Name.aqua, .darkAqua] {
                let (host, window) = AppLibraryFixture.mount(
                    FindingInspectorView(store: EbbStore(), finding: finding, page: .constant(page), locationsState: .init())
                        .buttonStyle(EbbButtonStyle()).foregroundStyle(EbbTheme.ink)
                        .environment(\.colorScheme, appearance == .aqua ? .light : .dark).background(EbbTheme.paper),
                    size: .init(width: 690, height: 547), appearance: NSAppearance(named: appearance))
                defer { window.contentView = nil }
                let labels = ["Why it’s here", "Why it's here", "Previews will be rebuilt", "Move to Trash", label]
                let frames = try RenderedViewText.frames(in: host, labels: labels)
                XCTAssertNil(frames["Why it’s here"] ?? frames["Why it's here"])
                for required in labels.dropFirst(2) { XCTAssertNotNil(frames[required], "\(required) · \(page) · \(appearance)") }
            }
        }
    }

    func testNavigationKeepsItsPositionAcrossLocationCounts() throws {
        let target = Target(path: "/Users/Fixture/Cache/preview.data", bytes: 4096, alloc: 4096)
        let labels = ["Overview", "Locations", "Details"]
        var frames: [[String: CGRect]] = []
        for count in [1, 10_000] {
            let finding = FindingView(id: "cache-\(count)", ruleId: "cache", title: "Previews", category: "app-cache",
                safety: "regenerable", bytes: 4096, alloc: 4096, targets: Array(repeating: target, count: count),
                why: "Generated previews", impact: "The app regenerates them", actions: [.init(kind: "trash")])
            let (host, window) = AppLibraryFixture.mount(
                FindingInspectorView(store: EbbStore(), finding: finding, page: .constant(.overview), locationsState: .init())
                    .foregroundStyle(EbbTheme.ink).background(EbbTheme.paper),
                size: .init(width: 690, height: 547), appearance: NSAppearance(named: .aqua))
            defer { window.contentView = nil }
            let heading = CleanupWorkspaceMetrics.inspectorHeadingHeight
            let height = CleanupWorkspaceMetrics.inspectorNavigationHeight
            let top = host.isFlipped ? heading : host.bounds.height - heading - height
            let navigation = CGRect(x: 0, y: top, width: host.bounds.width, height: height)
            frames.append(try RenderedViewText.frames(in: host, labels: labels, region: navigation))
        }
        for label in labels {
            let first = try XCTUnwrap(frames[0][label])
            let last = try XCTUnwrap(frames[1][label])
            XCTAssertEqual(first.midX, last.midX, accuracy: 1, label)
            XCTAssertEqual(first.midY, last.midY, accuracy: 1, label)
        }
    }

    func testLocationPreviewIsBoundedAndDoesNotInterpretRelativeCommandsAsPaths() throws {
        let targets = (0..<10_000).map { Target(path: $0 == 1 ? "tool --clean" : "/Users/Fixture/Cache-\($0)/preview.data", bytes: 4096, alloc: 4096) }
        let (host, window) = AppLibraryFixture.mount(FindingLocationsPreview(targets: targets,
            reveal: { _ in XCTFail("Rendering must not reveal or execute anything") },
            showAll: { XCTFail("Rendering must not navigate") })
            .padding(24).frame(width: 690, height: 210).background(EbbTheme.paper), size: .init(width: 690, height: 210))
        defer { window.contentView = nil }
        let labels = try RenderedViewText.frames(in: host, labels: ["Cache-0", "preview.data", "tool --clean", "Cache-2", "View all"])
        XCTAssertNotNil(labels["Cache-0"])
        XCTAssertNotNil(labels["preview.data"])
        XCTAssertNotNil(labels["tool --clean"])
        XCTAssertNil(labels["Cache-2"])
        XCTAssertNotNil(labels["View all"])
        try render(host, name: "decision-bounded-preview")
    }

    func testPreviewDistinguishesProjectsWithTheSameCacheNameAndExplainsProtection() throws {
        let targets = [
            Target(path: "/Studio/North Pier/Deliverables/Render Cache/frames.bin", bytes: 10_000_000, alloc: 10_000_000),
            Target(path: "/Studio/South Pier/Deliverables/Render Cache/frames.bin", bytes: 10_000_000, alloc: 10_000_000, protection: "rule")
        ]
        for (appearance, scheme) in [("light", ColorScheme.light), ("dark", ColorScheme.dark)] {
            let view = FindingLocationsPreview(targets: targets, reveal: nil, showAll: {})
                .padding(20).background(EbbTheme.paper).environment(\.colorScheme, scheme)
            let (host, window) = AppLibraryFixture.mount(view, size: .init(width: 430, height: 206),
                appearance: NSAppearance(named: appearance == "light" ? .aqua : .darkAqua))
            defer { window.contentView = nil }
            try render(host, name: "cleanup-matching-names-" + appearance)
            let frames = try RenderedViewText.frames(in: host, labels: ["North Pier", "South Pier", "Kept", "frames.bin"], retryMissing: true)
            let north = try XCTUnwrap(frames["North Pier"])
            let south = try XCTUnwrap(frames["South Pier"])
            XCTAssertGreaterThan(abs(south.midY - north.midY), 25)
            XCTAssertNotNil(frames["Kept"])
            XCTAssertNotNil(frames["frames.bin"])
        }
    }

    func testRemovalExplanationHonorsPersonalAndSystemSafetyOverrides() {
        func presentation(_ kind: String, safety: String = "regenerable") -> FindingRemovalPresentation {
            FindingRemovalPresentation(finding: .init(id: "fixture", ruleId: "fixture", title: "Fixture", category: "cache", safety: safety,
                bytes: 10, alloc: 10, why: "Recorded", impact: "Review", actions: [.init(kind: kind)]))
        }
        XCTAssertTrue(presentation("delete").permanent)
        XCTAssertTrue(presentation("empty-trash").permanent)
        XCTAssertEqual(presentation("delete").symbol, "trash.slash")
        for safety in ["user-data", "userdata"] {
            XCTAssertEqual(presentation("delete", safety: safety).title, "Move to Trash")
            XCTAssertFalse(presentation("delete", safety: safety).permanent)
            XCTAssertEqual(presentation("manual", safety: safety).title, "Handle in the owning app")
        }
        XCTAssertEqual(presentation("delete", safety: "system").title, "Handle in the owning app")
        XCTAssertEqual(presentation("future-action").title, "Check the removal review")
        let noAction = FindingView(id: "none", ruleId: "none", title: "Information", category: "cache", safety: "caution",
            bytes: 0, alloc: 0, why: "Information only", impact: "Keep it")
        XCTAssertEqual(FindingRemovalPresentation(finding: noAction).title, "After removal")
    }

    private func render(_ host: NSView, name: String) throws {
        guard let directory = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] else { return }
        let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: bitmap)
        try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
            .write(to: URL(fileURLWithPath: directory).appendingPathComponent(name + ".png"))
    }
}
