import EbbCore

struct DuplicateProjectionRequest: Equatable, Sendable {
    let result: DuplicateResult
    let filter: DuplicateResultFilter?

    var usesBackgroundFiltering: Bool {
        if result.groups.count > 128 { return true }
        // A single match can contain more paths than many small matches.
        var remaining = 512
        for group in result.groups {
            guard group.copies.count <= remaining else { return true }
            remaining -= group.copies.count
        }
        return false
    }
}

struct PreparedDuplicateProjection: Sendable {
    let matches: [DuplicateResultMatch]
    let projection: DuplicateResultProjection

    init(_ request: DuplicateProjectionRequest, keeping: [String: String], checkCancellation: () throws -> Void) rethrows {
        let result = request.result
        if let filter = request.filter {
            matches = try filter.matches(in: result, keeping: keeping, checkCancellation: checkCancellation)
        } else {
            matches = try result.groups.enumerated().map { offset, group in
                if offset.isMultiple(of: 128) { try checkCancellation() }
                return .init(offset: offset, group: group, matchingPath: nil, extraBytes: group.extraBytes(keeping: keeping[group.id]))
            }
        }
        try checkCancellation()
        let groups = matches.map(\.group)
        let hasExtras = groups.contains { group in
            guard let first = group.copies.first else { return false }
            return group.copies.dropFirst().contains { $0.path != first.path }
        }
        let matchingPaths = matches.reduce(into: [String: String]()) { paths, match in
            if let path = match.matchingPath { paths[match.group.id] = path }
        }
        projection = .init(groups: groups, matchingPaths: matchingPaths,
            extraBytes: matches.reduce(0) { $0 + $1.extraBytes }, hasExtras: hasExtras)
    }
}

// A page owns one worker so successive keystrokes cannot run concurrent sorts.
actor DuplicateProjectionWorker {
    func prepare(_ request: DuplicateProjectionRequest, keeping: [String: String]) throws -> PreparedDuplicateProjection {
        try Task.checkCancellation()
        return try PreparedDuplicateProjection(request, keeping: keeping) { try Task.checkCancellation() }
    }
}
