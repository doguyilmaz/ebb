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

    let mapHover = DiskMapHoverState()
    var mapFocusRequest: MapFocusRequest?
    var tableSortColumn = "size"
    var tableSortAscending = false
    var tablePositions: [String: CGFloat] = [:]
    private var filteredTablePositions: [String: CGFloat] = [:]
    private var contentsPositions: [String: CGFloat] = [:]
    private var contentsPositionOrder: [String] = []
    @Published var filter = "" {
        didSet {
            if filter != oldValue { filteredTablePositions.removeAll() }
        }
    }
    @Published var folderOrder: ExploreFolderOrder = .largest
    @Published var largeFiles: LargeFilesPhase = .idle
    var cachedLargeFiles: (query: LargeFilesQuery, items: [FileItem])?
    var filesRequest = UUID()
    @Published var directory: DirectoryListingPhase = .idle
    @Published var directoryLimit = 2000
    @Published var directoryRevision = 0
    @Published var recordedDirectory: RecordedDirectoryScope?
    var directoryRequest = UUID()
    var scannedDirectories: [(query: DirectoryQuery, response: ChildrenResponse)] = []
    @Published var detailTarget: PathDetailTarget?
    @Published var folderFailure: ExplorerFolderFailure?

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

    func contentsPosition(for path: String) -> CGFloat { contentsPositions[path] ?? 0 }

    func rememberContentsPosition(_ position: CGFloat, at path: String) {
        guard !path.isEmpty, position.isFinite else { return }
        contentsPositions[path] = max(0, position)
        if contentsPositionOrder.last != path {
            contentsPositionOrder.removeAll { $0 == path }
            contentsPositionOrder.append(path)
            if contentsPositionOrder.count > 24 { contentsPositions.removeValue(forKey: contentsPositionOrder.removeFirst()) }
        }
    }

    func reset() {
        mapFocusRequest = nil
        mapHover.configure(nil)
        invalidateLargeFiles()
        invalidateDirectory()
        recordedDirectory = nil
        directoryLimit = 2000
        tablePositions.removeAll()
        contentsPositions.removeAll()
        contentsPositionOrder.removeAll()
        filter = ""
        detailTarget = nil
        folderFailure = nil
    }
}
