import Foundation

extension EbbClient {
    /// Preserves a matching execution receipt on the specific cleanup error
    /// contract. Generic POST calls continue to throw for every non-2xx reply.
    public func executePlan(_ id: String) async throws -> PlanExecutionOutcome {
        let (data, response) = try await send(path: "/plans/\(id)/execute", method: "POST", body: nil)
        if (200..<300).contains(response.statusCode) {
            let result: PlanResult
            do { result = try JSONDecoder().decode(PlanResult.self, from: data) }
            catch { throw EbbClientError.decoding(error.localizedDescription) }
            guard result.planId == id else { throw EbbClientError.invalidResponse }
            return .completed(result)
        }
        if response.statusCode == 500,
           let failure = try? JSONDecoder().decode(PlanExecutionFailure.self, from: data),
           failure.code == "cleanup-incomplete", !failure.error.isEmpty, failure.result.planId == id {
            return .needsAttention(result: failure.result, status: response.statusCode, message: failure.error)
        }
        throw Self.httpError(status: response.statusCode, data: data)
    }
}
