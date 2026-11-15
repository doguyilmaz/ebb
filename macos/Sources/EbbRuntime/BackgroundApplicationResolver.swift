import AppKit
import Foundation

/// Presentation hints only; neither a publisher claim nor service-control authority.
enum BackgroundApplicationResolver {
    static func applicationPath(in value: String) -> String? {
        guard value.hasPrefix("/"), value.utf8.count <= 4096, !value.utf8.contains(0) else { return nil }
        let parts = URL(fileURLWithPath: value).pathComponents
        guard let index = parts.firstIndex(where: { ($0 as NSString).pathExtension.lowercased() == "app" }) else { return nil }
        return NSString.path(withComponents: Array(parts.prefix(index + 1)))
    }
    static func resolve(_ plist: [String: Any], program: String?, lookup: (String) -> String? = { identifier in NSWorkspace.shared.urlsForApplications(withBundleIdentifier: identifier).first(where: { $0.isFileURL && $0.pathExtension.lowercased() == "app" })?.path }) -> String? {
        if let program, let app = applicationPath(in: program) { return app }
        for value in (plist["ProgramArguments"] as? [String] ?? []).prefix(16) { if let app = applicationPath(in: value) { return app } }
        let identifiers = (plist["AssociatedBundleIdentifiers"] as? [String]) ?? (plist["AssociatedBundleIdentifiers"] as? String).map { [$0] } ?? []
        for identifier in identifiers.prefix(16) {
            guard identifier.utf8.count <= 255, !identifier.isEmpty, !identifier.utf8.contains(0) else { continue }
            if let path = lookup(identifier), let app = applicationPath(in: path) { return app }
        }
        return nil
    }
}
