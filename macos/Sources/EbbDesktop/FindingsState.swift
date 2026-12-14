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
    var locationQuery: String? {
        selectedIDs == nil ? CleanupPathSearchRequest.query(in: filter) : nil
    }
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
            if read.id != oldValue.id, locationResult != nil { locationResult = nil }
            if read.revision != oldValue.revision || read.scanID != oldValue.scanID {
                locations.presentation = .init()
                filteredInspection?.locations = .init()
            }
        }
    }
    @Published var filter = "" {
        didSet {
            if !showsSelection, inspectedKey != nil, let query = CleanupPathSearchRequest.query(in: filter),
               CleanupPathSearchRequest.query(in: oldValue) != query { inspect(nil) }
        }
    }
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
    @Published var inspectedKey: String? {
        didSet { if inspectedKey != oldValue { inspectionID = UUID() } }
    }
    private(set) var inspectionID = UUID()
    @Published var inspectorPage: FindingInspectorPage = .overview
    @Published private var locationResult: LocationResult?
    private let searchPaths: @Sendable (CleanupPathSearchRequest) async throws -> Set<String>
    private var filteredInspection: (key: String?, page: FindingInspectorPage, outcome: CleanupFindingOutcome?,
                                     locations: FindingLocationsState.Presentation)?

    private struct LocationResult {
        let request: CleanupPathSearchRequest
        let findingIDs: Set<String>
    }

    init(search: CleanupPathSearch = CleanupPathSearch()) { searchPaths = { try await search.matches($0) } }
    init(searchPaths: @escaping @Sendable (CleanupPathSearchRequest) async throws -> Set<String>) { self.searchPaths = searchPaths }

    func inspect(_ key: String?) {
        if key == nil || (key != inspectedKey && inspectorPage == .details) { inspectorPage = .overview }
        if key != inspectedKey { locations.presentation = .init() }
        inspectedKey = key
    }

    func openLocationMatch(_ key: String, request: CleanupPathSearchRequest) {
        guard key.hasPrefix("finding:"), locationMatches(request)?.contains(String(key.dropFirst("finding:".count))) == true,
              read.id == request.readID, !showsSelection, CleanupPathSearchRequest.query(in: filter) == request.query else { return }
        inspect(key)
        locations.presentation.options = .init(query: request.query)
        inspectorPage = .locations
    }

    func locationMatches(_ request: CleanupPathSearchRequest) -> Set<String>? {
        guard locationResult?.request == request else { return nil }
        return locationResult?.findingIDs
    }

    func searchLocations(_ request: CleanupPathSearchRequest?) async {
        guard let request, !Task.isCancelled, locationMatches(request) == nil,
              let matches = try? await searchPaths(request), !Task.isCancelled,
              read.id == request.readID, !showsSelection, CleanupPathSearchRequest.query(in: filter) == request.query else { return }
        locationResult = .init(request: request, findingIDs: matches)
    }

    func visible(_ findings: [FindingView], category: String?, locationMatches: Set<String>? = nil) -> [FindingView] {
        let term = filter.trimmingCharacters(in: .whitespacesAndNewlines)
        let safety = safety
        if safety == "all", category == nil, term.isEmpty, locationMatches == nil { return findings }
        return findings.filter { finding in
            finding.matchesCleanupSafety(safety) &&
            EbbCategory.matches(finding.category, filter: category) &&
            (locationMatches.map { $0.contains(finding.id) } ?? (term.isEmpty || finding.title.localizedCaseInsensitiveContains(term)))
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
