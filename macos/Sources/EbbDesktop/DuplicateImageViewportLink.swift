import AppKit
import Combine
import EbbRuntime

/// Keeps two mounted photos in step without observing the SwiftUI workspace
/// during a drag. Requests identify the exact pair, including its evidence.
@MainActor
final class DuplicateImageViewportLink: ObservableObject {
    private struct Registration {
        weak var viewport: DuplicatePreviewScrollView?
    }

    private var registrations: [DuplicatePreviewRequest: Registration] = [:]
    private var pair: Set<DuplicatePreviewRequest> = []
    private var position: DuplicatePreviewPosition?

    func attach(_ viewport: DuplicatePreviewScrollView, for request: DuplicatePreviewRequest) {
        if registrations[request]?.viewport === viewport { return }
        if let previous = registrations[request]?.viewport { detach(previous, for: request) }
        registrations[request] = Registration(viewport: viewport)
        if pair.contains(request) {
            observe(viewport, for: request)
            if let position { viewport.applyLinkedPosition(position) }
        }
    }

    func detach(_ viewport: DuplicatePreviewScrollView, for request: DuplicatePreviewRequest) {
        guard registrations[request]?.viewport === viewport else { return }
        viewport.inspectionChanged = nil
        viewport.clearPendingLinkedPosition()
        registrations.removeValue(forKey: request)
    }

    func link(keeping kept: DuplicatePreviewRequest, compared: DuplicatePreviewRequest) {
        unlink()
        pair = [kept, compared]
        guard pair.count == 2 else { pair.removeAll(); return }
        for request in pair {
            if let viewport = registrations[request]?.viewport { observe(viewport, for: request) }
        }
        if let keptPosition = registrations[kept]?.viewport?.inspectionPosition {
            relay(keptPosition, from: kept)
        } else if let comparedPosition = registrations[compared]?.viewport?.inspectionPosition {
            relay(comparedPosition, from: compared)
        }
    }

    func unlink() {
        for request in pair {
            registrations[request]?.viewport?.inspectionChanged = nil
            registrations[request]?.viewport?.clearPendingLinkedPosition()
        }
        pair.removeAll()
        position = nil
    }

    private func observe(_ viewport: DuplicatePreviewScrollView, for request: DuplicatePreviewRequest) {
        viewport.inspectionChanged = { [weak self, weak viewport] position in
            guard let self, let viewport, registrations[request]?.viewport === viewport else { return }
            relay(position, from: request)
        }
    }

    private func relay(_ position: DuplicatePreviewPosition, from request: DuplicatePreviewRequest) {
        guard pair.contains(request), let peer = pair.first(where: { $0 != request }) else { return }
        self.position = position
        registrations[peer]?.viewport?.applyLinkedPosition(position, improveDetail: true)
    }
}
