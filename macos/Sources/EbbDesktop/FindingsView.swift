import EbbCore
import SwiftUI

struct FindingsView: View {
    @ObservedObject var store: EbbStore
    @ObservedObject private var state: FindingsState
    @StateObject private var loadingGate = DelayedLoadingGate()
    init(store: EbbStore) { self.store = store; state = store.findingsState }

    var body: some View {
        let all = state.showIgnored ? state.all : store.findings
        let listed = state.visible(all, category: store.findingCategory)
        let groups = CleanupGroup.grouped(listed)
        let inspected = inspection(groups: groups, findings: listed)
        VStack(spacing: 0) {
            HStack(spacing: 20) {
                EbbPageHeading(title: "Clean up", subtitle: "Choose what to review. Your files stay in place until you confirm.")
                VStack(alignment: .trailing, spacing: 4) {
                    Text(DiskFormat.bytes(listed.reduce(0) { $0 + $1.bytes })).font(.system(size: 25, weight: .medium)).monospacedDigit()
                    Text("Shown in this view").font(.system(size: 12)).foregroundStyle(EbbTheme.muted)
                }.fixedSize()
            }.frame(height: 56).padding(.horizontal, 24).padding(.top, 18).padding(.bottom, 14)
            HStack(spacing: 16) {
                NativeSafetyPicker(selection: $state.safety).frame(width: 520, height: 30)
                Spacer(minLength: 0)
                EbbSearchField(prompt: "Find cleanup items", text: $state.filter).frame(width: 220)
                Menu {
                    Button("All kinds") { store.findingCategory = nil }
                    ForEach(Array(Set(all.map(\.category))).sorted(), id: \.self) { category in
                        Button(EbbCategory.title(category)) { store.findingCategory = category }
                    }
                } label: {
                    Text(store.findingCategory.map(EbbCategory.title) ?? "All kinds").lineLimit(1).truncationMode(.tail).frame(width: 120, alignment: .leading)
                }.menuStyle(.borderlessButton).frame(width: 136)
                    .help(store.findingCategory.map(EbbCategory.title) ?? "Filter by cleanup kind")
                Menu {
                    Toggle("Show ignored", isOn: $state.showIgnored)
                    Divider()
                    Button("Select all shown") { store.selectedFindings.formUnion(listed.filter(\.canReview).map(\.id)) }
                    Button("Select all app-generated items") { store.selectedFindings.formUnion(store.findings.filter { $0.safety == "regenerable" && $0.canReview }.map(\.id)) }
                    Button("Clear cleanup selection") { store.selectedFindings.removeAll() }
                } label: { Text("Options").font(.system(size: 14)) }
                    .menuStyle(.borderlessButton).frame(width: 80).help("Selection and ignored-item options").accessibilityLabel("Cleanup options")
            }.frame(height: 32).padding(.horizontal, 24).padding(.bottom, 18)
            WorkspaceDivider()
            HStack(spacing: 0) {
                VStack(spacing: 0) {
                    HStack {
                        Text("\(groups.count) \(groups.count == 1 ? "category" : "categories") · \(listed.count) \(listed.count == 1 ? "item" : "items")")
                        Spacer()
                        if state.showIgnored { Text("Includes ignored") }
                        Text("Size").fontWeight(.medium)
                    }.font(.system(size: 12)).foregroundStyle(EbbTheme.muted).frame(height: 38)
                        .padding(.leading, 18).padding(.trailing, 38)
                    CleanupOutline(groups: groups, highlightedKey: inspected?.key, selection: $store.selectedFindings, expanded: $state.expandedGroups,
                        inspect: state.inspect, showLocations: { state.inspectorPage = .locations })
                    WorkspaceDivider()
                    CleanupSelectionFooter(store: store, visibleIDs: Set(listed.map(\.id)))
                }.frame(width: 420)
                WorkspaceDivider(axis: .vertical)
                if let inspected {
                    switch inspected.content {
                    case .finding(let finding):
                        FindingInspectorView(store: store, finding: finding, page: $state.inspectorPage, locationsState: state.locations).id(finding.id)
                    case .category(let group):
                        if group.findings.count == 1, let finding = group.findings.first {
                            FindingInspectorView(store: store, finding: finding, page: $state.inspectorPage, locationsState: state.locations).id(finding.id)
                        } else {
                            CleanupCategoryInspector(store: store, group: group) { key in
                                state.expandedGroups.insert(group.category); state.inspect(key)
                            }
                        }
                    }
                } else if store.loading && !loadingGate.isVisible {
                    Color.clear.frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if !store.loading && store.status?.last == nil {
                    EmptyState(title: "No scan yet", message: "Scan this Mac or choose a folder to see cleanup items you can review.", symbol: "sparkles") {
                        Button(store.scanRunning ? "Scanning…" : "Scan") {
                            Task { await store.scan(full: true) }
                        }.buttonStyle(EbbButtonStyle(tone: .primary)).disabled(store.working || store.client == nil)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    EmptyState(title: store.loading ? "Reading cleanup items…" : "No matching cleanup items", message: "Try another kind, safety group or search.", symbol: "magnifyingglass") { EmptyView() }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
        }.onChange(of: state.showIgnored) { _ in Task { await store.load(force: true) } }
            .onAppear { loadingGate.update(loading: store.loading) }
            .onChange(of: store.loading) { loadingGate.update(loading: $0) }
    }

    private func inspection(groups: [CleanupGroup], findings: [FindingView]) -> (key: String, content: CleanupOutlineContent)? {
        if let key = state.inspectedKey {
            if let group = groups.first(where: { "category:" + $0.category == key }) { return (key, .category(group)) }
            if let finding = findings.first(where: { "finding:" + $0.id == key }) { return (key, .finding(finding)) }
        }
        guard let first = groups.first else { return nil }
        return ("category:" + first.category, .category(first))
    }
}
