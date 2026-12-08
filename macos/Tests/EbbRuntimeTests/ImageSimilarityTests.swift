import AppKit
import Darwin
import ImageIO
import XCTest
@testable import EbbRuntime

final class ImageSimilarityTests: XCTestCase {
    func testPDFPageComparisonUsesTheFirstLargestPageAndRejectsInvalidScores() throws {
        for scores: [Float] in [[], [Float.nan], [Float.infinity], [-0.1], [1.01], Array(repeating: 0, count: 13)] {
            XCTAssertNil(PDFPageDifferences(scores))
        }
        let noDifference = try XCTUnwrap(PDFPageDifferences([0, 0]))
        XCTAssertNil(noDifference.largestDifferencePage)
        XCTAssertEqual(noDifference.maximum, 0)
        let scores: [Float] = [0.01, 0.45, 0, 0.45]
        let ordered = try XCTUnwrap(PDFPageDifferences(scores))
        XCTAssertEqual(ordered.scores, scores)
        XCTAssertEqual(ordered.largestDifferencePage, 2)
        XCTAssertEqual(ordered.maximum, 0.45)
    }

    func testPDFOrderingPrioritizesTheWorstPageThenTotalChangeThenPath() throws {
        func comparison(_ name: String, _ scores: [Float]) throws -> ImageSimilarityComparison {
            .init(candidate: ImageSimilarityFixture.observed(name), pdfPageDifferences: try XCTUnwrap(PDFPageDifferences(scores)))
        }
        let least = try comparison("z", [0.4, 0.4, 0.4])
        let tiedA = try comparison("b", [0, 0.5, 0])
        let tiedB = try comparison("c", [0, 0, 0.5])
        let most = try comparison("a", [0, 0.5, 0.25])
        XCTAssertEqual([most, tiedB, least, tiedA].sorted(by: ImageSimilarityComparison.closestFirst).map(\.candidate),
                       [least, tiedA, tiedB, most].map(\.candidate))
    }

    func testRealVisionRanksReencodingAndResizeAheadOfUnrelatedContentWithoutChangingFiles() async throws {
        let root = try ImageSimilarityFixture.directory(); defer { try? FileManager.default.removeItem(at: root) }
        let original = try ImageSimilarityFixture.image()
        let smaller = try XCTUnwrap(CGContext(data: nil, width: 320, height: 240, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        smaller.interpolationQuality = .high; smaller.draw(original, in: CGRect(x: 0, y: 0, width: 320, height: 240))
        let images = [("reference.png", original, false), ("identical.png", original, false), ("compressed.jpg", original, true),
                      ("resized.png", try XCTUnwrap(smaller.makeImage()), false), ("different.png", try ImageSimilarityFixture.image(unrelated: true), false)]
        var originals: [URL: Data] = [:]
        for (name, image, jpeg) in images { let url = root.appendingPathComponent(name); originals[url] = try ImageSimilarityFixture.write(image, to: url, jpeg: jpeg) }
        let reference = try ImageSimilarityFixture.request(root.appendingPathComponent("reference.png"))
        let candidates = try images.dropFirst().map { try ImageSimilarityFixture.request(root.appendingPathComponent($0.0)) }
        let started = ContinuousClock.now
        let report = try await ImageSimilarityAnalyzer().analyze(reference: reference, candidates: candidates)
        let elapsed = started.duration(to: .now)
        XCTAssertTrue(report.skipped.isEmpty); XCTAssertEqual(report.ranked.count, 4)
        let distances = Dictionary(uniqueKeysWithValues: report.ranked.map { (URL(fileURLWithPath: $0.candidate.path).lastPathComponent, $0.distance) })
        XCTAssertEqual(try XCTUnwrap(distances["identical.png"]), 0, accuracy: 0.0001)
        let different = try XCTUnwrap(distances["different.png"])
        for name in ["compressed.jpg", "resized.png"] { XCTAssertLessThan(try XCTUnwrap(distances[name]), different, name) }
        XCTAssertEqual(report.ranked.map(\.distance), report.ranked.map(\.distance).sorted())
        for (url, bytes) in originals { XCTAssertEqual(try Data(contentsOf: url), bytes) }
        print("IMAGE_SIMILARITY revision=\(report.visionRevision) elapsed=\(elapsed) distances=\(distances)")
    }

    func testComparisonDecodePreservesAspectAndLeavesTheInspectionResolutionAvailable() async throws {
        let root = try ImageSimilarityFixture.directory()
        defer { try? FileManager.default.removeItem(at: root) }
        let file = root.appendingPathComponent("landscape.png")
        _ = try ImageSimilarityFixture.write(ImageSimilarityFixture.image(), to: file)
        let request = try ImageSimilarityFixture.request(file)
        let loader = DuplicatePreviewLoader()
        let analysis = try await loader.loadForImageComparison(request)
        let inspection = try await loader.load(request.selectingResolution(.inspection))
        XCTAssertEqual(analysis.image.width, 224)
        XCTAssertEqual(analysis.image.height, 168)
        XCTAssertGreaterThan(inspection.image.width, analysis.image.width)
        XCTAssertEqual(inspection.detail, "640 × 480")
    }

    func testChangedUnsafeAndMultiFrameCandidatesAreExplicitSkips() async throws {
        let root = try ImageSimilarityFixture.directory(); defer { try? FileManager.default.removeItem(at: root) }
        let image = try ImageSimilarityFixture.image(), source = root.appendingPathComponent("reference.png")
        _ = try ImageSimilarityFixture.write(image, to: source)
        let reference = try ImageSimilarityFixture.request(source)
        let changed = root.appendingPathComponent("changed.png"); _ = try ImageSimilarityFixture.write(image, to: changed)
        let changedRequest = try ImageSimilarityFixture.request(changed)
        try Data([1, 2, 3]).write(to: changed, options: .atomic)
        let alias = root.appendingPathComponent("alias.png"); try FileManager.default.createSymbolicLink(at: alias, withDestinationURL: source)
        let fifo = root.appendingPathComponent("pipe.png"); XCTAssertEqual(mkfifo(fifo.path, 0o600), 0)
        let animation = root.appendingPathComponent("animation.gif")
        let destination = try XCTUnwrap(CGImageDestinationCreateWithURL(animation as CFURL, "com.compuserve.gif" as CFString, 2, nil))
        CGImageDestinationAddImage(destination, image, nil); CGImageDestinationAddImage(destination, try ImageSimilarityFixture.image(unrelated: true), nil)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
        let candidates = [changedRequest, ImageSimilarityFixture.replacingPath(alias.path, in: reference),
            ImageSimilarityFixture.replacingPath(fifo.path, in: reference), try ImageSimilarityFixture.request(animation),
            ImageSimilarityFixture.observed("oversized", bytes: 33 * 1_048_576),
            DuplicatePreviewRequest(path: root.appendingPathComponent("unverified.png").path, logicalBytes: 1, modified: 1, resultTime: "old")]
        let report = try await ImageSimilarityAnalyzer().analyze(reference: reference, candidates: candidates)
        XCTAssertTrue(report.ranked.isEmpty); XCTAssertEqual(report.skipped.count, candidates.count)
        let reasons = Dictionary(uniqueKeysWithValues: report.skipped.map { (URL(fileURLWithPath: $0.candidate.path).lastPathComponent, $0.reason) })
        guard case .changed = reasons["changed.png"], case .unavailable = reasons["alias.png"], case .unavailable = reasons["pipe.png"],
              case .multipleImages = reasons["animation.gif"], case .tooLarge = reasons["oversized.png"], case .unverified = reasons["unverified.png"] else {
            return XCTFail("Unexpected skip reasons: \(reasons)")
        }
    }

    func testAdmissionRejectsConflictsAndWorkLimitsBeforeAnyFileLoad() async throws {
        let analyzer = ImageSimilarityAnalyzer(load: { _ in XCTFail("Admission must not read a file"); throw ImageSimilarityError.unavailable })
        let reference = ImageSimilarityFixture.observed("reference")
        let batches = [Array(repeating: ImageSimilarityFixture.observed("same"), count: 2),
            (0...ImageSimilarityAnalyzer.maximumCandidates).map { ImageSimilarityFixture.observed("item-\($0)") },
            (0..<17).map { ImageSimilarityFixture.observed("large-\($0)", bytes: 32 * 1_048_576) }]
        for (index, batch) in batches.enumerated() {
            do { _ = try await analyzer.analyze(reference: reference, candidates: batch); XCTFail("Admission accepted batch \(index)") }
            catch ImageSimilarityError.ambiguousCandidates { XCTAssertEqual(index, 0) }
            catch ImageSimilarityError.batchTooLarge { XCTAssertNotEqual(index, 0) }
        }
    }

    @MainActor
    func testCancellationAndConcurrentAdmissionRetainOneOwnerAndStopFurtherReads() async throws {
        for holdAt in [0, 2] {
            let probe = ImageSimilarityProbe(holdAt: holdAt), image = try ImageSimilarityFixture.image()
            let analyzer = ImageSimilarityAnalyzer(load: { request in
                XCTAssertFalse(Thread.isMainThread)
                await probe.record(request)
                return DuplicatePreview(image: image, detail: "owned injected bitmap", imageCount: 1)
            })
            let reference = ImageSimilarityFixture.observed("reference")
            let candidates = [ImageSimilarityFixture.observed("first"), ImageSimilarityFixture.observed("second")]
            let held = expectation(description: "Analysis reached the cancellation boundary")
            let task = Task { try await analyzer.analyze(reference: reference, candidates: candidates, progress: {
                await probe.progress($0, onHold: { held.fulfill() })
            }) }
            await fulfillment(of: [held], timeout: 20)
            guard await probe.steps.contains(where: { $0.completed == holdAt }) else {
                task.cancel(); await probe.release(); _ = try? await task.value
                return
            }
            do { _ = try await analyzer.analyze(reference: reference, candidates: []); XCTFail("Concurrent run accepted") }
            catch ImageSimilarityError.busy {}
            task.cancel(); await probe.release()
            do { _ = try await task.value; XCTFail("Cancelled run published a result") }
            catch is CancellationError {}
            let reads = await probe.reads, steps = await probe.steps
            XCTAssertEqual(reads.count, holdAt == 0 ? 0 : 2)
            XCTAssertEqual(steps.map(\.completed), holdAt == 0 ? [0] : [0, 1, 2])
            XCTAssertTrue(steps.allSatisfy { $0.total == 3 })
            let retry = try await analyzer.analyze(reference: reference, candidates: [])
            XCTAssertTrue(retry.ranked.isEmpty, "Cancelled owner must release admission for a later request")
        }
    }

    func testMalformedObservationAndUnsupportedReferenceDoNotStartContentWork() async throws {
        let analyzer = ImageSimilarityAnalyzer(load: { _ in XCTFail("Invalid reference must not load"); throw ImageSimilarityError.unavailable })
        let reference = ImageSimilarityFixture.observed("reference")
        for path in ["relative.png", "/bad\0.png", "/" + String(repeating: "x", count: 4097) + ".png"] {
            do { _ = try await analyzer.analyze(reference: reference, candidates: [ImageSimilarityFixture.replacingPath(path, in: reference)]); XCTFail("Invalid observation accepted") }
            catch ImageSimilarityError.invalidObservation {}
        }
        do { _ = try await analyzer.analyze(reference: ImageSimilarityFixture.replacingPath("/fixture/document.pdf", in: reference), candidates: []); XCTFail("PDF treated as a still image") }
        catch ImageSimilarityError.unsupported {}
    }

    func testChangedReferenceAbortsRatherThanReturningPlausibleCandidateRanks() async throws {
        let root = try ImageSimilarityFixture.directory(); defer { try? FileManager.default.removeItem(at: root) }
        let image = try ImageSimilarityFixture.image(), file = root.appendingPathComponent("reference.png")
        _ = try ImageSimilarityFixture.write(image, to: file)
        let reference = try ImageSimilarityFixture.request(file)
        try Data([1, 2, 3]).write(to: file, options: .atomic)
        do { _ = try await ImageSimilarityAnalyzer().analyze(reference: reference, candidates: [ImageSimilarityFixture.observed("candidate")]); XCTFail("Changed reference published results") }
        catch ImageSimilarityError.changed {}
    }


    func testBoundedBatchesReadEachImageOnceAndReleaseTheAnalyzer() async throws {
        let root = try ImageSimilarityFixture.directory(); defer { try? FileManager.default.removeItem(at: root) }
        let file = root.appendingPathComponent("reference.png")
        let bytes = try ImageSimilarityFixture.write(ImageSimilarityFixture.image(), to: file)
        let reference = try ImageSimilarityFixture.request(file)
        var candidates: [DuplicatePreviewRequest] = []
        for index in 0..<256 {
            let target = root.appendingPathComponent(String(format: "copy-%03d.png", index))
            try bytes.write(to: target); candidates.append(try ImageSimilarityFixture.request(target))
        }
        let loader = DuplicatePreviewLoader(), probe = ImageSimilarityProbe(holdAt: -1)
        var analyzer: ImageSimilarityAnalyzer? = ImageSimilarityAnalyzer(load: { request in
            await probe.record(request); return try await loader.load(request)
        })
        weak let released = analyzer
        var rows: [[String: Any]] = [], model = 0, expectedReads = 0
        for count in [8, 64, 256] {
            var before = rusage(); XCTAssertEqual(getrusage(RUSAGE_SELF, &before), 0)
            let start = DispatchTime.now().uptimeNanoseconds
            let report = try await XCTUnwrap(analyzer).analyze(reference: reference, candidates: Array(candidates.prefix(count)))
            let elapsed = DispatchTime.now().uptimeNanoseconds - start
            var after = rusage(); XCTAssertEqual(getrusage(RUSAGE_SELF, &after), 0)
            XCTAssertEqual(report.ranked.count, count); XCTAssertTrue(report.skipped.isEmpty)
            XCTAssertTrue(report.ranked.allSatisfy { $0.distance < 0.0001 })
            expectedReads += count + 1
            let reads = await probe.reads; XCTAssertEqual(reads.count, expectedReads, "One reference read plus one read per candidate, no pairwise reopening")
            rows.append(["candidates": count, "elapsedNanoseconds": elapsed, "processPeakResidentBefore": before.ru_maxrss, "processPeakResidentAfter": after.ru_maxrss])
            model = report.visionRevision
        }
        analyzer = nil; XCTAssertNil(released, "Reports and completed work must not retain the analyzer")
        for candidate in candidates { XCTAssertEqual(try Data(contentsOf: URL(fileURLWithPath: candidate.path)), bytes) }
        print("IMAGE_SIMILARITY_BATCHES revision=\(model) rows=\(rows)")
        if let destination = ProcessInfo.processInfo.environment["EBB_SIMILARITY_METRICS_FILE"] {
            let data = try JSONSerialization.data(withJSONObject: ["visionRevision": model, "fixture": "owned synthetic scene, identical PNG copies", "encodedBytesPerImage": bytes.count, "samples": rows], options: [.prettyPrinted, .sortedKeys])
            try data.write(to: URL(fileURLWithPath: destination))
        }
    }


    @MainActor
    func testCancellationWinsOverALateOrdinaryReadFailure() async throws {
        let probe = ImageSimilarityProbe(holdAt: -1)
        let held = expectation(description: "Owned reference read is held")
        let analyzer = ImageSimilarityAnalyzer(load: { request in
            await probe.record(request)
            await probe.holdRead(onHold: { held.fulfill() })
            throw DuplicatePreviewError.unavailable
        })
        let task = Task { try await analyzer.analyze(reference: ImageSimilarityFixture.observed("reference"), candidates: []) }
        await fulfillment(of: [held], timeout: 2)
        task.cancel(); await probe.release()
        do { _ = try await task.value; XCTFail("Cancelled read published a result") }
        catch is CancellationError {}
    }

}
