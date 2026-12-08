import AppKit
import EbbCore
import XCTest
@testable import EbbRuntime
@testable import EbbDesktop

@MainActor
enum ImageSearchLayoutFixture {
    static let folder = "/SampleDisk/Photos/Coastal journey — İstanbul and 東京"
    static func result(_ request: ImageCatalogRequest, count: Int = 24, pdfPages: Int = 12,
                       referenceVersion: Int = 0) -> ImageCatalogComparisonResult {
        let time = "2026-11-17T10:00:00Z"
        let isPDF = request.kind == .pdf
        let suffix = isPDF ? ".pdf" : ".png"
        let reference = preview(request.path + "/Coast — original" + suffix, index: referenceVersion, time: time)
        let ranked = (1...max(1, count)).prefix(count).map { index in
            let candidate = preview(request.path + String(format: "/Coast — edit %04d", index) + suffix, index: index, time: time)
            if isPDF {
                var scores = [Float](repeating: 0, count: pdfPages)
                if index.isMultiple(of: 2) {
                    scores[0] = 0.18
                    scores[pdfPages / 2] = 0.43
                    scores[pdfPages - 1] = 0.81
                }
                return ImageSimilarityComparison(candidate: candidate, pdfPageDifferences: PDFPageDifferences(scores)!)
            }
            return ImageSimilarityComparison(candidate: candidate, distance: Float(index) * 0.01)
        }
        return .init(id: request.id, summary: .init(root: request.path, time: time, candidates: count + 1, skipped: 1, encodedBytes: UInt64(count + 1) * 100_000, observedFiles: UInt64(count + 2), nonImageFiles: 0, incompleteDirectories: 0, problems: 0, elapsed: 1), expires: Date().addingTimeInterval(300), completedAt: Date(), catalogSkipped: [.init(path: request.path + "/empty" + suffix, reason: "empty")], comparison: .init(reference: reference, visionRevision: 2, ranked: Array(ranked), skipped: [], pdfPageCount: isPDF ? pdfPages : nil))
    }
    static func preview(_ path: String, index: Int, time: String) -> DuplicatePreviewRequest {
        .init(path: path, logicalBytes: 100_000, modified: 1_780_000_000 + Int64(index) * 86_400, resultTime: time,
              stamp: .init(dev: 1, ino: UInt64(index + 1), size: 100_000, modified: 1, changed: 1, mode: 0o100600, links: 1))
    }
    static func store(count: Int = 24) async throws -> (EbbStore, ImageSearchFixtureClient) {
        let client = ImageSearchFixtureClient()
        let owner = ImageSearch(compare: { _, request, _, _, _ in await Self.result(request, count: count) })
        let store = EbbStore(imageSearch: owner)
        store.connection = .ready(try EbbClient(baseURL: XCTUnwrap(URL(string: "http://127.0.0.1:1/api/v1")), token: "render-fixture"))
        store.section = .duplicates; store.duplicateMode = .images
        store.engineCapabilities = ["image-candidate-catalog-v1", "independent-folder-duplicates-v1"]
        let request = ImageCatalogRequest(id: String(repeating: "e", count: 32), path: folder)
        let result = Self.result(request, count: count)
        store.imageChoices.folder = folder; store.imageChoices.reference = result.comparison.reference.path
        await owner.search(request, referencePath: result.comparison.reference.path, client: client).value
        for (index, request) in ([result.comparison.reference] + result.comparison.ranked.prefix(3).map(\.candidate)).enumerated() {
            store.imageChoices.previews.insert(try image(index), detail: "512 × 384", for: request)
        }
        return (store, client)
    }
    static func image(_ index: Int, width: Int = 512, height: Int = 384) throws -> NSImage {
        let context = try XCTUnwrap(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.scaleBy(x: CGFloat(width) / 512, y: CGFloat(height) / 384)
        context.setFillColor(CGColor(red: 0.55, green: 0.79, blue: 0.83, alpha: 1)); context.fill(CGRect(x: 0, y: 0, width: 512, height: 384))
        context.setFillColor(CGColor(red: 0.99, green: 0.84, blue: 0.49, alpha: 1)); context.fillEllipse(in: CGRect(x: 330, y: 260, width: 70, height: 70))
        context.setFillColor(CGColor(red: 0.05, green: 0.40 + Double(index) * 0.04, blue: 0.38, alpha: 1))
        context.move(to: CGPoint(x: 0, y: 0)); context.addLine(to: CGPoint(x: 180, y: 270)); context.addLine(to: CGPoint(x: 380, y: 0)); context.closePath(); context.fillPath()
        context.setFillColor(CGColor(red: 0.11, green: 0.49, blue: 0.59, alpha: 1)); context.fill(CGRect(x: 0, y: 0, width: 512, height: 90))
        let bitmap = NSBitmapImageRep(cgImage: try XCTUnwrap(context.makeImage()))
        let image = NSImage(size: NSSize(width: width, height: height)); image.addRepresentation(bitmap); return image
    }
}
