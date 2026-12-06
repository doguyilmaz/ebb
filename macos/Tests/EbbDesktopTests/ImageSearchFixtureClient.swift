import EbbCore
import Foundation
import EbbRuntime
@testable import EbbDesktop

actor ImageSearchFixtureClient: ImageCatalogClient {
    private var heldCheck: CheckedContinuation<Void, Never>?
    private var checkObserver: CheckedContinuation<Void, Never>?
    private var holdsNextCheck = false
    private var checks: [[String]] = []
    private var requests: [ImageCatalogRequest] = []
    private var cancellations: [String] = []
    private var startObservers: [(Int, CheckedContinuation<Void, Never>)] = []
    private var cancelObservers: [(Int, CheckedContinuation<Void, Never>)] = []
    private var heldStart: CheckedContinuation<Void, Never>?
    private var heldCancellation: CheckedContinuation<Void, Never>?
    private var holdsNextStart = false
    private var holdsNextCancellation = false
    private var refusesCancellation = false

    func holdCheck() { holdsNextCheck = true }
    func releaseCheck() { heldCheck?.resume(); heldCheck = nil }
    func checkCount() -> Int { checks.count }
    func checkedPaths() -> [[String]] { checks }
    func waitForCheck() async {
        if !checks.isEmpty { return }
        await withCheckedContinuation { checkObserver = $0 }
    }
    func holdStart() { holdsNextStart = true }
    func holdCancellation(refusing: Bool = false) { holdsNextCancellation = true; refusesCancellation = refusing }
    func allowCancellation() { refusesCancellation = false }
    func releaseStart() { heldStart?.resume(); heldStart = nil }
    func releaseCancellation() { heldCancellation?.resume(); heldCancellation = nil }
    func startedRequests() -> [ImageCatalogRequest] { requests }
    func cancelledIDs() -> [String] { cancellations }
    func waitForStarts(_ count: Int) async {
        if requests.count >= count { return }
        await withCheckedContinuation { startObservers.append((count, $0)) }
    }
    func waitForCancellations(_ count: Int) async {
        if cancellations.count >= count { return }
        await withCheckedContinuation { cancelObservers.append((count, $0)) }
    }
    func startImageCatalog(_ request: ImageCatalogRequest) async throws -> ImageCatalogState {
        requests.append(request)
        let observers = startObservers.filter { requests.count >= $0.0 }
        startObservers.removeAll { requests.count >= $0.0 }; observers.forEach { $0.1.resume() }
        if holdsNextStart {
            holdsNextStart = false
            await withCheckedContinuation { heldStart = $0 }
        }
        // Return the stale acknowledgement even after DELETE. The native owner
        // must reject it rather than relying on transport order.
        return Self.ready(request)
    }
    func imageCatalog(id: String) async throws -> ImageCatalogState {
        guard let request = requests.first(where: { $0.id == id }) else { throw EbbClientError.invalidResponse }
        return Self.ready(request)
    }
    func cancelImageCatalog(id: String) async throws -> ImageCatalogState {
        cancellations.append(id)
        let observers = cancelObservers.filter { cancellations.count >= $0.0 }
        cancelObservers.removeAll { cancellations.count >= $0.0 }; observers.forEach { $0.1.resume() }
        if holdsNextCancellation {
            holdsNextCancellation = false
            await withCheckedContinuation { heldCancellation = $0 }
        }
        if refusesCancellation { throw URLError(.networkConnectionLost) }
        return .init(id: id, path: requests.first { $0.id == id }?.path ?? "", state: "cancelled", created: "", expires: "")
    }
    func imageCatalogPage(id: String, offset: Int, limit: Int) async throws -> ImageCatalogPage { throw EbbClientError.invalidResponse }
    func checkImageCatalog(id: String, paths: [String]) async throws -> ImageCatalogCheck {
        checks.append(paths)
        checkObserver?.resume(); checkObserver = nil
        if holdsNextCheck {
            holdsNextCheck = false
            await withCheckedContinuation { heldCheck = $0 }
        }
        throw EbbClientError.invalidResponse
    }
    nonisolated static func ready(_ request: ImageCatalogRequest) -> ImageCatalogState {
        let time = Date().ISO8601Format()
        return .init(id: request.id, path: request.path, state: "ready", created: time, expires: Date().addingTimeInterval(300).ISO8601Format(),
                     summary: .init(root: request.path, time: time, candidates: 1, skipped: 0, encodedBytes: 10, observedFiles: 1, nonImageFiles: 0, incompleteDirectories: 0, problems: 0, elapsed: 1),
                     kind: request.kind)
    }
}
