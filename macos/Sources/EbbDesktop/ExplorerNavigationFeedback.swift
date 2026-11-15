import SwiftUI

struct ExplorerNavigationFeedback: View {
    let path: String?
    var body: some View {
        HStack(spacing: 8) {
            if let path {
                ProgressView().controlSize(.small).frame(width: 14, height: 14)
                Text("Opening " + DiskFormat.locationName(path)).font(.system(size: 13)).foregroundStyle(EbbTheme.secondary)
                    .lineLimit(1).truncationMode(.middle).help(path)
            }
        }.frame(maxWidth: .infinity, minHeight: 24, maxHeight: 24, alignment: .trailing)
    }
}
