import AppKit
import Combine
import EbbRuntime

struct PDFComparisonPreviewRequest: Equatable, Sendable {
    let resultID: String
    let reference: DuplicatePreviewRequest
    let candidate: DuplicatePreviewRequest?

    var page: Int { reference.page }
    var files: [DuplicatePreviewRequest] { [reference] + (candidate.map { [$0] } ?? []) }

    func comparesSameFiles(as other: Self) -> Bool {
        resultID == other.resultID && files.map { $0.selectingPage(1) } == other.files.map { $0.selectingPage(1) }
    }
}

@MainActor
struct PDFComparisonPreviewFrame {
    let id = UUID()
    let request: DuplicatePreviewRequest
    let image: NSImage
    let detail: String
    let pageCount: Int?

    init(_ preview: DuplicatePreview, request: DuplicatePreviewRequest) {
        let bitmap = NSBitmapImageRep(cgImage: preview.image)
        let image = NSImage(size: NSSize(width: preview.image.width, height: preview.image.height))
        image.addRepresentation(bitmap)
        self.init(image: image, detail: preview.detail, pageCount: preview.pageCount, request: request)
    }

    init(image: NSImage, detail: String, pageCount: Int?, request: DuplicatePreviewRequest) {
        self.image = image
        self.detail = detail
        self.pageCount = pageCount
        self.request = request
    }
}

@MainActor
final class PDFComparisonPreviewState: ObservableObject {
    struct Snapshot {
        let request: PDFComparisonPreviewRequest
        let frames: [PDFComparisonPreviewFrame]
    }

    struct Failure {
        let request: PDFComparisonPreviewRequest
        let message: String
        let canRetry: Bool
    }

    @Published private(set) var snapshot: Snapshot?
    @Published private(set) var failure: Failure?
    private var generation = UUID()
    private var inFlight: PDFComparisonPreviewRequest?

    func displayed(for request: PDFComparisonPreviewRequest) -> Snapshot? {
        guard let snapshot, snapshot.request.comparesSameFiles(as: request) else { return nil }
        return snapshot
    }

    func load(_ request: PDFComparisonPreviewRequest, read: (PDFComparisonPreviewRequest) async throws -> [DuplicatePreview]) async {
        guard !Task.isCancelled else { return }
        let generation = UUID()
        self.generation = generation
        snapshot = displayed(for: request)
        failure = nil
        inFlight = request
        defer { if self.generation == generation { inFlight = nil } }
        guard snapshot?.request != request else { return }
        do {
            let previews = try await read(request)
            guard self.generation == generation, !Task.isCancelled else { return }
            guard previews.count == request.files.count else { throw DuplicatePreviewError.unverified }
            snapshot = Snapshot(request: request, frames: zip(previews, request.files).map { PDFComparisonPreviewFrame($0.0, request: $0.1) })
        } catch {
            guard self.generation == generation, !Task.isCancelled, !(error is CancellationError) else { return }
            let stale: Bool
            let retry: Bool
            switch error {
            case DuplicatePreviewError.changed, DuplicatePreviewError.unverified: stale = true; retry = false
            case DuplicatePreviewError.unsupported, DuplicatePreviewError.invalidPage, DuplicatePreviewError.tooLarge: stale = false; retry = false
            default: stale = false; retry = true
            }
            if stale { snapshot = nil }
            failure = Failure(request: request, message: error.localizedDescription, canRetry: retry)
        }
    }

    func invalidate(_ frameRequest: DuplicatePreviewRequest, resultID: String, message: String) {
        guard let snapshot, snapshot.request.resultID == resultID,
              snapshot.request.files.contains(frameRequest.selectingResolution(.thumbnail)) else { return }
        self.snapshot = nil
        if inFlight == nil { failure = Failure(request: snapshot.request, message: message, canRetry: false) }
    }
}
