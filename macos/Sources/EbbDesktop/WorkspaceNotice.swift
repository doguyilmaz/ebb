import SwiftUI

struct WorkspaceNotice: View {
    let message: String
    let actionTitle: String
    let actionHelp: String
    let enabled: Bool
    let action: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(EbbTheme.orange)
            Text(message).font(EbbTheme.caption).foregroundStyle(EbbTheme.ink).lineLimit(2).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 12)
            Button(actionTitle, action: action).disabled(!enabled).help(actionHelp)
        }.padding(.horizontal, 24).padding(.vertical, 8)
            .background(EbbTheme.orange.opacity(0.12))
            .overlay(alignment: .bottom) { WorkspaceDivider() }
            .accessibilityElement(children: .contain)
    }
}
