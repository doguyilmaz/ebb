import AppKit
import Combine
import EbbCore
import EbbRuntime
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class DuplicatePaginationTests: XCTestCase {
    private func request(_ name: String = "document.pdf", result: String = "result", inode: UInt64 = 1) -> DuplicatePreviewRequest {
        .init(path: "/fixture/" + name, logicalBytes: 32, modified: 1, resultTime: result,
              stamp: .init(dev: 1, ino: inode, size: 32, modified: 1, changed: 1, mode: 420, links: 1))
    }
    private func image() throws -> NSImage {
        let context = try XCTUnwrap(CGContext(data: nil, width: 300, height: 440, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(CGColor(gray: 1, alpha: 1)); context.fill(CGRect(x: 0, y: 0, width: 300, height: 440))
        context.setFillColor(CGColor(red: 0.2, green: 0.45, blue: 0.65, alpha: 1)); context.fill(CGRect(x: 30, y: 360, width: 150, height: 24))
        context.setFillColor(CGColor(gray: 0.65, alpha: 1))
        for row in 0..<10 { context.fill(CGRect(x: 30, y: 320 - row * 22, width: row % 3 == 0 ? 170 : 240, height: 5)) }
        let bitmap = NSBitmapImageRep(cgImage: try XCTUnwrap(context.makeImage()))
        let image = NSImage(size: NSSize(width: 300, height: 440)); image.addRepresentation(bitmap); return image
    }
    private func pixels(_ image: NSImage) throws -> CGImage {
        try XCTUnwrap((image.representations.first as? NSBitmapImageRep)?.cgImage)
    }

    func testPagesHaveSeparateCacheKeysAndRecreatedCardsRestoreTheirLastOpenedPage() throws {
        let cache = DuplicatePreviewCache(capacity: 2), first = request(), second = request().selectingPage(2), image = try image()
        cache.insert(image, detail: "Page 1 of 3", pageCount: 3, for: first)
        cache.insert(image, detail: "Page 2 of 3", pageCount: 3, for: second)
        XCTAssertNotEqual(first, second)
        let state = DuplicatePreviewState(load: { _ in XCTFail("Warm page should not reread the file"); throw DuplicatePreviewError.unavailable }, cache: cache, request: first)
        XCTAssertEqual(state.pageNumber, 2); XCTAssertEqual(state.pageCount, 3)
        guard case let .ready(_, detail) = state.phase else { return XCTFail("Opened page was not restored") }
        XCTAssertEqual(detail, "Page 2 of 3")
        state.showPage(1, for: first); XCTAssertEqual(state.pageNumber, 1); XCTAssertFalse(state.isLoading)
        cache.insert(image, detail: "Page 3 of 3", pageCount: 3, for: first.selectingPage(3))
        XCTAssertNil(cache.preview(for: second), "Page images share the same bounded LRU capacity")
        XCTAssertNil(cache.mostRecentPage(for: request(inode: 2)))
        XCTAssertNil(cache.mostRecentPage(for: request(result: "new")))
        XCTAssertNil(cache.preview(for: first))
    }

    func testLinkAlignsTheVerifiedPairAndLeavesAnUnopenedPreviewIdle() throws {
        let kept = request("kept.pdf")
        let compared = request("compared.pdf", inode: 2)
        let replaced = request("compared.pdf", inode: 3)
        let cached = DuplicatePreviewCache()
        let bitmap = try image()
        cached.insert(bitmap, detail: "Page 1 of 3", pageCount: 3, for: compared)
        cached.insert(bitmap, detail: "Page 2 of 3", pageCount: 3, for: compared.selectingPage(2))
        cached.insert(bitmap, detail: "Page 1 of 3", pageCount: 3, for: kept)
        let source = DuplicatePreviewState(cache: cached, request: kept)
        let unopened = DuplicatePreviewState()
        let link = DuplicatePDFPageLink()
        link.attach(source, for: kept)
        link.attach(unopened, for: compared)

        link.align(keeping: kept, compared: compared)
        guard case .idle = unopened.phase else { return XCTFail("Linking must not open an idle preview") }
        XCTAssertNil(link.page(for: compared))
        XCTAssertEqual(link.page(for: kept), 1)

        let target = DuplicatePreviewState(cache: cached, request: compared)
        XCTAssertEqual(target.pageNumber, 2)
        link.attach(target, for: compared)
        link.detach(unopened, for: compared)
        link.align(keeping: kept, compared: compared)
        XCTAssertEqual(target.pageNumber, 1)
        link.move(replaced, to: 2)
        XCTAssertFalse(target.showPage(2, for: replaced, followingLinkedPage: true))
        XCTAssertEqual(target.pageNumber, 1)
        link.detach(target, for: compared)
        XCTAssertNil(link.page(for: compared))
        link.move(compared, to: 2)
        XCTAssertEqual(target.pageNumber, 1)
    }

    func testLinkedPageRetargetsAReadingPaneWithoutClearingItsVisiblePage() async throws {
        let gate = DuplicatePreviewGate(), cache = DuplicatePreviewCache(), request = request()
        let bitmap = try image()
        cache.insert(bitmap, detail: "Page 3 of 3", pageCount: 3, for: request.selectingPage(3))
        cache.insert(bitmap, detail: "Page 1 of 3", pageCount: 3, for: request)
        let preview = DuplicatePreviewState(load: { incoming in
            XCTAssertEqual(incoming.page, 2)
            return try await gate.load()
        }, cache: cache, request: request)
        let link = DuplicatePDFPageLink()
        link.attach(preview, for: request)
        let firstContent = preview.contentID
        link.move(request, to: 2)
        await gate.waitUntilStarted()
        XCTAssertTrue(preview.isLoading)
        XCTAssertEqual(preview.pageNumber, 1)
        XCTAssertEqual(preview.contentID, firstContent)
        XCTAssertEqual(link.page(for: request), 2)
        link.move(request, to: 1)
        XCTAssertFalse(preview.isLoading)
        XCTAssertEqual(preview.pageNumber, 1)
        XCTAssertEqual(preview.contentID, firstContent)
        link.move(request, to: 3)
        XCTAssertEqual(preview.pageNumber, 3)
        XCTAssertNotEqual(preview.contentID, firstContent)
        await gate.release(.init(image: try pixels(bitmap), detail: "Page 2 of 3", pageCount: 3))
        XCTAssertNil(cache.preview(for: request.selectingPage(2)))
    }

    func testPendingPageKeepsTheVisibleImageAndOnlyCommitsItsNumberOnSuccess() async throws {
        let gate = DuplicatePreviewGate(), cache = DuplicatePreviewCache(), request = request(), first = try image()
        cache.insert(first, detail: "Page 1 of 3", pageCount: 3, for: request)
        let state = DuplicatePreviewState(load: { request in XCTAssertEqual(request.page, 2); return try await gate.load() }, cache: cache, request: request)
        state.showPage(2, for: request); await gate.waitUntilStarted()
        XCTAssertTrue(state.isLoading); XCTAssertEqual(state.pageNumber, 1)
        guard case let .ready(visible, _) = state.phase else { return XCTFail("Paging must not flash an empty well") }
        XCTAssertTrue(visible === first)
        let completed = expectation(description: "Second page committed")
        let subscription = state.$isLoading.dropFirst().filter { !$0 }.sink { _ in completed.fulfill() }
        await gate.release(.init(image: try pixels(image()), detail: "Page 2 of 3", pageCount: 3))
        await fulfillment(of: [completed], timeout: 3); subscription.cancel()
        XCTAssertEqual(state.pageNumber, 2); XCTAssertEqual(state.pageCount, 3)
        XCTAssertEqual(cache.preview(for: request.selectingPage(2))?.detail, "Page 2 of 3")
        state.showPage(0, for: request); state.showPage(4, for: request)
        XCTAssertFalse(state.isLoading); XCTAssertEqual(state.pageNumber, 2)
    }

    func testCancelledPageCannotReplaceARestoredPageOrEnterTheCache() async throws {
        let gate = DuplicatePreviewGate(), cache = DuplicatePreviewCache(), request = request(), image = try image()
        cache.insert(image, detail: "Page 1 of 2", pageCount: 2, for: request)
        let state = DuplicatePreviewState(load: { _ in try await gate.load() }, cache: cache, request: request)
        state.showPage(2, for: request); await gate.waitUntilStarted()
        let retired = state.cancel(); state.start(request)
        await gate.release(.init(image: try pixels(image), detail: "Page 2 of 2", pageCount: 2))
        await retired?.value
        // The gate resumes the retired task; state/cache authority was already revoked.
        XCTAssertFalse(state.isLoading); XCTAssertEqual(state.pageNumber, 1)
        guard case let .ready(_, detail) = state.phase else { return XCTFail("Restored page disappeared") }
        XCTAssertEqual(detail, "Page 1 of 2")
        XCTAssertNil(cache.preview(for: request.selectingPage(2)))
    }

    func testUnavailableNextPageRetainsTheOpenPageAndItsInspection() async throws {
        let gate = DuplicatePreviewGate(), cache = DuplicatePreviewCache(), request = request(), first = try image()
        let next = request.selectingPage(2)
        cache.insert(first, detail: "Page 1 of 3", pageCount: 3, for: request)
        let state = DuplicatePreviewState(load: { received in
            XCTAssertEqual(received, next)
            return try await gate.load()
        }, cache: cache, request: request)
        let identity = state.contentID
        let failed = expectation(description: "Next page read finished")
        let subscription = state.$isLoading.dropFirst().filter { !$0 }.sink { _ in failed.fulfill() }
        state.showPage(2, for: request)
        await gate.waitUntilStarted()
        await gate.fail(with: .unavailable)
        await fulfillment(of: [failed], timeout: 3)
        subscription.cancel()
        XCTAssertEqual(state.pageNumber, 1)
        XCTAssertEqual(state.failedPage, next)
        XCTAssertEqual(state.contentID, identity)
        guard case let .ready(visible, _) = state.phase else { return XCTFail("A failed read blanked the open page") }
        XCTAssertTrue(visible === first)

        let completed = expectation(description: "Retry opened page 2")
        let retrySubscription = state.$isLoading.dropFirst().filter { !$0 }.sink { _ in completed.fulfill() }
        state.retryPage()
        await gate.waitUntilStarted()
        await gate.release(.init(image: try pixels(image()), detail: "Page 2 of 3", pageCount: 3))
        await fulfillment(of: [completed], timeout: 3)
        retrySubscription.cancel()
        XCTAssertEqual(state.pageNumber, 2)
        XCTAssertNotEqual(state.contentID, identity)
        XCTAssertNil(state.failedPage)
        XCTAssertEqual(cache.preview(for: next)?.detail, "Page 2 of 3")
    }

    func testAChangedDocumentClearsTheOpenPageInsteadOfOfferingARetry() async throws {
        let cache = DuplicatePreviewCache(), request = request()
        cache.insert(try image(), detail: "Page 1 of 3", pageCount: 3, for: request)
        let state = DuplicatePreviewState(load: { _ in throw DuplicatePreviewError.changed }, cache: cache, request: request)
        let completed = expectation(description: "Changed file reported")
        let subscription = state.$isLoading.dropFirst().filter { !$0 }.sink { _ in completed.fulfill() }
        state.showPage(2, for: request)
        await fulfillment(of: [completed], timeout: 3)
        subscription.cancel()
        guard case .failed(_, retry: nil) = state.phase else { return XCTFail("A changed document must retire its preview") }
        XCTAssertNil(cache.preview(for: request))
        XCTAssertNil(state.failedPage)
        state.retryPage()
        state.retryPreview()
        XCTAssertFalse(state.isLoading)
    }

    func testInitialUnavailablePreviewCanRetryTheSameRequest() async throws {
        let gate = DuplicatePreviewGate(), request = request()
        let state = DuplicatePreviewState(load: { received in
            XCTAssertEqual(received, request)
            return try await gate.load()
        })
        let failed = expectation(description: "Initial read failure shown")
        let subscription = state.$isLoading.dropFirst().filter { !$0 }.sink { _ in failed.fulfill() }
        state.start(request)
        await gate.waitUntilStarted()
        await gate.fail(with: .unavailable)
        await fulfillment(of: [failed], timeout: 3)
        subscription.cancel()
        guard case let .failed(_, retry) = state.phase else { return XCTFail("Initial failure should show a retry") }
        XCTAssertEqual(retry, request)
        let completed = expectation(description: "Retry opened page 1")
        let retrySubscription = state.$isLoading.dropFirst().filter { !$0 }.sink { _ in completed.fulfill() }
        state.retryPreview()
        await gate.waitUntilStarted()
        await gate.release(.init(image: try pixels(image()), detail: "Page 1 of 3", pageCount: 3))
        await fulfillment(of: [completed], timeout: 3)
        retrySubscription.cancel()
        guard case .ready = state.phase else { return XCTFail("Retry should reopen the preview") }
    }

    func testLoadedPageControlsFitBothPairedPreviewSizesAndAppearances() throws {
        for dark in [false, true] {
            for height in [100.0, 220.0, 480.0] {
                let cache = DuplicatePreviewCache(), request = request()
                cache.insert(try image(), detail: "Page 12 of 120", pageCount: 120, for: request.selectingPage(12))
                let view = DuplicatePreviewCard(request: request, kept: true, previewHeight: height, cache: cache)
                let (host, window) = AppLibraryFixture.mount(view.font(EbbTheme.body).buttonStyle(EbbButtonStyle()).environment(\.colorScheme, dark ? .dark : .light).background(EbbTheme.paper), size: CGSize(width: 320, height: height))
                defer { window.contentView = nil }; window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua); host.layoutSubtreeIfNeeded()
                if let directory = ProcessInfo.processInfo.environment["EBB_DUPLICATE_RENDER_DIR"] {
                    let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds)); host.cacheDisplay(in: host.bounds, to: bitmap)
                    try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: directory).appendingPathComponent("pdf-pages-\(Int(height))-\(dark ? "dark" : "light").png"))
                }
                // Inspect the actual controls/footer, not the document's own graphics,
                // which can redirect Vision's whole-image text segmentation.
                let footer = CGRect(x: 0, y: host.isFlipped ? host.bounds.height - 32 : 0, width: host.bounds.width, height: 32)
                var labels = try RenderedViewText.frames(in: host, labels: ["Page", "of 120"], region: footer)
                // Separate the total from the editable number: in the combined
                // line Vision misreads visible "of" as "ot" in dark appearance.
                if labels["of 120"] == nil {
                    let totalRegion = CGRect(x: footer.midX, y: footer.minY, width: footer.width / 2, height: footer.height)
                    labels.merge(try RenderedViewText.frames(in: host, labels: ["of 120"], region: totalRegion)) { _, new in new }
                }
                print("PDF_PAGE_LAYOUT height=\(height) dark=\(dark) labels=\(labels)")
                let page = try XCTUnwrap(labels["Page"]), count = try XCTUnwrap(labels["of 120"])
                let canvas = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? DuplicateImageInspectionView }.first)
                let image = canvas.convert(canvas.bounds, to: host)
                for frame in [page, count] {
                    XCTAssertTrue(footer.contains(frame))
                    XCTAssertFalse(image.intersects(frame), "Pagination must have its own space inside the preview well")
                }
            }
        }
    }
}
