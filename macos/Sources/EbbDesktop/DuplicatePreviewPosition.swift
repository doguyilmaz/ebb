import Foundation

struct DuplicatePreviewPosition: Equatable {
    let zoom: CGFloat
    let center: CGPoint
}

/// Lives with one verified cached photo, including when its bitmap gains detail.
@MainActor
final class PhotoInspectionBookmark {
    var position: DuplicatePreviewPosition?
}
