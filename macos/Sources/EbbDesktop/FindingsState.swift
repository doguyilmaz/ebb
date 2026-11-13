import Combine
import EbbCore

@MainActor
final class FindingsState: ObservableObject {
    @Published var all: [FindingView] = []
    @Published var filter = ""
    @Published var expanded: Set<String> = []
    @Published var expandedGroups: Set<String> = []
    @Published var showIgnored = false
    @Published var safety = "all"
}
