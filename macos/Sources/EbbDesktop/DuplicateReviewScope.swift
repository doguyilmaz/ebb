import EbbCore

struct DuplicateReviewScope {
    private let visible: [DuplicateGroup]
    private let excluded: Set<Int>
    var includedCount: Int { visible.count - excluded.count }
    var skippedCount: Int { excluded.count }
    let extraBytes: UInt64
    let extraCopyCount: Int
    let leftCopyCount: Int
    var hasExtras: Bool { extraCopyCount > 0 }

    init(_ projection: DuplicateResultProjection, skipping skippedGroups: Set<String>, keeping keepers: [String: String],
         leaving copies: [String: Set<String>] = [:]) {
        visible = projection.groups
        var excluded: Set<Int> = []
        var skippedBytes: UInt64 = 0
        var skippedCopies = 0
        var left = 0

        func applyChoices(at index: Int) {
            let group = projection.groups[index]
            if skippedGroups.contains(group.id) {
                excluded.insert(index)
                skippedBytes += group.extraBytes(keeping: keepers[group.id])
                skippedCopies += Self.extraCopies(in: group)
                return
            }
            guard let paths = copies[group.id] else { return }
            let keep = group.copyToKeep(preferred: keepers[group.id])?.path
            var removed = 0
            for copy in group.copies where copy.path != keep && paths.contains(copy.path) {
                removed += 1
                skippedBytes += copy.bytes
            }
            left += removed
            skippedCopies += removed
            if removed >= Self.extraCopies(in: group) { excluded.insert(index) }
        }

        if !skippedGroups.isEmpty || !copies.isEmpty {
            if let positions = projection.positionsByGroup {
                for id in skippedGroups {
                    if let index = positions[id] { applyChoices(at: index) }
                }
                for id in copies.keys where !skippedGroups.contains(id) {
                    if let index = positions[id] { applyChoices(at: index) }
                }
            } else {
                // Older search results can have more than one row for an ID.
                for index in projection.groups.indices { applyChoices(at: index) }
            }
        }
        self.excluded = excluded
        extraBytes = projection.extraBytes - skippedBytes
        extraCopyCount = projection.extraCopyCount - skippedCopies
        leftCopyCount = left
    }

    func includedGroupIDs() -> Set<String> {
        Set(visible.indices.lazy.filter { !excluded.contains($0) }.map { visible[$0].id })
    }

    static func extraCopies(in group: DuplicateGroup) -> Int {
        guard let first = group.copies.first, group.copies.dropFirst().contains(where: { $0.path != first.path }) else { return 0 }
        // Reviewed search results contain distinct paths. One path per match stays in place.
        return group.copies.count - 1
    }
}
