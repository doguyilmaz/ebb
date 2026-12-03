import EbbCore
import Foundation

/// One immutable result of an inventory/search/sort change, shared by the native table.
final class InstalledAppsListing: Sendable {
    let apps: [InstalledApp]
    let entries: [ApplicationLibraryEntry]
    let paths: [String]
    private let rows: [String: Int]
    private let installationHints: [String: String]

    convenience init(apps: [InstalledApp]) {
        self.init(apps: apps, entries: apps.map(ApplicationLibraryEntry.scanned))
    }

    convenience init(catalogue: [ApplicationMetadata]) {
        self.init(apps: [], entries: catalogue.map(ApplicationLibraryEntry.live))
    }

    private init(apps: [InstalledApp], entries: [ApplicationLibraryEntry], installationHints: [String: String]? = nil) {
        self.apps = apps
        self.entries = entries
        paths = entries.map(\.path)
        var positions: [String: Int] = [:]
        positions.reserveCapacity(paths.count)
        for (index, path) in paths.enumerated() where positions[path] == nil { positions[path] = index }
        rows = positions
        self.installationHints = installationHints ?? Self.identifyInstallations(entries)
    }

    func matching(_ query: String) -> InstalledAppsListing {
        guard !query.isEmpty else { return self }
        let absolutePath = query.hasPrefix("/")
        let searchesPath = query.contains("/")
        let matches = entries.filter {
            if absolutePath {
                return $0.path.range(of: query, options: [.anchored, .caseInsensitive]) != nil
            }
            return (searchesPath && $0.path.localizedCaseInsensitiveContains(query)) ||
                $0.name.localizedCaseInsensitiveContains(query) || $0.bundleId.localizedCaseInsensitiveContains(query) ||
                installationHints[$0.path]?.localizedCaseInsensitiveContains(query) == true
        }
        guard matches.count != entries.count else { return self }
        let scanned = apps.isEmpty ? [] : matches.compactMap { entry -> InstalledApp? in
            guard case .scanned(let app) = entry else { return nil }
            return app
        }
        return InstalledAppsListing(apps: scanned, entries: matches, installationHints: installationHints)
    }

    func installationHint(for path: String) -> String? { installationHints[path] }

    func row(for path: String?) -> Int? { path.flatMap { rows[$0] } }
    func app(at path: String?) -> InstalledApp? {
        guard let row = row(for: path), case .scanned(let app) = entries[row] else { return nil }
        return app
    }

    private static func identifyInstallations(_ entries: [ApplicationLibraryEntry]) -> [String: String] {
        let titles = Dictionary(grouping: entries) { $0.name.folding(options: .caseInsensitive, locale: .current) }
        var hints: [String: String] = [:]
        for group in titles.values where group.count > 1 {
            let installations = Set(group.map(\.path)).map { (path: $0, components: Array($0.split(separator: "/").reversed())) }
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
                                    hints[entry.path] = component.map(String.init) ?? entry.path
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
        }
        return hints
    }
}
