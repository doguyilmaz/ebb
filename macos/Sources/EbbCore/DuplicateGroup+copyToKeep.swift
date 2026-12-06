public extension DuplicateGroup {
    func copyToKeep(preferred: String? = nil) -> DuplicateCopy? {
        if let preferred, let copy = copies.first(where: { $0.path == preferred }) { return copy }
        return copies.first
    }
}
