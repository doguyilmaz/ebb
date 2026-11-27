import Combine
import EbbCore
import Foundation

struct CleanupReviewScope: Equatable {
    var revision = 0
    var readID: UUID?
    var scanID: String?
    var filter = ""
    var safety = "all"
    var category: String?
    var showIgnored = false
    var outcome: CleanupFindingOutcome?
    var selectedIDs: Set<String>?
}

@MainActor
final class FindingsState: ObservableObject {
    struct Read: Equatable {
        var id = UUID()
        var revision: Int?
        var scanID: String?
        var includesIgnored = false
        var error: String?
    }

    let locations = FindingLocationsState()
    @Published var all: [FindingView] = []
    @Published var read = Read() {
        didSet {
            if read.revision != oldValue.revision || read.scanID != oldValue.scanID {
                locations.presentation = .init()
                filteredInspection?.locations = .init()
            }
        }
    }
    @Published var filter = ""
    @Published var expandedGroups: Set<String> = []
    @Published var showIgnored = false
    @Published var outcome: CleanupFindingOutcome?
    @Published var showsSelection = false {
        didSet {
            guard showsSelection != oldValue else { return }
            if showsSelection {
                filteredInspection = (inspectedKey, inspectorPage, outcome, locations.presentation)
                outcome = nil
                inspect(nil)
            } else if let saved = filteredInspection {
                filteredInspection = nil
                inspectedKey = saved.key
                inspectorPage = saved.page
                outcome = saved.outcome
                locations.presentation = saved.locations
            }
        }
    }
    @Published var safety = "all"
    @Published var inspectedKey: String?
    @Published var inspectorPage: FindingInspectorPage = .overview
    private var filteredInspection: (key: String?, page: FindingInspectorPage, outcome: CleanupFindingOutcome?,
                                     locations: FindingLocationsState.Presentation)?

    func inspect(_ key: String?) {
        if key == nil || (key != inspectedKey && inspectorPage == .details) { inspectorPage = .overview }
        if key != inspectedKey { locations.presentation = .init() }
        inspectedKey = key
    }

    func visible(_ findings: [FindingView], category: String?) -> [FindingView] {
        findings.filter {
            $0.matchesCleanupSafety(safety) &&
            EbbCategory.matches($0.category, filter: category) &&
            (filter.isEmpty || $0.title.localizedCaseInsensitiveContains(filter))
        }
    }

    func selectedItems(_ findings: [FindingView], ids: Set<String>) -> [FindingView] {
        guard !ids.isEmpty else { return [] }
        return findings.filter { ids.contains($0.id) && $0.canReview }
    }

    func matchingOutcome(_ findings: [FindingView]) -> [FindingView] {
        guard let outcome else { return findings }
        return findings.filter { CleanupFindingOutcome(finding: $0) == outcome }
    }
}
