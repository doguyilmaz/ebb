import SwiftUI

struct EbbSelectionTray: View {
    @ObservedObject var store: EbbStore

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "checklist")
            Text("\(store.selectedFindings.count) \(store.selectedFindings.count == 1 ? "finding" : "findings") · \(store.selectedPaths.count) \(store.selectedPaths.count == 1 ? "path" : "paths") selected")
                .font(EbbTheme.medium(12)).monospacedDigit()
            Menu("Selection") {
                ForEach(store.selectedPaths.sorted(), id: \.self) { path in
                    Button("Remove \(path)") { store.selectedPaths.remove(path) }
                }
                Divider()
                Button("Clear selection") {
                    store.selectedPaths.removeAll()
                    store.selectedFindings.removeAll()
                }
            }.fixedSize()
            Spacer()
            Button("Review cleanup") { Task { await store.reviewSelection() } }
                .buttonStyle(EbbButtonStyle(tone: .primary)).disabled(store.working)
        }.padding(.horizontal, 22).padding(.vertical, 10).background(EbbTheme.panel)
            .overlay(alignment: .top) { Rectangle().fill(EbbTheme.line).frame(height: 1) }
    }
}
