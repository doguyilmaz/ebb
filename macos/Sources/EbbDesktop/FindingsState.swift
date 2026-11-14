import Combine
import EbbCore

@MainActor
final class FindingsState: ObservableObject {
    let locations = FindingLocationsState()
    @Published var all: [FindingView] = []
    @Published var filter = ""
    @Published var expandedGroups: Set<String> = []
    @Published var showIgnored = false
    @Published var safety = "all"
    @Published var inspectedKey: String?
    @Published var showsLocations = false

    func visible(_ findings: [FindingView], category: String?) -> [FindingView] {
        findings.filter {
            $0.matchesCleanupSafety(safety) &&
            EbbCategory.matches($0.category, filter: category) &&
            (filter.isEmpty || $0.title.localizedCaseInsensitiveContains(filter))
        }
    }
}
