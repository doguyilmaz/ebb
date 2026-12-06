import EbbCore
import Foundation

struct RemovedAppEntry: Identifiable, Equatable {
    let candidate: ApplicationPresenceCandidate
    let detected: Date
    let expires: Date
    var id: String { candidate.id }
    var application: ApplicationMetadata { candidate.application }
    var canCheck: Bool { candidate.state == "missing" && expires > Date() }

    init?(_ candidate: ApplicationPresenceCandidate) {
        guard candidate.id.count == 32, candidate.id.allSatisfy({ "0123456789abcdef".contains($0) }),
              ["missing", "unavailable"].contains(candidate.state),
              let detected = candidate.detectedDate, let expires = candidate.expiryDate,
              candidate.application.path.hasPrefix("/"), candidate.application.path.utf8.count <= 4096,
              !candidate.application.path.utf8.contains(0) else { return nil }
        self.candidate = candidate; self.detected = detected; self.expires = expires
    }
}
