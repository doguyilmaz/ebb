import AppKit
import EbbRuntime

/// Keeps only previews the user has already opened. No file reads occur here.
/// Each workspace retains at most eight images and 32 MiB of decoded bitmap
/// storage. Detail upgrades replace their thumbnail. Exact engine result and
/// file stamp remain part of every key; a new result clears the cache.
@MainActor
final class DuplicatePreviewCache {
    private var previews: [DuplicatePreviewRequest: (image: NSImage, detail: String, pageCount: Int?, cost: Int)] = [:]
    private var order: [DuplicatePreviewRequest] = []
    private var resultTime: String?
    private let capacity: Int
    private let byteLimit: Int
    private(set) var decodedBytes = 0

    init(capacity: Int = 8, byteLimit: Int = 32 * 1_048_576) {
        self.capacity = min(8, max(0, capacity))
        self.byteLimit = min(32 * 1_048_576, max(0, byteLimit))
    }

    func preview(for request: DuplicatePreviewRequest) -> (image: NSImage, detail: String, pageCount: Int?)? {
        prepare(for: request)
        guard let preview = previews[request] else { return nil }
        touch(request)
        return (preview.image, preview.detail, preview.pageCount)
    }

    func bestRequest(for request: DuplicatePreviewRequest) -> DuplicatePreviewRequest? {
        prepare(for: request)
        let detailed = request.selectingResolution(.inspection)
        if previews[detailed] != nil { return detailed }
        return previews[request] == nil ? nil : request
    }

    func mostRecentPage(for request: DuplicatePreviewRequest) -> DuplicatePreviewRequest? {
        prepare(for: request)
        let first = request.selectingPage(1).selectingResolution(.thumbnail)
        return order.last { $0.selectingPage(1).selectingResolution(.thumbnail) == first }
    }

    func insert(_ image: NSImage, detail: String, pageCount: Int? = nil, for request: DuplicatePreviewRequest) {
        guard capacity > 0, request.stamp != nil, image.representations.count == 1,
              request.page > 0, pageCount.map({ $0 > 0 && request.page <= $0 }) ?? (request.page == 1),
              let bitmap = image.representations.first as? NSBitmapImageRep,
              bitmap.pixelsWide > 0, bitmap.pixelsWide <= request.resolution.maximumPixels,
              bitmap.pixelsHigh > 0, bitmap.pixelsHigh <= request.resolution.maximumPixels else { return }
        let (allocated, overflow) = bitmap.bytesPerRow.multipliedReportingOverflow(by: bitmap.pixelsHigh)
        guard !overflow, allocated > 0 else { return }
        let cost = max(allocated, bitmap.pixelsWide * bitmap.pixelsHigh * 4)
        guard cost <= byteLimit else { return }
        prepare(for: request)
        if request.resolution == .thumbnail, previews[request.selectingResolution(.inspection)] != nil { return }
        // There is never a reason to keep two resolutions of the same page.
        remove(request.selectingResolution(.thumbnail))
        remove(request.selectingResolution(.inspection))
        while (previews.count >= capacity || decodedBytes + cost > byteLimit), let oldest = order.first {
            remove(oldest)
        }
        previews[request] = (image, detail, pageCount, cost)
        decodedBytes += cost
        touch(request)
    }

    func clear() { previews.removeAll(); order.removeAll(); resultTime = nil; decodedBytes = 0 }

    func discardFile(for request: DuplicatePreviewRequest) {
        let identity = request.selectingPage(1).selectingResolution(.thumbnail)
        let matching = order.filter { $0.selectingPage(1).selectingResolution(.thumbnail) == identity }
        matching.forEach(remove)
    }

    private func remove(_ request: DuplicatePreviewRequest) {
        if let removed = previews.removeValue(forKey: request) { decodedBytes -= removed.cost }
        order.removeAll { $0 == request }
    }

    private func prepare(for request: DuplicatePreviewRequest) {
        if resultTime != request.resultTime { clear(); resultTime = request.resultTime }
    }

    private func touch(_ request: DuplicatePreviewRequest) {
        order.removeAll { $0 == request }; order.append(request)
    }
}
