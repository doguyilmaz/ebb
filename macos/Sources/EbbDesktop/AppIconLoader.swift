import AppKit

actor AppIconLoader {
    static let shared = AppIconLoader()
    // The largest current icon frame is 54 points, or 108 pixels at 2×.
    static let maximumPixelSize = 128
    private let cache = AppIconCache<CGImage>()
    private let read: @Sendable (String) -> CGImage?

    init(read: @escaping @Sendable (String) -> CGImage? = AppIconLoader.thumbnail) { self.read = read }

    nonisolated static func load(_ request: AppIconRequest) async -> CGImage? { await shared.image(for: request) }

    func image(for request: AppIconRequest) -> CGImage? {
        guard !Task.isCancelled else { return nil }
        if let cached = cache.image(for: request) { return cached }
        guard let image = read(request.path), !Task.isCancelled else { return nil }
        cache.insert(image, for: request)
        return image
    }

    nonisolated private static func thumbnail(_ path: String) -> CGImage? {
        autoreleasepool { thumbnail(of: NSWorkspace.shared.icon(forFile: path)) }
    }

    nonisolated static func thumbnail(of icon: NSImage) -> CGImage? {
        let size = icon.size
        guard size.width.isFinite, size.height.isFinite, size.width > 0, size.height > 0 else { return nil }
        let longest = max(size.width, size.height)
        let pixels = CGFloat(maximumPixelSize)
        let width = max(1, Int((size.width / longest * pixels).rounded()))
        let height = max(1, Int((size.height / longest * pixels).rounded()))
        guard let colorSpace = CGColorSpace(name: CGColorSpace.displayP3),
              let bitmap = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                     space: colorSpace, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }

        // Give AppKit the final pixel dimensions so it can select a suitable
        // representation without serializing all representations to TIFF.
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        let context = NSGraphicsContext(cgContext: bitmap, flipped: false)
        context.imageInterpolation = .high
        NSGraphicsContext.current = context
        icon.draw(in: CGRect(x: 0, y: 0, width: width, height: height), from: .zero,
                  operation: .copy, fraction: 1, respectFlipped: false, hints: nil)
        return bitmap.makeImage()
    }
}
