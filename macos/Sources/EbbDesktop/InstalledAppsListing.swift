import EbbCore
import Foundation

/// One immutable result of an inventory/search/sort change, shared by the native table.
final class InstalledAppsListing: Sendable {
    let apps: [InstalledApp]
    let entries: [ApplicationLibraryEntry]
    let paths: [String]
    private let rows: [FilePathKey: Int]
    private let installationHints: [FilePathKey: String]

    convenience init(apps: [InstalledApp]) {
        self.init(apps: apps, entries: apps.map(ApplicationLibraryEntry.scanned))
    }

    convenience init(catalogue: [ApplicationMetadata]) {
        self.init(apps: [], entries: catalogue.map(ApplicationLibraryEntry.live))
    }

    private init(apps: [InstalledApp], entries: [ApplicationLibraryEntry], installationHints: [FilePathKey: String]? = nil) {
        self.apps = apps
        self.entries = entries
        paths = entries.map(\.path)
        var positions: [FilePathKey: Int] = [:]
        positions.reserveCapacity(paths.count)
        for (index, path) in paths.enumerated() {
            let key = FilePathKey(path: path)
            if positions[key] == nil { positions[key] = index }
        }
        rows = positions
        self.installationHints = installationHints ?? Self.identifyInstallations(entries)
    }

    func matching(_ query: String) -> InstalledAppsListing {
        guard !query.isEmpty else { return self }
        let absolutePath = query.hasPrefix("/")
        let searchesPath = query.contains("/")
        let matches: [ApplicationLibraryEntry]
        if absolutePath, let row = row(for: query) {
            matches = [entries[row]]
        } else {
            matches = entries.filter {
                if absolutePath {
                    return $0.path.range(of: query, options: [.anchored, .caseInsensitive]) != nil
                }
                return (searchesPath && $0.path.localizedCaseInsensitiveContains(query)) ||
                    $0.name.localizedCaseInsensitiveContains(query) || $0.bundleId.localizedCaseInsensitiveContains(query) ||
                    installationHint(for: $0.path)?.localizedCaseInsensitiveContains(query) == true
            }
        }
        guard matches.count != entries.count else { return self }
        let scanned = apps.isEmpty ? [] : matches.compactMap { entry -> InstalledApp? in
            guard case .scanned(let app) = entry else { return nil }
            return app
        }
        return InstalledAppsListing(apps: scanned, entries: matches, installationHints: installationHints)
    }

    func installationHint(for path: String) -> String? { installationHints[FilePathKey(path: path)] }

    func row(for path: String?) -> Int? { path.flatMap { rows[FilePathKey(path: $0)] } }
    func app(at path: String?) -> InstalledApp? {
        guard let row = row(for: path), case .scanned(let app) = entries[row] else { return nil }
        return app
    }

    private static func identifyInstallations(_ entries: [ApplicationLibraryEntry]) -> [FilePathKey: String] {
        let titles = Dictionary(grouping: entries) { $0.name.folding(options: .caseInsensitive, locale: .current) }
        var hints: [FilePathKey: String] = [:]
        for group in titles.values where group.count > 1 {
            let keys = Set(group.map { FilePathKey(path: $0.path) })
            let installations = keys.map { key in
                let components = key.path.utf8.split(separator: 47).reversed().map { String(decoding: $0, as: UTF8.self) }
                return (path: key, components: components)
            }
            guard installations.count > 1 else { continue }
            let hasDifferentFilenames = Set(installations.map { $0.components.first }).count > 1
            var unresolved = [installations]
            var depth = 0
            // Begin with the bundle filename and walk upward only for paths still indistinguishable.
            while !unresolved.isEmpty {
                let level = unresolved
                unresolved = []
                for cluster in level {
                    let partition = Dictionary(grouping: cluster) { entry in
                        entry.components.indices.contains(depth) ? entry.components[depth] : nil
                    }
                    for (component, candidates) in partition {
                        if candidates.count > 1, component != nil {
                            unresolved.append(candidates)
                        } else {
                            for entry in candidates {
                                if depth == 0 {
                                    hints[entry.path] = component ?? entry.path.path
                                } else {
                                    let suffix = entry.components.dropFirst().prefix(depth).reversed().joined(separator: " / ")
                                    let location = component == nil ? "/" + suffix : suffix
                                    if hasDifferentFilenames, let filename = entry.components.first {
                                        hints[entry.path] = String(filename) + " · " + location
                                    } else {
                                        hints[entry.path] = location
                                    }
                                }
                            }
                        }
                    }
                }
                depth += 1
            }
            // Two locations may render identically even after including every ancestor.
            for copies in Dictionary(grouping: installations, by: { $0.path.path }).values where copies.count > 1 {
                for (index, copy) in copies.sorted(by: { $0.path < $1.path }).enumerated() {
                    let location = copy.components.dropFirst().first ?? "/"
                    hints[copy.path] = "Location \(index + 1) of \(copies.count) · " + location
                }
            }
        }
        return hints
    }
}
