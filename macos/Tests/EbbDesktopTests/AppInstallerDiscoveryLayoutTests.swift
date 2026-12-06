import AppKit
import EbbCore
import EbbRuntime
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class AppInstallerDiscoveryLayoutTests: XCTestCase {
    func testPartialResultsKeepActionsVisibleAndHideAppsAlreadyInTheLibrary() async throws {
        let studio = ApplicationMetadata(name: "Studio Archive 東京", bundleId: "com.example.studio",
            path: "/opt/Long Publisher Folder/Products/Studio Archive 東京.app")
        let known = ApplicationMetadata(name: "Already Listed App", bundleId: "com.example.Studio", path: "/opt/Already Listed App.app")
        let report = ApplicationInstallerDiscoveryResult(apps: [studio, known], checkedReceipts: 3, totalReceipts: 7,
            uncheckedPaths: 1, checkedAt: Date(timeIntervalSince1970: 1_795_000_000), isComplete: false)
        let size = CGSize(width: 605, height: 360)
        for dark in [false, true] {
            let session = AppInstallerDiscoverySession()
            await session.read(force: false) { _ in report }
            let view = AppInstallerDiscoveryPanel(session: session, known: [known.path], close: {}, open: { _ in }) { _ in
                throw CancellationError()
            }.environment(\.colorScheme, dark ? .dark : .light)
            let (host, window) = AppLibraryFixture.mount(view, size: size, appearance: NSAppearance(named: dark ? .darkAqua : .aqua))
            defer { window.contentView = nil }
            let labels = ["Apps outside Applications", "Partial check", "Studio Archive", "2 copies", "Open details",
                "Already Listed App", "Check again", "Done"]
            var frames: [String: CGRect] = [:]
            let deadline = ContinuousClock.now + .seconds(2)
            repeat {
                host.layoutSubtreeIfNeeded()
                frames = try RenderedViewText.frames(in: host, labels: labels)
                if labels.filter({ $0 != "Already Listed App" }).allSatisfy({ frames[$0] != nil }) { break }
                try await Task.sleep(for: .milliseconds(10))
            } while ContinuousClock.now < deadline
            for label in labels where label != "Already Listed App" {
                XCTAssertTrue(host.bounds.insetBy(dx: -0.01, dy: -0.01).contains(try XCTUnwrap(frames[label], label)))
            }
            XCTAssertNil(frames["Already Listed App"])
            let scrolls = AppLibraryFixture.views(host).compactMap { $0 as? NSScrollView }
            XCTAssertEqual(scrolls.count, 1)
            XCTAssertEqual(scrolls.first?.scrollerStyle, .overlay)
            if let output = ProcessInfo.processInfo.environment["EBB_INSTALLER_DISCOVERY_RENDER_DIR"] {
                let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                host.cacheDisplay(in: host.bounds, to: bitmap)
                let png = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
                try png.write(to: URL(fileURLWithPath: output).appendingPathComponent(dark ? "discovery-dark.png" : "discovery-light.png"))
            }
        }
    }
}
