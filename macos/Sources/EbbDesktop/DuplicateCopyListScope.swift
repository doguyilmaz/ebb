enum DuplicateCopyListScope: String, CaseIterable {
    case all, inReview, staying

    var title: String {
        switch self {
        case .all: "All copies"
        case .inReview: "In review"
        case .staying: "Staying"
        }
    }
}

/// A projection of one compared match. The original group still owns every
/// selection, keyboard command and review request.
struct DuplicateCopyListFilter: Equatable {
    let scope: DuplicateCopyListScope
    let keeper: String
    let leftInPlace: Set<String>
    let matchSkipped: Bool

    func reviewCount(total: Int) -> Int {
        guard !matchSkipped else { return 0 }
        return total - 1 - leftInPlace.count + (leftInPlace.contains(keeper) ? 1 : 0)
    }

    func contains(_ path: String) -> Bool {
        let inReview = !matchSkipped && path != keeper && !leftInPlace.contains(path)
        switch scope {
        case .all: return true
        case .inReview: return inReview
        case .staying: return !inReview
        }
    }
}
