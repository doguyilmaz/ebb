import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class StoragePickerLayoutTests: XCTestCase {
    func testRegisteredDropboxFolderShowsItsSourceAndCleanupBoundary() throws {
        let folder = ["name": "Deliveries", "path": "/Users/Fixture/Studio/Deliveries", "origin": "dropbox-account",
                      "state": "observed", "observation": ["identity": "1:2", "nativeSyncRoot": false], "cleanupProtected": true] as [String: Any]
        let data = try JSONSerialization.data(withJSONObject: ["checkedAt": "2026-12-04T00:00:00Z", "disks": [],
                                                                "folders": [folder], "issues": [], "truncated": false])
        let catalog = try JSONDecoder().decode(StorageLocationCatalog.self, from: data)
        let selected = try XCTUnwrap(catalog.folders.first)
        let labels = ["Deliveries", "Cleanup keeps files here", "Dropbox lists this folder"]
        for (scheme, appearance) in [(ColorScheme.light, NSAppearance.Name.aqua), (.dark, .darkAqua)] {
            let panel = StoragePickerPanel(phase: .ready(catalog, legacy: false), selectedID: .constant("folder:" + selected.path),
                checking: false, actionMessage: nil, busy: false, refresh: {}, cancel: {}, chooseFolder: {}, scan: {})
                .environment(\.colorScheme, scheme)
            let (host, window) = AppLibraryFixture.mount(panel, size: CGSize(width: 740, height: 548),
                appearance: NSAppearance(named: appearance))
            defer { window.contentView = nil }
            let frames = try RenderedViewText.frames(in: host, labels: labels, retryMissing: true)
            for label in labels {
                XCTAssertTrue(host.bounds.contains(try XCTUnwrap(frames[label], label)))
            }
        }
    }

    func testPickerKeepsTheSavedSourceAndFooterWhileItsReadAccessReturns() async throws {
        let token = "ebb.saved-picker.\(UUID())"
        let transport = ReviewFixtureTransport.shared
        await transport.register(token, reviews: [])
        await transport.respondWith(token, path: "/storage/locations", data: try StoragePickerFixture.data())
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ReviewURLProtocol.self]
        let session = URLSession(configuration: configuration)
        addTeardownBlock { session.invalidateAndCancel(); await transport.unregister(token) }
        let client = try EbbClient(baseURL: XCTUnwrap(URL(string: "http://127.0.0.1:47439/api/v1")), token: token, session: session)
        let root = "/Volumes/Archive Workspace/Studio originals"
        let saved = Meta(id: "saved-fixture", time: "2026-11-28T01:00:00Z", root: root, rootIdentity: "verified-fixture")
        let labels = ["Studio originals", "Scan location disconnected", "Check connection", "Original location verified",
                      "Back to saved scan", "Cancel", "Scan location"]
        for (scheme, appearance) in [(ColorScheme.light, NSAppearance.Name.aqua), (.dark, .darkAqua)] {
            let store = EbbStore()
            store.connection = .ready(client)
            store.engineCapabilities.insert("bound-scan-root-v1")
            store.status = Status(version: "0.8.606", scan: .init(running: false), last: saved, defaultRoot: "/",
                                  fullDiskAccess: true, access: Access(kind: "app"), askAvailable: false, sandboxed: true)
            store.liveScan.savedLocationIssue = .unmounted(root)
            store.showStoragePicker = true
            let (host, window) = AppLibraryFixture.mount(StorageLocationPicker(store: store).environment(\.colorScheme, scheme),
                size: CGSize(width: 740, height: 548), appearance: NSAppearance(named: appearance))
            defer { window.contentView = nil }
            let disconnected = try RenderedViewText.frames(in: host, labels: labels)
            for label in ["Studio originals", "Scan location disconnected", "Check connection", "Back to saved scan"] {
                XCTAssertNotNil(disconnected[label], label)
            }
            let frame = window.frame
            await transport.respondWith(token, method: "POST", path: "/storage/selection",
                data: try JSONSerialization.data(withJSONObject: ["path": root, "identity": "verified-fixture", "readable": true]))
            store.recheckSavedLocation()
            await (try XCTUnwrap(store.savedLocationCheck)).value
            await Task.yield()
            host.layoutSubtreeIfNeeded()
            let recovered = try RenderedViewText.frames(in: host, labels: labels)
            XCTAssertNotNil(recovered["Original location verified"])
            XCTAssertNotNil(recovered["Back to saved scan"])
            XCTAssertNil(recovered["Check connection"])
            XCTAssertEqual(store.status?.last, saved)
            XCTAssertTrue(store.showStoragePicker)
            XCTAssertNil(store.pendingStorageAction)
            XCTAssertEqual(window.frame, frame)
            for label in ["Cancel", "Scan location"] {
                XCTAssertEqual(try XCTUnwrap(disconnected[label]).midY, try XCTUnwrap(recovered[label]).midY, accuracy: 1)
            }
            await store.stop()
        }
        let writes = await transport.writes(token)
        XCTAssertEqual(writes, ["selection", "selection"])
    }

    func testSourceFilterRetiresHiddenSelectionAndKeepsTheFooterInPlace() async throws {
        let token = "ebb.storage-scope.\(UUID())"
        let transport = ReviewFixtureTransport.shared
        await transport.register(token, reviews: [])
        await transport.respondWith(token, path: "/storage/locations", data: try StoragePickerFixture.data(count: 24, cleanupProtected: true))
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ReviewURLProtocol.self]
        let session = URLSession(configuration: configuration)
        let address = try XCTUnwrap(URL(string: "http://127.0.0.1:47439/api/v1"))
        let client = try EbbClient(baseURL: address, token: token, session: session)
        addTeardownBlock { session.invalidateAndCancel(); await transport.unregister(token) }
        for scheme in [ColorScheme.light, .dark] {
            let state = StoragePickerState()
            await state.load(client: client)
            let disk = try XCTUnwrap(state.phase.sources.first { $0.path == "/Volumes/Studio Archive" })
            let identity = try XCTUnwrap(disk.rootIdentity)
            let capture = try JSONSerialization.data(withJSONObject: ["readable": true, "path": disk.path, "identity": identity])
            await transport.respondWith(token, method: "POST", path: "/storage/selection", data: capture)
            state.selectedID = disk.id
            await state.inspectSelection(client: client)
            let oldAttempt = try XCTUnwrap(state.scanAttempt(client: client))

            func panel() -> some View {
                StoragePickerPanel(phase: state.phase, selectedID: Binding(get: { state.selectedID }, set: { state.selectedID = $0 }),
                    checking: false, selectionReady: state.prepared != nil,
                    actionMessage: nil, busy: false, refresh: {}, cancel: {}, chooseFolder: {},
                    chooseSyncedFolder: {}, scan: { XCTFail("Changing a filter must not start a scan") },
                    scopeSelection: Binding(get: { state.scope }, set: { state.scope = $0 }))
                    .environment(\.colorScheme, scheme)
            }
            let (host, window) = AppLibraryFixture.mount(panel(), size: CGSize(width: 740, height: 548),
                appearance: NSAppearance(named: scheme == .dark ? .darkAqua : .aqua))
            defer { window.contentView = nil }
            XCTAssertFalse(AppLibraryFixture.views(host).contains { $0 is NSSegmentedControl })
            let labels = ["Studio Archive", "Cloud folder 1", "Where should we look", "Scan location", "Cancel"]
            let before = try RenderedViewText.frames(in: host, labels: labels)
            XCTAssertNotNil(before["Studio Archive"])
            let frame = window.frame
            state.scope = .cloud
            host.rootView = AnyView(panel().frame(width: 740, height: 548))
            host.layoutSubtreeIfNeeded()
            let cloud = try RenderedViewText.frames(in: host, labels: labels)
            XCTAssertNil(state.selectedID)
            XCTAssertNil(state.scanAttempt(client: client))
            let retired = await state.confirmSelection(oldAttempt)
            XCTAssertNil(retired)
            XCTAssertNil(cloud["Studio Archive"])
            XCTAssertNotNil(cloud["Cloud folder 1"])
            XCTAssertNotNil(cloud["Where should we look"])
            XCTAssertEqual(window.frame, frame)
            for action in ["Scan location", "Cancel"] {
                XCTAssertEqual(try XCTUnwrap(before[action]).midY, try XCTUnwrap(cloud[action]).midY, accuracy: 2)
            }

            state.scope = .disks
            host.rootView = AnyView(panel().frame(width: 740, height: 548))
            host.layoutSubtreeIfNeeded()
            let disks = try RenderedViewText.frames(in: host, labels: labels)
            XCTAssertNotNil(disks["Studio Archive"])
            XCTAssertNil(disks["Cloud folder 1"])
            XCTAssertNil(state.selectedID)
        }
        let writes = await transport.writes(token)
        XCTAssertEqual(writes, ["selection", "selection"])
    }

    func testAnOpenPickerListsANewlyMountedDiskWithoutStartingAScan() async throws {
        let token = "ebb.storage-live-mount.\(UUID())"
        let transport = ReviewFixtureTransport.shared
        await transport.register(token, reviews: [])
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ReviewURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let address = try XCTUnwrap(URL(string: "http://127.0.0.1:47439/api/v1"))
        let store = EbbStore()
        store.connection = .ready(try EbbClient(baseURL: address, token: token, session: session))
        await transport.respondWith(token, path: "/storage/locations", data: try StoragePickerFixture.data(count: 0, includeExternalDisk: false))
        let (host, window) = AppLibraryFixture.mount(StorageLocationPicker(store: store), size: CGSize(width: 740, height: 548))
        defer { window.contentView = nil }

        func waitForLabel(_ label: String) async throws -> [String: CGRect] {
            let deadline = ProcessInfo.processInfo.systemUptime + 2
            repeat {
                host.layoutSubtreeIfNeeded()
                let labels = try RenderedViewText.frames(in: host, labels: ["Locations loaded", "Studio Archive", "Scan location", "Cancel"])
                if labels[label] != nil { return labels }
                try await Task.sleep(nanoseconds: 20_000_000)
            } while ProcessInfo.processInfo.systemUptime < deadline
            return [:]
        }

        let initial = try await waitForLabel("Locations loaded")
        XCTAssertNotNil(initial["Locations loaded"])
        XCTAssertNil(initial["Studio Archive"])
        let frame = window.frame
        await transport.respondWith(token, path: "/storage/locations", data: try StoragePickerFixture.data(count: 0))
        NSWorkspace.shared.notificationCenter.post(name: NSWorkspace.didMountNotification, object: nil,
            userInfo: [NSWorkspace.volumeURLUserInfoKey: URL(fileURLWithPath: "/Volumes/Studio Archive")])
        let updated = try await waitForLabel("Studio Archive")
        XCTAssertNotNil(updated["Studio Archive"], "The open picker needs to list the new disk")
        XCTAssertEqual(window.frame, frame)
        if let before = initial["Cancel"], let after = updated["Cancel"] {
            XCTAssertEqual(before.midY, after.midY, accuracy: 1)
        }
        let requests = await transport.requests(token)
        XCTAssertEqual(requests.map(\.path), ["/api/v1/storage/locations", "/api/v1/storage/locations"])
        XCTAssertTrue(requests.allSatisfy { $0.method == "GET" })
        XCTAssertNil(store.pendingStorageAction)
        await store.stop()
        await transport.unregister(token)
    }

    func testCustomFolderProtectionAccessoryFitsAndStartsUnchecked() throws {
        for appearance in [NSAppearance.Name.aqua, .darkAqua] {
            let accessory = ScanFolderProtectionView()
            accessory.appearance = NSAppearance(named: appearance)
            accessory.layoutSubtreeIfNeeded()

            let checkbox = try XCTUnwrap(accessory.arrangedSubviews.first as? NSButton)
            let hint = try XCTUnwrap(accessory.arrangedSubviews.last as? NSTextField)
            XCTAssertEqual(checkbox.title, "Keep this folder out of cleanup")
            XCTAssertTrue(hint.stringValue.contains("Settings → Protection"))
            XCTAssertGreaterThan(accessory.bounds.width, 0)
            XCTAssertGreaterThan(hint.frame.width, 0)
            let checkboxBounds = accessory.convert(checkbox.bounds, from: checkbox)
            let hintBounds = accessory.convert(hint.bounds, from: hint)
            XCTAssertTrue(accessory.bounds.contains(checkboxBounds), "\(accessory.bounds) does not contain \(checkboxBounds)")
            XCTAssertTrue(accessory.bounds.contains(hintBounds), "\(accessory.bounds) does not contain \(hintBounds)")
            XCTAssertFalse(checkboxBounds.intersects(hintBounds))
            XCTAssertFalse(accessory.keepsFolder)
            checkbox.performClick(nil)
            XCTAssertTrue(accessory.keepsFolder)
        }
    }

    func testSyncedFolderChoiceFitsBesideTheOtherActionsInBothAppearances() throws {
        let catalog = try StoragePickerFixture.catalog(cleanupProtected: true)
        for scheme in [ColorScheme.light, .dark] {
            let view = StoragePickerPanel(phase: .ready(catalog, legacy: false), selectedID: .constant(nil),
                checking: false, actionMessage: nil, busy: false, refresh: {}, cancel: {},
                chooseFolder: { XCTFail("Rendering must not open Finder") },
                chooseSyncedFolder: { XCTFail("Rendering must not open Finder") }, scan: { XCTFail("Rendering must not start a scan") })
                .environment(\.colorScheme, scheme)
            let (host, window) = AppLibraryFixture.mount(view, size: CGSize(width: 740, height: 548),
                appearance: NSAppearance(named: scheme == .dark ? .darkAqua : .aqua))
            defer { window.contentView = nil }
            let labels = ["Choose folder", "Choose synced folder", "Cancel", "Scan location"]
            let footer = CGRect(x: 0, y: host.isFlipped ? 470 : 0, width: 740, height: 78)
            let frames = try RenderedViewText.frames(in: host, labels: labels, region: footer)
            let buttons = try labels.map { try XCTUnwrap(frames[$0], $0) }
            for button in buttons {
                XCTAssertTrue(host.bounds.contains(button))
                XCTAssertEqual(button.midY, buttons[0].midY, accuracy: 3)
            }
            for (left, right) in zip(buttons, buttons.dropFirst()) { XCTAssertLessThan(left.maxX, right.minX) }
            if let directory = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] {
                let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                host.cacheDisplay(in: host.bounds, to: bitmap)
                let url = URL(fileURLWithPath: directory).appendingPathComponent("synced-folder-\(scheme == .dark ? "dark" : "light").png")
                try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: url)
            }
        }
    }

    func testLongLocationListReachesItsLastRowWithoutMovingActions() throws {
        let catalog = try StoragePickerFixture.catalog(count: 80)
        func panel(_ phase: StoragePickerPhase) -> StoragePickerPanel {
            StoragePickerPanel(phase: phase, selectedID: .constant(nil), checking: false,
                actionMessage: nil, busy: false, refresh: {}, cancel: {}, chooseFolder: {}, scan: {})
        }
        let (host, window) = AppLibraryFixture.mount(panel(.ready(catalog, legacy: false)), size: CGSize(width: 740, height: 548))
        defer { window.contentView = nil }
        let before = try RenderedViewText.frames(in: host, labels: ["Cancel"])
        let scroll = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? NSScrollView }.first)
        let document = try XCTUnwrap(scroll.documentView)
        XCTAssertGreaterThan(document.bounds.height, scroll.contentView.bounds.height)
        scroll.contentView.scroll(to: NSPoint(x: 0, y: document.bounds.height - scroll.contentView.bounds.height))
        scroll.reflectScrolledClipView(scroll.contentView)
        host.layoutSubtreeIfNeeded()
        let after = try RenderedViewText.frames(in: host, labels: ["Cloud folder 79", "Cancel"])
        let last = try XCTUnwrap(after["Cloud folder 79"])
        XCTAssertTrue(scroll.convert(scroll.bounds, to: host).contains(last))
        XCTAssertEqual(try XCTUnwrap(after["Cancel"]).minY, try XCTUnwrap(before["Cancel"]).minY, accuracy: 2)

        let offset = scroll.contentView.bounds.minY
        host.rootView = AnyView(panel(.retained(catalog, refreshError: "Location read failed.")).frame(width: 740, height: 548))
        host.layoutSubtreeIfNeeded()
        XCTAssertTrue(AppLibraryFixture.views(host).contains { $0 === scroll })
        XCTAssertEqual(scroll.contentView.bounds.minY, offset, accuracy: 1)
        let retained = try RenderedViewText.frames(in: host, labels: ["Cloud folder 79", "Cancel", "Showing the last location list"])
        XCTAssertNotNil(retained["Cloud folder 79"])
        XCTAssertNotNil(retained["Showing the last location list"])
        XCTAssertEqual(try XCTUnwrap(retained["Cancel"]).minY, try XCTUnwrap(before["Cancel"]).minY, accuracy: 2)
    }

    func testLoadingEmptyFailureAndLongSelectionsKeepPanelAndFooterFixed() throws {
        let catalog = try StoragePickerFixture.catalog(count: 80)
        let empty = StorageLocationCatalog(checkedAt: "", disks: [], folders: [], issues: [], truncated: false)
        for scheme in [ColorScheme.light, .dark] {
            func panel(_ phase: StoragePickerPhase, selection: String? = nil, checking: Bool = false, unmountedVolumes: Set<String> = []) -> some View {
                StoragePickerPanel(phase: phase, selectedID: .constant(selection), checking: checking, unmountedVolumes: unmountedVolumes,
                    actionMessage: nil, busy: false, refresh: {}, cancel: {}, chooseFolder: {}, scan: {})
                    .environment(\.colorScheme, scheme)
            }
            let (host, window) = AppLibraryFixture.mount(panel(.loading), size: CGSize(width: 740, height: 548))
            window.appearance = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)
            defer { window.contentView = nil }
            let stableLabels = ["Choose a scan location", "Cancel"]
            let reference = try RenderedViewText.frames(in: host, labels: stableLabels)
            let referenceFrames = try stableLabels.map { try XCTUnwrap(reference[$0]) }
            let referenceTops = try RenderedHeadingPixels.topEdges(in: host, headings: referenceFrames, minimumContrast: 0.2)
            let size = host.fittingSize
            let variants: [(String, StoragePickerPhase, String?, Bool, Set<String>)] = [
                ("empty", .ready(empty, legacy: false), nil, false, []),
                ("failed", .failed(String(repeating: "A detailed network error. ", count: 20)), nil, false, []),
                ("loaded", .ready(catalog, legacy: false), "folder:" + catalog.folders[0].path, false, []),
                ("retained", .retained(catalog, refreshError: "The location refresh timed out."), "folder:" + catalog.folders[0].path, false, []),
                ("checking", .ready(catalog, legacy: false), "disk:" + catalog.disks[0].path, true, []),
                ("placeholder", .ready(try StoragePickerFixture.catalog(state: "placeholder"), legacy: false), "folder:" + catalog.folders[0].path, false, []),
                ("offline", .disconnected, nil, false, []),
                ("ejected", .ready(catalog, legacy: false), "disk:" + catalog.disks[1].path, false, [catalog.disks[1].path])
            ]
            for (name, phase, selection, checking, unmountedVolumes) in variants {
                host.rootView = AnyView(panel(phase, selection: selection, checking: checking, unmountedVolumes: unmountedVolumes))
                host.layoutSubtreeIfNeeded()
                XCTAssertEqual(host.fittingSize, size, name)
                XCTAssertLessThanOrEqual(host.fittingSize.height, 548)
                let frames = try RenderedViewText.frames(in: host, labels: ["Choose a scan location", "Choose folder", "Cancel", "Disk disconnected"])
                if name == "ejected" { XCTAssertTrue(host.bounds.contains(try XCTUnwrap(frames["Disk disconnected"]))) }
                let stableFrames = try stableLabels.map { try XCTUnwrap(frames[$0], name + " " + $0) }
                let tops = try RenderedHeadingPixels.topEdges(in: host, headings: stableFrames, minimumContrast: 0.2)
                for index in stableLabels.indices {
                    XCTAssertTrue(host.bounds.contains(stableFrames[index]), name + " " + stableLabels[index])
                    XCTAssertEqual(tops[index], referenceTops[index], accuracy: 2, name + " " + stableLabels[index])
                }
                for scroll in AppLibraryFixture.views(host).compactMap({ $0 as? NSScrollView }) {
                    XCTAssertTrue(host.bounds.insetBy(dx: -1, dy: -1).contains(scroll.convert(scroll.bounds, to: host)), name)
                }
                if let directory = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] {
                    let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                    host.cacheDisplay(in: host.bounds, to: bitmap)
                    try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: directory).appendingPathComponent("storage-picker-\(name)-\(scheme).png"))
                }
            }
        }
    }

    func testCloudProtectionCopyRequiresEngineEvidenceAndFitsInThePicker() throws {
        let older = try XCTUnwrap(StoragePickerFixture.catalog().folders.first)
        let catalog = try StoragePickerFixture.catalog(cleanupProtected: true)
        let folder = try XCTUnwrap(catalog.folders.first)
        XCTAssertNil(older.cleanupProtected)
        XCTAssertFalse(StoragePickerSource.folder(older).explanation.contains("Cleanup keeps"))
        XCTAssertTrue(StoragePickerSource.folder(older).canScan)
        XCTAssertTrue(StoragePickerSource.folder(folder).canScan)

        for scheme in [ColorScheme.light, .dark] {
            let view = StoragePickerPanel(phase: .ready(catalog, legacy: false), selectedID: .constant("folder:" + folder.path),
                checking: false, actionMessage: nil, busy: false, refresh: {}, cancel: {}, chooseFolder: {}, scan: {})
                .environment(\.colorScheme, scheme)
            let (host, window) = AppLibraryFixture.mount(view, size: CGSize(width: 740, height: 548),
                appearance: NSAppearance(named: scheme == .dark ? .darkAqua : .aqua))
            defer { window.contentView = nil }
            let labels = ["Cleanup keeps files here", "Scan location"]
            let frames = try RenderedViewText.frames(in: host, labels: labels)
            for label in labels { XCTAssertTrue(host.bounds.contains(try XCTUnwrap(frames[label], label))) }
        }
    }

    func testReadOnlyDiskExplainsWhyCleanupKeepsFilesAndRetainsTheScanAction() throws {
        let catalog = try StoragePickerFixture.catalog(cleanupProtected: true)
        let writable = StoragePickerSource.disk(catalog.disks[0])
        let readOnly = StoragePickerSource.disk(catalog.disks[1])
        XCTAssertTrue(readOnly.canScan)

        for scheme in [ColorScheme.light, .dark] {
            func panel(_ selection: StoragePickerSource, unmounted: Set<String> = []) -> some View {
                StoragePickerPanel(phase: .ready(catalog, legacy: false), selectedID: .constant(selection.id),
                    checking: false, unmountedVolumes: unmounted, actionMessage: nil, busy: false,
                    refresh: {}, cancel: {}, chooseFolder: {}, scan: {})
                    .environment(\.colorScheme, scheme)
            }
            let (host, window) = AppLibraryFixture.mount(panel(writable), size: CGSize(width: 740, height: 548),
                appearance: NSAppearance(named: scheme == .dark ? .darkAqua : .aqua))
            defer { window.contentView = nil }
            let footer = ["Choose folder", "Cancel", "Scan location"]
            let before = try RenderedViewText.frames(in: host, labels: footer)
            host.rootView = AnyView(panel(readOnly).frame(width: 740, height: 548))
            host.layoutSubtreeIfNeeded()
            let after = try RenderedViewText.frames(in: host, labels: footer + ["Read only", "Cleanup keeps files here"])
            XCTAssertNotNil(after["Read only"])
            XCTAssertNotNil(after["Cleanup keeps files here"])
            for label in footer {
                let expected = try XCTUnwrap(before[label])
                let observed = try XCTUnwrap(after[label])
                XCTAssertEqual(observed.midX, expected.midX, accuracy: 2)
                XCTAssertEqual(observed.midY, expected.midY, accuracy: 2)
            }
            if let directory = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] {
                let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                host.cacheDisplay(in: host.bounds, to: bitmap)
                let out = URL(fileURLWithPath: directory).appendingPathComponent("read-only-picker-\(scheme).png")
                try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: out)
            }
            host.rootView = AnyView(panel(readOnly, unmounted: [readOnly.path]).frame(width: 740, height: 548))
            host.layoutSubtreeIfNeeded()
            let disconnected = try RenderedViewText.frames(in: host, labels: ["Disk disconnected", "Cleanup keeps files here"])
            XCTAssertNotNil(disconnected["Disk disconnected"])
            XCTAssertNil(disconnected["Cleanup keeps files here"])
        }
    }

    func testUnavailableFolderKeepsItsDetailsAndOffersAnInPlaceRefresh() throws {
        let catalog = try StoragePickerFixture.catalog(cleanupProtected: true)
        let folder = try XCTUnwrap(catalog.folders.first)
        let id = StoragePickerSource.folder(folder).id
        for scheme in [ColorScheme.light, .dark] {
            func panel(availability: StoragePickerAvailability? = nil) -> some View {
                StoragePickerPanel(phase: .ready(catalog, legacy: false), selectedID: .constant(id), checking: false,
                    unavailableLocations: availability.map { [id: $0] } ?? [:], actionMessage: nil, busy: false,
                    refresh: {}, cancel: {}, chooseFolder: {}, scan: {})
                .environment(\.colorScheme, scheme)
            }
            let (host, window) = AppLibraryFixture.mount(panel(), size: CGSize(width: 740, height: 548),
                appearance: NSAppearance(named: scheme == .dark ? .darkAqua : .aqua))
            defer { window.contentView = nil }
            let controls = ["Choose folder", "Cancel", "Scan location"]
            let before = try RenderedViewText.frames(in: host, labels: controls)
            let scanBefore = try RenderedHeadingPixels.topEdges(in: host,
                headings: [XCTUnwrap(before["Scan location"])], minimumContrast: 0.12)
            host.rootView = AnyView(panel(availability: .unavailable).frame(width: 740, height: 548))
            host.layoutSubtreeIfNeeded()
            let labels = ["Location unavailable", "available in Finder", "Refresh locations", "working documents"]
            let after = try RenderedViewText.frames(in: host, labels: controls + labels)
            for label in labels { XCTAssertTrue(host.bounds.contains(try XCTUnwrap(after[label], label))) }
            for label in controls.prefix(2) {
                XCTAssertEqual(try XCTUnwrap(after[label], label).midY, try XCTUnwrap(before[label], label).midY, accuracy: 1, label)
            }
            let scanAfter = try RenderedHeadingPixels.topEdges(in: host,
                headings: [XCTUnwrap(after["Scan location"])], minimumContrast: 0.12)
            XCTAssertEqual(scanAfter[0], scanBefore[0], accuracy: 1)
            if let directory = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] {
                let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                host.cacheDisplay(in: host.bounds, to: bitmap)
                try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(
                    to: URL(fileURLWithPath: directory).appendingPathComponent("storage-picker-unavailable-\(scheme).png"))
            }

            for (failure, advice) in [(ScanLocationFailure.onlineOnly, "Download this folder in Finder"),
                                      (.identityUnavailable, "verifiable identity"),
                                      (.accessDenied, "Check access to this location")] {
                host.rootView = AnyView(panel(availability: .diagnosed(failure)).frame(width: 740, height: 548))
                host.layoutSubtreeIfNeeded()
                let specific = try RenderedViewText.frames(in: host, labels: [failure.title, advice, "Choose folder"])
                XCTAssertNotNil(specific[failure.title], failure.title)
                XCTAssertTrue(host.bounds.contains(try XCTUnwrap(specific[advice], advice)))
                XCTAssertEqual(try XCTUnwrap(specific["Choose folder"]).midY,
                               try XCTUnwrap(before["Choose folder"]).midY, accuracy: 1)
            }
        }
    }

    func testMissingFolderKeepsItsLocationBesideTheLiveListAndTheFooterDoesNotMove() throws {
        let catalog = try StoragePickerFixture.catalog(count: 1, cleanupProtected: true)
        let absent = try StoragePickerFixture.catalog(count: 0, cleanupProtected: true)
        let folder = StoragePickerSource.folder(try XCTUnwrap(catalog.folders.first))
        let controls = ["Choose folder", "Cancel", "Scan location"]
        for scheme in [ColorScheme.light, .dark] {
            func panel(missing: Bool) -> some View {
                StoragePickerPanel(phase: .ready(missing ? absent : catalog, legacy: false), selectedID: .constant(folder.id),
                    checking: false, selectionReady: !missing, missingSelection: missing ? folder : nil,
                    actionMessage: nil, busy: false, refresh: {}, cancel: {}, chooseFolder: {}, scan: {
                        XCTFail("Presenting a disconnected folder cannot begin a scan")
                    }).environment(\.colorScheme, scheme)
            }
            let (host, window) = AppLibraryFixture.mount(panel(missing: false), size: CGSize(width: 740, height: 548),
                appearance: NSAppearance(named: scheme == .dark ? .darkAqua : .aqua))
            defer { window.contentView = nil }
            let before = try RenderedViewText.frames(in: host, labels: controls)
            host.rootView = AnyView(panel(missing: true).frame(width: 740, height: 548))
            host.layoutSubtreeIfNeeded()
            let labels = ["Previously selected", "Location no longer listed", "working documents", "Refresh locations", "Studio Archive"]
            let after = try RenderedViewText.frames(in: host, labels: labels + controls)
            for label in labels { XCTAssertTrue(host.bounds.contains(try XCTUnwrap(after[label], label)), label) }
            for label in controls {
                XCTAssertEqual(try XCTUnwrap(after[label], label).midY, try XCTUnwrap(before[label], label).midY, accuracy: 2)
            }
            if let directory = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] {
                let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                host.cacheDisplay(in: host.bounds, to: bitmap)
                let path = URL(fileURLWithPath: directory).appendingPathComponent("storage-picker-missing-\(scheme).png")
                try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: path)
            }
        }
    }

    func testCloudAndExternalSourcesPresentVerifiedMetadataAndStableSizing() throws {
        let writableDiskJSON = try JSONSerialization.data(withJSONObject: [
            "name": "Field SSD", "path": "/Volumes/Field SSD",
            "capacity": 2_000_000_000_000, "free": 930_000_000_000,
            "boot": false, "readOnly": false, "network": false, "fs": "apfs",
            "scanIdentity": "mac1:1:3:0:field-ssd"
        ])
        let writableDisk = try JSONDecoder().decode(MountedDisk.self, from: writableDiskJSON)
        let writableSource = StoragePickerSource.disk(writableDisk)
        XCTAssertEqual(writableSource.summary, "930 GB free · Local volume")
        XCTAssertEqual(writableSource.detailSummary, "930 GB free of 2 TB · Local volume")
        XCTAssertTrue(writableSource.provenance?.contains("APFS · Local volume") == true)

        let catalog = try StoragePickerFixture.catalog(cleanupProtected: true)
        let bootSource = StoragePickerSource.disk(catalog.disks[0])
        XCTAssertEqual(bootSource.detailSummary, "230 GB free of 1 TB · Startup disk")
        XCTAssertTrue(bootSource.provenance?.contains("APFS · Startup disk") == true)

        let cloudFolder = try XCTUnwrap(catalog.folders.first)
        let cloudSource = StoragePickerSource.folder(cloudFolder)
        XCTAssertEqual(cloudSource.symbol, "folder")
        XCTAssertEqual(cloudSource.summary, "Cloud-synced folder")
        XCTAssertEqual(cloudSource.detailSummary, "Cloud-synced folder · Downloaded files only")
        XCTAssertTrue(cloudSource.explanation.contains("skipped without downloading"))
        XCTAssertTrue(cloudSource.cleanupProtectionReason?.contains("cloud storage and your other devices") == true)
        XCTAssertTrue(cloudSource.provenance?.contains("Verified macOS sync root") == true)

        let placeholderCatalog = try StoragePickerFixture.catalog(state: "placeholder")
        let placeholderSource = StoragePickerSource.folder(try XCTUnwrap(placeholderCatalog.folders.first))
        XCTAssertEqual(placeholderSource.symbol, "icloud")
        XCTAssertEqual(placeholderSource.summary, "Online only · Not downloaded")
        XCTAssertEqual(placeholderSource.detailSummary, "Online only · Not downloaded")
        XCTAssertTrue(placeholderSource.explanation.contains("does not download"))

        let externalCatalog = StorageLocationCatalog(
            checkedAt: catalog.checkedAt,
            disks: [catalog.disks[0], writableDisk],
            folders: catalog.folders,
            issues: [],
            truncated: false
        )

        for scheme in [ColorScheme.light, .dark] {
            let appearance = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)
            func panel(_ catalog: StorageLocationCatalog, selectedID: String) -> some View {
                StoragePickerPanel(phase: .ready(catalog, legacy: false), selectedID: .constant(selectedID),
                    checking: false, actionMessage: nil, busy: false,
                    refresh: {}, cancel: {}, chooseFolder: {}, scan: {})
                    .environment(\.colorScheme, scheme)
            }

            let (host, window) = AppLibraryFixture.mount(panel(externalCatalog, selectedID: bootSource.id),
                size: CGSize(width: 740, height: 548), appearance: appearance)
            defer { window.contentView = nil }
            let footer = ["Choose folder", "Cancel", "Scan location"]
            let bootLabels = footer + ["230 GB free of 1 TB", "APFS", "Startup disk"]
            let bootFrames = try RenderedViewText.frames(in: host, labels: bootLabels, retryMissing: true)
            for label in bootLabels {
                XCTAssertTrue(host.bounds.contains(try XCTUnwrap(bootFrames[label], label)), label)
            }

            host.rootView = AnyView(panel(externalCatalog, selectedID: writableSource.id).frame(width: 740, height: 548))
            host.layoutSubtreeIfNeeded()
            XCTAssertEqual(host.fittingSize, CGSize(width: 740, height: 548))
            let externalLabels = footer + ["930 GB free of 2 TB", "APFS", "Local volume"]
            let externalFrames = try RenderedViewText.frames(in: host, labels: externalLabels, retryMissing: true)
            for label in externalLabels {
                XCTAssertTrue(host.bounds.contains(try XCTUnwrap(externalFrames[label], label)), label)
            }
            for control in footer {
                XCTAssertEqual(try XCTUnwrap(externalFrames[control]).midY,
                               try XCTUnwrap(bootFrames[control]).midY, accuracy: 2, control)
            }

            host.rootView = AnyView(panel(catalog, selectedID: cloudSource.id).frame(width: 740, height: 548))
            host.layoutSubtreeIfNeeded()
            XCTAssertEqual(host.fittingSize, CGSize(width: 740, height: 548))
            let cloudLabels = footer + ["Downloaded files only", "skipped without downloading",
                                        "cloud storage and your other devices", "Verified macOS sync root"]
            let cloudFrames = try RenderedViewText.frames(in: host, labels: cloudLabels, retryMissing: true)
            for label in cloudLabels {
                XCTAssertTrue(host.bounds.contains(try XCTUnwrap(cloudFrames[label], label)), label)
            }
            for control in footer {
                XCTAssertEqual(try XCTUnwrap(cloudFrames[control]).midY,
                               try XCTUnwrap(bootFrames[control]).midY, accuracy: 2, control)
            }

            host.rootView = AnyView(panel(placeholderCatalog, selectedID: placeholderSource.id).frame(width: 740, height: 548))
            host.layoutSubtreeIfNeeded()
            XCTAssertEqual(host.fittingSize, CGSize(width: 740, height: 548))
            let placeholderLabels = footer + ["Online only", "Not downloaded", "does not download"]
            let placeholderFrames = try RenderedViewText.frames(in: host, labels: placeholderLabels, retryMissing: true)
            for label in placeholderLabels {
                XCTAssertTrue(host.bounds.contains(try XCTUnwrap(placeholderFrames[label], label)), label)
            }
        }
    }
}
