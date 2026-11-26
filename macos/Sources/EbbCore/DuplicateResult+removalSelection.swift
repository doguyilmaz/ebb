public extension DuplicateResult {
    func removalSelection(keeping choices: [String: String] = [:], including groupIDs: Set<String>? = nil,
                          leaving extraCopies: [String: Set<String>] = [:]) -> DuplicateSelection {
        if extraCopies.contains(where: { groupIDs?.contains($0.key) ?? true }) {
            return DuplicateSelection(resultTime: time, copyGroups: groups.compactMap { group in
                guard groupIDs?.contains(group.id) ?? true, let keep = group.copyToKeep(preferred: choices[group.id]) else { return nil }
                let targets = group.copies.filter { $0.path != keep.path && extraCopies[group.id]?.contains($0.path) != true }.map(\.path)
                return targets.isEmpty ? nil : .init(keepPath: keep.path, targetPaths: targets)
            })
        }
        return DuplicateSelection(resultTime: time, keepPaths: groups.compactMap { group in
            guard group.copies.count > 1, groupIDs?.contains(group.id) ?? true else { return nil }
            return group.copyToKeep(preferred: choices[group.id])?.path
        })
    }
}
