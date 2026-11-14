import EbbCore
import Foundation

final class DuplicateOutlineNode: NSObject {
    enum Content {
        case group(index: Int, value: DuplicateGroup)
        case copy(groupID: String, value: DuplicateCopy)
    }

    let content: Content
    let children: [DuplicateOutlineNode]

    init(group: DuplicateGroup, index: Int) {
        content = .group(index: index, value: group)
        children = group.copies.map { DuplicateOutlineNode(copy: $0, groupID: group.id) }
    }

    private init(copy: DuplicateCopy, groupID: String) {
        content = .copy(groupID: groupID, value: copy)
        children = []
    }
}
