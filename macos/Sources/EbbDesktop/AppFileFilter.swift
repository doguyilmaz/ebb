import Foundation

/// Presentation only. The original inventory remains the selection authority.
struct AppFileFilter: Equatable {
    var query = ""
    var scope: AppFileScope = .all

    var isActive: Bool { scope != .all || !term.isEmpty }
    private var term: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    func visiblePaths(in inventory: AppFileInventory, selection: Set<String>) -> Set<String> {
        Set(inventory.roots.flatMap { root in
            (root.children.isEmpty ? [root] : root.children).filter { includes($0, category: root.children.isEmpty ? "" : root.title, selection: selection) }.compactMap(\.path)
        })
    }

    func hiddenSelectionCount(in inventory: AppFileInventory, selection: Set<String>) -> Int {
        guard isActive, !selection.isEmpty else { return 0 }
        return selection.intersection(inventory.removablePaths).subtracting(visiblePaths(in: inventory, selection: selection)).count
    }

    func visibleRoots(in inventory: AppFileInventory, selection: Set<String>) -> [AppFileNode] {
        guard isActive else { return inventory.roots }
        return inventory.roots.compactMap { root in
            guard !root.children.isEmpty else { return includes(root, category: "", selection: selection) ? root : nil }
            let children = root.children.filter { includes($0, category: root.title, selection: selection) }
            guard !children.isEmpty else { return nil }
            if children.count == root.children.count { return root }
            var total: UInt64? = 0
            for child in children {
                guard let previous = total, let bytes = child.bytes else { total = nil; break }
                let sum = previous.addingReportingOverflow(bytes)
                guard !sum.overflow else { total = nil; break }
                total = sum.partialValue
            }
            return AppFileNode(key: root.key, title: root.title,
                detail: "\(children.count) of \(root.children.count) locations", symbol: root.symbol, bytes: total,
                keptReason: children.allSatisfy { $0.removablePaths.isEmpty } ? "These locations are kept" : nil,
                children: children, evidence: root.evidence)
        }
    }

    private func includes(_ node: AppFileNode, category: String, selection: Set<String>) -> Bool {
        switch scope {
        case .all: break
        case .selected: guard let path = node.path, node.removablePaths.contains(path), selection.contains(path) else { return false }
        case .kept: guard node.removablePaths.isEmpty else { return false }
        }
        return term.isEmpty || [node.title, node.detail, node.path ?? "", category, node.evidence.serviceLabel ?? "", node.evidence.target ?? "", node.evidence.conflictingConfiguration ?? ""]
            .contains { $0.localizedCaseInsensitiveContains(term) }
    }
}
