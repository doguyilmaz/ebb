import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class ScanDetailsLayoutTests: XCTestCase {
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
}
