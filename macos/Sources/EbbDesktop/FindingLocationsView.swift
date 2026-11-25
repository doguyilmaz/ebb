import EbbCore
import SwiftUI

struct FindingLocationsView: View {
    let targets: [Target]
    let findingID: String
    let protectedCount: Int
    let reveal: (String) -> Void
    @Binding var scope: FindingLocationsScope
    @StateObject private var state: FindingLocationsState
    @State private var query = ""
    @State private var byName = false
    @State private var revision = 0

    init(targets: [Target], findingID: String, protectedCount: Int, scope: Binding<FindingLocationsScope>,
         state: FindingLocationsState? = nil, reveal: @escaping (String) -> Void) {
        self.targets = targets; self.findingID = findingID; self.protectedCount = protectedCount; self.reveal = reveal
        _scope = scope
        _state = StateObject(wrappedValue: state ?? FindingLocationsState())
    }

    var body: some View {
        let effectiveScope = protectedCount > 0 ? scope : .all
        let request = FindingLocationsRequest(findingID: findingID, targets: targets, query: query, byName: byName,
            scope: effectiveScope, retry: revision)
        FindingLocationsPanel(phase: state.display(for: request), total: effectiveScope == .protected ? protectedCount : targets.count,
            contextKey: findingID + "|\(effectiveScope.rawValue)|\(byName)|" + query, showsScope: protectedCount > 0,
            scope: $scope, query: $query, byName: $byName, reveal: reveal, retry: { revision += 1 })
            .onChange(of: protectedCount) { if $0 == 0 { scope = .all } }
            .task(id: request) { await state.load(request) }
    }
}
