import Foundation

/// Presentation only. The original inventory remains the selection authority.
struct AppFileFilter: Equatable {
    var query = ""
    var scope: AppFileScope = .all

    var isActive: Bool { scope != .all || !term.isEmpty }
    var term: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    struct Result {
        let roots: [AppFileNode]
        let removablePaths: Set<String>
    }

    @MainActor
    func hiddenSelectionCount(in inventory: AppFileInventory, selection: Set<String>) -> Int {
        guard isActive, !selection.isEmpty else { return 0 }
        let visible = inventory.files(matching: self, selection: selection).removablePaths
        return selection.reduce(into: 0) { count, path in
            if inventory.removablePaths.contains(path) && !visible.contains(path) { count += 1 }
        }
    }

    func filteredRoots(in inventory: AppFileInventory, selection: Set<String>) -> [AppFileNode] {
        let search = term
        return inventory.roots.compactMap { root in
            guard !root.children.isEmpty else { return includes(root, term: search, selection: selection) ? root : nil }
            let categoryMatches = !search.isEmpty && root.title.localizedCaseInsensitiveContains(search)
            let children = root.children.filter { includes($0, term: categoryMatches ? "" : search, selection: selection) }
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

    private func includes(_ node: AppFileNode, term: String, selection: Set<String>) -> Bool {
        switch scope {
        case .all: break
        case .selected: guard let path = node.path, node.removablePaths.contains(path), selection.contains(path) else { return false }
        case .kept: guard node.removablePaths.isEmpty else { return false }
        }
        return term.isEmpty || node.title.localizedCaseInsensitiveContains(term) || node.detail.localizedCaseInsensitiveContains(term)
            || node.path?.localizedCaseInsensitiveContains(term) == true
            || node.evidence.serviceLabel?.localizedCaseInsensitiveContains(term) == true
            || node.evidence.target?.localizedCaseInsensitiveContains(term) == true
            || node.evidence.conflictingConfiguration?.localizedCaseInsensitiveContains(term) == true
    }
}
