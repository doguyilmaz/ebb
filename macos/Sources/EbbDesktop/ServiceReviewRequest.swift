import EbbRuntime
import Foundation

struct ServiceReviewRequest: Identifiable {
    let id: UUID
    let action: ServiceAction
    init(id: UUID = UUID(), action: ServiceAction) { self.id = id; self.action = action }
}
