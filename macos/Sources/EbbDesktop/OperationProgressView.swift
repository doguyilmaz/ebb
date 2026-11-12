import SwiftUI

struct OperationProgressView: View {
    @ObservedObject var state: LiveOperationState
    var cleanup = false

    var body: some View {
        HStack(spacing: 8) {
            ProgressView().controlSize(.small)
            if cleanup {
                Text(state.cleanup.map { "\($0.state.capitalized) · \(URL(fileURLWithPath: $0.path).lastPathComponent)" } ?? "Preparing cleanup…")
                    .lineLimit(1).truncationMode(.middle)
            } else if let progress = state.duplicates {
                Text("\(progress.phase.capitalized) · \(progress.done.formatted()) of \(progress.total.formatted())").monospacedDigit()
            } else { Text("Comparing files…") }
        }.font(EbbTheme.body(11)).foregroundStyle(EbbTheme.muted)
    }
}
