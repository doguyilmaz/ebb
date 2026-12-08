import Combine

@MainActor
final class SystemActivityPresentationState: ObservableObject {
    @Published var expanded: SystemActivityMetric?
    let processes = SystemActivityProcessState()
    init(expanded: SystemActivityMetric? = nil) { self.expanded = expanded }
}
