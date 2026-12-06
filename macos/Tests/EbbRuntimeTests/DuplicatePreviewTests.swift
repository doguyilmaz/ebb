import AppKit
import Darwin
import EbbCore
import PDFKit
import XCTest
@testable import EbbRuntime

final class DuplicatePreviewTests: XCTestCase {
    func testMetadataRestrictionsMatchReaderBeforeAccessingAnyFile() {
        let limit = DuplicatePreviewRequest.maximumBytes
        let stamp = DuplicateFileStamp(dev: 1, ino: 2, size: Int64(limit), modified: 1, changed: 2, mode: 0o600, links: 1)
        let incomplete = DuplicateFileStamp(dev: 1, ino: 2, size: 4, modified: 1, changed: 0, mode: 0o600, links: 1)
        let cases: [(String, UInt64, DuplicateFileStamp?, DuplicatePreviewError?)] = [
            ("/fixture/Frame.png", limit, stamp, nil),
            ("/fixture/Book.PDF", limit + 1, stamp, .tooLarge),
            ("/fixture/Book.PDF", limit + 1, nil, .tooLarge),
            ("/fixture/Empty.pdf", 0, stamp, .emptyFile),
            ("/fixture/Frame.png", 4, nil, .unverified),
            ("/fixture/Frame.png", 4, incomplete, .unverified),
            ("relative.png", 4, stamp, .unavailable),
            ("/fixture/Frame.bin", 4, stamp, .unsupported)
        ]
        for (path, bytes, identity, expected) in cases {
            let request = DuplicatePreviewRequest(path: path, logicalBytes: bytes, modified: 1, resultTime: "fixture", stamp: identity)
            XCTAssertEqual(request.previewRestriction, expected, path)
            if let expected {
                XCTAssertThrowsError(try DuplicatePreviewReader.revalidate(request)) {
                    XCTAssertEqual($0 as? DuplicatePreviewError, expected)
                }
            }
        }
    }

    func testLocalReadRestoresTheThreadPolicyAfterSuccessAndFailure() throws {
        enum ReadError: Error { case cancelled }
        let type = IOPOL_TYPE_VFS_MATERIALIZE_DATALESS_FILES
        let scope = IOPOL_SCOPE_THREAD
        let original = getiopolicy_np(type, scope)
        let process = getiopolicy_np(type, IOPOL_SCOPE_PROCESS)
        XCTAssertGreaterThanOrEqual(original, 0)
        XCTAssertEqual(setiopolicy_np(type, scope, IOPOL_MATERIALIZE_DATALESS_FILES_ON), 0)
        defer { XCTAssertEqual(setiopolicy_np(type, scope, original), 0) }

        let root = try directory()
        defer { try? FileManager.default.removeItem(at: root) }
        let file = root.appendingPathComponent("image.png")
        let bytes = Data([1, 2, 3])
        try bytes.write(to: file)
        let read = try CloudFileReadPolicy.keepingFilesLocal {
            XCTAssertEqual(getiopolicy_np(type, scope), IOPOL_MATERIALIZE_DATALESS_FILES_OFF)
            XCTAssertEqual(getiopolicy_np(type, IOPOL_SCOPE_PROCESS), process)
            return try DuplicatePreviewReader.read(request(file))
        }
        XCTAssertEqual(read, bytes)
        XCTAssertEqual(getiopolicy_np(type, scope), IOPOL_MATERIALIZE_DATALESS_FILES_ON)
        XCTAssertThrowsError(try CloudFileReadPolicy.keepingFilesLocal {
            XCTAssertEqual(getiopolicy_np(type, scope), IOPOL_MATERIALIZE_DATALESS_FILES_OFF)
            throw ReadError.cancelled
        }) { XCTAssertEqual($0 as? ReadError, .cancelled) }
        XCTAssertEqual(getiopolicy_np(type, scope), IOPOL_MATERIALIZE_DATALESS_FILES_ON)
        XCTAssertEqual(getiopolicy_np(type, IOPOL_SCOPE_PROCESS), process)
    }

    private func directory() throws -> URL {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("ebb-duplicate-preview-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return root
    }
    private func request(_ url: URL, bytes: UInt64? = nil, modified: Int64? = nil) throws -> DuplicatePreviewRequest {
        var info = stat(); XCTAssertEqual(lstat(url.path, &info), 0)
        let identity = BackgroundFileIdentity(info)
        let stamp = DuplicateFileStamp(dev: Int64(info.st_dev), ino: info.st_ino, size: info.st_size, modified: identity.modified, changed: identity.changed, mode: UInt32(info.st_mode & 0o777), links: UInt64(info.st_nlink))
        return .init(path: url.path, logicalBytes: bytes ?? UInt64(max(0, info.st_size)), modified: modified ?? Int64(info.st_mtimespec.tv_sec), resultTime: "fixture", stamp: stamp)
    }
    func testPNGThumbnailIsBoundedAndOriginalRemainsUnchanged() async throws {
        let root = try directory(); defer { try? FileManager.default.removeItem(at: root) }
        let file = root.appendingPathComponent("image.png")
        let context = try XCTUnwrap(CGContext(data: nil, width: 1600, height: 800, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(CGColor(red: 0.2, green: 0.6, blue: 0.8, alpha: 1)); context.fill(CGRect(x: 0, y: 0, width: 1600, height: 800))
        let data = try XCTUnwrap(NSBitmapImageRep(cgImage: XCTUnwrap(context.makeImage())).representation(using: .png, properties: [:]))
        try data.write(to: file)
        let preview = try await DuplicatePreviewLoader().load(request(file))
        let bitmap = NSBitmapImageRep(cgImage: preview.image)
        XCTAssertLessThanOrEqual(max(bitmap.pixelsWide, bitmap.pixelsHigh), 768)
        XCTAssertEqual(preview.detail, "1600 × 800")
        let detailed = try await DuplicatePreviewLoader().load(request(file).selectingResolution(.inspection))
        let detailedBitmap = NSBitmapImageRep(cgImage: detailed.image)
        XCTAssertGreaterThan(detailedBitmap.pixelsWide, bitmap.pixelsWide, "Inspection must decode actual additional pixels, not rescale the thumbnail")
        XCTAssertLessThanOrEqual(max(detailedBitmap.pixelsWide, detailedBitmap.pixelsHigh), 2048)
        XCTAssertEqual(detailed.detail, preview.detail)
        XCTAssertEqual(try Data(contentsOf: file), data)
    }
    func testPDFFirstPageUsesNativeRendererAndRecordsPageCount() async throws {
        let root = try directory(); defer { try? FileManager.default.removeItem(at: root) }
        let file = root.appendingPathComponent("document.pdf"), data = NSMutableData()
        let consumer = try XCTUnwrap(CGDataConsumer(data: data))
        var box = CGRect(x: 0, y: 0, width: 400, height: 600)
        let context = try XCTUnwrap(CGContext(consumer: consumer, mediaBox: &box, nil))
        for gray in [0.2, 0.8] { context.beginPDFPage(nil); context.setFillColor(CGColor(gray: gray, alpha: 1)); context.fill(box.insetBy(dx: 20, dy: 20)); context.endPDFPage() }
        context.closePDF(); try (data as Data).write(to: file)
        let preview = try await DuplicatePreviewLoader().load(request(file))
        XCTAssertEqual(preview.detail, "Page 1 of 2"); XCTAssertGreaterThan(preview.image.width, 0)
        XCTAssertEqual(preview.pageCount, 2)
        let next = try await DuplicatePreviewLoader().load(request(file).selectingPage(2))
        XCTAssertEqual(next.detail, "Page 2 of 2"); XCTAssertEqual(next.pageCount, 2)
        XCTAssertNotEqual(preview.image.dataProvider?.data as Data?, next.image.dataProvider?.data as Data?, "Different pages must render different page content")
        let bitmap = NSBitmapImageRep(cgImage: next.image)
        XCTAssertLessThanOrEqual(max(bitmap.pixelsWide, bitmap.pixelsHigh), 768)
        let detailed = try await DuplicatePreviewLoader().load(request(file).selectingPage(2).selectingResolution(.inspection))
        let detailedBitmap = NSBitmapImageRep(cgImage: detailed.image)
        XCTAssertGreaterThan(detailedBitmap.pixelsHigh, bitmap.pixelsHigh)
        XCTAssertLessThanOrEqual(max(detailedBitmap.pixelsWide, detailedBitmap.pixelsHigh), 2048)
        XCTAssertEqual(detailed.detail, "Page 2 of 2")
        // Check actual page content, not only bitmap dimensions: the inset
        // rectangle must occupy the same relative area at either resolution.
        for rendered in [bitmap, detailedBitmap] {
            let inside = try XCTUnwrap(rendered.colorAt(x: rendered.pixelsWide / 10, y: rendered.pixelsHigh / 10)?.usingColorSpace(.deviceRGB))
            let center = try XCTUnwrap(rendered.colorAt(x: rendered.pixelsWide / 2, y: rendered.pixelsHigh / 2)?.usingColorSpace(.deviceRGB))
            let outside = try XCTUnwrap(rendered.colorAt(x: 1, y: 1)?.usingColorSpace(.deviceRGB))
            XCTAssertLessThan(center.redComponent, 0.95)
            XCTAssertEqual(inside.redComponent, center.redComponent, accuracy: 0.02)
            XCTAssertEqual(outside.redComponent, 1, accuracy: 0.02)
        }
        for page in [0, -1, 3, Int.max] {
            do { _ = try await DuplicatePreviewLoader().load(request(file).selectingPage(page)); XCTFail("Invalid page accepted") }
            catch DuplicatePreviewError.invalidPage {} catch { XCTFail("Unexpected error: \(error)") }
        }
        XCTAssertEqual(try Data(contentsOf: file), data as Data)
        let beforeReplacement = try request(file)
        try Data([1, 2, 3]).write(to: file, options: .atomic)
        do { _ = try await DuplicatePreviewLoader().load(beforeReplacement.selectingPage(2)); XCTFail("A later page must revalidate file identity") }
        catch DuplicatePreviewError.changed {} catch { XCTFail("Unexpected error: \(error)") }
        do { _ = try await DuplicatePreviewLoader().load(beforeReplacement.selectingResolution(.inspection)); XCTFail("Detail reads must revalidate the original file stamp") }
        catch DuplicatePreviewError.changed {} catch { XCTFail("Unexpected error: \(error)") }
    }
    @MainActor
    func testPDFContentFillsRotatedOffsetPagesAtBothResolutions() async throws {
        let root = try directory(); defer { try? FileManager.default.removeItem(at: root) }
        for size in [CGSize(width: 400, height: 600), CGSize(width: 2400, height: 3600)] {
            let data = NSMutableData()
            var box = CGRect(origin: CGPoint(x: 40, y: 60), size: size)
            let context = try XCTUnwrap(CGContext(consumer: XCTUnwrap(CGDataConsumer(data: data)), mediaBox: &box, nil))
            context.beginPDFPage(nil)
            context.setFillColor(CGColor(gray: 0.25, alpha: 1))
            context.fill(box.insetBy(dx: size.width * 0.05, dy: size.height * 0.05))
            context.endPDFPage(); context.closePDF()
            let document = try XCTUnwrap(PDFDocument(data: data as Data))
            let page = try XCTUnwrap(document.page(at: 0))
            for rotation in [0, 90, 180, 270] {
                page.rotation = rotation
                let file = root.appendingPathComponent("page-\(Int(size.width))-\(rotation).pdf")
                let bytes = try XCTUnwrap(document.dataRepresentation())
                try bytes.write(to: file)
                for resolution in [DuplicatePreviewResolution.thumbnail, .inspection] {
                    let preview = try await DuplicatePreviewLoader().load(request(file).selectingResolution(resolution))
                    let bitmap = NSBitmapImageRep(cgImage: preview.image)
                    let expectedRatio = rotation % 180 == 0 ? size.width / size.height : size.height / size.width
                    XCTAssertEqual(Double(bitmap.pixelsWide) / Double(bitmap.pixelsHigh), expectedRatio, accuracy: 0.002)
                    XCTAssertEqual(max(bitmap.pixelsWide, bitmap.pixelsHigh), resolution.maximumPixels)
                    let center = try XCTUnwrap(bitmap.colorAt(x: bitmap.pixelsWide / 2, y: bitmap.pixelsHigh / 2)?.usingColorSpace(.deviceRGB))
                    XCTAssertLessThan(center.redComponent, 0.6)
                    for fraction in [0.1, 0.5, 0.9] {
                        let color = try XCTUnwrap(bitmap.colorAt(x: Int(Double(bitmap.pixelsWide) * fraction), y: Int(Double(bitmap.pixelsHigh) * fraction))?.usingColorSpace(.deviceRGB))
                        XCTAssertEqual(color.redComponent, center.redComponent, accuracy: 0.02, "Page content must retain its relative bounds, rotation \(rotation), resolution \(resolution)")
                    }
                }
                XCTAssertEqual(try Data(contentsOf: file), bytes)
            }
        }
    }
    func testInvalidImagePageIsRejectedBeforeReading() async {
        let loader = DuplicatePreviewLoader(read: { _ in XCTFail("Invalid image page should not open the file"); return Data() })
        do { _ = try await loader.load(.init(path: "/fixture/image.png", logicalBytes: 1, modified: 1, resultTime: "fixture", page: 2)); XCTFail("Image page two accepted") }
        catch DuplicatePreviewError.invalidPage {} catch { XCTFail("Unexpected error: \(error)") }
    }
    func testChangedSizeDateOversizedAndUnsupportedFilesAreRejectedBeforePreview() throws {
        let root = try directory(); defer { try? FileManager.default.removeItem(at: root) }
        let file = root.appendingPathComponent("image.png"); try Data([1, 2, 3]).write(to: file)
        XCTAssertThrowsError(try DuplicatePreviewReader.read(request(file, bytes: 4)))
        XCTAssertThrowsError(try DuplicatePreviewReader.read(request(file, modified: 1)))
        XCTAssertThrowsError(try DuplicatePreviewReader.read(request(file, bytes: DuplicatePreviewRequest.maximumBytes + 1)))
        XCTAssertThrowsError(try DuplicatePreviewReader.read(.init(path: root.appendingPathComponent("file.html").path, logicalBytes: 3, modified: 1, resultTime: "fixture")))
    }
    func testSymlinkLeafSymlinkParentAndFIFOAreNotRead() throws {
        let root = try directory(); defer { try? FileManager.default.removeItem(at: root) }
        let file = root.appendingPathComponent("image.png"); try Data([1, 2, 3]).write(to: file)
        let base = try request(file), alias = root.appendingPathComponent("alias.png"), parent = root.appendingPathComponent("linked")
        try FileManager.default.createSymbolicLink(at: alias, withDestinationURL: file)
        try FileManager.default.createSymbolicLink(at: parent, withDestinationURL: root)
        for path in [alias.path, parent.appendingPathComponent("image.png").path] {
            XCTAssertThrowsError(try DuplicatePreviewReader.read(.init(path: path, logicalBytes: base.logicalBytes, modified: base.modified, resultTime: "fixture", stamp: base.stamp)))
        }
        let fifo = root.appendingPathComponent("pipe.png"); XCTAssertEqual(mkfifo(fifo.path, 0o600), 0)
        XCTAssertThrowsError(try DuplicatePreviewReader.read(.init(path: fifo.path, logicalBytes: 3, modified: base.modified, resultTime: "fixture", stamp: base.stamp)))
    }
    func testSameSizeReplacementWithTheSameSecondTimestampIsRejected() throws {
        let root = try directory(); defer { try? FileManager.default.removeItem(at: root) }
        let file = root.appendingPathComponent("image.png"); try Data([1, 2, 3]).write(to: file)
        let before = try request(file)
        try DuplicatePreviewReader.revalidate(before)
        try Data([4, 5, 6]).write(to: file, options: .atomic)
        try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSince1970: Double(before.modified))], ofItemAtPath: file.path)
        var current = stat(); XCTAssertEqual(lstat(file.path, &current), 0)
        XCTAssertEqual(current.st_size, 3); XCTAssertEqual(Int64(current.st_mtimespec.tv_sec), before.modified)
        XCTAssertThrowsError(try DuplicatePreviewReader.read(before)) { error in
            guard case DuplicatePreviewError.changed = error else { return XCTFail("Expected changed identity, got \(error)") }
        }
        XCTAssertThrowsError(try DuplicatePreviewReader.revalidate(before)) {
            XCTAssertEqual($0 as? DuplicatePreviewError, .changed)
        }
    }
    func testPreviewReadsSurviveChangesToUnrelatedEntriesInAnAncestor() async throws {
        let root = try directory()
        defer { try? FileManager.default.removeItem(at: root) }
        let artwork = root.appendingPathComponent("Artwork", isDirectory: true)
        try FileManager.default.createDirectory(at: artwork, withIntermediateDirectories: false)
        let file = artwork.appendingPathComponent("reference.png")
        let contents = Data(repeating: 0x57, count: 256)
        try contents.write(to: file)
        let observed = try request(file)
        let sibling = root.appendingPathComponent("other working file")
        let (started, signal) = AsyncStream<Void>.makeStream()

        try await withThrowingTaskGroup(of: Void.self) { tasks in
            tasks.addTask {
                defer { signal.finish() }
                for index in 0..<12_000 {
                    if Task.isCancelled { break }
                    try Data().write(to: sibling)
                    try FileManager.default.removeItem(at: sibling)
                    if index == 0 { signal.yield(()) }
                }
            }
            for await _ in started { break }
            for _ in 0..<1_024 {
                let bytes = try DuplicatePreviewReader.read(observed)
                XCTAssertEqual(bytes, contents)
            }
            tasks.cancelAll()
            try await tasks.waitForAll()
        }
        XCTAssertEqual(try request(file), observed)
    }

    func testOlderResultWithoutIdentityCannotReadTheFile() throws {
        XCTAssertThrowsError(try DuplicatePreviewReader.read(.init(path: "/missing/image.png", logicalBytes: 3, modified: 1, resultTime: "old"))) { error in
            guard case DuplicatePreviewError.unverified = error else { return XCTFail("Expected unverified result") }
        }
    }
    @MainActor
    func testPreviewReadDoesNotRunOnTheUIThread() async {
        let loader = DuplicatePreviewLoader(read: { _ in
            XCTAssertFalse(Thread.isMainThread, "Preview file reads must not block the UI thread")
            throw DuplicatePreviewError.unsupported
        })
        do { _ = try await loader.load(.init(path: "/unused/image.png", logicalBytes: 3, modified: 1, resultTime: "fixture")); XCTFail("Fixture should throw") }
        catch DuplicatePreviewError.unsupported {} catch { XCTFail("Unexpected error: \(error)") }
    }
}
