import AppKit
import SwiftUI
import XCTest
@testable import EbbDesktop
@testable import EbbRuntime

@MainActor
final class BackgroundInspectorLayoutTests: XCTestCase {
    func testAmbiguousAppLocationsRemainSelectableAndVisibleInBothAppearances() throws {
        let paths = ["/Applications/Archive Studio.app", "/Volumes/Projects/Copies/Archive Studio.app"]
        let reference = BackgroundApplicationReference.ambiguousAssociation(identifier: "com.example.archive-studio",
            candidatePaths: paths, hasMore: false)
        for dark in [false, true] {
            let view = BackgroundReferenceDetails(references: [reference]).padding(24)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .environment(\.colorScheme, dark ? .dark : .light).background(EbbTheme.paper)
            let (host, window) = AppLibraryFixture.mount(view, size: .init(width: 555, height: 225),
                appearance: NSAppearance(named: dark ? .darkAqua : .aqua))
            defer { window.contentView = nil }
            let labels = [paths[0], "Projects", "Possible app locations", "com.example.archive-studio"]
            let frames = try RenderedViewText.frames(in: host, labels: labels, retryMissing: true)
            for label in labels { XCTAssertTrue(host.bounds.contains(try XCTUnwrap(frames[label], label))) }
            if let directory = ProcessInfo.processInfo.environment["EBB_HELPER_RENDER_DIR"] {
                let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                host.cacheDisplay(in: host.bounds, to: bitmap)
                let url = URL(fileURLWithPath: directory).appendingPathComponent("ambiguous-refs-\(dark ? "dark" : "light").png")
                try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: url)
            }
        }
    }

    func testEarlierAppLinkAndExistingControlFooterFitAtMinimumWidth() throws {
        let item = BackgroundWorkspaceFixture.inventory(count: 1).items[0]
        for appearance in [ColorScheme.light, .dark] {
            let view = BackgroundHelperInspector(item: item, checked: nil,
                earlierAppName: String(repeating: "Studio workspace 東京 ", count: 12), earlierAppEnabled: true,
                openEarlierApp: { XCTFail("Rendering must not navigate") }, enabled: true, reveal: { _ in },
                check: { XCTFail("Rendering must not check launchd") }, prepare: { _ in })
                .buttonStyle(EbbButtonStyle()).environment(\.colorScheme, appearance).background(EbbTheme.paper)
            let (host, window) = AppLibraryFixture.mount(view, size: .init(width: 555, height: 577),
                appearance: NSAppearance(named: appearance == .dark ? .darkAqua : .aqua))
            defer { window.contentView = nil }
            let labels = ["Earlier app location", "View in Left behind", "Configuration", "Check current status"]
            let frames = try RenderedViewText.frames(in: host, labels: labels)
            for label in labels { XCTAssertTrue(host.bounds.contains(try XCTUnwrap(frames[label], label))) }
        }
    }

    func testFileSummariesAndReviewActionsStayReadableAtBothWorkspaceWidths() throws {
        for width: CGFloat in [555, 767] {
            for dark in [false, true] {
                for long in [false, true] {
                    let folder = long ? String(repeating: "Creative workspace 東京 ", count: 12) : "Studio"
                    let item = BackgroundItem(path: "/Users/Fixture/Library/LaunchAgents/org.example.studio.plist", label: "org.example.studio",
                        executable: "/Applications/\(folder).app/Contents/MacOS/Worker", scope: .userAgents, status: .targetFound)
                    let (host, window) = AppLibraryFixture.mount(BackgroundHelperInspector(item: item, checked: nil, enabled: true,
                        reveal: { _ in XCTFail("Rendering must not reveal a file") }, check: { XCTFail("Rendering must not query launchd") },
                        prepare: { _ in XCTFail("Rendering must not prepare a change") })
                        .buttonStyle(EbbButtonStyle()).environment(\.colorScheme, dark ? .dark : .light).background(EbbTheme.paper), size: .init(width: width, height: 577))
                    defer { window.contentView = nil }
                    window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
                    host.layoutSubtreeIfNeeded()
                    let labels = try RenderedViewText.frames(in: host, labels: ["Installed for", "File found", "Program location", "Worker", "Configuration", "org.example.studio.plist", "Check current status"])
                    for label in ["Installed for", "File found", "Program location", "Worker", "Configuration", "org.example.studio.plist", "Check current status"] {
                        let frame = try XCTUnwrap(labels[label], "\(label), width \(width), dark \(dark), long \(long)")
                        XCTAssertGreaterThan(frame.width, 10)
                        XCTAssertLessThanOrEqual(frame.maxX, width + 1)
                    }
                    let program = try XCTUnwrap(labels["Program location"])
                    let configuration = try XCTUnwrap(labels["Configuration"])
                    let edges = try RenderedHeadingPixels.leadingEdges(in: host, headings: [program, configuration])
                    XCTAssertEqual(edges[0], edges[1], accuracy: 1)
                    XCTAssertGreaterThan(configuration.minY - program.minY, 65)
                    if let directory = ProcessInfo.processInfo.environment["EBB_HELPER_RENDER_DIR"] {
                        let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                        host.cacheDisplay(in: host.bounds, to: bitmap)
                        try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: directory).appendingPathComponent("inspector-\(Int(width))-\(dark ? "dark" : "light")-\(long ? "long" : "normal").png"))
                    }
                }
            }
        }
    }
}
