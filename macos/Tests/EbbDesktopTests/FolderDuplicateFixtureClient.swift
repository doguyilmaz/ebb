import EbbCore
import Foundation
@testable import EbbDesktop

actor FolderDuplicateFixtureClient: FolderDuplicatesClient {
    private var requests: [FolderDuplicatesRequest] = []
    private var cancellations: [String] = []
    private var startObservers: [(Int, CheckedContinuation<Void, Never>)] = []
    private var cancelObservers: [(Int, CheckedContinuation<Void, Never>)] = []
    private var heldStart: CheckedContinuation<Void, Never>?
    private var heldCancellation: CheckedContinuation<Void, Never>?
    private var holdsNextStart = false
    private var holdsNextCancellation = false
    private var refusesCancellation = false
    private let mountedRoot: String?

    init(mountedRoot: String? = nil) { self.mountedRoot = mountedRoot }

    func holdStart() { holdsNextStart = true }
    func holdCancellation(refusing: Bool = false) { holdsNextCancellation = true; refusesCancellation = refusing }
    func allowCancellation() { refusesCancellation = false }
    func releaseStart() { heldStart?.resume(); heldStart = nil }
    func releaseCancellation() { heldCancellation?.resume(); heldCancellation = nil }
    func startedRequests() -> [FolderDuplicatesRequest] { requests }
    func cancelledIDs() -> [String] { cancellations }
    func waitForStarts(_ count: Int) async {
        if requests.count >= count { return }
        await withCheckedContinuation { startObservers.append((count, $0)) }
    }
    func waitForCancellations(_ count: Int) async {
        if cancellations.count >= count { return }
        await withCheckedContinuation { cancelObservers.append((count, $0)) }
    }
    func startFolderDuplicates(_ request: FolderDuplicatesRequest) async throws -> FolderDuplicatesState {
        requests.append(request)
        let observers = startObservers.filter { requests.count >= $0.0 }
        startObservers.removeAll { requests.count >= $0.0 }; observers.forEach { $0.1.resume() }
        if holdsNextStart {
            holdsNextStart = false
            await withCheckedContinuation { heldStart = $0 }
        }
        // Return the stale acknowledgement even after DELETE. The native owner
        // must reject it rather than relying on transport order.
        if request.path == mountedRoot {
            return .init(id: request.id, path: request.path, state: "failed",
                         errorCode: "folder-location-mounted-root")
        }
        return Self.ready(request)
    }
    func folderDuplicates(id: String) async throws -> FolderDuplicatesState {
        guard let request = requests.first(where: { $0.id == id }) else { throw EbbClientError.invalidResponse }
        return Self.ready(request)
    }
    func cancelFolderDuplicates(id: String) async throws -> FolderDuplicatesState {
        cancellations.append(id)
        let observers = cancelObservers.filter { cancellations.count >= $0.0 }
        cancelObservers.removeAll { cancellations.count >= $0.0 }; observers.forEach { $0.1.resume() }
        if holdsNextCancellation {
            holdsNextCancellation = false
            await withCheckedContinuation { heldCancellation = $0 }
        }
        if refusesCancellation { throw URLError(.networkConnectionLost) }
        return .init(id: id, path: requests.first { $0.id == id }?.path ?? "", state: "cancelled")
    }
    nonisolated static func ready(_ request: FolderDuplicatesRequest, verification: String = "owned-folder-v1", expires: Date = Date().addingTimeInterval(300)) -> FolderDuplicatesState {
        let size: UInt64 = 2 << 20
        let group = DuplicateGroup(size: size, copies: [
            .init(path: request.referencePath ?? request.path + "/original.pdf", bytes: size),
            .init(path: request.path + "/copy.pdf", bytes: size)
        ], wasted: size)
        let result = DuplicateResult(root: request.path, time: request.id, groups: [group], wasted: size, hashed: 2,
            minSize: request.referencePath == nil ? max(request.minSize ?? 0, 1 << 20) : 1 << 20,
            verification: verification, referencePath: request.referencePath)
        return .init(id: request.id, path: request.path, state: "ready", expires: expires.ISO8601Format(Date.ISO8601FormatStyle(includingFractionalSeconds: true)),
            inventory: .init(root: request.path, files: 2, directories: 1), result: result)
    }
}
