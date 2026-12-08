import Foundation

struct PlanExecutionFailure: Decodable, Sendable {
    let error: String
    let code: String
    let result: PlanResult
}
