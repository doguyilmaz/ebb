import Combine
import EbbCore
import Foundation

@MainActor
final class ExploreState: ObservableObject {
    var tableSortColumn = "size"
    var tableSortAscending = false
    var tablePositions: [String: CGFloat] = [:]
    @Published var filter = ""
    @Published var files: [FileItem] = []
    @Published var filesKey = ""
    @Published var filesLoading = false
    var filesRequest = UUID()
    @Published var directory: DirectoryListingPhase = .idle
    @Published var directoryLimit = 2000
    var directoryRequest = UUID()
    @Published var inspectedPath: String?

    func reset() {
        filesRequest = UUID()
        directoryRequest = UUID()
        directory = .idle
        directoryLimit = 2000
        filesLoading = false
        tablePositions.removeAll()
        filter = ""
        files = []
        filesKey = ""
        inspectedPath = nil
    }
}
