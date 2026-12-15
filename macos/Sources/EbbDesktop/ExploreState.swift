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

    struct ContentsReveal: Equatable {
        let id = UUID()
        let path: String
        let revision: Int
        let item: DiskMapHoverItem
    }

    private enum LocalFileSource: Equatable {
        case recorded(DirectoryQuery)
        case largeFiles(LargeFilesQuery)
    }

    private var localFileMatches: (source: LocalFileSource, locale: Locale, matches: FileTableRows.NameMatches)?
    let mapHover = DiskMapHoverState()
    var mapFocusRequest: MapFocusRequest?
    @Published var contentsReveal: ContentsReveal?
    var tableSortColumn = "size"
    var tableSortAscending = false
    var cachedFileRows: FileTableRows?
    var tablePositions: [FilePathKey: CGFloat] = [:]
    private var filteredTablePositions: [FilePathKey: [FilePathKey: CGFloat]] = [:]
    private var contentsPositions: [FilePathKey: [ContentsSort: CGFloat]] = [:]
    private var recentContentsFolders: [FilePathKey] = []
    @Published private var contentsFilters: [FilePathKey: String] = [:]
    private var contentsProjection: ContentsProjection?
    @Published private var fileFilters: [FilePathKey: String] = [:]
    private var recentFileFilterFolders: [FilePathKey] = []
    @Published var folderOrder: ExploreFolderOrder = .largest
    @Published var largeFileKind: LargeFileKind = .all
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
    var directoryEntryRead: (query: DirectoryQuery, task: Task<DirectoryResponse, Error>)?
    var requestedDirectory: DirectoryQuery?
    var directoryRequest = UUID()
    var scannedDirectories: [(query: DirectoryQuery, response: ChildrenResponse)] = []
    private(set) var detailPresentationID = UUID()
    @Published var detailTarget: PathDetailTarget? {
        didSet { if detailTarget != oldValue { detailPresentationID = UUID() } }
    }
    @Published var folderFailure: ExplorerFolderFailure?

    var fileTableSort: FileTableRows.Sort { .init(column: tableSortColumn, ascending: tableSortAscending) }

    func tableRows(for items: [FileItem]) -> FileTableRows {
        let sort = fileTableSort
        if let cachedFileRows, cachedFileRows.sort == sort {
            if cachedFileRows.source.sharesFileStorage(with: items) { return cachedFileRows }
            if let rebound = cachedFileRows.reusingOrder(for: items) {
                self.cachedFileRows = rebound
                return rebound
            }
            if let matches = localMatches(for: items), let filtered = cachedFileRows.restricted(to: matches) {
                return filtered
            }
        }
        let rows = FileTableRows(items, sort: sort)
        cachedFileRows = rows
        return rows
    }

    private func localMatches(for items: [FileItem]) -> FileTableRows.NameMatches? {
        guard let matches = localFileMatches?.matches, matches.items.sharesFileStorage(with: items) else { return nil }
        return matches
    }

    func fileSortInventory(for items: [FileItem]) -> [FileItem] {
        guard !items.isEmpty else { return items }
        return localMatches(for: items)?.inventory ?? items
    }

    func pendingFileSort(for items: [FileItem]) -> FileTableRows.Sort? {
        let sort = fileTableSort
        guard items.count >= 256, sort.column == "name", cachedFileRows?.matches(items, sort: sort) != true else { return nil }
        return sort
    }

    func prepareFileTable(for items: [FileItem], whileCurrent: () -> Bool) async {
        guard let sort = pendingFileSort(for: items),
              let rows = try? await FileTableRows.prepare(items, sort: sort),
              !Task.isCancelled, whileCurrent(), fileTableSort == sort else { return }
        cachedFileRows = rows
    }

    func visibleDirectoryItems(for query: DirectoryQuery?) -> [FileItem]? {
        guard let query, let response = directory.response(for: query) else { return nil }
        switch response {
        case .live(let listing): return listing.items
        case .scanned(let listing): return localMatches(in: listing.items, source: .recorded(query), filter: fileFilter(at: query.path))
        }
    }

    func visibleLargeFiles(for query: LargeFilesQuery?) -> [FileItem]? {
        guard let query, let items = largeFiles.items(for: query) else { return nil }
        return localMatches(in: items, source: .largeFiles(query), filter: fileFilter(at: query.path))
    }

    private func localMatches(in items: [FileItem], source: LocalFileSource, filter: String) -> [FileItem] {
        guard !filter.isEmpty else { return items }
        let locale = Locale.current
        if let cached = localFileMatches, cached.source == source, cached.locale == locale { return cached.matches.items }
        let matches = FileTableRows.NameMatches(inventory: items, filter: filter)
        localFileMatches = (source, locale, matches)
        return matches.items
    }

    func fileFilter(at path: String) -> String { fileFilters[.init(path: path)] ?? "" }

    func setFileFilter(_ filter: String, at path: String) {
        guard !path.isEmpty, !fileFilter(at: path).utf8.elementsEqual(filter.utf8) else { return }
        let key = FilePathKey(path: path)
        var filters = fileFilters
        filteredTablePositions.removeValue(forKey: key)
        localFileMatches = nil
        recentFileFilterFolders.removeAll { $0 == key }
        if filter.isEmpty {
            filters.removeValue(forKey: key)
        } else {
            filters[key] = filter
            recentFileFilterFolders.append(key)
            if recentFileFilterFolders.count > 24 {
                let expired = recentFileFilterFolders.removeFirst()
                filters.removeValue(forKey: expired)
                filteredTablePositions.removeValue(forKey: expired)
            }
        }
        fileFilters = filters
    }

    func tablePosition(for context: String, path: String, filter displayedFilter: String) -> CGFloat {
        if displayedFilter.isEmpty { return tablePositions[.init(path: context)] ?? 0 }
        return fileFilter(at: path).utf8.elementsEqual(displayedFilter.utf8) ? (filteredTablePositions[.init(path: path)]?[.init(path: context)] ?? 0) : 0
    }

    func rememberTablePosition(_ position: CGFloat, for context: String, path: String, filter displayedFilter: String) {
        if displayedFilter.isEmpty {
            tablePositions[.init(path: context)] = position
        } else if fileFilter(at: path).utf8.elementsEqual(displayedFilter.utf8) {
            filteredTablePositions[.init(path: path), default: [:]][.init(path: context)] = position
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

    func contentsEntry(for item: DiskMapHoverItem) -> ExploreFolderEntry? { contentsProjection?.entry(for: item) }

    func contentsPosition(for path: String, sort: ContentsSort) -> CGFloat { contentsPositions[.init(path: path)]?[sort] ?? 0 }

    func contentsFilter(at path: String) -> String { contentsFilters[.init(path: path)] ?? "" }

    func setContentsFilter(_ filter: String, at path: String) {
        guard !path.isEmpty, contentsFilter(at: path) != filter else { return }
        if FilePathKey.matches(contentsReveal?.path, path) { contentsReveal = nil }
        contentsFilters[.init(path: path)] = filter.isEmpty ? nil : filter
        rememberContentsFolder(path)
    }

    func rememberContentsPosition(_ position: CGFloat, at path: String, sort: ContentsSort) {
        guard !path.isEmpty, position.isFinite else { return }
        contentsPositions[.init(path: path), default: [:]][sort] = max(0, position)
        rememberContentsFolder(path)
    }

    private func rememberContentsFolder(_ path: String) {
        let key = FilePathKey(path: path)
        guard recentContentsFolders.last != key else { return }
        recentContentsFolders.removeAll { $0 == key }
        recentContentsFolders.append(key)
        if recentContentsFolders.count > 24 {
            let expired = recentContentsFolders.removeFirst()
            contentsPositions.removeValue(forKey: expired)
            if contentsFilters[expired] != nil { contentsFilters.removeValue(forKey: expired) }
        }
    }

    func reset() {
        mapFocusRequest = nil
        contentsReveal = nil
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
        fileFilters.removeAll()
        recentFileFilterFolders.removeAll()
        filteredTablePositions.removeAll()
        detailTarget = nil
        folderFailure = nil
    }
}
