struct ProtectionDraftRow: Identifiable {
    enum State: Equatable {
        case saved, pendingAddition, pendingRemoval
    }

    struct ID: Hashable {
        let pattern: String
        let occurrence: Int
    }

    let id: ID
    let state: State
    var pattern: String { id.pattern }

    static func rows(saved: [String], draft: [String]) -> [Self] {
        let savedPatterns = Set(saved), draftPatterns = Set(draft)
        var occurrences: [String: Int] = [:]
        var additions: [Self] = []
        var unchanged: [Self] = []
        for pattern in draft {
            let id = ID(pattern: pattern, occurrence: occurrences[pattern, default: 0])
            occurrences[pattern, default: 0] += 1
            if savedPatterns.contains(pattern) {
                unchanged.append(Self(id: id, state: .saved))
            } else {
                additions.append(Self(id: id, state: .pendingAddition))
            }
        }

        var removed: Set<String> = []
        let removals = saved.compactMap { pattern -> Self? in
            guard !draftPatterns.contains(pattern), removed.insert(pattern).inserted else { return nil }
            return Self(id: ID(pattern: pattern, occurrence: 0), state: .pendingRemoval)
        }
        return Array(additions.reversed()) + removals + unchanged
    }
}
