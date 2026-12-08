import EbbCore
import Foundation

extension PlanRequest {
    func matchesSelectedApplicationFiles(in plan: Plan) -> Bool {
        guard let appPaths else { return true }
        let selected = Set(appPaths.map { Data($0.utf8) })
        let topLevel = selected.filter { !Self.hasSelectedParent($0, in: selected) }
        guard let app, !selected.isEmpty, !plan.approved, plan.source == (source ?? "ui"),
              plan.items.count == topLevel.count,
              Self.isAddressableReviewID(plan.id) else { return false }
        let missing = source == "native-left-behind"
        if let scope = plan.appReview {
            guard app.utf8.elementsEqual(scope.path.utf8), scope.applicationMissing == missing else { return false }
        }

        var remaining = topLevel
        var moving: Set<Data> = []
        for item in plan.items {
            let path = Data(item.path.utf8)
            guard remaining.remove(path) != nil, item.command.isEmpty, item.action.argv.isEmpty,
                  item.action.quit.isEmpty, item.action.fallback == nil, item.action.requires == nil else { return false }
            switch item.action.kind {
            case "manual":
                guard !item.action.unload else { return false }
            case "trash":
                if item.action.unload {
                    guard appInspection != nil, !missing, item.appContext?.role == "data",
                          URL(fileURLWithPath: item.path).deletingLastPathComponent().lastPathComponent == "LaunchAgents" else { return false }
                }
                if item.blocked?.isEmpty != false { moving.insert(path) }
            default:
                return false
            }
        }
        guard moving.isEmpty || plan.needsApproval else { return false }
        guard let scope = plan.appReview, !moving.isEmpty else { return true }
        return scope.outside.allSatisfy { location in
            let path = Data(location.path.utf8)
            return !moving.contains(path) && !Self.hasSelectedParent(path, in: moving)
        }
    }

    private static func hasSelectedParent(_ path: Data, in selected: Set<Data>) -> Bool {
        // A selected directory travels as one item. Compare complete UTF-8 path
        // components, matching the helper's byte-wise outermost reduction.
        for boundary in path.indices.dropFirst() where path[boundary] == 47 {
            if selected.contains(path.prefix(upTo: boundary)) { return true }
        }
        return false
    }

    static func isAddressableReviewID(_ id: String) -> Bool {
        !id.isEmpty && id.utf8.allSatisfy { byte in
            (48...57).contains(byte) || (65...90).contains(byte) || (97...122).contains(byte) || byte == 45 || byte == 95
        }
    }
}
