import EbbCore
import SwiftUI

struct FindingLocationsView: View {
    let targets: [Target]
    let findingID: String
    let protectedCount: Int
    let reviewCount: Int?
    let reveal: ((String) -> Void)?
    @StateObject private var state: FindingLocationsState
    @State private var revision = 0

    init(targets: [Target], findingID: String, protectedCount: Int, reviewCount: Int? = nil,
         state: FindingLocationsState? = nil, reveal: ((String) -> Void)?) {
        self.targets = targets; self.findingID = findingID; self.protectedCount = protectedCount; self.reveal = reveal
        self.reviewCount = reviewCount
        _state = StateObject(wrappedValue: state ?? FindingLocationsState())
    }

    var body: some View {
        let scopes: [FindingLocationsScope] = protectedCount == 0 ? [.all] : reviewCount == nil ? [.all, .protected] : [.all, .forReview, .protected]
        let options = state.presentation.options
        let effectiveScope = scopes.contains(options.scope) ? options.scope : .all
        let request = FindingLocationsRequest(findingID: findingID, targets: targets, query: options.query, byName: options.byName,
            scope: effectiveScope, retry: revision)
        let total: Int = switch effectiveScope {
        case .all: targets.count
        case .forReview: reviewCount ?? 0
        case .protected: protectedCount
        }
        FindingLocationsPanel(phase: state.display(for: request), total: total,
            contextKey: findingID + "|\(effectiveScope.rawValue)|\(options.byName)|" + options.query, scopes: scopes,
            scope: Binding(get: { effectiveScope }, set: { state.presentation.options.scope = $0 }),
            query: $state.presentation.options.query, byName: $state.presentation.options.byName,
            reveal: reveal, retry: { revision += 1 }, viewport: state.presentation.viewport)
            .onChange(of: scopes) { if !$0.contains(state.presentation.options.scope) { state.presentation.options.scope = .all } }
            .task(id: request) { await state.load(request) }
    }
}
