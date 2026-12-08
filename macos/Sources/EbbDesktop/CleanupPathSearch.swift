import EbbCore
import Foundation

struct CleanupPathSearchRequest: Equatable, Sendable {
    let readID: UUID
    let query: String
    let findings: [FindingView]

    static func query(in text: String) -> String? {
        let term = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return term.contains("/") ? term : nil
    }
}

actor CleanupPathSearch {
    func matches(_ request: CleanupPathSearchRequest) throws -> Set<String> {
        try Task.checkCancellation()
        var matches: Set<String> = []
        for finding in request.findings {
            try Task.checkCancellation()
            for (offset, target) in finding.targets.enumerated() {
                if offset.isMultiple(of: 256) { try Task.checkCancellation() }
                if target.path.localizedStandardContains(request.query) {
                    matches.insert(finding.id)
                    break
                }
            }
        }
        return matches
    }
}
