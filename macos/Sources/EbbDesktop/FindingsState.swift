import Combine
import EbbCore
import Foundation

struct CleanupReviewScope: Equatable {
    var revision = 0
    var readID: UUID?
    var filter = ""
    var safety = "all"
    var category: String?
    var showIgnored = false
}

@MainActor
final class FindingsState: ObservableObject {
    struct Read: Equatable {
        var id = UUID()
        var revision: Int?
        var includesIgnored = false
        var error: String?
    }

    let locations = FindingLocationsState()
    @Published var all: [FindingView] = []
    @Published var read = Read()
    @Published var filter = ""
    @Published var expandedGroups: Set<String> = []
    @Published var showIgnored = false
    @Published var safety = "all"
    @Published var inspectedKey: String?
    @Published var inspectorPage: FindingInspectorPage = .overview

    func inspect(_ key: String?) {
        if key == nil || (key != inspectedKey && inspectorPage == .details) { inspectorPage = .overview }
        inspectedKey = key
    }

    func visible(_ findings: [FindingView], category: String?) -> [FindingView] {
        findings.filter {
            $0.matchesCleanupSafety(safety) &&
            EbbCategory.matches($0.category, filter: category) &&
            (filter.isEmpty || $0.title.localizedCaseInsensitiveContains(filter))
        }
    }
}
