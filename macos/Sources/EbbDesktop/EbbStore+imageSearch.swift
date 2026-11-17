import EbbCore
import Foundation

extension EbbStore {
    var supportsImageSearch: Bool { engineCapabilities.contains("image-candidate-catalog-v1") }

    func findSimilarImages(in folder: String, referencePath: String) {
        guard !Task.isCancelled, let client, !working else { return }
        guard supportsImageSearch else { error = "Reconnect to an updated ebb engine to compare images in a folder."; return }
        guard let reference = DuplicateSearchScope.pathInScan(referencePath, root: folder), reference != folder else {
            error = "Choose a reference image inside the search folder."
            return
        }
        let id = UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased()
        imageSearch.search(.init(id: id, path: folder), referencePath: reference, client: client)
    }
}
