public extension DuplicateResult {
    func removalSelection(keeping choices: [String: String] = [:]) -> DuplicateSelection {
        DuplicateSelection(resultTime: time, keepPaths: groups.compactMap { group in
            guard group.copies.count > 1 else { return nil }
            return group.copyToKeep(preferred: choices[group.id])?.path
        })
    }
}
