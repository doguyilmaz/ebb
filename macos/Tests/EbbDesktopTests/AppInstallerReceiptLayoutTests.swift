import AppKit
import EbbCore
import EbbRuntime
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class AppInstallerReceiptLayoutTests: XCTestCase {
    private let app = ApplicationMetadata(name: "Archive Studio", bundleId: "org.example.studio", path: "/Applications/Archive Studio.app")
    private let size = CGSize(width: 406, height: 260)

    func testCollapsedEarlierAndDemoEvidenceDoesNotStartTheReader() async throws {
        for (expanded, previous, demo) in [(false, false, false), (true, true, false), (true, false, true)] {
            let reads = ReceiptLayoutProbe()
            let (host, window) = AppLibraryFixture.mount(WorkspaceScrollView {
                AppInstallerReceiptDetails(app: self.app, previous: previous, isDemo: demo, expanded: expanded) { _ in
                    await reads.load(checking: [.bundle, .metadata])
                }
            }.font(.system(size: 14)).foregroundStyle(EbbTheme.ink).background(EbbTheme.paper), size: size)
            defer { window.contentView = nil }
            for _ in 0..<4 { await Task.yield() }
            let count = await reads.count
            XCTAssertEqual(count, 0)
            let text = try RenderedViewText.frames(in: host, labels: ["Installer receipts", "check this app", "unavailable in Demo"])
            XCTAssertNotNil(text["Installer receipts"])
            if previous { XCTAssertNotNil(text["check this app"]) }
            if demo { XCTAssertNotNil(text["unavailable in Demo"]) }
        }
    }

    func testPartialReceiptsShowWhichLocationWasCheckedInOneNativeScroller() async throws {
        for dark in [false, true] {
            let reads = ReceiptLayoutProbe()
            let (host, window) = AppLibraryFixture.mount(WorkspaceScrollView {
                AppInstallerReceiptDetails(app: self.app, previous: false, isDemo: false, expanded: true) { _ in
                    await reads.load(checking: [.bundle])
                }
            }.font(.system(size: 14)).foregroundStyle(EbbTheme.ink).background(EbbTheme.paper)
                .environment(\.colorScheme, dark ? .dark : .light),
            size: size, appearance: NSAppearance(named: dark ? .darkAqua : .aqua))
            defer { window.contentView = nil }
            let labels = ["Installer receipts", "Info.plist", "org.example.installer", "Package version", "App bundle", "Checked App bundle"]
            var text: [String: CGRect] = [:]
            let deadline = ContinuousClock.now + .seconds(2)
            repeat {
                host.layoutSubtreeIfNeeded()
                text = try RenderedViewText.frames(in: host, labels: labels)
                if text.count == labels.count { break }
                try await Task.sleep(for: .milliseconds(10))
            } while ContinuousClock.now < deadline
            if let output = ProcessInfo.processInfo.environment["EBB_INSTALLER_RECEIPT_RENDER_DIR"] {
                let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                host.cacheDisplay(in: host.bounds, to: bitmap)
                let file = URL(fileURLWithPath: output).appendingPathComponent(dark ? "receipts-dark.png" : "receipts-light.png")
                try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: file)
            }
            // Vision maps normalized text boxes back into view points.
            let renderBounds = host.bounds.insetBy(dx: -0.01, dy: -0.01)
            for label in labels {
                let frame = try XCTUnwrap(text[label], label)
                XCTAssertTrue(renderBounds.contains(frame), "\(label): \(frame) outside \(host.bounds)")
            }
            let count = await reads.count
            XCTAssertEqual(count, 1)
            let scrolls = AppLibraryFixture.views(host).compactMap { $0 as? NSScrollView }
            XCTAssertEqual(scrolls.count, 1)
            let scroll = try XCTUnwrap(scrolls.first)
            XCTAssertEqual(scroll.scrollerStyle, .overlay)
            XCTAssertLessThanOrEqual(try XCTUnwrap(scroll.documentView).bounds.width, scroll.contentSize.width + 1)
        }
    }
}

private actor ReceiptLayoutProbe {
    private(set) var count = 0
    func load(checking locations: [ApplicationInstallerReceiptReport.Location]) -> ApplicationInstallerReceiptReport {
        count += 1
        return ApplicationInstallerReceiptReport(
            receipts: [.init(packageID: "org.example.installer", version: "1.0.0", installedAt: nil, locations: [.bundle])],
            checkedLocations: locations, checkedAt: Date(timeIntervalSince1970: 1_795_000_000))
    }
}
