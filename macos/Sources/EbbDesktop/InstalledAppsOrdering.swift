import EbbCore
import Foundation

enum InstalledAppsOrdering {
    static func ordered(_ apps: [InstalledApp], sort: String) -> [InstalledApp] {
        apps.sorted {
            if sort == "name" { return $0.name.localizedStandardCompare($1.name) == .orderedAscending }
            if sort == "library", $0.leftoverBytes != $1.leftoverBytes { return $0.leftoverBytes > $1.leftoverBytes }
            if $0.bytes + $0.leftoverBytes != $1.bytes + $1.leftoverBytes { return $0.bytes + $0.leftoverBytes > $1.bytes + $1.leftoverBytes }
            return $0.path < $1.path
        }
    }

    static func ordered(_ apps: [ApplicationMetadata]) -> [ApplicationMetadata] {
        apps.sorted {
            let order = $0.name.localizedStandardCompare($1.name)
            return order == .orderedSame ? $0.path < $1.path : order == .orderedAscending
        }
    }
}
