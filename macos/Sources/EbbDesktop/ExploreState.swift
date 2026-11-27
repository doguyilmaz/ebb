import Combine
import EbbCore
import Foundation

@MainActor
final class ExploreState: ObservableObject {
    struct RecordedDirectoryScope: Equatable {
        let scanID: String
        let client: ObjectIdentifier
    }

    struct MapFocusRequest {
        let id = UUID()
        let expanded: Bool
        let path: String
        let revision: Int
        let highlight: DiskMapHoverItem?
    }

    private enum LocalFileSource: Equatable {
        case recorded(DirectoryQuery)
        case largeFiles(LargeFilesQuery)
    }

    private var localFileMatches: (source: LocalFileSource, locale: Locale, items: [FileItem])?
    let mapHover = DiskMapHoverState()
    var mapFocusRequest: MapFocusRequest?
    var tableSortColumn = "size"
    var tableSortAscending = false
    var tablePositions: [String: CGFloat] = [:]
    private var filteredTablePositions: [String: CGFloat] = [:]
    private var contentsPositions: [String: [ContentsSort: CGFloat]] = [:]
    private var recentContentsFolders: [String] = []
    @Published private var contentsFilters: [String: String] = [:]
    private var contentsProjection: ContentsProjection?
    @Published var filter = "" {
        didSet {
            if filter != oldValue {
                filteredTablePositions.removeAll()
                localFileMatches = nil
            }
        }
    }
    @Published var folderOrder: ExploreFolderOrder = .largest
    @Published var largeFiles: LargeFilesPhase = .idle {
        didSet { localFileMatches = nil }
    }
    var cachedLargeFiles: (query: LargeFilesQuery, items: [FileItem])?
    var filesRequest = UUID()
    private(set) var lastVerifiedDirectory: DirectoryQuery?
    @Published var directory: DirectoryListingPhase = .idle {
        didSet {
            localFileMatches = nil
            if case .loaded(let query, _) = directory { lastVerifiedDirectory = query }
        }
    }
    @Published var directoryLimit = 2000
    @Published var directoryRevision = 0
    @Published var recordedDirectory: RecordedDirectoryScope?
    var directoryRequest = UUID()
    var scannedDirectories: [(query: DirectoryQuery, response: ChildrenResponse)] = []
    @Published var detailTarget: PathDetailTarget?
    @Published var folderFailure: ExplorerFolderFailure?

    func visibleDirectoryItems(for query: DirectoryQuery?) -> [FileItem]? {
        guard let query, let response = directory.response(for: query) else { return nil }
        switch response {
        case .live(let listing): return listing.items
        case .scanned(let listing): return localMatches(in: listing.items, source: .recorded(query))
        }
    }

    func visibleLargeFiles(for query: LargeFilesQuery?) -> [FileItem]? {
        guard let query, let items = largeFiles.items(for: query) else { return nil }
        return localMatches(in: items, source: .largeFiles(query))
    }

    private func localMatches(in items: [FileItem], source: LocalFileSource) -> [FileItem] {
        guard !filter.isEmpty else { return items }
        let locale = Locale.current
        if let matches = localFileMatches, matches.source == source, matches.locale == locale { return matches.items }
        let matches = items.filter { $0.name.localizedCaseInsensitiveContains(filter) }
        localFileMatches = (source, locale, matches)
        return matches
    }

    func tablePosition(for context: String, filter displayedFilter: String) -> CGFloat {
        if displayedFilter.isEmpty { return tablePositions[context] ?? 0 }
        return filter == displayedFilter ? (filteredTablePositions[context] ?? 0) : 0
    }

    func rememberTablePosition(_ position: CGFloat, for context: String, filter displayedFilter: String) {
        if displayedFilter.isEmpty {
            tablePositions[context] = position
        } else if filter == displayedFilter {
            filteredTablePositions[context] = position
        }
    }

    func contentsRows(root: DiskNode?, at path: String, sort: ContentsSort, filter: String) -> ContentsRows {
        guard let root else { return ContentsRows(visible: [], total: 0) }
        let locale = Locale.current
        if contentsProjection?.matches(root: root, path: path, sort: sort, locale: locale) != true {
            contentsProjection = ContentsProjection(root: root, path: path, sort: sort, locale: locale)
        }
        return contentsProjection?.rows(matching: filter) ?? ContentsRows(visible: [], total: 0)
    }

    func contentsPosition(for path: String, sort: ContentsSort) -> CGFloat { contentsPositions[path]?[sort] ?? 0 }

    func contentsFilter(at path: String) -> String { contentsFilters[path] ?? "" }

    func setContentsFilter(_ filter: String, at path: String) {
        guard !path.isEmpty, contentsFilter(at: path) != filter else { return }
        contentsFilters[path] = filter.isEmpty ? nil : filter
        rememberContentsFolder(path)
    }

    func rememberContentsPosition(_ position: CGFloat, at path: String, sort: ContentsSort) {
        guard !path.isEmpty, position.isFinite else { return }
        contentsPositions[path, default: [:]][sort] = max(0, position)
        rememberContentsFolder(path)
    }

    private func rememberContentsFolder(_ path: String) {
        guard recentContentsFolders.last != path else { return }
        recentContentsFolders.removeAll { $0 == path }
        recentContentsFolders.append(path)
        if recentContentsFolders.count > 24 {
            let expired = recentContentsFolders.removeFirst()
            contentsPositions.removeValue(forKey: expired)
            if contentsFilters[expired] != nil { contentsFilters.removeValue(forKey: expired) }
        }
    }

    func reset() {
        mapFocusRequest = nil
        mapHover.configure(nil)
        invalidateLargeFiles()
        invalidateDirectory()
        lastVerifiedDirectory = nil
        recordedDirectory = nil
        directoryLimit = 2000
        tablePositions.removeAll()
        contentsPositions.removeAll()
        recentContentsFolders.removeAll()
        contentsFilters.removeAll()
        contentsProjection = nil
        filter = ""
        detailTarget = nil
        folderFailure = nil
    }
}
