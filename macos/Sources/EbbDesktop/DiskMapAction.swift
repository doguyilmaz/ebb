import Foundation

struct DiskMapAction: Sendable {
    let generation: UUID
    let key: String
}
