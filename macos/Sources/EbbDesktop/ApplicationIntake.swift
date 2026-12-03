import EbbCore
import Foundation

enum ApplicationIntake: Equatable {
    case invalid
    case notScanned
    case found(String)

    static func accepts(_ url: URL) -> Bool {
        url.isFileURL && (url.host == nil || url.host == "" || url.host == "localhost") && url.pathExtension.lowercased() == "app"
    }

    static func match(_ url: URL, apps: [InstalledApp]) -> Self {
        guard accepts(url) else { return .invalid }
        let path = url.standardizedFileURL.path
        if let app = apps.first(where: { FilePathKey.matches(URL(fileURLWithPath: $0.path).standardizedFileURL.path, path) }) { return .found(app.path) }
        return .notScanned
    }

    static func matchesInstallerIdentity(_ expected: ApplicationMetadata, _ current: ApplicationMetadata) -> Bool {
        FilePathKey.matches(expected.path, current.path) && expected.bundleId == current.bundleId && expected.version == current.version
            && expected.executable == current.executable
    }
}
