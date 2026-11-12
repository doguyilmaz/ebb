import Combine
import EbbCore

@MainActor
final class ExploreState: ObservableObject {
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
