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
    let serviceLabel: String?
    let conflictingConfiguration: String?
    let otherApplication: ApplicationRelatedMatch?
    let effect: String?
    let selectionNote: String?

    init(location: ApplicationInspectionLocation) {
        let relation = location.role == "application" ? nil : location.relation
        serviceLabel = location.launchAgent?.label
        conflictingConfiguration = location.launchAgent?.conflictPath
        otherApplication = location.otherApplication
        if let agent = location.launchAgent {
            identifier = nil
            target = agent.target
            targetTitle = agent.targetKind == "bundle-relative" ? "App-relative program" : "Configured program"
            if agent.scope == "system" {
                title = "System LaunchDaemon"
                explanation = agent.match == "earlier-path"
                    ? "The configured program refers to this app’s earlier location."
                    : "The configured program refers to a path inside this app."
                source = "Selected-app check"
                effect = nil
                selectionNote = nil
                return
            }
            if agent.match == "verified-earlier" {
                title = "Verified before removal"
                explanation = agent.registration == "not-registered" && location.canSelectForRemoval
                    ? "The configuration is unchanged and no service with this label was found in the checked domains."
                    : "This same plist pointed to a verified executable while the app was installed."
                effect = location.canSelectForRemoval ? "Moves this configuration to Trash. Undo restores the file. The service registration is checked again before the move." : nil
                selectionNote = "Select the file individually to include it in your review."
                let date = agent.observedAt.flatMap {
                    (try? Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse($0)) ?? (try? Date.ISO8601FormatStyle().parse($0))
                }
                source = date.map { "App watch · " + $0.formatted(date: .abbreviated, time: .shortened) } ?? "App watch"
                return
            }
            effect = location.canSelectForRemoval
                ? "ebb checks the registration and stops a registered helper only if it matches this file. Undo restores the file."
                : nil
            selectionNote = location.canSelectForRemoval ? "Select this configuration individually to include it in your review." : nil
            source = "Selected-app check"
            title = agent.scope == "shared" ? "LaunchAgent for all users" : "LaunchAgent configuration"
            switch agent.match {
            case "verified": explanation = "The service label matches, and the executable was verified inside the selected app."
            case "program-path": explanation = "The plist points to a program inside this app. See why the configuration stays in place."
            case "earlier-path": explanation = "The configured program refers to this app’s earlier location."
            default: explanation = "These values come from the configuration file."
            }
            return
        }
        if relation == "native-host", let host = location.nativeHost {
            let system = host.scope == "system"
            let historical = host.historical == true
            title = system ? "System-wide browser connection" : "Browser connection"
            explanation = historical ? "The \(host.browser) registration points to this app’s earlier location." :
                "The \(host.browser) registration points to a program inside this app."
            source = historical ? "Earlier app location" : "Selected-app check"
            target = host.program
            targetTitle = "Configured program"
            identifier = nil
            effect = system || historical ? nil : "Removing this registration can disable the browser connection."
            selectionNote = system || historical ? nil : "Not selected by default."
            return
        }
        source = "Selected-app check"
        switch relation {
        case "recent-documents":
            effect = "Removes saved shortcuts, not the documents themselves. The app or macOS may recreate this list."
            selectionNote = "Personal history, not a rebuildable cache. Not selected by default."
        case "container-metadata":
            effect = "Can remove documents and settings stored by this app."
            selectionNote = "Not selected by default. Shared or unverified data stays kept."
        case "name":
            effect = nil
            selectionNote = "Not selected by default. Include it only if it belongs to this app."
        default: effect = nil; selectionNote = nil
        }
        identifier = location.relation == "container-metadata" ? location.containerMetadata?.identifier : nil
        target = location.relation == "container-metadata" ? location.containerMetadata?.metadataPath : nil
        targetTitle = location.relation == "container-metadata" ? "Identity metadata" : "Connects to"
        if location.role == "application" {
            title = "Selected application"
            explanation = "This is the application bundle included in this check."
        } else {
            switch location.relation {
            case "identifier":
                if URL(fileURLWithPath: location.path, isDirectory: false).deletingLastPathComponent().path.hasSuffix("/Library/Preferences/ByHost") {
                    title = "Host-specific preferences"
                    explanation = "App identifier plus a host suffix. These settings may come from another Mac. Shared or unverified files stay kept."
                } else {
                    title = "Bundle identifier match"
                    explanation = "This location matches the app’s identifier. Shared use and filesystem checks are considered separately."
                }
            case "name":
                title = "App name match"
                explanation = "Found using an app name, which does not establish exclusive ownership."
            case "documented":
                title = "Known app location"
                explanation = "This app has a known location rule in ebb. Shared locations stay kept."
            case "entitlement":
                title = "Declared app group"
                explanation = "The app’s signing metadata declares this group. Other apps and extensions may use it too."
            case "container-metadata":
                title = "Container identity match"
                explanation = "The container’s recorded identifier matches this app."
            case "native-host":
                title = "Browser connection"
                explanation = "The check reported a browser registration without its configured program."
            case "recent-documents":
                title = "Recent document history"
                explanation = "This per-app list matches the exact bundle identifier."
            default:
                title = "Reported association"
                explanation = "The check did not provide a recognized discovery rule. Not selected by default; review this location before including it."
            }
        }
    }

    init(savedNameMatch: Bool = false) {
        effect = nil
        selectionNote = savedNameMatch ? "Choose this location individually to include it in a review." : nil
        target = nil
        identifier = nil
        serviceLabel = nil
        conflictingConfiguration = nil
        otherApplication = nil
        targetTitle = "Connects to"
        source = "Disk scan"
        title = savedNameMatch ? "Matches the app name" : "Found in the disk scan"
        explanation = savedNameMatch ? "This location has the same name as the app. The saved scan does not establish who uses its contents." : "This size inventory has no selected-app ownership explanation. Related data isn’t selected by default. Use the live library for a fresh app check."
    }
}
