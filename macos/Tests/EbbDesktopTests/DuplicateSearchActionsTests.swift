import AppKit
import Combine
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class DuplicateSearchActionsTests: XCTestCase {
    override class func setUp() {
        super.setUp()
        UserDefaults.standard.register(defaults: ["duplicates.comparison": true])
    }

    func testRepeatSendsExactSavedFolderAndBytesWhileApplyUsesCurrentOptions() async throws {
        let store = try await makeStore()
        let result = DuplicateResult(root: "/SampleDisk/Photos", time: "saved", minSize: 1_234_567)
        store.duplicates = .init(result: result)
        store.duplicateChoices.scopeRoot = "/SampleDisk"
        store.duplicateChoices.scopePath = "/SampleDisk/PDFs"
        let actions = store.duplicateSearchActions(minimum: 100)
        XCTAssertEqual(actions.title, "Search with options")
        XCTAssertTrue(actions.optionsDiffer)

        await store.runDuplicateSearch(try XCTUnwrap(actions.repeatLast))
        let repeated = await DesktopTransport.shared.lastDuplicateRequest()
        XCTAssertEqual(repeated, .init(path: "/SampleDisk/Photos", minSize: 1_234_567))
        store.duplicates = .init(result: result)

        await store.runDuplicateSearch(try XCTUnwrap(actions.primary))
        let applied = await DesktopTransport.shared.lastDuplicateRequest()
        XCTAssertEqual(applied, .init(path: "/SampleDisk/PDFs", minSize: 100_000_000))
        XCTAssertEqual(store.duplicateChoices.scopePath, "/SampleDisk/PDFs")
        await store.stop()
    }

    func testMatchingBinaryMinimumUsesTheRecordedSearch() throws {
        let store = try OverviewFixture.store()
        let result = DuplicateResult(root: "/SampleDisk", time: "saved", minSize: 1 << 20)
        store.duplicates = .init(result: result)
        let actions = store.duplicateSearchActions(minimum: 1)
        XCTAssertFalse(actions.optionsDiffer)
        XCTAssertEqual(actions.title, "Search again")
        XCTAssertNotNil(actions.primary?.resultRevision)
        XCTAssertEqual(actions.primary?.selection.target, .all(minimumBytes: 1 << 20))
    }

    func testDisconnectedSavedLocationRetainsMatchesAndBlocksCapturedActions() async throws {
        let store = try await makeStore()
        let group = DuplicateGroup(size: 2<<20, copies: [
            .init(path: "/SampleDisk/West/Harbor.mov"), .init(path: "/SampleDisk/East/Harbor.mov")
        ])
        let result = DuplicateResult(root: "/SampleDisk", time: "saved", groups: [group], minSize: 1<<20,
                                     verification: "stable-files-v1")
        store.duplicates = .init(result: result)
        store.supportsVerifiedDuplicateRemoval = true
        let earlier = try XCTUnwrap(store.duplicateSearchActions(minimum: 1).primary)
        let (host, window) = AppLibraryFixture.mount(ExactDuplicatesView(store: store).buttonStyle(EbbButtonStyle())
            .background(EbbTheme.paper), size: .init(width: 900, height: 638))
        defer { window.contentView = nil }
        let file = "Harbor.mov"
        let heading = "Matching files"
        let before = try XCTUnwrap(RenderedViewText.frames(in: host, labels: [heading])[heading])
        store.liveScan.checkingSavedLocation = true
        host.layoutSubtreeIfNeeded()
        let checking = try RenderedViewText.frames(in: host, labels: ["Checking scan location", "Saved matches", file, heading, "Choose location…"])
        XCTAssertNotNil(checking["Checking scan location"])
        XCTAssertNotNil(checking["Saved matches"])
        XCTAssertNil(checking["Choose location…"])
        XCTAssertNotNil(checking[file])
        let retained = try XCTUnwrap(checking[heading])
        XCTAssertEqual(retained.minX, before.minX, accuracy: 1)
        XCTAssertEqual(retained.minY, before.minY, accuracy: 1)
        store.liveScan.checkingSavedLocation = false
        store.liveScan.savedLocationIssue = .unmounted("/SampleDisk")
        host.layoutSubtreeIfNeeded()
        XCTAssertNil(store.duplicateSearchActions(minimum: 1).primary)
        let labels = ["Scan location disconnected", "Check connection", "Saved matches", "Harbor.mov"]
        let words = try RenderedViewText.frames(in: host, labels: labels)
        for label in labels { XCTAssertNotNil(words[label], label) }
        if let directory = ProcessInfo.processInfo.environment["EBB_QA_DUPLICATE_LOCATION_DIR"] {
            let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: bitmap)
            try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: directory).appendingPathComponent("702-duplicate-location.png"))
        }
        await store.runDuplicateSearch(earlier)
        await store.reviewDuplicateMatches(result, groups: [group.id], draft: store.duplicateChoices.reviewDraft)
        let searches = await DesktopTransport.shared.count("duplicates")
        let plans = await DesktopTransport.shared.count("plans")
        XCTAssertEqual(searches, 0)
        XCTAssertEqual(plans, 0)
        XCTAssertEqual(store.displayedDuplicates?.result, result)
        store.duplicateChoices.independentFolder = "/SeparateFolder"
        store.engineCapabilities = ["independent-folder-duplicates-v1"]
        XCTAssertNotNil(store.duplicateSearchActions(minimum: 1).primary)
        await store.stop()
    }

    func testOlderOrUnavailableSearchesOfferOnlyCurrentOptions() throws {
        let store = try OverviewFixture.store()
        for result in [
            DuplicateResult(root: "/SampleDisk", time: "unknown minimum"),
            DuplicateResult(root: "/SampleDiskBackup", time: "different disk", minSize: 1 << 20),
            DuplicateResult(root: "/SampleDisk", time: "unsupported reference", referencePath: "/SampleDisk/Photo.jpg")
        ] {
            store.duplicates = .init(result: result)
            let actions = store.duplicateSearchActions(minimum: 10)
            XCTAssertTrue(actions.optionsDiffer)
            XCTAssertNil(actions.repeatLast)
            XCTAssertEqual(actions.primary?.selection.path, "/SampleDisk")
        }
    }

    func testQueuedRepeatIsRefusedWhenTheResultOrDiskSnapshotChanges() async throws {
        let store = try await makeStore()
        let result = DuplicateResult(root: "/SampleDisk", time: "same", minSize: 1 << 20)
        store.duplicates = .init(result: result)
        let actions = store.duplicateSearchActions(minimum: 10)
        store.duplicates = .init(result: .init(root: result.root, time: result.time, minSize: 2 << 20))
        await store.runDuplicateSearch(try XCTUnwrap(actions.repeatLast))

        let status = try XCTUnwrap(store.status)
        let newSnapshot = Meta(id: "replacement", time: result.time, root: result.root)
        store.status = .init(version: status.version, scan: status.scan, last: newSnapshot,
            defaultRoot: status.defaultRoot, fullDiskAccess: status.fullDiskAccess, access: status.access,
            askAvailable: status.askAvailable, sandboxed: status.sandboxed)
        await store.runDuplicateSearch(try XCTUnwrap(actions.primary))
        let count = await DesktopTransport.shared.count("duplicates")
        XCTAssertEqual(count, 0)
        XCTAssertNotNil(store.error)
        await store.stop()
    }

    func testIndependentReferenceRepeatKeepsItsFileAndDoesNotUseTheDiskEndpoint() async throws {
        let store = try await makeStore()
        store.engineCapabilities = ["independent-folder-duplicates-v1"]
        let folder = "/OutsideScan", file = folder + "/Reference.pdf"
        store.duplicateChoices.independentFolder = folder
        let first = expectation(description: "First owned search ready")
        let firstSubscription = store.folderDuplicateSearch.$phase.sink { if $0.ready != nil { first.fulfill() } }
        await store.findDuplicates(minSize: 0, referencePath: file)
        await fulfillment(of: [first], timeout: 3)
        firstSubscription.cancel()
        let firstID = try XCTUnwrap(store.folderDuplicateSearch.phase.ready?.id)
        store.folderDuplicateSearch.invalidate()
        let actions = store.duplicateSearchActions(minimum: 100)
        XCTAssertEqual(actions.title, "Search with options")
        let ready = expectation(description: "Owned result returned")
        let subscription = store.folderDuplicateSearch.$phase.sink {
            if let result = $0.ready, result.id != firstID { ready.fulfill() }
        }
        await store.runDuplicateSearch(try XCTUnwrap(actions.repeatLast))
        await fulfillment(of: [ready], timeout: 3)
        subscription.cancel()
        let sent = await DesktopTransport.shared.lastFolderDuplicateRequest()
        XCTAssertEqual(sent?.path, folder)
        XCTAssertEqual(sent?.referencePath, file)
        XCTAssertNil(sent?.minSize)
        let diskSearches = await DesktopTransport.shared.count("duplicates")
        XCTAssertEqual(diskSearches, 0)
        await store.stop()
    }

    func testSavedThresholdAndBothActionsFitBesideTheNativeComparison() throws {
        let suite = "duplicate-search-actions-" + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(10, forKey: "duplicates.minimum")
        let store = try OverviewFixture.store()
        store.section = .duplicates
        store.engineCapabilities = ["duplicate-reference-search-v1"]
        let savedFolder = "/SampleDisk/Original delivery for the North Harbour projection and exhibition archive, winter edition"
        let currentFolder = "/SampleDisk/Current working exports for the North Harbour projection and exhibition archive, summer edition"
        store.duplicateChoices.scopeRoot = "/SampleDisk"
        store.duplicateChoices.scopePath = currentFolder
        let group = DuplicateGroup(size: 4_000_000, copies: [
            .init(path: savedFolder + "/Originals/Landscape.png"),
            .init(path: savedFolder + "/Copies/Landscape.png")])
        store.duplicates = .init(result: .init(root: savedFolder, time: "2026-11-16T12:00:00Z", groups: [group], minSize: 1 << 20))
        for reference in [nil, currentFolder + "/Exhibition Projector Test and Calibration sequence from the final archive — session notes.pdf"] {
            store.duplicateChoices.referenceRoot = "/SampleDisk"
            store.duplicateChoices.referencePath = reference
            XCTAssertTrue(store.duplicateSearchActions(minimum: 10).optionsDiffer)
            XCTAssertNotNil(store.duplicateSearchActions(minimum: 10).current)
            for (width, dark) in [(900.0, true), (1112.0, false)] {
                let (host, window) = AppLibraryFixture.mount(ExactDuplicatesView(store: store)
                    .defaultAppStorage(defaults).font(EbbTheme.body).buttonStyle(EbbButtonStyle())
                    .environment(\.colorScheme, dark ? .dark : .light)
                    .background(EbbTheme.paper), size: .init(width: width, height: 638))
                defer { window.contentView = nil }
                window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
                host.layoutSubtreeIfNeeded()
                let labels = ["1 MiB minimum", "Repeat last search", "Search with options", "Last search", "Use disk scan", reference == nil ? "At least" : "One file"]
                let scope = try RenderedViewText.frames(in: host, labels: labels)
                for label in labels { XCTAssertTrue(host.bounds.contains(try XCTUnwrap(scope[label], label)), label) }
                let threshold = try XCTUnwrap(scope["1 MiB minimum"])
                let repeatAction = try XCTUnwrap(scope["Repeat last search"])
                XCTAssertLessThan(threshold.maxX, repeatAction.minX)
                XCTAssertEqual(threshold.midY, repeatAction.midY, accuracy: 3)
                XCTAssertLessThan(try XCTUnwrap(scope["Use disk scan"]).maxX, try XCTUnwrap(scope["Search with options"]).minX)
            }
        }
    }

    private func makeStore() async throws -> EbbStore {
        await DesktopTransport.shared.reset()
        let store = try OverviewFixture.store()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [DesktopURLProtocol.self]
        let address = try XCTUnwrap(URL(string: "http://127.0.0.1:47340/api/v1"))
        store.connection = .ready(try EbbClient(baseURL: address, token: "duplicate-search-actions", session: URLSession(configuration: configuration)))
        store.section = .duplicates
        return store
    }
}
