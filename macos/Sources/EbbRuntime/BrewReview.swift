import Foundation

public struct BrewReview: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let executable: String
    public let package: BrewPackage?
    public let expiresAt: Date
    public let applications: [BrewApplication]
    let installation: BrewInstallationIdentity?
    init(executable: String, package: BrewPackage?, applications: [BrewApplication] = [], installation: BrewInstallationIdentity? = nil, now: Date = Date()) {
        id = UUID(); self.executable = executable; self.package = package; expiresAt = now.addingTimeInterval(300)
        self.installation = installation
        self.applications = applications
    }
}
