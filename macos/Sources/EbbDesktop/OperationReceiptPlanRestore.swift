import EbbCore
import Foundation

struct OperationPlanRestore: Equatable {
    enum Exclusion: CaseIterable {
        case restored, permanent, incomplete, unverified, sharedLocation, notTrash

        var title: String {
            switch self {
            case .restored: "Already put back"
            case .permanent: "Permanently removed"
            case .incomplete: "Cleanup didn’t finish"
            case .unverified: "Can’t be verified"
            case .sharedLocation: "Same original location"
            case .notTrash: "Not moved to the Trash"
            }
        }

        var detail: String {
            switch self {
            case .restored: "These items are already back at their original location."
            case .permanent: "These items were deleted, not moved to the Trash, so they can’t be put back."
            case .incomplete: "The cleanup skipped or couldn’t finish these items."
            case .unverified: "Their records can’t confirm the Trash item. Check the Trash in Finder."
            case .sharedLocation: "More than one record points to the same location. Put them back one at a time."
            case .notTrash: "These records describe actions that can’t be undone from here."
            }
        }
    }

    struct Excluded: Equatable {
        let receipt: OperationReceipt
        let reason: Exclusion
    }

    struct ExclusionGroup: Identifiable {
        let reason: Exclusion
        let receipts: [OperationReceipt]
        var id: Exclusion { reason }
    }

    let planID: String
    let eligible: [OperationReceipt]
    let excluded: [Excluded]
    let historyLimited: Bool

    init(planID: String, receipts: [OperationReceipt], historyLimited: Bool) {
        self.planID = planID
        self.historyLimited = historyLimited
        let validPlan = !planID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let recorded = receipts.filter { validPlan && $0.operation.planId == planID }
        let reversed = Set(recorded.lazy.filter { $0.operation.action == "undo" && $0.id.hasPrefix("undo-") }.map { String($0.id.dropFirst(5)) })
        var seen = Set<String>(), ambiguous = Set<String>()
        for receipt in receipts where !seen.insert(receipt.id).inserted { ambiguous.insert(receipt.id) }
        seen.removeAll(keepingCapacity: true)
        let items = recorded.filter { $0.operation.action != "undo" && seen.insert($0.id).inserted }
        var candidates: [OperationReceipt] = []
        var excluded: [Excluded] = []
        for receipt in items {
            if ambiguous.contains(receipt.id) {
                excluded.append(.init(receipt: receipt, reason: .unverified))
            } else if let reason = Self.exclusion(for: receipt, reversed: reversed) {
                excluded.append(.init(receipt: receipt, reason: reason))
            } else {
                candidates.append(receipt)
            }
        }
        let locations = Dictionary(grouping: candidates, by: { Self.locationKey($0.operation.path) })
        let sources = Dictionary(grouping: candidates, by: { Self.locationKey($0.operation.trashUrl ?? "") })
        var eligible: [(order: Int, receipt: OperationReceipt)] = []
        for (order, receipt) in candidates.enumerated() {
            if sources[Self.locationKey(receipt.operation.trashUrl ?? "")]?.count != 1 {
                excluded.append(.init(receipt: receipt, reason: .unverified))
            } else if locations[Self.locationKey(receipt.operation.path)]?.count != 1 {
                excluded.append(.init(receipt: receipt, reason: .sharedLocation))
            } else {
                eligible.append((order, receipt))
            }
        }
        self.eligible = eligible.sorted {
            let lhs = Self.depth($0.receipt.operation.path), rhs = Self.depth($1.receipt.operation.path)
            return lhs == rhs ? $0.order < $1.order : lhs < rhs
        }.map(\.receipt)
        self.excluded = excluded
    }

    var total: Int { eligible.count + excluded.count }
    var initialSelection: Set<String> {
        Set(eligible.lazy.filter { $0.operation.appContext?.serviceLabel == nil }.map(\.id))
    }

    func selectedReceipts(_ ids: Set<String>) -> [OperationReceipt] {
        let selected = eligible.filter { ids.contains($0.id) }
        return selected.count == ids.count ? selected : []
    }

    var exclusions: [ExclusionGroup] {
        Exclusion.allCases.compactMap { reason in
            let receipts = excluded.filter { $0.reason == reason }.map(\.receipt)
            return receipts.isEmpty ? nil : ExclusionGroup(reason: reason, receipts: receipts)
        }
    }

    private static func exclusion(for receipt: OperationReceipt, reversed: Set<String>) -> Exclusion? {
        if receipt.restored { return .restored }
        if receipt.operation.result != "done" { return .incomplete }
        switch receipt.operation.action {
        case "delete", "empty-trash": return .permanent
        case "trash":
            guard receipt.canRestore, !receipt.needsAttention, !reversed.contains(receipt.id),
                  !receipt.id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  let source = receipt.trashLocation, validPath(source), validPath(receipt.operation.path)
            else { return .unverified }
            return nil
        default: return .notTrash
        }
    }

    private static func validPath(_ path: String) -> Bool {
        path.hasPrefix("/") && path.count > 1 && !path.utf8.contains(0) &&
            !path.dropFirst().split(separator: "/", omittingEmptySubsequences: false).contains { $0.isEmpty || $0 == "." || $0 == ".." }
    }

    private static func locationKey(_ path: String) -> String { path.precomposedStringWithCanonicalMapping.lowercased() }
    private static func depth(_ path: String) -> Int { path.split(separator: "/", omittingEmptySubsequences: true).count }
}

struct OperationPlanRestoreRun: Equatable {
    enum ItemResult: Equatable {
        case pending
        case restored
        case restoredWithAttention(String)
        case failed(String)

        var putBack: Bool {
            switch self {
            case .restored, .restoredWithAttention: true
            case .pending, .failed: false
            }
        }
    }

    let planID: String
    let items: [OperationReceipt]
    private(set) var results: [String: ItemResult] = [:]
    private(set) var finished = false
    var stopRequested = false
    private(set) var stopReason: String?

    init(planID: String, items: [OperationReceipt]) {
        self.planID = planID
        self.items = items
    }

    func result(for receipt: OperationReceipt) -> ItemResult { results[receipt.id] ?? .pending }
    var attempted: Int { results.count }
    private(set) var restoredCount = 0
    var failedCount: Int { attempted - restoredCount }
    var untriedCount: Int { items.count - attempted }

    mutating func record(_ operation: EbbCore.Operation, _ result: ItemResult) -> Bool {
        guard !finished, result != .pending, items.indices.contains(attempted),
              items[attempted].operation == operation else { return false }
        results[operation.id] = result
        if result.putBack { restoredCount += 1 }
        return true
    }

    mutating func finish(stopReason: String?) {
        guard !finished else { return }
        finished = true
        self.stopReason = untriedCount > 0 ? stopReason : nil
    }
}
