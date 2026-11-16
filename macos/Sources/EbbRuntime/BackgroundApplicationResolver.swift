import AppKit
import Foundation

/// Presentation hints only; neither a publisher claim nor service-control authority.
enum BackgroundApplicationResolver {
    static func lookupApplication(_ identifier: String) -> String? {
        NSWorkspace.shared.urlsForApplications(withBundleIdentifier: identifier)
            .first(where: { $0.isFileURL && $0.pathExtension.lowercased() == "app" })?.path
    }
    static func applicationPath(in value: String) -> String? {
        guard value.hasPrefix("/"), value.utf8.count <= 4096,
              !value.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }) else { return nil }
        // Do not normalize traversal into an apparent relationship with an app.
        guard !value.split(separator: "/").contains(where: { $0 == "." || $0 == ".." }) else { return nil }
        let parts = URL(fileURLWithPath: value).pathComponents
        guard let index = parts.firstIndex(where: { ($0 as NSString).pathExtension.lowercased() == "app" }) else { return nil }
        return NSString.path(withComponents: Array(parts.prefix(index + 1)))
    }
    static func resolve(_ plist: [String: Any], program: String?, lookup: (String) -> String? = lookupApplication) -> String? {
        references(plist, program: program, lookup: lookup).first?.applicationPath
    }

    static func references(_ plist: [String: Any], program: String?, lookup: (String) -> String? = lookupApplication) -> [BackgroundApplicationReference] {
        var result: [BackgroundApplicationReference] = []
        if let program, let app = applicationPath(in: program) {
            result.append(BackgroundApplicationReference(applicationPath: app, source: .program))
        }
        for value in (plist["ProgramArguments"] as? [String] ?? []).prefix(16) {
            // argv[0] can be the already-recorded program. Other mentions stay hints.
            if value != program, let app = applicationPath(in: value) {
                let reference = BackgroundApplicationReference(applicationPath: app, source: .argument)
                if !result.contains(reference) { result.append(reference) }
            }
        }
        let identifiers = (plist["AssociatedBundleIdentifiers"] as? [String]) ?? (plist["AssociatedBundleIdentifiers"] as? String).map { [$0] } ?? []
        for identifier in identifiers.prefix(16) {
            guard identifier.utf8.count <= 255, !identifier.isEmpty,
                  !identifier.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }) else { continue }
            if let path = lookup(identifier), let app = applicationPath(in: path) {
                let reference = BackgroundApplicationReference(applicationPath: app, source: .associatedIdentifier, declaredIdentifier: identifier)
                if !result.contains(reference) { result.append(reference) }
            }
        }
        return result
    }
}
