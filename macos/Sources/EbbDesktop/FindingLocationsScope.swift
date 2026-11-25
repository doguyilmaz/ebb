import EbbCore

enum FindingLocationsScope: String, Sendable {
    case all, forReview, protected

    var title: String {
        switch self {
        case .all: "All"
        case .forReview: "For review"
        case .protected: "Protected"
        }
    }

    func locationCount(_ count: Int, filtered: Bool = false) -> String {
        let unit = count == 1 ? "location" : "locations"
        switch self {
        case .all: return "\(count.formatted()) \(filtered ? "" : "recorded ")\(unit)"
        case .forReview: return "\(count.formatted()) \(unit) for review"
        case .protected: return "\(count.formatted()) protected \(unit)"
        }
    }

    func includes(_ target: Target) -> Bool {
        switch self {
        case .all: true
        case .forReview: target.cleanupProtection == nil
        case .protected: target.cleanupProtection != nil
        }
    }
}
