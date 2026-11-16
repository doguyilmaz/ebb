import EbbCore
import Foundation

struct DuplicateResultFilter: Equatable {
    let query: String
    let category: DuplicateFileCategory
    let order: DuplicateMatchOrder

    var isActive: Bool { !query.isEmpty || category != .all }
    func groups(in result: DuplicateResult, keeping choices: [String: String]) -> [DuplicateGroup] {
        result.groups.enumerated().filter { _, group in
            category.includes(group) && (query.isEmpty || group.copies.contains { $0.path.localizedCaseInsensitiveContains(query) })
        }.map { (offset: $0.offset, element: $0.element, space: $0.element.extraBytes(keeping: choices[$0.element.id]), name: (($0.element.copies.first?.path ?? "") as NSString).lastPathComponent)
        }.sorted { a, b in
            switch order {
            case .space:
                let first = a.space, second = b.space
                if first != second { return first > second }
            case .name:
                let comparison = a.name.localizedStandardCompare(b.name)
                if comparison != .orderedSame { return comparison == .orderedAscending }
            case .copies:
                if a.element.copies.count != b.element.copies.count { return a.element.copies.count > b.element.copies.count }
            }
            return a.offset < b.offset
        }.map(\.element)
    }
}
