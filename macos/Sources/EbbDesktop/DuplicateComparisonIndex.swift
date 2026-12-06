import EbbCore

/// Reused while comparing copies of one immutable match.
@MainActor
final class DuplicateComparisonIndex {
    static let linearLookupLimit = 64
    let group: DuplicateGroup
    private let offsets: [String: Int]?
    private(set) lazy var hasIndistinguishablePaths = offsets.map { $0.count != group.copies.count } ?? group.hasIndistinguishablePaths
    private lazy var totalCopyBytes: UInt64? = {
        var total: UInt64 = 0
        for copy in group.copies {
            let (next, overflow) = total.addingReportingOverflow(copy.bytes)
            guard !overflow else { return nil }
            total = next
        }
        return total
    }()
    private var estimate: (keeper: String?, left: Set<String>, bytes: UInt64)?
    private lazy var folders = DistinctFileFolders(group.copies.lazy.map(\.path))

    init(_ group: DuplicateGroup) {
        self.group = group
        // Ordinary two- or three-copy matches need no hash table.
        offsets = group.copies.count > Self.linearLookupLimit
            ? Dictionary(group.copies.enumerated().lazy.map { ($0.element.path, $0.offset) }, uniquingKeysWith: { first, _ in first })
            : nil
    }

    func offset(of path: String) -> Int? {
        if let offsets { return offsets[path] }
        return group.copies.firstIndex { $0.path == path }
    }

    func recordedOffset(of path: String) -> Int? {
        guard let offset = offset(of: path), FilePathKey.matches(group.copies[offset].path, path) else { return nil }
        return offset
    }

    func keeperOffset(preferred: String?) -> Int? {
        preferred.flatMap(offset(of:)) ?? group.copies.indices.first
    }

    func folderCaption(for path: String) -> DistinctFileFolders.Caption? {
        folders?.caption(for: path)
    }

    func recoverableBytes(keeping keeper: String?, leaving left: Set<String>) -> UInt64 {
        if let estimate, estimate.keeper == keeper, estimate.left == left { return estimate.bytes }
        let bytes: UInt64
        if let offsets, offsets.count == group.copies.count, let totalCopyBytes, let kept = keeperOffset(preferred: keeper) {
            var remaining = totalCopyBytes - group.copies[kept].bytes
            for path in left {
                if let offset = offsets[path], offset != kept { remaining -= group.copies[offset].bytes }
            }
            bytes = remaining
        } else {
            bytes = group.extraBytes(keeping: keeper, leaving: left)
        }
        estimate = (keeper, left, bytes)
        return bytes
    }
}
