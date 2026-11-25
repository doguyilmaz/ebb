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
        let program = BackgroundApplicationReference.program(applicationPath: app)
        let argument = BackgroundApplicationReference.argument(applicationPath: app)
        let related = item(1, references: [program, argument])
        let siblings = ["/Applications/Studio.app copy.app", "/Volumes/Disk/Studio.app", "/Applications/studio.app"]
            .enumerated().map { index, path in item(index + 2, references: [BackgroundApplicationReference.association(identifier: "org.example.studio", resolvedPath: path)]) }
        let spoofedTitle = BackgroundItem(path: "/fixture/other.plist", label: "Studio", executable: nil, scope: .userAgents, status: .unverified, applicationPath: app)
        let snapshot = BackgroundInventorySnapshot(items: [related] + siblings + [spoofedTitle], unreadableSources: [.systemDaemons], limited: true, checkedAt: Date())
        let result = AppBackgroundRelationship.matching(path: app, in: snapshot)
        XCTAssertEqual(result.count, 1)
        XCTAssertEqual(result.first?.item, related)
        XCTAssertEqual(result.first?.references, [program, argument])
        XCTAssertTrue(AppBackgroundRelationship.matching(path: app, in: nil).isEmpty)
    }

    func testOpeningAReferenceRestoresTheActualHelperAndDoesNotCheckOrPrepareIt() async {
        let related = item(1, references: [BackgroundApplicationReference.argument(applicationPath: app)])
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

    func testHistoricalIdentifierJoinKeepsUnresolvedAndOtherCopiesExplicitWithoutBroadeningInstalledMatches() {
        let identifier = "org.example.studio"
        let oldPath = BackgroundApplicationReference.program(applicationPath: app)
        let unresolved = BackgroundApplicationReference.association(identifier: identifier, resolvedPath: nil)
        let otherCopy = BackgroundApplicationReference.association(identifier: identifier, resolvedPath: "/Volumes/Other/Studio.app")
        let direct = item(1, references: [oldPath, unresolved])
        let missing = item(2, references: [unresolved])
        let elsewhere = item(3, references: [otherCopy])
        let unrelated = item(4, references: [.association(identifier: identifier + ".extra", resolvedPath: nil)])
        let snapshot = BackgroundInventorySnapshot(items: [direct, missing, elsewhere, unrelated], unreadableSources: [], limited: false, checkedAt: Date())
        let installed = AppBackgroundRelationship.matching(path: app, in: snapshot)
        XCTAssertEqual(installed.map(\.id), [direct.id])
        XCTAssertEqual(installed.first?.references, [oldPath])
        let historical = AppBackgroundRelationship.matching(path: app, context: .earlier(identifier: identifier), in: snapshot)
        XCTAssertEqual(historical.map(\.id), [direct.id, missing.id, elsewhere.id])
        XCTAssertEqual(historical[0].references, [oldPath, unresolved])
        XCTAssertEqual(historical[1].references, [unresolved])
        XCTAssertEqual(historical[2].references, [otherCopy])
        XCTAssertEqual(historical[2].references.first?.applicationPath, "/Volumes/Other/Studio.app")
        XCTAssertEqual(historical.map(\.item), [direct, missing, elsewhere], "A historical join cannot mutate the recorded definition or status")
        XCTAssertEqual(AppBackgroundRelationship.matching(path: app, context: .earlier(identifier: ""), in: snapshot).map(\.id), [direct.id])
    }

    func testBoundedInventoryJoinRetainsAllMatchesAndRecordsItsCost() {
        // Inventory permits 2,000 entries in each of three roots; each configuration
        // can retain a program plus 16 argument and 16 declared-identifier references.
        let references = [BackgroundApplicationReference.program(applicationPath: app)] + (0..<32).map {
            BackgroundApplicationReference.argument(applicationPath: "/Applications/Other\($0).app")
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

    func testHelperPaneKeepsItsSizeAndReadableFooterAcrossEmptyPartialAndLongResults() async throws {
        for dark in [false, true] {
            for variant in ["empty", "partial", "normal", "long", "historical", "historical-empty"] {
                let reference = BackgroundApplicationReference.argument(applicationPath: app)
                let count = ["empty", "partial", "historical-empty"].contains(variant) ? 0 : 20
                var items = (0..<count).map { item($0, references: [reference]) }
                if variant == "long" {
                    items[0] = BackgroundItem(path: "/fixture/long.plist", label: String(repeating: "studio.archive.東京.", count: 14), executable: "/bin/sh", scope: .systemDaemons, status: .targetUnavailable, applicationReferences: [reference])
                }
                let context: AppBackgroundReferenceContext = variant.hasPrefix("historical") ? .earlier(identifier: "org.example.studio") : .installed
                if variant == "historical" {
                    items[0] = item(0, references: [.association(identifier: "org.example.studio", resolvedPath: nil)])
                    items[1] = item(1, references: [.association(identifier: "org.example.studio", resolvedPath: "/Volumes/Other/Studio.app")])
                }
                let snapshot = BackgroundInventorySnapshot(items: items, unreadableSources: variant == "partial" ? [.sharedAgents] : [], limited: variant == "partial", checkedAt: Date(timeIntervalSince1970: 1_794_700_000))
                let state = BackgroundWorkspaceFixture.state(snapshot)
                await state.load()
                let width: CGFloat = ["partial", "historical", "long"].contains(variant) ? 555 : 760
                let view = AppBackgroundHelpersView(state: state, appPath: app, appName: variant == "long" ? String(repeating: "Archive Studio 東京 ", count: 12) : "Archive Studio", context: context,
                    close: { XCTFail("Rendering must not navigate") }, open: { _ in XCTFail("Rendering must not open a configuration"); return false })
                    .font(EbbTheme.body).buttonStyle(EbbButtonStyle()).environment(\.colorScheme, dark ? .dark : .light)
                let (host, window) = AppLibraryFixture.mount(view, size: .init(width: width, height: 500),
                    appearance: NSAppearance(named: dark ? .darkAqua : .aqua))
                defer { window.contentView = nil }
                window.layoutIfNeeded(); host.layoutSubtreeIfNeeded()
                XCTAssertEqual(host.bounds.width, width, accuracy: 1)
                XCTAssertEqual(host.bounds.height, 500, accuracy: 1)
                let disclaimer = variant.hasPrefix("historical") ? "copies" : "ownership"
                let labels = try RenderedViewText.frames(in: host, labels: [context.title, "App files", "Refresh", disclaimer])
                XCTAssertNotNil(labels[context.title])
                XCTAssertNotNil(labels["App files"])
                XCTAssertNotNil(labels["Refresh"])
                XCTAssertNotNil(labels[disclaimer], "The selection/ownership explanation must remain visible")
                if let directory = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] {
                    let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                    host.cacheDisplay(in: host.bounds, to: bitmap)
                    try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: directory).appendingPathComponent("app-helpers-\(variant)-\(dark ? "dark" : "light").png"))
                }
            }
        }
    }

    func testOpeningAHelperRequiresTheCurrentSnapshotItem() async {
        let earlier = item(1, references: [.program(applicationPath: app)])
        let current = BackgroundItem(path: earlier.path, label: earlier.label, executable: "/fixture/Replacement",
                                     scope: .userAgents, status: .targetFound, applicationReferences: [])
        let inventory = BackgroundInventorySnapshot(items: [current], unreadableSources: [], limited: false, checkedAt: Date())
        let background = BackgroundWorkspaceFixture.state(inventory)
        let store = EbbStore(backgroundItemsState: background)
        store.section = .apps
        await background.load()
        background.query = "other"
        let route = AppBackgroundHelperScope(store: store, appPath: app, appName: "Archive Studio")

        XCTAssertFalse(route.open(earlier))
        XCTAssertEqual(store.section, .apps)
        XCTAssertEqual(background.query, "other")
        XCTAssertNil(background.selected)
        XCTAssertTrue(route.open(current))
        XCTAssertEqual(store.section, .background)
        XCTAssertEqual(background.selected, current)
        XCTAssertNil(background.checked)
        XCTAssertNil(background.review)
        XCTAssertNil(store.reviewPlan)
        XCTAssertFalse(route.open(current), "An earlier app action cannot navigate again after leaving its page")
    }

    func testExpandedDeclarationsDistinguishUnresolvedIdentityFromAnotherInstalledCopy() throws {
        for dark in [false, true] {
            for path in [nil, "/Volumes/Other/Studio.app"] as [String?] {
                let reference = BackgroundApplicationReference.association(identifier: "org.example.studio", resolvedPath: path)
                let host = NSHostingView(rootView: BackgroundReferenceDetails(references: [reference])
                    .padding(20).frame(width: 420).background(EbbTheme.paper).foregroundStyle(EbbTheme.ink)
                    .environment(\.colorScheme, dark ? .dark : .light))
                host.frame.size = host.fittingSize
                let window = NSWindow(contentRect: host.bounds, styleMask: [.borderless], backing: .buffered, defer: false)
                window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua); window.contentView = host
                defer { window.contentView = nil }
                window.layoutIfNeeded(); host.layoutSubtreeIfNeeded()
                if let directory = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] {
                    let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                    host.cacheDisplay(in: host.bounds, to: bitmap)
                    try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: directory)
                        .appendingPathComponent("app-reference-\(path == nil ? "unresolved" : "other-copy")-\(dark ? "dark" : "light").png"))
                }
                let labels = [path == nil ? "App location unresolved" : "Resolved app location", "org.example.studio", "ownership"] + (path == nil ? [] : ["Other/Studio.app"])
                let frames = try RenderedViewText.frames(in: host, labels: labels)
                for label in labels {
                    let frame = try XCTUnwrap(frames[label], "Missing reference evidence: \(label)")
                    XCTAssertTrue(host.bounds.contains(frame))
                }
                XCTAssertLessThan(host.bounds.height, 270, "A short reference must fit its content")

            }
        }
    }
}
