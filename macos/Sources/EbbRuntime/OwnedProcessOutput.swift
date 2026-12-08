import Foundation

struct OwnedProcessOutput: Sendable {
    let status: Int32
    let output: Data
    let diagnostic: String
}
