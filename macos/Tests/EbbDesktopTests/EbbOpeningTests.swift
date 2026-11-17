import AppKit
import QuartzCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class EbbOpeningTests: XCTestCase {
    func testMotionUsesRetainedLayersAndStopsWhenDisabledOrDetached() throws {
        let mark = EbbOpeningMarkView(frame: CGRect(x: 0, y: 0, width: 192, height: 192))
        mark.animating = true
        let layers = try XCTUnwrap(mark.layer?.sublayers)
        XCTAssertEqual(layers.count, 3)
        XCTAssertTrue(layers.allSatisfy { $0.animationKeys()?.isEmpty != false })
        let window = NSWindow(contentRect: mark.bounds, styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = mark; mark.layoutSubtreeIfNeeded()
        XCTAssertEqual(layers.prefix(2).compactMap { $0.animation(forKey: "ebb.orbit") }.count, 2)
        XCTAssertNil(layers[2].animation(forKey: "ebb.orbit"))
        let original = layers[0].animation(forKey: "ebb.orbit") as? CABasicAnimation
        mark.animating = true
        XCTAssertEqual((layers[0].animation(forKey: "ebb.orbit") as? CABasicAnimation)?.duration, original?.duration)
        mark.animating = false
        XCTAssertTrue(layers.allSatisfy { $0.animationKeys()?.isEmpty != false })
        mark.animating = true
        window.contentView = nil
        XCTAssertTrue(layers.allSatisfy { $0.animationKeys()?.isEmpty != false })
    }

    func testOpeningArtworkFitsBothAppearancesWithoutScrolling() throws {
        for dark in [false, true] {
            let (host, window) = AppLibraryFixture.mount(EbbOpeningView()
                .environment(\.scenePhase, .inactive)
                .environment(\.colorScheme, dark ? .dark : .light)
                .foregroundStyle(EbbTheme.ink), size: CGSize(width: 1200, height: 740))
            defer { window.contentView = nil }
            window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            host.layoutSubtreeIfNeeded()
            XCTAssertFalse(AppLibraryFixture.views(host).contains { $0 is NSScrollView })
            let mark = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? EbbOpeningMarkView }.first)
            XCTAssertEqual(mark.bounds.size, CGSize(width: 192, height: 192))
            XCTAssertTrue(mark.layer?.sublayers?.allSatisfy { $0.animationKeys()?.isEmpty != false } == true)
            if let directory = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] {
                let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds)); host.cacheDisplay(in: host.bounds, to: bitmap)
                try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: directory).appendingPathComponent("opening-\(dark ? "dark" : "light").png"))
            }
            let labels = try RenderedViewText.frames(in: host, labels: ["ebb", "Opening your workspace"], region: CGRect(x: 300, y: 180, width: 600, height: 400))
            for label in ["ebb", "Opening your workspace"] { XCTAssertTrue(host.bounds.contains(try XCTUnwrap(labels[label], label))) }

        }
    }
}
