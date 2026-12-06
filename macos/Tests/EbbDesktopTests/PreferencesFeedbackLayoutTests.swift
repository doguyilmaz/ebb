import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class PreferencesFeedbackLayoutTests: XCTestCase {
    func testReviewPaneShowsTheOldValueDraftAndRuleEffectInBothAppearances() throws {
        for dark in [false, true] {
            let state = PreferencesState()
            let original = Settings(root: "/owned/Old Project/Müşteri A/東京", threads: 0, staleDays: 90, largeFile: "1GiB",
                                    protect: ["~/Documents/**"], backgroundScans: true, lowSpaceGb: 20)
            state.accept(original)
            state.root = "/owned/Müşteri B/Project Archive"
            state.removeProtection("~/Documents/**")
            state.addProtection("~/Pictures/**")
            state.accept(Settings(root: "/owned/New Studio", threads: 5, staleDays: 90, largeFile: "1GiB",
                                  protect: ["~/Documents/**", "~/Projects/**"], backgroundScans: true, lowSpaceGb: 20))
            let (host, window) = AppLibraryFixture.mount(PreferencesReviewPane(state: state, close: {})
                .environment(\.colorScheme, dark ? .dark : .light).foregroundStyle(EbbTheme.ink),
                size: CGSize(width: 720, height: 410), appearance: NSAppearance(named: dark ? .darkAqua : .aqua))
            defer { window.contentView = nil }
            let comparison = PreferenceChange.between(original, try XCTUnwrap(state.draft))
            XCTAssertEqual(comparison.first?.saved, original.root)
            XCTAssertEqual(comparison.first?.draft, state.root)
            let labels = ["Back to settings", "Review changes", "Update draft", "Previously saved", "Saved now", "Draft", "Old Project",
                          "New Studio", "Project Archive", "Rule removed", "Add protection rule", "Parallel scan workers"]
            let frames = try RenderedViewText.frames(in: host, labels: labels)
            for label in labels { XCTAssertNotNil(frames[label], label) }
            let before = try XCTUnwrap(frames["Old Project"])
            let current = try XCTUnwrap(frames["New Studio"])
            let draft = try XCTUnwrap(frames["Project Archive"])
            XCTAssertLessThan(before.maxX, current.minX)
            XCTAssertLessThan(current.maxX, draft.minX)
            if let directory = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] {
                let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                host.cacheDisplay(in: host.bounds, to: bitmap)
                try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
                    .write(to: URL(fileURLWithPath: directory).appendingPathComponent("preferences-conflict-\(dark ? "dark" : "light").png"))
            }
        }
    }

    func testSavedUpdateStaysReachableAfterUndoingTheLastLocalEdit() throws {
        for (appearance, scheme) in [(NSAppearance.Name.aqua, ColorScheme.light), (.darkAqua, .dark)] {
            let store = EbbStore(), state = store.preferencesState
            let settings = Settings(root: "/owned/Original", threads: 0, staleDays: 90, largeFile: "1GB", protect: ["~/Documents/**"], backgroundScans: true, lowSpaceGb: 20)
            let latest = Settings(root: settings.root, threads: 5, staleDays: 90, largeFile: "1GB", protect: ["~/Documents/**", "~/Pictures/**"], backgroundScans: true, lowSpaceGb: 20)
            store.settings = settings
            state.accept(settings)
            let (host, window) = AppLibraryFixture.mount(
                PreferencesView(store: store, initialPage: .scanning).environment(\.colorScheme, scheme),
                size: CGSize(width: 720, height: 740), appearance: NSAppearance(named: appearance)
            )
            defer { window.contentView = nil }
            state.root = "/owned/Draft"
            store.settings = latest
            state.accept(latest)
            host.layoutSubtreeIfNeeded()
            XCTAssertEqual(state.newerSettings, latest)
            state.root = settings.root
            XCTAssertFalse(state.dirty)
            XCTAssertEqual(state.newerSettings, latest)
            host.layoutSubtreeIfNeeded()

            let labels = ["Saved preferences changed", "Review update", "Discard changes"]
            let frames = try RenderedViewText.frames(in: host, labels: labels)
            for label in labels { XCTAssertNotNil(frames[label], label) }
            XCTAssertLessThan(try XCTUnwrap(frames["Review update"]).maxX, try XCTUnwrap(frames["Discard changes"]).minX)
            state.updateDraftFromSaved()
            XCTAssertEqual(state.draft, latest)
            XCTAssertFalse(state.dirty)
            XCTAssertNil(state.newerSettings)
        }
    }

    func testMountedSaveTransitionsKeepFeedbackAndDiscardButtonStationary() throws {
        for width in [CGFloat(720), 1112] {
            for dark in [false, true] {
                let store = EbbStore(), state = store.preferencesState
                let settings = Settings(root: "", threads: 0, staleDays: 90, largeFile: "1GB", protect: [], backgroundScans: true, lowSpaceGb: 20)
                store.connection = .ready(try EbbClient(baseURL: XCTUnwrap(URL(string: "http://127.0.0.1:47439/api/v1")), token: "fixture"))
                store.settings = settings; state.accept(settings); state.root = "/owned/draft"
                let (host, window) = AppLibraryFixture.mount(PreferencesView(store: store, service: ServiceReviewFixture.service("running"))
                    .environment(\.colorScheme, dark ? .dark : .light), size: CGSize(width: width, height: 740))
                defer { window.contentView = nil }
                window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
                host.layoutSubtreeIfNeeded()
                let region = CGRect(x: 0, y: 652, width: width, height: 76)
                let labels = ["Discard changes", "Save all edits together"]
                let initial = try RenderedViewText.frames(in: host, labels: labels + ["Review changes"], region: region)
                let boxes = try labels.map { try XCTUnwrap(initial[$0]) }
                // Disabled AppKit labels are intentionally lower contrast.
                // OCR locates the words; painted pixels establish movement.
                let left = try RenderedHeadingPixels.leadingEdges(in: host, headings: boxes, minimumContrast: 0.08)
                let buttonTop = try RenderedHeadingPixels.topEdges(in: host, headings: [boxes[0]], minimumContrast: 0.08)[0]
                let feedbackAnchor = CGRect(x: boxes[1].minX, y: boxes[1].minY, width: 58, height: boxes[1].height)
                let feedbackTop = try RenderedHeadingPixels.topEdges(in: host, headings: [feedbackAnchor], minimumContrast: 0.2)[0]
                let feedbackLeft = boxes[1].minX - 4
                let feedbackRight = try XCTUnwrap(initial["Review changes"]).minX - 4
                let feedbackArea = CGRect(x: feedbackLeft, y: feedbackTop - 2,
                    width: feedbackRight - feedbackLeft, height: region.maxY - feedbackTop + 2)
                for phase in ["saving", "failed", "retry", "dirty"] {
                    state.saving = phase == "saving" || phase == "retry"
                    state.saveError = phase == "failed" ? "Could not save these preferences." : nil
                    host.layoutSubtreeIfNeeded()
                    let labels = ["Discard changes", state.saving ? "Waiting for the engine" : state.saveError != nil ? "Your edits are still here" : "Save all edits together"]
                    let current = try RenderedViewText.frames(in: host, labels: labels, region: region)
                    let boxes = try labels.map { try XCTUnwrap(current[$0], "\(phase): \($0)") }
                    let currentLeft = try RenderedHeadingPixels.leadingEdges(in: host, headings: boxes, minimumContrast: 0.08)
                    let currentTop = try RenderedHeadingPixels.topEdges(in: host, headings: [boxes[0]], minimumContrast: 0.08)[0]
                    XCTAssertEqual(currentTop, buttonTop, accuracy: 2, "\(phase) moves Discard changes vertically")
                    let paintedFeedback = try RenderedHeadingPixels.topEdges(in: host, headings: [feedbackAnchor], minimumContrast: 0.2)[0]
                    XCTAssertEqual(paintedFeedback, feedbackTop, accuracy: 2, "\(phase) moves footer feedback vertically")
                    let ending = state.saving ? "changes" : state.saveError != nil ? "details" : "together"
                    let rendered = try RenderedViewText.frames(in: host, labels: [ending], region: feedbackArea)
                    XCTAssertNotNil(rendered[ending], "\(phase) must show all of the feedback at \(width) points")
                    for index in labels.indices {
                        XCTAssertEqual(currentLeft[index], left[index], accuracy: 1, "\(phase) moves \(labels[index]) horizontally")
                        XCTAssertTrue(region.contains(boxes[index]), "Footer text must stay inside its pane")
                    }
                }
            }
        }
    }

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
                    let status = variant == "dirty" ? "Unsaved scan preferences" : variant == "saving" ? "Saving scan preferences" : variant == "failed" ? "Save needs attention" : variant == "saved" ? "Preferences saved" : "Scan and protection preferences"
                    let labels = [status, "Discard changes", variant == "saving" ? "Saving" : "Save preferences", "Appearance"]
                    let frames = try RenderedViewText.frames(in: host, labels: labels)
                    for label in labels { XCTAssertNotNil(frames[label], "\(variant) / \(width) / \(appearance): \(label)") }
                    let footer = try XCTUnwrap(frames["Discard changes"])
                    let top = try RenderedHeadingPixels.topEdges(in: host, headings: [footer], minimumContrast: 0.12)[0]
                    if let footerPosition { XCTAssertEqual(top, footerPosition, accuracy: 2) } else { footerPosition = top }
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
