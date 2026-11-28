import SwiftUI

struct AppDetailHeader<Storage: View, Actions: View, Status: View>: View {
    let path: String
    let name: String
    let version: String?
    let bundleID: String?
    let iconRevision: String?
    var installationHint: String? = nil
    @ViewBuilder let storage: () -> Storage
    @ViewBuilder let actions: () -> Actions
    @ViewBuilder let status: () -> Status

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 14) {
                InstalledAppIcon(path: path, name: name, size: 48, revision: iconRevision, bundleID: bundleID)
                VStack(alignment: .leading, spacing: 4) {
                    Text(name).font(EbbTheme.title).lineLimit(2).truncationMode(.middle)
                        .fixedSize(horizontal: false, vertical: true).help(name).accessibilityAddTraits(.isHeader)
                    let location = installationHint ?? (URL(fileURLWithPath: path).deletingLastPathComponent().path as NSString).abbreviatingWithTildeInPath
                    Text((version.map { "Version " + $0 } ?? "Application") + " · " + location)
                        .font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary).lineLimit(1).truncationMode(.middle)
                        .help(bundleID.map { path + "\n" + $0 } ?? path).textSelection(.enabled)
                }.frame(maxWidth: .infinity, alignment: .leading)
                storage()
            }.frame(height: AppWorkspaceMetrics.identityHeight)
            HStack(spacing: 15) {
                actions()
                Spacer(minLength: 0)
            }
            .font(EbbTheme.caption)
            .buttonStyle(EbbButtonStyle(tone: .quiet))
            .tint(EbbTheme.tide)
            .foregroundStyle(EbbTheme.tide)
            .frame(height: 24)
            status().frame(height: 36)
        }.padding(.horizontal, AppWorkspaceMetrics.inset).padding(.vertical, 5)
    }
}
