import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class PreferencesFeedbackLayoutTests: XCTestCase {
    func testSaveFeedbackAndOfflineAppPreferencesStayReadableWithoutMovingTheFooter() throws {
        let suite = "ebb.preferences-feedback.\(UUID())", preferences = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { preferences.removePersistentDomain(forName: suite) }
        for width in [CGFloat(720), 1112] {
            for (appearance, scheme) in [("light", ColorScheme.light), ("dark", .dark)] {
                var footerPosition: CGFloat?
                for variant in ["dirty", "saving", "failed", "saved", "offline"] {
                    let store = EbbStore(), state = store.preferencesState
                    let settings = Settings(root: "", threads: 0, staleDays: 90, largeFile: "1GB", protect: ["~/Documents/**"], backgroundScans: true, lowSpaceGb: 20)
                    if variant != "offline" { store.settings = settings; state.accept(settings) }
                    if ["dirty", "saving", "failed"].contains(variant) { state.root = "/owned/draft" }
                    if variant == "saving" { state.saving = true }
                    if variant == "saved" { state.saved = true }
                    if variant == "failed" { state.saveError = String(repeating: "An owned fixture error with a long location. ", count: 200) }
                    let panel = PreferencesView(store: store, service: ServiceReviewFixture.service("running")).defaultAppStorage(preferences).environment(\.colorScheme, scheme)
                    let (host, window) = AppLibraryFixture.mount(panel, size: CGSize(width: width, height: 740))
                    window.appearance = NSAppearance(named: appearance == "dark" ? .darkAqua : .aqua)
                    defer { window.contentView = nil }
                    let status = variant == "dirty" ? "Unsaved scan preferences" : variant == "saving" ? "Saving scan preferences" : variant == "failed" ? "Save needs attention" : variant == "saved" ? "Preferences saved" : "Your preferences"
                    let labels = [status, "Discard changes", variant == "saving" ? "Saving" : "Save preferences", "Make it yours"]
                    let frames = try RenderedViewText.frames(in: host, labels: labels)
                    for label in labels { XCTAssertNotNil(frames[label], "\(variant) / \(width) / \(appearance): \(label)") }
                    let footer = try XCTUnwrap(frames["Discard changes"])
                    if let footerPosition { XCTAssertEqual(footer.minY, footerPosition, accuracy: 2) } else { footerPosition = footer.minY }
                    if variant == "offline" {
                        let fields = AppLibraryFixture.views(host).compactMap { $0 as? NSTextField }.filter { $0.isEditable }
                        XCTAssertFalse(fields.isEmpty)
                        XCTAssertTrue(fields.allSatisfy { !$0.isEnabled }, "Offline scan controls are disabled; local appearance remains available")
                    }
                    if let directory = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] {
                        let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds)); host.cacheDisplay(in: host.bounds, to: bitmap)
                        try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: directory).appendingPathComponent("preferences-feedback-\(variant)-\(Int(width))-\(appearance).png"))
                    }
                }
            }
        }
    }
}
