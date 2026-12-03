import SwiftUI

struct FolderDuplicateProgressView: View {
    let phase: FolderDuplicatePhase

    var body: some View {
        if phase.isCancelling {
            HStack(spacing: 8) { ProgressView().controlSize(.small); Text("Stopping search…") }
                .font(.system(size: 12)).foregroundStyle(EbbTheme.secondary)
        } else if let content = phase.snapshot?.content, content.total > 0 {
            DuplicateContentProgress(progress: content)
        } else {
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text(phase.snapshot?.discovery.map { "Finding files · \($0.files.formatted()) found" } ?? "Opening folder…")
                    .font(.system(size: 12)).foregroundStyle(EbbTheme.secondary).monospacedDigit().lineLimit(1)
            }.help(phase.snapshot?.discovery?.path ?? "Reading the selected folder before comparing content")
        }
    }
}
