import EbbCore
import Foundation

/// One immutable result of an inventory/search/sort change, shared by the native table.
final class InstalledAppsListing: Sendable {
    let apps: [InstalledApp]
    let entries: [ApplicationLibraryEntry]
    let paths: [String]
    private let rows: [String: Int]

    convenience init(apps: [InstalledApp]) {
        self.init(apps: apps, entries: apps.map(ApplicationLibraryEntry.scanned))
    }

    convenience init(catalogue: [ApplicationMetadata]) {
        self.init(apps: [], entries: catalogue.map(ApplicationLibraryEntry.live))
    }

    private init(apps: [InstalledApp], entries: [ApplicationLibraryEntry]) {
        self.apps = apps
        self.entries = entries
        paths = entries.map(\.path)
        var positions: [String: Int] = [:]
        positions.reserveCapacity(paths.count)
        for (index, path) in paths.enumerated() where positions[path] == nil { positions[path] = index }
        rows = positions
    }

    func matching(_ query: String) -> InstalledAppsListing {
        guard !query.isEmpty else { return self }
        let matches = entries.filter { $0.name.localizedCaseInsensitiveContains(query) || $0.bundleId.localizedCaseInsensitiveContains(query) }
        guard matches.count != entries.count else { return self }
        let scanned = apps.isEmpty ? [] : matches.compactMap { entry -> InstalledApp? in
            guard case .scanned(let app) = entry else { return nil }
            return app
        }
        return InstalledAppsListing(apps: scanned, entries: matches)
    }

    func row(for path: String?) -> Int? { path.flatMap { rows[$0] } }
    func app(at path: String?) -> InstalledApp? {
        guard let row = row(for: path), case .scanned(let app) = entries[row] else { return nil }
        return app
    }
}
