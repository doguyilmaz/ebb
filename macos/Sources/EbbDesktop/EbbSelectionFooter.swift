import SwiftUI

struct EbbSelectionFooter: View {
    let summary: String
    let actionTitle: String
    let disabled: Bool
    let action: () -> Void

    var body: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(summary).font(EbbTheme.caption.weight(.semibold))
                Text("Review the plan before anything changes.").font(EbbTheme.caption).foregroundStyle(EbbTheme.muted)
            }
            Spacer()
            Button(action: action) { HStack { Text(actionTitle); Image(systemName: "arrow.right") } }
                .buttonStyle(EbbButtonStyle(tone: .primary)).disabled(disabled)
        }.padding(.horizontal, 30).padding(.vertical, 17).background(EbbTheme.panel)
            .overlay(alignment: .top) { Rectangle().fill(EbbTheme.line).frame(height: 1) }
    }
}
