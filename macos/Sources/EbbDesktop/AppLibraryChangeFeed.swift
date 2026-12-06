import EbbRuntime

struct AppLibraryChangeFeed: Sendable {
    let changes: AsyncStream<ApplicationLibraryInvalidation>
    let omittedPaths: [String]
    let cancel: @Sendable () -> Void
    let stop: @Sendable () async -> Void
    var coversCurrentDirectories: @Sendable () async -> Bool = { true }
    static func native(paths: [String]) async throws -> AppLibraryChangeFeed {
        let observation = try await ApplicationLibraryObservation.open(paths: paths)
        return AppLibraryChangeFeed(changes: observation.changes, omittedPaths: observation.omittedPaths, cancel: observation.cancel, stop: observation.stop, coversCurrentDirectories: observation.coversCurrentDirectories)
    }
}
