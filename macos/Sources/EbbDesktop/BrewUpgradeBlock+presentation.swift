import EbbRuntime

extension BrewPackage {
    var reportedUpgradeBlock: BrewUpgradeBlock? { reportsUpdate ? upgradeBlock : nil }
}

extension BrewUpgradeBlock {
    var title: String {
        switch self {
        case .noReportedUpdate: "No update reported"
        case .pinned: "Pinned"
        case .disabled: "Disabled"
        case .headInstallation: "HEAD installation"
        case .missingVersion: "Update version missing"
        case .unversioned: "Unversioned"
        case .unverifiedState: "Package state unavailable"
        case .unknownCaskLocations: "Application locations unverified"
        case .missingChecksum: "Checksum missing"
        }
    }

    var guidance: String {
        switch self {
        case .noReportedUpdate: "Read inventory for the latest installed versions."
        case .pinned: "Pinned. Choose Allow Homebrew updates in Manage."
        case .disabled: "Homebrew reports this package as disabled."
        case .headInstallation: "Use Homebrew to update this HEAD installation."
        case .missingVersion: "Refresh the catalog to check for a version."
        case .unversioned: "Homebrew did not report a version for this update."
        case .unverifiedState: "Read inventory again to verify package state."
        case .unknownCaskLocations: "Refresh the catalog, then read installed versions again."
        case .missingChecksum: "A published SHA-256 checksum is required. Use the app’s updater if available."
        }
    }
}
