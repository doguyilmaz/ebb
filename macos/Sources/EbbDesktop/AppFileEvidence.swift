import EbbCore
import Foundation

/// An explanation of discovery, never additional removal authority.
struct AppFileEvidence {
    let title: String
    let explanation: String
    let source: String

    init(location: ApplicationInspectionLocation) {
        source = "Selected-app check"
        if location.role == "application" {
            title = "Selected application"
            explanation = "This is the application bundle included in this check."
        } else {
            switch location.relation {
            case "identifier":
                if URL(fileURLWithPath: location.path).deletingLastPathComponent().path.hasSuffix("/Library/Preferences/ByHost") {
                    title = "Host-specific preferences"
                    explanation = "App identifier plus a host suffix. These settings may come from another Mac. Shared or unverified files stay kept."
                } else {
                    title = "Bundle identifier match"
                    explanation = "This location matches the app’s identifier. Shared use and filesystem checks are considered separately."
                }
            case "name":
                title = "App name match"
                explanation = "Found using an app name, which does not establish exclusive ownership. Not selected by default; include it only if it belongs to this app."
            case "documented":
                title = "Known app location"
                explanation = "This app has a known location rule in ebb. Shared locations stay kept."
            case "entitlement":
                title = "Declared app group"
                explanation = "The app’s signing metadata declares this group. Other apps and extensions may use it too."
            default:
                title = "Reported association"
                explanation = "The check did not provide a recognized discovery rule. Not selected by default; review this location before including it."
            }
        }
    }

    init() {
        source = "Disk scan"
        title = "Found in the disk scan"
        explanation = "This size inventory has no selected-app ownership explanation. Related data isn’t selected by default. Use the live library for a fresh app check."
    }
}
