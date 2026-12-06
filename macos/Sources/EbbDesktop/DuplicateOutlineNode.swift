import EbbCore
import Foundation

final class DuplicateOutlineNode: NSObject {
    enum RowIdentity: Equatable {
        case group(String)
        case copy(group: String, path: String)
    }
    enum Content {
        case group(DuplicateGroup)
        case copy(groupID: String, value: DuplicateCopy)
    }

    let groupOffset: Int
    let content: Content
    private var children: [Int: DuplicateOutlineNode] = [:]

    func child(at index: Int) -> DuplicateOutlineNode {
        if let child = children[index] { return child }
        guard case let .group(group) = content else { preconditionFailure("Only matches have children") }
        let child = DuplicateOutlineNode(copy: group.copies[index], groupID: group.id, groupOffset: groupOffset)
        children[index] = child
        return child
    }

    var childCount: Int {
        guard case let .group(group) = content else { return 0 }
        return group.copies.count
    }

    var rowIdentity: RowIdentity {
        switch content {
        case .group(let group): .group(group.id)
        case .copy(let group, let copy): .copy(group: group, path: copy.path)
        }
    }

    init(group: DuplicateGroup, groupOffset: Int) {
        self.groupOffset = groupOffset
        content = .group(group)
    }

    init(copy: DuplicateCopy, groupID: String, groupOffset: Int) {
        self.groupOffset = groupOffset
        content = .copy(groupID: groupID, value: copy)
    }
}
