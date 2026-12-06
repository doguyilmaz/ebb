/// Observed execution boundaries, not a percentage or a Homebrew download estimate.
public enum BrewExecutionPhase: Sendable, Equatable {
    case validating, applying, checkingInventory
}
