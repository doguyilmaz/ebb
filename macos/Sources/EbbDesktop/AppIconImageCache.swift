import AppKit

/// The displayed image survives cell/page recreation. All access is on the UI
/// actor; filesystem reads remain in AppIconLoader. Exact revisions never alias.
@MainActor
final class AppIconImageCache {
    static let shared = AppIconImageCache()
    private var images: [AppIconRequest: NSImage] = [:]
    private var order: [AppIconRequest] = []
    private let capacity: Int

    init(capacity: Int = 256) { self.capacity = max(0, capacity) }
    func image(for request: AppIconRequest) -> NSImage? {
        guard let image = images[request] else { return nil }
        touch(request)
        return image
    }
    func insert(_ image: NSImage, for request: AppIconRequest) {
        guard capacity > 0 else { return }
        // Loader thumbnails are bounded. Refuse oversized custom
        // representations so the count bound also bounds retained pixel data.
        guard !image.representations.isEmpty, image.representations.allSatisfy({
            $0.pixelsWide > 0 && $0.pixelsWide <= AppIconLoader.maximumPixelSize &&
                $0.pixelsHigh > 0 && $0.pixelsHigh <= AppIconLoader.maximumPixelSize
        }), image.representations.count == 1 else { return }
        if images[request] == nil, images.count >= capacity, let oldest = order.first {
            images.removeValue(forKey: oldest); order.removeFirst()
        }
        images[request] = image; touch(request)
    }
    private func touch(_ request: AppIconRequest) {
        order.removeAll { $0 == request }; order.append(request)
    }
}
