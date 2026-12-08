import EbbCore
import Foundation

/// AppKit needs the display order and random access to each original file.
struct FileTableRows: RandomAccessCollection, Sendable {
    struct Sort: Equatable, Sendable {
        let column: String
        let ascending: Bool
        let locale: Locale?

        init(column: String, ascending: Bool) {
            self.column = column
            self.ascending = ascending
            locale = column == "name" ? .current : nil
        }

        func precedes(_ first: FileItem, _ second: FileItem) -> Bool {
            if column != "name", column != "modified", (first.recordedIssue == nil) != (second.recordedIssue == nil) { return first.recordedIssue == nil }
            if column != "name", column != "modified", first.onlineOnly != second.onlineOnly { return !first.onlineOnly }
            let result: ComparisonResult
            switch column {
            case "name": result = first.name.localizedStandardCompare(second.name)
            case "files": result = first.files.compare(to: second.files)
            case "modified": result = first.modified.compare(to: second.modified)
            default: result = first.alloc.compare(to: second.alloc)
            }
            if result == .orderedSame { return first.path < second.path }
            return ascending ? result == .orderedAscending : result == .orderedDescending
        }
    }

    struct NameMatches {
        let inventory: [FileItem]
        let items: [FileItem]
        fileprivate let indices: [Int]

        init(inventory: [FileItem], filter: String) {
            self.inventory = inventory
            indices = inventory.indices.filter { inventory[$0].name.localizedCaseInsensitiveContains(filter) }
            items = indices.count == inventory.count ? inventory : indices.map { inventory[$0] }
        }
    }

    private(set) var source: [FileItem]
    let sort: Sort
    let protectedPaths: FilePathSet
    let listedBytes: Double
    private let order: [Int]

    init(_ source: [FileItem] = [], sort: Sort = .init(column: "size", ascending: false)) {
        self.init(source: source, sort: sort, order: source.indices.sorted { sort.precedes(source[$0], source[$1]) })
    }

    private init(source: [FileItem], sort: Sort, order: [Int]) {
        self.source = source
        self.sort = sort
        self.order = order
        var protectedPaths = FilePathSet()
        var listedBytes = 0.0
        for item in source {
            if item.cleanupProtection != nil { protectedPaths.insert(item.path) }
            if !item.usesRecordedDetails { listedBytes += Double(item.alloc) }
        }
        self.protectedPaths = protectedPaths
        self.listedBytes = listedBytes
    }

    var startIndex: Int { order.startIndex }
    var endIndex: Int { order.endIndex }
    subscript(position: Int) -> FileItem { source[order[position]] }

    func hasSource(_ items: [FileItem]) -> Bool {
        guard source.count == items.count else { return false }
        if source.sharesFileStorage(with: items) { return true }
        // An equivalent fresh response can keep its cells, provided the filesystem spelling also matches.
        return zip(source, items).allSatisfy { original, incoming in
            original == incoming && original.path.utf8.elementsEqual(incoming.path.utf8)
                && original.name.utf8.elementsEqual(incoming.name.utf8)
        }
    }

    func matches(_ items: [FileItem], sort: Sort) -> Bool { self.sort == sort && hasSource(items) }

    func reusingOrder(for items: [FileItem]) -> Self? {
        guard hasSource(items) else { return nil }
        var rebound = self
        rebound.source = items
        return rebound
    }

    func restricted(to matches: NameMatches) -> Self? {
        guard hasSource(matches.inventory) else { return nil }
        if matches.items.count == source.count { return self }
        if matches.items.isEmpty { return Self(source: [], sort: sort, order: []) }
        // Translate the full display order into offsets in the filtered source.
        // Use positions so equal-looking paths never exchange metadata.
        var offsets = Array(repeating: -1, count: source.count)
        for (offset, original) in matches.indices.enumerated() { offsets[original] = offset }
        let filteredOrder = order.compactMap { original -> Int? in
            let offset = offsets[original]
            return offset >= 0 ? offset : nil
        }
        return Self(source: matches.items, sort: sort, order: filteredOrder)
    }

    // A nonisolated async function runs the Finder comparisons off the UI actor.
    static func prepare(_ items: [FileItem], sort: Sort) async throws -> Self {
        try Task.checkCancellation()
        var comparisons = 0
        let order = try items.indices.sorted { first, second in
            comparisons += 1
            if comparisons.isMultiple(of: 256) { try Task.checkCancellation() }
            return sort.precedes(items[first], items[second])
        }
        return Self(source: items, sort: sort, order: order)
    }
}

extension Array where Element == FileItem {
    func sharesFileStorage(with other: Self) -> Bool {
        count == other.count && withUnsafeBufferPointer { original in
            other.withUnsafeBufferPointer { incoming in original.baseAddress == incoming.baseAddress }
        }
    }
}

private extension Comparable {
    func compare(to other: Self) -> ComparisonResult {
        self == other ? .orderedSame : self < other ? .orderedAscending : .orderedDescending
    }
}
