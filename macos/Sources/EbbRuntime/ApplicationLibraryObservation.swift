import Foundation

/// Advisory invalidations only. No event paths, file contents or removal authority
/// leave the native callback. The owner stops the observation when leaving Library.
public final class ApplicationLibraryObservation: Sendable {
    public let changes: AsyncStream<ApplicationLibraryInvalidation>
    public let omittedPaths: [String]
    private let session: ApplicationLibraryWatchSession

    private init(changes: AsyncStream<ApplicationLibraryInvalidation>, omittedPaths: [String], session: ApplicationLibraryWatchSession) {
        self.changes = changes; self.omittedPaths = omittedPaths; self.session = session
    }
    public static func open(paths: [String]) async throws -> ApplicationLibraryObservation {
        guard !paths.isEmpty, paths.count <= 128, paths.reduce(0, { $0 + $1.utf8.count }) <= 65_536,
              paths.allSatisfy({ $0.hasPrefix("/") && $0 != "/" && $0.utf8.count <= 4096 && !$0.utf8.contains(0) && URL(fileURLWithPath: $0).standardizedFileURL.path == $0 }) else { throw ApplicationLibraryWatchError.locations }
        let (stream, continuation) = AsyncStream<ApplicationLibraryInvalidation>.makeStream(bufferingPolicy: .bufferingNewest(1))
        let session = ApplicationLibraryWatchSession(continuation: continuation)
        continuation.onTermination = { [weak session] _ in session?.stopSoon() }
        return try await withTaskCancellationHandler {
            do {
                try Task.checkCancellation()
                let omitted = try await session.start(paths: paths)
                try Task.checkCancellation()
                return ApplicationLibraryObservation(changes: stream, omittedPaths: omitted, session: session)
            } catch { await session.stop(); throw error }
        } onCancel: { session.stopSoon() }
    }
    public func stop() async { await session.stop() }
    public func cancel() { session.stopSoon() }
    deinit { session.stopSoon() }
}
