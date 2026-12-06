import Foundation

struct RestoreFailure: Decodable, Sendable {
    let error: String
    let code: String
    let result: RestoreResult
}
