import AppKit
import Combine
import EbbCore
import EbbRuntime
import XCTest
@testable import EbbDesktop

@MainActor
final class DuplicateDetailStateTests: XCTestCase {
    private var request: DuplicatePreviewRequest {
        .init(path: "/fixture/report.pdf", logicalBytes: 32, modified: 1, resultTime: "result",
              stamp: .init(dev: 1, ino: 1, size: 32, modified: 1, changed: 1, mode: 420, links: 1))
    }

    private func image() throws -> NSImage {
        let context = try XCTUnwrap(CGContext(data: nil, width: 32, height: 32, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(CGColor(gray: 0.4, alpha: 1)); context.fill(CGRect(x: 0, y: 0, width: 32, height: 32))
        let bitmap = NSBitmapImageRep(cgImage: try XCTUnwrap(context.makeImage()))
        let image = NSImage(size: NSSize(width: 32, height: 32)); image.addRepresentation(bitmap)
        return image
    }

    private func pixels(_ image: NSImage) throws -> CGImage {
        try XCTUnwrap((image.representations.first as? NSBitmapImageRep)?.cgImage)
    }

    func testDetailLoadingKeepsTheImageAndContentIdentityAndCoalescesRepeatedZooms() async throws {
        let cache = DuplicatePreviewCache(), gate = DuplicatePreviewGate(), first = try image(), request = request
        cache.insert(first, detail: "Page 1 of 3", pageCount: 3, for: request)
        let read = expectation(description: "One inspection read")
        let state = DuplicatePreviewState(load: { received in
            XCTAssertEqual(received, request.selectingResolution(.inspection)); read.fulfill()
            return try await gate.load()
        }, cache: cache, request: request)
        let identity = state.contentID
        state.improveDetail(); await gate.waitUntilStarted()
        for _ in 0..<8 { state.improveDetail() }
        XCTAssertTrue(state.isLoadingDetail); XCTAssertEqual(state.contentID, identity)
        guard case .ready(let current, _) = state.phase else { return XCTFail("Detail must not blank the image") }
        XCTAssertTrue(current === first)
        let completed = expectation(description: "Detailed image committed")
        let subscription = state.$isLoading.dropFirst().filter { !$0 }.sink { _ in completed.fulfill() }
        await gate.release(.init(image: try pixels(first), detail: "Page 1 of 3", pageCount: 3))
        await fulfillment(of: [read, completed], timeout: 3); subscription.cancel()
        XCTAssertEqual(state.contentID, identity)
        XCTAssertEqual(cache.bestRequest(for: request), request.selectingResolution(.inspection))
        state.improveDetail(); XCTAssertFalse(state.isLoading)
    }

    func testCancellationRevokesDetailBeforeAnotherPageAndRejectsItsLateCacheWrite() async throws {
        let cache = DuplicatePreviewCache(), gate = DuplicatePreviewGate(), first = try image(), request = request
        cache.insert(first, detail: "Page 2 of 3", pageCount: 3, for: request.selectingPage(2))
        cache.insert(first, detail: "Page 1 of 3", pageCount: 3, for: request)
        let state = DuplicatePreviewState(load: { _ in try await gate.load() }, cache: cache, request: request)
        state.improveDetail(); await gate.waitUntilStarted()
        let retired = state.cancel()
        state.start(request.selectingPage(2))
        let identity = state.contentID
        await gate.release(.init(image: try pixels(first), detail: "Old detail", pageCount: 3))
        await retired?.value
        XCTAssertEqual(state.pageNumber, 2); XCTAssertEqual(state.contentID, identity)
        XCTAssertNil(cache.preview(for: request.selectingResolution(.inspection)))
        guard case .ready(_, let label) = state.phase else { return XCTFail("New page disappeared") }
        XCTAssertEqual(label, "Page 2 of 3")
    }

    func testPageNavigationCanInterruptAnInspectionRead() async throws {
        let cache = DuplicatePreviewCache(), gate = DuplicatePreviewGate(), first = try image(), request = request
        cache.insert(first, detail: "Page 2 of 3", pageCount: 3, for: request.selectingPage(2))
        cache.insert(first, detail: "Page 1 of 3", pageCount: 3, for: request)
        let state = DuplicatePreviewState(load: { _ in try await gate.load() }, cache: cache, request: request)
        state.improveDetail(); await gate.waitUntilStarted()
        state.showPage(2, for: request)
        XCTAssertEqual(state.pageNumber, 2); XCTAssertFalse(state.isLoading)
        await gate.release()
    }

    func testUnavailableDetailKeepsTheThumbnailWithAnExplicitRetry() async throws {
        let cache = DuplicatePreviewCache(), first = try image(), request = request
        cache.insert(first, detail: "Page 1 of 3", pageCount: 3, for: request)
        let reads = expectation(description: "Initial detail and explicit retry only"); reads.expectedFulfillmentCount = 2
        let state = DuplicatePreviewState(load: { _ in reads.fulfill(); throw DuplicatePreviewError.unavailable }, cache: cache, request: request,
                                          fileChanged: { XCTFail("An unavailable file is not evidence of a changed copy") })
        for retry in [false, true] {
            let completed = expectation(description: "Detail failure reported")
            let subscription = state.$isLoading.dropFirst().filter { !$0 }.sink { _ in completed.fulfill() }
            if retry { state.retryDetail() } else { state.improveDetail() }
            await fulfillment(of: [completed], timeout: 3); subscription.cancel()
            XCTAssertNotNil(state.detailFailure)
            guard case .ready(let current, _) = state.phase else { return XCTFail("Transient failure must keep the thumbnail") }
            XCTAssertTrue(current === first)
            state.improveDetail(); XCTAssertFalse(state.isLoading, "Ordinary zoom must not create a retry loop")
        }
        await fulfillment(of: [reads], timeout: 3)
    }

    func testChangedFileInvalidatesTheVisiblePreviewAndAllItsCachedPages() async throws {
        let cache = DuplicatePreviewCache(), first = try image(), request = request
        cache.insert(first, detail: "Page 2 of 3", pageCount: 3, for: request.selectingPage(2))
        cache.insert(first, detail: "Page 1 of 3", pageCount: 3, for: request)
        var changed = 0
        let state = DuplicatePreviewState(load: { _ in throw DuplicatePreviewError.changed }, cache: cache, request: request,
                                          fileChanged: { changed += 1 })
        let completed = expectation(description: "Changed file rejected")
        let subscription = state.$isLoading.dropFirst().filter { !$0 }.sink { _ in completed.fulfill() }
        state.improveDetail()
        await fulfillment(of: [completed], timeout: 3); subscription.cancel()
        guard case .failed = state.phase else { return XCTFail("A known changed file must not remain presented as a current preview") }
        XCTAssertEqual(changed, 1)
        XCTAssertNil(cache.mostRecentPage(for: request)); XCTAssertEqual(cache.decodedBytes, 0)
    }
}
