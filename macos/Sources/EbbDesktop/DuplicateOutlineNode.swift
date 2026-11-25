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
    let children: [DuplicateOutlineNode]

    var rowIdentity: RowIdentity {
        switch content {
        case .group(_, let group): .group(group.id)
        case .copy(let group, let copy): .copy(group: group, path: copy.path)
        }
    }

    init(group: DuplicateGroup, index: Int) {
        content = .group(index: index, value: group)
        children = group.copies.map { DuplicateOutlineNode(copy: $0, groupID: group.id) }
    }

    private init(copy: DuplicateCopy, groupID: String) {
        content = .copy(groupID: groupID, value: copy)
        children = []
    }
}
