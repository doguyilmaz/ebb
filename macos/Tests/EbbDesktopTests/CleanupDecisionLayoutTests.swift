import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class CleanupDecisionLayoutTests: XCTestCase {
    func testSingleLocationAndRemovalImpactAreVisibleWithoutSwitchingTabs() throws {
        for width: CGFloat in [690, 902] {
            for dark in [false, true] {
                let store = EbbStore()
                let finding = CleanupWorkspaceFixture.findings()[3]
                let (host, window) = AppLibraryFixture.mount(
                    FindingInspectorView(store: store, finding: finding, showsLocations: .constant(false), locationsState: .init())
                        .buttonStyle(EbbButtonStyle()).foregroundStyle(EbbTheme.ink)
                        .environment(\.colorScheme, dark ? .dark : .light).background(EbbTheme.paper),
                    size: .init(width: width, height: 547))
                defer { window.contentView = nil }
                window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
                host.layoutSubtreeIfNeeded()
                try render(host, name: "decision-\(Int(width))-\(dark ? "dark" : "light")")
                let required = ["Why it’s here", "Move to Trash", "Recorded location", "Downloads / Archive Studio.dmg", "Open list", "Review this item"]
                var frames = try RenderedViewText.frames(in: host, labels: required + ["Why it's here"])
                // OCR may transcribe the same painted apostrophe as ASCII.
                frames["Why it’s here"] = frames["Why it’s here"] ?? frames["Why it's here"]
                for label in required {
                    let rect = try XCTUnwrap(frames[label], "\(label): \(width) dark=\(dark)")
                    XCTAssertGreaterThan(rect.width, 10)
                    XCTAssertLessThanOrEqual(rect.maxX, width + 1)
                }
                let location = try XCTUnwrap(frames["Downloads / Archive Studio.dmg"])
                let footer = try XCTUnwrap(frames["Review this item"])
                XCTAssertLessThan(location.maxY, footer.minY, "The recorded file must appear above the fixed review footer")
            }
        }
    }

    func testLocationPreviewIsBoundedAndDoesNotInterpretRelativeCommandsAsPaths() throws {
        let targets = (0..<10_000).map { Target(path: $0 == 1 ? "tool --clean" : "/Users/Fixture/Cache-\($0)/preview.data", bytes: 4096, alloc: 4096) }
        let (host, window) = AppLibraryFixture.mount(FindingLocationsPreview(targets: targets,
            reveal: { _ in XCTFail("Rendering must not reveal or execute anything") },
            showAll: { XCTFail("Rendering must not navigate") })
            .padding(24).frame(width: 690, height: 210).background(EbbTheme.paper), size: .init(width: 690, height: 210))
        defer { window.contentView = nil }
        let labels = try RenderedViewText.frames(in: host, labels: ["Cache-0 / preview.data", "tool --clean", "Cache-2 / preview.data", "View all"])
        XCTAssertNotNil(labels["Cache-0 / preview.data"])
        XCTAssertNotNil(labels["tool --clean"])
        XCTAssertNil(labels["Cache-2 / preview.data"])
        XCTAssertNotNil(labels["View all"])
        try render(host, name: "decision-bounded-preview")
    }

    func testRemovalExplanationHonorsPersonalAndSystemSafetyOverrides() {
        func presentation(_ kind: String, safety: String = "regenerable") -> FindingRemovalPresentation {
            FindingRemovalPresentation(finding: .init(id: "fixture", ruleId: "fixture", title: "Fixture", category: "cache", safety: safety,
                bytes: 10, alloc: 10, why: "Recorded", impact: "Review", actions: [.init(kind: kind)]))
        }
        XCTAssertTrue(presentation("delete").permanent)
        XCTAssertTrue(presentation("empty-trash").permanent)
        XCTAssertEqual(presentation("delete").symbol, "trash.slash")
        for safety in ["user-data", "userdata"] {
            XCTAssertEqual(presentation("delete", safety: safety).title, "Move to Trash")
            XCTAssertFalse(presentation("delete", safety: safety).permanent)
            XCTAssertEqual(presentation("manual", safety: safety).title, "Handle in the owning app")
        }
        XCTAssertEqual(presentation("delete", safety: "system").title, "Handle in the owning app")
        XCTAssertEqual(presentation("future-action").title, "Check the removal review")
        let noAction = FindingView(id: "none", ruleId: "none", title: "Information", category: "cache", safety: "caution",
            bytes: 0, alloc: 0, why: "Information only", impact: "Keep it")
        XCTAssertEqual(FindingRemovalPresentation(finding: noAction).title, "After removal")
    }

    private func render(_ host: NSView, name: String) throws {
        guard let directory = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] else { return }
        let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: bitmap)
        try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
            .write(to: URL(fileURLWithPath: directory).appendingPathComponent(name + ".png"))
    }
}
