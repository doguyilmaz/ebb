import EbbCore
import Foundation

/// An explanation of discovery, never additional removal authority.
struct AppFileEvidence {
    let title: String
    let explanation: String
    let source: String
    let target: String?
    let targetTitle: String
    let identifier: String?

    init(location: ApplicationInspectionLocation) {
        source = "Selected-app check"
        identifier = location.relation == "container-metadata" ? location.containerMetadata?.identifier : nil
        target = location.relation == "native-host" ? location.nativeHost?.program : location.relation == "container-metadata" ? location.containerMetadata?.metadataPath : nil
        targetTitle = location.relation == "container-metadata" ? "Identity metadata" : "Connects to"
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
            case "container-metadata":
                title = "Container identity match"
                explanation = "The container’s recorded identifier matches this app. It can hold documents and settings. Shared or unverified data stays kept. Not selected by default."
            case "native-host":
                title = "Browser connection"
                let browser = location.nativeHost?.browser ?? "The browser"
                explanation = "\(browser) connection to this app. Removing this registration can disable the connection. Not selected by default."
            case "recent-documents":
                title = "Recent document history"
                explanation = "This per-app list matches the exact bundle identifier. Removes saved recent-document shortcuts, not the documents themselves. macOS or the app may recreate the list. Personal history, not a rebuildable cache; not selected by default."
            default:
                title = "Reported association"
                explanation = "The check did not provide a recognized discovery rule. Not selected by default; review this location before including it."
            }
        }
    }

    init() {
        target = nil
        identifier = nil
        targetTitle = "Connects to"
        source = "Disk scan"
        title = "Found in the disk scan"
        explanation = "This size inventory has no selected-app ownership explanation. Related data isn’t selected by default. Use the live library for a fresh app check."
    }
}
