import EbbCore
import Foundation

struct FolderDuplicateReady {
    let id: String
    let result: DuplicateResult
    let inventory: FolderDuplicateInventory
    let expires: Date

    init?(_ state: FolderDuplicatesState, request: FolderDuplicatesRequest, now: Date = Date()) {
        guard state.id == request.id, FilePathKey.matches(state.path, request.path), state.state == "ready",
              let result = state.result, FilePathKey.matches(result.root, request.path), FilePathKey.matches(result.referencePath, request.referencePath),
              result.verification == "owned-folder-v1", !result.time.isEmpty,
              Self.matchesMinimum(result, request: request),
              request.referenceStamp.map({ stamp in
                  result.groups.count <= 1 && result.groups.allSatisfy { group in
                      group.copies.contains { FilePathKey.matches($0.path, request.referencePath) && $0.stamp == stamp }
                  }
              }) ?? true,
              let inventory = state.inventory, FilePathKey.matches(inventory.root, request.path),
              let expires = (try? Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse(state.expires)) ?? (try? Date.ISO8601FormatStyle().parse(state.expires)), expires > now else { return nil }
        self.id = state.id; self.result = result; self.inventory = inventory; self.expires = expires
    }

    private static func matchesMinimum(_ result: DuplicateResult, request: FolderDuplicatesRequest) -> Bool {
        let broadMinimum: UInt64 = 1 << 20
        guard let minimum = result.minSize else { return false }
        guard let reference = request.referencePath else { return minimum == max(request.minSize ?? 0, broadMinimum) }
        if minimum == broadMinimum { return true }
        return minimum > 0 && minimum < broadMinimum && result.groups.count <= 1 &&
            result.groups.allSatisfy { group in group.size == minimum && group.copies.contains { FilePathKey.matches($0.path, reference) } }
    }
}
