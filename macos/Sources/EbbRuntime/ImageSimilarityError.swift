import Foundation

public enum ImageSimilarityError: LocalizedError, Sendable {
    case busy, batchTooLarge, ambiguousCandidates, invalidObservation, unsupported, multipleImages, changed, unverified, tooLarge, unavailable, analysisFailed
    case unsupportedPDF, differentPDFPageCount, tooManyPDFPages

    public var errorDescription: String? {
        switch self {
        case .busy: "A visual comparison is already running."
        case .batchTooLarge: "This comparison exceeds its work limit. Choose a smaller folder."
        case .ambiguousCandidates: "The candidate list contains conflicting file observations. Refresh it before comparing."
        case .invalidObservation: "The file observation is not valid. Refresh the inventory before comparing."
        case .unsupported: "Visual comparison currently supports still images, not documents or videos."
        case .multipleImages: "This file contains multiple images or frames and was not compared as a single picture."
        case .changed: "This file changed since discovery. Refresh the results before comparing it."
        case .unverified: "This file has no current file identity. Discover it again before comparing."
        case .tooLarge: "This file exceeds the current safe preview size."
        case .unavailable: "This file could not be read safely. Linked and offline files are not opened automatically."
        case .analysisFailed: "Vision could not compare this image."
        case .unsupportedPDF: "This PDF is encrypted, unreadable, or contains a page that could not be rendered."
        case .differentPDFPageCount: "This PDF has a different page count from the reference."
        case .tooManyPDFPages: "PDF comparisons support up to \(PDFSimilarityAnalyzer.maximumPages) pages per document."
        }
    }
}
