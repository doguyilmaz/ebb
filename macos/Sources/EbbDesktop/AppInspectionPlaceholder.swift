import SwiftUI

struct AppInspectionPlaceholder: View {
    let title: String
    let message: String
    let showsDetails: Bool
    @State private var detailsOpen = false

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "app.badge.checkmark").font(.system(size: 25)).foregroundStyle(EbbTheme.muted)
            Text(title).font(EbbTheme.strong(19))
            Text(message).font(.system(size: 13)).foregroundStyle(EbbTheme.secondary)
                .lineLimit(3).multilineTextAlignment(.center).frame(maxWidth: 410)
            if showsDetails {
                Button("Details…") { detailsOpen = true }.buttonStyle(.borderless)
                    .popover(isPresented: $detailsOpen) {
                        WorkspaceScrollView { Text(message).font(.system(size: 13)).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding(20) }
                            .frame(width: 430, height: 260)
                    }
            }
        }.padding(26).frame(maxWidth: .infinity, maxHeight: .infinity).background(EbbTheme.paper)
    }
}
