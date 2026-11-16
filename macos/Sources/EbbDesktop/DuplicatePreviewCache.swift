import AppKit
import EbbRuntime

/// Keeps only previews the user has already opened. No file reads occur here.
/// Each workspace retains at most eight 768-pixel images, keyed by the exact
/// engine result and file stamp; a new result clears the workspace cache.
@MainActor
final class DuplicatePreviewCache {
    private var previews: [DuplicatePreviewRequest: (image: NSImage, detail: String, pageCount: Int?)] = [:]
    private var order: [DuplicatePreviewRequest] = []
    private var resultTime: String?
    private let capacity: Int

    init(capacity: Int = 8) { self.capacity = min(8, max(0, capacity)) }

    func preview(for request: DuplicatePreviewRequest) -> (image: NSImage, detail: String, pageCount: Int?)? {
        prepare(for: request)
        guard let preview = previews[request] else { return nil }
        touch(request)
        return preview
    }

    func mostRecentPage(for request: DuplicatePreviewRequest) -> DuplicatePreviewRequest? {
        prepare(for: request)
        let first = request.selectingPage(1)
        return order.last { $0.selectingPage(1) == first }
    }

    func insert(_ image: NSImage, detail: String, pageCount: Int? = nil, for request: DuplicatePreviewRequest) {
        guard capacity > 0, request.stamp != nil, image.representations.count == 1,
              request.page > 0, pageCount.map({ $0 > 0 && request.page <= $0 }) ?? (request.page == 1),
              image.representations.allSatisfy({ $0.pixelsWide > 0 && $0.pixelsWide <= 768 && $0.pixelsHigh > 0 && $0.pixelsHigh <= 768 }) else { return }
        prepare(for: request)
        if previews[request] == nil, previews.count >= capacity, let oldest = order.first {
            previews.removeValue(forKey: oldest); order.removeFirst()
        }
        previews[request] = (image, detail, pageCount)
        touch(request)
    }

    func clear() { previews.removeAll(); order.removeAll(); resultTime = nil }

    private func prepare(for request: DuplicatePreviewRequest) {
        if resultTime != request.resultTime { clear(); resultTime = request.resultTime }
    }

    private func touch(_ request: DuplicatePreviewRequest) {
        order.removeAll { $0 == request }; order.append(request)
    }
}
