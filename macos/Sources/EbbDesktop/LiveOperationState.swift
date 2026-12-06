import Combine
import EbbCore

@MainActor
final class LiveOperationState: ObservableObject {
    @Published var duplicates: DuplicateProgress?
    @Published var cleanup: PlanEvent?
}
