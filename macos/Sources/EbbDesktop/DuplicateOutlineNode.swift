import EbbCore
import Foundation

final class DuplicateOutlineNode: NSObject {
    enum RowIdentity: Equatable {
        case group(String)
        case copy(group: String, path: String)
    }
    enum Content {
        case group(index: Int, value: DuplicateGroup)
        case copy(groupID: String, value: DuplicateCopy)
    }

    let content: Content
    lazy var children: [DuplicateOutlineNode] = {
        guard case let .group(_, group) = content else { return [] }
        let groupID = group.id
        return group.copies.map { DuplicateOutlineNode(copy: $0, groupID: groupID) }
    }()

    var childCount: Int {
        guard case let .group(_, group) = content else { return 0 }
        return group.copies.count
    }

    var rowIdentity: RowIdentity {
        switch content {
        case .group(_, let group): .group(group.id)
        case .copy(let group, let copy): .copy(group: group, path: copy.path)
        }
    }

    init(group: DuplicateGroup, index: Int) {
        content = .group(index: index, value: group)
    }

    private init(copy: DuplicateCopy, groupID: String) {
        content = .copy(groupID: groupID, value: copy)
    }
}
