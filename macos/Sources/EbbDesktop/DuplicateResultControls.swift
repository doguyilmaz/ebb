import SwiftUI

struct DuplicateResultControls: View {
    @ObservedObject var choices: DuplicateChoices
    var horizontal = false
    var body: some View {
        if horizontal {
            HStack(spacing: 18) {
                category.frame(width: 264)
                EbbSearchField(prompt: "Find a name or location", text: $choices.filter)
                ordering.frame(width: 230)
            }
        } else {
            VStack(spacing: 10) {
                category
                EbbSearchField(prompt: "Find a name or location", text: $choices.filter)
                ordering
            }
        }
    }

    private var category: some View {
        Picker("File type", selection: $choices.category) {
            ForEach(DuplicateFileCategory.allCases) { Text($0.title).tag($0) }
        }.pickerStyle(.segmented).labelsHidden()
            .help("Filter by filename type. Every copy of a matching file stays available; identical files can have different extensions.")
    }
    private var ordering: some View {
        HStack {
            Menu {
                Picker("Sort matches", selection: $choices.order) {
                    ForEach(DuplicateMatchOrder.allCases) { Text($0.title).tag($0) }
                }
            } label: { Label(choices.order.title, systemImage: "arrow.up.arrow.down") }
                .menuStyle(.borderlessButton).fixedSize().accessibilityLabel("Sort matches · " + choices.order.title)
            Spacer(minLength: 4)
            Button("Reset filters") { choices.filter = ""; choices.category = .all }
                .buttonStyle(.borderless).disabled(!choices.resultFilter.isActive)
        }.font(.system(size: 12)).frame(height: 22)
    }
}
