import Foundation

extension EbbClient {
    public func duplicateReviewLocations(planID: String, expectedCount: Int) async throws -> [String] {
        var endpoint = URLComponents()
        endpoint.path = "/ops/duplicate-review"
        endpoint.queryItems = [URLQueryItem(name: "plan", value: planID)]
        guard expectedCount > 0, let path = endpoint.string else { throw EbbClientError.invalidResponse }
        let record: DuplicateReviewLocations = try await get(path)
        guard record.planId == planID, record.paths.count == expectedCount else { throw EbbClientError.invalidResponse }
        return record.paths
    }
}

private struct DuplicateReviewLocations: Decodable {
    let planId: String
    let paths: [String]
}
