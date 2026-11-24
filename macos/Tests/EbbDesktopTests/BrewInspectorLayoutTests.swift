import AppKit
import EbbRuntime
import SwiftUI
import XCTest
@testable import EbbDesktop
@testable import EbbRuntime

@MainActor
final class BrewInspectorLayoutTests: XCTestCase {
    func testVersionComparisonKeepsLabelsAlignedAndValuesReadable() throws {
        for width in [450.0, 700.0] {
            for (name, scheme) in [("light", ColorScheme.light), ("dark", ColorScheme.dark)] {
                let package = try XCTUnwrap(BrewFixture.inventory(count: 1).packages.first { $0.kind == .formula })
                let (host, window) = AppLibraryFixture.mount(BrewPackageVersions(package: package)
                    .environment(\.colorScheme, scheme).padding(20).background(EbbTheme.paper), size: CGSize(width: width, height: 220))
                defer { window.contentView = nil }
                window.appearance = NSAppearance(named: name == "light" ? .aqua : .darkAqua)
                let labels = ["Installed through Homebrew", "Version in catalog", "Update available"]
                let frames = try RenderedViewText.frames(in: host, labels: labels)
                for label in labels { XCTAssertTrue(host.bounds.contains(try XCTUnwrap(frames[label], label))) }
                let installed = try XCTUnwrap(frames["Installed through Homebrew"]), catalog = try XCTUnwrap(frames["Version in catalog"])
                let edges = try RenderedHeadingPixels.topEdges(in: host, headings: [installed, catalog])
                XCTAssertEqual(edges[0], edges[1], accuracy: 1)
                XCTAssertLessThan(installed.maxX, catalog.minX)
                var values: [CGRect] = []
                for (title, value) in [("Installed through Homebrew", "1.0.0"), ("Version in catalog", "2.0.0")] {
                    let label = try XCTUnwrap(frames[title])
                    let region = CGRect(x: label.minX - 4, y: host.isFlipped ? label.maxY : label.minY - 50, width: 160, height: 50)
                    let frame = try XCTUnwrap(RenderedViewText.frames(in: host, labels: [value], region: region)[value])
                    XCTAssertTrue(host.bounds.contains(frame)); values.append(frame)
                }
                // Vision bounds the ink of different numeral glyphs, not their shared typographic baseline.
                XCTAssertEqual(values[0].midY, values[1].midY, accuracy: 2)
                try render(host, name: "versions-\(name)-\(Int(width))")
            }
        }
    }

    func testPackageDetailsBoundLongMetadataAndKeepActionsOutsideScrolling() throws {
        for width in [554.0, 766.0] {
            for (name, scheme) in [("light", ColorScheme.light), ("dark", ColorScheme.dark)] {
                for long in [false, true] {
                    let package = try XCTUnwrap(BrewFixture.inventory(count: 1, long: long).packages.first { $0.kind == .formula })
                    let (host, window) = AppLibraryFixture.mount(BrewPackageInspector(package: package, enabled: true, review: {})
                        .environment(\.colorScheme, scheme).buttonStyle(EbbButtonStyle()).background(EbbTheme.paper), size: CGSize(width: width, height: 550))
                    defer { window.contentView = nil }
                    window.appearance = NSAppearance(named: name == "light" ? .aqua : .darkAqua)
                    try render(host, name: "inspector-\(long ? "long" : "ordinary")-\(name)-\(Int(width))")
                    let scroll = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? NSScrollView }.first)
                    let document = try XCTUnwrap(scroll.documentView)
                    XCTAssertLessThanOrEqual(document.bounds.width, scroll.contentSize.width + 0.5)
                    let labels = ["Installed through Homebrew", "Version in catalog"]
                    let frames = try RenderedViewText.frames(in: host, labels: labels)
                    for label in labels { XCTAssertTrue(host.bounds.contains(try XCTUnwrap(frames[label], label))) }
                    let viewport = scroll.convert(scroll.bounds, to: host)
                    // Read the controls in their trailing group. Vision can drop the
                    // native menu label when the footer includes a wide empty gap.
                    let footer = CGRect(x: width - 320, y: host.isFlipped ? host.bounds.height - 72 : 0, width: 320, height: 72)
                    let actions = try RenderedViewText.frames(in: host, labels: ["Manage", "Review update"], region: footer)
                    for label in ["Manage", "Review update"] {
                        let frame = try XCTUnwrap(actions[label], "\(name), \(width), long: \(long), \(label)")
                        XCTAssertTrue(host.bounds.contains(frame)); XCTAssertFalse(viewport.intersects(frame))
                    }
                    let details = try RenderedViewText.frames(in: host, labels: ["Full versions", "Read full description"])
                    XCTAssertNotNil(details["Full versions"])
                    if long {
                        XCTAssertNotNil(details["Read full description"], "A long version must leave the description control above the fold")
                    } else {
                        XCTAssertLessThanOrEqual(document.bounds.height, scroll.contentSize.height, "Ordinary package detail fits without scrolling")
                        XCTAssertNil(details["Read full description"], "A fitting description needs no extra control")
                    }
                }
            }
        }
    }

    func testShortMultilineDescriptionCanBeReadInFull() throws {
        let summary = (1...7).map { "Package detail line \($0)" }.joined(separator: "\n")
        XCTAssertLessThan(summary.count, 220)
        let package = try XCTUnwrap(BrewFixture.inventory(count: 1, summary: summary).packages.first { $0.kind == .formula })
        let (host, window) = AppLibraryFixture.mount(BrewPackageInspector(package: package, enabled: true, review: {})
            .buttonStyle(EbbButtonStyle()).background(EbbTheme.paper), size: CGSize(width: 554, height: 550))
        defer { window.contentView = nil }
        let frames = try RenderedViewText.frames(in: host, labels: ["Read full description", "Package detail line 7"])
        XCTAssertNotNil(frames["Read full description"])
        XCTAssertNil(frames["Package detail line 7"])
    }

    private func render(_ view: NSView, name: String) throws {
        guard let directory = ProcessInfo.processInfo.environment["EBB_BREW_INSPECTOR_RENDER_DIR"] else { return }
        try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds)); view.cacheDisplay(in: view.bounds, to: bitmap)
        let png = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
        try png.write(to: URL(fileURLWithPath: directory).appendingPathComponent(name + ".png"))
    }
}
