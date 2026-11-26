public extension DuplicateGroup {
    func extraBytes(keeping preferred: String? = nil, leaving paths: Set<String> = []) -> UInt64 {
        guard let keep = copyToKeep(preferred: preferred)?.path else { return 0 }
        return copies.reduce(0) { $0 + ($1.path == keep || paths.contains($1.path) ? 0 : $1.bytes) }
    }
}
