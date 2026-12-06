import EbbRuntime
import Foundation

struct SystemActivityProcessCopyAction {
    let context: UUID
    let ids: Set<SystemActivityProcessID>
    let kind: SystemActivityProcessCopyKind
}
