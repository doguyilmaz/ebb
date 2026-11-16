import AppKit
import EbbCore
import EbbRuntime
import XCTest
@testable import EbbDesktop

@MainActor
final class DuplicatePreviewCacheTests: XCTestCase {
    private func request(_ name: String, result: String = "result", inode: UInt64 = 1) -> DuplicatePreviewRequest {
        .init(path: "/fixture/" + name, logicalBytes: 32, modified: 1, resultTime: result,
              stamp: .init(dev: 1, ino: inode, size: 32, modified: 1, changed: 1, mode: 420, links: 1))
    }
    private func image(width: Int = 32) throws -> NSImage {
        let bitmap = try XCTUnwrap(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: 32, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        let image = NSImage(size: NSSize(width: width, height: 32)); image.addRepresentation(bitmap)
        return image
    }
    func testRecreatedPreviewIsReadySynchronouslyWithoutReadingAgain() throws {
        let cache = DuplicatePreviewCache(), request = request("image.png"), image = try image()
        cache.insert(image, detail: "32 × 32", for: request)
        let state = DuplicatePreviewState(load: { _ in XCTFail("An opened preview must be reused without another read"); throw DuplicatePreviewError.unavailable }, cache: cache, request: request)
        guard case let .ready(restored, detail) = state.phase else { return XCTFail("Recreated card must not show an unloaded placeholder") }
        XCTAssertTrue(restored === image); XCTAssertEqual(detail, "32 × 32")
        state.cancel(); state.start(request)
        guard case let .ready(reopened, _) = state.phase else { return XCTFail("Explicit reopening should also reuse the existing preview") }
        XCTAssertTrue(reopened === image)
    }
    func testLeastRecentlyUsedPreviewIsEvictedAndClearReleasesImages() throws {
        let cache = DuplicatePreviewCache(capacity: 2), a = request("a.png"), b = request("b.png"), c = request("c.png")
        var retained: NSImage? = try image(); weak var released = retained
        cache.insert(try XCTUnwrap(retained), detail: "a", for: a); retained = nil
        cache.insert(try image(), detail: "b", for: b)
        XCTAssertNotNil(cache.preview(for: a))
        cache.insert(try image(), detail: "c", for: c)
        XCTAssertNil(cache.preview(for: b)); XCTAssertNotNil(cache.preview(for: a)); XCTAssertNotNil(released)
        cache.clear(); XCTAssertNil(cache.preview(for: a)); XCTAssertNil(released)
    }
    func testChangedFileIdentityOrResultNeverReusesTheOldPreview() throws {
        let cache = DuplicatePreviewCache(), original = request("image.png")
        cache.insert(try image(), detail: "old", for: original)
        XCTAssertNil(cache.preview(for: request("image.png", inode: 2)))
        XCTAssertNotNil(cache.preview(for: original))
        XCTAssertNil(cache.preview(for: request("image.png", result: "new")))
        XCTAssertNil(cache.preview(for: original), "Showing a new result must evict the preceding result even when the page was closed during refresh")
    }
    func testUnverifiedOversizedAndExcessPreviewsAreNotRetained() throws {
        let cache = DuplicatePreviewCache(capacity: 100)
        let unverified = DuplicatePreviewRequest(path: "/fixture/image.png", logicalBytes: 32, modified: 1, resultTime: "result")
        cache.insert(try image(), detail: "unverified", for: unverified)
        XCTAssertNil(cache.preview(for: unverified))
        cache.insert(try image(width: 769), detail: "oversized", for: request("large.png"))
        XCTAssertNil(cache.preview(for: request("large.png")))
        for index in 0..<9 { cache.insert(try image(), detail: "bounded", for: request("\(index).png")) }
        XCTAssertNil(cache.preview(for: request("0.png")))
        for index in 1..<9 { XCTAssertNotNil(cache.preview(for: request("\(index).png"))) }
    }
}
