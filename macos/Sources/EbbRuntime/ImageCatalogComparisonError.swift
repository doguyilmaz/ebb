import Foundation

public enum ImageCatalogComparisonError: LocalizedError, Sendable, Equatable {
    case invalidCatalog, expired, referenceUnavailable, changed, busy

    public var errorDescription: String? {
        switch self {
        case .invalidCatalog: "The inventory is incomplete or inconsistent. Search the folder again."
        case .expired: "This inventory expired. Search the folder again."
        case .referenceUnavailable: "Choose an available local reference file inside the search folder."
        case .changed: "Files changed during comparison. Search again for current results."
        case .busy: "A comparison is still finishing. Try again when it stops."
        }
    }
}
