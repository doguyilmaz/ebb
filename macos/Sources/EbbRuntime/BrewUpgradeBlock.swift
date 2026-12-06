public enum BrewUpgradeBlock: Equatable, Sendable {
    case noReportedUpdate
    case pinned
    case disabled
    case headInstallation
    case missingVersion
    case unversioned
    case unverifiedState
    case unknownCaskLocations
    case missingChecksum
}
