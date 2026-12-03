import SwiftUI

struct ExplorerNavigationFeedback: View {
    let path: String?
    let failure: ExplorerFolderFailure?
    let retry: (String) -> Void
    var staleMapPath: String? = nil
    var isLoading = false
    var stayHere: (() -> Void)? = nil
    var isFileFailure = false

    var body: some View {
        HStack(spacing: 8) {
            if let path, !FilePathKey.matches(path, staleMapPath) {
                ProgressView().controlSize(.small).frame(width: 14, height: 14)
                folderMessage("Opening", path: path, help: path)
                stayButton(hint: "Cancel opening " + DiskFormat.locationName(path))
            } else if let failure {
                folderMessage(isFileFailure ? "Couldn’t open" : "Map unavailable for", path: failure.path,
                    help: failure.path + "\n" + failure.message)
                stayButton(hint: "Keep the currently displayed folder")
                Button("Retry") { retry(failure.path) }
                    .buttonStyle(.borderless).fixedSize(horizontal: true, vertical: false)
                    .accessibilityLabel(isFileFailure ? "Retry opening the folder" : "Retry reading the folder map")
            } else if let staleMapPath {
                if isLoading {
                    ProgressView().controlSize(.small).frame(width: 14, height: 14)
                    Text("Updating map…").font(.system(size: 13)).foregroundStyle(EbbTheme.secondary)
                } else {
                    Text("Earlier map").font(.system(size: 13)).foregroundStyle(EbbTheme.secondary)
                    Button("Refresh") { retry(staleMapPath) }
                        .buttonStyle(.borderless).accessibilityLabel("Refresh the folder map")
                }
            }
        }.frame(maxWidth: .infinity, minHeight: 24, maxHeight: 24, alignment: .trailing)
    }

    private func folderMessage(_ prefix: String, path: String, help: String) -> some View {
        let name = DiskFormat.locationName(path)
        return HStack(spacing: 4) {
            Text(prefix).fixedSize(horizontal: true, vertical: false)
            Text(name).lineLimit(1).truncationMode(.middle)
        }
        .font(.system(size: 13)).foregroundStyle(EbbTheme.secondary)
        .accessibilityElement(children: .ignore).accessibilityLabel(prefix + " " + name)
        .help(help)
    }

    @ViewBuilder private func stayButton(hint: String) -> some View {
        if let stayHere {
            Button("Stay here", action: stayHere)
                .buttonStyle(.borderless).fixedSize(horizontal: true, vertical: false)
                .accessibilityIdentifier("browse.cancel-folder-opening")
                .accessibilityHint(hint)
        }
    }
}
