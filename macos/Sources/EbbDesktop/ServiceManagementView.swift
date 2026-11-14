import SwiftUI

struct ServiceManagementView: View {
    @ObservedObject var store: EbbStore
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 7) {
                Text("Background service").font(.system(size: 23, weight: .semibold))
                Text("Keep scans fresh, review an update or restore a previous setup.").font(.system(size: 14)).foregroundStyle(EbbTheme.muted)
            }.frame(maxWidth: .infinity, alignment: .leading).padding(24)
            WorkspaceScrollView { ServiceSettingsView(store: store, serviceOnly: true).padding(.horizontal, 24).padding(.bottom, 20) }
            Divider().opacity(0.5)
            HStack(spacing: 16) {
                Text("Confirmed changes continue if you close this window.").font(.system(size: 13)).foregroundStyle(EbbTheme.muted)
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.cancelAction)
            }.padding(.horizontal, 24).frame(height: 58)
        }.frame(width: 660, height: 520).background(EbbTheme.paper).foregroundStyle(EbbTheme.ink).buttonStyle(EbbButtonStyle())
    }
}
