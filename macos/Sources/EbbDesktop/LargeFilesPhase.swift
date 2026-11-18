import EbbCore

enum LargeFilesPhase {
    case idle
    case reading(LargeFilesQuery)
    case ready(LargeFilesQuery, [FileItem])
    case failed(LargeFilesQuery, String)

    func items(for query: LargeFilesQuery?) -> [FileItem]? {
        if case .ready(let loaded, let items) = self, loaded == query { return items }
        return nil
    }

    func failure(for query: LargeFilesQuery?) -> String? {
        if case .failed(let requested, let message) = self, requested == query { return message }
        return nil
    }
}
