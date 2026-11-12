import SwiftUI

struct EbbSearchField: View {
    let prompt: String
    @Binding var text: String

    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: "magnifyingglass").foregroundStyle(EbbTheme.muted)
            TextField(prompt, text: $text).textFieldStyle(.plain).font(EbbTheme.body(12))
                .accessibilityLabel(prompt)
            if !text.isEmpty {
                Button { text = "" } label: { Image(systemName: "xmark.circle.fill") }
                    .buttonStyle(.plain).foregroundStyle(EbbTheme.muted).accessibilityLabel("Clear filter")
            }
        }.padding(10).background(EbbTheme.panel)
            .overlay(RoundedRectangle(cornerRadius: 4).stroke(EbbTheme.line, lineWidth: 1))
    }
}
