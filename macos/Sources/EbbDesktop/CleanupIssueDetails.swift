import SwiftUI

struct CleanupIssueDetails: View {
    let message: String

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Why cleanup needs attention").font(.system(size: 15, weight: .semibold))
            WorkspaceScrollView {
                Text(message).font(.system(size: 13)).textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
            }.frame(maxHeight: 220)
            Text("Completed actions stay completed. Prepare a new review for anything left unprocessed.")
                .font(.system(size: 13)).foregroundStyle(EbbTheme.secondary)
        }.padding(20).frame(width: 440).fixedSize(horizontal: false, vertical: true)
            .lineLimit(nil).foregroundStyle(EbbTheme.ink)
    }
}
