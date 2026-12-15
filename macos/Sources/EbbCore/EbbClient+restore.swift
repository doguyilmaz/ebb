import Foundation

extension EbbClient {
    public func restoreOperation(_ original: Operation, requireReviewedReceipt: Bool = false) async throws -> RestoreOutcome {
        guard !original.id.isEmpty, let id = original.id.addingPercentEncoding(withAllowedCharacters: .alphanumerics) else { throw EbbClientError.invalidEndpoint }
        let action = requireReviewedReceipt ? "restore-reviewed" : "undo"
        let body = requireReviewedReceipt ? try JSONEncoder().encode(original) : nil
        let (data, response) = try await send(path: "/ops/\(id)/\(action)", method: "POST", body: body)
        if (200..<300).contains(response.statusCode) { return .completed }
        if response.statusCode == 500,
           let failure = try? JSONDecoder().decode(RestoreFailure.self, from: data),
           failure.code == "restore-incomplete", !failure.error.isEmpty {
            let result = failure.result
            let operation = result.operation
            let receiptError = !(operation.logError ?? "").isEmpty
            if operation.id == "undo-" + original.id, operation.planId == original.planId,
               operation.path == original.path, operation.bytes == original.bytes,
               operation.action == "undo", operation.result == "done",
               result.receiptSaved != receiptError, receiptError || result.needsScan {
                return .needsAttention(result)
            }
        }
        throw Self.httpError(status: response.statusCode, data: data)
    }
}
