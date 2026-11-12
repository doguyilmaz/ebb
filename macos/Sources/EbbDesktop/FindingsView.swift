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
                EbbPageHeading(title: "Findings", subtitle: "Why it is large, what removing it costs, and what can be cleaned.")
                Text(DiskFormat.bytes(store.reclaimable)).font(EbbTheme.number(26)).monospacedDigit()
            }.padding(22)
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
                Text("\(visible.count) findings").font(EbbTheme.body(12)).foregroundStyle(EbbTheme.muted)
            }.padding(.horizontal, 22).padding(.bottom, 16)
            HStack(spacing: 5) {
                ForEach(["all", "regenerable", "caution", "user-data"], id: \.self) { level in
                    Button(["all": "All", "regenerable": "Rebuilds itself", "caution": "Check first", "user-data": "Your data"][level]!) { state.safety = level }
                        .buttonStyle(EbbButtonStyle(tone: state.safety == level ? .primary : .secondary))
                }
                Spacer()
            }.padding(.horizontal, 22).padding(.bottom, 12)
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(visible) { finding in row(finding) }
                    if visible.isEmpty && !store.loading { Text("No matching findings.").foregroundStyle(EbbTheme.muted).padding(35) }
                }.background(EbbTheme.panel).clipShape(RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(EbbTheme.line, lineWidth: 1))
                    .padding(.horizontal, 22).padding(.bottom, 18)
            }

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
                        Image(systemName: state.expanded.contains(finding.id) ? "chevron.down" : "chevron.right").font(.system(size: 9)).foregroundStyle(EbbTheme.muted)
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
        }.background(store.selectedFindings.contains(finding.id) ? EbbTheme.raised : EbbTheme.panel)
            .overlay(alignment: .bottom) { Rectangle().fill(EbbTheme.line).frame(height: 1) }
    }
}
