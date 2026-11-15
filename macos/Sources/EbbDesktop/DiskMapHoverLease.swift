import Foundation

struct DiskMapHoverLease: Equatable, Sendable {
    let context: UUID
    let owner: UUID
    let source: DiskMapHoverSource
}
