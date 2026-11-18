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
    @Published var files: [FileItem] = []
    @Published var filesKey = ""
    @Published var filesLoading = false
    var filesRequest = UUID()
    @Published var directory: DirectoryListingPhase = .idle
    @Published var directoryLimit = 2000
    var directoryRequest = UUID()
    @Published var detailTarget: PathDetailTarget?
    @Published var folderFailure: ExplorerFolderFailure?

    func reset() {
        mapHover.configure(nil)
        filesRequest = UUID()
        directoryRequest = UUID()
        directory = .idle
        directoryLimit = 2000
        filesLoading = false
        tablePositions.removeAll()
        filter = ""
        files = []
        filesKey = ""
        detailTarget = nil
        folderFailure = nil
    }
}
