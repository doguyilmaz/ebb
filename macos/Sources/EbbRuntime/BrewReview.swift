import Foundation

public struct BrewReview: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let executable: String
    public let action: BrewReviewAction
    public var package: BrewPackage? { action.package }
    public let expiresAt: Date
    public let applications: [BrewApplication]
    let installation: BrewInstallationIdentity?

    init(executable: String, package: BrewPackage?, applications: [BrewApplication] = [], installation: BrewInstallationIdentity? = nil, now: Date = Date()) {
        self.init(executable: executable, action: package.map(BrewReviewAction.upgrade) ?? .refreshCatalog, applications: applications, installation: installation, now: now)
    }
    init(executable: String, action: BrewReviewAction, applications: [BrewApplication] = [], installation: BrewInstallationIdentity? = nil, now: Date = Date()) {
        id = UUID(); self.executable = executable; self.action = action; expiresAt = now.addingTimeInterval(300)
        self.installation = installation; self.applications = applications
    }
}
