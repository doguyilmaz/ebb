import Combine
import EbbRuntime

/// Only mounted previews participate. Linking never starts a preview the user
/// has not opened, and each file keeps its own guarded reader and page state.
@MainActor
final class DuplicatePDFPageLink: ObservableObject {
    private struct Registration {
        weak var preview: DuplicatePreviewState?
    }

    private var registrations: [DuplicatePreviewRequest: Registration] = [:]

    func attach(_ preview: DuplicatePreviewState, for request: DuplicatePreviewRequest) {
        registrations[request] = Registration(preview: preview)
    }

    func detach(_ preview: DuplicatePreviewState, for request: DuplicatePreviewRequest) {
        if registrations[request]?.preview === preview { registrations.removeValue(forKey: request) }
    }

    func page(for request: DuplicatePreviewRequest) -> Int? {
        registrations[request]?.preview?.pageForLink(in: request)
    }

    func move(_ request: DuplicatePreviewRequest, to page: Int) {
        registrations[request]?.preview?.showPage(page, for: request, followingLinkedPage: true)
    }

    func align(keeping: DuplicatePreviewRequest, compared: DuplicatePreviewRequest) {
        if let page = page(for: keeping) { move(compared, to: page) }
        else if let page = page(for: compared) { move(keeping, to: page) }
    }
}
