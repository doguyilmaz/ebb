import EbbCore

struct DuplicateReviewScope {
    let groups: [DuplicateGroup]
    let extraBytes: UInt64
    let hasExtras: Bool
    let skippedCount: Int

    init(_ projection: DuplicateResultProjection, skipping skippedGroups: Set<String>, keeping keepers: [String: String]) {
        if skippedGroups.isEmpty {
            groups = projection.groups
            extraBytes = projection.extraBytes
            hasExtras = projection.hasExtras
            skippedCount = 0
            return
        }
        var skippedBytes: UInt64 = 0
        groups = projection.groups.filter { group in
            guard skippedGroups.contains(group.id) else { return true }
            skippedBytes += group.extraBytes(keeping: keepers[group.id])
            return false
        }
        extraBytes = projection.extraBytes - skippedBytes
        hasExtras = groups.contains(where: Self.hasMultiplePaths)
        skippedCount = projection.groups.count - groups.count
    }

    static func hasMultiplePaths(_ group: DuplicateGroup) -> Bool {
        guard let first = group.copies.first else { return false }
        return group.copies.dropFirst().contains { $0.path != first.path }
    }
}
