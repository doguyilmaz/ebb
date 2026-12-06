import EbbCore
import Foundation

enum InstalledAppsOrdering {
    static func ordered(_ apps: [InstalledApp], sort: String) -> [InstalledApp] {
        apps.sorted {
            if sort == "name" {
                let order = $0.name.localizedStandardCompare($1.name)
                return order == .orderedSame ? FilePathKey(path: $0.path) < FilePathKey(path: $1.path) : order == .orderedAscending
            }
            if sort == "library", $0.leftoverBytes != $1.leftoverBytes { return $0.leftoverBytes > $1.leftoverBytes }
            if $0.bytes + $0.leftoverBytes != $1.bytes + $1.leftoverBytes { return $0.bytes + $0.leftoverBytes > $1.bytes + $1.leftoverBytes }
            return FilePathKey(path: $0.path) < FilePathKey(path: $1.path)
        }
    }

    static func ordered(_ apps: [ApplicationMetadata]) -> [ApplicationMetadata] {
        apps.sorted {
            let order = $0.name.localizedStandardCompare($1.name)
            return order == .orderedSame ? FilePathKey(path: $0.path) < FilePathKey(path: $1.path) : order == .orderedAscending
        }
    }
}
