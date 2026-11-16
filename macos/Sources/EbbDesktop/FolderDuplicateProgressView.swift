import SwiftUI

struct FolderDuplicateProgressView: View {
    let phase: FolderDuplicatePhase

    var body: some View {
        if phase.isCancelling {
            HStack(spacing: 8) { ProgressView().controlSize(.small); Text("Stopping search…") }
                .font(.system(size: 12)).foregroundStyle(EbbTheme.secondary)
        } else if let content = phase.snapshot?.content, content.total > 0 {
            VStack(alignment: .leading, spacing: 5) {
                Text("Comparing content · \(content.done.formatted()) of \(content.total.formatted())")
                    .font(.system(size: 12)).foregroundStyle(EbbTheme.secondary).monospacedDigit().lineLimit(1)
                ProgressView(value: Double(min(content.done, content.total)), total: Double(content.total)).progressViewStyle(.linear)
            }
        } else {
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text(phase.snapshot?.discovery.map { "Finding files · \($0.files.formatted()) found" } ?? "Opening folder…")
                    .font(.system(size: 12)).foregroundStyle(EbbTheme.secondary).monospacedDigit().lineLimit(1)
            }.help(phase.snapshot?.discovery?.path ?? "Reading the selected folder before comparing content")
        }
    }
}
