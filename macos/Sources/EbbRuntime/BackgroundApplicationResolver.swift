import AppKit
import Foundation

/// Presentation hints only; neither a publisher claim nor service-control authority.
enum BackgroundApplicationResolver {
    private static let shownCandidates = 8

    static func lookupAssociation(_ identifier: String) -> BackgroundApplicationReference {
        let urls = NSWorkspace.shared.urlsForApplications(withBundleIdentifier: identifier)
        return association(identifier, paths: urls.lazy.filter { $0.isFileURL && $0.pathExtension.lowercased() == "app" }.map(\.path))
    }
    static func applicationPath(in value: String) -> String? {
        let bytes = value.utf8
        let separator: UInt8 = 0x2F
        guard bytes.first == separator, bytes.count <= 4096,
              !value.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }) else { return nil }
        // Keep the spelling supplied by the plist or Launch Services. A file
        // URL can normalize Unicode, which would change the recorded evidence.
        let parts = bytes.split(separator: separator)
        guard !parts.contains(where: { $0.elementsEqual([0x2E]) || $0.elementsEqual([0x2E, 0x2E]) }),
              let bundle = parts.first(where: {
                  (String(decoding: $0, as: UTF8.self) as NSString).pathExtension.lowercased() == "app"
              }) else { return nil }
        return String(decoding: bytes[..<bundle.endIndex], as: UTF8.self)
    }
    static func association(_ identifier: String, paths: some Sequence<String>) -> BackgroundApplicationReference {
        var unique: Set<Data> = []
        var candidates: [String] = []
        for path in paths {
            guard let bundle = applicationPath(in: path), bundle.utf8.elementsEqual(path.utf8),
                  unique.insert(Data(path.utf8)).inserted else { continue }
            candidates.append(path)
            if candidates.count > shownCandidates { break }
        }
        if candidates.count > 1 {
            return .ambiguousAssociation(identifier: identifier, candidatePaths: Array(candidates.prefix(shownCandidates)),
                                         hasMore: candidates.count > shownCandidates)
        }
        return .association(identifier: identifier, resolvedPath: candidates.first)
    }

    static func references(_ plist: [String: Any], program: String?,
                           lookup: (String) -> BackgroundApplicationReference = lookupAssociation) -> [BackgroundApplicationReference] {
        var result: [BackgroundApplicationReference] = []
        if let program, let app = applicationPath(in: program) {
            result.append(.program(applicationPath: app))
        }
        for value in (plist["ProgramArguments"] as? [String] ?? []).prefix(16) {
            // argv[0] can be the already-recorded program. Other mentions stay hints.
            if program?.utf8.elementsEqual(value.utf8) != true, let app = applicationPath(in: value) {
                let reference = BackgroundApplicationReference.argument(applicationPath: app)
                if !result.contains(reference) { result.append(reference) }
            }
        }
        let identifiers = (plist["AssociatedBundleIdentifiers"] as? [String]) ?? (plist["AssociatedBundleIdentifiers"] as? String).map { [$0] } ?? []
        for identifier in identifiers.prefix(16) {
            guard identifier.utf8.count <= 255, !identifier.isEmpty,
                  !identifier.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }) else { continue }
            let reference = lookup(identifier)
            if !result.contains(reference) { result.append(reference) }
        }
        return result
    }
}
