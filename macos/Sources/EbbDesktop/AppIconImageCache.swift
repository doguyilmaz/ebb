import AppKit

/// The displayed image survives cell/page recreation. All access is on the UI
/// actor; filesystem reads remain in AppIconLoader. Exact revisions never alias.
@MainActor
final class AppIconImageCache {
    static let shared = AppIconImageCache()
    private let images: AppIconCache<NSImage>

    init(capacity: Int = 256) { images = AppIconCache(capacity: capacity) }

    func image(for request: AppIconRequest) -> NSImage? { images.image(for: request) }

    func insert(_ image: NSImage, for request: AppIconRequest) {
        // Loader thumbnails are bounded. Refuse oversized custom
        // representations so the count bound also bounds retained pixel data.
        guard !image.representations.isEmpty, image.representations.allSatisfy({
            $0.pixelsWide > 0 && $0.pixelsWide <= AppIconLoader.maximumPixelSize &&
                $0.pixelsHigh > 0 && $0.pixelsHigh <= AppIconLoader.maximumPixelSize
        }), image.representations.count == 1 else { return }
        images.insert(image, for: request)
    }
}
