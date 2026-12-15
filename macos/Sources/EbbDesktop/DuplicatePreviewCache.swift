import AppKit
import Combine
import EbbCore
import EbbRuntime

/// Keeps only previews the user has already opened. No file reads occur here.
/// Each workspace retains at most eight images and 32 MiB of decoded bitmap
/// storage. Detail upgrades replace their thumbnail. Exact searches can carry
/// an opened bitmap when both results prove the same file and content.
@MainActor
final class DuplicatePreviewCache {
    private enum ResultScope {
        case request(String?)
        case exact(String?)
    }

    private struct CopyProof: Equatable {
        let digest: String
        let bytes: UInt64
        let modified: Int64
        let stamp: DuplicateFileStamp
    }

    private struct Entry {
        let image: NSImage
        let detail: String
        let pageCount: Int?
        let cost: Int
        let inspection: PhotoInspectionBookmark?
    }

    private var previews: [DuplicatePreviewRequest: Entry] = [:]
    private var order: [DuplicatePreviewRequest] = []
    private var scope: ResultScope = .request(nil)
    private let capacity: Int
    private let byteLimit: Int
    private var pressureMonitor: AnyCancellable?
    private(set) var decodedBytes = 0

    init(capacity: Int = 8, byteLimit: Int = 32 * 1_048_576) {
        self.capacity = min(8, max(0, capacity))
        self.byteLimit = min(32 * 1_048_576, max(0, byteLimit))
    }

    func preview(for request: DuplicatePreviewRequest) -> (image: NSImage, detail: String, pageCount: Int?)? {
        guard accepts(request), let preview = previews[request] else { return nil }
        touch(request)
        return (preview.image, preview.detail, preview.pageCount)
    }

    func inspection(for request: DuplicatePreviewRequest) -> PhotoInspectionBookmark? {
        previews[request]?.inspection
    }

    func bestRequest(for request: DuplicatePreviewRequest) -> DuplicatePreviewRequest? {
        guard accepts(request) else { return nil }
        let detailed = request.selectingResolution(.inspection)
        if previews[detailed] != nil { return detailed }
        return previews[request] == nil ? nil : request
    }

    func mostRecentPage(for request: DuplicatePreviewRequest) -> DuplicatePreviewRequest? {
        guard accepts(request) else { return nil }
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
        guard cost <= byteLimit, accepts(request) else { return }
        let thumbnail = request.selectingResolution(.thumbnail)
        let detailed = request.selectingResolution(.inspection)
        if request.resolution == .thumbnail, previews[detailed] != nil { return }
        let inspection = request.isPDF ? nil : previews[detailed]?.inspection ?? previews[thumbnail]?.inspection ?? PhotoInspectionBookmark()
        // There is never a reason to keep two resolutions of the same page.
        remove(thumbnail)
        remove(detailed)
        while (previews.count >= capacity || decodedBytes + cost > byteLimit), let oldest = order.first {
            remove(oldest)
        }
        previews[request] = Entry(image: image, detail: detail, pageCount: pageCount, cost: cost, inspection: inspection)
        decodedBytes += cost
        touch(request)
        if pressureMonitor == nil {
            let source = DispatchSource.makeMemoryPressureSource(eventMask: [.warning, .critical], queue: .main)
            source.setEventHandler { [weak self] in
                MainActor.assumeIsolated { self?.evictPreviews() }
            }
            source.activate()
            pressureMonitor = AnyCancellable { source.cancel() }
        }
    }

    // Visible cards retain their own images. Keep the result boundary so
    // a late read from a retired search cannot repopulate the cache.
    func evictPreviews() {
        previews.removeAll()
        order.removeAll()
        decodedBytes = 0
    }

    func clear() {
        evictPreviews()
        scope = .request(nil)
    }

    func replaceExactResult(_ previous: DuplicateResult?, with result: DuplicateResult?) {
        defer { scope = .exact(result?.time) }
        guard !order.isEmpty, let previous, let result, previous.root == result.root,
              let verification = result.verification, verification == previous.verification,
              verification == "stable-files-v1" || verification == "owned-folder-v1" else {
            clear()
            return
        }
        let paths = Set(order.lazy.map(\.path))
        let previousIsSmaller = previous.groups.count <= result.groups.count
        let smaller = previousIsSmaller ? previous : result
        let larger = previousIsSmaller ? result : previous
        let candidates = proofs(for: paths, in: smaller)
        // Skip the copies under unrelated digests in a larger search result.
        let digests = Set(candidates.values.map(\.digest))
        let confirmed = proofs(for: Set(candidates.keys), in: larger, matching: digests)
        let oldPreviews = previews
        let oldOrder = order
        clear()
        for request in oldOrder where request.resultTime == previous.time {
            guard let proof = candidates[request.path], proof == confirmed[request.path],
                  proof.stamp == request.stamp, proof.bytes == request.logicalBytes,
                  proof.modified == request.modified, let preview = oldPreviews[request] else { continue }
            let updated = DuplicatePreviewRequest(path: request.path, logicalBytes: request.logicalBytes,
                modified: request.modified, resultTime: result.time, stamp: request.stamp,
                page: request.page, resolution: request.resolution)
            previews[updated] = preview
            order.append(updated)
            decodedBytes += preview.cost
        }
    }

    private func proofs(for paths: Set<String>, in result: DuplicateResult, matching digests: Set<String>? = nil) -> [String: CopyProof] {
        guard !paths.isEmpty else { return [:] }
        var proofs: [String: CopyProof] = [:]
        for group in result.groups {
            guard let digest = group.contentHash, !digest.isEmpty,
                  digests?.contains(digest) != false else { continue }
            for copy in group.copies where paths.contains(copy.path) {
                guard let stamp = copy.stamp else { continue }
                proofs[copy.path] = CopyProof(digest: digest, bytes: group.size, modified: copy.mtime, stamp: stamp)
                if proofs.count == paths.count { return proofs }
            }
        }
        return proofs
    }

    func discardFile(for request: DuplicatePreviewRequest) {
        let identity = request.selectingPage(1).selectingResolution(.thumbnail)
        let matching = order.filter { $0.selectingPage(1).selectingResolution(.thumbnail) == identity }
        matching.forEach(remove)
    }

    private func remove(_ request: DuplicatePreviewRequest) {
        if let removed = previews.removeValue(forKey: request) { decodedBytes -= removed.cost }
        order.removeAll { $0 == request }
    }

    private func accepts(_ request: DuplicatePreviewRequest) -> Bool {
        switch scope {
        case .exact(let time):
            return request.resultTime == time
        case .request(let time):
            if time != request.resultTime {
                clear()
                scope = .request(request.resultTime)
            }
            return true
        }
    }

    private func touch(_ request: DuplicatePreviewRequest) {
        order.removeAll { $0 == request }; order.append(request)
    }
}
