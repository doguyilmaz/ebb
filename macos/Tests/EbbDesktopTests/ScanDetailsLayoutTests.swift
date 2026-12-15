import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class ScanDetailsLayoutTests: XCTestCase {
    func testUnreadAndOnlineOnlyCoverageRemainDistinctInScanDetails() throws {
        let root = "/Volumes/Studio Drive/Client delivery and working documents"
        let json = #"{"id":"coverage","time":"2026-11-14T12:00:00Z","root":""# + root
            + #"","used":0,"free":0,"scanned":0,"elapsed":0,"dirs":21,"files":420,"onlineOnly":{"files":0,"folders":1},"readCoverage":{"skipped":1,"earlier":false}}"#
        let meta = try JSONDecoder().decode(Meta.self, from: Data(json.utf8))
        let summary = ScanSummary(meta)
        XCTAssertEqual(summary.title, "Scan finished")
        XCTAssertEqual(summary.readIssues?.count, "1 read issue")
        XCTAssertEqual(summary.onlineOnly?.counts, "1 folder")
        let previous = ScanSummary(Meta(id: "prior", time: meta.time, root: root, incremental: true,
            changed: 2, readCoverage: ScanReadCoverage(skipped: 0, earlier: true)))
        XCTAssertNil(previous.readIssues?.count)
        XCTAssertTrue(try XCTUnwrap(previous.readIssues?.explanation).contains("Earlier reads"))

        let store = EbbStore()
        store.status = Status(version: "0.8.447", scan: ScanState(running: false), last: meta,
            defaultRoot: root, fullDiskAccess: true, access: Access(kind: "app"), askAvailable: false, sandboxed: true)
        for scheme in [ColorScheme.light, .dark] {
            let appearance = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)
            let details = ScanDetailsView(store: store, root: root, chooseLocation: {})
                .background(EbbTheme.paper).environment(\.colorScheme, scheme)
            let (host, window) = AppLibraryFixture.mount(details, size: NSHostingView(rootView: details).fittingSize,
                appearance: appearance)
            defer { window.contentView = nil }
            let labels = ["Couldn't read everything", "1 read issue", "Online-only", "1 folder", "Check for changes"]
            let frames = try RenderedViewText.frames(in: host, labels: labels)
            for label in labels {
                XCTAssertTrue(host.bounds.insetBy(dx: -1, dy: -1).contains(try XCTUnwrap(frames[label], label)))
            }
            let header = DashboardScanHeader(snapshot: meta, showsSavedScan: false, canChooseLocation: true)
                .background(EbbTheme.paper).environment(\.colorScheme, scheme)
            let (headerHost, headerWindow) = AppLibraryFixture.mount(header, size: CGSize(width: 440, height: 72),
                appearance: appearance)
            defer { headerWindow.contentView = nil }
            let headerLabels = ["Limited coverage", "Client delivery", "scanned"]
            let headerFrames = try RenderedViewText.frames(in: headerHost, labels: headerLabels)
            for label in headerLabels {
                XCTAssertTrue(headerHost.bounds.insetBy(dx: -1, dy: -1).contains(try XCTUnwrap(headerFrames[label], label)))
            }
        }
    }

    func testOnlineOnlyEvidenceShowsLocalCoverageAndKeepsTheScanActionVisible() throws {
        let store = EbbStore()
        let root = "/Volumes/Studio Drive/Editorial Archive/Client delivery and working documents"
        let json = #"{"id":"coverage","time":"2026-11-14T12:00:00Z","root":""# + root + #"","used":0,"free":0,"scanned":0,"elapsed":0,"dirs":21,"files":420,"onlineOnly":{"files":12,"folders":1}}"#
        let meta = try JSONDecoder().decode(Meta.self, from: Data(json.utf8))
        store.status = Status(version: "0.8.432", scan: ScanState(running: false), last: meta,
            defaultRoot: root, fullDiskAccess: true, access: Access(kind: "app"), askAvailable: false, sandboxed: true)
        let endpoint = try XCTUnwrap(URL(string: "http://127.0.0.1:47439/api/v1"))
        store.connection = .ready(try EbbClient(baseURL: endpoint, token: "scan-coverage-layout"))

        XCTAssertEqual(ScanSummary(meta).onlineOnly?.counts, "12 files · 1 folder")
        for scheme in [ColorScheme.light, .dark] {
            let appearance = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)
            let details = ScanDetailsView(store: store, root: root, chooseLocation: {})
                .background(EbbTheme.paper).environment(\.colorScheme, scheme)
            let size = NSHostingView(rootView: details).fittingSize
            XCTAssertEqual(size.width, 360, accuracy: 1)
            let (host, window) = AppLibraryFixture.mount(details, size: size, appearance: appearance)
            defer { window.contentView = nil }
            let labels = ["Online-only", "12 files", "1 folder", "local disk use", "Check for changes"]
            let frames = try RenderedViewText.frames(in: host, labels: labels)
            for label in labels {
                XCTAssertTrue(host.bounds.insetBy(dx: -1, dy: -1).contains(try XCTUnwrap(frames[label], label)))
            }
            let (header, headerWindow) = AppLibraryFixture.mount(WorkspaceContextBar(store: store)
                .background(EbbTheme.paper).environment(\.colorScheme, scheme),
                size: CGSize(width: 400, height: 52), appearance: appearance)
            defer { headerWindow.contentView = nil }
            let bar = try RenderedViewText.frames(in: header, labels: ["Online-only items", "Client delivery"])
            XCTAssertNotNil(bar["Online-only items"])
            XCTAssertNotNil(bar["Client delivery"])
        }
    }

    func testScanOutcomesNameTheAttemptedLocationAndLabelTheSavedCheck() throws {
        let store = EbbStore()
        let saved = "/Volumes/Studio Drive"
        let rejected = "/Volumes/Travel Vault"
        store.status = Status(version: "0.8.12", scan: ScanState(running: false),
            last: Meta(id: "layout", time: "2026-11-14T12:00:00Z", root: saved, rootIdentity: "saved-id"),
            defaultRoot: saved, fullDiskAccess: true, access: Access(kind: "app"), askAvailable: false, sandboxed: true)
        let endpoint = try XCTUnwrap(URL(string: "http://127.0.0.1:47439/api/v1"))
        store.connection = .ready(try EbbClient(baseURL: endpoint, token: "scan-location-layout"))
        store.engineCapabilities.insert("bound-scan-update-v1")
        let outcomes: [(ScanNotice?, String, String)] = [
            (.locationUnavailable(rejected, failure: .identityUnavailable), "Disk identity unavailable", "verifiable identity"),
            (.unconfirmed(.changes, root: rejected), "Change check unconfirmed", "ebb received no new result"),
            (nil, "Scan stopped", "Your previous completed scan")
        ]
        for (notice, title, detail) in outcomes {
            if notice == nil {
                let baseline = try XCTUnwrap(store.status)
                store.accept(Status(version: baseline.version, scan: ScanState(running: false, stopped: true, root: rejected),
                    last: baseline.last, defaultRoot: saved, fullDiskAccess: true, access: baseline.access,
                    askAvailable: false, sandboxed: true))
            }
            store.liveScan.notice = notice
            for scheme in [ColorScheme.light, .dark] {
                let appearance = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)
                let bar = WorkspaceContextBar(store: store).background(EbbTheme.paper).environment(\.colorScheme, scheme)
                let (header, window) = AppLibraryFixture.mount(bar, size: CGSize(width: 400, height: 52), appearance: appearance)
                defer { window.contentView = nil }
                let status = try RenderedViewText.frames(in: header,
                    labels: ["Travel Vault", "Studio Drive", title])
                XCTAssertNotNil(status["Travel Vault"])
                XCTAssertNil(status["Studio Drive"])
                XCTAssertNotNil(status[title])

                let details = ScanDetailsView(store: store, root: rejected, chooseLocation: {})
                    .background(EbbTheme.paper).environment(\.colorScheme, scheme)
                let (inspector, inspectorWindow) = AppLibraryFixture.mount(details,
                    size: NSHostingView(rootView: details).fittingSize, appearance: appearance)
                defer { inspectorWindow.contentView = nil }
                let actions = try RenderedViewText.frames(in: inspector, labels: ["Travel Vault", "Check saved location", detail])
                for label in ["Travel Vault", "Check saved location", detail] {
                    XCTAssertTrue(inspector.bounds.contains(try XCTUnwrap(actions[label], label)))
                }
            }
        }
    }

    func testUnavailableLocationKeepsItsPathAndRecoveryVisibleInBothAppearances() throws {
        let store = EbbStore()
        let root = "/Volumes/Studio Drive"
        store.status = Status(version: "0.8.12", scan: ScanState(running: false), last: Meta(id: "layout", time: "2026-11-14T12:00:00Z", root: root, rootIdentity: "saved-id"), defaultRoot: root, fullDiskAccess: true, access: Access(kind: "app"), askAvailable: false, sandboxed: true)
        store.liveScan.notice = .locationUnavailable("/Volumes/Travel Vault")
        for scheme in [ColorScheme.light, .dark] {
            let view = ScanDetailsView(store: store, root: root, chooseLocation: {})
                .environment(\.colorScheme, scheme)
                .background(Color(nsColor: .windowBackgroundColor))
            let fittingSize = NSHostingView(rootView: view).fittingSize
            let (host, window) = AppLibraryFixture.mount(view, size: fittingSize)
            defer { window.contentView = nil }
            let labels = ["Scan location unavailable", "Travel Vault", "Choose a location", "Scan saved location"]
            let frames = try RenderedViewText.frames(in: host, labels: labels)
            for label in labels {
                let frame = try XCTUnwrap(frames[label], label)
                XCTAssertTrue(host.bounds.insetBy(dx: -1, dy: -1).contains(frame), label)
            }
        }
    }

    func testSavedLocationDiagnosisKeepsRecoveryVisibleInBothAppearances() throws {
        let store = EbbStore()
        let root = "/Volumes/Studio Drive/Client Projects"
        store.status = Status(version: "0.8.12", scan: ScanState(running: false),
            last: Meta(id: "layout", time: "2026-11-14T12:00:00Z", root: root, rootIdentity: "saved-id"),
            defaultRoot: root, fullDiskAccess: true, access: Access(kind: "app"), askAvailable: false, sandboxed: true)
        store.engineCapabilities.insert("bound-scan-root-v1")
        for (failure, advice) in [(ScanLocationFailure.onlineOnly, "Download this folder in Finder"),
                                  (.identityUnavailable, "Reconnect the original disk"),
                                  (.accessDenied, "Check access to this location")] {
            store.liveScan.savedLocationIssue = .diagnosed(root, failure)
            for scheme in [ColorScheme.light, .dark] {
                let details = ScanDetailsView(store: store, root: root, chooseLocation: {})
                    .background(EbbTheme.paper).environment(\.colorScheme, scheme)
                let size = NSHostingView(rootView: details).fittingSize
                let (host, window) = AppLibraryFixture.mount(details, size: size,
                    appearance: NSAppearance(named: scheme == .dark ? .darkAqua : .aqua))
                defer { window.contentView = nil }
                XCTAssertEqual(size.width, 360, accuracy: 1)
                let labels = ["Client Projects", failure.title, advice, "Check connection", "Choose a location"]
                let frames = try RenderedViewText.frames(in: host, labels: labels + ["Scan saved location"])
                for label in labels {
                    XCTAssertTrue(host.bounds.insetBy(dx: -1, dy: -1).contains(try XCTUnwrap(frames[label], label)))
                }
                XCTAssertNil(frames["Scan saved location"])
            }
        }
    }

    func testChangeCheckDescriptionFitsItsNativePopoverInBothAppearances() throws {
        let store = EbbStore()
        let root = "/Volumes/Studio Drive/Projects and creative work/SampleDisk"
        store.status = Status(version: "0.8.12", scan: ScanState(running: false), last: Meta(id: "layout", time: "2026-11-14T12:00:00Z", root: root, files: 42, incremental: true, changed: 0), defaultRoot: root, fullDiskAccess: true, access: Access(kind: "app"), askAvailable: false, sandboxed: true)
        for (name, scheme) in [("light", ColorScheme.light), ("dark", ColorScheme.dark)] {
            let host = NSHostingView(rootView: ScanDetailsView(store: store, root: root, chooseLocation: {}).environment(\.colorScheme, scheme).background(Color(nsColor: .windowBackgroundColor)))
            let size = host.fittingSize
            XCTAssertEqual(size.width, 360, accuracy: 1)
            XCTAssertGreaterThan(size.height, 200)
            XCTAssertLessThan(size.height, 540, "The fixed-width native popover must keep its action and explanation visible.")
            host.frame = CGRect(origin: .zero, size: size)
            let window = NSWindow(contentRect: host.bounds, styleMask: [.borderless], backing: .buffered, defer: false)
            window.appearance = NSAppearance(named: name == "dark" ? .darkAqua : .aqua)
            window.contentView = host
            defer { window.contentView = nil }
            window.layoutIfNeeded()
            host.layoutSubtreeIfNeeded()
            if let directory = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] {
                let rep = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                host.cacheDisplay(in: host.bounds, to: rep)
                let data = try XCTUnwrap(rep.representation(using: .png, properties: [:]))
                try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
                try data.write(to: URL(fileURLWithPath: directory).appendingPathComponent("scan-details-\(name).png"))
            }
        }
    }

    func testCloudAndExternalScanDetailsShowLocalDiskUseAndRemoteProtection() throws {
        let root = "/Volumes/Studio Archive/Client Delivery/2026/Q4/RAW Exports/Project Alpha/Render Cache/Nested Subfolder/Final"
        let mixedMeta = Meta(
            id: "cloud-mixed",
            time: "2026-11-14T12:00:00Z",
            root: root,
            used: 770_000_000_000,
            free: 230_000_000_000,
            scanned: 48_000_000_000,
            elapsed: 12,
            dirs: 34,
            files: 420,
            onlineOnly: ScanOnlineOnly(files: 12, folders: 1)
        )
        let filesOnlyMeta = Meta(
            id: "cloud-files-only",
            time: "2026-11-14T12:00:00Z",
            root: root,
            used: 770_000_000_000,
            free: 230_000_000_000,
            scanned: 48_000_000_000,
            elapsed: 8,
            dirs: 12,
            files: 84,
            onlineOnly: ScanOnlineOnly(files: 5, folders: 0)
        )

        for scheme in [ColorScheme.light, .dark] {
            let appearance = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)
            let store = EbbStore()
            store.status = Status(version: "0.8.447", scan: ScanState(running: false), last: mixedMeta,
                defaultRoot: root, fullDiskAccess: true, access: Access(kind: "app"), askAvailable: false, sandboxed: true)

            let mixedView = ScanDetailsView(store: store, root: root, chooseLocation: {})
                .background(EbbTheme.paper).environment(\.colorScheme, scheme)
            let mixedSize = NSHostingView(rootView: mixedView).fittingSize
            XCTAssertEqual(mixedSize.width, 360, accuracy: 1)
            XCTAssertLessThan(mixedSize.height, 540)
            let (mixedHost, mixedWindow) = AppLibraryFixture.mount(mixedView, size: mixedSize, appearance: appearance)
            defer { mixedWindow.contentView = nil }
            let mixedLabels = ["48 GB local disk use", "free on disk", "Online-only", "12 files", "1 folder",
                               "skipped without downloading", "Cleanup keeps these items in place", "Check for changes"]
            let mixedFrames = try RenderedViewText.frames(in: mixedHost, labels: mixedLabels, retryMissing: true)
            for label in mixedLabels {
                XCTAssertTrue(mixedHost.bounds.insetBy(dx: -1, dy: -1).contains(try XCTUnwrap(mixedFrames[label], label)), label)
            }

            store.status = Status(version: "0.8.447", scan: ScanState(running: false), last: filesOnlyMeta,
                defaultRoot: root, fullDiskAccess: true, access: Access(kind: "app"), askAvailable: false, sandboxed: true)
            let filesOnlyView = ScanDetailsView(store: store, root: root, chooseLocation: {})
                .background(EbbTheme.paper).environment(\.colorScheme, scheme)
            let filesOnlySize = NSHostingView(rootView: filesOnlyView).fittingSize
            XCTAssertEqual(filesOnlySize.width, 360, accuracy: 1)
            XCTAssertLessThan(filesOnlySize.height, 540)
            let (filesOnlyHost, filesOnlyWindow) = AppLibraryFixture.mount(filesOnlyView, size: filesOnlySize, appearance: appearance)
            defer { filesOnlyWindow.contentView = nil }
            let filesOnlyLabels = ["48 GB local disk use", "free on disk", "5 files",
                                   "0 B and are not downloaded", "Cleanup keeps these items in place", "Check for changes"]
            let filesOnlyFrames = try RenderedViewText.frames(in: filesOnlyHost, labels: filesOnlyLabels, retryMissing: true)
            for label in filesOnlyLabels {
                XCTAssertTrue(filesOnlyHost.bounds.insetBy(dx: -1, dy: -1).contains(try XCTUnwrap(filesOnlyFrames[label], label)), label)
            }
        }
    }
}
