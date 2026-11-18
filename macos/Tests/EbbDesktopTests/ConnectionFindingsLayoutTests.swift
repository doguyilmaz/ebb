import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class ConnectionFindingsLayoutTests: XCTestCase {
    func testLoadingEmptyManyAndFailedStatesKeepTheSameFootprint() throws {
        let findings = (0..<40).map { FindingView(id: "hidden-\($0)", ruleId: "cache", title: "Creative workspace archive \($0)", category: "cache", safety: "regenerable", bytes: 1, alloc: 1, why: "Fixture", impact: "Fixture", ignored: true) }
        for width in [326.0, 522.0] {
            for scheme in [ColorScheme.light, .dark] {
                func panel(_ entries: [FindingView], loaded: Bool, failed: Bool, connected: Bool = true) -> some View {
                    VStack(spacing: 18) {
                        ConnectionFindingsCard(findings: entries, loaded: loaded, connected: connected, failed: failed, busy: false) { _ in XCTFail("Rendering cannot restore a finding") }
                        Text("Following content").frame(height: 24)
                    }.frame(width: width).buttonStyle(EbbButtonStyle()).foregroundStyle(EbbTheme.ink).background(EbbTheme.paper).environment(\.colorScheme, scheme)
                }
                let (host, window) = AppLibraryFixture.mount(panel([], loaded: false, failed: false), size: CGSize(width: width, height: 142))
                window.appearance = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)
                defer { window.contentView = nil }
                let before = host.fittingSize
                let followingRow = CGRect(x: 0, y: 110, width: width, height: 32)
                let reference = try XCTUnwrap(RenderedViewText.frames(in: host, labels: ["Following content"], region: followingRow)["Following content"])
                for (entries, loaded, failed, connected) in [(findings, true, false, true), ([], true, false, true), (findings, true, true, true), ([], false, false, false)] {
                    host.rootView = AnyView(panel(entries, loaded: loaded, failed: failed, connected: connected))
                    host.layoutSubtreeIfNeeded()
                    XCTAssertEqual(host.fittingSize, before)
                    if let directory = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] {
                        let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds)); host.cacheDisplay(in: host.bounds, to: bitmap)
                        try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: directory).appendingPathComponent("findings-\(Int(width))-\(scheme)-\(entries.count)-\(failed)-\(connected).png"))
                    }
                    let frames = try RenderedViewText.frames(in: host, labels: ["Ignored findings"])
                    XCTAssertNotNil(frames["Ignored findings"])
                    // Vision sometimes drops the visible lower line when the entire card is included.
                    let footer = try XCTUnwrap(RenderedViewText.frames(in: host, labels: ["Following content"], region: followingRow)["Following content"])
                    XCTAssertEqual(footer.minY, reference.minY, accuracy: 2)
                    XCTAssertTrue(host.bounds.contains(footer))
                }
            }
        }
    }
}
