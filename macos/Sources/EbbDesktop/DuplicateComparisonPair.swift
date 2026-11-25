import EbbCore

struct DuplicateComparisonPair {
    let kept: DuplicateCopy
    let compared: DuplicateCopy
    let position: Int
    let extraCount: Int
    let previousPath: String?
    let nextPath: String?

    init(copies: [DuplicateCopy], keptIndex: Int, comparedIndex: Int) {
        kept = copies[keptIndex]
        compared = copies[comparedIndex]
        position = comparedIndex < keptIndex ? comparedIndex + 1 : comparedIndex
        extraCount = copies.count - 1
        let previous = comparedIndex - (comparedIndex - 1 == keptIndex ? 2 : 1)
        let next = comparedIndex + (comparedIndex + 1 == keptIndex ? 2 : 1)
        previousPath = copies.indices.contains(previous) ? copies[previous].path : nil
        nextPath = copies.indices.contains(next) ? copies[next].path : nil
    }
}
