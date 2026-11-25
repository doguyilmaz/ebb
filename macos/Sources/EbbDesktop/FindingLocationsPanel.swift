import SwiftUI

struct FindingLocationsPanel: View {
    let phase: FindingLocationsPhase
    let total: Int
    let contextKey: String
    let showsScope: Bool
    @Binding var scope: FindingLocationsScope
    @Binding var query: String
    @Binding var byName: Bool
    let reveal: (String) -> Void
    let retry: () -> Void

    private var protectedOnly: Bool { showsScope && scope == .protected }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                EbbSearchField(prompt: "Find a location", text: $query).frame(maxWidth: 280)
                Spacer(minLength: 4)
                if showsScope {
                    Picker("Location scope", selection: $scope) {
                        Text("All").tag(FindingLocationsScope.all)
                        Text("Protected").tag(FindingLocationsScope.protected)
                    }.labelsHidden().pickerStyle(.segmented).fixedSize()
                }
                Picker("Sort locations", selection: $byName) { Text("Size").tag(false); Text("Name").tag(true) }
                    .labelsHidden().frame(width: 90)
            }.padding(.horizontal, 20).padding(.top, 16)
            HStack {
                switch phase {
                case .loading: Text("Preparing locations…")
                case .ready(let rows):
                    let unit = total == 1 ? "location" : "locations"
                    let qualifier = protectedOnly ? "protected " : ""
                    Text(query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        ? "\(total.formatted()) \(protectedOnly ? "protected" : "recorded") \(unit)"
                        : "\(rows.count.formatted()) of \(total.formatted()) \(qualifier)\(unit)")
                case .failed(_, let message):
                    Text("Locations couldn’t be prepared").foregroundStyle(EbbTheme.orange).help(message)
                    Button("Retry", action: retry).buttonStyle(.borderless)
                }
                Spacer(minLength: 4)
                Text("Estimated size")
            }.font(.system(size: 12)).foregroundStyle(EbbTheme.muted).frame(height: 22).padding(.horizontal, 24)
            Divider()
            FindingTargetsTable(targets: phase.rows, contextKey: contextKey, reveal: reveal, isUpdating: !phase.isReady)
                .overlay {
                    if case .ready(let rows) = phase, rows.isEmpty {
                        VStack(spacing: 8) {
                            Text(protectedOnly ? "No matching protected locations" : total == 0 ? "No recorded locations" : "No matching locations")
                                .font(.system(size: 15, weight: .medium))
                            Text(total == 0 ? "The review will describe the available action." : "Try a different part of the name or path.")
                                .font(.system(size: 13)).foregroundStyle(EbbTheme.muted)
                        }.frame(maxWidth: .infinity, maxHeight: .infinity).allowsHitTesting(false)
                    }
                }
        }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}
