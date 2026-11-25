import EbbCore

enum FindingLocationsScope: String, Sendable {
    case all, protected

    func includes(_ target: Target) -> Bool {
        self == .all || target.cleanupProtection != nil
    }
}
