import EbbCore

struct ApplicationArchitectureReadKey: Hashable {
    let path: String
    let bundleID: String
    let executable: String?
    let version: String?
    let revision: String?
    let previous: Bool

    init(_ app: ApplicationMetadata, previous: Bool = false) {
        path = app.path; bundleID = app.bundleId; executable = app.executable
        version = app.version; revision = app.metadataRevision
        self.previous = previous
    }
}
