import EbbCore
import SwiftUI

struct FindingLocationsView: View {
    let targets: [Target]
    let findingID: String
    let reveal: (String) -> Void
    @StateObject private var state: FindingLocationsState
    @State private var query = ""
    @State private var byName = false
    @State private var revision = 0

    init(targets: [Target], findingID: String, state: FindingLocationsState? = nil, reveal: @escaping (String) -> Void) {
        self.targets = targets; self.findingID = findingID; self.reveal = reveal
        _state = StateObject(wrappedValue: state ?? FindingLocationsState())
    }

    var body: some View {
        let request = FindingLocationsRequest(findingID: findingID, targets: targets, query: query, byName: byName, retry: revision)
        let phase: FindingLocationsPhase = state.currentRequest == request ? state.phase : .loading(state.findingID == findingID ? state.phase.rows : [])
        FindingLocationsPanel(phase: phase, total: targets.count, contextKey: findingID + "|\(byName)|" + query,
            query: $query, byName: $byName, reveal: reveal, retry: { revision += 1 })
            .task(id: request) { await state.load(request) }
    }
}
