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
    public var id: String { kind.rawValue + ":" + token }
    public var canUpgrade: Bool {
        kind == .formula && outdated == true && pinned == false && disabled == false &&
        available != nil && !installed.contains(where: { $0.hasPrefix("HEAD") })
    }
    public var status: String {
        if pinned == true { return "Pinned" }
        if disabled == true { return "Disabled" }
        if installed.contains(where: { $0.hasPrefix("HEAD") }) { return "HEAD install" }
        if selfUpdating { return "Own updater" }
        if available == "latest" { return "Unversioned" }
        if outdated == true { return "Update available" }
        if outdated == false { return "No update reported" }
        return "Not reported"
    }
    init(token: String, name: String, kind: BrewPackageKind, installed: [String], available: String?, outdated: Bool?, pinned: Bool?, disabled: Bool?, selfUpdating: Bool, summary: String, dependencies: [String]) {
        self.token = token; self.name = name; self.kind = kind; self.installed = installed; self.available = available
        self.outdated = outdated; self.pinned = pinned; self.disabled = disabled; self.selfUpdating = selfUpdating; self.summary = summary; self.dependencies = dependencies
    }
}
