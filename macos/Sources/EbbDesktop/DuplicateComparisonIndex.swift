import EbbCore

/// Reused while comparing copies of one immutable match.
@MainActor
final class DuplicateComparisonIndex {
    let group: DuplicateGroup
    private let offsets: [String: Int]?
    private(set) lazy var hasIndistinguishablePaths = offsets.map { $0.count != group.copies.count } ?? group.hasIndistinguishablePaths
    private var estimate: (keeper: String?, left: Set<String>, bytes: UInt64)?
    private lazy var folders = DistinctFileFolders(group.copies.lazy.map(\.path))

    init(_ group: DuplicateGroup) {
        self.group = group
        // Ordinary two- or three-copy matches need no hash table.
        offsets = group.copies.count > 64
            ? Dictionary(group.copies.enumerated().lazy.map { ($0.element.path, $0.offset) }, uniquingKeysWith: { first, _ in first })
            : nil
    }

    func offset(of path: String) -> Int? {
        if let offsets { return offsets[path] }
        return group.copies.firstIndex { $0.path == path }
    }

    func keeperOffset(preferred: String?) -> Int? {
        preferred.flatMap(offset(of:)) ?? group.copies.indices.first
    }

    func folderCaption(for path: String) -> DistinctFileFolders.Caption? {
        folders?.caption(for: path)
    }

    func recoverableBytes(keeping keeper: String?, leaving left: Set<String>) -> UInt64 {
        if let estimate, estimate.keeper == keeper, estimate.left == left { return estimate.bytes }
        let bytes = group.extraBytes(keeping: keeper, leaving: left)
        estimate = (keeper, left, bytes)
        return bytes
    }
}
