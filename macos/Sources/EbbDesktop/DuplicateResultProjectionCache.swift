import Combine
import EbbCore

/// One page-owned projection. Selecting a row must not repeat filtering/sorting.
@MainActor final class DuplicateResultProjectionCache: ObservableObject {
    private var result: DuplicateResult?
    private var filter: DuplicateResultFilter?
    private var keeping: [String: String] = [:]
    private var projection: [DuplicateGroup] = []
    private(set) var buildCount = 0

    func groups(in result: DuplicateResult, filter: DuplicateResultFilter, keeping: [String: String]) -> [DuplicateGroup] {
        if self.result == result, self.filter == filter, self.keeping == keeping { return projection }
        let projected = filter.groups(in: result, keeping: keeping)
        self.result = result; self.filter = filter; self.keeping = keeping; projection = projected
        buildCount += 1
        return projected
    }
    func clear() {
        result = nil; filter = nil; keeping.removeAll(); projection.removeAll()
    }
}
