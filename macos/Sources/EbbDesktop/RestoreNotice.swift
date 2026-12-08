import EbbCore
import Foundation

struct RestoreNotice: Identifiable {
    let id = UUID()
    weak var client: EbbClient?
    let result: RestoreResult
}
