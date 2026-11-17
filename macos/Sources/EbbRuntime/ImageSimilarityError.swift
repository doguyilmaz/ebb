import Foundation

public enum ImageSimilarityError: LocalizedError, Sendable {
    case busy, batchTooLarge, ambiguousCandidates, invalidObservation, unsupported, multipleImages, changed, unverified, tooLarge, unavailable, analysisFailed

    public var errorDescription: String? {
        switch self {
        case .busy: "An image comparison is already running."
        case .batchTooLarge: "This image comparison exceeds its work limit. Use a smaller batch."
        case .ambiguousCandidates: "The candidate list contains conflicting file observations. Refresh it before comparing."
        case .invalidObservation: "The image observation is not valid. Refresh the inventory before comparing."
        case .unsupported: "Visual comparison currently supports still images, not documents or videos."
        case .multipleImages: "This file contains multiple images or frames and was not compared as a single picture."
        case .changed: "This image changed since discovery. Refresh the results before comparing it."
        case .unverified: "This image has no current file identity. Discover it again before comparing."
        case .tooLarge: "This image exceeds the current safe preview size."
        case .unavailable: "This image could not be read safely. Linked and offline files are not opened automatically."
        case .analysisFailed: "Vision could not compare this image."
        }
    }
}
