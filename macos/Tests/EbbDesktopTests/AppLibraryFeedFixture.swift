import EbbRuntime
@testable import EbbDesktop

struct AppLibraryFeedFixture: Sendable {
    let continuation: AsyncStream<ApplicationLibraryInvalidation>.Continuation
    let feed: AppLibraryChangeFeed
    let drain = AppLibraryFeedDrain()
    init(omittedPaths: [String] = []) {
        let (stream, continuation) = AsyncStream<ApplicationLibraryInvalidation>.makeStream(bufferingPolicy: .bufferingNewest(1))
        self.continuation = continuation
        let drain = drain
        feed = AppLibraryChangeFeed(changes: stream, omittedPaths: omittedPaths, cancel: { continuation.finish() }, stop: { continuation.finish(); await drain.stop() })
    }
}
