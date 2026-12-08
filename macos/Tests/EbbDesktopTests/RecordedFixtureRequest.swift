import Foundation

struct RecordedFixtureRequest: Sendable {
    let method: String
    let path: String
    let body: Data
}
