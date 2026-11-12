import Foundation

public extension DuplicateGroup {
    func extraPaths(keeping preferred: String? = nil) -> [String] {
        guard let keep = copies.first(where: { $0.path == preferred })?.path ?? copies.first?.path else { return [] }
        return copies.filter { $0.path != keep }.map(\.path)
    }
}
