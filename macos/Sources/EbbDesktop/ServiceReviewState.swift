import Combine
import EbbCore
import EbbRuntime
import Foundation

@MainActor
final class ServiceReviewState: ObservableObject {
    @Published private(set) var request: ServiceReviewRequest?
    @Published private(set) var phase: ServiceReviewPhase = .checking
    @Published private(set) var attempt = 0
    private weak var connection: EbbClient?
    private var wasConnected = false
    private var task: Task<Void, Never>?
    private var checkID = UUID()
    private let inspect: (ServiceAction) async throws -> ServiceReview
    init(inspect: ((ServiceAction) async throws -> ServiceReview)? = nil) {
        let controller = ServiceChangeController()
        self.inspect = inspect ?? { try await controller.review($0) }
    }
    func open(_ action: ServiceAction, client: EbbClient?) {
        close(); request = ServiceReviewRequest(action: action); phase = .checking; attempt = 0
        wasConnected = client != nil; connection = client
    }
    func recheck(action: ServiceAction? = nil, client: EbbClient?) {
        guard let current = request else { return }
        task?.cancel(); task = nil; checkID = UUID()
        request = ServiceReviewRequest(id: current.id, action: action ?? current.action)
        wasConnected = client != nil; connection = client; phase = .checking; attempt += 1
    }
    func close(id: UUID? = nil) {
        if let id, request?.id != id { return }
        task?.cancel(); task = nil; checkID = UUID(); request = nil; connection = nil; wasConnected = false
    }
    func matches(_ client: EbbClient?) -> Bool { wasConnected ? client != nil && connection === client : client == nil }
    func check(_ request: ServiceReviewRequest) async {
        guard self.request?.id == request.id, self.request?.action == request.action else { return }
        task?.cancel()
        let checkID = UUID(); self.checkID = checkID
        let task = Task<Void, Never> { [weak self, inspect] in
            do {
                let review = try await inspect(request.action)
                guard let self, self.request?.id == request.id, self.checkID == checkID, !Task.isCancelled else { return }
                let token = review.token ?? ""
                guard review.action == request.action.rawValue, !review.message.isEmpty,
                      !review.available || (token.utf8.count == 64 && token.utf8.allSatisfy { (48...57).contains($0) || (97...102).contains($0) }) else {
                    phase = .failed("The service review was incomplete. Check it again."); return
                }
                phase = .result(review)
            } catch {
                guard let self, self.request?.id == request.id, self.checkID == checkID, !Task.isCancelled, !(error is CancellationError) else { return }
                phase = .failed(error.localizedDescription)
            }
        }
        self.task = task
        await withTaskCancellationHandler { await task.value } onCancel: { task.cancel() }
        if self.request?.id == request.id, self.checkID == checkID { self.task = nil }
    }
    func confirmation(_ id: UUID, client: EbbClient?) -> ServiceReview? {
        guard request?.id == id else { return nil }
        guard matches(client) else { phase = .failed("The connection changed. Review the service again."); return nil }
        guard case .result(let review) = phase, review.available else { return nil }
        close(id: id); return review
    }
}
