import AppKit
import EbbCore
import EbbRuntime
import XCTest
@testable import EbbDesktop

@MainActor
final class PDFComparisonPreviewTests: XCTestCase {
    func testChangingTheCandidateKeepsJustTheSameCatalogReferenceUntilVerification() async throws {
        let state = PDFComparisonPreviewState()
        let (first, preview) = try fixture()
        let newCandidate = ImageSearchLayoutFixture.preview("/SampleDisk/another.pdf", index: 3, time: first.reference.resultTime)
        let next = PDFComparisonPreviewRequest(resultID: first.resultID, reference: first.reference, candidate: newCandidate)
        await state.load(first) { _ in [preview, preview] }
        let previous = try XCTUnwrap(state.snapshot)
        let gate = ReviewResponseGate(endpoint: "next candidate")
        let pending = Task {
            await state.load(next) { _ in await gate.pause("next candidate"); return [preview, preview] }
        }
        await gate.waitUntilHeld()
        XCTAssertNil(state.displayed(for: next))
        XCTAssertEqual(state.referenceFrame(for: next)?.id, previous.frames[0].id)
        XCTAssertNil(state.referenceFrame(for: selecting(2, in: next)))
        let differentCatalog = PDFComparisonPreviewRequest(resultID: "replacement", reference: first.reference, candidate: newCandidate)
        XCTAssertNil(state.referenceFrame(for: differentCatalog))
        await gate.release()
        await pending.value
        let completed = try XCTUnwrap(state.displayed(for: next))
        XCTAssertEqual(completed.frames[0].id, previous.frames[0].id)
        XCTAssertNotEqual(completed.frames[1].id, previous.frames[1].id)
        await state.load(first) { _ in throw DuplicatePreviewError.changed }
        XCTAssertNil(state.referenceFrame(for: first), "Changed-file evidence retires the retained reference")
    }

    func testWaitingPageKeepsBothPreviousFramesAndLateReadCannotReplaceAnotherPage() async throws {
        let state = PDFComparisonPreviewState()
        let (first, preview) = try fixture()
        let second = selecting(2, in: first), third = selecting(3, in: first)
        await state.load(first) { _ in [preview, preview] }
        let firstIDs = try XCTUnwrap(state.snapshot?.frames.map(\.id))
        let gate = ReviewResponseGate(endpoint: "page two")
        let pending = Task {
            await state.load(second) { _ in await gate.pause("page two"); return [preview, preview] }
        }
        await gate.waitUntilHeld()
        XCTAssertEqual(state.displayed(for: second)?.frames.map(\.id), firstIDs)
        XCTAssertEqual(state.displayed(for: second)?.frames.map(\.request.page), [1, 1])
        await state.load(third) { _ in [preview, preview] }
        await gate.release()
        await pending.value
        XCTAssertEqual(state.snapshot?.frames.map(\.request.page), [3, 3])
        XCTAssertNil(state.failure)
    }

    func testRetryableFailureKeepsTheLastPageButChangedFileRetiresBothFrames() async throws {
        let state = PDFComparisonPreviewState()
        let (first, preview) = try fixture()
        let second = selecting(2, in: first)
        await state.load(first) { _ in [preview, preview] }
        await state.load(second) { _ in throw DuplicatePreviewError.unavailable }
        XCTAssertEqual(state.displayed(for: second)?.request, first)
        XCTAssertEqual(state.failure?.request, second)
        XCTAssertEqual(state.failure?.canRetry, true)
        await state.load(second) { _ in throw DuplicatePreviewError.changed }
        XCTAssertNil(state.snapshot)
        XCTAssertEqual(state.failure?.canRetry, false)
        await state.load(second) { _ in [preview, preview] }
        XCTAssertEqual(state.snapshot?.frames.map(\.request.page), [2, 2])
        state.invalidate(first.reference, resultID: first.resultID, message: "Outdated detail")
        XCTAssertNotNil(state.snapshot)
        state.invalidate(second.reference, resultID: second.resultID, message: "Changed file")
        XCTAssertNil(state.snapshot)
    }

    private func fixture() throws -> (PDFComparisonPreviewRequest, DuplicatePreview) {
        let catalog = ImageCatalogRequest(id: "pdf-pages", path: ImageSearchLayoutFixture.folder, kind: .pdf)
        let result = ImageSearchLayoutFixture.result(catalog, count: 2)
        let request = PDFComparisonPreviewRequest(resultID: result.id, reference: result.comparison.reference,
            candidate: result.comparison.ranked.first?.candidate)
        let image = try ImageSearchLayoutFixture.image(0)
        let bitmap = try XCTUnwrap(image.cgImage(forProposedRect: nil, context: nil, hints: nil))
        return (request, DuplicatePreview(image: bitmap, detail: "Fixture preview", pageCount: 12))
    }

    private func selecting(_ page: Int, in request: PDFComparisonPreviewRequest) -> PDFComparisonPreviewRequest {
        .init(resultID: request.resultID, reference: request.reference.selectingPage(page), candidate: request.candidate?.selectingPage(page))
    }
}
