import EbbCore

struct DuplicateReviewScope {
    let groups: [DuplicateGroup]
    let extraBytes: UInt64
    let extraCopyCount: Int
    let skippedCount: Int
    let leftCopyCount: Int
    var hasExtras: Bool { extraCopyCount > 0 }

    init(_ projection: DuplicateResultProjection, skipping skippedGroups: Set<String>, keeping keepers: [String: String],
         leaving copies: [String: Set<String>] = [:]) {
        if skippedGroups.isEmpty && copies.isEmpty {
            groups = projection.groups
            extraBytes = projection.extraBytes
            extraCopyCount = projection.extraCopyCount
            skippedCount = 0
            leftCopyCount = 0
            return
        }
        var skippedBytes: UInt64 = 0
        var skippedCopies = 0
        var left = 0
        groups = projection.groups.filter { group in
            let extras = Self.extraCopies(in: group)
            if skippedGroups.contains(group.id) {
                skippedBytes += group.extraBytes(keeping: keepers[group.id])
                skippedCopies += extras
                return false
            }
            guard let paths = copies[group.id] else { return true }
            let keep = group.copyToKeep(preferred: keepers[group.id])?.path
            var removed = 0
            for copy in group.copies where copy.path != keep && paths.contains(copy.path) {
                removed += 1
                skippedBytes += copy.bytes
            }
            left += removed
            skippedCopies += removed
            return removed < extras
        }
        extraBytes = projection.extraBytes - skippedBytes
        extraCopyCount = projection.extraCopyCount - skippedCopies
        skippedCount = projection.groups.count - groups.count
        leftCopyCount = left
    }

    static func extraCopies(in group: DuplicateGroup) -> Int {
        guard let first = group.copies.first, group.copies.dropFirst().contains(where: { $0.path != first.path }) else { return 0 }
        // Reviewed search results contain distinct paths. One path per match stays in place.
        return group.copies.count - 1
    }
}
