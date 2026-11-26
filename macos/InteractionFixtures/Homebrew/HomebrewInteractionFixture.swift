import Combine
import EbbCore
import Foundation
@testable import EbbDesktop
@testable import EbbRuntime

@MainActor
final class HomebrewInteractionFixture: ObservableObject {
    @Published var outcome = "success"
    @Published private(set) var phaseLabel = "Read inventory to begin"
    @Published private(set) var waiting = false
    private let startsInAppUpdates = UserDefaults.standard.bool(forKey: "EbbQAAppUpdates")
    private var installation = BrewInstallation.appleSilicon
    private let availableInstallations = ProcessInfo.processInfo.environment["EBB_QA_BREW_MISSING_INTEL"] == "1"
        ? [BrewInstallation.appleSilicon] : BrewInstallation.allCases
    private var installedVersions: [BrewInstallation: String] = [.appleSilicon: "1.0.0", .intel: "1.4.0"]
    private var updatedAppTokens: [BrewInstallation: Set<String>] = [:]
    private var catalogRefreshedAt: [BrewInstallation: Date] = [:]
    private var continuation: CheckedContinuation<Void, Never>?

    lazy var state = BrewState(
        read: { [weak self] in guard let self else { throw CancellationError() }; return try self.inventory() },
        prepare: { [weak self] package in
            guard let self else { throw CancellationError() }
            return BrewReview(executable: self.installation.executable, package: package)
        },
        performWithProgress: { [weak self] review, progress in
            guard let self else { throw CancellationError() }
            return try await self.perform(review, progress: progress)
        }, discover: { [weak self] in self?.availableInstallations ?? [] }, choose: { [weak self] installation in
            guard let self else { throw CancellationError() }
            guard self.availableInstallations.contains(installation) else { throw BrewError.installationUnavailable(installation) }
            self.installation = installation
        }, preferences: .standard)

    private func perform(_ review: BrewReview, progress: @escaping @Sendable (BrewExecutionPhase) async -> Void) async throws -> BrewInventory {
        guard review.executable == installation.executable else { throw BrewError.staleReview }
        let result = self.outcome
        for phase in [BrewExecutionPhase.validating, .applying, .checkingInventory] {
            await progress(phase)
            self.phaseLabel = String(describing: phase)
            self.waiting = true
            await withCheckedContinuation { self.continuation = $0 }
            try Task.checkCancellation()
            if phase == .applying {
                if result == "command-failure" {
                    self.phaseLabel = "Owned command failure"
                    throw NSError(domain: "ebb-owned-interaction", code: 1,
                                  userInfo: [NSLocalizedDescriptionKey: "Owned command fixture failed. No actual package was changed."])
                }
                if let package = review.package {
                    if result != "unchanged" {
                        if startsInAppUpdates { updatedAppTokens[installation, default: []].insert(package.token) }
                        else { installedVersions[installation] = "2.0.0" }
                    }
                } else { catalogRefreshedAt[installation] = Date() }
            }
        }
        if result == "follow-up-failure" {
            self.phaseLabel = "Owned inventory failure"
            throw BrewError.followUpFailed("Owned fixture could not read inventory after the simulated command.")
        }
        self.phaseLabel = "Owned operation complete"
        return try self.inventory()
    }

    lazy var store: EbbStore = {
        let value = EbbStore(brewState: state)
        if startsInAppUpdates { value.showAppsPage(.updates) }
        else { value.section = .homebrew }
        // Only the injected BrewState is enabled. The app's environment keeps
        // default native services in Demo; no engine connection is opened.
        value.status = Status(version: "0.8.139", scan: ScanState(running: false), defaultRoot: "/OwnedFixture",
                              fullDiskAccess: false, access: Access(kind: "app"), askAvailable: false, sandboxed: false)
        return value
    }()

    func advance() {
        waiting = false
        let pending = continuation; continuation = nil
        pending?.resume()
    }

    private func inventory() throws -> BrewInventory {
        let installedVersion = installedVersions[installation] ?? "1.0.0"
        if startsInAppUpdates { return try appInventory(installedVersion) }
        let package: [String: Any] = [
            "name": "aurora-tools", "full_name": "studio/tools/aurora-tools",
            "desc": "Owned package fixture for reviewing updates and visible operation feedback.",
            "installed": [["version": installedVersion]], "versions": ["stable": "2.0.0"],
            "revision": 0, "outdated": installedVersion != "2.0.0", "pinned": false,
            "disabled": false, "dependencies": (1...24).map { "owned-library-" + String($0) }
        ]
        let other: [String: Any] = [
            "name": "boreal-linter", "full_name": "studio/tools/boreal-linter",
            "desc": "Another reported update stays in the list.",
            "installed": [["version": "3.0.0"]], "versions": ["stable": "4.0.0"],
            "revision": 0, "outdated": true, "pinned": false, "disabled": false
        ]
        return try BrewInventory.decode(JSONSerialization.data(withJSONObject: ["formulae": [package, other], "casks": []]),
                                        executable: installation.executable, readAt: Date(), catalogRefreshedAt: catalogRefreshedAt[installation])
    }

    private func appInventory(_ installedVersion: String) throws -> BrewInventory {
        let updated = updatedAppTokens[installation] ?? []
        let casks: [[String: Any]] = [
            appCask(token: "aurora-studio", name: "Aurora Studio", installed: updated.contains("aurora-studio") ? "2.0.0" : installedVersion, available: "2.0.0"),
            appCask(token: "boreal-editor", name: "Boreal Editor", installed: updated.contains("boreal-editor") ? "4.0.0" : "3.0.0", available: "4.0.0")
        ]
        return try BrewInventory.decode(JSONSerialization.data(withJSONObject: ["formulae": [], "casks": casks]),
                                        executable: installation.executable, readAt: Date(), catalogRefreshedAt: catalogRefreshedAt[installation])
    }

    private func appCask(token: String, name: String, installed: String, available: String) -> [String: Any] {
        ["token": token, "name": [name], "installed": installed, "version": available,
         "outdated": installed != available, "pinned": false, "disabled": false,
         "sha256": String(repeating: "a", count: 64),
         "artifacts": [["app": [name + ".app"], "target": "/OwnedFixture/Apps/" + name + ".app"]]]
    }
}
