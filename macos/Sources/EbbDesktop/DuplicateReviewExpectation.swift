import EbbCore
import Foundation

/// The paths and effects the person just reviewed, independently of the helper's reply.
struct DuplicateReviewExpectation {
    private let keeperByTarget: [Data: Data]
    private let retained: Set<Data>

    init?(result: DuplicateResult, selection: DuplicateSelection, groups: Set<String>) {
        let keepers = selection.copyGroups?.map(\.keepPath) ?? selection.keepPaths
        var remaining = Set(keepers.map(Self.pathBytes))
        guard remaining.count == keepers.count else { return nil }

        var explicitTargets: [Data: Set<Data>] = [:]
        for group in selection.copyGroups ?? [] {
            let paths = Set(group.targetPaths.map(Self.pathBytes))
            let keeper = Self.pathBytes(group.keepPath)
            guard !paths.isEmpty, paths.count == group.targetPaths.count, !paths.contains(keeper) else { return nil }
            explicitTargets[keeper] = paths
        }

        var proposed: [Data: Data] = [:]
        var staying: Set<Data> = []
        var matchedIDs: Set<String> = []
        for group in result.groups where groups.contains(group.id) {
            // The selection controls key choices by Swift String. Refuse a review
            // if those controls could refer to more than one on-disk identity.
            guard matchedIDs.insert(group.id).inserted,
                  Set(group.copies.lazy.map(\.path)).count == group.copies.count else { return nil }
            let copies = group.copies.map { Self.pathBytes($0.path) }
            guard let keeper = copies.first(where: remaining.contains) else { continue }
            remaining.remove(keeper)
            let paths = Set(copies)
            let targets = explicitTargets[keeper] ?? paths.subtracting([keeper])
            guard !targets.isEmpty, targets.isSubset(of: paths) else { return nil }
            for path in targets {
                guard proposed.updateValue(keeper, forKey: path) == nil else { return nil }
            }
            for path in paths.subtracting(targets) {
                guard staying.insert(path).inserted else { return nil }
            }
        }
        guard remaining.isEmpty, !proposed.isEmpty, staying.isDisjoint(with: proposed.keys) else { return nil }
        keeperByTarget = proposed
        retained = staying
    }

    func matches(_ plan: Plan, allowsMissingRetainedPaths: Bool) -> Bool {
        guard plan.source == "ui", !plan.approved, plan.items.count == keeperByTarget.count,
              plan.needsApproval || plan.items.allSatisfy({ $0.blocked?.isEmpty == false }) else { return false }
        var seen: Set<Data> = []
        for item in plan.items {
            let target = Self.pathBytes(item.path)
            guard item.action.kind == "trash", !item.action.unload, item.action.quit.isEmpty,
                  let keeper = keeperByTarget[target], seen.insert(target).inserted else { return false }
            if let reported = item.duplicateKeeperPath, Self.pathBytes(reported) != keeper { return false }
        }
        if plan.duplicateKeepPaths.isEmpty && allowsMissingRetainedPaths {
            return plan.items.allSatisfy { $0.duplicateKeeperPath == nil }
        }
        return plan.duplicateKeepPaths.count == retained.count &&
            Set(plan.duplicateKeepPaths.map(Self.pathBytes)) == retained
    }

    private static func pathBytes(_ path: String) -> Data { Data(path.utf8) }
}
