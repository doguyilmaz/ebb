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
    private func image(width: Int = 32, height: Int = 32) throws -> NSImage {
        let bitmap = try XCTUnwrap(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        let image = NSImage(size: NSSize(width: width, height: height)); image.addRepresentation(bitmap)
        return image
    }
    func testPressureReleasesIdleImagesWithoutReopeningRetiredResultsOrRetainingCache() throws {
        weak var releasedCache: DuplicatePreviewCache?
        weak var releasedImage: NSImage?
        do {
            let cache = DuplicatePreviewCache()
            releasedCache = cache
            let current = request("photo.png")
            cache.replaceExactResult(nil, with: exactResult("result", copies: [current]))
            try autoreleasepool {
                let bitmap = try image()
                releasedImage = bitmap
                cache.insert(bitmap, detail: "current", for: current)
            }
            XCTAssertNotNil(releasedImage)
            cache.evictPreviews()
            XCTAssertNil(releasedImage)
            XCTAssertNil(cache.mostRecentPage(for: current))
            cache.insert(try image(), detail: "old", for: request("photo.png", result: "old"))
            XCTAssertEqual(cache.decodedBytes, 0)
            cache.insert(try image(), detail: "current", for: current)
            XCTAssertNotNil(cache.preview(for: current))
        }
        XCTAssertNil(releasedCache)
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
        cache.evictPreviews()
        guard case let .ready(visible, _) = state.phase else { return XCTFail("Eviction hid the active image") }
        XCTAssertTrue(visible === image)
    }

    func testPhotoInspectionFollowsItsVerifiedBitmapAndExpiresWithIt() throws {
        let cache = DuplicatePreviewCache(capacity: 2), photo = request("photo.png")
        let image = try image()
        cache.insert(image, detail: "32 × 32", for: photo)
        let bookmark = try XCTUnwrap(cache.inspection(for: photo))
        bookmark.position = .init(zoom: 2.5, center: .init(x: 0.3, y: 0.7))
        let detail = photo.selectingResolution(.inspection)
        cache.insert(image, detail: "32 × 32", for: detail)
        let returning = DuplicatePreviewState(cache: cache, request: photo)
        XCTAssertTrue(returning.inspectionBookmark === bookmark)
        let other = request("other.png", inode: 2)
        cache.insert(image, detail: "32 × 32", for: other)
        XCTAssertNil(cache.inspection(for: other)?.position)
        let pdf = request("document.pdf", inode: 3)
        cache.insert(image, detail: "Page 1 of 2", pageCount: 2, for: pdf)
        XCTAssertNil(cache.inspection(for: pdf))
        XCTAssertNil(cache.inspection(for: detail))
        XCTAssertNil(returning.inspectionBookmark)
        cache.insert(image, detail: "32 × 32", for: photo)
        XCTAssertNil(cache.inspection(for: photo)?.position)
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

    func testExactResultRetainsTheOpenedPDFPageAcrossReferenceAndBack() throws {
        let choices = DuplicateChoices(), cache = choices.previews
        let kept = request("report.pdf", result: "all-1")
        let compared = request("copy.pdf", result: "all-1", inode: 2)
        let opened = kept.selectingPage(2).selectingResolution(.inspection)
        let keptImage = try image(), comparedImage = try image()
        let broad = exactResult("all-1", copies: [kept, compared])
        choices.resetResultChoices(for: broad)
        cache.insert(keptImage, detail: "page two", pageCount: 2, for: opened)
        cache.insert(comparedImage, detail: "page one", pageCount: 2, for: compared)
        let initialBytes = cache.decodedBytes

        let reference = exactResult("one", copies: [kept, compared], reference: kept.path)
        choices.resetResultChoices(for: reference, replacing: broad)
        XCTAssertNil(cache.preview(for: opened), "The old result cannot address a carried bitmap")
        cache.insert(try image(), detail: "late old response", pageCount: 2, for: opened)
        let newKept = request("report.pdf", result: "one")
        let restored = DuplicatePreviewState(load: { _ in
            XCTFail("The verified page should reopen without reading again")
            throw DuplicatePreviewError.unavailable
        }, cache: cache, request: newKept)
        guard case .ready(let bitmap, _) = restored.phase else { return XCTFail("The open page disappeared") }
        XCTAssertTrue(bitmap === keptImage)
        XCTAssertEqual(restored.pageNumber, 2)
        XCTAssertEqual(cache.decodedBytes, initialBytes)

        let allAgain = exactResult("all-2", copies: [kept, compared])
        choices.resetResultChoices(for: allAgain, replacing: reference)
        let other = request("copy.pdf", result: "all-2", inode: 2)
        XCTAssertTrue(cache.preview(for: other)?.image === comparedImage)
        XCTAssertEqual(cache.decodedBytes, initialBytes)
    }

    func testExactResultDropsUnprovedCopiesAndRejectsRetiredReads() throws {
        let cache = DuplicatePreviewCache()
        let kept = request("image.png", result: "old"), compared = request("copy.png", result: "old", inode: 2)
        let previous = exactResult("old", copies: [kept, compared])
        let bitmap = try image()
        let newKept = request("image.png", result: "new")
        let newCompared = request("copy.png", result: "new", inode: 2)
        let changed = request("copy.png", result: "new", inode: 3)
        for (replacement, keepsFirst) in [
            (exactResult("new", copies: [kept, changed]), true),
            (exactResult("new", copies: [kept, compared], digest: "different"), false),
            (exactResult("new", copies: [kept, compared], verification: nil), false),
            (exactResult("new", copies: [kept, compared], root: "/other"), false),
            (exactResult("new", copies: []), false)
        ] {
            cache.replaceExactResult(nil, with: previous)
            cache.insert(bitmap, detail: "kept", for: kept)
            cache.insert(bitmap, detail: "compared", for: compared)
            cache.replaceExactResult(previous, with: replacement)
            cache.insert(bitmap, detail: "late", for: compared)
            XCTAssertEqual(cache.preview(for: newKept) != nil, keepsFirst)
            XCTAssertNil(cache.preview(for: newCompared))
            XCTAssertNil(cache.preview(for: changed))
        }
        cache.replaceExactResult(previous, with: nil)
        cache.insert(bitmap, detail: "retired", for: kept)
        XCTAssertEqual(cache.decodedBytes, 0)
        XCTAssertNil(cache.preview(for: kept))
    }

    private func exactResult(_ time: String, copies: [DuplicatePreviewRequest], reference: String? = nil,
                             digest: String? = "sha256", verification: String? = "stable-files-v1",
                             root: String = "/fixture") -> DuplicateResult {
        let group = DuplicateGroup(size: 32, copies: copies.map {
            DuplicateCopy(path: $0.path, mtime: $0.modified, stamp: $0.stamp)
        }, contentHash: digest)
        return DuplicateResult(root: root, time: time, groups: [group], verification: verification, referencePath: reference)
    }

    func testPhotoDimensionsBelongToTheExactPreviewObservation() throws {
        let cache = DuplicatePreviewCache(), original = request("image.png")
        cache.insert(try image(), detail: "6048 × 4024", for: original.selectingResolution(.inspection))
        let state = DuplicatePreviewState(cache: cache, request: original)
        XCTAssertEqual(state.photoDimensions(for: original), "6048 × 4024")
        XCTAssertNil(state.photoDimensions(for: request("image.png", inode: 2)))
        XCTAssertNil(state.photoDimensions(for: request("image.png", result: "new")))
        XCTAssertNil(state.photoDimensions(for: request("other.png")))
        state.cancel()
        XCTAssertNil(state.photoDimensions(for: original))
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

    func testDetailedBitmapsRespectTheByteBudgetBeforeTheEntryLimit() throws {
        let cache = DuplicatePreviewCache()
        let requests = (0..<3).map { request("\($0).png").selectingResolution(.inspection) }
        for request in requests {
            cache.insert(try image(width: 2048, height: 2048), detail: "detail", for: request)
            XCTAssertLessThanOrEqual(cache.decodedBytes, 32 * 1_048_576)
        }
        XCTAssertNil(cache.preview(for: requests[0]))
        XCTAssertNotNil(cache.preview(for: requests[1])); XCTAssertNotNil(cache.preview(for: requests[2]))
        XCTAssertEqual(cache.decodedBytes, 32 * 1_048_576)
        cache.clear(); XCTAssertEqual(cache.decodedBytes, 0)
    }

    func testUpgradeReplacesAndReleasesThumbnailAndLateThumbnailCannotDowngradeIt() throws {
        let cache = DuplicatePreviewCache(), base = request("photo.png"), detail = base.selectingResolution(.inspection)
        weak var old: NSImage?
        try autoreleasepool {
            let thumbnail = try image(); old = thumbnail
            cache.insert(thumbnail, detail: "thumbnail", for: base)
        }
        let detailed = try image(width: 2048, height: 1024)
        cache.insert(detailed, detail: "detail", for: detail)
        XCTAssertNil(old); XCTAssertNil(cache.preview(for: base))
        XCTAssertEqual(cache.bestRequest(for: base), detail)
        cache.insert(try image(), detail: "late thumbnail", for: base)
        XCTAssertTrue(cache.preview(for: detail)?.image === detailed)
        XCTAssertEqual(cache.decodedBytes, 2048 * 1024 * 4)
        let state = DuplicatePreviewState(load: { _ in XCTFail("Detailed cache should be restored"); throw DuplicatePreviewError.unavailable }, cache: cache, request: base)
        guard case .ready(let restored, _) = state.phase else { return XCTFail("No restored detail") }
        XCTAssertTrue(restored === detailed)
        state.improveDetail(); XCTAssertFalse(state.isLoading)
    }

    func testChangedFileEvictionDropsItsPagesAndPreservesOtherIdentities() throws {
        let cache = DuplicatePreviewCache(), first = request("report.pdf"), other = request("other.pdf", inode: 2)
        cache.insert(try image(), detail: "first", pageCount: 2, for: first)
        cache.insert(try image(), detail: "second", pageCount: 2, for: first.selectingPage(2).selectingResolution(.inspection))
        cache.insert(try image(), detail: "other", for: other)
        cache.discardFile(for: first)
        XCTAssertNil(cache.mostRecentPage(for: first)); XCTAssertNotNil(cache.preview(for: other))
        XCTAssertEqual(cache.decodedBytes, 32 * 32 * 4)
    }
}
