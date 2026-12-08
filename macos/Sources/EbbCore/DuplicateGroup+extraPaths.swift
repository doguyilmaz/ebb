import Foundation

public extension DuplicateGroup {
    func extraPaths(keeping preferred: String? = nil) -> [String] {
        guard let keep = copyToKeep(preferred: preferred)?.path else { return [] }
        return copies.filter { $0.path != keep }.map(\.path)
    }
}
