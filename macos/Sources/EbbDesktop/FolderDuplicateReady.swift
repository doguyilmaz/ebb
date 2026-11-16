import EbbCore
import Foundation

struct FolderDuplicateReady {
    let id: String
    let result: DuplicateResult
    let inventory: FolderDuplicateInventory
    let expires: Date

    init?(_ state: FolderDuplicatesState, request: FolderDuplicatesRequest, now: Date = Date()) {
        guard state.id == request.id, state.path == request.path, state.state == "ready",
              let result = state.result, result.root == request.path, result.referencePath == request.referencePath,
              result.verification == "owned-folder-v1", !result.time.isEmpty,
              result.minSize == (request.referencePath == nil ? max(request.minSize ?? 0, 1 << 20) : 1 << 20),
              let inventory = state.inventory, inventory.root == request.path,
              let expires = (try? Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse(state.expires)) ?? (try? Date.ISO8601FormatStyle().parse(state.expires)), expires > now else { return nil }
        self.id = state.id; self.result = result; self.inventory = inventory; self.expires = expires
    }
}
