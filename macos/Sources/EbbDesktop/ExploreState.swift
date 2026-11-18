import Combine
import EbbCore
import Foundation

@MainActor
final class ExploreState: ObservableObject {
    let mapHover = DiskMapHoverState()
    var tableSortColumn = "size"
    var tableSortAscending = false
    var tablePositions: [String: CGFloat] = [:]
    @Published var filter = ""
    @Published var folderOrder: ExploreFolderOrder = .largest
    @Published var largeFiles: LargeFilesPhase = .idle
    var cachedLargeFiles: (query: LargeFilesQuery, items: [FileItem])?
    var filesRequest = UUID()
    @Published var directory: DirectoryListingPhase = .idle
    @Published var directoryLimit = 2000
    @Published var directoryRevision = 0
    var directoryRequest = UUID()
    var scannedDirectories: [(query: DirectoryQuery, response: ChildrenResponse)] = []
    @Published var detailTarget: PathDetailTarget?
    @Published var folderFailure: ExplorerFolderFailure?

    func reset() {
        mapHover.configure(nil)
        invalidateLargeFiles()
        invalidateDirectory()
        directoryLimit = 2000
        tablePositions.removeAll()
        filter = ""
        detailTarget = nil
        folderFailure = nil
    }
}
