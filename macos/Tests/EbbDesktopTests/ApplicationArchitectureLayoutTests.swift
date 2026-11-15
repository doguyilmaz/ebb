import AppKit
import EbbCore
import EbbRuntime
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class ApplicationArchitectureLayoutTests: XCTestCase {
    func testArchitecturesKeepTheBoundedPopoverAndShowEveryHeaderWithoutClaimingCompatibility() throws {
        let app = ApplicationMetadata(name: "Archive Studio", bundleId: "test.ebb.owned", path: "/owned/Archive Studio.app", executable: "Main")
        let architectures = [MachOArchitecture(cpuType: 0x0100_000c, cpuSubtype: 0, fileType: 2, offset: 100, size: 34_896), .init(cpuType: 0x0100_0007, cpuSubtype: 3, fileType: 2, offset: 40_000, size: 49_152)]
        let variants: [(String, ApplicationArchitecturePhase, Bool)] = [
            ("universal", .ready(.init(executableBytes: 89_152, architectures: architectures)), false),
            ("reading", .reading, false), ("unavailable", .unavailable, false),
            ("previous", .ready(.init(executableBytes: 89_152, architectures: architectures)), true),
            ("many", .ready(.init(executableBytes: .max, architectures: (0..<64).map { .init(cpuType: .max, cpuSubtype: UInt32($0), fileType: 2, offset: 0, size: .max) })), false)
        ]
        for (appearance, scheme) in [("light", ColorScheme.light), ("dark", ColorScheme.dark)] {
            for (name, phase, previous) in variants {
                let observation: ApplicationIdentityObservation = previous ? .previous(.init(application: app, locations: [], complete: true)) : .notChecked(app)
                let host = NSHostingView(rootView: ApplicationIdentityDetails(observation: observation, section: .architectures, architectureState: .init(phase: phase), loadsArchitectures: false).environment(\.colorScheme, scheme))
                host.frame.size = host.fittingSize
                let window = NSWindow(contentRect: host.bounds, styleMask: [.borderless], backing: .buffered, defer: false)
                window.appearance = NSAppearance(named: appearance == "dark" ? .darkAqua : .aqua); window.contentView = host
                defer { window.contentView = nil }; window.layoutIfNeeded(); host.layoutSubtreeIfNeeded()
                XCTAssertEqual(host.bounds.size, CGSize(width: 450, height: 390))
                let scrolls = SourcesFixture.views(host).compactMap { $0 as? NSScrollView }
                XCTAssertEqual(scrolls.count, 1); XCTAssertEqual(scrolls.first?.verticalScroller?.controlSize, .small)
                if name == "many" { XCTAssertGreaterThan(try XCTUnwrap(scrolls.first?.documentView?.bounds.height), try XCTUnwrap(scrolls.first?.contentSize.height)) }
                if name == "universal" {
                    let words = try RenderedViewText.frames(in: host, labels: ["Universal executable", "Apple silicon", "Intel", "Architectures"])
                    for label in ["Universal executable", "Apple silicon", "Intel", "Architectures"] { XCTAssertNotNil(words[label], label) }
                }
                if let directory = ProcessInfo.processInfo.environment["EBB_ARCHITECTURE_RENDER_DIR"] {
                    let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds)); host.cacheDisplay(in: host.bounds, to: bitmap)
                    try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: directory).appendingPathComponent("app-architectures-\(name)-\(appearance).png"))
                }
            }
        }
    }
}
