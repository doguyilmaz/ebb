import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class ConnectionCardsLayoutTests: XCTestCase {
    func testLongInventoriesStayInsideStableCardsAndRemainScrollable() throws {
        let origins = (0..<12).map { "https://connection-\($0).a-long-fixture-host.example" }
        let access = try JSONDecoder().decode(WebAccess.self, from: JSONSerialization.data(withJSONObject: ["allowed": origins, "paired": [origins[0]]]))
        let inventory = (0..<12).map { index in
            ["name": index == 0 ? "Archive" : "Müşteri arşivi 東京 — a long external disk name \(index)", "path": "/fixture/volume-\(index)", "capacity": 1_000_000_000, "free": 500_000_000, "boot": false, "readOnly": index == 2, "network": index == 1, "fs": "APFS", "scanIdentity": index == 1 ? "" : "mac1:1:\(index):0:fixture"] as [String: Any]
        }
        let disks = try JSONDecoder().decode([MountedDisk].self, from: JSONSerialization.data(withJSONObject: inventory))
        for width in [326.0, 522.0] {
            for scheme in [ColorScheme.light, .dark] {
                func panel(loaded: Bool, refreshing: Bool = false, failed: Bool = false) -> some View {
                    VStack(spacing: 18) {
                        ConnectionAccessCard(access: loaded ? access : nil, connected: true, failed: false, busy: false) { _ in XCTFail("Rendering must not revoke access") }
                        ConnectionDisksCard(disks: loaded ? disks : [], loaded: loaded, connected: true, failed: failed, busy: false, refreshing: !loaded || refreshing,
                            canScan: { StoragePickerSource.disk($0).canScan }, refresh: { XCTFail("Rendering must not refresh") }) { _ in XCTFail("Rendering must not start a scan") }
                    }.frame(width: width).font(EbbTheme.body).buttonStyle(EbbButtonStyle()).environment(\.colorScheme, scheme)
                }
                let (host, window) = AppLibraryFixture.mount(panel(loaded: false), size: CGSize(width: width, height: 412))
                window.appearance = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)
                defer { window.contentView = nil }
                let before = AppLibraryFixture.views(host).compactMap { $0 as? NSScrollView }.map { $0.convert($0.bounds, to: host) }
                host.rootView = AnyView(panel(loaded: true))
                host.layoutSubtreeIfNeeded()
                let scrolls = AppLibraryFixture.views(host).compactMap { $0 as? NSScrollView }
                XCTAssertEqual(scrolls.count, 2)
                XCTAssertEqual(scrolls.map { $0.convert($0.bounds, to: host) }, before, "First data must not move the card viewports")
                for scroll in scrolls {
                    let document = try XCTUnwrap(scroll.documentView)
                    XCTAssertLessThanOrEqual(document.bounds.width, scroll.contentSize.width + 1)
                    XCTAssertGreaterThan(document.bounds.height, scroll.contentSize.height, "All twelve entries remain available by scrolling")
                    XCTAssertTrue(host.bounds.contains(scroll.convert(scroll.bounds, to: host)))
                }
                let labels = ["Web access", "Available disks", "12 allowed", "12 connected", "Remove", "Archive", "Scan", "Choose"]
                let frames = try RenderedViewText.frames(in: host, labels: labels)
                for label in labels { XCTAssertNotNil(frames[label], "\(width) / \(scheme) / \(label)") }
                if let directory = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] {
                    let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds)); host.cacheDisplay(in: host.bounds, to: bitmap)
                    try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: directory).appendingPathComponent("connections-populated-\(Int(width))-\(scheme).png"))
                }
                for refreshing in [true, false] {
                    host.rootView = AnyView(panel(loaded: true, refreshing: refreshing, failed: !refreshing))
                    host.layoutSubtreeIfNeeded()
                    let viewports = AppLibraryFixture.views(host).compactMap { $0 as? NSScrollView }.map { $0.convert($0.bounds, to: host) }
                    XCTAssertEqual(viewports, before, "Refreshing or recovering the disk list must not move either card")
                    let state = refreshing ? "Checking disks" : "Refresh needed"
                    let transition = try RenderedViewText.frames(in: host, labels: [state, "12 connected"])
                    XCTAssertNotNil(transition[state])
                    XCTAssertNil(transition["12 connected"], "The old list must not appear to be verified")
                }
            }
        }
    }
}
