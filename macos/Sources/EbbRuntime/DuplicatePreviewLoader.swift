import Foundation
import CoreGraphics
import ImageIO

public actor DuplicatePreviewLoader {
    public static let shared = DuplicatePreviewLoader()
    private let read: @Sendable (DuplicatePreviewRequest) throws -> Data
    public init() { read = DuplicatePreviewReader.read }
    init(read: @escaping @Sendable (DuplicatePreviewRequest) throws -> Data) { self.read = read }

    public func revalidateLocalFile(_ request: DuplicatePreviewRequest) throws {
        try Task.checkCancellation()
        try DuplicatePreviewReader.revalidate(request)
        try Task.checkCancellation()
    }

    public func load(_ request: DuplicatePreviewRequest) async throws -> DuplicatePreview {
        try load(request, maximumPixels: request.resolution.maximumPixels)
    }

    func loadForImageComparison(_ request: DuplicatePreviewRequest) throws -> DuplicatePreview {
        try load(request, maximumPixels: 224)
    }

    private func load(_ request: DuplicatePreviewRequest, maximumPixels: Int) throws -> DuplicatePreview {
        try Task.checkCancellation()
        let isPDF = request.isPDF
        guard request.page > 0, isPDF || request.page == 1 else { throw DuplicatePreviewError.invalidPage }
        let data = try read(request)
        try Task.checkCancellation()
        let preview = try autoreleasepool {
            if isPDF {
                return try DuplicatePDFDocument(data: data).preview(pageNumber: request.page, maximumPixels: maximumPixels)
            }
            guard let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary),
                  let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
                  let width = properties[kCGImagePropertyPixelWidth] as? NSNumber,
                  let height = properties[kCGImagePropertyPixelHeight] as? NSNumber,
                  width.doubleValue > 0, height.doubleValue > 0,
                  width.doubleValue * height.doubleValue <= 100_000_000 else { throw DuplicatePreviewError.unsupported }
            guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: maximumPixels,
                kCGImageSourceShouldCacheImmediately: true
            ] as CFDictionary) else { throw DuplicatePreviewError.unsupported }
            return DuplicatePreview(image: image, detail: "\(width.intValue) × \(height.intValue)", imageCount: CGImageSourceGetCount(source))
        }
        try Task.checkCancellation()
        return preview
    }
}

struct DuplicatePDFDocument {
    private let document: CGPDFDocument
    var pageCount: Int { document.numberOfPages }

    init(data: Data) throws {
        guard let provider = CGDataProvider(data: data as CFData), let document = CGPDFDocument(provider),
              !document.isEncrypted else { throw DuplicatePreviewError.unsupported }
        self.document = document
    }

    func preview(pageNumber: Int, maximumPixels: Int) throws -> DuplicatePreview {
        guard pageNumber > 0, pageNumber <= pageCount, let page = document.page(at: pageNumber) else { throw DuplicatePreviewError.invalidPage }
        let box = page.getBoxRect(.mediaBox)
        guard box.minX.isFinite, box.minY.isFinite, box.width.isFinite, box.height.isFinite,
              box.width > 0, box.height > 0 else { throw DuplicatePreviewError.unsupported }
        let rotation = ((page.rotationAngle % 360) + 360) % 360
        let sideways = rotation == 90 || rotation == 270
        let pageSize = CGSize(width: sideways ? box.height : box.width,
                              height: sideways ? box.width : box.height)
        let longestSide = max(pageSize.width, pageSize.height)
        let width = max(1, Int((pageSize.width / longestSide) * CGFloat(maximumPixels)))
        let height = max(1, Int((pageSize.height / longestSide) * CGFloat(maximumPixels)))
        guard (CGFloat(width) / pageSize.width).isFinite, (CGFloat(height) / pageSize.height).isFinite else {
            throw DuplicatePreviewError.unsupported
        }
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { throw DuplicatePreviewError.unavailable }
        let rect = CGRect(x: 0, y: 0, width: width, height: height)
        context.setFillColor(CGColor(gray: 1, alpha: 1)); context.fill(rect)
        // CGPDFPageGetDrawingTransform scales down only. Map the rotated
        // page in point space, then explicitly scale points to bitmap pixels.
        // Otherwise higher-resolution previews add margins and shrink content.
        context.scaleBy(x: CGFloat(width) / pageSize.width, y: CGFloat(height) / pageSize.height)
        context.concatenate(page.getDrawingTransform(.mediaBox, rect: CGRect(origin: .zero, size: pageSize), rotate: 0, preserveAspectRatio: true))
        context.drawPDFPage(page)
        guard let image = context.makeImage() else { throw DuplicatePreviewError.unavailable }
        return DuplicatePreview(image: image, detail: "Page \(pageNumber) of \(pageCount)", pageCount: pageCount)
    }
}
