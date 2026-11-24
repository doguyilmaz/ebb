import SwiftUI

struct AppDetailHeader<Storage: View, Actions: View, Status: View>: View {
    let path: String
    let name: String
    let version: String?
    let bundleID: String?
    let iconRevision: String?
    @ViewBuilder let storage: () -> Storage
    @ViewBuilder let actions: () -> Actions
    @ViewBuilder let status: () -> Status

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 14) {
                InstalledAppIcon(path: path, name: name, size: 48, revision: iconRevision)
                VStack(alignment: .leading, spacing: 4) {
                    Text(name).font(EbbTheme.title).lineLimit(2).truncationMode(.middle)
                        .fixedSize(horizontal: false, vertical: true).help(name)
                    Text(version.map { "Version " + $0 } ?? "Application")
                        .font(.system(size: 13)).foregroundStyle(EbbTheme.muted).lineLimit(1).truncationMode(.middle)
                        .help(bundleID ?? "").textSelection(.enabled)
                }.frame(maxWidth: .infinity, alignment: .leading)
                storage()
            }.frame(height: AppWorkspaceMetrics.identityHeight)
            HStack(spacing: 8) {
                actions()
                Spacer(minLength: 0)
            }.font(.system(size: 13)).frame(height: 24)
            status().frame(height: 36)
        }.padding(.horizontal, AppWorkspaceMetrics.inset).padding(.vertical, 5)
            .background(EbbTheme.panel.opacity(0.5))
    }
}
