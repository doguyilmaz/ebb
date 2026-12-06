import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class AppSelectionPanelTests: XCTestCase {
    private let app = ApplicationMetadata(name: "Studio", bundleId: "com.example.Studio", path: "/Applications/Studio.app")
    private let settings = "/Users/sample/Library/Preferences/com.example.Studio.plist"
    private let caches = "/Users/sample/Library/Caches/com.example.Studio"
    private let history = "/Users/sample/Library/Application Support/history/com.example.Studio.sfl3"
    private let helper = "/Users/sample/Library/LaunchAgents/com.example.Studio.plist"
    private let browser = "/Users/sample/Library/Application Support/Google/Chrome/NativeMessagingHosts/studio.json"
    private let shared = "/Users/sample/Library/Preferences/com.example.Studio.shared.plist"

    private func inventory(includeApp: Bool = true, includeChoices: Bool = true) -> AppFileInventory {
        var locations: [ApplicationInspectionLocation] = [
            .init(path: helper, relation: "launch-agent-reference", role: "data", state: "measured", bytes: 6, alloc: 6),
            .init(path: browser, relation: "native-host", role: "data", state: "measured", bytes: 7, alloc: 7),
            .init(path: shared, relation: "identifier", shared: true, keptBecause: "Another app uses it", role: "data", state: "kept")
        ]
        if includeApp {
            locations.append(.init(path: app.path, role: "application", state: "measured", bytes: 100, alloc: 100))
        }
        if includeChoices {
            locations += [
                .init(path: settings, relation: "identifier", role: "data", state: "measured", bytes: 10, alloc: 10),
                .init(path: caches, relation: "identifier", role: "data", state: "measured", bytes: 20, alloc: 20),
                .init(path: history, relation: "recent-documents", role: "data", state: "measured", bytes: 5, alloc: 5)
            ]
        }
        return .init(report: .init(application: app, locations: locations, complete: true))
    }

    func testPresetsMatchExactPathsAndLeaveSpecialRelationshipsForExplicitChoices() {
        let files = inventory()
        XCTAssertEqual(AppSelectionPreset.application.paths(in: files), [app.path])
        XCTAssertEqual(AppSelectionPreset.applicationAndData.paths(in: files), [app.path, settings, caches])
        XCTAssertEqual(AppSelectionPreset.data.paths(in: files), [settings, caches])
        XCTAssertEqual(AppSelectionPreset.caches.paths(in: files), [caches])
        XCTAssertEqual(AppSelectionPreset.recentDocuments.paths(in: files), [history])
        XCTAssertTrue([helper, browser].allSatisfy(files.removablePaths.contains))
        XCTAssertFalse(files.removablePaths.contains(shared))
        XCTAssertTrue(AppSelectionPreset.applicationAndData.paths(in: inventory(includeChoices: false)).isEmpty)
        XCTAssertTrue(AppSelectionPreset.applicationAndData.paths(in: inventory(includeApp: false)).isEmpty)
        XCTAssertEqual(files.measuredBytes(in: AppSelectionPreset.applicationAndData.paths(in: files)), 130)
        XCTAssertNil(files.measuredBytes(in: [app.path, shared]))
    }

    func testFullAndIndividualOnlyPanelsFitBothAppearances() throws {
        for (appearance, scheme) in [("light", ColorScheme.light), ("dark", .dark)] {
            let aqua = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)
            for hasChoices in [true, false] {
                let files = inventory(includeApp: hasChoices, includeChoices: hasChoices)
                let view = AppSelectionPanel(inventory: files, selection: hasChoices ? [app.path, settings, caches] : [browser],
                                             input: .init(), cancel: {}, choose: { _ in XCTFail("Rendering must not change the draft") })
                    .environment(\.colorScheme, scheme)
                let natural = NSHostingView(rootView: view)
                let height = natural.fittingSize.height
                XCTAssertLessThanOrEqual(height, hasChoices ? 430 : 220)
                let (host, window) = AppLibraryFixture.mount(view,
                    size: CGSize(width: AppSelectionPanel.width, height: height.rounded(.up)), appearance: aqua)
                defer { window.contentView = nil }
                let presets = AppSelectionPreset.allCases
                let labels = ["Choose files for review", "Deselect all", "Cancel", "Use selection", "Preview a selection"] + (hasChoices ?
                    presets.flatMap { [$0.title, $0.detail] } + ["3 currently checked"] : ["Check individual files", "1 currently checked"])
                let frames = try RenderedViewText.frames(in: host, labels: labels)
                for label in labels {
                    let frame = try XCTUnwrap(frames[label], "\(label) must be visible in \(appearance)")
                    XCTAssertTrue(host.bounds.insetBy(dx: 8, dy: 5).contains(frame), "\(label) is clipped")
                }
                if hasChoices {
                    let baselines = try presets.map { try XCTUnwrap(frames[$0.title]).midY }
                    for (first, second) in zip(baselines, baselines.dropFirst()) {
                        // OCR finds glyph bounds; names with descenders can differ despite aligned baselines.
                        XCTAssertEqual(abs(first - second), abs(baselines[0] - baselines[1]), accuracy: 3)
                    }
                }
                let path = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"]
                if let path {
                    let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                    host.cacheDisplay(in: host.bounds, to: bitmap)
                    let data = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
                    try data.write(to: URL(fileURLWithPath: path).appendingPathComponent("app-selection-\(hasChoices ? "full" : "individual")-\(appearance).png"))
                }
            }
        }
    }
}
