import EbbCore
import EbbRuntime
import Foundation
@testable import EbbDesktop

@MainActor
enum ServiceReviewFixture {
    static func review(_ variant: String) -> ServiceReview {
        let action = variant == "install" ? "install" : variant == "uninstall" ? "uninstall" : variant == "recover" ? "recover" : "restart"
        let available = !["legacy", "recovery-required", "sample"].contains(variant)
        let reason = variant == "legacy" ? "older-service" : variant == "recovery-required" ? "recovery-required" : variant == "sample" ? "sample-workspace" : nil
        let message = variant == "legacy" ? "This background service comes from an older ebb that cannot hand over by itself. Let it finish ongoing tasks, run this command in Terminal, then check again. If you stop here, the older service starts again at the next login." : variant == "recovery-required" ? "Restore the previous setup before making another service change." : variant == "sample" ? "Service changes are unavailable in the sample workspace." : "The setup was checked. It will be checked again when you confirm."
        return ServiceReview(action: action, available: available, reason: reason, message: message, detail: variant == "legacy" ? "launchctl bootout gui/501/com.doguyilmaz.ebb" : variant == "long" ? String(repeating: "A detailed fixture explanation with Müşteri arşivi 東京 and an exact recorded location. ", count: 150) : nil, currentVersion: variant == "legacy" ? "0.1.6" : ["install", "stopped"].contains(variant) ? nil : "0.8.22", candidateVersion: variant == "same" ? "0.8.22" : "0.8.23", token: available ? String(repeating: "a", count: 64) : nil)
    }
    static func daemon(_ variant: String) -> DaemonState {
        .init(supported: true, installed: variant != "off", running: !["off", "stopped"].contains(variant), waiting: variant == "waiting", started: "2026-11-14T12:00:00Z", error: variant == "background-error" ? String(repeating: "The background check could not read a fixture folder. ", count: 80) : "", log: "/fixture/daemon.log", version: "0.8.22", change: change(variant))
    }
    static func change(_ variant: String) -> ServiceChange? {
        guard ["preparing", "stopping", "installing", "verifying", "restoring", "failed", "restored", "complete"].contains(variant) else { return nil }
        return .init(id: "fixture-\(variant)", action: "restart", phase: variant, error: variant == "failed" || variant == "restored" ? "Fixture activation failed. The previous setup needs review." : nil, recovery: variant == "failed", log: "/fixture/change.log")
    }
    static func service(_ variant: String) -> ServiceSettingsService {
        let daemon = daemon(variant), change = change(variant)
        return ServiceSettingsService(status: { daemon }, latest: { change }, read: { _ in change }, pid: { nil }, review: { _ in review("same") }, start: { _, _ in throw EbbClientError.invalidResponse }, wait: { try await Task.sleep(nanoseconds: 60_000_000_000) }, now: { Date() })
    }
}
