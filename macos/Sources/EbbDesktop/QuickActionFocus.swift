import SwiftUI

enum QuickActionFocus: Hashable {
    case group(QuickActionGroup)
    case task(WorkspaceQuickAction)
    case related(String)

    @MainActor
    func moving(_ direction: MoveCommandDirection, in group: QuickActionGroup) -> Self? {
        if case .group(let focusedGroup) = self {
            let groups = QuickActionGroup.allCases
            switch direction {
            case .right: return group.actions.first.map(Self.task)
            case .up, .down:
                guard let index = groups.firstIndex(of: focusedGroup) else { return nil }
                let next = index + (direction == .up ? -1 : 1)
                return groups.indices.contains(next) ? .group(groups[next]) : nil
            default: return nil
            }
        }
        if direction == .left { return .group(group) }
        guard direction == .up || direction == .down else { return nil }
        let rows = group.actions.map(Self.task) + group.relatedCommands.map { Self.related($0.id) }
        guard let index = rows.firstIndex(of: self) else { return nil }
        let next = index + (direction == .up ? -1 : 1)
        return rows.indices.contains(next) ? rows[next] : nil
    }
}
