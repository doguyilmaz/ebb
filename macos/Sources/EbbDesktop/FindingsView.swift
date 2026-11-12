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
                EbbPageHeading(title: "Make some room", subtitle: "Understand the tradeoff. Review every change before cleanup.")
            }.padding(22)
            FindingsSafetyPicker(findings: state.showIgnored ? state.all : store.findings, selection: $state.safety)
                .padding(.horizontal, 22).padding(.bottom, 18)
            HStack(spacing: 12) {
                EbbSearchField(prompt: "Filter findings", text: $state.filter).frame(width: 270)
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
                    Button("Select visible cleanable findings") { store.selectedFindings.formUnion(visible.filter { $0.actions.first != nil && $0.actions.first?.kind != "manual" && !$0.ignored }.map(\.id)) }
                    Button("Select findings that rebuild themselves") { store.selectedFindings.formUnion(store.findings.filter { $0.safety == "regenerable" && !$0.ignored && $0.actions.first != nil && $0.actions.first?.kind != "manual" }.map(\.id)) }
                    Button("Clear findings selection") { store.selectedFindings.removeAll() }
                }.fixedSize()
                Spacer()
                Text("\(visible.count) \(visible.count == 1 ? "finding" : "findings")").font(EbbTheme.body(12)).foregroundStyle(EbbTheme.muted)
            }.padding(.horizontal, 22).padding(.bottom, 16)
            List {
                ForEach(visible) { finding in
                    row(finding).padding(.vertical, 4).modifier(EbbListRowSurface()).listRowInsets(EdgeInsets(top: 0, leading: 14, bottom: 8, trailing: 14)).listRowBackground(Color.clear)
                }
                if visible.isEmpty && !store.loading { Text("No matching findings.").foregroundStyle(.secondary).padding(24) }
            }.listStyle(.plain).modifier(EbbListSurface())


        }
    }

    private func row(_ finding: FindingView) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                EbbCheckBox(title: "Select \(finding.title)", isOn: Binding(get: { store.selectedFindings.contains(finding.id) }, set: {
                    if $0 { store.selectedFindings.insert(finding.id) } else { store.selectedFindings.remove(finding.id) }
                })).disabled(finding.actions.first == nil || finding.actions.first?.kind == "manual")
                Button {
                    if state.expanded.contains(finding.id) { state.expanded.remove(finding.id) } else { state.expanded.insert(finding.id) }
                } label: {
                    HStack(spacing: 11) {
                        RoundedRectangle(cornerRadius: 2).fill(finding.safetyColor).frame(width: 3, height: 27)
                        Image(systemName: state.expanded.contains(finding.id) ? "chevron.down" : "chevron.right").font(.system(size: 13)).foregroundStyle(EbbTheme.muted)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(finding.title).font(EbbTheme.strong(13)).lineLimit(1)
                            Text(EbbCategory.title(finding.category)).font(EbbTheme.body(11)).foregroundStyle(EbbTheme.muted)
                        }
                        Spacer()
                        EbbBadge(text: finding.safety)
                        Text(DiskFormat.bytes(finding.bytes)).font(EbbTheme.strong(13)).monospacedDigit().frame(width: 84, alignment: .trailing)
                    }.contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityLabel("Details for \(finding.title)")
            }.padding(.horizontal, 14).padding(.vertical, 13)
            if state.expanded.contains(finding.id) {
                VStack(alignment: .leading, spacing: 10) {
                    FindingDetailView(store: store, finding: finding)
                }.padding(.leading, 54).padding(.trailing, 18).padding(.bottom, 17)
            }
        }.background(EbbTheme.panel, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(store.selectedFindings.contains(finding.id) ? finding.safetyColor.opacity(0.55) : EbbTheme.line.opacity(0.5), lineWidth: 0.6))
    }
}
