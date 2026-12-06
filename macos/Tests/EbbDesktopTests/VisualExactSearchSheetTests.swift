import AppKit
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class VisualExactSearchSheetTests: XCTestCase {
    func testLongNamesKeepTheScopeWarningAndActionVisible() throws {
        let folder = "/SampleDisk/Coastal photos"
        let reference = ImageSearchLayoutFixture.preview(folder + "/Original with exceptionally long text — 東京 İstanbul.png", index: 0, time: "time")
        let candidate = ImageSearchLayoutFixture.preview(folder + "/Comparison with equally long text — Καλημέρα.png", index: 1, time: "time")
        let selection = VisualExactSearch(resultID: "layout", mode: .images, folder: folder, reference: reference,
            candidate: candidate, exactRevision: 0, replacesResult: true)
        for scheme: ColorScheme in [.light, .dark] {
            let view = VisualExactSearchSheet(selection: selection, search: { _ in }, close: {})
                .environment(\.colorScheme, scheme)
            let (host, window) = AppLibraryFixture.mount(view, size: NSHostingView(rootView: view).fittingSize,
                appearance: NSAppearance(named: scheme == .dark ? .darkAqua : .aqua))
            defer { window.contentView = nil }
            let labels = ["Find exact copies", "Coastal photos", "Reference file", "Comparison file", "Starting replaces", "Search for copies", "Cancel"]
            let frames = try RenderedViewText.frames(in: host, labels: labels, retryMissing: true)
            for label in labels { XCTAssertTrue(host.bounds.insetBy(dx: -1, dy: -1).contains(try XCTUnwrap(frames[label], label))) }
        }
    }

    func testAComparisonFromAnotherConnectionCannotReplaceTheEarlierDraft() async throws {
        let (store, _) = try await ImageSearchLayoutFixture.store()
        defer { store.imageSearch.cancel(clear: true) }
        store.engineCapabilities.insert("verified-folder-reference-v1")
        store.duplicateChoices.independentFolder = "/SampleDisk/Previous exact search"
        store.duplicateChoices.kept["previous-match"] = "/SampleDisk/Previous exact search/original.png"
        let draft = store.duplicateChoices.reviewDraft
        let selection = try XCTUnwrap(store.visualExactSearch())
        do {
            try await store.startVisualExactSearch(selection, source: selection.reference)
            XCTFail("An unrelated connection verified the comparison")
        } catch {
            XCTAssertEqual(store.duplicateMode, .images)
            XCTAssertEqual(store.duplicateChoices.reviewDraft, draft)
            XCTAssertEqual(store.duplicateChoices.independentFolder, "/SampleDisk/Previous exact search")
            XCTAssertNil(store.folderDuplicateSearch.phase.displayed)
        }
    }
}
