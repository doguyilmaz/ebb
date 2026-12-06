public enum RestoreOutcome: Sendable, Equatable {
    case completed
    case needsAttention(RestoreResult)
}
