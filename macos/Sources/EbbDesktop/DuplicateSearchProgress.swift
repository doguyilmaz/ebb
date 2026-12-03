import EbbCore
import SwiftUI

struct DuplicateSearchProgress: View {
    @ObservedObject var state: LiveOperationState
    var body: some View {
        if let progress = state.duplicates, progress.total > 0 {
            DuplicateContentProgress(progress: progress)
        } else {
            HStack(spacing: 8) { ProgressView().controlSize(.small); Text("Comparing files…").font(.system(size: 12)).foregroundStyle(EbbTheme.secondary) }
        }
    }
}

struct DuplicateContentProgress: View {
    let progress: DuplicateProgress

    var body: some View {
        let title = progress.phase == "sample" ? "Sampling files" : "Comparing files"
        let files = "\(progress.done.formatted()) of \(progress.total.formatted()) files"
        let read = progress.readBytes ?? 0
        let bytes = progress.totalBytes ?? 0
        let amount = bytes > 0 ? "\(DiskFormat.bytes(read)) / \(DiskFormat.bytes(bytes))" : files
        let fraction = bytes > 0 ? Double(read) / Double(bytes) : Double(progress.done) / Double(max(1, progress.total))
        VStack(spacing: 5) {
            HStack(spacing: 8) {
                Text(title)
                Spacer(minLength: 0)
                Text(verbatim: amount).monospacedDigit()
            }.font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary).lineLimit(1)
            ProgressView(value: min(1, max(0, fraction))).progressViewStyle(.linear)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(bytes > 0 ? "\(DiskFormat.bytes(read)) read of \(DiskFormat.bytes(bytes)), \(files)" : files)
        .help(bytes > 0 ? "\(files) checked · \(amount) read" : files)
    }
}
