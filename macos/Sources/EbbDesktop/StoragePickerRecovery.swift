import SwiftUI

struct StoragePickerRecovery: View {
    let root: String
    let issue: SavedLocationIssue?
    let checking: Bool
    let busy: Bool
    let recheck: (() -> Void)?
    let rescan: (() -> Void)?
    let close: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                Label("Saved scan", systemImage: "clock.arrow.circlepath")
                    .font(EbbTheme.caption.weight(.medium)).foregroundStyle(EbbTheme.secondary)
                Text(DiskFormat.locationName(root)).font(EbbTheme.title).lineLimit(2)
                    .truncationMode(.middle).help(root).accessibilityAddTraits(.isHeader)
                Text(root).font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                    .lineLimit(2).truncationMode(.middle).textSelection(.enabled).help(root)
            }
            Label(checking ? "Checking the original location…" : issue?.title ?? "Original location verified",
                  systemImage: checking ? "arrow.clockwise" : issue == nil ? "checkmark.circle" : "exclamationmark.circle")
                .font(EbbTheme.body.weight(.semibold))
                .foregroundStyle(issue == nil && !checking ? EbbTheme.tide : EbbTheme.warning)
                .fixedSize(horizontal: false, vertical: true)
            Text(checking ? "You can keep browsing the saved scan while ebb checks the connection."
                 : issue?.cleanupRecoveryAdvice ?? "Return to the saved scan to browse current files or check for changes.")
                .font(EbbTheme.body).foregroundStyle(EbbTheme.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            HStack(spacing: 8) {
                Button("Back to saved scan", action: close)
                    .buttonStyle(EbbButtonStyle(tone: issue == nil ? .primary : .quiet)).fixedSize()
                Spacer(minLength: 0)
                if let recheck {
                    Button(checking ? "Checking…" : "Check connection", action: recheck)
                        .buttonStyle(EbbButtonStyle(tone: .primary)).fixedSize()
                        .disabled(checking || busy).accessibilityIdentifier("storage.picker.recheck-saved")
                } else if let rescan {
                    Button("Rescan location", action: rescan)
                        .buttonStyle(EbbButtonStyle(tone: .primary)).fixedSize()
                        .disabled(checking || busy).accessibilityIdentifier("storage.picker.rescan-saved")
                }
            }
        }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}
