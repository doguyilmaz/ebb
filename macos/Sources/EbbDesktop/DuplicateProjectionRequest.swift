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
                return .init(offset: offset, group: group, filterHit: nil, extraBytes: group.extraBytes(keeping: keeping[group.id]))
            }
        }
        try checkCancellation()
        var groups: [DuplicateGroup] = []
        groups.reserveCapacity(matches.count)
        var positions: [String: Int]? = Dictionary(minimumCapacity: matches.count)
        var filterHits: [String: DuplicateFilterHit] = [:]
        var locationChecks = Set<String>()
        var extraCopyCount = 0
        var extraBytes: UInt64 = 0
        for (index, match) in matches.enumerated() {
            if index.isMultiple(of: 128) { try checkCancellation() }
            let id = match.group.id
            // Earlier results can contain a repeated ID. Preserve every row
            // and use the full membership check for those results.
            if positions?.updateValue(index, forKey: id) != nil { positions = nil }
            if let hit = match.filterHit { filterHits[id] = hit }
            if match.group.hasIndistinguishablePaths { locationChecks.insert(id) }
            groups.append(match.group)
            extraCopyCount += DuplicateReviewScope.extraCopies(in: match.group)
            extraBytes += match.extraBytes
        }
        projection = .init(groups: groups, filterHits: filterHits,
            extraBytes: extraBytes, extraCopyCount: extraCopyCount, locationCheckGroupIDs: locationChecks, positionsByGroup: positions)
    }
}

// A page owns one worker so successive keystrokes cannot run concurrent sorts.
actor DuplicateProjectionWorker {
    func prepare(_ request: DuplicateProjectionRequest, keeping: [String: String]) throws -> PreparedDuplicateProjection {
        try Task.checkCancellation()
        return try PreparedDuplicateProjection(request, keeping: keeping) { try Task.checkCancellation() }
    }
}
