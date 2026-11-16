import AppKit
import CoreGraphics
import ImageIO

public actor DuplicatePreviewLoader {
    public static let shared = DuplicatePreviewLoader()
    private let read: @Sendable (DuplicatePreviewRequest) throws -> Data
    public init() { read = DuplicatePreviewReader.read }
    init(read: @escaping @Sendable (DuplicatePreviewRequest) throws -> Data) { self.read = read }
    public func load(_ request: DuplicatePreviewRequest) async throws -> DuplicatePreview {
        try Task.checkCancellation()
        let isPDF = URL(fileURLWithPath: request.path).pathExtension.lowercased() == "pdf"
        guard request.page > 0, isPDF || request.page == 1 else { throw DuplicatePreviewError.invalidPage }
        let data = try read(request)
        let preview = try autoreleasepool {
            if isPDF { return try pdf(data, pageNumber: request.page) }
            guard let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary),
                  let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
                  let width = properties[kCGImagePropertyPixelWidth] as? NSNumber,
                  let height = properties[kCGImagePropertyPixelHeight] as? NSNumber,
                  width.doubleValue > 0, height.doubleValue > 0,
                  width.doubleValue * height.doubleValue <= 100_000_000 else { throw DuplicatePreviewError.unsupported }
            guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 768,
                kCGImageSourceShouldCacheImmediately: true
            ] as CFDictionary) else { throw DuplicatePreviewError.unsupported }
            return try encode(image, detail: "\(width.intValue) × \(height.intValue)")
        }
        try Task.checkCancellation()
        return preview
    }
    private func pdf(_ data: Data, pageNumber: Int) throws -> DuplicatePreview {
        guard let provider = CGDataProvider(data: data as CFData), let document = CGPDFDocument(provider),
              !document.isEncrypted else { throw DuplicatePreviewError.unsupported }
        guard pageNumber <= document.numberOfPages, let page = document.page(at: pageNumber) else { throw DuplicatePreviewError.invalidPage }
        let box = page.getBoxRect(.mediaBox)
        guard box.width.isFinite, box.height.isFinite, box.width > 0, box.height > 0 else { throw DuplicatePreviewError.unsupported }
        let factor = min(768 / box.width, 768 / box.height)
        let width = max(1, Int(box.width * factor)), height = max(1, Int(box.height * factor))
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { throw DuplicatePreviewError.unavailable }
        let rect = CGRect(x: 0, y: 0, width: width, height: height)
        context.setFillColor(CGColor(gray: 1, alpha: 1)); context.fill(rect)
        context.concatenate(page.getDrawingTransform(.mediaBox, rect: rect, rotate: 0, preserveAspectRatio: true))
        context.drawPDFPage(page)
        guard let image = context.makeImage() else { throw DuplicatePreviewError.unavailable }
        return try encode(image, detail: "Page \(pageNumber) of \(document.numberOfPages)", pageCount: document.numberOfPages)
    }
    private func encode(_ image: CGImage, detail: String, pageCount: Int? = nil) throws -> DuplicatePreview {
        guard let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else { throw DuplicatePreviewError.unavailable }
        return DuplicatePreview(png: png, detail: detail, pageCount: pageCount)
    }
}
