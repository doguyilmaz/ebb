import Foundation

public struct BrewPackage: Identifiable, Equatable, Sendable {
    public let token: String
    public let name: String
    public let kind: BrewPackageKind
    public let installed: [String]
    public let available: String?
    public let outdated: Bool?
    public let pinned: Bool?
    public let disabled: Bool?
    public let selfUpdating: Bool
    public let summary: String
    public let dependencies: [String]
    public let cask: BrewCaskDetails?
    var metadataDigest: Data?
    public var id: String { kind.rawValue + ":" + token }
    public var canUpgrade: Bool {
        upgradeBlock == nil
    }
    public var reportsUpdate: Bool { outdated == true && available != "latest" }
    public var upgradeBlock: BrewUpgradeBlock? {
        guard outdated == true else { return .noReportedUpdate }
        if pinned == true { return .pinned }
        if disabled == true { return .disabled }
        if installed.contains(where: { $0.hasPrefix("HEAD") }) { return .headInstallation }
        guard let available else { return .missingVersion }
        if available == "latest" { return .unversioned }
        guard pinned == false, disabled == false else { return .unverifiedState }
        if kind == .cask {
            guard cask?.locationsComplete == true else { return .unknownCaskLocations }
            guard cask?.hasChecksum == true else { return .missingChecksum }
        }
        return nil
    }
    public var canPin: Bool { pinned == false }
    public var canUnpin: Bool { pinned == true }
    public var canRemove: Bool {
        pinned == false && (kind == .formula || cask?.locationsComplete == true)
    }
    public var status: String {
        if pinned == true { return "Pinned" }
        if disabled == true { return "Disabled" }
        if installed.contains(where: { $0.hasPrefix("HEAD") }) { return "HEAD install" }
        if selfUpdating { return outdated == true ? "Update reported · own updater" : "Own updater" }
        if available == "latest" { return "Unversioned" }
        if outdated == true { return "Update available" }
        if outdated == false { return "No update reported" }
        return "Not reported"
    }
    init(token: String, name: String, kind: BrewPackageKind, installed: [String], available: String?, outdated: Bool?, pinned: Bool?, disabled: Bool?, selfUpdating: Bool, summary: String, dependencies: [String], cask: BrewCaskDetails? = nil) {
        self.token = token; self.name = name; self.kind = kind; self.installed = installed; self.available = available
        self.outdated = outdated; self.pinned = pinned; self.disabled = disabled; self.selfUpdating = selfUpdating; self.summary = summary; self.dependencies = dependencies
        self.cask = cask
    }
}
