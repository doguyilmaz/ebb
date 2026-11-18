import SwiftUI

struct ExplorerNavigationFeedback: View {
    let path: String?
    let failure: ExplorerFolderFailure?
    let retry: (String) -> Void

    var body: some View {
        HStack(spacing: 8) {
            if let path {
                ProgressView().controlSize(.small).frame(width: 14, height: 14)
                Text("Opening " + DiskFormat.locationName(path)).font(.system(size: 13)).foregroundStyle(EbbTheme.secondary)
                    .lineLimit(1).truncationMode(.middle).help(path)
            } else if let failure {
                Text("Map unavailable for " + DiskFormat.locationName(failure.path))
                    .font(.system(size: 13)).foregroundStyle(EbbTheme.secondary)
                    .lineLimit(1).truncationMode(.middle).help(failure.path + "\n" + failure.message)
                Button("Retry") { retry(failure.path) }
                    .buttonStyle(.borderless).fixedSize(horizontal: true, vertical: false)
                    .accessibilityLabel("Retry reading the folder map")
            }
        }.frame(maxWidth: .infinity, minHeight: 24, maxHeight: 24, alignment: .trailing)
    }
}
