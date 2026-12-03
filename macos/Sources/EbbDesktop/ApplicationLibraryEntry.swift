import EbbCore

enum ApplicationLibraryEntry: Sendable, Equatable, Identifiable {
    case scanned(InstalledApp)
    case live(ApplicationMetadata)

    var id: FilePathKey { FilePathKey(path: path) }
    var path: String { switch self { case .scanned(let app): app.path; case .live(let app): app.path } }
    var name: String { switch self { case .scanned(let app): app.name; case .live(let app): app.name } }
    var bundleId: String { switch self { case .scanned(let app): app.bundleId; case .live(let app): app.bundleId } }
    var apple: Bool { switch self { case .scanned(let app): app.apple; case .live(let app): app.apple } }
    var iconRevision: String? { switch self { case .scanned(let app): app.version; case .live(let app): app.metadataRevision ?? app.version } }
    var measuredBytes: UInt64? { if case .scanned(let app) = self { app.bytes + app.leftoverBytes } else { nil } }

    func locationHelp(installationHint: String?) -> String {
        guard let installationHint, path.utf8.contains(where: { $0 >= 128 }) else { return name + "\n" + path }
        return installationHint + "\n" + path + "\n" + FilePathKey(path: path).encodedSpelling
    }
}
