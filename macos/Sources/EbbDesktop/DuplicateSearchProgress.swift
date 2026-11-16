import SwiftUI

struct DuplicateSearchProgress: View {
    @ObservedObject var state: LiveOperationState
    var body: some View {
        if let progress = state.duplicates, progress.total > 0 {
            VStack(alignment: .leading, spacing: 5) {
                Text("\(progress.phase.capitalized) · \(progress.done.formatted()) of \(progress.total.formatted())")
                    .font(.system(size: 12)).foregroundStyle(EbbTheme.secondary).monospacedDigit().lineLimit(1)
                    .help("\(progress.done.formatted()) of \(progress.total.formatted()) files")
                ProgressView(value: Double(progress.done), total: Double(progress.total)).progressViewStyle(.linear)
            }
        } else {
            HStack(spacing: 8) { ProgressView().controlSize(.small); Text("Comparing files…").font(.system(size: 12)).foregroundStyle(EbbTheme.secondary) }
        }
    }
}
