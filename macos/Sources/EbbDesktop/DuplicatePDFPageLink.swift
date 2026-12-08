import Combine
import EbbRuntime
import Foundation

/// Linking keeps two open pages in step while each copy uses its guarded reader.
/// A preview the user hasn't opened stays idle until they choose to load it.
@MainActor
final class DuplicatePDFPageLink: ObservableObject {
    enum Status: Equatable {
        case idle
        case reading(Int)
        case failed(page: Int, initiator: DuplicatePreviewRequest, message: String, canRetry: Bool)
        case copyChanged

        var isReading: Bool { if case .reading = self { true } else { false } }
    }

    private struct Registration {
        weak var preview: DuplicatePreviewState?
    }

    private var registrations: [DuplicatePreviewRequest: Registration] = [:]
    @Published private(set) var status: Status = .idle
    private var inFlight: Set<DuplicatePreviewRequest> = []
    private var task: Task<Void, Never>?
    private var generation = UUID()

    func attach(_ preview: DuplicatePreviewState, for request: DuplicatePreviewRequest) {
        if inFlight.contains(request), registrations[request]?.preview !== preview { cancel() }
        registrations[request] = Registration(preview: preview)
    }

    func detach(_ preview: DuplicatePreviewState, for request: DuplicatePreviewRequest) {
        guard registrations[request]?.preview === preview else { return }
        if inFlight.contains(request) { cancel() }
        registrations.removeValue(forKey: request)
    }

    func page(for request: DuplicatePreviewRequest) -> Int? {
        registrations[request]?.preview?.pageForLink(in: request)
    }

    func move(_ request: DuplicatePreviewRequest, to page: Int) {
        registrations[request]?.preview?.showPage(page, for: request, followingLinkedPage: true)
    }

    func align(keeping: DuplicatePreviewRequest, compared: DuplicatePreviewRequest) {
        if let page = page(for: keeping) { turn(from: keeping, to: compared, page: page) }
        else if let page = page(for: compared) { turn(from: compared, to: keeping, page: page) }
    }

    func turn(from first: DuplicatePreviewRequest, to second: DuplicatePreviewRequest, page: Int) {
        guard let source = registrations[first]?.preview, !status.isReading else { return }
        guard let peer = registrations[second]?.preview,
              source.hasOpenPDF(first), peer.hasOpenPDF(second) else {
            status = .idle
            if source.showPage(page, for: first) { move(second, to: page) }
            return
        }
        guard page > 0, page <= min(source.pageCount ?? 0, peer.pageCount ?? 0) else { return }
        if source.pageNumber == page && peer.pageNumber == page &&
            source.pageForLink(in: first) == page && peer.pageForLink(in: second) == page {
            status = .idle
            return
        }

        source.stopIndependentRead()
        peer.stopIndependentRead()
        let firstPage = first.selectingPage(page).selectingResolution(.thumbnail)
        let secondPage = second.selectingPage(page).selectingResolution(.thumbnail)
        let cachedFirst = source.cachedLinkedPage(firstPage)
        let cachedSecond = peer.cachedLinkedPage(secondPage)
        if let cachedFirst, let cachedSecond {
            source.acceptLinkedPage(cachedFirst)
            peer.acceptLinkedPage(cachedSecond)
            status = .idle
            return
        }

        let generation = UUID()
        self.generation = generation
        inFlight = [first, second]
        status = .reading(page)
        task = Task { [weak self] in
            var reading = firstPage
            do {
                let firstFrame: PDFComparisonPreviewFrame
                if let cachedFirst { firstFrame = cachedFirst }
                else { firstFrame = try await source.readLinkedPage(firstPage) }
                try Task.checkCancellation()
                reading = secondPage
                let secondFrame: PDFComparisonPreviewFrame
                if let cachedSecond { secondFrame = cachedSecond }
                else { secondFrame = try await peer.readLinkedPage(secondPage) }
                guard let self, self.generation == generation, !Task.isCancelled else { return }
                source.acceptLinkedPage(firstFrame)
                peer.acceptLinkedPage(secondFrame)
                finish(.idle)
            } catch {
                guard let self, self.generation == generation, !Task.isCancelled else { return }
                let message = error.localizedDescription
                let retry: Bool
                switch error {
                case let issue as DuplicatePreviewError where issue == .changed || issue == .unverified:
                    let affected = reading == firstPage ? source : peer
                    affected.rejectChangedLinkedFile(reading, error: issue)
                    finish(.copyChanged)
                    return
                case DuplicatePreviewError.unsupported, DuplicatePreviewError.invalidPage, DuplicatePreviewError.tooLarge:
                    retry = false
                default:
                    retry = true
                }
                finish(.failed(page: page, initiator: first, message: message, canRetry: retry))
            }
        }
    }

    func cancel() {
        task?.cancel()
        generation = UUID()
        finish(.idle)
    }

    private func finish(_ next: Status) {
        task = nil
        inFlight.removeAll()
        if status != next { status = next }
    }

    deinit { task?.cancel() }
}
