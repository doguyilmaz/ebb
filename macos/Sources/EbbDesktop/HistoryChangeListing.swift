import EbbCore
import Foundation

enum HistoryChangeListing {
    static func rows(in diff: DiffResponse, query: String = "", filter: HistoryChangeFilter = .all) -> [Change] {
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return diff.changes.filter { change in
            change.path != diff.to.root && change.delta != 0 &&
            (filter == .all || (filter == .grew ? change.delta > 0 : change.delta < 0)) &&
            (query.isEmpty || change.path.localizedCaseInsensitiveContains(query))
        }
    }
}
