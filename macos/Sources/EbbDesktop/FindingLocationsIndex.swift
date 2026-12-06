import EbbCore
import Foundation

actor FindingLocationsIndex {
    private var source: [Target] = []
    private var sizeOrder: [Int]?
    private var nameOrder: [Int]?

    func prepare(_ request: FindingLocationsRequest) throws -> [Target] {
        try Task.checkCancellation()
        if source != request.targets {
            source = request.targets; sizeOrder = nil; nameOrder = nil
        }
        var order = request.byName ? nameOrder : sizeOrder
        if order == nil {
            let names: [String] = request.byName ? try source.enumerated().map { offset, target in
                if offset.isMultiple(of: 256) { try Task.checkCancellation() }
                return target.cleanupFilename
            } : []
            var comparisons = 0
            let sorted = try source.indices.sorted { first, second in
                comparisons += 1
                if comparisons.isMultiple(of: 256) { try Task.checkCancellation() }
                if !request.byName, source[first].bytes != source[second].bytes { return source[first].bytes > source[second].bytes }
                if request.byName, names[first] != names[second] {
                    let order = names[first].localizedStandardCompare(names[second])
                    if order != .orderedSame { return order == .orderedAscending }
                }
                return source[first].path.localizedStandardCompare(source[second].path) == .orderedAscending
            }
            try Task.checkCancellation()
            if request.byName { nameOrder = sorted } else { sizeOrder = sorted }
            order = sorted
        }
        let term = request.query.trimmingCharacters(in: .whitespacesAndNewlines)
        var result: [Target] = []
        if request.scope == .all && term.isEmpty { result.reserveCapacity(source.count) }
        for (offset, index) in (order ?? []).enumerated() {
            if offset.isMultiple(of: 256) { try Task.checkCancellation() }
            let target = source[index]
            if request.scope.includes(target) && (term.isEmpty || target.path.localizedStandardContains(term)) {
                result.append(target)
            }
        }
        return result
    }
}
