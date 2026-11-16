public extension DuplicateResult {
    func removalSelection(keeping choices: [String: String] = [:], including groupIDs: Set<String>? = nil) -> DuplicateSelection {
        DuplicateSelection(resultTime: time, keepPaths: groups.compactMap { group in
            guard group.copies.count > 1, groupIDs?.contains(group.id) ?? true else { return nil }
            return group.copyToKeep(preferred: choices[group.id])?.path
        })
    }
}
