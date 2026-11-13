import EbbCore
import SwiftUI

struct FindingsView: View {
    @ObservedObject var store: EbbStore
    @ObservedObject private var state: FindingsState

    init(store: EbbStore) {
        self.store = store
        state = store.findingsState
    }
    private var visible: [FindingView] {
        (state.showIgnored ? state.all : store.findings).filter {
            (state.safety == "all" || $0.safety == state.safety || (state.safety == "user-data" && $0.safety == "system")) &&
            (store.findingCategory == nil || $0.category == store.findingCategory) &&
            (state.filter.isEmpty || $0.title.localizedCaseInsensitiveContains(state.filter))
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .top) {
                EbbPageHeading(title: "Clean up", subtitle: "Choose what to remove. Review your selection before anything changes.")
            }.padding(22)
            FindingsSafetyPicker(findings: state.showIgnored ? state.all : store.findings, selection: $state.safety)
                .padding(.horizontal, 22).padding(.bottom, 18)
            HStack(spacing: 12) {
                EbbSearchField(prompt: "Find files to review", text: $state.filter).frame(width: 270)
                Menu {
                    Button("All kinds") { store.findingCategory = nil }
                    ForEach(Array(Set((state.showIgnored ? state.all : store.findings).map(\.category))).sorted(), id: \.self) { category in
                        Button(EbbCategory.title(category)) { store.findingCategory = category }
                    }
                } label: { Text(store.findingCategory.map(EbbCategory.title) ?? "All kinds") }
                    .menuStyle(.borderlessButton).fixedSize()
                Toggle("Show ignored", isOn: $state.showIgnored).toggleStyle(.checkbox)
                    .onChange(of: state.showIgnored) { _ in Task { await store.load(force: true) } }
                Menu("Select") {
                    Button("Select visible groups") { store.selectedFindings.formUnion(visible.filter { $0.actions.first != nil && $0.actions.first?.kind != "manual" && !$0.ignored }.map(\.id)) }
                    Button("Select app-generated files") { store.selectedFindings.formUnion(store.findings.filter { $0.safety == "regenerable" && !$0.ignored && $0.actions.first != nil && $0.actions.first?.kind != "manual" }.map(\.id)) }
                    Button("Clear selection") { store.selectedFindings.removeAll() }
                }.fixedSize()
                Spacer()
                let count = CleanupGroup.grouped(visible).count
                Text("\(count) \(count == 1 ? "group" : "groups")").font(EbbTheme.body(12)).foregroundStyle(EbbTheme.muted)
            }.padding(.horizontal, 22).padding(.bottom, 16)
            List {
                ForEach(CleanupGroup.grouped(visible)) { group in
                    CleanupGroupRow(store: store, state: state, group: group)
                        .listRowInsets(EdgeInsets(top: 0, leading: 22, bottom: 10, trailing: 22)).listRowBackground(Color.clear)
                }
                if visible.isEmpty && !store.loading { Text("No matching files to review.").foregroundStyle(.secondary).padding(24) }
            }.listStyle(.plain).modifier(EbbListSurface())


        }
    }

}
