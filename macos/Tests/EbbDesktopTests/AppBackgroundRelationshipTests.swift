import AppKit
import SwiftUI
import XCTest
@testable import EbbDesktop
@testable import EbbRuntime

@MainActor
final class AppBackgroundRelationshipTests: XCTestCase {
    private let app = "/Applications/Studio.app"

    private func item(_ index: Int, references: [BackgroundApplicationReference]) -> BackgroundItem {
        BackgroundItem(path: "/fixture/Library/LaunchAgents/worker-\(index).plist", label: "org.example.worker-\(index)", executable: "/bin/sh",
            scope: .userAgents, status: .targetFound, applicationReferences: references)
    }

    func testJoinUsesExactObservedBundlePathRatherThanLabelIdentifierOrTitle() {
        let program = BackgroundApplicationReference(applicationPath: app, source: .program)
        let argument = BackgroundApplicationReference(applicationPath: app, source: .argument)
        let related = item(1, references: [program, argument])
        let siblings = ["/Applications/Studio.app copy.app", "/Volumes/Disk/Studio.app", "/Applications/studio.app"]
            .enumerated().map { index, path in item(index + 2, references: [BackgroundApplicationReference(applicationPath: path, source: .associatedIdentifier, declaredIdentifier: "org.example.studio")]) }
        let spoofedTitle = BackgroundItem(path: "/fixture/other.plist", label: "Studio", executable: nil, scope: .userAgents, status: .unverified, applicationPath: app)
        let snapshot = BackgroundInventorySnapshot(items: [related] + siblings + [spoofedTitle], unreadableSources: [.systemDaemons], limited: true, checkedAt: Date())
        let result = AppBackgroundRelationship.matching(path: app, in: snapshot)
        XCTAssertEqual(result.count, 1)
        XCTAssertEqual(result.first?.item, related)
        XCTAssertEqual(result.first?.references, [program, argument])
        XCTAssertTrue(AppBackgroundRelationship.matching(path: app, in: nil).isEmpty)
    }

    func testOpeningAReferenceRestoresTheActualHelperAndDoesNotCheckOrPrepareIt() async {
        let related = item(1, references: [BackgroundApplicationReference(applicationPath: app, source: .argument)])
        let snapshot = BackgroundInventorySnapshot(items: [related], unreadableSources: [], limited: false, checkedAt: Date())
        let state = BackgroundItemsState(read: { snapshot }, check: { _ in XCTFail("Navigation must not check launchd"); return BackgroundWorkspaceFixture.launch() },
            prepare: { action, item in XCTFail("Navigation must not prepare a control"); return BackgroundWorkspaceFixture.review(action, item) },
            perform: { _ in XCTFail("Navigation must not perform a control"); return BackgroundWorkspaceFixture.launch() })
        await state.load()
        state.filter = .review; state.query = "no match"
        XCTAssertNil(state.selected)
        state.show(related)
        XCTAssertEqual(state.selected, related)
        XCTAssertEqual(state.filter, .all)
        XCTAssertEqual(state.query, "")
        XCTAssertNil(state.checked); XCTAssertNil(state.review); XCTAssertFalse(state.isRunning)
        state.show(item(999, references: []))
        XCTAssertEqual(state.selected, related)
    }

    func testBoundedInventoryJoinRetainsAllMatchesAndRecordsItsCost() {
        // Inventory permits 2,000 entries in each of three roots; each configuration
        // can retain a program plus 16 argument and 16 declared-identifier references.
        let references = [BackgroundApplicationReference(applicationPath: app, source: .program)] + (0..<32).map {
            BackgroundApplicationReference(applicationPath: "/Applications/Other\($0).app", source: .argument)
        }
        let snapshot = BackgroundInventorySnapshot(items: (0..<6_000).map { item($0, references: references) }, unreadableSources: [], limited: false, checkedAt: Date())
        var durations: [Double] = []
        for _ in 0..<7 {
            let start = ProcessInfo.processInfo.systemUptime
            let result = AppBackgroundRelationship.matching(path: app, in: snapshot)
            durations.append((ProcessInfo.processInfo.systemUptime - start) * 1_000)
            XCTAssertEqual(result.count, 6_000)
            XCTAssertTrue(result.allSatisfy { $0.references.count == 1 })
        }
        print("APP_HELPER_JOIN_MS samples=\(durations) configurations=6000 referencesPerConfiguration=33")
    }

    func testHelperSheetKeepsItsSizeAndReadableFooterAcrossEmptyPartialAndLongResults() async throws {
        for dark in [false, true] {
            for variant in ["empty", "partial", "normal", "long"] {
                let reference = BackgroundApplicationReference(applicationPath: app, source: .argument)
                let count = ["empty", "partial"].contains(variant) ? 0 : 20
                var items = (0..<count).map { item($0, references: [reference]) }
                if variant == "long" {
                    items[0] = BackgroundItem(path: "/fixture/long.plist", label: String(repeating: "studio.archive.東京.", count: 14), executable: "/bin/sh", scope: .systemDaemons, status: .targetUnavailable, applicationReferences: [reference])
                }
                let snapshot = BackgroundInventorySnapshot(items: items, unreadableSources: variant == "partial" ? [.sharedAgents] : [], limited: variant == "partial", checkedAt: Date(timeIntervalSince1970: 1_794_700_000))
                let state = BackgroundWorkspaceFixture.state(snapshot)
                await state.load()
                let host = NSHostingView(rootView: AppBackgroundHelpersView(state: state, appPath: app, appName: variant == "long" ? String(repeating: "Archive Studio 東京 ", count: 12) : "Archive Studio", open: { _ in })
                    .font(EbbTheme.body()).buttonStyle(EbbButtonStyle()).environment(\.colorScheme, dark ? .dark : .light))
                host.frame.size = host.fittingSize
                let window = NSWindow(contentRect: host.bounds, styleMask: [.borderless], backing: .buffered, defer: false)
                window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua); window.contentView = host
                defer { window.contentView = nil }
                window.layoutIfNeeded(); host.layoutSubtreeIfNeeded()
                XCTAssertEqual(host.bounds.width, 760, accuracy: 1)
                XCTAssertEqual(host.bounds.height, 560, accuracy: 1)
                let labels = try RenderedViewText.frames(in: host, labels: ["Background helpers", "Done", "ownership"])
                XCTAssertNotNil(labels["Background helpers"])
                XCTAssertNotNil(labels["Done"])
                XCTAssertNotNil(labels["ownership"], "The selection/ownership explanation must remain visible")
                if let directory = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] {
                    let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                    host.cacheDisplay(in: host.bounds, to: bitmap)
                    try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: directory).appendingPathComponent("app-helpers-\(variant)-\(dark ? "dark" : "light").png"))
                }
            }
        }
    }
}
