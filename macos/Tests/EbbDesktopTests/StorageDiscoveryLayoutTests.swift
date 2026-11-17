import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class StorageDiscoveryLayoutTests: XCTestCase {
    private func phase(count: Int, truncated: Bool = false) throws -> StoragePickerPhase {
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: StoragePickerFixture.data()) as? [String: Any])
        object["issues"] = (0..<count).map { index in
            ["path": "/Users/Fixture/Library/CloudStorage/Provider \(index)", "reason": index == 0 ? "alias-not-followed" : "permission-required"]
        }
        object["truncated"] = truncated
        return .ready(try JSONDecoder().decode(StorageLocationCatalog.self, from: JSONSerialization.data(withJSONObject: object)), legacy: false)
    }

    func testDetailsStayInsideChooserWithStableHeaderAndFooter() throws {
        let cases: [(String, StoragePickerPhase)] = [
            ("shortcut", try phase(count: 1)),
            ("long", try phase(count: 80, truncated: true)),
            ("limit", try phase(count: 0, truncated: true)),
            ("error", .failed(String(repeating: "The location could not be read. ", count: 60)))
        ]
        for scheme in [ColorScheme.light, .dark] {
            for (name, phase) in cases {
                let view = StoragePickerPanel(phase: phase, selectedID: .constant(nil), checking: false,
                    actionMessage: nil, busy: false, refresh: {}, cancel: {}, chooseFolder: {}, scan: {}, showingDetails: true)
                    .environment(\.colorScheme, scheme)
                let (host, window) = AppLibraryFixture.mount(view, size: CGSize(width: 740, height: 548))
                window.appearance = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)
                defer { window.contentView = nil }
                XCTAssertEqual(host.fittingSize, CGSize(width: 740, height: 548))
                let labels = ["Choose a scan location", "Location details", "Back to locations", "Scan location"]
                let frames = try RenderedViewText.frames(in: host, labels: labels)
                for label in labels {
                    XCTAssertTrue(host.bounds.contains(try XCTUnwrap(frames[label], name + " " + label)))
                }
                let scrolls = AppLibraryFixture.views(host).compactMap { $0 as? NSScrollView }
                XCTAssertEqual(scrolls.count, 2, "The hidden location list remains mounted beside the details scroller")
                for scroll in scrolls {
                    XCTAssertTrue(host.bounds.insetBy(dx: -1, dy: -1).contains(scroll.convert(scroll.bounds, to: host)))
                }
                if name == "long" {
                    let scroll = try XCTUnwrap(scrolls.max { ($0.documentView?.bounds.height ?? 0) < ($1.documentView?.bounds.height ?? 0) })
                    let document = try XCTUnwrap(scroll.documentView)
                    XCTAssertGreaterThan(document.bounds.height, 6000)
                    scroll.contentView.scroll(to: NSPoint(x: 0, y: document.bounds.height - scroll.contentView.bounds.height))
                    scroll.reflectScrolledClipView(scroll.contentView)
                    host.layoutSubtreeIfNeeded()
                    let after = try RenderedViewText.frames(in: host, labels: ["Provider 79", "More locations may be available", "Back to locations"])
                    let viewport = scroll.convert(scroll.bounds, to: host)
                    for label in ["Provider 79", "More locations may be available"] {
                        // OCR includes subpixel glyph edges beyond the layout origin.
                        XCTAssertTrue(viewport.insetBy(dx: -1, dy: -1).contains(try XCTUnwrap(after[label], label)))
                    }
                    XCTAssertEqual(try XCTUnwrap(after["Back to locations"]).minY,
                                   try XCTUnwrap(frames["Back to locations"]).minY, accuracy: 2)
                }
                if let directory = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] {
                    let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                    host.cacheDisplay(in: host.bounds, to: bitmap)
                    try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: directory).appendingPathComponent("storage-details-pane-\(name)-\(scheme).png"))
                }
            }
        }
    }
}
