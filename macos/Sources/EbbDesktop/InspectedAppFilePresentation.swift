import EbbCore
import Foundation

struct InspectedAppFilePresentation {
    let location: ApplicationInspectionLocation
    private let url: URL

    init(location: ApplicationInspectionLocation) {
        self.location = location
        // These labels use path components only, including for directories which may be offline.
        url = URL(fileURLWithPath: location.path, isDirectory: false)
    }

    var group: AppFileGroup {
        switch location.relation {
        case "native-host": .connections
        case "recent-documents": .personalHistory
        case "launch-agent-reference", "launch-daemon-reference": .helpers
        default: .containing(url)
        }
    }

    var title: String {
        switch location.relation {
        case "recent-documents": return "Recent documents · " + url.pathExtension.uppercased()
        case "container-metadata":
            let name = url.lastPathComponent
            return "App container · " + (name.count > 13 ? String(name.prefix(8)) + "…" + name.suffix(4) : name)
        default: return url.lastPathComponent
        }
    }

    var detail: String {
        if let agent = location.launchAgent, let label = agent.label {
            if agent.scope == "system" { return label + " · System service" }
            return agent.scope == "shared" ? label + " · All users" : label
        }
        switch location.relation {
        case "native-host":
            guard let host = location.nativeHost else { return "Browser registration" }
            if host.scope == "system" { return host.browser + " · All users" }
            return host.historical == true ? host.browser + " · Earlier app" : host.browser
        case "container-metadata": return location.containerMetadata?.identifier ?? "Container metadata"
        case "recent-documents": return "Recently opened document shortcuts"
        default:
            let parent = url.deletingLastPathComponent().path
            guard let library = parent.range(of: "/Library", options: .backwards) else { return parent }
            return String(parent[parent.index(after: library.lowerBound)...])
        }
    }
}
