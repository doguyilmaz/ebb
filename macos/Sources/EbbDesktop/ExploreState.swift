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
    @Published var inspectedPath: String?

    func reset() {
        filter = ""
        files = []
        filesKey = ""
        inspectedPath = nil
    }
}
