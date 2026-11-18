import CoreGraphics
import Foundation

enum PDFSimilarityAnalyzer {
    static let maximumPages = 12
    static let maximumBatchCandidates = 32
    static let maximumBatchBytes: UInt64 = 128 * 1_048_576
    private static let side = 256

    private struct RenderedPage {
        let pixels: [UInt8]
        let width: Int
        let height: Int
    }

    static func analyze(reference: DuplicatePreviewRequest, candidates: [DuplicatePreviewRequest],
                        progress: @Sendable (ImageSimilarityProgress) async -> Void) async throws -> ImageSimilarityReport {
        let total = candidates.count + 1
        await progress(.init(completed: 0, total: total))
        let referencePages = try withDocument(reference) { document in
            try (1...document.pageCount).map { try render(document, page: $0) }
        }
        await progress(.init(completed: 1, total: total))

        var ranked: [ImageSimilarityComparison] = [], skipped: [ImageSimilaritySkip] = []
        for (index, candidate) in candidates.enumerated() {
            do {
                let (distance, largestDifferencePage) = try withDocument(candidate) { document in
                    guard document.pageCount == referencePages.count else { throw ImageSimilarityError.differentPDFPageCount }
                    var worstPage: Float = 0
                    var largestDifferencePage: Int?
                    for (page, referencePage) in referencePages.enumerated() {
                        let candidatePage = try render(document, page: page + 1)
                        let score = difference(referencePage, candidatePage)
                        if score > worstPage {
                            worstPage = score
                            largestDifferencePage = page + 1
                        }
                    }
                    return (worstPage, largestDifferencePage)
                }
                ranked.append(.init(candidate: candidate, distance: distance, largestDifferencePage: largestDifferencePage))
            } catch is CancellationError { throw CancellationError() }
            catch {
                try Task.checkCancellation()
                skipped.append(.init(candidate: candidate, reason: ImageSimilarityAnalyzer.failure(error)))
            }
            await progress(.init(completed: index + 2, total: total))
        }
        try Task.checkCancellation()
        return .init(reference: reference, visionRevision: 0, ranked: ranked, skipped: skipped, pdfPageCount: referencePages.count)
    }

    private static func withDocument<T>(_ request: DuplicatePreviewRequest, _ inspect: (DuplicatePDFDocument) throws -> T) throws -> T {
        try Task.checkCancellation()
        guard request.isPDF, request.page == 1 else { throw ImageSimilarityError.unsupportedPDF }
        do {
            return try autoreleasepool {
                let document = try DuplicatePDFDocument(data: DuplicatePreviewReader.read(request))
                guard document.pageCount > 0 else { throw ImageSimilarityError.unsupportedPDF }
                guard document.pageCount <= maximumPages else { throw ImageSimilarityError.tooManyPDFPages }
                return try inspect(document)
            }
        } catch is CancellationError { throw CancellationError() }
        catch DuplicatePreviewError.unsupported { throw ImageSimilarityError.unsupportedPDF }
        catch DuplicatePreviewError.invalidPage { throw ImageSimilarityError.unsupportedPDF }
        catch { throw ImageSimilarityAnalyzer.failure(error) }
    }

    private static func render(_ document: DuplicatePDFDocument, page: Int) throws -> RenderedPage {
        try Task.checkCancellation()
        return try autoreleasepool {
            let image = try document.preview(pageNumber: page, maximumPixels: side).image
            var pixels = [UInt8](repeating: 255, count: side * side * 4)
            try pixels.withUnsafeMutableBytes { bytes in
                let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
                let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
                guard let context = CGContext(data: bytes.baseAddress, width: side, height: side, bitsPerComponent: 8,
                                              bytesPerRow: side * 4, space: colorSpace, bitmapInfo: bitmapInfo) else {
                    throw ImageSimilarityError.unsupportedPDF
                }
                context.draw(image, in: CGRect(x: (side - image.width) / 2, y: (side - image.height) / 2,
                                               width: image.width, height: image.height))
            }
            return RenderedPage(pixels: pixels, width: image.width, height: image.height)
        }
    }

    private static func difference(_ reference: RenderedPage, _ candidate: RenderedPage) -> Float {
        var changed = 0, visibleInk = 0
        for index in reference.pixels.indices {
            // Both bitmaps are opaque, so the alpha channel contributes zero.
            let left = Int(reference.pixels[index]), right = Int(candidate.pixels[index])
            changed += abs(left - right)
            visibleInk += 255 - min(left, right)
        }
        let content = visibleInk == 0 ? 0 : Float(changed) / Float(visibleInk)
        let geometry = Float(max(abs(reference.width - candidate.width), abs(reference.height - candidate.height))) / Float(side)
        return max(content, geometry)
    }
}
