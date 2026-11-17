import Foundation

public enum ImageCatalogComparisonError: LocalizedError, Sendable, Equatable {
    case invalidCatalog, expired, referenceUnavailable, changed, busy

    public var errorDescription: String? {
        switch self {
        case .invalidCatalog: "The image inventory is incomplete or inconsistent. Search the folder again."
        case .expired: "This image inventory expired. Search the folder again."
        case .referenceUnavailable: "The reference image could not be admitted from this folder. Choose an available local image inside the search folder."
        case .changed: "Files changed during comparison. Search again for current results."
        case .busy: "An image comparison is still finishing. Try again when it stops."
        }
    }
}
