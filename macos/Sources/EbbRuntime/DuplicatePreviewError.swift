import Foundation

public enum DuplicatePreviewError: LocalizedError, Sendable {
    case unsupported, emptyFile, tooLarge, changed, unavailable, unverified, invalidPage
    public var errorDescription: String? {
        switch self {
        case .unsupported: "Preview supports images and unencrypted PDFs."
        case .emptyFile: "This file is empty."
        case .tooLarge: "This file is too large for an in-app preview. You can show it in Finder."
        case .changed: "This file changed since the search. Search again before comparing it."
        case .unavailable: "This local file could not be read safely. Offline files and linked locations are not opened automatically."
        case .unverified: "Search again to preview these older results."
        case .invalidPage: "This page is not available in the document."
        }
    }
}
