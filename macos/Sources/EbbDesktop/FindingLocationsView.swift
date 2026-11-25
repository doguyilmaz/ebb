import EbbCore
import SwiftUI

struct FindingLocationsView: View {
    let targets: [Target]
    let findingID: String
    let protectedCount: Int
    let reviewCount: Int?
    let reveal: (String) -> Void
    @Binding var scope: FindingLocationsScope
    @StateObject private var state: FindingLocationsState
    @State private var query = ""
    @State private var byName = false
    @State private var revision = 0

    init(targets: [Target], findingID: String, protectedCount: Int, reviewCount: Int? = nil, scope: Binding<FindingLocationsScope>,
         state: FindingLocationsState? = nil, reveal: @escaping (String) -> Void) {
        self.targets = targets; self.findingID = findingID; self.protectedCount = protectedCount; self.reveal = reveal
        self.reviewCount = reviewCount
        _scope = scope
        _state = StateObject(wrappedValue: state ?? FindingLocationsState())
    }

    var body: some View {
        let scopes: [FindingLocationsScope] = protectedCount == 0 ? [.all] : reviewCount == nil ? [.all, .protected] : [.all, .forReview, .protected]
        let effectiveScope = scopes.contains(scope) ? scope : .all
        let request = FindingLocationsRequest(findingID: findingID, targets: targets, query: query, byName: byName,
            scope: effectiveScope, retry: revision)
        let total: Int = switch effectiveScope {
        case .all: targets.count
        case .forReview: reviewCount ?? 0
        case .protected: protectedCount
        }
        FindingLocationsPanel(phase: state.display(for: request), total: total,
            contextKey: findingID + "|\(effectiveScope.rawValue)|\(byName)|" + query, scopes: scopes,
            scope: Binding(get: { effectiveScope }, set: { scope = $0 }),
            query: $query, byName: $byName, reveal: reveal, retry: { revision += 1 })
            .onChange(of: scopes) { if !$0.contains(scope) { scope = .all } }
            .task(id: request) { await state.load(request) }
    }
}
