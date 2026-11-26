import EbbCore

struct DuplicateReviewScope {
    let groups: [DuplicateGroup]
    let extraBytes: UInt64
    let extraCopyCount: Int
    let skippedCount: Int
    var hasExtras: Bool { extraCopyCount > 0 }

    init(_ projection: DuplicateResultProjection, skipping skippedGroups: Set<String>, keeping keepers: [String: String]) {
        if skippedGroups.isEmpty {
            groups = projection.groups
            extraBytes = projection.extraBytes
            extraCopyCount = projection.extraCopyCount
            skippedCount = 0
            return
        }
        var skippedBytes: UInt64 = 0
        var skippedCopies = 0
        groups = projection.groups.filter { group in
            guard skippedGroups.contains(group.id) else { return true }
            skippedBytes += group.extraBytes(keeping: keepers[group.id])
            skippedCopies += Self.extraCopies(in: group)
            return false
        }
        extraBytes = projection.extraBytes - skippedBytes
        extraCopyCount = projection.extraCopyCount - skippedCopies
        skippedCount = projection.groups.count - groups.count
    }

    static func extraCopies(in group: DuplicateGroup) -> Int {
        guard let first = group.copies.first, group.copies.dropFirst().contains(where: { $0.path != first.path }) else { return 0 }
        // Reviewed search results contain distinct paths. One path per match stays in place.
        return group.copies.count - 1
    }
}
