import SwiftUI

struct OperationProgressView: View {
    @ObservedObject var state: LiveOperationState
    var cleanup = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 8) {
            if cleanup { ProgressView().controlSize(.small) }
            if cleanup {
                Text(state.cleanup.map { "\($0.state.capitalized) · \(URL(fileURLWithPath: $0.path).lastPathComponent)" } ?? "Preparing cleanup…")
                    .lineLimit(1).truncationMode(.middle)
            } else if let progress = state.duplicates {
                if progress.total > 0 {
                    ProgressView(value: Double(progress.done), total: Double(progress.total)).progressViewStyle(.linear).frame(width: 100)
                        .id(progress.phase)
                        .animation(reduceMotion ? nil : .linear(duration: 0.18), value: progress.done)
                } else { ProgressView().controlSize(.small) }
                Text("\(progress.phase.capitalized) · \(progress.done.formatted()) of \(progress.total.formatted())").monospacedDigit()
            } else { ProgressView().controlSize(.small); Text("Comparing files…") }
        }.font(EbbTheme.body(13)).foregroundStyle(EbbTheme.muted)
    }
}
