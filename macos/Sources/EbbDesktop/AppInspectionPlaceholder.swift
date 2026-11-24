import SwiftUI

struct AppInspectionPlaceholder: View {
    let title: String
    let message: String
    let showsDetails: Bool

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "app.badge.checkmark").font(.system(size: 25)).foregroundStyle(EbbTheme.muted)
            Text(title).font(EbbTheme.heading)
            Text(message).font(.system(size: 13)).foregroundStyle(EbbTheme.secondary)
                .lineLimit(3).multilineTextAlignment(.center).frame(maxWidth: 410)
            if showsDetails {
                AppInspectionFailureDetails(message: message)
            }
        }.padding(26).frame(maxWidth: .infinity, maxHeight: .infinity).background(EbbTheme.paper)
    }
}

struct AppInspectionFailureDetails: View {
    let message: String
    @State private var detailsOpen = false

    var body: some View {
        Button("Details…") { detailsOpen = true }.buttonStyle(.borderless)
            .fixedSize()
            .popover(isPresented: $detailsOpen) {
                WorkspaceScrollView {
                    Text(message).font(EbbTheme.caption).textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading).padding(20)
                }.frame(width: 430, height: 260)
            }
    }
}
