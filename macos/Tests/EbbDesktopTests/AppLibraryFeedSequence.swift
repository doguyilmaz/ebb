import EbbRuntime
@testable import EbbDesktop

actor AppLibraryFeedSequence {
    private var feeds: [AppLibraryChangeFeed]
    private(set) var openedPaths: [[String]] = []
    init(_ feeds: [AppLibraryChangeFeed]) { self.feeds = feeds }
    func open(_ paths: [String]) throws -> AppLibraryChangeFeed {
        guard !feeds.isEmpty else { throw ApplicationLibraryWatchError.unavailable }
        openedPaths.append(paths)
        return feeds.removeFirst()
    }
}
