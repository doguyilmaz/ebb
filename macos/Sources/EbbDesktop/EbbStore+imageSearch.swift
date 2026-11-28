import EbbCore
import Foundation

extension EbbStore {
    var supportsImageSearch: Bool { engineCapabilities.contains("image-candidate-catalog-v1") }

    func supportsVisualSearch(_ kind: ImageCatalogRequest.Kind?) -> Bool {
        kind == .pdf ? engineCapabilities.contains("pdf-candidate-catalog-v1") : supportsImageSearch
    }

    func findSimilarImages(in folder: String, referencePath: String) {
        findSimilarVisuals(in: folder, referencePath: referencePath, kind: nil)
    }

    func findSimilarVisuals(in folder: String, referencePath: String, kind: ImageCatalogRequest.Kind?) {
        guard !Task.isCancelled, let client, !working else { return }
        let type = kind == .pdf ? "PDF" : "image"
        guard supportsVisualSearch(kind) else { error = "Reconnect to an updated ebb engine to compare \(type) files in a folder."; return }
        let choices = kind == .pdf ? pdfChoices : imageChoices
        guard !choices.needsFolderReselection else { error = "Choose the search folder again after reconnecting its disk."; return }
        guard let reference = DuplicateSearchScope.pathInScan(referencePath, root: folder), reference != folder,
              (URL(fileURLWithPath: reference).pathExtension.lowercased() == "pdf") == (kind == .pdf) else {
            error = "Choose a reference \(type) inside the search folder."
            return
        }
        let id = UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased()
        let search = kind == .pdf ? pdfSearch : imageSearch
        search.search(.init(id: id, path: folder, kind: kind), referencePath: reference, client: client)
    }
}
