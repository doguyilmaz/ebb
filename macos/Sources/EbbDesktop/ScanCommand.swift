enum ScanCommand: Equatable {
    case idle
    case starting(ScanMode, root: String)
    case stopping

    var isPending: Bool { self != .idle }
}
